# imemory 文档

imemory 是 [immich](https://github.com/immich-app/immich) 的个人定制分支。这里是本分支自己的文档；
immich 本身的用户 / 开发文档在 `docs/docs/`（即 https://docs.immich.app ）。

| 文档                                          | 内容                                                            |
| --------------------------------------------- | --------------------------------------------------------------- |
| [workflow.md](workflow.md)                    | 开发 → 测试 → 发布的完整流程、架构速览、上游 CI、同步上游       |
| [android.md](android.md)                      | 自建安卓 APK：构建、签名、安装与已知限制                        |
| [mcp.md](mcp.md)                              | MCP server：让 Claude Code / Hermes 等 agent 检索、导入、整理照片 |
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
| 上游基线 | `v4.0.1`（2026-12-21）                                               |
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
| `README.md` | 整体重写为 iMemory 自己的英文 README（定位、截图、与 Immich 的对照、功能、快速开始、文档、许可证与致谢）；中文版是新增的 `README.zh-CN.md` | 仓库首页要反映 iMemory 现在的样子；上游 README 的社区链接、Demo、多语言列表与本项目无关 | 合并上游时保留我们的版本，丢弃上游对 README.md 的改动；`readme_i18n/` 不动 |
| `.gitignore` | 新增 `/.env` 排除规则 | 根目录 `.env` 存放生图等本地私钥，不能被误提交 | 保留这一行 |
| `mobile/android/app/build.gradle`                   | `defaultConfig` 里 `applicationId` 改为 `com.jhwen.imemory`、`app_name` 改为 `iMemory`；`namespace` 与签名配置不动  | 自建 APK 要和官方 Immich App 共存，显示名也要能区分（见 [android.md](android.md)）                                      | 保留这两处取值；上游若重排 `defaultConfig`，在新位置设成同样的值 |
| `.github/workflows/test.yml`                        | `Lint Web` 的 runner 从 `mich` 改为 `ubuntu-latest`；删除 `e2e-tests-ml` job 及 `success-check-e2e` 对它的依赖      | 上游自托管 runner / GPU 服务器在本仓库不存在，会一直排队                                                                | 保留我们的改动；上游若新增指定自托管 runner 的 job 也照此处理  |
| `.github/workflows/static_analysis.yml`             | `mise //mobile:analyze --full` 改为 `mise //mobile:analyze:dart`                                                    | 去掉需要付费授权的 DCM，只用 Dart 官方分析器                                                                            | 保留我们的改动                                                 |
| `pnpm-lock.yaml` | 新增 `packages/mcp` 一节及 `@modelcontextprotocol/sdk` 等依赖条目（`pnpm-workspace.yaml` 本来就包含 `packages/*`，不用改） | 新包 `@imemory/mcp` 的依赖 | 冲突时取上游版本，再 `pnpm install` 重新生成（会把 `packages/mcp` 加回来），提交前确认 `pnpm install --frozen-lockfile` 能过 |
| `.github/workflows/` 下 23 个上游工作流             | 删除（列表见 workflow.md §7）                                                                                       | 只对 immich 官方仓库有意义，在本仓库失败或排队                                                                          | `just upstream-merge` 自动保持删除；上游新增的工作流需自行判断 |
| `mobile/lib/main.dart`                              | 主题来源换成 `imemory/design/im_theme.dart`；`themeMode` 优先读进程内的即时预览；根节点用 `AnnotatedRegion` 翻转状态栏 / 导航栏图标；`ImmichThemeProvider` 的子树再包一层 `ImThemeScope`（它用 `copyWith(extensions:)` 整体替换扩展，会把 `ImColors` 挤掉，导致新 UI 永远是浅色）；App 名改为 `iMemory` | 新 UI 使用自己的 `ThemeExtension` 与字体；切换深浅色要立即生效，且上游页面也跟随                                      | 保留这几处；上游若重排 `MaterialApp` 参数，把同样的主题接回去  |
| `mobile/lib/pages/common/tab_shell.page.dart`       | `TabShellPage.build` 直接返回 `ImemoryShellPage`（`@RoutePage` 保留）                                               | 登录后的落点换成新首页，所有既有跳转自动生效；路由表不动                                                                | 保留一行委托；上游若改了 `TabShellPage` 的职责，先确认落点仍正确 |
| `mobile/lib/pages/login/login.page.dart`            | `LoginPage.build` 返回 `ImLoginPage`（`@RoutePage` 保留）                                                           | 登录页换成新设计；完整上游表单作为「其他登录方式」保留                                                                  | 保留委托；上游登录逻辑变更时同步 `ImLoginPage` 的调用          |
| `mobile/lib/pages/backup/backup.page.dart`、`mobile/lib/pages/backup/backup_album_selection.page.dart`、`mobile/lib/presentation/pages/create_album.page.dart`、`mobile/lib/presentation/pages/trash.page.dart`、`mobile/lib/presentation/pages/place.page.dart`、`mobile/lib/pages/library/locked/pin_auth.page.dart`、`mobile/lib/pages/library/shared_link/shared_link.page.dart`、`mobile/lib/presentation/pages/memory_list.page.dart`、`mobile/lib/presentation/pages/local_album.page.dart`、`mobile/lib/pages/library/folder/folder.page.dart`、`mobile/lib/pages/settings/sync_status.page.dart`、`mobile/lib/presentation/pages/download_info.page.dart`、`mobile/lib/pages/common/app_log.page.dart`；`mobile/lib/pages/library/partner/partner.page.dart` 只改 `PartnerPage.build`（`partnersStateProvider` 与 `PartnerSharedByList` 保留给上游测试） | 这些页面类的 `build` 直接返回 `imemory/pages/` 下的同功能页面（`@RoutePage` 保留）                                  | 备份、备份相册选择、新建相册从新导航和上游入口都能到达，必须走同一套视觉与状态逻辑                                      | 保留委托；上游若改页面构造参数，把参数转给新页面并确认行为一致 |
| `mobile/lib/widgets/common/mesmerizing_sliver_app_bar.dart` | `MesmerizingSliverAppBar` 改为只返回 `ImTimelineHeader`（类名与 `title` 参数保留），原来的大图背景实现删除 | 收藏、归档、锁定文件夹、最近添加 / 拍摄、视频、伙伴、地点详情、设备时间线共用这个页头；一处委托让这 9 个上游时间线页都换成 iMemory 扉页 | 保留委托；上游若给它加参数，转给 `ImTimelineHeader` 或忽略；`Timeline` 仍按这个类型计算 200 的吸附偏移，`ImTimelineHeader.expandedExtent` 要保持一致 |
| `mobile/lib/pages/backup/upload_detail.page.dart`、`backup_options.page.dart`、`backup_asset_detail.page.dart`、`mobile/lib/pages/common/app_log_detail.page.dart`、`headers_settings.page.dart`、`mobile/lib/pages/library/shared_link/shared_link_edit.page.dart`、`mobile/lib/presentation/pages/activities.page.dart` | 只把外层 `Scaffold(appBar: AppBar(...), body: X)` 换成 `ImPage(title: ..., child: X)`（请求头设置的「添加」与相册动态的「点赞」放进 `actions`），页面内容与逻辑不动 | 这些页面从新 UI 可达，换上 iMemory 页头与纸面背景后不再像另一个 App | 合并冲突时保留 `ImPage` 外壳，内容区按上游新版本取 |
| `mobile/lib/pages/login/change_password.page.dart` | `Scaffold` 外面包一层 `ImWash`、背景改透明 | 登录后强制改密码页也用纸面背景 | 保留这层包裹 |
| `mobile/lib/presentation/widgets/asset_viewer/asset_details/description.widget.dart` | 描述输入在只读模式下不可编辑：`IgnorePointer` 同时看 `readonlyModeProvider`，`saveDescription` 提前返回 | 收藏 / 归档等入口直接打开上游查看器，只读账号原本仍能改描述                                                             | 保留这两处判断；上游若重写描述组件，在新组件上恢复只读判断     |
| `mobile/lib/presentation/widgets/asset_viewer/asset_details/{date_time,location,rating}_details.widget.dart` | 只读模式下日期、地点、星级只展示不可编辑                                                                            | 上游查看器的详情面板是另一条写路径，与描述输入同样需要兜底                                                              | 保留只读判断；上游若拆分详情组件，在对应入口恢复               |
| `mobile/lib/presentation/pages/remote_album.page.dart` | 只读模式下相册菜单隐藏删除、邀请、改成员、共享链接与选项入口                                                        | 从查看器「所在相册」进入的上游相册页会按所有者身份执行写操作                                                            | 保留只读判断；上游若重排相册菜单回调，在新回调上继续判只读     |
| `mobile/pubspec.yaml`                              | 增加 `flutter_localizations`、`assets/imemory/illustrations/`、字体族 `ImSerif` / `ImSerifSC` / `ImSansSC`           | 新 UI 的本地化、插画与字体                                                                                              | 保留这些条目；上游升级 Flutter 时确认字体声明格式仍有效        |
| `mobile/pubspec.lock`                              | `flutter_localizations` 从传递依赖变为直接依赖                                                                       | 跟随 `pubspec.yaml`                                                                                                     | 保留；上游升级依赖后重新 `flutter pub get`                     |
| `mobile/android/app/src/main/res/mipmap-*`、`drawable*/splash.png`、`drawable*/android12splash.png`、`drawable*/background.png`、`drawable/ic_launcher_*`、`values/colors.xml`、`values*-v31/styles.xml` | 启动图标与启动页换成 iMemory 光圈标记与米色背景                                                                      | 自建 APK 不应再显示 immich 图标                                                                                        | 保留生成的资源；上游换图标时重新跑 `mobile/test/imemory/showcase/icon.dart` |
| `mobile/ios/Runner/Assets.xcassets/AppIcon.appiconset/*.png`、`LaunchImage.imageset/*.png`、`LaunchMark.imageset/*.png`、`LaunchBackground.imageset/*.png`、`Base.lproj/LaunchScreen.storyboard` | 图标换成 iMemory 光圈；启动图换成透明底光圈与米色 / 深色背景；`LaunchImage` 保持 80pt 供小组件使用，启动页另用 `LaunchMark`，storyboard 兜底背景改为米色 | iOS 图标和启动页不应再显示 immich 的花瓣                                                                                | 同上；重新跑 `icon.dart` 时它会一并生成启动图                  |
| `web/src/app.css` | 顶部只加两行 `@import`（`im-theme.css`、`im-app.css`），其余全部样式放在自有文件里 | 让上游页面不逐页改类名也能跟随 iMemory 的纸、墨、光 | 保留两行 import；上游若重构 `app.css`，在新入口接回同样的 import |
| `web/src/lib/route.ts` | 新增 `Route.home()`、`Route.more()`、`Route.admin()` | 新首页 / 功能总览 / 管理总览的路由常量 | 保留三个方法；上游若改 `Route` 结构，按同样方式补 |
| `web/src/lib/components/layouts/UserPageLayout.svelte` | 内部改为 `ImShell`（首页 + 光圈抽屉），不再渲染侧栏；`title` / `actions` / `buttons` / `scrollMemory` 保持原契约，`sidebar` 仍接收但不再常驻渲染（标签 / 文件夹页改在正文提供树形入口） | 所有用户页面共用一套新导航与页头 | 保留外壳实现；上游若新增 props，转交给 `ImShell` |
| `web/src/lib/components/layouts/AdminPageLayout.svelte` | 改为 `ImShell variant="admin"`：面包屑最后一级作标题、整条路径作描述 | 管理后台与用户端同一外壳 | 同上 |
| `web/src/lib/components/layouts/AuthPageLayout.svelte` | 改为 55/45 插画 + 纸卡布局，窄屏上下堆叠 | 登录 / 注册 / 引导统一视觉 | 保留布局；上游新增插槽时接到纸卡里 |
| `web/src/routes/ErrorLayout.svelte` | 暖纸错误页：纸卡、可展开堆栈、首页 / 更新日志 / 日志三个入口 | 错误页也要像 iMemory | 整体保留 |
| `web/src/routes/+layout.svelte`、`+layout.ts`、`web/src/lib/utils.ts` | 启动时调用 `applyImBrand()`，把 `@immich/ui` 的 `<Logo>` 整体换成 iMemory 标志；注册语言包时套一层 `withImBrand()`，界面文案里的 Immich 显示为 iMemory；标题与 `theme-color` 同步 | 上游页面和弹窗全站生效，不用逐个改组件，也不用改上游译文 | 保留这三处接入；上游新增「说的就是上游项目」的文案时，在 `brand.ts` 的 `upstreamKeys` 里排除 |
| `web/src/app.html`、`web/static/{icon.svg,favicon.ico,apple-icon-180.png,manifest-icon-*.png,manifest.json,feature-panel.png,*_skeleton.png}` | 标签页 / 主屏图标、启动加载图、分享预览图、占位格换成 iMemory 的图形与纸色 | 打开网页第一眼看到的就是这些 | 保留我们的；图片冲突时重跑 `web/scripts/gen_imemory_brand.py` |
| `web/src/lib/components/album-page/AlbumViewer.svelte`、`share-page/IndividualSharedViewer.svelte`、`pages/SharedLinkPage.svelte`、`pages/SharedLinkErrorPage.svelte` | 访客看到的共享页改用 `ImWash` + `ImShareBar` + 纸面标题区，密码页复用 `AuthPageLayout`，失效页给出说明；打包下载的文件名前缀 `immich-shared` → `imemory-shared` | 共享页是给别人看的门面，原来还是上游的顶栏与标志 | 保留模板部分；上游改脚本逻辑（选择、上传、下载）时照常合并 |
| `web/src/lib/components/album-page/AlbumMap.svelte` | 新增可选的 `trigger` 片段，不传时仍是上游按钮 | 共享页要用自己的圆形按钮打开地图 | 保留 |
| `web/src/lib/modals/ServerAboutModal.svelte`、`web/src/lib/utils/handle-error.ts`（及核对这句报错的 spec） | 写死的 `Immich` 改为 `iMemory` | 同上 | 保留 |
| `server/src/emails/components/{immich.layout,footer.template}.tsx`、`emails/{test,welcome}.email.tsx`、`services/notification*.service.ts`、`services/passkey.service.ts`（及对应 spec） | 邮件的标志、配色、标题与通行密钥的显示名改为 iMemory；页脚只留「基于 Immich，AGPL v3」 | 邮件原来带官方标志和官方 App 下载入口 | 保留；页脚的上游署名与许可证不要删 |
| `mobile/lib/main.dart`、`mobile/lib/pages/common/splash_screen.page.dart`、`mobile/lib/services/localization.service.dart` | 语言包的 `assetLoader` 从 `CodegenLoader` 换成 `ImBrandLoader`（`imemory/design/im_brand.dart`），界面文案与后台通知里的 Immich 显示为 iMemory；启动报错页的 `title` 同步 | 上游页面的文案一次换完，不用改上游译文 | 保留这三处接入；上游新增 `CodegenLoader()` 的使用点时一并换掉；说的就是上游项目的文案在 `im_brand.dart` 与 `web/.../brand.ts` 的排除名单里同步增减 |
| `mobile/android/app/src/main/AndroidManifest.xml`、`res/values/strings.xml`、`kotlin/.../widget/{PhotoWidget,configure/RandomConfigure}.kt`、`mobile/lib/services/{download,immich_logger}.service.dart`、`mobile/lib/widgets/settings/beta_sync_settings/sync_status_and_actions.dart` | 写死的名字改为 iMemory：分享 / 打开方式菜单、桌面小组件提示、下载目录 `DCIM/iMemory`、导出的日志与数据库文件名 | 这些文字不走语言包 | 保留；上游新增写死的 `Immich` 时照改。类名、包名、`immich::` 之类的内部标识与 `immich://` 链接不要动 |
| `mobile/assets/immich-{logo,text,splash}*` | 文件名不变，图形换成 iMemory（`immich-logo.json` 未使用，未动） | 手机端加载动画和少数遗留页面仍引用这些图 | 冲突时重跑 `web/scripts/gen_imemory_brand.py` |
| `web/src/routes/+page.ts` | 登录后落点 `/photos` → `/home` | 新首页 | 保留 |
| `web/src/routes/auth/login/+page.ts` | 回跳兜底改为 `/home`，标题改用 `imemory_login_title` | 跟随落点 | 保留 |
| `web/src/routes/auth/login/+page.svelte` | 分隔线加 `relative`；次要登录按钮（Passkey / OAuth）加 `im-auth-secondary` 纸面样式 | 修掉「或」浮出纸卡与黑按钮突兀 | 保留类名；上游重排按钮时在新按钮上补 |
| `web/src/routes/admin/+page.ts`、`admin/+page.svelte` | `+page.ts` 不再重定向到系统设置；`+page.svelte` 渲染 `ImAdminOverview` | 新增管理总览页 | 保留；上游若给 `/admin` 加内容，合并进总览 |
| `web/src/routes/(user)/places/+page.svelte` | 地点列表上方渲染 `ImFootprint`（足迹星图，兼作地图入口；搜索时隐藏但不卸载） | 与移动端地点页一致：一眼看到去过哪些地方、大致方位与照片规模，点进地图看细节 | 保留这一处挂载；上游重排页面时放回列表上方 |
| `web/src/routes/(user)/places/PlacesCardGroup.svelte`、`PlacesList.svelte` | 卡片上的城市名改用 `imPlaceNames.label(city)`；地点搜索同时匹配原名与本地化名 | 照片里存的是 GeoNames 罗马字 / 拼音，界面显示中 / 日文名（数据来自 `/imemory/places/footprint`） | 保留这两处；上游改卡片结构时在新位置换回 `imPlaceNames.label` |
| `web/src/lib/stores/preferences.store.ts`、`web/src/routes/(user)/places/PlacesControls.svelte`、`PlacesList.svelte` | `PlacesGroupBy` 加 `Region` 并设为默认；分组下拉框多一项「按地区分组」；`PlacesList` 的分组表多一项，调用 `lib/imemory/data/place-groups.ts` | 地点墙按都道府县 / 地级市分组，与移动端一致（区域来自 `/imemory/places/footprint` 的 `places[].regionKey`） | 保留枚举值、默认值和这两处接入；上游改分组机制时把 `groupPlacesByRegion` 接到新位置 |
| `server/src/repositories/map.repository.ts` | 末尾追加 `getImemoryPlaceClusters` / `getImemoryPlaceNames` 及对应类型，顶部多两个 node 导入 | 足迹按区域聚合与地名本地化（`services/imemory-place.service.ts`）；放在 MapRepository 里是为了不改 BaseService 的依赖注册 | 保留追加的方法；上游改这个文件时冲突只会在末尾 |
| `server/src/controllers/index.ts`、`server/src/services/index.ts` | 各登记一行 `ImemoryPlaceController` / `ImemoryPlaceService` | 新端点 `GET /imemory/places/footprint`（官方 App 不调用，兼容无影响） | 保留这两行 |
| `server/package.json` | `files` 增加 `imemory` | 让中 / 日文地名对照表 `server/imemory/place-names.json.gz` 随服务端打进镜像 | 保留这一项 |
| `web/src/routes/(user)/photos/.../+page.svelte`、`search/.../+page.svelte`、`people/+page.svelte`、`albums/[albumId]/.../+page.svelte` | 页头、搜索顶栏、人物卡、相册 hero 的接入点，其余仍用上游组件 | 关键页面的「皮」 | 按行保留；上游重排这些区块时在新位置补同样的类 |
| `web/src/lib/components/timeline/Month.svelte` | 日期标题改为 `im-timeline-day-title`（衬线 + 渐隐线），高度对齐页头 48px | 时间线不再像 immich | 保留类名；上游改日期行结构时在新结构上补 |
| `web/src/lib/components/album-page/AlbumCard.svelte` | 卡片改用 `im-album-card`：纸面、14 圆角封面、衬线标题 | 相册列表统一 | 同上 |
| `web/src/routes/(user)/people/PeopleCard.svelte` | 肖像外圈渐变环（`im-person-ring`） | 人物页统一 | 同上 |
| `web/src/lib/components/shared-components/settings/SettingAccordion.svelte` | 手风琴改为纸卡 + 图标芯片（`@mdi/js` → `ImGlyph` 映射，未知图标仍用上游 `Icon`） | 设置页统一，且不新增依赖 | 保留映射表；上游新增分区图标时补一行 |
| `web/src/lib/components/asset-viewer/AssetViewer.svelte`、`AssetViewerNavBar.svelte` | 查看器底色改 `--im-viewer`；详情面板纸面化；关闭详情时左下显示日期 / 类型 / 分辨率胶囊；顶栏加渐隐遮罩 | 查看器是最高频页面 | 保留胶囊与类名；上游重排查看器时在新结构里补 |
| `i18n/en.json`、`zh_Hans.json`、`ja.json` | 新增 86 个 `imemory_*` 键 | 新导航 / 首页 / 更多 / 管理 / 登录文案 | 三份同时保留；不要覆盖上游已有 key 的译文 |
| `web/test/common/handlers.ts` | `getMyCalendarHeatmap` 按 mock 照片逐日统计（上游返回空序列）；新增 `getFootprint`（空足迹） | 首页「本周」脉冲、地点页足迹与截图测试需要；v4 起其余 handler 上游已自带 | 保留这两个 handler |
| `web/src/routes/auth/onboarding/+page.svelte`、`auth/change-password/+page.ts`、`auth/pin-prompt/+page.svelte` | 完成 / 取消后的落点从 `/photos` 改为 `/home` | 新首页 | 保留落点 |
| `web/src/routes/(user)/tags/.../+page.svelte` | 父标签有照片时，子标签树改为正文里的可展开「浏览」块 | 不再有常驻侧栏后，父标签的子标签仍需可达 | 保留 details 块；上游若重排该页，在时间线上方补同样的入口 |
| `web/src/routes/(user)/albums/page.spec.ts` | 侧栏断言改为抽屉菜单断言 | 侧栏已移除 | 保留菜单断言；上游改页面结构时同步 |
| `web/test/medium/app.ts` | `sidebar` 页面对象改为直接 `page.goto` 目标页（去掉 `purchaseInfo`）；`navbar` 的退出登录 / 换头像改走光圈抽屉，`logoLink` 换成经抽屉导航的 `menu.navigate` | 侧栏与顶栏已移除；缓存类用例仍要走真实的客户端导航 | 保留直达实现与抽屉导航；上游若恢复侧栏可还原 |
| `e2e/src/specs/web/websocket.e2e-spec.ts` | `#sidebar` 改为 `.im-server-status` | Server Online 移进抽屉菜单 | 保留新定位器 |
| `web/src/routes/+layout.svelte` | 浏览器标签页标题后缀 `- Immich` → `- iMemory` | 品牌一致 | 保留后缀 |
| `web/src/routes/(user)/folders/.../+page.svelte`、`tags/.../+page.svelte` | 多选时传 `hideNavbar`（与 `/photos` 一致） | 新页头会挡住批量操作工具条 | 保留；上游改多选结构时同步 |
| `web/test/medium/specs/albums/album.spec.ts`、`shared-link/shared-link.spec.ts`、`cache/fresh-data.spec.ts`、`imemory-shots.spec.ts` | 相册用例在选中后再记录位置（相册 hero 更高，选中会把照片滚入视口）；共享页回首页落点改为 `/home`；缓存用例经抽屉导航 | 跟随新布局与落点 | 保留；上游改这些用例时按新落点合并 |
| `e2e/src/specs/web/auth.e2e-spec.ts`、`maintenance/web/database-backups.e2e-spec.ts`、`maintenance/web/futo-backups.e2e-spec.ts` | 登录 / 引导 / 恢复备份后的落点 `/photos` → `/home`，登录页标题断言改为 `iMemory` | 跟随新首页 | 保留新落点 |
| `e2e/src/specs/maintenance/web/database-backups.e2e-spec.ts` | 「从引导页恢复备份」等待跳转加 15 秒超时，兜底改为打开 `/maintenance?continue=%2F` | 与下一行 futo-backups 同一个原因：失效 token 的 websocket 被踢掉后不重连。上游兜底打开的 `/maintenance` 不带参数，后面的 `waitForURL('/maintenance?**')` 永远匹配不到 | 上游改了这段就以上游为准，否则保留 |
| `e2e/src/specs/maintenance/web/futo-backups.e2e-spec.ts` | 「从备份恢复」后等待跳到 `/maintenance` 加 15 秒超时 | 测试先给页面设了登录 cookie 再清库，页面的 websocket 带着失效 token 去连，在服务器重启前会被 API 踢掉，被踢掉的 socket 不会自动重连，页面停在「Server is restarting」。原来的 `waitForURL` 没有超时（配置里没有 `navigationTimeout`），会一直等到用例 120 秒超时，`catch` 里直接打开 `/maintenance` 的兜底执行不到，服务器就一直留在维护模式，后面的维护用例 `signUpAdmin` 全部 404 | 上游改了这段就以上游为准，否则保留超时 |
| `server/src/repositories/media.repository.ts`（及 `test/medium/specs/repositories/media.repository.spec.ts`） | `getVideoFrame` 的输出流不再发 `close` 事件，改为等 ffmpeg 退出且数据收完 | fluent-ffmpeg 在输出流关闭 20ms 后就判定失败，机器忙时 ffmpeg 退出稍慢，视频封面会报 `Output stream closed`（上游 v4.0.1 的问题） | 上游修好后用上游的写法，删掉这一行 |
| `server/src/schema/migrations/1796376249454-KeepClipModelForExistingInstances.ts` | 迁移写入的模型名 `ViT-B-32__openai` → 我们的默认模型 | 上游 v4 换默认模型时，用这个迁移把没显式配置过模型的老库钉在旧默认值上。我们的旧默认值不是它：照搬会让 NAS 悄悄切到只懂英文的模型，已有向量也对不上 | 保留；上线执行过之后就不要再改它的内容。以后上游再出现同类「保留旧默认值」的迁移，一样要检查 |
| `web/test/unit/app.ts`、`web/src/routes/auth/{login,change-password,pin-prompt,onboarding}/page.spec.ts`、`web/src/routes/(user)/tags/.../page.spec.ts`、`web/test/medium/specs/auth/login.spec.ts` | 落点断言 `/photos` → `/home`；标签页的侧栏断言改看正文面包屑 / 子标签；队列详情的标题断言限定在 `main` 内 | 跟随新首页；新外壳的页头也有一个同名标题 | 保留 |
| `web/test/medium/specs/asset-viewer/profile-picture.spec.ts`、`web/test/medium/specs/purchase/purchase-info.spec.ts` | 前者去掉顶栏头像的断言；后者删除 | 新外壳没有顶栏头像，也没有侧栏里的购买提示 | 保留；上游再改 `purchase-info.spec.ts` 时继续删除 |

### 新增的文件

| 文件                                   | 作用                                                                                                                                                           |
| -------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `AGENTS.md`、`CLAUDE.md`               | 开发准则（`CLAUDE.md` 只引用 `AGENTS.md`）。上游从 v4 起也有根目录 `AGENTS.md`（以及 `server/`、`web/` 等子目录里的，那些原样保留），冲突时保留我们的版本，把上游新增的有用内容翻译合并进来 |
| `README.zh-CN.md`                      | 中文版 README                                                                                                                                                  |
| `justfile`                             | 常用指令                                                                                                                                                       |
| `.github/workflows/imemory-images.yml` | 构建 NAS 用的镜像并推到 GHCR（上游不会有同名文件，不会冲突）                                                                                                   |
| `.github/workflows/imemory-mcp.yml`    | `packages/mcp`、`packages/sdk` 或锁文件变化时，在 Ubuntu 与 Windows 上跑 MCP 的 lint、类型、单测、打包与产物冒烟测试 |
| `packages/mcp/`                        | MCP server（`@imemory/mcp`，private），给 agent 检索 / 导入 / 整理照片、建相册、设置共享。见 [mcp.md](mcp.md) |
| `.github/workflows/imemory-android.yml` | 手动触发、在 `ubuntu-latest` 上构建自建安卓 APK（artifact，可选挂 Release）。详见 [android.md](android.md)                                                     |
| `nas/`                                 | NAS 编排文件、部署脚本、配置模板                                                                                                                               |
| `.claude/skills/codex-review-loop/`    | Codex 循环外审的项目级 skill（从个人 skill 复制，末尾加了本项目的审查要点）                                                                                    |
| `docs/imemory/`                        | 本分支文档                                                                                                                                                     |
| `server/imemory/place-names.json.gz`、`server/tool/imemory_place_names.py` | 中 / 日文地名对照表（约 6 万条，1.1MB）与生成脚本：从 GeoNames `alternateNamesV2` 挑出 `cities500` 地点、都道府县（admin1）、中国地级市（admin2）的中文与日文名。数据来自 [GeoNames](https://www.geonames.org/)（CC BY 4.0）。上游换 geodata 版本时重跑脚本即可，缺名字的地点退回原名 |
| `server/src/{controllers,services,dtos}/imemory-place.*` | 足迹端点：本人照片按城市汇总 → 按坐标匹配 geodata 地点 → 日本按都道府县、中国按地级市、其他按地点聚合，并按界面语言给出本地化名；同一响应带回地点列表（含时间线伙伴）里每个城市的显示名与所属区域（地点墙按它分组） |
| `mobile/lib/imemory/`                  | 新移动端 UI：`design/`（token / 主题 / 文案）、`widgets/`（纸卡、图标、照片、导航、分段控件、滚动羽化、弹窗 / 面板）、`pages/`（首页、时光流、查看器、相册与相册选项、人物、搜索、设置与设置子页、备份与备份相册、语言、更多、引导与登录）、`providers/`、`routing/`。数据仍走上游的 repository / service |
| `mobile/assets/imemory/`               | 新 UI 的插画（7 张 WebP，约 0.8MB）与字体子集（Fraunces + Noto Serif/Sans SC，约 2.2MB）                                                                        |
| `mobile/test/imemory/`                 | 截图验收（27 个场景，`showcase/shots.dart`）、启动图标生成（`showcase/icon.dart`）与仅在测试里使用的演示照片                                                    |
| `mobile/tool/gen_imemory_fonts.py`     | 按 UI 源码字符集重新生成中文字体子集                                                                                                                            |
| `docs/imemory/design/`                 | 移动端设计体系文档与 [`screenshots/mobile/`](design/screenshots/mobile/) 基准截图；[`mobile-page-audit.md`](design/mobile-page-audit.md) 是逐页检查清单             |
| `web/src/lib/imemory/`                 | 新网页端 UI：`design/`（token / 主题 CSS / 字形 / 字体）、`components/`（图标、纸卡、光圈、圆形按钮）、`shell/`（`ImShell` 与菜单）、`pages/`（首页、更多、管理总览）、`data/`（首页取数）。数据仍走上游的 `lib/queries` / managers / SDK |
| `web/src/routes/(user)/home/`、`(user)/more/` | 新首页与功能总览路由（各含一个只做鉴权的 `+page.ts`）                                                                                                  |
| `web/scripts/gen_imemory_brand.py`、`web/static/imemory/brand/` | 品牌图片生成脚本（网页图标、站内标志、分享预览图、手机端遗留标志）与站内标志 SVG；改图形只改脚本再重跑 |
| `web/static/imemory/illustrations/`    | 从移动端复制的 7 张 WebP 插画，用于登录页与空状态                                                                                                              |
| `web/src/lib/imemory/design/im-app.css` | iMemory 的全局基底与工具类（纸卡、衬线、时间线日期、查看器日期胶囊、搜索顶栏、设置卡、相册 hero），由 `app.css` import |
| `web/test/medium/specs/imemory-shots.spec.ts` | Playwright 视觉验收：宽 / 窄 / 深色 / 登录，截图输出到 `docs/imemory/design/screenshots/web/`；只在 `IMEMORY_SHOTS=1` 时本地生成 |
| `web/test/medium/specs/imemory-shell.spec.ts` | 新外壳的行为测试：抽屉打开时按键不会穿透到时间线快捷键 |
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
