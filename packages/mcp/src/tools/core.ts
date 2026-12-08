import { getMyApiKey, getMyUser, getServerVersion } from '@immich/sdk';
import { describeError, errorResult } from 'src/api.js';
import { TOOLSETS } from 'src/config.js';
import { jsonResult } from 'src/format.js';
import { READ, type ToolContext } from 'src/tools/context.js';

const settle = async <T>(promise: Promise<T>) => {
  try {
    return { value: await promise };
  } catch (error) {
    return { error: describeError(error).message };
  }
};

/** whoami 不依赖 api 也能回答：配置有问题时把问题本身告诉 agent */
export const registerCoreTools = (ctx: ToolContext) => {
  ctx.registered.set('whoami', 'core');
  ctx.server.registerTool(
    'whoami',
    {
      title: 'Connection info',
      description:
        'Check the connection to iMemory: server version, the signed-in user, the API key permissions, and which tool groups are enabled in this MCP server. Call this first when something fails.',
      inputSchema: {},
      annotations: { title: 'Connection info', ...READ, openWorldHint: false },
    },
    async () => {
      const { config, api } = ctx;
      const enabledToolsets = TOOLSETS.filter((toolset) => config.toolsets.has(toolset));
      const disabled = TOOLSETS.filter((toolset) => !config.toolsets.has(toolset)).map((toolset) => ({
        toolset,
        reason: config.readonly
          ? 'IMEMORY_MCP_READONLY is on'
          : toolset === 'import' && config.importRoots.length === 0
            ? 'set IMEMORY_MCP_IMPORT_ROOTS to enable'
            : 'not listed in IMEMORY_MCP_TOOLSETS',
      }));
      const local = {
        readonly: config.readonly,
        enabledToolsets,
        disabledToolsets: disabled,
        importRoots: config.importRoots.length > 0 ? config.importRoots : undefined,
        configWarnings: config.warnings.length > 0 ? config.warnings : undefined,
      };
      if (!api) {
        return errorResult('whoami', new Error(config.configError ?? 'iMemory connection is not configured'));
      }
      const [version, user, key] = await Promise.all([
        settle(getServerVersion(api.opts)),
        settle(getMyUser(api.opts)),
        settle(getMyApiKey(api.opts)),
      ]);
      return jsonResult({
        server: api.webBase,
        version: version.value
          ? `${version.value.major}.${version.value.minor}.${version.value.patch}`
          : { unavailable: version.error },
        user: user.value
          ? { id: user.value.id, name: user.value.name, email: user.value.email }
          : { unavailable: user.error },
        apiKey: key.value
          ? {
              name: key.value.name,
              permissions: key.value.permissions.includes('all' as never) ? 'all (full access)' : key.value.permissions,
            }
          : { unavailable: key.error },
        ...local,
      });
    },
  );
};
