import { defineConfig, UserConfig } from 'vite';

// 与 packages/cli 相同的打包方式：除 node: 内置模块外全部打进一个文件，
// 产物 dist/imemory-mcp.mjs 可以单独拷到别的机器上用 node 运行。
export default defineConfig({
  resolve: {
    alias: { src: '/src' },
    tsconfigPaths: true,
  },
  build: {
    rolldownOptions: {
      input: 'src/index.ts',
      output: {
        dir: 'dist',
        entryFileNames: 'imemory-mcp.mjs',
        codeSplitting: false,
        banner: '#!/usr/bin/env node',
      },
    },
    ssr: true,
    target: 'node22',
  },
  ssr: {
    noExternal: /^(?!node:).*$/,
  },
  test: {
    name: 'mcp:unit',
    globals: true,
  },
} as UserConfig);
