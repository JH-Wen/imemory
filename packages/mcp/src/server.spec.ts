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

describe('search', () => {
  it('search_smart always sends a structured filter (never the deprecated flat fields) and says it is top-N', async () => {
    const fake = new FakeImmich().on('POST', /^\/search\/smart$/, () => ({
      assets: { items: [asset(UUID(1))], count: 1, nextCursor: null },
    }));
    const { call, close } = await connect(testConfig(), fake);
    const { json } = await call('search_smart', { query: '海边的烟花', limit: 10 });
    const [request] = fake.callsTo('POST', /search\/smart/);
    expect(request.body).toEqual({ query: '海边的烟花', size: 10, withExif: true, filter: {} });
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

  it('truncates oversized results instead of flooding the agent context', async () => {
    const big = Array.from({ length: 200 }, (_, index) =>
      asset(UUID(index + 1), { originalFileName: `${'x'.repeat(400)}.jpg` }),
    );
    const fake = new FakeImmich().on('POST', /^\/search\/metadata$/, () => ({
      assets: { items: big, count: 200, nextCursor: null },
    }));
    const { call, close } = await connect(testConfig(), fake);
    const { json, result } = await call('search_metadata', { limit: 200 });
    const [text] = result.content;
    expect(text.type).toBe('text');
    expect(text.type === 'text' ? text.text.length : Infinity).toBeLessThanOrEqual(60_000);
    expect(json.truncated).toBe(true);
    expect(json.items.length).toBeLessThan(200);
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
    expect(fake.callsTo('PUT', /^\/assets$/)).toHaveLength(0);
    await close();
  });

  it('rejects rating 0 and capture times without an explicit offset', async () => {
    const { call, close } = await connect(testConfig(), new FakeImmich());
    expect((await call('update_assets', { ids: [UUID(1)], rating: 0 })).isError).toBe(true);
    expect((await call('update_assets', { ids: [UUID(1)], takenAt: '2025-08-12T19:30:00' })).isError).toBe(true);
    await close();
  });

  it('maps archived=true to the archive visibility', async () => {
    const fake = new FakeImmich().on('PUT', /^\/assets$/, () => {});
    const { call, close } = await connect(testConfig(), fake);
    await call('update_assets', { ids: [UUID(1)], archived: true, rating: null });
    expect(fake.callsTo('PUT', /^\/assets$/)[0].body).toEqual({ ids: [UUID(1)], visibility: 'archive', rating: null });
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

  it('shares as viewer unless editor is requested explicitly', async () => {
    const fake = new FakeImmich()
      .on('PUT', /^\/albums\/[^/]+\/users$/, () => album)
      .on('GET', /^\/users\/me$/, () => ({ id: UUID(7) }));
    const { call, close } = await connect(testConfig(), fake);
    const { json } = await call('album_share_users', { albumId: UUID(5), users: [{ userId: UUID(8) }] });
    expect(fake.callsTo('PUT', /users$/)[0].body).toEqual({ albumUsers: [{ userId: UUID(8), role: 'viewer' }] });
    expect(json.album).toMatchObject({ owner: 'Me', ownedByMe: true, members: [{ name: 'Mom', role: 'viewer' }] });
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
    expect(json).toEqual({ added: 1, alreadyInAlbum: 1, failed: { no_permission: [UUID(3)] } });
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
