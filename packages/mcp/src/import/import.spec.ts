import { createHash } from 'node:crypto';
import { mkdirSync, mkdtempSync, realpathSync, symlinkSync, utimesSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { connect, FakeImmich, testConfig, UUID } from 'src/test-utils.js';

const sha1 = (content: string) => createHash('sha1').update(content).digest('hex');

interface Library {
  /** checksum -> { id, trashed } */
  byChecksum: Map<string, { id: string; trashed?: boolean }>;
  albums: Array<{ id: string; albumName: string; shared: boolean; members: Set<string> }>;
  uploadedNames: string[];
  sidecarNames: string[];
}

let nextId = 100;

/** 一个行为接近真实服务端的假 iMemory：按 checksum 查重、上传登记、相册成员去重 */
const fakeLibrary = () => {
  const library: Library = { byChecksum: new Map(), albums: [], uploadedNames: [], sidecarNames: [] };
  const fake = new FakeImmich()
    .on('GET', /^\/server\/media-types$/, () => ({ image: ['.jpg', '.heic'], video: ['.mov'], sidecar: ['.xmp'] }))
    .on('POST', /^\/assets\/bulk-upload-check$/, ({ body }) => {
      const { assets } = body as { assets: Array<{ id: string; checksum: string }> };
      return {
        results: assets.map(({ id, checksum }) => {
          const existing = library.byChecksum.get(checksum);
          return existing
            ? { id, action: 'reject', reason: 'duplicate', assetId: existing.id, isTrashed: !!existing.trashed }
            : { id, action: 'accept' };
        }),
      };
    })
    .on('POST', /^\/assets$/, async ({ form }) => {
      const file = form!.get('assetData') as File;
      const sidecar = form!.get('sidecarData') as File | null;
      if (sidecar) {
        library.sidecarNames.push(sidecar.name);
      }
      const checksum = sha1(await file.text());
      const existing = library.byChecksum.get(checksum);
      if (existing) {
        return { status: 200, body: { id: existing.id, status: 'duplicate' } };
      }
      const id = UUID(nextId++);
      library.byChecksum.set(checksum, { id });
      library.uploadedNames.push(file.name);
      return { status: 201, body: { id, status: 'created' } };
    })
    .on('GET', /^\/albums$/, () =>
      library.albums.map((album) => ({
        id: album.id,
        albumName: album.albumName,
        shared: album.shared,
        albumUsers: [],
        assetCount: album.members.size,
      })),
    )
    .on('POST', /^\/albums$/, ({ body }) => {
      const album = {
        id: UUID(nextId++),
        albumName: (body as { albumName: string }).albumName,
        shared: false,
        members: new Set<string>(),
      };
      library.albums.push(album);
      return { id: album.id, albumName: album.albumName, shared: false, albumUsers: [], assetCount: 0 };
    })
    .on('PUT', /^\/albums\/[^/]+\/assets$/, ({ path: requestPath, body }) => {
      const album = library.albums.find((item) => requestPath.includes(item.id))!;
      return (body as { ids: string[] }).ids.map((id) => {
        if (album.members.has(id)) {
          return { id, success: false, error: 'duplicate' };
        }
        album.members.add(id);
        return { id, success: true };
      });
    });
  return { fake, library };
};

const makeTree = () => {
  const root = realpathSync.native(mkdtempSync(path.join(tmpdir(), 'imemory-import-')));
  const trip = path.join(root, 'Trip');
  mkdirSync(path.join(trip, 'day2'), { recursive: true });
  mkdirSync(path.join(trip, '.thumbnails'));
  writeFileSync(path.join(trip, '花火.jpg'), 'photo-1');
  writeFileSync(path.join(trip, '花火.jpg.xmp'), '<xmp/>');
  writeFileSync(path.join(trip, 'IMG_0001.HEIC'), 'photo-2');
  writeFileSync(path.join(trip, 'IMG_0001.MOV'), 'video-2');
  writeFileSync(path.join(trip, 'day2', 'b.jpg'), 'photo-3');
  writeFileSync(path.join(trip, 'notes.txt'), 'not media');
  writeFileSync(path.join(trip, '.thumbnails', 'hidden.jpg'), 'hidden');
  return { root, trip };
};

const waitDone = async (
  call: (name: string, args?: Record<string, unknown>) => Promise<{ json: any }>,
  jobId: string,
) => {
  // 期限要盖过上传重试的退避（1s + 4s）：按时间而不是按次数等，慢机器上也不会提前放弃
  const deadline = Date.now() + 20_000;
  while (Date.now() < deadline) {
    const { json } = await call('import_status', { jobId });
    if (json.status !== 'running') {
      return json;
    }
    await new Promise((resolve) => setTimeout(resolve, 50));
  }
  throw new Error('import did not finish');
};

const setup = async (extraEnv: Record<string, string> = {}) => {
  const tree = makeTree();
  const { fake, library } = fakeLibrary();
  const session = await connect(testConfig({ IMEMORY_MCP_IMPORT_ROOTS: tree.root, ...extraEnv }), fake);
  const run = async (args: Record<string, unknown>) => {
    const started = await session.call('import_local', args);
    return started.isError ? started : { ...started, json: await waitDone(session.call, started.json.jobId) };
  };
  return { ...tree, fake, library, ...session, run };
};

describe('import_local', () => {
  it('uploads supported media with real file names and sidecars, skipping hidden and non-media files', async () => {
    const { trip, library, run, close } = await setup();
    const { json } = await run({ paths: [trip] });
    expect(json.status).toBe('done');
    expect(json.counts).toMatchObject({ found: 4, uploaded: 4, alreadyInLibrary: 0, failed: 0, ignoredNonMedia: 1 });
    expect(library.uploadedNames.toSorted()).toEqual(['IMG_0001.HEIC', 'IMG_0001.MOV', 'b.jpg', '花火.jpg'].toSorted());
    expect(library.sidecarNames).toEqual(['花火.jpg.xmp']);
    await close();
  });

  it('does not send local paths to the server in the duplicate check', async () => {
    const { trip, fake, run, close } = await setup();
    await run({ paths: [trip] });
    const body = JSON.stringify(fake.callsTo('POST', /bulk-upload-check/).map((call) => call.body));
    expect(body).not.toContain('Trip');
    await close();
  });

  it('is safe to re-run: the second run uploads nothing and completes album membership', async () => {
    const { trip, library, run, close } = await setup();
    await run({ paths: [trip] });
    const { json } = await run({ paths: [trip], albumName: 'Summer' });
    expect(json.counts).toMatchObject({ uploaded: 0, alreadyInLibrary: 4 });
    expect(json.album).toMatchObject({ name: 'Summer', created: true, added: 4 });
    expect(library.albums).toHaveLength(1);
    expect(library.albums[0].members.size).toBe(4);
    await close();
  });

  it('reports trashed duplicates separately and does not add them to the album', async () => {
    const { trip, library, run, close } = await setup();
    library.byChecksum.set(sha1('photo-1'), { id: UUID(1), trashed: true });
    const { json } = await run({ paths: [trip], albumName: 'Summer' });
    expect(json.counts).toMatchObject({ uploaded: 3, inTrash: 1 });
    expect(library.albums[0].members.has(UUID(1))).toBe(false);
    expect(json.notes.join(' ')).toMatch(/restore_assets/);
    expect(json.trashedMatches).toEqual([{ file: path.join(trip, '花火.jpg'), assetId: UUID(1) }]);
    await close();
  });

  it('dryRun does not promise a new album when nothing would go into it', async () => {
    const { trip, library, run, close } = await setup();
    library.byChecksum.set(sha1('photo-3'), { id: UUID(3), trashed: true });
    const { json } = await run({ paths: [path.join(trip, 'day2')], albumName: 'New', dryRun: true });
    expect(json.counts).toMatchObject({ wouldUpload: 0, inTrash: 1 });
    expect(json.album).not.toHaveProperty('willBeCreated');
    await close();
  });

  it('dryRun uploads nothing and creates no album', async () => {
    const { trip, library, fake, run, close } = await setup();
    const { json } = await run({ paths: [trip], albumName: 'New', dryRun: true });
    expect(json.counts).toMatchObject({ found: 4, wouldUpload: 4 });
    expect(json.album).toMatchObject({ willBeCreated: true });
    expect(fake.callsTo('POST', /^\/assets$/)).toHaveLength(0);
    expect(fake.callsTo('POST', /^\/albums$/)).toHaveLength(0);
    expect(library.albums).toHaveLength(0);
    await close();
  });

  it('rejects paths outside the import roots, including same-prefix siblings', async () => {
    const { root, call, close } = await setup();
    const sibling = `${root}-other`;
    mkdirSync(sibling);
    const outside = await call('import_local', { paths: [sibling] });
    expect(outside.isError).toBe(true);
    expect(outside.json.error.message).toMatch(/outside the allowed import roots/);
    const relative = await call('import_local', { paths: ['Trip'] });
    expect(relative.isError).toBe(true);
    await close();
  });

  it('does not follow links that point outside the import roots', async () => {
    const { trip, run, library, close } = await setup();
    const outside = realpathSync.native(mkdtempSync(path.join(tmpdir(), 'imemory-outside-')));
    writeFileSync(path.join(outside, 'secret.jpg'), 'secret');
    let linked = true;
    try {
      symlinkSync(outside, path.join(trip, 'escape'), 'junction');
    } catch {
      linked = false;
    }
    const { json } = await run({ paths: [trip] });
    expect(library.uploadedNames).not.toContain('secret.jpg');
    if (linked) {
      expect(json.counts.skippedOutsideRoots).toBe(1);
    }
    await close();
  });

  it('refuses to put photos into an existing shared album matched only by name', async () => {
    const { trip, library, call, close } = await setup();
    library.albums.push({ id: UUID(50), albumName: 'Family', shared: true, members: new Set() });
    const { isError, json } = await call('import_local', { paths: [trip], albumName: 'Family' });
    expect(isError).toBe(true);
    expect(json.error.message).toMatch(/shared/);
    await close();
  });

  it('asks for an albumId when several albums share the name', async () => {
    const { trip, library, call, close } = await setup();
    library.albums.push(
      { id: UUID(51), albumName: 'Trip', shared: false, members: new Set() },
      { id: UUID(52), albumName: 'Trip', shared: false, members: new Set() },
    );
    const { isError, json } = await call('import_local', { paths: [trip], albumName: 'Trip' });
    expect(isError).toBe(true);
    expect(json.error.message).toContain(UUID(51));
    await close();
  });

  it('stops the whole job on an auth / quota error instead of failing every file one by one', async () => {
    const { trip, fake, run, close } = await setup();
    fake.on('POST', /^\/assets$/, () => ({ status: 400, body: { message: 'Quota has been exceeded!' } }));
    const { json } = await run({ paths: [trip] });
    expect(json.status).toBe('failed');
    expect(json.error).toMatch(/Quota/);
    expect(fake.callsTo('POST', /^\/assets$/).length).toBeLessThan(4);
    await close();
  });

  // 故障必须注入在 fake 的路由里：createApi 在连接时就拿走了 fake.fetch，事后替换这个属性不会生效
  it('retries transient server errors (the same file is sent twice, uploaded once)', async () => {
    const { trip, fake, library, run, close } = await setup();
    let failures = 1;
    fake.on('POST', /^\/assets$/, () => {
      if (failures > 0) {
        failures--;
        return { status: 503, body: { message: 'busy' } };
      }
      return FakeImmich.NEXT;
    });
    const { json } = await run({ paths: [path.join(trip, 'day2')] });
    expect(fake.callsTo('POST', /^\/assets$/)).toHaveLength(2);
    expect(json.counts).toMatchObject({ uploaded: 1, failed: 0 });
    expect(library.uploadedNames).toEqual(['b.jpg']);
    await close();
  }, 10_000);

  it('does not count a receipt whose id is not an asset UUID as success', async () => {
    const { trip, fake, run, close } = await setup();
    fake.on('POST', /^\/assets$/, () => ({ status: 201, body: { id: 'not-an-asset-id', status: 'created' } }));
    const { json } = await run({ paths: [path.join(trip, 'day2')] });
    expect(json.counts).toMatchObject({ uploaded: 0, failed: 1 });
    await close();
  }, 15_000);

  // 响应体断流时要保留状态码的分类：401 仍要停下整个任务，415 仍只是这个文件的问题，都不应变成「网络错误」去重试
  const brokenBody = (status: number) => () => ({
    raw: new ReadableStream({ start: (controller) => controller.error(new Error('socket hang up')) }),
    status,
    headers: { 'content-type': 'application/json' },
  });

  it('keeps 401 fatal even when the error body is lost', async () => {
    const { trip, fake, run, close } = await setup();
    fake.on('POST', /^\/assets$/, brokenBody(401));
    const { json } = await run({ paths: [trip] });
    expect(json.status).toBe('failed');
    expect(fake.callsTo('POST', /^\/assets$/).length).toBeLessThanOrEqual(2);
    await close();
  });

  it('keeps 415 a per-file failure (no retry) even when the error body is lost', async () => {
    const { trip, fake, run, close } = await setup();
    fake.on('POST', /^\/assets$/, brokenBody(415));
    const { json } = await run({ paths: [path.join(trip, 'day2')] });
    expect(json.status).toBe('done_with_errors');
    expect(fake.callsTo('POST', /^\/assets$/)).toHaveLength(1);
    await close();
  });

  it('dryRun applies the same local checks as a real run (bad sidecar → not counted, no album promised)', async () => {
    const { trip, run, close } = await setup();
    const outside = realpathSync.native(mkdtempSync(path.join(tmpdir(), 'imemory-sidecar-')));
    try {
      symlinkSync(outside, path.join(trip, 'day2', 'b.jpg.xmp'), 'junction');
    } catch {
      await close();
      return;
    }
    const { json } = await run({ paths: [path.join(trip, 'day2')], albumName: 'New', dryRun: true });
    expect(json.counts).toMatchObject({ wouldUpload: 0, failed: 1 });
    expect(json.status).toBe('done_with_errors');
    expect(json.album).not.toHaveProperty('willBeCreated');
    await close();
  });

  it('does not count an upload without a valid receipt as success', async () => {
    const { trip, fake, library, run, close } = await setup();
    fake.on('POST', /^\/assets$/, () => ({ status: 200, body: {} }));
    const { json } = await run({ paths: [path.join(trip, 'day2')] });
    expect(json.status).toBe('done_with_errors');
    expect(json.counts).toMatchObject({ uploaded: 0, failed: 1 });
    expect(json.failures[0].reason).toMatch(/no valid receipt/);
    expect(fake.callsTo('POST', /^\/assets$/)).toHaveLength(3);
    expect(library.uploadedNames).toEqual([]);
    await close();
  }, 15_000);

  it('retries when the response body breaks off after the headers arrived', async () => {
    const { trip, fake, library, run, close } = await setup();
    let failures = 1;
    fake.on('POST', /^\/assets$/, () => {
      if (failures > 0) {
        failures--;
        const broken = new ReadableStream({
          start: (controller) => controller.error(new Error('socket hang up')),
        });
        return { raw: broken, status: 201, headers: { 'content-type': 'application/json' } };
      }
      return FakeImmich.NEXT;
    });
    const { json } = await run({ paths: [path.join(trip, 'day2')] });
    expect(json.counts).toMatchObject({ uploaded: 1, failed: 0 });
    expect(library.uploadedNames).toEqual(['b.jpg']);
    await close();
  }, 10_000);

  it('reports album failures as done_with_errors with the asset IDs, so the agent does not say "all done"', async () => {
    const { trip, fake, run, close } = await setup();
    fake.on('PUT', /^\/albums\/[^/]+\/assets$/, ({ body }) =>
      (body as { ids: string[] }).ids.map((id) => ({ id, success: false, error: 'no_permission' })),
    );
    const { json } = await run({ paths: [path.join(trip, 'day2')], albumName: 'Summer' });
    expect(json.status).toBe('done_with_errors');
    expect(json.counts.failed).toBe(0);
    expect(json.album).toMatchObject({ added: 0, failed: 1 });
    expect(json.album.failures[0]).toMatchObject({ reason: 'no_permission' });
    expect(json.notes.join(' ')).toMatch(/could not be added to the album/);
    await close();
  });

  it('does not upload a photo whose sidecar exists but points outside the roots (a re-run could never add it later)', async () => {
    const { trip, library, run, close } = await setup();
    const outside = realpathSync.native(mkdtempSync(path.join(tmpdir(), 'imemory-sidecar-')));
    try {
      symlinkSync(outside, path.join(trip, 'day2', 'b.jpg.xmp'), 'junction');
    } catch {
      await close();
      return;
    }
    const { json } = await run({ paths: [path.join(trip, 'day2')] });
    expect(json.status).toBe('done_with_errors');
    expect(json.failures[0]).toMatchObject({ reason: expect.stringMatching(/sidecar .* outside the import roots/) });
    expect(library.uploadedNames).toEqual([]);
    await close();
  });

  it('starts only one job when two identical imports arrive at the same time', async () => {
    const { trip, fake, call, close } = await setup();
    const [first, second] = await Promise.all([
      call('import_local', { paths: [trip], albumName: 'Summer' }),
      call('import_local', { paths: [trip], albumName: 'Summer' }),
    ]);
    expect(first.json.jobId).toBe(second.json.jobId);
    expect([first.json.note, second.json.note].filter(Boolean)).toHaveLength(1);
    await waitDone(call, first.json.jobId);
    expect(fake.callsTo('POST', /^\/albums$/)).toHaveLength(1);
    await close();
  });

  it('fails a file that changes between hashing and upload, so a re-run picks up the new content', async () => {
    const { trip, fake, run, close } = await setup();
    const target = path.join(trip, 'day2', 'b.jpg');
    fake.on('POST', /^\/assets\/bulk-upload-check$/, ({ body }) => {
      writeFileSync(target, 'photo-3-edited');
      utimesSync(target, new Date(), new Date(Date.now() + 60_000));
      const { assets } = body as { assets: Array<{ id: string }> };
      return { results: assets.map(({ id }) => ({ id, action: 'accept' })) };
    });
    const { json } = await run({ paths: [path.join(trip, 'day2')] });
    expect(json.counts).toMatchObject({ uploaded: 0, failed: 1 });
    expect(json.failures[0].reason).toMatch(/changed/);
    await close();
  });

  it('returns the running job instead of starting a second identical import', async () => {
    const { trip, fake, call, close } = await setup();
    let release!: () => void;
    const gate = new Promise<void>((resolve) => (release = resolve));
    fake.on('POST', /^\/assets\/bulk-upload-check$/, async ({ body }) => {
      await gate;
      const { assets } = body as { assets: Array<{ id: string }> };
      return { results: assets.map(({ id }) => ({ id, action: 'accept' })) };
    });
    const first = await call('import_local', { paths: [trip] });
    expect(first.json.status).toBe('running');
    const second = await call('import_local', { paths: [trip] });
    expect(second.json.jobId).toBe(first.json.jobId);
    const different = await call('import_local', { paths: [path.join(trip, 'day2')] });
    expect(different.isError).toBe(true);
    const cancelled = await call('cancel_import', { jobId: first.json.jobId });
    release();
    const final = await waitDone(call, first.json.jobId);
    expect([cancelled.json.status, final.status]).toContain('cancelled');
    await close();
  }, 20_000);
});
