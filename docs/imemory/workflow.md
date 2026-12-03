# 开发 → 测试 → 发布 流程

这份文档说明 imemory 从改代码到在 NAS 上跑起来的完整流程，同时梳理上游 immich 自己的开发 / 测试 / 发布方式，
方便判断「改一个功能要动哪些地方、怎么验证、怎么上线」。

```
 改代码 ──► 开发栈热重载自测 ──► lint + 相关测试 ──► 提交 / 推送 ──► CI 构建镜像推到 GHCR ──► NAS 拉取并启动 ──► 出问题回滚
 just dev       just dev          just slint/wlint/...   git push         （自动）               just nas-release     just nas-rollback
                                                          （可选：just local-build + just local-up 先在本机跑生产镜像）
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

1. 提交并 `git push` 到 `origin/main`。
2. GitHub Actions 的 `imemory images`（`.github/workflows/imemory-images.yml`）自动构建
   `ghcr.io/jh-wen/imemory-server` 与 `ghcr.io/jh-wen/imemory-machine-learning`（cpu，linux/amd64），
   打上 `<版本>-<sha>` 和 `main` 两个 tag。只改文档、`nas/`、`justfile`、`mobile/` 的提交不触发构建。
   `just ci` 查看进度。
3. `just nas-release`：等当前提交的构建完成，然后让 NAS 拉取并启动，等待 healthy。
4. 验证：打开 http://wengreen.local:2283 ，看「管理 → 服务器状态」、跑一下相关功能；`just nas-logs immich-server` 看日志。
5. 出问题：`just nas-rollback`（回到上一个 tag）。**带数据库迁移的版本回滚前先恢复数据库备份**，见 `nas-deploy.md`。
6. 定期 `just nas-prune` 清理 NAS 上的旧镜像。

想在推送之前先验证生产镜像：`just local-build` 在本机构建同名镜像，`just local-up` 用同一份 `nas/compose.yaml`
在 http://localhost:2283 起一套（未提交的改动可以 `ALLOW_DIRTY=1 just local-build`）。

## 7. CI（GitHub Actions）

仓库是公开的，GitHub Actions 的 Linux runner 免费，公开的 GHCR 包也不占存储配额。

| 工作流                                                                                                       | 来源           | 在本仓库的表现                                                                                                                                                                                                                             |
| ------------------------------------------------------------------------------------------------------------ | -------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `imemory images`                                                                                             | **本分支新增** | 构建并推送 NAS 用的两个镜像，见上一节                                                                                                                                                                                                      |
| `Test`                                                                                                       | 上游           | **有用**：server 单测 + lint、medium、OpenAPI / SQL 一致性检查、web / ML 单测、e2e 都在 Linux runner 上跑，弥补 Windows 上跑不全的问题。`Lint Web` 和 ML e2e 两个 job 指定了上游自托管的 runner（`mich`、`pokedex-*`），会一直排队直到超时 |
| `Docker`                                                                                                     | 上游           | 失败：把仓库所有者 `JH-Wen` 原样拼进镜像名，而镜像名必须小写；即便修好，它构建的是官方那套多架构 + 6 种 ML 加速版本，openvino / rocm 还要等上游自托管的大型 runner。由 `imemory images` 取代                                               |
| `Build Mobile`                                                                                               | 上游           | 只在改了 mobile 时有实际 job：Android 在上游自托管 runner `mich` 上跑（排队），iOS 需要上游的签名证书（失败）                                                                                                                              |
| `Static Code Analysis`                                                                                       | 上游           | 只在改了 mobile 时有实际 job：DCM（Dart Code Metrics）需要上游的付费 license key，失败                                                                                                                                                     |
| `Docs deploy`                                                                                                | 上游           | 每次 `Docs build` 后触发，需要上游的 Cloudflare 凭据，失败                                                                                                                                                                                 |
| `CodeQL`、`Zizmor`、`Docs build`、`CLI Build`、`Migration Order`                                             | 上游           | 通过，无害                                                                                                                                                                                                                                 |
| `Prepare new release`、`Merge translations`、`Weblate checks`、`Update F-Droid Repo`、`Update Immich SDK` 等 | 上游           | 手动或特定事件触发，只对官方仓库有意义                                                                                                                                                                                                     |

注意上游的工作流都配置了 `concurrency` 的 `cancel-in-progress`：连续推送时旧的运行会被取消，显示为 cancelled，属于正常现象。

失败 / 排队的上游工作流可以在 GitHub 上禁用（`gh workflow disable "<名称>" -R JH-Wen/imemory`），
禁用状态保存在 GitHub 上、不改仓库文件，不会和上游对工作流的更新冲突。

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
