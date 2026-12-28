# 开发指南

imemory 是 [immich](https://github.com/immich-app/immich) 的个人定制分支：在上游正式版的基础上加入自己的功能，
镜像由本仓库的 GitHub Actions 构建、推到自己的 GHCR，再由局域网内的 UGREEN NAS 拉取运行，不使用任何官方 immich 镜像。

这个文件包含项目结构、开发准则、测试与发布流程。开发时务必遵守，详细流程见 `docs/imemory/`：

- `docs/imemory/README.md`：文档索引 + **定制清单**（所有相对上游的改动都登记在这里）
- `docs/imemory/workflow.md`：开发 → 测试 → 发布的完整流程、上游 CI 在本仓库的表现、同步上游
- `docs/imemory/nas-deploy.md`：NAS 部署、回滚、备份、排错

## 仓库与分支

- `origin` = `git@github.com:JH-Wen/imemory.git`，`upstream` = `immich-app/immich`（push 地址已设为 `DISABLED`，**永远不要向上游推送**）。
- `main` 是唯一的长期分支，**基于上游的正式发布 tag**（当前基线 `v4.0.1`），而不是上游 `main`。上游 `main`
  上有尚未发布的数据库迁移，跟着它跑会让 NAS 上的真实数据库进入「任何正式版都打不开」的状态。
- 升级上游：合并新的正式 tag（`just upstream-check` → `just upstream-merge v3.x.y`），流程见 `docs/imemory/workflow.md`。
- **Windows 上本仓库必须 `core.autocrlf=false`**。全局 `autocrlf=true` 会把 `server/bin/*` 等脚本检出成 CRLF，
  COPY 进 Linux 镜像后无法执行（healthcheck 直接失败）。`nas/scripts/nas.sh build` 会检查并拒绝构建。

## 项目结构

| 目录                                   | 内容                                                                                           |
| -------------------------------------- | ---------------------------------------------------------------------------------------------- |
| `server/`                              | NestJS + Kysely + PostgreSQL 的 API 与后台任务（同一镜像，按 worker 区分 api / microservices） |
| `web/`                                 | SvelteKit SPA（SSR 关闭）、Svelte 5 runes、Tailwind、`@immich/ui`、`@tanstack/svelte-query`    |
| `machine-learning/`                    | FastAPI + ONNX Runtime 的推理服务：CLIP 智能搜索、人脸识别、OCR，用 uv 管理                    |
| `mobile/`                              | Flutter App（Riverpod、Drift、auto_route、pigeon），通过 `native/` 调 Rust                     |
| `native/`                              | Rust 核心：图片解码、mobile 的 FFI、server 的 Node addon                                       |
| `e2e/`                                 | 真实 docker 栈上的端到端测试：vitest（API）+ Playwright（浏览器）                              |
| `packages/`                            | `@immich/sdk`（由 OpenAPI 生成的 TS 客户端）、`@immich/cli`、插件 SDK / 核心插件、发布脚本     |
| `packages/mcp/`                        | **imemory 自有**：给 agent 用的 MCP server（检索 / 导入 / 整理 / 相册 / 共享），见 `docs/imemory/mcp.md` |
| `open-api/`                            | OpenAPI spec 与 Dart 客户端生成                                                                |
| `i18n/`                                | 翻译文件（`en.json` 为源）                                                                     |
| `docs/`                                | 上游的 Docusaurus 文档站（`docs/docs/`）；`docs/imemory/` 是本分支自己的文档                   |
| `docker/`                              | 上游的 compose（开发 / 生产 / 硬件加速片段）                                                   |
| `nas/`                                 | **imemory 自有**：NAS 编排文件、部署脚本、配置模板                                             |
| `.github/workflows/imemory-images.yml` | **imemory 自有**：构建 NAS 用的镜像并推到 GHCR                                                 |
| `justfile`                             | **imemory 自有**：常用指令的短名，`just` 查看全部                                              |

构建 / lint / 测试 / 代码生成在上游一律经 [mise](https://mise.jdx.dev) 执行（`mise //<目录>:<任务>`，
`mise tasks ls --all` 列出全部），justfile 只是给常用的 mise 任务起了短名。NAS 构建与部署只需要 docker，不需要 mise。

### server

- 分层：`controllers` → `services` → `repositories`。Controller 只调用一个 service 方法 `(auth, dto)`；
  repository 是唯一的 I/O 层、只返回数据，**不抛 HTTP 异常**；service 负责解释结果并抛 `BadRequestException` 等。
- ESM，禁止相对路径 import（lint 强制），统一写成 `src/...js` / `test/...js`。
- 每个路由都要 `@Authenticated(...)` 和 `@Endpoint({ summary, description, history })`，否则全局 `AuthGuard` 会抛错。
- Service 继承 `BaseService`、不写构造函数，repository 通过 `this.xRepository` 访问；动资源前先
  `await this.requireAccess({ auth, permission, ids })`。
- DTO 用 Zod（`@immich/nestjs-standard-schema/zod` 的 `createZodDto`）写在 `src/dtos/`，旁边放 `mapX()` 映射函数。
- 枚举（`JobName`、`QueueName`、`Permission` 等）在 `src/enum.ts`，任务 payload 在 `src/types.ts`；
  **管理员可改的系统配置及其默认值在 `src/dtos/config.dto.ts`**，环境变量在 `src/dtos/env.dto.ts`。
- 新增 repository：同时改 `src/services/base.service.ts` 的构造函数与 `BaseService.create()`、
  `BASE_SERVICE_DEPENDENCIES`、`src/repositories/index.ts`、`test/utils.ts` 的 `newTestService` / `getMocks`。
- 新增后台任务：在 `src/enum.ts` 加 `JobName`、在 `src/types.ts` 的 `JobItem` 加 payload，再在某个 service 上
  写**恰好一个** `@OnJob({ name, queue })` 处理函数（零个或两个都会导致启动失败）。任务链在 `JobService.onDone`。
- 改表结构：改 `src/schema/tables/*.table.ts`（新表还要在 `src/schema/index.ts` 注册），然后在开发栈的 postgres
  运行时 `just migration <Name>`，检查生成的迁移文件、放进 `src/schema/migrations/`，再
  `mise //server:migrations sync-order`。`ORDER` 文件只能追加。
- 改了带 `@GenerateSql` 的 repository 查询：`just server-sql` 重新生成 `src/queries/*.sql`。
- 单元测试 `src/**/*.spec.ts`：`const { sut, mocks } = newTestService(XService)` 自动 mock 全部 repository，
  未设置实现就被调用会直接失败。medium 测试在 `test/medium/specs/`，需要 docker（testcontainers 起 postgres）。

### web

- import 用 `#lib/*` 别名（不是 `$lib`），其他别名 `#i18n/*`、`#test/*`。
- 路由 URL 用 `src/lib/route.ts` 里的 `Route` 对象构造。
- 全局状态在 `src/lib/managers/` 的 `*.svelte.ts` 单例里；`src/lib/stores/` 是遗留代码，不要往里加。
- 数据访问放 `src/lib/queries/`（每个 API controller 一个 `<controller>.query.ts`），`src/lib/services/` 只返回
  `ActionItem` 和打开弹窗。
- 未使用的变量必须命名为 `_`；`svelte-check` 以 `--fail-on-warnings` 运行。
- web 构建 / 测试前要先构建 `@immich/sdk`（`mise //web:start` 会自动做）。
- 网页端 UI 是本分支自有的 iMemory 设计：新组件 / 页面放 `web/src/lib/imemory/`（`design/` 放 token 与
  字形、`components/` 放基础件、`shell/` 放外壳与菜单、`pages/` 放整页、`data/` 放首页取数）。
  上游页面只留最小接入点，不要把整套样式复制进上游组件。
- 主题集中在 `lib/imemory/design/im-theme.css`：`--im-*` 是语义 token，同时重映射 `@immich/ui` 的
  调色板与 Tailwind 的 `gray-*` / `neutral-*`。新代码不写死颜色、字号、圆角，深色模式靠 token 自动切换。
- 图标用 `ImIcon` + `design/glyphs.ts` 的 `ImGlyph`，不新增 `@mdi/js` 图标；缺图标时先补 `glyphs.ts`。
- 导航是「`/home` 首页 + 右下光圈抽屉 + `/more` 功能总览」，不恢复左侧栏或常驻顶栏；新页面用 `ImShell`，
  新功能的入口同时登记到菜单（`shell/ImMenu.svelte`）或 `/more`（`pages/ImMorePage.svelte`）。
- 新文案写进 `i18n/{en,zh_Hans,ja}.json` 的 `imemory_*` 键，不在组件里硬编码中文；动效统一
  160 / 280 / 560ms，装饰性动画必须在 `prefers-reduced-motion` 下停用。
- 设计说明与「功能 → 入口」对照见 `docs/imemory/design/web.md`；视觉基准截图在
  `docs/imemory/design/screenshots/web/`，改完跑 `just wlint`、`just wtest` 与
  `pnpm --filter @immich/web check:svelte`。

### mcp（`packages/mcp`）

- imemory 自有的 MCP server，本机 stdio 运行、用 API Key 调 iMemory 的现有 API，**不改服务端**。
  打包成单文件 `dist/imemory-mcp.mjs`（`just mcp-build`），接入与权限说明在 `docs/imemory/mcp.md`。
- 只用 `@immich/sdk` 调接口，每次调用显式传 `api.opts`，不碰 SDK 的全局 `defaults`；stdout 是协议通道，日志只写 stderr。
- 工具按组注册（`src/tools/*.ts`），破坏性操作只到回收站为止，不加永久删除；公开链接组默认关闭。
- 改完跑 `just mcp-lint`、`just mcp-test`；改了打包相关的再 `pnpm --filter @imemory/mcp smoke`。

### machine-learning

- `immich_ml/main.py` 是应用入口（`/predict`、`/ping`），`pipeline.py` 组合 CLIP / 人脸 / OCR 流水线。
- 模型在 `immich_ml/models/{clip,facial_recognition,ocr}/`，继承 `models/base.py` 的 `InferenceModel`，
  首次使用时从 Hugging Face 的 `immich-app/<模型名>` 下载到缓存卷；支持的模型名单在 `models/constants.py`。
- `mypy --strict` + ruff（行宽 120），代码必须同时通过。
- 测试全部在 `test_main.py`：`uv run pytest test_main.py -k TestCache`。

### mobile / native

- imemory 自建安卓 APK：`just apk`（工作流 `.github/workflows/imemory-android.yml`）在 GitHub 托管的
  `ubuntu-latest` 上构建，applicationId `com.jhwen.imemory`、显示名 iMemory，可与官方 Immich App 共存；
  签名、安装与已知限制见 `docs/imemory/android.md`。iOS 目前不自建。
- 手机上也可能继续用官方 Immich App，因此**服务端 API 必须保持对官方 App 兼容**（见下文「API 兼容」）。
- 将来要改 App 时：切分支后先 `mise //mobile:checkout`；生成的 Dart 代码都被 gitignore，不要手改；
  新代码按 `lib/domain` → `lib/infrastructure` → `lib/presentation` 分层，顶层 `lib/pages` 等目录是遗留代码。
- **新 UI 在 `mobile/lib/imemory/`**，上游页面只保留最小接入点（`TabShellPage`、`LoginPage` 委托给新页面）。
  改 UI 前先读 `docs/imemory/design/`；截图基准在 `docs/imemory/design/screenshots/mobile/`。
- UI 只使用 `design/im_theme.dart` 的 `ImColors` / `ImType` / `ImSpace` / `ImRadius` / `ImShadow` /
  `ImMotion`，**不写死颜色、字号、圆角**；页面骨架用 `ImPage` / `ImPageHeader` / `ImWash`，
  卡片用 `ImPaper`，图标用 `ImIcon`（`ImGlyph`，不引入 Material / Cupertino 图标），
  照片用 `ImPhoto`（生产）或测试里的 `FileImage` 演示数据。
- 导航保持「首页 + 光圈菜单」，**不要加回底部 Tab / NavigationRail**；二级页面用
  `imemory/routing/im_navigation.dart` 的 `imPageRoute` / `openIm` 打开。
- 新 UI 的文案走 `ImStrings`（中 / 英 / 日三套，写在 `design/im_strings.dart`），不往上游 `i18n/*.json`
  里加新 key；上游页面仍用 `context.t`。
- 动效统一用 `ImMotion` 的时长与曲线；所有呼吸 / 倾斜 / 错峰动画必须在 `ImMotion.reduced(context)`
  为真时停用。可点区域 ≥ 44×44。
- 改完 UI 后跑 `just mlint` 和相关测试，并重出截图：
  `flutter test test/imemory/showcase/shots.dart`（图片输出在 `docs/imemory/design/screenshots/mobile/`，
  需要逐张看过再提交）。新增静态中文文案后跑
  `uv run --with fonttools python tool/gen_imemory_fonts.py` 重做字体子集，避免豆腐块。
- 演示照片只在 `mobile/test/imemory/samples/`，**不要打进 APK**；生产图片一律用上游的
  `Thumbnail` / `FullImage`。

## 生成文件（不要手改）

`open-api/immich-openapi-specs.json`、`packages/sdk/src/fetch-client.ts`、`mobile/generated/openapi/`、`server/src/queries/*.sql`、
Dart 生成代码（`*.g.dart`、`*.drift.dart`、`*.freezed.dart`、`router.gr.dart`、`lib/generated/`）。
改了 server 的 controller / DTO 后运行 `just oapi` 统一重新生成。

## Fork 维护准则

这是长期跟随上游的分支，**合并上游的成本**是第一位的考量：

- **最小化对上游文件的改动**。新功能优先放在新文件 / 新模块里，只在上游文件里留最小的接入点（注册一个
  controller、加一个配置项）。能用配置解决的不改代码。
- **每一处对上游文件的改动都要登记在 `docs/imemory/README.md` 的「定制清单」**：改了哪个文件、为什么、
  合并上游冲突时怎么处理。没有登记的改动在下次升级时很容易被冲突解决时误删。
- **在上游的文件里遵循上游的风格**：上游规定不写代码注释、靠命名表达意图；不要往上游文件里加中文注释，
  否则每次合并都会多出无谓的冲突。imemory 自有的文件（`nas/`、`justfile`、`docs/imemory/`、新增的模块）用中文注释，
  说明「为什么」而不是复述代码。
- **翻译**：上游只允许改 `i18n/en.json`，其他语言由 Weblate 同步。本分支新增的 key 同时写进
  `en.json`、`zh_Hans.json`、`ja.json`，然后 `just i18n`（它对整个 `i18n/` 目录做排序格式化，提交前用 `git diff --stat i18n/`
  确认只动了这三个文件）；不要改上游已有 key 的译文（会和上游的翻译更新冲突）。
- **数据库迁移只能前进**。NAS 上是真实的照片库：新增迁移前想清楚存量数据如何回填 / 给默认值；
  上线带迁移的版本前先确认有数据库备份（immich 自带每日备份，见 `docs/imemory/nas-deploy.md`）。
  自己新增的迁移文件名带上 `Imemory` 前缀，便于和上游的迁移区分。

## API 兼容

手机上跑的是官方 App，它只认识上游的 API。改服务端契约时按这张表判断：

| 变更                                   | 官方 App           | 做法                                                     |
| -------------------------------------- | ------------------ | -------------------------------------------------------- |
| 响应加字段                             | 忽略               | 可以加                                                   |
| 请求加字段                             | 不会发             | 服务端必须能处理**不带它**的请求（给默认值，别设成必填） |
| 加枚举值                               | 遇到未知值         | 尽量避免出现在官方 App 会读到的响应里                    |
| 加端点                                 | 不调用             | 安全                                                     |
| **删字段 / 改语义 / 改已有端点的行为** | **会崩或行为错乱** | **不做**                                                 |

## 开发准则

- 快捷指令请查看 justfile（`just` 列出全部）。
- 复用代码，避免冗余：新增、修改代码前先检查是否已有类似功能可以复用。
- 代码风格与周围代码保持一致；上游文件遵循上游风格（见上）。
- 使用第三方库时以最新文档为准（可以用 context7 的 MCP 工具查）。
- 不要过度抽象：只有一个真实使用者时，直接把逻辑写在它所属的模块里。
- **每次开发任务后按改动范围运行 lint 并修复**：server → `just slint`；web → `just wlint`；
  machine-learning → `just mllint`；mobile → `just mlint`；改了 API → `just oapi`；改了翻译 → `just i18n`。
- **测试只跑与改动相关的部分**，到文件级：`just stest src/services/smart-info.service.spec.ts`。
  全量单测较慢，需要时再跑；e2e 需要先 `just e2e-up` 起测试环境。
- 改了模型默认值、系统配置默认值等，记得同步修改依赖默认值的单元测试。
- 除非用户指定，不要修改不是你写的代码，也不要「顺手」重构上游代码。

## 测试与发布（摘要）

完整流程见 `docs/imemory/workflow.md`，这里只列要点：

1. 开发：`just dev` 起热重载开发栈（http://localhost:3000），或 `just web-remote <NAS 地址>` 只跑前端。
2. 测试：相关单测 + lint；涉及 API / 任务 / 数据库时补 e2e 或 medium 测试。
3. （可选）本地验证生产镜像：`just local-build` + `just local-up`（http://localhost:2283）。
4. 提交并推送到 `origin/main`，CI（`imemory images`）自动构建镜像推到 `ghcr.io/jh-wen/imemory-*`；
   然后 `just nas-release`：等 CI 完成 → NAS 拉取 → 启动并等待 healthy（`http://<nas-host>:2283`）。
   镜像 tag 是 `<版本>-<提交 sha>`，出问题 `just nas-rollback`；跨数据库迁移的回滚用 `just nas-restore-db`。

CI：本分支只保留 7 个工作流——`imemory images`（构建镜像推 GHCR）、`imemory android`（手动构建安卓 APK）、
`imemory mcp`（MCP server 的检查）、`Test`、`Static Code Analysis`（只用 Dart 官方分析器，不用 DCM）、`Migration Order`，以及暂时禁用的
`Build Mobile`；其余上游工作流已删除。详见 `docs/imemory/workflow.md` 的 CI 一节。

## AI Agent 与用户交互须知

- 思考可以用任何语言，但与用户交流时必须使用简体中文。
- commit message 沿用上游的 conventional commits 格式：`feat(server): ...`、`fix(web): ...`、
  `chore(nas): ...`、`docs: ...`；合并上游用 `chore: merge upstream vX.Y.Z`。
- 不要向 `upstream` 推送，不要在上游仓库创建 issue / PR / 评论。
