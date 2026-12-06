<p align="center">
  <img src="docs/imemory/design/screenshots/mobile/01-home.png" width="220" alt="安卓上的 iMemory">
  &nbsp;&nbsp;
  <img src="docs/imemory/design/screenshots/web/01-home-wide.png" width="560" alt="网页上的 iMemory">
</p>

<h1 align="center">iMemory</h1>

<p align="center"><b>一本会发光的相册：自托管、有纪念感的个人照片库。</b><br>基于 <a href="https://github.com/immich-app/immich">Immich</a>，为「回忆」重新设计。</p>

<p align="center"><a href="README.md">English</a> | <b>简体中文</b></p>

---

iMemory 是 [Immich](https://github.com/immich-app/immich) 的个人定制分支（基于上游正式版 `v3.4.2`）。
Immich 的主要功能它都保留了——备份、时间线、相册、共享、人物、地点、智能搜索、管理后台——
只是换上了一套围绕一个想法重新做的界面：**照片库应该像一盒回忆，而不是一个文件管理器。**

视觉是暖白的纸、墨色的字和柔和的光，照片永远是主角。没有底部 Tab，也没有常驻侧栏：
首页是一整屏画布，其余所有页面都从角落里那颗圆形「光圈」按钮展开。

它跑在家里的绿联 NAS 上，镜像由本仓库自己的 CI 构建。服务端 API 没有改动，官方 Immich App 照样可以连接。

## 现在长什么样

### 移动端（安卓）

| 首页                                                                       | 菜单                                                                       | 全部照片                                                                      | 查看器                                                                       |
| -------------------------------------------------------------------------- | -------------------------------------------------------------------------- | ----------------------------------------------------------------------------- | ---------------------------------------------------------------------------- |
| <img src="docs/imemory/design/screenshots/mobile/01-home.png" width="190"> | <img src="docs/imemory/design/screenshots/mobile/02-menu.png" width="190"> | <img src="docs/imemory/design/screenshots/mobile/06-library.png" width="190"> | <img src="docs/imemory/design/screenshots/mobile/08-viewer.png" width="190"> |

| 相册                                                                         | 搜索                                                                         | 备份                                                                         | 设置（深色）                                                                        |
| ---------------------------------------------------------------------------- | ---------------------------------------------------------------------------- | ---------------------------------------------------------------------------- | ----------------------------------------------------------------------------------- |
| <img src="docs/imemory/design/screenshots/mobile/09-albums.png" width="190"> | <img src="docs/imemory/design/screenshots/mobile/13-search.png" width="190"> | <img src="docs/imemory/design/screenshots/mobile/21-backup.png" width="190"> | <img src="docs/imemory/design/screenshots/mobile/19-settings-dark.png" width="190"> |

### 网页端

| 首页                                                                             | 「去往」抽屉                                                                   |
| -------------------------------------------------------------------------------- | ------------------------------------------------------------------------------ |
| <img src="docs/imemory/design/screenshots/web/01-home-wide.png" width="420">     | <img src="docs/imemory/design/screenshots/web/02-menu-wide.png" width="420">   |
| **时光**                                                                         | **查看器**                                                                     |
| <img src="docs/imemory/design/screenshots/web/03-timeline-wide.png" width="420"> | <img src="docs/imemory/design/screenshots/web/04-viewer-wide.png" width="420"> |
| **相册**                                                                         | **管理总览**                                                                   |
| <img src="docs/imemory/design/screenshots/web/06-album-wide.png" width="420">    | <img src="docs/imemory/design/screenshots/web/10-admin-wide.png" width="420">  |
| **深色模式**                                                                     | **登录**                                                                       |
| <img src="docs/imemory/design/screenshots/web/15-home-dark.png" width="420">     | <img src="docs/imemory/design/screenshots/web/11-login-wide.png" width="420">  |

截图都是用演示数据从真实界面渲染出来的（Flutter 截图测试与 Playwright），全部在
[`docs/imemory/design/screenshots/`](docs/imemory/design/screenshots/)。

## 与上游 Immich 的不同

|              | Immich                         | iMemory                                                                                                                                                                                            |
| ------------ | ------------------------------ | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 移动端       | Material 风格 + 底部 Tab       | 全新界面：首页一整屏画布，光圈按钮展开菜单，菜单可右滑 / 点遮罩 / 返回键关闭；自绘图标、定制插画、字体搭配与纸张质感                                                                               |
| 网页端       | 顶栏 + 常驻左侧栏              | 全新界面：`/home` 一整屏首页，圆形按钮打开「去往」抽屉，`/more` 功能总览，`/admin` 管理总览                                                                                                        |
| 视觉         | 中性的蓝 / 灰                  | 暖纸、墨色、鼠尾草绿、陶土与暖金；衬线标题；浅阴影；滚动边缘羽化，不再生硬截断                                                                                                                     |
| 深色模式     | 有                             | 有，移动端和网页端都单独设计了一套暖黑配色                                                                                                                                                         |
| 备份状态     | 顶栏的云图标                   | 移动端首页的备份状态条（进度环、剩余张数，以及关闭 / 准备中 / 出错 / 完成等状态），备份页重做                                                                                                      |
| 功能         | —                              | 上游主要功能都保留，每项功能在哪里见功能 → 入口表（[移动端](docs/imemory/design/feature-parity.md)、[网页端](docs/imemory/design/web.md)）；移动端的主色调 / 动态取色设置由固定的 iMemory 配色取代 |
| 智能搜索模型 | `ViT-B-32__openai`（偏英文）   | `XLM-Roberta-Large-ViT-H-14__frozen_laion5b_s13b_b90k`，可以直接用中文、日文、英文搜照片                                                                                                           |
| 界面语言     | Weblate 社区翻译               | 新界面的文案按中 / 英 / 日三种语言撰写；上游翻译不动                                                                                                                                               |
| 安卓 App     | 应用商店里的官方 App           | 自建 APK（`com.jhwen.imemory`，显示名 iMemory），在 GitHub Actions 上构建，可以和官方 App 同时安装（通行密钥与 OAuth 登录有[限制](docs/imemory/android.md)）                                       |
| 图标与启动页 | Immich                         | iMemory 光圈标记、自适应图标、Android 12 / iOS 启动页                                                                                                                                              |
| 服务端镜像   | 官方 GHCR 镜像                 | 本仓库 CI 构建，推到 `ghcr.io/jh-wen/imemory-*`，tag 为 `<版本>-<提交>`                                                                                                                            |
| 部署         | 手动 Docker Compose            | `just nas-release` 等 CI 完成 → NAS 拉取 → 启动并检查健康；一条指令回滚，带校验的数据库恢复                                                                                                        |
| CI           | 为上游项目准备的约 30 个工作流 | 只保留适合分支的 6 个：镜像、安卓 APK、测试、静态分析、迁移顺序（以及暂时禁用的移动端构建）                                                                                                        |
| 服务端 API   | —                              | 未改动，官方 Immich App 照样能用                                                                                                                                                                   |

每一处对上游文件的改动都登记在[定制清单](docs/imemory/README.md#定制清单)里，方便以后安全地合并上游新版本。

## 功能

Immich 的主要功能全部保留：

- 手机自动备份（前台与后台）、选择要备份的相册、跳过重复项
- 可拖动快速滚动的时间线、回忆（那年今日）、收藏、归档、锁定文件夹、回收站
- 相册与共享相册、共享链接、伙伴共享、动态与评论
- 人物与人脸识别、地点与地图、标签、文件夹、外部图库
- 按内容、人物、文字（OCR）、元数据与各种筛选条件的智能搜索
- 照片 / 视频查看器：EXIF 详情、编辑、幻灯片、下载、实况照片、RAW、360° 全景
- 多用户、OAuth、API Key，以及完整的管理后台（用户、任务、系统设置的每个分组、服务器状态、维护模式）

iMemory 新增的：

- 移动端与网页端共用一套设计体系的全新界面（[设计文档](docs/imemory/design/README.md)）
- 开箱即用的多语言智能搜索
- 移动端首页的备份状态
- 可以和官方 App 共存的自建安卓 App
- 面向家用 NAS、可重复的「构建 → 部署 → 回滚」流程

## 快速开始

部署到 NAS（一次性准备见 [nas-deploy.md](docs/imemory/nas-deploy.md)）。以下命令要在已经合入待发布改动、
检出 `main` 且没有未提交改动的工作区里执行：

```bash
cp nas/nas.env.example nas/nas.env   # NAS 地址、SSH 密钥、部署目录
just nas-check                       # 检查 SSH、docker 与 CPU 架构
just nas-init                        # 仅首次
git push                             # 把本地 main 推送到 origin
just nas-release                     # 等 CI → NAS 拉取 → 启动 → 健康检查
```

`just nas-release` 部署的是 `main` 最新的提交，当前检出的不是这个提交时会直接退出。
推送到 `main` 时 CI 都会构建镜像，除非改动的文件全部在跳过列表里（文档、Markdown、`mobile/`、`nas/` 等）；
这种情况下 `just nas-release` 会沿用最近一次构建成功的镜像，前提是自那次构建以来的所有改动都在跳过列表里。

发布出问题时用 `just nas-rollback` 回滚。如果新版本已经执行了数据库迁移，要改用 `just nas-restore-db <备份文件>`
恢复迁移前的数据库备份，见[回滚与数据库备份](docs/imemory/nas-deploy.md)。

本地开发：

```bash
just setup                           # 安装工具链与依赖（通过 mise）
cp docker/example.env docker/.env    # 然后检查 UPLOAD_LOCATION 与数据库设置
just dev                             # 热重载开发栈：http://localhost:3000
just web-remote http://<NAS>:2283    # 或者只跑网页端，连到现有的服务器
just apk                             # 在 GitHub Actions 上构建安卓 APK
```

`just` 可以列出全部指令。

## 文档

| 文档                                                     | 内容                                           |
| -------------------------------------------------------- | ---------------------------------------------- |
| [docs/imemory/README.md](docs/imemory/README.md)         | 文档索引，以及对上游文件的全部改动（定制清单） |
| [docs/imemory/design/](docs/imemory/design/README.md)    | 设计体系、导航、逐页说明、功能 → 入口对照      |
| [docs/imemory/workflow.md](docs/imemory/workflow.md)     | 开发 → 测试 → 发布、CI、同步上游               |
| [docs/imemory/nas-deploy.md](docs/imemory/nas-deploy.md) | NAS 部署、回滚、备份、数据库恢复、排错         |
| [docs/imemory/android.md](docs/imemory/android.md)       | 安卓 App 的构建、签名与安装                    |
| [AGENTS.md](AGENTS.md)                                   | 开发准则                                       |
| [Immich 官方文档](https://docs.immich.app/)              | Immich 本身的使用与开发文档                    |

## 现状

iMemory 是一个个人项目，承载着一个真实的家庭照片库。它跟随 Immich 的正式发布版本（当前是 `v3.4.2`）。
iOS 目前不自建（原因见 [workflow.md](docs/imemory/workflow.md)）；少数上游深层页面只套用了新主题、没有逐页重新排版，
这些作为已知限制写在[设计文档](docs/imemory/design/feature-parity.md)里。

## 许可证与致谢

iMemory 与 Immich 一样采用 [GNU Affero General Public License v3.0](LICENSE)。

照片库背后真正的硬核工作——服务端、机器学习、同步与各端 App——都来自
[Immich 团队和贡献者](https://github.com/immich-app/immich/graphs/contributors)。iMemory 与 Immich、FUTO 没有任何关联，也未获得其认可。
如果你想给自己找一个照片方案，请直接使用 [Immich](https://immich.app)。

> [!WARNING]
> 照片和视频请始终遵守 [3-2-1](https://www.backblaze.com/blog/the-3-2-1-backup-strategy/) 备份原则！
