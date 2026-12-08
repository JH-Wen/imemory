import { McpServer } from '@modelcontextprotocol/sdk/server/mcp.js';
import { createApi } from 'src/api.js';
import type { Config, Toolset } from 'src/config.js';
import { ImportManager } from 'src/import/manager.js';
import { registerAlbumTools, registerShareTools } from 'src/tools/albums.js';
import type { ToolContext } from 'src/tools/context.js';
import { registerCoreTools } from 'src/tools/core.js';
import { registerImportTools } from 'src/tools/import.js';
import { registerLinkTools } from 'src/tools/links.js';
import { registerOrganizeTools } from 'src/tools/organize.js';
import { registerSearchTools } from 'src/tools/search.js';
import { registerTrashTools } from 'src/tools/trash.js';
import { registerViewTools } from 'src/tools/view.js';

export const VERSION = '0.1.0';

const REGISTRARS: Record<Toolset, (ctx: ToolContext) => void> = {
  search: registerSearchTools,
  view: registerViewTools,
  organize: registerOrganizeTools,
  albums: registerAlbumTools,
  share: registerShareTools,
  links: registerLinkTools,
  trash: registerTrashTools,
  import: registerImportTools,
};

const INSTRUCTIONS = [
  "Tools for the user's iMemory photo library (a customized Immich server).",
  'Finding photos: search_smart finds photos by what is in them but returns only the top matches; ' +
    'search_metadata filters by exact conditions and pages through every match with nextCursor.',
  'Removing photos from an album (album_remove_assets) never deletes them; trash_assets moves them to the trash, which can be undone with restore_assets.',
  'Act only on IDs you got from these tools, and confirm with the user before bulk changes, sharing, or moving photos to the trash.',
  'If a call fails, whoami explains the connection, permissions and enabled tool groups.',
].join('\n');

export const createServer = (config: Config, baseFetch: typeof fetch = fetch) => {
  const server = new McpServer({ name: 'imemory', title: 'iMemory', version: VERSION }, { instructions: INSTRUCTIONS });
  const ctx: ToolContext = {
    server,
    config,
    api: createApi(config, baseFetch),
    imports: new ImportManager(config.importRoots),
    registered: new Map(),
  };

  registerCoreTools(ctx);
  for (const [toolset, register] of Object.entries(REGISTRARS) as Array<[Toolset, (ctx: ToolContext) => void]>) {
    if (config.toolsets.has(toolset)) {
      register(ctx);
    }
  }

  return { server, ctx };
};
