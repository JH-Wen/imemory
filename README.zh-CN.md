# imemory

[English](README.md) | **简体中文**

imemory 是 [Immich](https://github.com/immich-app/immich)（高性能的自托管照片与视频管理方案）的个人定制分支，
基于上游正式版 `v3.4.2`。镜像由本仓库的 GitHub Actions 构建、推到自己的 GHCR，再由局域网内的 UGREEN NAS 拉取运行，
不使用任何官方 immich 镜像，NAS 上跑的永远是这个仓库里某个提交构建出来的版本。

> [!WARNING]
> 照片和视频请始终遵守 [3-2-1](https://www.backblaze.com/blog/the-3-2-1-backup-strategy/) 备份原则！

## 与上游的区别

- **多语言智能搜索**：默认的 CLIP 模型从只适合英文的 `ViT-B-32__openai` 换成
  `XLM-Roberta-Large-ViT-H-14__frozen_laion5b_s13b_b90k`，可以直接用中文、日文、英文（甚至混着用）搜照片。
  OCR 默认的 `PP-OCRv5_mobile` 本身支持中日英，人脸识别与语言无关，二者保持不变。
- **自建自部署**：`.github/workflows/imemory-images.yml` 在推送 main 且改动了应用代码时构建镜像（只改文档、`nas/`、`mobile/` 不触发）；`nas/` 目录与 `justfile` 提供「等 CI → NAS 拉取 → compose 启动 → 失败回滚」的一条龙指令。
- 完整的改动清单见 [docs/imemory/README.md](docs/imemory/README.md#定制清单)。

## 快速开始

```bash
# 开发
just setup                          # 安装 mise 管理的工具链与依赖
cp docker/example.env docker/.env
just dev                            # 热重载开发栈：http://localhost:3000

# 部署到 NAS（首次准备见 docs/imemory/nas-deploy.md）
cp nas/nas.env.example nas/nas.env
just nas-check
just nas-init                       # 仅首次
git push                            # CI 自动构建镜像推到 GHCR
just nas-release                    # 等 CI 完成 → NAS 拉取 → 启动
```

新版本有问题时回滚（跨数据库迁移的回滚要先恢复数据库，见 [nas-deploy.md](docs/imemory/nas-deploy.md#3-回滚与数据库备份)）：

```bash
just nas-rollback
```

`just` 可列出全部指令。

## 文档

| 文档                                                     | 内容                                        |
| -------------------------------------------------------- | ------------------------------------------- |
| [docs/imemory/workflow.md](docs/imemory/workflow.md)     | 开发 → 测试 → 发布流程、架构速览、同步上游  |
| [docs/imemory/nas-deploy.md](docs/imemory/nas-deploy.md) | UGREEN NAS 部署、回滚、备份、硬件加速、排错 |
| [docs/imemory/README.md](docs/imemory/README.md)         | 定制清单、模型选择                          |
| [AGENTS.md](AGENTS.md)                                   | 开发准则                                    |
| [Immich 官方文档](https://docs.immich.app/)              | Immich 本身的使用与开发文档                 |

## 关于 Immich

Immich 提供与 Google Photos 类似的体验：手机自动备份、时间线浏览、相册与共享、地图、人脸识别、
按内容 / 人物 / 文字搜索等。手机端可以直接使用官方 Immich App（iOS / Android），把服务器地址填成
`http://<NAS IP>:2283` 即可。

| 功能                           | 移动端 | 网页端 |
| :----------------------------- | ------ | ------ |
| 上传并查看照片和视频           | 是     | 是     |
| 打开 App 时自动备份 / 后台备份 | 是     | N/A    |
| 跳过重复项目                   | 是     | 是     |
| 选择需要备份的相册             | 是     | N/A    |
| 下载照片和视频到本地           | 是     | 是     |
| 多用户                         | 是     | 是     |
| 相册与共享相册                 | 是     | 是     |
| 可拖动的快速滚动条             | 是     | 是     |
| RAW 格式                       | 是     | 是     |
| 元数据视图（EXIF、地图）       | 是     | 是     |
| 按元数据、物体、人脸、标签搜索 | 是     | 是     |
| 管理功能（用户管理）           | 否     | 是     |
| OAuth                          | 是     | 是     |
| API Key                        | N/A    | 是     |
| 实况照片                       | 是     | 是     |
| 360 度全景图                   | 否     | 是     |
| 自定义存储结构                 | 是     | 是     |
| 公开分享 / 好友分享            | 是     | 是     |
| 归档与收藏                     | 是     | 是     |
| 足迹地图                       | 是     | 是     |
| 人脸识别与分组                 | 是     | 是     |
| 回忆（那年今日）               | 是     | 是     |
| 离线支持                       | 是     | 否     |
| 只读相册                       | 是     | 是     |
| 照片堆叠                       | 是     | 是     |
| 标签                           | 否     | 是     |
| 文件夹浏览                     | 否     | 是     |

上游项目的中文介绍见 [readme_i18n/README_zh_CN.md](readme_i18n/README_zh_CN.md)。

## 许可证

与上游相同，使用 [AGPLv3](LICENSE)。
