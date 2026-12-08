import { mkdirSync, mkdtempSync, realpathSync } from 'node:fs';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { isInsideRoots, loadConfig, normalizeUrl } from 'src/config.js';

describe('normalizeUrl', () => {
  it.each([
    ['http://nas:2283', 'http://nas:2283'],
    ['http://nas:2283/', 'http://nas:2283'],
    ['http://nas:2283/api', 'http://nas:2283'],
    ['http://nas:2283/api/', 'http://nas:2283'],
    ['https://example.com/immich/api', 'https://example.com/immich'],
  ])('%s -> web %s, api under /api (photo links must not contain /api)', (input, web) => {
    expect(normalizeUrl(input)).toEqual({ webBase: web, apiBase: `${web}/api` });
  });

  it('rejects non-http schemes', () => {
    expect(() => normalizeUrl('ftp://nas')).toThrow();
  });
});

describe('loadConfig', () => {
  const base = { IMMICH_URL: 'http://nas:2283', IMMICH_API_KEY: 'k' };

  it('leaves public links off by default (a created link URL cannot be taken back)', () => {
    const config = loadConfig(base);
    expect(config.toolsets.has('links')).toBe(false);
    expect(config.toolsets.has('trash')).toBe(true);
  });

  it('only enables import when import roots are configured', () => {
    expect(loadConfig(base).toolsets.has('import')).toBe(false);
    const root = mkdtempSync(path.join(tmpdir(), 'imemory-mcp-'));
    const config = loadConfig({ ...base, IMEMORY_MCP_IMPORT_ROOTS: root });
    expect(config.toolsets.has('import')).toBe(true);
    expect(config.importRoots).toEqual([realpathSync.native(root)]);
  });

  it('read-only mode keeps only search and view, even if TOOLSETS asks for more', () => {
    const config = loadConfig({ ...base, IMEMORY_MCP_READONLY: '1', IMEMORY_MCP_TOOLSETS: 'all' });
    expect([...config.toolsets].toSorted()).toEqual(['search', 'view']);
  });

  it('TOOLSETS=all enables links', () => {
    expect(loadConfig({ ...base, IMEMORY_MCP_TOOLSETS: 'all' }).toolsets.has('links')).toBe(true);
  });

  it('warns about unknown toolsets and relative import roots instead of failing', () => {
    const config = loadConfig({
      ...base,
      IMEMORY_MCP_TOOLSETS: 'search,bogus',
      IMEMORY_MCP_IMPORT_ROOTS: 'relative/dir',
    });
    expect(config.warnings.join('\n')).toMatch(/bogus/);
    expect(config.warnings.join('\n')).toMatch(/absolute/);
  });

  it('reports a config error (instead of crashing) when the URL or key is missing', () => {
    expect(loadConfig({}).configError).toMatch(/IMMICH_URL/);
    expect(loadConfig({ IMMICH_URL: 'not a url', IMMICH_API_KEY: 'k' }).configError).toMatch(/Invalid IMMICH_URL/);
  });
});

describe('isInsideRoots', () => {
  const root = mkdtempSync(path.join(tmpdir(), 'imemory-roots-'));
  const photos = path.join(root, 'Photos');
  mkdirSync(photos);

  it('accepts the root itself and its descendants', () => {
    expect(isInsideRoots(photos, [photos])).toBe(true);
    expect(isInsideRoots(path.join(photos, 'a', 'b.jpg'), [photos])).toBe(true);
  });

  it('compares real paths exactly: a sibling that differs only in case is not inside (case-sensitive folders on Windows)', () => {
    expect(isInsideRoots(path.join(root, 'photos', 'a.jpg'), [photos])).toBe(false);
  });

  it('rejects a sibling sharing the same prefix (Photos2 is not inside Photos)', () => {
    expect(isInsideRoots(`${photos}2${path.sep}x.jpg`, [photos])).toBe(false);
    expect(isInsideRoots(root, [photos])).toBe(false);
  });
});
