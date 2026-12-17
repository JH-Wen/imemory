# MCP：让 agent 管理照片

`packages/mcp` 是 iMemory 自己的 [MCP](https://modelcontextprotocol.io) server。把它接进 Claude Code、
Hermes 等支持 MCP 的 agent 后，就可以用自然语言让 agent 检索照片、从本机导入照片、整理照片、建相册、设置共享。

它是一个**跑在你电脑上**的小程序：agent 通过 stdio 拉起它，它再用 API Key 通过 HTTP 调 NAS 上的 iMemory。
放在本机而不是服务端，是因为「从本地导入照片」需要读本机文件。服务端代码与 API 都没有改动，官方 App 不受影响。

## 1. 构建

```bash
just mcp-build
```

产物是单个文件 `packages/mcp/dist/imemory-mcp.mjs`，不依赖 `node_modules`，可以拷到任何装了 Node.js 22+ 的机器上用。
下面的配置都假设它在 `D:/Projects/imemory/packages/mcp/dist/imemory-mcp.mjs`，按实际位置改。
更新代码后重新 `just mcp-build`，再重启 agent（或在 Claude Code 里 `/mcp` 重连）即可。

## 2. 准备 API Key

在 iMemory 网页端「账户设置 → API 密钥」新建一把**专给 agent 用的** key，只勾需要的权限。
这是真正的安全边界：MCP 本地的开关只决定注册哪些工具，key 没有的权限，服务端一律拒绝。

| 工具组（`IMEMORY_MCP_TOOLSETS`） | 需要的权限                                                                                       |
| -------------------------------- | ------------------------------------------------------------------------------------------------ |
| 始终注册：`whoami`               | `user.read`（没有也能用，只是不显示用户信息）                                                    |
| `search` 检索                    | `asset.read`、`album.read`、`person.read`、`tag.read`                                            |
| `view` 看图                      | `asset.view`                                                                                     |
| `organize` 整理                  | `asset.update`、`tag.create`、`tag.asset`                                                        |
| `albums` 相册                    | `album.create`、`album.update`、`albumAsset.create`、`albumAsset.delete`                         |
| `share` 共享给用户               | `user.read`、`album.read`、`albumUser.create`、`albumUser.update`、`albumUser.delete`                                              |
| `trash` 回收站                   | `asset.delete`、`userConfig.read`（用来确认回收站开着，读不到就拒绝删除）                        |
| `import` 导入                    | `asset.upload`、`album.read`、`album.create`、`albumAsset.create`                                |
| `links` 公开链接（默认关闭）     | `sharedLink.create`、`sharedLink.read`、`sharedLink.delete`                                      |

图省事也可以勾「全部」，但不建议：agent 可能被网页、文档里的内容误导，权限越小，出事时损失越小。

## 3. 环境变量

| 变量                       | 说明                                                                                                                   |
| -------------------------- | ---------------------------------------------------------------------------------------------------------------------- |
| `IMMICH_URL`               | iMemory 地址，如 `http://<nas-host>:2283`（带不带末尾的 `/api` 都可以）                                            |
| `IMMICH_API_KEY`           | 上一步的 key                                                                                                           |
| `IMEMORY_MCP_IMPORT_ROOTS` | 允许导入的目录，Windows 用 `;` 分隔，如 `D:/Photos;E:/`（正斜杠、反斜杠都行，正斜杠省得转义）。**不设就不启用导入工具**。可以写整个盘符；不在这些目录下的文件（包括 junction / 符号链接指过去的）一律拒绝 |
| `IMEMORY_MCP_TOOLSETS`     | 逗号分隔的工具组，默认 `search,view,organize,albums,share,trash,import`；`all` 表示全部（含 `links`）                    |
| `IMEMORY_MCP_READONLY`     | 设为 `1` 时只保留 `search`、`view` 和 `whoami`，agent 什么都改不了                                                     |

## 4. 接入 Claude Code

```powershell
claude mcp add imemory --scope user -e IMMICH_URL=http://<nas-host>:2283 -e IMMICH_API_KEY=<你的 key> -e "IMEMORY_MCP_IMPORT_ROOTS=D:/Photos;E:/" -- node D:/Projects/imemory/packages/mcp/dist/imemory-mcp.mjs
```

或者直接写进 `~/.claude.json`（用户级）/ 项目的 `.mcp.json`：

```json
{
  "mcpServers": {
    "imemory": {
      "command": "node",
      "args": ["D:/Projects/imemory/packages/mcp/dist/imemory-mcp.mjs"],
      "env": {
        "IMMICH_URL": "http://<nas-host>:2283",
        "IMMICH_API_KEY": "<你的 key>",
        "IMEMORY_MCP_IMPORT_ROOTS": "D:/Photos;E:/"
      }
    }
  }
}
```

**不要把带 key 的 `.mcp.json` 提交进 git。** 接好后在 Claude Code 里 `/mcp` 能看到 `imemory`，
先让它调用一次 `whoami` 确认连接、权限和启用的工具组。

## 5. 接入 Hermes

在 `~/.hermes/config.yaml` 里加：

```yaml
mcp_servers:
  imemory:
    command: node
    args: ['D:/Projects/imemory/packages/mcp/dist/imemory-mcp.mjs']
    env:
      IMMICH_URL: http://<nas-host>:2283
      IMMICH_API_KEY: <你的 key>
      IMEMORY_MCP_IMPORT_ROOTS: 'D:/Photos;E:/'
```

Hermes 如果跑在另一台机器（比如 NAS 上的容器）里，把 `imemory-mcp.mjs` 拷过去、确认有 Node.js 22+ 即可；
导入根目录要写那台机器上的路径。目前只支持 stdio，暂不提供 HTTP 方式。

## 6. 工具一览

| 工具                                                                   | 作用                                                                                                         |
| ---------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------ |
| `whoami`                                                               | 连接、版本、key 权限、启用了哪些工具组；出问题先调它                                                         |
| `search_smart`                                                         | 按画面内容搜（「海边的烟花」），中日英都行。**只返回最相关的前 N 张**，不是完整清单                          |
| `search_metadata`                                                      | 按时间、地点、人物、相册、标签、相机、文件名、描述、照片里的文字精确筛选，用 `nextCursor` 翻页拿到全部结果。默认不含回收站里的照片，`inTrash: true` 只查回收站 |
| `get_asset`                                                            | 单张详情：EXIF、GPS、人物、标签、所在相册                                                                    |
| `view_assets`                                                          | 把缩略图（或预览图）给 agent 看，一次最多 8 张。图片会发给模型                                               |
| `find_people`、`list_tags`、`list_albums`、`get_album`                 | 人物、标签、相册及相册里的照片                                                                               |
| `update_assets`                                                        | 收藏、归档、评分、描述（仅单张）、拍摄时间（必须带时区）、经纬度                                             |
| `tag_assets`、`untag_assets`                                           | 打标签（不存在会自动创建，支持 `旅行/日本` 这样的层级）、去掉标签                                            |
| `create_album`、`update_album`、`album_add_assets`、`album_remove_assets` | 建相册、改名 / 描述、加照片、移出照片（**移出不是删除**）                                                  |
| `search_users`、`album_share_users`、`album_unshare_user`              | 把相册共享给服务器上的其他用户（默认只读 viewer，需要时显式给 editor；已是成员会改成请求的角色，每个用户单独给结果）、取消共享 |
| `trash_assets`、`restore_assets`                                       | 移入回收站 / 从回收站恢复。服务端关了回收站（删除会变成永久删除）时直接拒绝。**没有永久删除工具**            |
| `import_local`、`import_status`、`cancel_import`                       | 从本机导入，见下节                                                                                           |
| `create_shared_link`、`list_shared_links`、`delete_shared_link`        | 公开链接（默认关闭）。默认 7 天过期、不允许上传、不允许下载、隐藏 EXIF；列表里不显示链接地址和密码           |

## 7. 导入是怎么工作的

- `import_local` 校验路径和相册后在后台开始，最多等 2 秒：小批量通常已经完成，直接给结果；
  否则返回 `jobId`，agent 用 `import_status` 查进度，`cancel_import` 可以中途停止。
- 流程：扫描目录（默认含子目录，跳过 `.` 开头的隐藏文件和回收站等系统目录）→ 按服务端支持的扩展名过滤 →
  每 500 个文件算一次 SHA‑1 并向服务端批量查重 → 新文件 2 个并发上传（带同名 `.xmp` 附属文件）→ 加入相册。
- **重复导入是安全的**：库里已有的内容（包括外部库里的同一文件）不会再传，但会补进目标相册。
  所以中途失败、被取消、电脑重启后，原样再跑一次就能补齐。
- 回收站里已有的同一张照片不会重新上传，也不会加进相册；结果的 `trashedMatches` 列出「本地文件 → 回收站里的资产 ID」，
  需要的话用 `restore_assets` 恢复后再重跑一次，就会补进相册。
- 有文件失败或没能加入相册时，状态是 `done_with_errors`，结果里列出具体文件 / 资产和原因；修好后原样重跑即可。
- 同名 `.xmp` 存在但读不到（或指向导入根目录之外）时，这张照片不会上传、记为失败：
  否则主文件入库后会被查重跳过，修好 `.xmp` 再重跑也补不回元数据。
- **单个文件没有大小上限**：文件从磁盘边读边发，几十 GB 的长视频也能导入。MCP 这边也不限总时长
  （服务端单个请求最长 24 小时），只有「卡住」才会放弃——连续 5 分钟没有送出数据、或送完后服务端 5 分钟没回应，
  这个文件记为可重试的失败，自动重试几次后仍失败就列在结果里，重跑即可。
- 上传途中文件被截短、追加（比如还在从别处复制）或改写，这次上传会中断并记为失败，不会把不完整的内容入库；
  文件写完后重跑即可。读不到文件（被删、没有权限）同样直接记为失败，不会反复重试。
- 拍摄时间、地点由服务端从 EXIF 读取；Live Photo 的照片和视频分别上传，由服务端自动配对。
- `albumName` 只会匹配**你自己的、没有共享出去的**同名相册，找不到就新建；想放进已共享的相册必须给 `albumId`。
- `dryRun: true` 只扫描和查重，告诉你会上传多少、会不会新建相册，不做任何修改。
- 任务记录只在 MCP 进程内存里，agent 重启后查不到旧任务——但上面说过，重跑即可。

## 8. 安全说明

- `IMMICH_URL` 是 `http://` 时，key 和照片在局域网里明文传输；只在可信网络里这样用。
- 工具都带 MCP 的 `readOnlyHint` / `destructiveHint` 标注，Claude Code 默认会在调用前询问。
  但不要依赖客户端确认：真正的防线是 key 的权限、工具组开关、导入根目录，以及「回收站可恢复、没有永久删除」。
- 公开链接默认关闭：链接一旦生成就进入了 agent 的对话，撤销链接也收不回已经被看到、保存的内容。确实要用时，
  在这台电脑的配置里加 `IMEMORY_MCP_TOOLSETS=all`（或在默认列表后加 `links`）。

## 9. 开发

```bash
just mcp-build     # 打包（会先构建 @immich/sdk）
just mcp-test      # 单测；可带文件：just mcp-test src/import
just mcp-lint      # eslint + prettier + tsc
```

- 代码在 `packages/mcp/src/`：`config.ts` 读环境变量，`api.ts` 封装 SDK 调用与错误，`tools/` 按工具组分文件，
  `import/` 是导入流水线。所有 SDK 调用都显式传 `api.opts`，不碰 `@immich/sdk` 的全局 `defaults`。
- stdio 模式下 stdout 是协议通道，**任何日志都只能写 stderr**。
- `pnpm --filter @imemory/mcp smoke` 会把产物拷到空目录、用真正的 MCP 客户端拉起来走一遍，CI（`imemory mcp`）也跑这一步。
- 合并上游后如果 SDK 的接口或类型变了，`imemory mcp` 工作流会最先报错；重点核对搜索的 `filter` / `cursor`、
  共享链接的默认值、上传的 multipart 字段和批量接口的逐项结果。
