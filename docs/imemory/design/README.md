# iMemory 设计体系

iMemory 不是「换了配色的 Immich」，而是一套按「记忆」重新组织的移动端界面。一句话定位：

> **一本会发光的相册。** 照片是主角，纸、光和留白是装帧；导航不是一排 Tab，而是首页右下角的一颗光圈。

三条不可让步的原则：

1. **一屏一个焦点。** 用户同一时间只该看一件事。首页只有那张「今天值得记住的照片」；其余信息折叠进菜单、纸签和可拉起的详情。
2. **用物件讲话。** 能用一个图标、一张照片、一条细线、一个动效表达的，不写一句话。文字只做注解，不承担结构。
3. **记忆要能被再次发现。** 往日今天、人物、地点、相册都是入口；不是功能列表，而是回忆的不同抽屉。

## 文档索引

| 文档 | 内容 |
| --- | --- |
| [visual-language.md](visual-language.md) | 色彩、字体、间距、圆角、阴影、纸纹、动效 token；浅色 / 深色完整取值 |
| [icons-and-illustrations.md](icons-and-illustrations.md) | 手绘图标族、插画与照片素材规范、体积预算、生成与压缩流程 |
| [navigation.md](navigation.md) | 无底部 Tab 的导航结构、光圈菜单、二级页面与返回、深链 |
| [screens.md](screens.md) | 首页、时光流、查看器、相册、人物、搜索、设置、引导 / 登录的逐屏设计说明 |
| [feature-parity.md](feature-parity.md) | 上游每个功能在新 UI 里的入口位置，以及主题色、图标与启动页的处理 |
| [web-handoff.md](web-handoff.md) | 交给网页端复用的 token 映射、响应式规则与组件配方 |
| [mobile-page-audit.md](mobile-page-audit.md) | **逐页检查清单**：用户反馈对照、每个页面的浅 / 深色状态、修掉的问题与已知限制 |
| [web.md](web.md) | 网页端设计：导航结构、关键页面、功能 → 入口对照、基准截图（[`screenshots/web/`](screenshots/web/)） |

## 一眼看懂

- **底色**：暖白纸 `#FAF7F1`，不是纯白；深色是暖黑 `#14130F`。
- **主色**：晒过太阳的鼠尾草绿 `#5D7A69`；点缀陶土 `#B96A52` 与暖金 `#C08A43`。
- **字**：中文标题用衬线（内嵌 Noto Serif SC 子集），数字与拉丁先落 Fraunces；正文用 GoogleSans + Noto Sans SC 子集。
- **形状**：4 的倍数间距，20 的页边距，10 / 14 / 18 / 24 / 30 / 38 的圆角阶梯，0.8px 暖色描边，大而软的暖阴影。
- **导航**：首页一整屏；右下角 `58dp` 光圈打开右侧 88% 宽的菜单；其余页面全部 `push` 在首页之上。
- **动效**：160ms 按压 / 280ms 页面 / 560ms 大画布；只用三种曲线，尊重系统「减少动态效果」。

## 验收截图

全部由 `flutter test test/imemory/showcase/shots.dart` 在 390×844（2x PNG）下渲染，位于
[`screenshots/mobile/`](screenshots/mobile/)。改 UI 后必须重出图，不手截。

| | |
| --- | --- |
| ![首页](screenshots/mobile/01-home.png) | ![菜单](screenshots/mobile/02-menu.png) |
| 首页：一整张记忆画布 | 展开的导航菜单 |
| ![时光流](screenshots/mobile/06-library.png) | ![查看器](screenshots/mobile/08-viewer.png) |
| 时光流：按天分组、首图 2×2 | 查看器：照片 + 可拉起的纸 |
| ![相册](screenshots/mobile/09-albums.png) | ![人物](screenshots/mobile/11-people.png) |
| 相册架 | 人物墙 |
| ![搜索](screenshots/mobile/13-search.png) | ![设置](screenshots/mobile/15-settings.png) |
| 搜索：六扇门 | 设置 |
| ![引导](screenshots/mobile/16-welcome.png) | ![登录](screenshots/mobile/18-login.png) |
| 首次引导 | 登录 |

深色、空状态、加载状态见同目录 `03-home-dark.png`、`04-home-loading.png`、`05-home-empty.png`、
`07-library-empty.png`、`10-album.png`、`12-person.png`、`14-search-results.png`、`17-welcome-second.png`。

细节打磨新增：

| | | |
| --- | --- | --- |
| ![设置深色](screenshots/mobile/19-settings-dark.png) | ![菜单深色](screenshots/mobile/20-menu-dark.png) | 设置 / 菜单的深色 |
| ![备份](screenshots/mobile/21-backup.png) | ![备份深色](screenshots/mobile/22-backup-dark.png) | 备份页与深色 |
| ![准备中](screenshots/mobile/23-backup-preparing.png) | ![语言](screenshots/mobile/24-language.png) | 准备中状态 / 语言 |
| ![语言深色](screenshots/mobile/25-language-dark.png) | ![新建相册](screenshots/mobile/26-create-album.png) | 语言深色 / 新建相册 |

## 代码位置

- 设计 token：`mobile/lib/imemory/design/`
- 组件库：`mobile/lib/imemory/widgets/`
- 页面：`mobile/lib/imemory/pages/`
- 数据适配：`mobile/lib/imemory/providers/im_providers.dart`
- 路由桥：`mobile/lib/imemory/routing/`
- 截图：`mobile/test/imemory/showcase/`

上游的数据层、领域层、服务与 API 客户端一律不动；新 UI 通过 provider 适配层读取它们。
