import { StdioServerTransport } from '@modelcontextprotocol/sdk/server/stdio.js';
import { loadConfig } from 'src/config.js';
import { createServer, VERSION } from 'src/server.js';

// stdio 模式下 stdout 是 MCP 协议通道，任何日志都只能写 stderr
const writeLog = (message: string) => {
  process.stderr.write(`[imemory-mcp] ${message}\n`);
};

const [major] = process.versions.node.split('.').map(Number);
if (major < 22) {
  writeLog(`Node.js 22 or newer is required, but this is ${process.version}`);
  process.exit(1);
}

if (process.argv.includes('--version')) {
  process.stderr.write(`${VERSION}\n`);
  process.exit(0);
}

const config = loadConfig();
for (const warning of config.warnings) {
  writeLog(`warning: ${warning}`);
}
if (config.configError) {
  writeLog(`warning: ${config.configError}`);
}

const { server, ctx } = createServer(config);
await server.connect(new StdioServerTransport());
writeLog(
  `ready (${ctx.registered.size} tools${config.readonly ? ', read-only' : ''}${config.webBase ? `, ${config.webBase}` : ''})`,
);
