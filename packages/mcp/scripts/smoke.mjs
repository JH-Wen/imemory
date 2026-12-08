// 产物冒烟测试：把 dist/imemory-mcp.mjs 单独拷到一个没有 node_modules 的空目录，
// 用真正的 stdio MCP 客户端拉起它，走一遍 initialize → tools/list → tools/call。
// 证明单文件产物可以拷到别的机器上直接运行，且 stdout 上只有协议消息（任何日志混进 stdout 都会让客户端解析失败）。
// IMMICH_URL 指向一个不存在的地址：验证 NAS 离线时仍能握手、列工具，并在调用时返回清楚的错误。
import { Client } from '@modelcontextprotocol/sdk/client/index.js';
import { StdioClientTransport } from '@modelcontextprotocol/sdk/client/stdio.js';
import { copyFileSync, mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const bundle = path.join(here, '..', 'dist', 'imemory-mcp.mjs');
const dir = mkdtempSync(path.join(tmpdir(), 'imemory-mcp-smoke-'));
const copy = path.join(dir, 'imemory-mcp.mjs');
copyFileSync(bundle, copy);

const fail = (message) => {
  console.error(`smoke test failed: ${message}`);
  process.exitCode = 1;
};

const transport = new StdioClientTransport({
  command: process.execPath,
  args: [copy],
  cwd: dir,
  env: { ...process.env, IMMICH_URL: 'http://127.0.0.1:9', IMMICH_API_KEY: 'smoke', IMEMORY_MCP_IMPORT_ROOTS: dir },
  stderr: 'pipe',
});
let stderr = '';
transport.stderr?.on('data', (chunk) => (stderr += chunk));

const client = new Client({ name: 'smoke', version: '1.0.0' });
try {
  await client.connect(transport);
  const { tools } = await client.listTools();
  const names = tools.map((tool) => tool.name);
  for (const expected of ['whoami', 'search_smart', 'import_local']) {
    if (!names.includes(expected)) {
      fail(`tool ${expected} missing (got ${names.join(', ')})`);
    }
  }
  const result = await client.callTool({ name: 'whoami', arguments: {} });
  const text = result.content?.[0]?.text ?? '';
  if (!text.includes('enabledToolsets')) {
    fail(`unexpected whoami result: ${text}`);
  }
  const search = await client.callTool({ name: 'search_smart', arguments: { query: 'cat' } });
  if (!search.isError || !/Cannot reach iMemory/.test(search.content?.[0]?.text ?? '')) {
    fail(`search_smart against an offline server should fail clearly: ${JSON.stringify(search)}`);
  }
  if (!stderr.includes('ready')) {
    fail(`no ready line on stderr: ${stderr}`);
  }
  if (!process.exitCode) {
    console.log(`smoke test passed: ${tools.length} tools, standalone bundle in ${dir}`);
  }
} catch (error) {
  fail(`${error instanceof Error ? error.stack : error}\nstderr:\n${stderr}`);
} finally {
  await client.close().catch(() => {});
  rmSync(dir, { recursive: true, force: true });
}
