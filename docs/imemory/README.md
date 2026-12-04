# imemory 文档

imemory 是 [immich](https://github.com/immich-app/immich) 的个人定制分支。这里是本分支自己的文档；
immich 本身的用户 / 开发文档在 `docs/docs/`（即 https://docs.immich.app ）。

| 文档                                          | 内容                                                            |
| --------------------------------------------- | --------------------------------------------------------------- |
| [workflow.md](workflow.md)                    | 开发 → 测试 → 发布的完整流程、架构速览、上游 CI、同步上游       |
| [android.md](android.md)                      | 自建安卓 APK：构建、签名、安装与已知限制                        |
| [nas-deploy.md](nas-deploy.md)                | 部署到 UGREEN NAS：一次性准备、发布、回滚、备份、硬件加速、排错 |
| [design/README.md](design/README.md)          | **移动端 UI 设计体系**：定位、原则、文档索引、截图              |
| [design/visual-language.md](design/visual-language.md) | 色彩、字体、间距、圆角、阴影、纸张质感、动效、无障碍   |
| [design/icons-and-illustrations.md](design/icons-and-illustrations.md) | 自绘图标族、插画规范与生成记录、字体子集、体积预算 |
| [design/navigation.md](design/navigation.md)  | 无底部 Tab 的导航：光圈、菜单、转场、深链、响应式               |
| [design/screens.md](design/screens.md)        | 关键页面结构、状态与已知不足                                    |
| [design/feature-parity.md](design/feature-parity.md) | **功能与入口对照**：上游每个功能在新 UI 里的真实入口             |
| [design/web-handoff.md](design/web-handoff.md) | 给网页端复用的 token、组件配方与桌面布局                       |
| [../../AGENTS.md](../../AGENTS.md)            | 开发准则（给人和 AI Agent 看的）                                |

## 基线

| 项       | 值                                                                   |
| -------- | -------------------------------------------------------------------- |
| 上游基线 | `v3.4.2`（2026-11-18）                                               |
| 分支策略 | `main` 基于上游正式 tag，升级时合并新的正式 tag（见 workflow.md §8） |

升级上游后更新这张表。

## 定制清单

**所有对上游文件的改动都登记在这里**，合并上游遇到冲突时逐项对照，确认自己的改动没有丢。
imemory 新增的文件（不会和上游冲突）单独列在后面。

### 修改的上游文件

| 文件                                                | 改动                                                                                                                | 原因                                                                                                                    | 合并上游时                                                     |
| --------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------- |
| `server/src/dtos/config.dto.ts`                     | `machineLearning.clip.modelName` 默认值 `ViT-B-32__openai` → `XLM-Roberta-Large-ViT-H-14__frozen_laion5b_s13b_b90k` | 默认模型只适合英文；该模型在上游的评测里中文 / 日文召回率都是第一梯队，英文也不差，且不依赖界面语言设置（可中日英混搜） | 保留我们的默认值；若上游重构了配置结构，在新位置重新设置       |
| `server/src/services/system-config.service.spec.ts` | 默认配置快照里的 CLIP 模型名                                                                                        | 跟随默认值                                                                                                              | 同上                                                           |
| `server/src/services/smart-info.service.spec.ts`    | 依赖默认模型的断言（模型名、向量维度 512 → 1024）                                                                   | 跟随默认值                                                                                                              | 同上                                                           |
| `docs/docs/install/config-file.md`                  | 配置示例里的 CLIP 模型名                                                                                            | 跟随默认值                                                                                                              | 同上                                                           |
| `README.md`                                         | 顶部加 imemory 简介与中文版链接                                                                                     | —                                                                                                                       | 保留顶部这段，其余用上游版本                                   |
| `mobile/android/app/build.gradle`                   | `defaultConfig` 里 `applicationId` 改为 `com.jhwen.imemory`、`app_name` 改为 `iMemory`；`namespace` 与签名配置不动  | 自建 APK 要和官方 Immich App 共存，显示名也要能区分（见 [android.md](android.md)）                                      | 保留这两处取值；上游若重排 `defaultConfig`，在新位置设成同样的值 |
| `.github/workflows/test.yml`                        | `Lint Web` 的 runner 从 `mich` 改为 `ubuntu-latest`；删除 `e2e-tests-ml` job 及 `success-check-e2e` 对它的依赖      | 上游自托管 runner / GPU 服务器在本仓库不存在，会一直排队                                                                | 保留我们的改动；上游若新增指定自托管 runner 的 job 也照此处理  |
| `.github/workflows/static_analysis.yml`             | `mise //mobile:analyze --full` 改为 `mise //mobile:analyze:dart`                                                    | 去掉需要付费授权的 DCM，只用 Dart 官方分析器                                                                            | 保留我们的改动                                                 |
| `.github/workflows/` 下 23 个上游工作流             | 删除（列表见 workflow.md §7）                                                                                       | 只对 immich 官方仓库有意义，在本仓库失败或排队                                                                          | `just upstream-merge` 自动保持删除；上游新增的工作流需自行判断 |
| `mobile/lib/main.dart`                              | 主题来源换成 `imemory/design/im_theme.dart`；`themeMode` 优先读进程内的即时预览；根节点用 `AnnotatedRegion` 翻转状态栏 / 导航栏图标；App 名改为 `iMemory` | 新 UI 使用自己的 `ThemeExtension` 与字体；切换深浅色要立即生效，且上游页面也跟随                                      | 保留这几处；上游若重排 `MaterialApp` 参数，把同样的主题接回去  |
| `mobile/lib/pages/common/tab_shell.page.dart`       | `TabShellPage.build` 直接返回 `ImemoryShellPage`（`@RoutePage` 保留）                                               | 登录后的落点换成新首页，所有既有跳转自动生效；路由表不动                                                                | 保留一行委托；上游若改了 `TabShellPage` 的职责，先确认落点仍正确 |
| `mobile/lib/pages/login/login.page.dart`            | `LoginPage.build` 返回 `ImLoginPage`（`@RoutePage` 保留）                                                           | 登录页换成新设计；完整上游表单作为「其他登录方式」保留                                                                  | 保留委托；上游登录逻辑变更时同步 `ImLoginPage` 的调用          |
| `mobile/lib/pages/backup/backup.page.dart`、`mobile/lib/pages/backup/backup_album_selection.page.dart`、`mobile/lib/presentation/pages/create_album.page.dart` | 三个页面类的 `build` 直接返回 `imemory/pages/` 下的同功能页面（`@RoutePage` 保留）                                  | 备份、备份相册选择、新建相册从新导航和上游入口都能到达，必须走同一套视觉与状态逻辑                                      | 保留委托；上游若改页面构造参数，把参数转给新页面并确认行为一致 |
| `mobile/lib/presentation/widgets/asset_viewer/asset_details/description.widget.dart` | 描述输入在只读模式下不可编辑：`IgnorePointer` 同时看 `readonlyModeProvider`，`saveDescription` 提前返回 | 收藏 / 归档等入口直接打开上游查看器，只读账号原本仍能改描述                                                             | 保留这两处判断；上游若重写描述组件，在新组件上恢复只读判断     |
| `mobile/lib/presentation/widgets/asset_viewer/asset_details/{date_time,location,rating}_details.widget.dart` | 只读模式下日期、地点、星级只展示不可编辑                                                                            | 上游查看器的详情面板是另一条写路径，与描述输入同样需要兜底                                                              | 保留只读判断；上游若拆分详情组件，在对应入口恢复               |
| `mobile/lib/presentation/pages/remote_album.page.dart` | 只读模式下相册菜单隐藏删除、邀请、改成员、共享链接与选项入口                                                        | 从查看器「所在相册」进入的上游相册页会按所有者身份执行写操作                                                            | 保留只读判断；上游若重排相册菜单回调，在新回调上继续判只读     |
| `mobile/pubspec.yaml`                              | 增加 `flutter_localizations`、`assets/imemory/illustrations/`、字体族 `ImSerif` / `ImSerifSC` / `ImSansSC`           | 新 UI 的本地化、插画与字体                                                                                              | 保留这些条目；上游升级 Flutter 时确认字体声明格式仍有效        |
| `mobile/pubspec.lock`                              | `flutter_localizations` 从传递依赖变为直接依赖                                                                       | 跟随 `pubspec.yaml`                                                                                                     | 保留；上游升级依赖后重新 `flutter pub get`                     |
| `mobile/android/app/src/main/res/mipmap-*`、`drawable*/splash.png`、`drawable*/android12splash.png`、`drawable*/background.png`、`drawable/ic_launcher_*`、`values/colors.xml`、`values*-v31/styles.xml` | 启动图标与启动页换成 iMemory 光圈标记与米色背景                                                                      | 自建 APK 不应再显示 immich 图标                                                                                        | 保留生成的资源；上游换图标时重新跑 `mobile/test/imemory/showcase/icon.dart` |
| `mobile/ios/Runner/Assets.xcassets/AppIcon.appiconset/*.png`、`LaunchImage.imageset/*.png`、`LaunchMark.imageset/*.png`、`LaunchBackground.imageset/*.png`、`Base.lproj/LaunchScreen.storyboard` | 图标换成 iMemory 光圈；启动图换成透明底光圈与米色 / 深色背景；`LaunchImage` 保持 80pt 供小组件使用，启动页另用 `LaunchMark`，storyboard 兜底背景改为米色 | iOS 图标和启动页不应再显示 immich 的花瓣                                                                                | 同上；重新跑 `icon.dart` 时它会一并生成启动图                  |

| `web/src/app.css` | 引入 `lib/imemory/design/im-theme.css`；追加 `@layer base` / `@layer utilities`：纸卡、衬线标题、时间线日期、查看器日期胶囊、搜索顶栏、设置卡、相册 hero | 让上游页面不逐页改类名也能跟随 iMemory 的纸、墨、光 | 保留 import 与两层追加；上游若重构 `app.css`，在新入口接回同样的 token |
| `web/src/lib/route.ts` | 新增 `Route.home()`、`Route.more()`、`Route.admin()` | 新首页 / 功能总览 / 管理总览的路由常量 | 保留三个方法；上游若改 `Route` 结构，按同样方式补 |
| `web/src/lib/components/layouts/UserPageLayout.svelte` | 内部改为 `ImShell`（首页 + 光圈抽屉），不再渲染侧栏；`title` / `actions` / `buttons` / `sidebar` / `scrollMemory` 契约不变 | 所有用户页面共用一套新导航与页头 | 保留外壳实现；上游若新增 props，转交给 `ImShell` |
| `web/src/lib/components/layouts/AdminPageLayout.svelte` | 改为 `ImShell variant="admin"`：面包屑最后一级作标题、整条路径作描述 | 管理后台与用户端同一外壳 | 同上 |
| `web/src/lib/components/layouts/AuthPageLayout.svelte` | 改为 55/45 插画 + 纸卡布局，窄屏上下堆叠 | 登录 / 注册 / 引导统一视觉 | 保留布局；上游新增插槽时接到纸卡里 |
| `web/src/routes/ErrorLayout.svelte` | 暖纸错误页：纸卡、可展开堆栈、首页 / 更新日志 / 日志三个入口 | 错误页也要像 iMemory | 整体保留 |
| `web/src/routes/+page.ts` | 登录后落点 `/photos` → `/home` | 新首页 | 保留 |
| `web/src/routes/auth/login/+page.ts` | 回跳兜底改为 `/home`，标题改用 `imemory_login_title` | 跟随落点 | 保留 |
| `web/src/routes/auth/login/+page.svelte` | 分隔线加 `relative`；次要登录按钮（Passkey / OAuth）加 `im-auth-secondary` 纸面样式 | 修掉「或」浮出纸卡与黑按钮突兀 | 保留类名；上游重排按钮时在新按钮上补 |
| `web/src/routes/admin/+page.ts`、`admin/+page.svelte` | `+page.ts` 不再重定向到系统设置；`+page.svelte` 渲染 `ImAdminOverview` | 新增管理总览页 | 保留；上游若给 `/admin` 加内容，合并进总览 |
| `web/src/routes/(user)/photos/.../+page.svelte`、`search/.../+page.svelte`、`people/+page.svelte`、`albums/[albumId]/.../+page.svelte` | 页头、搜索顶栏、人物卡、相册 hero 的接入点，其余仍用上游组件 | 关键页面的「皮」 | 按行保留；上游重排这些区块时在新位置补同样的类 |
| `web/src/lib/components/timeline/Month.svelte` | 日期标题改为 `im-timeline-day-title`（衬线 + 渐隐线），高度对齐页头 48px | 时间线不再像 immich | 保留类名；上游改日期行结构时在新结构上补 |
| `web/src/lib/components/album-page/AlbumCard.svelte` | 卡片改用 `im-album-card`：纸面、14 圆角封面、衬线标题 | 相册列表统一 | 同上 |
| `web/src/routes/(user)/people/PeopleCard.svelte` | 肖像外圈渐变环（`im-person-ring`） | 人物页统一 | 同上 |
| `web/src/lib/components/shared-components/settings/SettingAccordion.svelte` | 手风琴改为纸卡 + 图标芯片（`@mdi/js` → `ImGlyph` 映射，未知图标仍用上游 `Icon`） | 设置页统一，且不新增依赖 | 保留映射表；上游新增分区图标时补一行 |
| `web/src/lib/components/asset-viewer/AssetViewer.svelte`、`AssetViewerNavBar.svelte` | 查看器底色改 `--im-viewer`；详情面板纸面化；关闭详情时左下显示日期 / 类型 / 分辨率胶囊；顶栏加渐隐遮罩 | 查看器是最高频页面 | 保留胶囊与类名；上游重排查看器时在新结构里补 |
| `i18n/en.json`、`zh_Hans.json`、`ja.json` | 新增 82 个 `imemory_*` 键 | 新导航 / 首页 / 更多 / 管理 / 登录文案 | 三份同时保留；不要覆盖上游已有 key 的译文 |
| `web/test/common/data.ts`、`handlers.ts` | 补 `getQueues`、`getAllLibraries`、`searchUsers`、`getAssetStatistics`、`getClusterGroupUsers` 的 mock 与示例数据 | 管理总览与首页统计需要，截图测试也依赖 | 保留新增 handler；上游重写 mock 工具时迁移 |

| `web/src/app.css` | 引入 `lib/imemory/design/im-theme.css`；追加 `@layer base` / `@layer utilities`：纸卡、衬线标题、时间线日期、查看器日期胶囊、搜索顶栏、设置卡、相册 hero | 让上游页面不逐页改类名也能跟随 iMemory 的纸、墨、光 | 保留 import 与两层追加；上游若重构 `app.css`，在新入口接回同样的 token |
| `web/src/lib/route.ts` | 新增 `Route.home()`、`Route.more()`、`Route.admin()` | 新首页 / 功能总览 / 管理总览的路由常量 | 保留三个方法；上游若改 `Route` 结构，按同样方式补 |
| `web/src/lib/components/layouts/UserPageLayout.svelte` | 内部改为 `ImShell`（首页 + 光圈抽屉），不再渲染侧栏；`title` / `actions` / `buttons` / `sidebar` / `scrollMemory` 契约不变 | 所有用户页面共用一套新导航与页头 | 保留外壳实现；上游若新增 props，转交给 `ImShell` |
| `web/src/lib/components/layouts/AdminPageLayout.svelte` | 改为 `ImShell variant="admin"`：面包屑最后一级作标题、整条路径作描述 | 管理后台与用户端同一外壳 | 同上 |
| `web/src/lib/components/layouts/AuthPageLayout.svelte` | 改为 55/45 插画 + 纸卡布局，窄屏上下堆叠 | 登录 / 注册 / 引导统一视觉 | 保留布局；上游新增插槽时接到纸卡里 |
| `web/src/routes/ErrorLayout.svelte` | 暖纸错误页：纸卡、可展开堆栈、首页 / 更新日志 / 日志三个入口 | 错误页也要像 iMemory | 整体保留 |
| `web/src/routes/+page.ts` | 登录后落点 `/photos` → `/home` | 新首页 | 保留 |
| `web/src/routes/auth/login/+page.ts` | 回跳兜底改为 `/home`，标题改用 `imemory_login_title` | 跟随落点 | 保留 |
| `web/src/routes/auth/login/+page.svelte` | 分隔线加 `relative`；次要登录按钮（Passkey / OAuth）加 `im-auth-secondary` 纸面样式 | 修掉「或」浮出纸卡与黑按钮突兀 | 保留类名；上游重排按钮时在新按钮上补 |
| `web/src/routes/admin/+page.ts`、`admin/+page.svelte` | `+page.ts` 不再重定向到系统设置；`+page.svelte` 渲染 `ImAdminOverview` | 新增管理总览页 | 保留；上游若给 `/admin` 加内容，合并进总览 |
| `web/src/routes/(user)/photos/.../+page.svelte`、`search/.../+page.svelte`、`people/+page.svelte`、`albums/[albumId]/.../+page.svelte` | 页头、搜索顶栏、人物卡、相册 hero 的接入点，其余仍用上游组件 | 关键页面的「皮」 | 按行保留；上游重排这些区块时在新位置补同样的类 |
| `web/src/lib/components/timeline/Month.svelte` | 日期标题改为 `im-timeline-day-title`（衬线 + 渐隐线），高度对齐页头 48px | 时间线不再像 immich | 保留类名；上游改日期行结构时在新结构上补 |
| `web/src/lib/components/album-page/AlbumCard.svelte` | 卡片改用 `im-album-card`：纸面、14 圆角封面、衬线标题 | 相册列表统一 | 同上 |
| `web/src/routes/(user)/people/PeopleCard.svelte` | 肖像外圈渐变环（`im-person-ring`） | 人物页统一 | 同上 |
| `web/src/lib/components/shared-components/settings/SettingAccordion.svelte` | 手风琴改为纸卡 + 图标芯片（`@mdi/js` → `ImGlyph` 映射，未知图标仍用上游 `Icon`） | 设置页统一，且不新增依赖 | 保留映射表；上游新增分区图标时补一行 |
| `web/src/lib/components/asset-viewer/AssetViewer.svelte`、`AssetViewerNavBar.svelte` | 查看器底色改 `--im-viewer`；详情面板纸面化；关闭详情时左下显示日期 / 类型 / 分辨率胶囊；顶栏加渐隐遮罩 | 查看器是最高频页面 | 保留胶囊与类名；上游重排查看器时在新结构里补 |
| `i18n/en.json`、`zh_Hans.json`、`ja.json` | 新增 82 个 `imemory_*` 键 | 新导航 / 首页 / 更多 / 管理 / 登录文案 | 三份同时保留；不要覆盖上游已有 key 的译文 |
| `web/test/common/data.ts`、`handlers.ts` | 补 `getQueues`、`getAllLibraries`、`searchUsers`、`getAssetStatistics`、`getClusterGroupUsers` 的 mock 与示例数据 | 管理总览与首页统计需要，截图测试也依赖 | 保留新增 handler；上游重写 mock 工具时迁移 |

### 新增的文件

| 文件                                   | 作用                                                                                                                                                           |
| -------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `AGENTS.md`、`CLAUDE.md`               | 开发准则（`CLAUDE.md` 只引用 `AGENTS.md`）。上游 `main` 之后也加了 `AGENTS.md`，合并到含该文件的版本时会冲突：保留我们的版本，把上游新增的有用内容翻译合并进来 |
| `README.zh-CN.md`                      | 中文版 README                                                                                                                                                  |
| `justfile`                             | 常用指令                                                                                                                                                       |
| `.github/workflows/imemory-images.yml` | 构建 NAS 用的镜像并推到 GHCR（上游不会有同名文件，不会冲突）                                                                                                   |
| `.github/workflows/imemory-android.yml` | 手动触发、在 `ubuntu-latest` 上构建自建安卓 APK（artifact，可选挂 Release）。详见 [android.md](android.md)                                                     |
| `nas/`                                 | NAS 编排文件、部署脚本、配置模板                                                                                                                               |
| `.claude/skills/codex-review-loop/`    | Codex 循环外审的项目级 skill（从个人 skill 复制，末尾加了本项目的审查要点）                                                                                    |
| `docs/imemory/`                        | 本分支文档                                                                                                                                                     |
| `mobile/lib/imemory/`                  | 新移动端 UI：`design/`（token / 主题 / 文案）、`widgets/`（纸卡、图标、照片、导航、分段控件、滚动羽化、弹窗 / 面板）、`pages/`（首页、时光流、查看器、相册与相册选项、人物、搜索、设置与设置子页、备份与备份相册、语言、更多、引导与登录）、`providers/`、`routing/`。数据仍走上游的 repository / service |
| `mobile/assets/imemory/`               | 新 UI 的插画（7 张 WebP，约 0.8MB）与字体子集（Fraunces + Noto Serif/Sans SC，约 2.2MB）                                                                        |
| `mobile/test/imemory/`                 | 截图验收（27 个场景，`showcase/shots.dart`）、启动图标生成（`showcase/icon.dart`）与仅在测试里使用的演示照片                                                    |
| `mobile/tool/gen_imemory_fonts.py`     | 按 UI 源码字符集重新生成中文字体子集                                                                                                                            |
| `docs/imemory/design/`                 | 移动端设计体系文档与 [`screenshots/mobile/`](design/screenshots/mobile/) 基准截图；[`mobile-page-audit.md`](design/mobile-page-audit.md) 是逐页检查清单             |

| `web/src/lib/imemory/`                 | 新网页端 UI：`design/`（token / 主题 CSS / 字形 / 字体）、`components/`（图标、纸卡、光圈、圆形按钮）、`shell/`（`ImShell` 与菜单）、`pages/`（首页、更多、管理总览）、`data/`（首页取数）。数据仍走上游的 `lib/queries` / managers / SDK |
| `web/src/routes/(user)/home/`、`(user)/more/` | 新首页与功能总览路由（各含一个只做鉴权的 `+page.ts`）                                                                                                  |
| `web/static/imemory/illustrations/`    | 从移动端复制的 7 张 WebP 插画，用于登录页与空状态                                                                                                              |
| `web/test/medium/specs/imemory-shots.spec.ts` | Playwright 视觉验收：宽 / 窄 / 深色 / 登录，截图输出到 `docs/imemory/design/screenshots/web/`                                                          |
| `docs/imemory/design/web.md`、`design/screenshots/web/` | 网页端设计说明、导航图、功能 → 入口对照与 16 张基准截图                                                                                     |

### 仓库设置（不在文件里）

- 本地 `git config core.autocrlf false`、`core.longpaths true`（Windows）。
- `upstream` 远程的 push 地址设为 `DISABLED`。

## 机器学习模型选择

| 功能             | 默认模型                                                             | 说明                                                                                                                |
| ---------------- | -------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------- |
| 智能搜索（CLIP） | `XLM-Roberta-Large-ViT-H-14__frozen_laion5b_s13b_b90k`（本分支修改） | 多语言，中文召回 75.2%、日文 84.0%、英文 82.4%（上游 `docs/docs/features/searching.md` 的评测），约 4 GB 内存       |
| 人脸识别         | `buffalo_l`（未改）                                                  | 与语言无关                                                                                                          |
| OCR              | `PP-OCRv5_mobile`（未改）                                            | 本身就支持中文、日文、英文；想要更高精度可在设置里换成 `PP-OCRv6_small` / `PP-OCRv6_medium`（同样支持中日英，更慢） |

备选（都可在「管理 → 设置 → 机器学习」里切换，切换 CLIP 后需对智能搜索点「全部」重建）：

- `nllb-clip-base-siglip__v1`：中日效果接近、速度更快，但**按界面语言解释搜索词**，不适合混合语言搜索。
- `XLM-Roberta-Base-ViT-B-32__laion5b_s13b_b90k`：轻量，适合内存紧张的 NAS，效果明显差一些。
