import { asset, connect, FakeImmich, testConfig, UUID } from 'src/test-utils.js';

const DEFAULT_TOOLS = [
  'whoami',
  'search_smart',
  'search_metadata',
  'get_asset',
  'find_people',
  'list_tags',
  'list_albums',
  'get_album',
  'view_assets',
  'update_assets',
  'tag_assets',
  'untag_assets',
  'create_album',
  'update_album',
  'album_add_assets',
  'album_remove_assets',
  'search_users',
  'album_share_users',
  'album_unshare_user',
  'trash_assets',
  'restore_assets',
];

describe('tool registration', () => {
  it('registers the default tool groups (no public links, no import without roots)', async () => {
    const { client, close } = await connect(testConfig(), new FakeImmich());
    const { tools } = await client.listTools();
    expect(tools.map((tool) => tool.name).toSorted()).toEqual(DEFAULT_TOOLS.toSorted());
    for (const tool of tools) {
      expect(tool.annotations?.readOnlyHint, tool.name).toBeTypeOf('boolean');
      expect(tool.annotations?.destructiveHint, tool.name).toBeTypeOf('boolean');
    }
    await close();
  });

  it('read-only mode exposes no tool that can change anything', async () => {
    const { client, close } = await connect(testConfig({ IMEMORY_MCP_READONLY: 'true' }), new FakeImmich());
    const { tools } = await client.listTools();
    expect(tools.every((tool) => tool.annotations?.readOnlyHint === true)).toBe(true);
    expect(tools.map((tool) => tool.name)).toContain('search_smart');
    await close();
  });

  it('still starts and lists tools when the server URL is missing, and explains the problem on call', async () => {
    const { client, call, close } = await connect(testConfig({ IMMICH_URL: '' }), new FakeImmich());
    expect((await client.listTools()).tools.length).toBeGreaterThan(0);
    const { isError, json } = await call('search_smart', { query: 'cat' });
    expect(isError).toBe(true);
    expect(json.error.message).toMatch(/IMMICH_URL/);
    await close();
  });
});

const DEFAULT_SCOPE = { trashedAt: { eq: null }, visibility: { in: ['timeline', 'archive'] } };

describe('search', () => {
  it('search_smart always sends a structured filter (never the deprecated flat fields) and says it is top-N', async () => {
    const fake = new FakeImmich().on('POST', /^\/search\/smart$/, () => ({
      assets: { items: [asset(UUID(1))], count: 1, nextCursor: null },
    }));
    const { call, close } = await connect(testConfig(), fake);
    const { json } = await call('search_smart', { query: '海边的烟花', limit: 10 });
    const [request] = fake.callsTo('POST', /search\/smart/);
    expect(request.body).toEqual({ query: '海边的烟花', size: 10, withExif: true, filter: DEFAULT_SCOPE });
    expect(json.kind).toBe('top-n');
    expect(json.items[0]).toMatchObject({
      id: UUID(1),
      city: 'Kyoto',
      takenAt: '2025-08-12T19:30:00',
      url: `http://nas.test:2283/photos/${UUID(1)}`,
    });
    expect(json.items[0]).not.toHaveProperty('latitude');
    await close();
  });

  it('excludes trashed and hidden assets by default (the structured filter would otherwise return them)', async () => {
    const fake = new FakeImmich().on('POST', /^\/search\/metadata$/, () => ({
      assets: { items: [], count: 0, nextCursor: null },
    }));
    const { call, close } = await connect(testConfig(), fake);
    await call('search_metadata', {});
    await call('search_metadata', { inTrash: true, visibility: 'archive' });
    const [plain, trash] = fake.callsTo('POST', /search\/metadata/).map((request) => (request.body as any).filter);
    expect(plain).toEqual(DEFAULT_SCOPE);
    expect(trash).toEqual({ trashedAt: { ne: null }, visibility: { eq: 'archive' } });
    await close();
  });

  it('escapes % and _ so "contains" never turns into a wildcard that matches unrelated photos', async () => {
    const fake = new FakeImmich().on('POST', /^\/search\/metadata$/, () => ({
      assets: { items: [], count: 0, nextCursor: null },
    }));
    const { call, close } = await connect(testConfig(), fake);
    await call('search_metadata', { fileName: 'IMG_1%', description: String.raw`a\b` });
    const { filter } = fake.callsTo('POST', /search\/metadata/)[0].body as any;
    expect(filter.originalFileName).toEqual({ like: String.raw`IMG\_1\%` });
    expect(filter.description).toEqual({ like: String.raw`a\\b` });
    await close();
  });

  it('escapes the 6 characters the server unaccents into LIKE metacharacters (＿ ％ ＼ ﹪ ﹨ ∖)', async () => {
    const fake = new FakeImmich().on('POST', /^\/search\/metadata$/, () => ({
      assets: { items: [], count: 0, nextCursor: null },
    }));
    const { call, close } = await connect(testConfig(), fake);
    await call('search_metadata', { fileName: '＿％＼﹪﹨∖' });
    const { filter } = fake.callsTo('POST', /search\/metadata/)[0].body as any;
    expect(filter.originalFileName).toEqual({ like: String.raw`\_\%\\\%\\\\` });
    await close();
  });

  it('leaves every other character untouched, so a literal match such as ① is still found', async () => {
    const fake = new FakeImmich().on('POST', /^\/search\/metadata$/, () => ({
      assets: { items: [], count: 0, nextCursor: null },
    }));
    const { call, close } = await connect(testConfig(), fake);
    await call('search_metadata', { fileName: 'IMG_①ｶ' });
    const { filter } = fake.callsTo('POST', /search\/metadata/)[0].body as any;
    expect(filter.originalFileName).toEqual({ like: String.raw`IMG\_①ｶ` });
    await close();
  });

  it('still searches for a combining mark the server keeps (e.g. the Japanese voiced sound mark U+3099)', async () => {
    const fake = new FakeImmich().on('POST', /^\/search\/metadata$/, () => ({
      assets: { items: [], count: 0, nextCursor: null },
    }));
    const { call, close } = await connect(testConfig(), fake);
    const { isError } = await call('search_metadata', { fileName: '゙' });
    expect(isError).toBe(false);
    expect((fake.callsTo('POST', /search\/metadata/)[0].body as any).filter.originalFileName).toEqual({ like: '゙' });
    await close();
  });

  it.each([
    ['fileName', '́'],
    ['description', '⃝̀'],
  ])(
    'refuses a %s made only of combining marks (the server deletes them and would match the whole library)',
    async (field, value) => {
      const fake = new FakeImmich();
      const { call, close } = await connect(testConfig(), fake);
      const { isError, json } = await call('search_metadata', { [field]: value });
      expect(isError).toBe(true);
      expect(json.error.message).toMatch(/no searchable characters/);
      expect(fake.calls).toHaveLength(0);
      await close();
    },
  );

  it('drops results that do not literally contain the text (defense in depth against other folded wildcards)', async () => {
    const fake = new FakeImmich().on('POST', /^\/search\/metadata$/, () => ({
      assets: {
        items: [asset(UUID(1), { originalFileName: 'IMG_0001.JPG' }), asset(UUID(2), { originalFileName: 'café.jpg' })],
        count: 2,
        nextCursor: 'more',
      },
    }));
    const { call, close } = await connect(testConfig(), fake);
    const { json } = await call('search_metadata', { fileName: 'CAFE' });
    expect(json.items.map((item: any) => item.id)).toEqual([UUID(2)]);
    expect(json).toMatchObject({ droppedNonMatching: 1, nextCursor: 'more', complete: false });
    await close();
  });

  it('search_metadata maps filters, passes the cursor through and reports completeness', async () => {
    const fake = new FakeImmich().on('POST', /^\/search\/metadata$/, () => ({
      assets: { items: [asset(UUID(2))], count: 1, nextCursor: 'next-page', total: 1 },
    }));
    const { call, close } = await connect(testConfig(), fake);
    const { json } = await call('search_metadata', {
      takenAfter: '2025-08-01',
      takenBefore: '2025-09-01',
      fileName: '花火',
      favorite: true,
      cursor: 'page-2',
    });
    const [request] = fake.callsTo('POST', /search\/metadata/);
    expect(request.body).toMatchObject({
      cursor: 'page-2',
      filter: {
        takenAt: { gte: '2025-08-01T00:00:00.000Z', lt: '2025-09-01T00:00:00.000Z' },
        originalFileName: { like: '花火' },
        isFavorite: { eq: true },
      },
    });
    expect(request.body).not.toHaveProperty('page');
    expect(json).toMatchObject({ nextCursor: 'next-page', complete: false });
    expect(json).not.toHaveProperty('total');
    await close();
  });

  const bigPage = (nextCursor: string | null) => ({
    assets: {
      items: Array.from({ length: 200 }, (_, index) =>
        asset(UUID(index + 1), { originalFileName: `${'x'.repeat(400)}.jpg` }),
      ),
      count: 200,
      nextCursor,
    },
  });

  it.each([
    ['the last page', null],
    ['a middle page', 'next'],
  ])(
    'never drops items from %s of a paginated result (the cursor would skip them forever); asks for a smaller limit instead',
    async (_, nextCursor) => {
      const fake = new FakeImmich().on('POST', /^\/search\/metadata$/, () => bigPage(nextCursor));
      const { call, close } = await connect(testConfig(), fake);
      const { json, isError } = await call('search_metadata', { limit: 200, cursor: 'page-3' });
      expect(isError).toBe(true);
      expect(json).not.toHaveProperty('items');
      expect(json).not.toHaveProperty('complete');
      expect(json.error.suggestedLimit).toBeGreaterThan(0);
      expect(json.error.suggestedLimit).toBeLessThan(200);
      expect(json.error.message).toMatch(/same cursor/);
      await close();
    },
  );

  it('gives a terminal (non-retryable) error when even one item per page is too large', async () => {
    const fake = new FakeImmich().on('POST', /^\/search\/metadata$/, () => ({
      assets: {
        items: [asset(UUID(1), { originalFileName: `${'z'.repeat(70_000)}.jpg` })],
        count: 1,
        nextCursor: null,
      },
    }));
    const { call, close } = await connect(testConfig(), fake);
    const { json, isError } = await call('search_metadata', { limit: 1 });
    expect(isError).toBe(true);
    expect(json.error.retryable).toBe(false);
    await close();
  });

  it('truncates oversized non-paginated lists instead of flooding the agent context', async () => {
    const tags = Array.from({ length: 2000 }, (_, index) => ({
      id: UUID(index + 1),
      value: `tag-${'y'.repeat(50)}-${index}`,
    }));
    const fake = new FakeImmich().on('GET', /^\/tags$/, () => tags);
    const { call, close } = await connect(testConfig(), fake);
    const { json, result } = await call('list_tags');
    const [text] = result.content;
    expect(text.type === 'text' ? text.text.length : Infinity).toBeLessThanOrEqual(60_000);
    expect(json.truncated).toBe(true);
    expect(json.tags.length).toBeLessThan(2000);
    await close();
  });
});

describe('errors', () => {
  it('turns a missing-permission 403 into an actionable error result', async () => {
    const fake = new FakeImmich().on('POST', /^\/search\/smart$/, () => ({
      status: 403,
      body: { message: 'Missing required permission: asset.read', statusCode: 403 },
    }));
    const { call, close } = await connect(testConfig(), fake);
    const { isError, json } = await call('search_smart', { query: 'cat' });
    expect(isError).toBe(true);
    expect(json.error).toMatchObject({ action: 'search_smart', status: 403, retryable: false });
    expect(json.error.message).toMatch(/API key/);
    await close();
  });

  it('reports a non-JSON reply (proxy / login page) as a configuration problem', async () => {
    const fake = new FakeImmich().on('POST', /^\/search\/smart$/, () => ({
      raw: '<html>login</html>',
      headers: { 'content-type': 'text/html' },
    }));
    const { call, close } = await connect(testConfig(), fake);
    const { isError, json } = await call('search_smart', { query: 'cat' });
    expect(isError).toBe(true);
    expect(json.error.message).toMatch(/IMMICH_URL/);
    await close();
  });
});

describe('organize', () => {
  it('refuses to write one description over many photos', async () => {
    const fake = new FakeImmich();
    const { call, close } = await connect(testConfig(), fake);
    const { isError } = await call('update_assets', { ids: [UUID(1), UUID(2)], description: 'same text' });
    expect(isError).toBe(true);
    expect(fake.callsTo('PATCH', /^\/assets$/)).toHaveLength(0);
    await close();
  });

  it('rejects rating 0 and capture times without an explicit offset', async () => {
    const { call, close } = await connect(testConfig(), new FakeImmich());
    expect((await call('update_assets', { ids: [UUID(1)], rating: 0 })).isError).toBe(true);
    expect((await call('update_assets', { ids: [UUID(1)], takenAt: '2025-08-12T19:30:00' })).isError).toBe(true);
    await close();
  });

  it('maps archived=true to the archive visibility', async () => {
    const fake = new FakeImmich().on('PATCH', /^\/assets$/, () => {});
    const { call, close } = await connect(testConfig(), fake);
    await call('update_assets', { ids: [UUID(1)], archived: true, rating: null });
    expect(fake.callsTo('PATCH', /^\/assets$/)[0].body).toEqual({
      ids: [UUID(1)],
      visibility: 'archive',
      rating: null,
    });
    await close();
  });
});

describe('trash', () => {
  const trashConfig = (enabled: boolean, days: number) => () => ({ trash: { enabled, days } });

  it.each([
    ['disabled', false, 30],
    ['zero-day retention', true, 0],
  ])(
    'refuses (and deletes nothing) when the trash is %s, because deletion would be permanent',
    async (_, enabled, days) => {
      const fake = new FakeImmich()
        .on('GET', /^\/config$/, trashConfig(enabled, days))
        .on('DELETE', /^\/assets$/, () => {});
      const { call, close } = await connect(testConfig(), fake);
      const { isError, json } = await call('trash_assets', { ids: [UUID(1)] });
      expect(isError).toBe(true);
      expect(json.error.message).toMatch(/permanent/);
      expect(fake.callsTo('DELETE', /^\/assets$/)).toHaveLength(0);
      await close();
    },
  );

  it.each([
    ['days missing', { enabled: true }],
    ['days as a string', { enabled: true, days: '30' }],
    ['enabled as a string', { enabled: 'true', days: 30 }],
    ['no trash section at all', undefined],
  ])('refuses (and deletes nothing) when the trash settings are malformed: %s', async (_, trash) => {
    const fake = new FakeImmich().on('GET', /^\/config$/, () => ({ trash })).on('DELETE', /^\/assets$/, () => {});
    const { call, close } = await connect(testConfig(), fake);
    expect((await call('trash_assets', { ids: [UUID(1)] })).isError).toBe(true);
    expect(fake.callsTo('DELETE', /^\/assets$/)).toHaveLength(0);
    await close();
  });

  it('refuses when the trash settings cannot be read', async () => {
    const fake = new FakeImmich()
      .on('GET', /^\/config$/, () => ({
        status: 403,
        body: { message: 'Missing required permission: userConfig.read' },
      }))
      .on('DELETE', /^\/assets$/, () => {});
    const { call, close } = await connect(testConfig(), fake);
    expect((await call('trash_assets', { ids: [UUID(1)] })).isError).toBe(true);
    expect(fake.callsTo('DELETE', /^\/assets$/)).toHaveLength(0);
    await close();
  });

  it('moves to trash with force=false when the trash is enabled', async () => {
    const fake = new FakeImmich().on('GET', /^\/config$/, trashConfig(true, 30)).on('DELETE', /^\/assets$/, () => {});
    const { call, close } = await connect(testConfig(), fake);
    const { json } = await call('trash_assets', { ids: [UUID(1)] });
    expect(fake.callsTo('DELETE', /^\/assets$/)[0].body).toEqual({ ids: [UUID(1)], force: false });
    expect(json).toMatchObject({ trashed: 1, restorableForDays: 30 });
    await close();
  });
});

describe('public links', () => {
  const link = (overrides: Record<string, unknown> = {}) => ({
    id: UUID(9),
    key: 'SECRET-KEY',
    password: 'hunter2',
    slug: null,
    type: 'ALBUM',
    album: { id: UUID(5), albumName: 'Kyoto' },
    assets: [],
    allowDownload: false,
    allowUpload: false,
    showMetadata: false,
    expiresAt: '2026-12-15T00:00:00.000Z',
    createdAt: '2026-12-08T00:00:00.000Z',
    description: null,
    userId: UUID(7),
    ...overrides,
  });

  it('is off unless enabled explicitly', async () => {
    const { client, close } = await connect(testConfig(), new FakeImmich());
    expect((await client.listTools()).tools.map((tool) => tool.name)).not.toContain('create_shared_link');
    await close();
  });

  it('creates links with conservative defaults instead of the server defaults (upload on, no expiry)', async () => {
    const fake = new FakeImmich()
      .on('POST', /^\/shared-links$/, () => link())
      .on('GET', /^\/server\/config$/, () => ({ externalDomain: '' }));
    const { call, close } = await connect(testConfig({ IMEMORY_MCP_TOOLSETS: 'links' }), fake);
    const before = Date.now();
    const { json } = await call('create_shared_link', { albumId: UUID(5) });
    const body = fake.callsTo('POST', /^\/shared-links$/)[0].body as Record<string, unknown>;
    expect(body).toMatchObject({ type: 'ALBUM', allowUpload: false, allowDownload: false, showMetadata: false });
    const expires = Date.parse(body.expiresAt as string);
    expect(expires - before).toBeGreaterThan(6.9 * 86_400_000);
    expect(expires - before).toBeLessThan(7.1 * 86_400_000);
    expect(json.url).toBe('http://nas.test:2283/share/SECRET-KEY');
    expect(JSON.stringify(json)).not.toContain('hunter2');
    await close();
  });

  it('rejects allowDownload without showMetadata (the server would silently turn download off)', async () => {
    const fake = new FakeImmich().on('POST', /^\/shared-links$/, () => link());
    const { call, close } = await connect(testConfig({ IMEMORY_MCP_TOOLSETS: 'links' }), fake);
    expect((await call('create_shared_link', { albumId: UUID(5), allowDownload: true })).isError).toBe(true);
    expect(fake.callsTo('POST', /^\/shared-links$/)).toHaveLength(0);
    await close();
  });

  it('never lists the link key or password', async () => {
    const fake = new FakeImmich().on('GET', /^\/shared-links$/, () => [link()]);
    const { result, close } = await connect(testConfig({ IMEMORY_MCP_TOOLSETS: 'links' }), fake).then(
      async (session) => ({
        ...session,
        result: await session.call('list_shared_links'),
      }),
    );
    const text = JSON.stringify(result.json);
    expect(text).not.toContain('SECRET-KEY');
    expect(text).not.toContain('hunter2');
    expect(result.json.links[0]).toMatchObject({ passwordProtected: true, target: { album: { name: 'Kyoto' } } });
    await close();
  });
});

describe('albums and sharing', () => {
  const album = {
    id: UUID(5),
    albumName: 'Kyoto',
    description: '',
    assetCount: 3,
    shared: true,
    hasSharedLink: false,
    albumUsers: [
      { role: 'owner', user: { id: UUID(7), name: 'Me', email: 'me@test' } },
      { role: 'viewer', user: { id: UUID(8), name: 'Mom', email: 'mom@test' } },
    ],
  };

  const ownerOnly = { ...album, shared: false, albumUsers: [album.albumUsers[0]] };

  it('shares as viewer unless editor is requested explicitly', async () => {
    let current = ownerOnly;
    const fake = new FakeImmich()
      .on('GET', /^\/albums\/[^/]+$/, () => current)
      .on('PUT', /^\/albums\/[^/]+\/users$/, () => {
        current = album;
        return album;
      })
      .on('GET', /^\/users\/me$/, () => ({ id: UUID(7) }));
    const { call, close } = await connect(testConfig(), fake);
    const { json } = await call('album_share_users', { albumId: UUID(5), users: [{ userId: UUID(8) }] });
    expect(fake.callsTo('PUT', /users$/)[0].body).toEqual({ albumUsers: [{ userId: UUID(8), role: 'viewer' }] });
    expect(json.results).toEqual([{ userId: UUID(8), role: 'viewer', result: 'added' }]);
    expect(json.album).toMatchObject({ owner: 'Me', ownedByMe: true, members: [{ name: 'Mom', role: 'viewer' }] });
    await close();
  });

  it('changes the role of an existing member (the server add call would silently keep the old role)', async () => {
    const asEditor = {
      ...album,
      albumUsers: [album.albumUsers[0], { ...album.albumUsers[1], role: 'editor' }],
    };
    let current: any = asEditor;
    const fake = new FakeImmich()
      .on('GET', /^\/albums\/[^/]+$/, () => current)
      .on('PUT', /^\/albums\/[^/]+\/user\/[^/]+$/, () => {
        current = album;
      })
      .on('PUT', /^\/albums\/[^/]+\/users$/, () => asEditor);
    const { call, close } = await connect(testConfig(), fake);
    const { json } = await call('album_share_users', {
      albumId: UUID(5),
      users: [{ userId: UUID(8), role: 'viewer' }],
    });
    expect(fake.callsTo('PUT', /\/users$/)).toHaveLength(0);
    expect(fake.callsTo('PUT', /\/user\//)[0].body).toEqual({ role: 'viewer' });
    expect(json.results[0].result).toMatch(/roleChanged \(was editor\)/);
    await close();
  });

  it('rejects the same user twice in one call before changing anything', async () => {
    const fake = new FakeImmich().on('GET', /^\/albums\/[^/]+$/, () => ownerOnly);
    const { call, close } = await connect(testConfig(), fake);
    const { isError } = await call('album_share_users', {
      albumId: UUID(5),
      users: [
        { userId: UUID(8), role: 'editor' },
        { userId: UUID(8), role: 'viewer' },
      ],
    });
    expect(isError).toBe(true);
    expect(fake.calls).toHaveLength(0);
    await close();
  });

  // 这两条必须用含 a–f 的 UUID：UUID(n) 全是数字，转大写后不变，测不到大小写处理
  const LETTER_ID = 'abcdef12-3456-4abc-8def-0123456789ab';

  it('treats the same UUID in different letter case as the same user', async () => {
    const fake = new FakeImmich().on('GET', /^\/albums\/[^/]+$/, () => ownerOnly);
    const { call, close } = await connect(testConfig(), fake);
    const { isError } = await call('album_share_users', {
      albumId: UUID(5),
      users: [{ userId: LETTER_ID.toUpperCase(), role: 'editor' }, { userId: LETTER_ID }],
    });
    expect(isError).toBe(true);
    expect(fake.calls).toHaveLength(0);
    await close();
  });

  it('does not report an upper-case user ID as failed when the server lists the member in lower case', async () => {
    const withLetterMember = {
      ...album,
      albumUsers: [album.albumUsers[0], { role: 'viewer', user: { id: LETTER_ID, name: 'Dad', email: 'dad@test' } }],
    };
    let current: any = ownerOnly;
    const fake = new FakeImmich()
      .on('GET', /^\/albums\/[^/]+$/, () => current)
      .on('PUT', /^\/albums\/[^/]+\/users$/, () => {
        current = withLetterMember;
        return withLetterMember;
      });
    const { call, close } = await connect(testConfig(), fake);
    const upper = LETTER_ID.toUpperCase();
    expect(upper).not.toBe(LETTER_ID);
    const { json } = await call('album_share_users', { albumId: UUID(5), users: [{ userId: upper }] });
    expect(fake.callsTo('PUT', /users$/)[0].body).toEqual({ albumUsers: [{ userId: LETTER_ID, role: 'viewer' }] });
    expect(json.failed).toBe(0);
    expect(json.results[0]).toMatchObject({ userId: LETTER_ID, result: 'added' });
    await close();
  });

  it('trusts the actual membership when a write reports an error but was applied (lost response)', async () => {
    let current: any = ownerOnly;
    const fake = new FakeImmich()
      .on('GET', /^\/albums\/[^/]+$/, () => current)
      .on('PUT', /^\/albums\/[^/]+\/users$/, () => {
        current = album;
        return { status: 502, body: { message: 'bad gateway' } };
      });
    const { call, close } = await connect(testConfig(), fake);
    const { json } = await call('album_share_users', { albumId: UUID(5), users: [{ userId: UUID(8) }] });
    expect(json.failed).toBe(0);
    expect(json.results[0].result).toMatch(/applied/);
    await close();
  });

  it('keeps the per-user results and says they are unverified when the final re-read fails', async () => {
    let reads = 0;
    const fake = new FakeImmich()
      .on('GET', /^\/albums\/[^/]+$/, () => (reads++ === 0 ? ownerOnly : { status: 503, body: { message: 'busy' } }))
      .on('PUT', /^\/albums\/[^/]+\/users$/, () => album);
    const { call, close } = await connect(testConfig(), fake);
    const { json, isError } = await call('album_share_users', { albumId: UUID(5), users: [{ userId: UUID(8) }] });
    expect(isError).toBe(false);
    expect(json.results).toEqual([{ userId: UUID(8), role: 'viewer', result: 'added' }]);
    expect(json.unverified).toMatch(/get_album/);
    await close();
  });

  it('reports per-user results when only some users can be added', async () => {
    let current: any = ownerOnly;
    const fake = new FakeImmich()
      .on('GET', /^\/albums\/[^/]+$/, () => current)
      .on('PUT', /^\/albums\/[^/]+\/users$/, ({ body }) => {
        if ((body as any).albumUsers[0].userId === UUID(9)) {
          return { status: 400, body: { message: 'Invalid user' } };
        }
        current = album;
        return album;
      });
    const { call, close } = await connect(testConfig(), fake);
    const { json, isError } = await call('album_share_users', {
      albumId: UUID(5),
      users: [{ userId: UUID(8) }, { userId: UUID(9) }],
    });
    expect(isError).toBe(false);
    expect(json.failed).toBe(1);
    expect(json.results.map((item: any) => item.result)).toEqual(['added', 'failed']);
    expect(json.results[1].error).toMatch(/Invalid user/);
    await close();
  });

  it('reports photos already in the album separately from real failures', async () => {
    const fake = new FakeImmich().on('PUT', /^\/albums\/[^/]+\/assets$/, () => [
      { id: UUID(1), success: true },
      { id: UUID(2), success: false, error: 'duplicate' },
      { id: UUID(3), success: false, error: 'no_permission' },
    ]);
    const { call, close } = await connect(testConfig(), fake);
    const { json } = await call('album_add_assets', { albumId: UUID(5), ids: [UUID(1), UUID(2), UUID(3)] });
    expect(json).toEqual({ added: 1, alreadyInAlbum: 1, failed: { no_permission: { count: 1, ids: [UUID(3)] } } });
    await close();
  });

  it('lists only a bounded sample of failed IDs (with the full count) for large batches', async () => {
    const ids = Array.from({ length: 300 }, (_, index) => UUID(index + 1));
    const fake = new FakeImmich().on('PUT', /^\/albums\/[^/]+\/assets$/, () =>
      ids.map((id) => ({ id, success: false, error: 'no_permission' })),
    );
    const { call, close } = await connect(testConfig(), fake);
    const { json } = await call('album_add_assets', { albumId: UUID(5), ids });
    expect(json.failed.no_permission.count).toBe(300);
    expect(json.failed.no_permission.ids).toHaveLength(20);
    await close();
  });
});

describe('tags', () => {
  it('reports per tag how many photos were newly tagged, already tagged, or refused', async () => {
    const fake = new FakeImmich()
      .on('PUT', /^\/tags$/, () => [
        { id: UUID(41), value: 'Travel' },
        { id: UUID(42), value: 'Travel/Japan' },
      ])
      .on('PUT', /^\/tags\/[^/]+\/assets$/, ({ path: requestPath }) =>
        requestPath.includes(UUID(41))
          ? [
              { id: UUID(1), success: true },
              { id: UUID(2), success: false, error: 'duplicate' },
            ]
          : [
              { id: UUID(1), success: true },
              { id: UUID(2), success: false, error: 'no_permission' },
            ],
      );
    const { call, close } = await connect(testConfig(), fake);
    const { json } = await call('tag_assets', { ids: [UUID(1), UUID(2)], tags: ['Travel', 'Travel/Japan'] });
    expect(json.tags).toEqual([
      { id: UUID(41), name: 'Travel', tagged: 1, alreadyTagged: 1 },
      {
        id: UUID(42),
        name: 'Travel/Japan',
        tagged: 1,
        alreadyTagged: 0,
        failed: { no_permission: { count: 1, ids: [UUID(2)] } },
      },
    ]);
    // 逐资产失败（no_permission）也要反映到汇总里，already-tagged（duplicate）不算
    expect(json.tagsWithErrors).toBe(1);
    await close();
  });

  it('keeps going after one tag fails, so the results of the tags that were applied are not lost', async () => {
    const fake = new FakeImmich()
      .on('PUT', /^\/tags$/, () => [
        { id: UUID(41), value: 'A' },
        { id: UUID(42), value: 'B' },
        { id: UUID(43), value: 'C' },
      ])
      .on('PUT', /^\/tags\/[^/]+\/assets$/, ({ path: requestPath }) =>
        requestPath.includes(UUID(42)) ? { status: 503, body: { message: 'busy' } } : [{ id: UUID(1), success: true }],
      );
    const { call, close } = await connect(testConfig(), fake);
    const { json, isError } = await call('tag_assets', { ids: [UUID(1)], tags: ['A', 'B', 'C'] });
    expect(isError).toBe(false);
    expect(json.tagsWithErrors).toBe(1);
    expect(json.tags.map((tag: any) => tag.tagged ?? tag.error)).toEqual([1, expect.stringMatching(/503/), 1]);
    expect(json.tags[1].retryable).toBe(true);
    await close();
  });
});

describe('view', () => {
  it('stops adding images before the whole message gets too large for the client, and lists what was not sent', async () => {
    const jpeg = new Uint8Array(2.5 * 1024 * 1024);
    const fake = new FakeImmich().on('GET', /^\/assets\/[^/]+\/thumbnail$/, () => ({
      raw: jpeg,
      headers: { 'content-type': 'image/jpeg' },
    }));
    const { call, close } = await connect(testConfig(), fake);
    const { result } = await call('view_assets', { ids: [UUID(1), UUID(2), UUID(3)], size: 'preview' });
    const images = result.content.filter((item) => item.type === 'image');
    const encoded = images.reduce((sum, item) => sum + (item.type === 'image' ? item.data.length : 0), 0);
    expect(images.length).toBeGreaterThanOrEqual(1);
    expect(images.length).toBeLessThan(3);
    expect(encoded).toBeLessThanOrEqual(6 * 1024 * 1024);
    const note = result.content.at(-1);
    expect(note?.type === 'text' && note.text).toMatch(new RegExp(`Not sent.*${UUID(3)}`));
    await close();
  });
});

describe('whoami', () => {
  it('answers with what it could get even when the key lacks user.read', async () => {
    const fake = new FakeImmich()
      .on('GET', /^\/server\/version$/, () => ({ major: 3, minor: 4, patch: 2 }))
      .on('GET', /^\/users\/me$/, () => ({ status: 403, body: { message: 'Missing required permission: user.read' } }))
      .on('GET', /^\/api-keys\/me$/, () => ({ name: 'agent', permissions: ['asset.read'] }));
    const { call, close } = await connect(testConfig(), fake);
    const { json, isError } = await call('whoami');
    expect(isError).toBe(false);
    expect(json).toMatchObject({ version: '3.4.2', apiKey: { permissions: ['asset.read'] } });
    expect(json.user.unavailable).toMatch(/user.read/);
    expect(json.disabledToolsets).toContainEqual({
      toolset: 'import',
      reason: 'set IMEMORY_MCP_IMPORT_ROOTS to enable',
    });
    await close();
  });
});
