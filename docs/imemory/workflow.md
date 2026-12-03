# 开发 → 测试 → 发布 流程

这份文档说明 imemory 从改代码到在 NAS 上跑起来的完整流程，同时梳理上游 immich 自己的开发 / 测试 / 发布方式，
方便判断「改一个功能要动哪些地方、怎么验证、怎么上线」。

```
 改代码 ──► 开发栈热重载自测 ──► lint + 相关测试 ──► 提交 / 推送 ──► 本地构建镜像 ──► (可选) 本机跑生产镜像自测 ──► 直传 NAS 并启动 ──► 出问题回滚
 just dev       just dev            just slint/wlint/...   git push          just nas-build        just local-up                    just nas-release       just nas-rollback
                                    just stest <文件>
```

## 1. 环境准备

| 工具           | 用途                                                      | 安装                                  |
| -------------- | --------------------------------------------------------- | ------------------------------------- |
| Git            | 必须设置 `git config core.autocrlf false`（本仓库已设置） | —                                     |
| Docker Desktop | 开发栈、e2e、构建生产镜像                                 | —                                     |
| just           | 指令入口（`just` 列出全部）                               | `winget install Casey.Just`           |
| mise           | 上游的工具链与任务管理（node / pnpm / java / ffmpeg…）    | `winget install jdx.mise`             |
| uv             | machine-learning 的 Python 依赖                           | mise 或 `winget install astral-sh.uv` |

首次准备：

```bash
just setup                          # mise trust + mise install + pnpm install
cp docker/example.env docker/.env   # 开发栈用，按需设置 UPLOAD_LOCATION
```

Windows 注意：

- justfile 在 Windows 上用 Git Bash 执行（PowerShell 里的 `bash` 是 WSL，docker / ssh 配置都不同）。
- server 的全量单测在 Windows 上有约 94 个**与路径分隔符相关的已知失败**（storage / metadata / library 等），
  与改动无关，未修改代码时同样存在。要跑全量请用 WSL / devcontainer（`.devcontainer/`），
  日常只跑与改动相关的测试文件即可。
- 开发栈把源码 bind mount 进 Linux 容器，文件监听在 Windows 上会慢一些；大量开发时可以在 WSL 里另外克隆一份。

## 2. 架构速览

```
 Web(SvelteKit) / 官方手机 App / CLI
            │  REST（OpenAPI 生成的客户端）+ WebSocket
            ▼
 immich-server（NestJS，单镜像，两种 worker）
   ├─ api：处理 HTTP 请求
   └─ microservices：消费 Redis(BullMQ) 里的后台任务——缩略图、元数据、转码、智能搜索、人脸、OCR……
            │                     │                        │
            ▼                     ▼                        ▼
 PostgreSQL(+VectorChord)     Redis(Valkey)        immich-machine-learning（FastAPI + ONNX）
 业务数据 + 向量索引           任务队列               首次用到某个模型时从 Hugging Face 下载到 /cache
```

- 机器学习的「用哪个模型」存在数据库的系统配置里（默认值在 `server/src/dtos/config.dto.ts`），
  server 每次请求都把模型名带给 ML 服务；ML 服务按名字下载 / 加载 / 缓存模型，闲置超过
  `MACHINE_LEARNING_MODEL_TTL`（默认 300 秒）后卸载。
- 一张照片上传后的任务链：元数据提取 → 缩略图 → 智能搜索（CLIP 向量）/ 人脸检测 → 人脸识别 / OCR / 重复检测。
  任务链定义在 `server/src/services/job.service.ts` 的 `onDone`。
- CLIP 向量的维度随模型而变；配置里换模型后，server 会自动调整数据库向量列的维度，
  之后需要在「管理 → 任务」里对智能搜索点「全部」重新生成。

更多见上游文档 `docs/docs/developer/architecture.mdx`、`docs/docs/developer/directories.md`。

## 3. 开发

### 完整开发栈（推荐）

```bash
just dev        # = mise dev：docker/docker-compose.dev.yml，前台运行，Ctrl+C 退出并清理
just devb       # 依赖 / Dockerfile 变了之后重建镜像再启动
```

| 地址                  | 服务                                        |
| --------------------- | ------------------------------------------- |
| http://localhost:3000 | web（Vite 热重载）                          |
| http://localhost:2283 | server API（nest --watch，改代码自动重启）  |
| localhost:3003        | machine-learning                            |
| localhost:5432        | postgres（用户 / 密码 postgres，库 immich） |

源码以 volume 挂进容器，改 `server/`、`web/` 会自动生效。首次启动会在容器里装依赖，比较慢。

### 只改前端

```bash
just web-remote http://<NAS 的 IP>:2283    # 本机跑 web，API 打到 NAS 上的实例
```

注意这会直接操作 NAS 上的真实数据。

### 常见改动配方

| 要做的事           | 步骤                                                                                                                                                                                               |
| ------------------ | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 加 / 改 API 端点   | DTO（`server/src/dtos/`）→ service（先 `requireAccess`）→ controller（`@Authenticated` + `@Endpoint`）→ controller spec → `just oapi` 重新生成 SDK 与 Dart 客户端。注意 AGENTS.md 的「API 兼容」表 |
| 改数据库表         | 改 `server/src/schema/tables/*.table.ts` → 开发栈运行中 `just mig ImemoryXxx` → 检查迁移文件并放入 `src/schema/migrations/` → `mise //server:migrations sync-order`                                |
| 改 repository 查询 | 改完 `just sql` 重新生成 `server/src/queries/*.sql`                                                                                                                                                |
| 加后台任务         | `enum.ts` 加 `JobName`、`types.ts` 加 payload、某个 service 上写一个 `@OnJob`                                                                                                                      |
| 改系统配置默认值   | `server/src/dtos/config.dto.ts`，同步改依赖默认值的单测（`system-config.service.spec.ts` 等）和 `docs/docs/install/config-file.md`                                                                 |
| 加翻译             | `i18n/en.json`、`zh_Hans.json`、`ja.json` 同时加 key → `just i18n`                                                                                                                                 |
| 换 / 加 ML 模型    | 模型须在 `machine-learning/immich_ml/models/constants.py` 名单里且在 Hugging Face `immich-app/` 下有导出；CLIP 模型还要在 `server/src/constants.ts` 有维度信息                                     |

每完成一项改动，都要在 `docs/imemory/README.md` 的「定制清单」登记对上游文件的修改。

## 4. 测试

| 层级          | 命令                                     | 说明                                                                                                                |
| ------------- | ---------------------------------------- | ------------------------------------------------------------------------------------------------------------------- |
| server 单元   | `just stest [文件]`                      | vitest，repository 全部被 mock；最常用                                                                              |
| server medium | `just stestm [文件]`                     | 需要 docker，testcontainers 起真实 postgres                                                                         |
| server lint   | `just slint`                             | eslint + prettier + tsc                                                                                             |
| web 单元      | `just wtest [文件]`                      | vitest 在 headless Chromium 里跑                                                                                    |
| web lint      | `just wlint`                             | eslint + prettier + svelte-check                                                                                    |
| ML            | `just mltest` / `just mllint`            | pytest / ruff + mypy --strict                                                                                       |
| e2e           | `just e2eup`（另开终端）+ `just e2etest` | 真实 docker 栈（端口 2285），API 用 vitest、浏览器用 Playwright。需要 `git submodule update --init e2e/test-assets` |

原则：改到哪一层就跑哪一层的 lint 和**相关**测试文件；涉及 API 契约、任务链、数据库的改动再补 medium / e2e。

## 5. 上游 immich 的发布流程（了解即可）

- 开发都合进上游 `main`。发版时维护者手动触发 `Prepare new release` 工作流：合并 Weblate 翻译 →
  `mise //:release --type <patch|minor|...>` 统一修改各 package / App 的版本号 → 提交 `chore: version vX.Y.Z` 并打 tag。
- 小版本从 `release/vX.Y` 分支发出，修复以 backport 的方式进入这些分支，所以**正式 tag 通常不在上游 `main` 上**。
- 发布（GitHub Release published）触发 `docker.yml`：构建多架构的 `immich-server` 与各加速版本的
  `immich-machine-learning`（cpu / cuda / openvino / armnn / rknn / rocm），推到 ghcr.io 并镜像到 Docker Hub；
  同时构建手机 App、发布 SDK / CLI、更新文档站。

imemory 不使用这套流程，只跟随它产出的正式 tag。

## 6. imemory 的发布流程

版本号不另起：**镜像 tag = `<上游版本>-<8 位提交 sha>`**，例如 `3.4.2-1a2b3c4d`，从 tag 就能定位到源码。

1. 确认改动已提交（工作区不干净时构建会被拒绝），推送到 `origin/main`。
2. （可选）本机先跑一遍生产镜像：

   ```bash
   just nas-build      # 构建 server + ML 两个镜像（首次较慢，之后有缓存）
   just local-up       # 用同一份 nas/compose.yaml 在本机起 http://localhost:2283
   just local-down     # 自测完停掉（加 -v 连数据一起删）
   ```

   还没提交时可以 `ALLOW_DIRTY=1 just nas-build` 先试，tag 会带 `-dirty-<改动哈希>`。

3. 部署到 NAS：

   ```bash
   just nas-release    # 检查 → 构建 → 直传 → 启动并等待 healthy
   ```

   只改了 server 时可以分步执行节省时间：`just nas-build server` → `just nas-push server` → …
   但 `nas-up` 要求两个镜像在 NAS 上都有同一个 tag，所以分步时 ML 镜像也要以新 tag 构建 / 传输一次
   （ML 构建有缓存，很快）。

4. 验证：打开 Web，看「管理 → 服务器状态」、跑一下相关功能；`just nas-logs immich-server` 看日志。
5. 出问题：`just nas-rollback`（回到上一个 tag）。**带数据库迁移的版本回滚前先恢复数据库备份**，见 `nas-deploy.md`。
6. 定期 `just nas-prune` 清理 NAS 上的旧镜像。

## 7. CI（GitHub Actions）

`.github/workflows/` 原样来自上游，是为 immich 官方仓库设计的。首次推送 `v3.4.2` 到本仓库时的实际表现：

| 工作流                                                                                                       | 结果               | 说明                                                                                                                                                                                                                                                    |
| ------------------------------------------------------------------------------------------------------------ | ------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `Test`（`test.yml`）                                                                                         | 绝大部分 job 通过  | **有用**：server 单测 + lint、medium、OpenAPI / SQL 一致性检查、web / ML 单测、e2e 都在 GitHub 的 Linux runner 上跑，弥补了 Windows 上跑不全的问题。`Lint Web`（`mich` runner）和 ML e2e（`pokedex-*` runner）依赖上游自托管 runner，会一直排队直到超时 |
| `Docker`（`docker.yml`）                                                                                     | 失败 / 排队        | 推送 ghcr 失败；openvino / rocm 等变体排队等上游的大型 runner。本分支在本地构建，不需要                                                                                                                                                                 |
| `Build Mobile`                                                                                               | 排队 / 进行中      | Android 等上游自托管 runner；本分支不自建 App                                                                                                                                                                                                           |
| `Static Code Analysis`                                                                                       | 失败               | Dart 分析在上游环境之外不稳定                                                                                                                                                                                                                           |
| `CodeQL`、`Zizmor`、`Docs build`、`CLI Build`                                                                | 通过               | 无害，但对本分支价值不大                                                                                                                                                                                                                                |
| `Docs deploy`                                                                                                | 失败               | 需要上游的 Cloudflare 凭据                                                                                                                                                                                                                              |
| `Prepare new release`、`Merge translations`、`Weblate checks`、`Update F-Droid Repo`、`Update Immich SDK` 等 | 手动或特定事件触发 | 只对官方仓库有意义                                                                                                                                                                                                                                      |

建议：只保留 `Test`，其余在 GitHub 上禁用（`gh workflow disable "<名称>" -R JH-Wen/imemory`）。
禁用状态保存在 GitHub 上、不改仓库文件，不会和上游对工作流的更新冲突。
推送后在 Actions 页面看 `Test` 的结果，作为本地测试之外的第二道检查；本分支的发布门槛仍以本地 lint / 测试 + 本地构建为准。

## 8. 同步上游

```bash
just upstream-check            # 拉取上游 tag，显示当前基线与上游最新正式版
just upstream-merge v3.5.0     # 合并某个正式 tag（要求工作区干净）
```

合并后：

1. 解决冲突。对照 `docs/imemory/README.md` 的「定制清单」逐项确认自己的改动都还在。
2. `just refresh`（重装依赖 + 重新生成 OpenAPI），然后 `just slint`、`just wlint`、相关测试。
3. 阅读上游该版本的 Release Notes，特别留意 **Breaking Changes** 与 compose / 环境变量的变化，
   把需要的变化同步到 `nas/compose.yaml`（对照 `docker/docker-compose.yml` 的 diff）。
4. NAS 上先确认有数据库备份，再 `just nas-release`。

只合并正式 tag，不要合并上游 `main`；跨大版本升级时按上游的升级说明逐个大版本升级。
