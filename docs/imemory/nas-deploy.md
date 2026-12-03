# 部署到 UGREEN NAS

```
git push ──► GitHub Actions（imemory images）──► ghcr.io/jh-wen/imemory-*:<版本>-<sha> ──► just nas-release ──► NAS 拉取并 compose up
```

镜像由本仓库的 CI 构建并推到自己的 GHCR，NAS 通过 SSH 被告知「拉取哪个 tag 并启动」。
全程不使用任何官方 immich 镜像，NAS 上跑的永远是本仓库某个提交构建出的版本。

当前环境：

| 项       | 值                                                                                                 |
| -------- | -------------------------------------------------------------------------------------------------- |
| NAS      | UGREEN DXP8800 Plus（Intel x86_64），UGOS Pro，内存约 40 GB                                        |
| 访问     | `http://wengreen.local:9999`（UGOS 管理界面），SSH `wen@wengreen.local:22`（密钥 `~/.ssh/id_wen`） |
| 存储     | 存储池1：4 块 HDD 组成 RAID5，存储空间1（Btrfs，约 21.7 TB），没有 SSD                             |
| 部署目录 | `/volume1/docker/imemory`（`compose.yaml` + `.env`）                                               |
| 照片     | `/volume1/photos/imemory`（共享文件夹 `photos`）                                                   |
| 数据库   | `/volume1/docker/imemory/postgres`，`DB_STORAGE_TYPE=HDD`                                          |
| Web      | `http://wengreen.local:2283`                                                                       |

涉及的文件：

| 文件                                   | 作用                                                                                              |
| -------------------------------------- | ------------------------------------------------------------------------------------------------- |
| `.github/workflows/imemory-images.yml` | push 到 main 时构建 `imemory-server` 与 `imemory-machine-learning`（cpu，linux/amd64）并推到 GHCR |
| `nas/compose.yaml`                     | NAS 上运行的编排文件（基于上游 `docker/docker-compose.yml`）                                      |
| `nas/example.env`                      | NAS 上 `.env` 的模板（首次 `just nas-init` 时上传并生成随机数据库密码）                           |
| `nas/nas.env.example`                  | 本机的部署配置模板，复制为 `nas/nas.env`（不入库）                                                |
| `nas/scripts/nas.sh`                   | 全部逻辑；justfile 的 `nas-*` / `local-*` 指令都调用它                                            |

## 1. 一次性准备（已完成，记录在此便于重装）

### NAS 侧（UGOS Pro）

1. 应用中心安装 **Docker**（会创建共享文件夹 `docker` → `/volume1/docker`）。
2. 控制面板 → 终端机 → 勾选 SSH「启用」，端口 22，「自动关闭」选「长期有效」（默认 6 小时后自动关闭，关闭后部署会连不上）。
3. 文件管理 → 共享文件夹 → 新建 → 共享文件夹 `photos`（存储空间1，默认选项）。
4. 把本机公钥放到 NAS，并把 `wen` 加入 docker 组（部署脚本以非交互方式执行远程 docker 命令）：

   ```powershell
   ssh -t wen@wengreen.local "mkdir -p ~/.ssh && chmod 700 ~/.ssh && echo '<id_wen.pub 的内容>' >> ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys && sudo usermod -aG docker wen"
   ```

   公钥内容用 `ssh-keygen -y -f ~/.ssh/id_wen` 得到。UGOS 系统升级后若 docker 组成员丢失，重跑最后的 `sudo usermod`。

### 本机侧

```bash
cp nas/nas.env.example nas/nas.env    # NAS_HOST=wen@wengreen.local，NAS_SSH_KEY=~/.ssh/id_wen
just nas-check                        # 检查 SSH、docker、compose、CPU 架构
just nas-init                         # 在 NAS 上创建部署目录并生成 .env
```

还需要 `gh` CLI 已登录（`gh auth status`），`nas-release` / `nas-deploy` 用它查询 CI 结果。

### GHCR 包的可见性

镜像包是 CI 第一次推送时自动创建的。仓库是公开的，包应设为 **Public**，NAS 才能不登录直接拉取
（公开包不占 GHCR 的存储配额）。确认方式：GitHub → 头像 → Your profile → Packages →
`imemory-server` / `imemory-machine-learning` → Package settings → Danger Zone → Change visibility。

如果想保持私有，需要在 NAS 上登录一次：创建一个只有 `read:packages` 权限的 PAT，然后
`ssh wen@wengreen.local` 执行 `docker login ghcr.io -u JH-Wen`。

## 2. 日常发布

```bash
git push            # 推送后 CI 自动构建镜像（server 约十几到二十分钟，有缓存会快很多）
just nas-release    # 等当前提交的 CI 构建完成 → 让 NAS 拉取并启动 → 等待 healthy
```

`nas-release` / `nas-deploy` 会：

1. 上传 `nas/compose.yaml` 和上游的硬件加速片段到 `/volume1/docker/imemory`；
2. 把 NAS 上 `.env` 里的 `IMEMORY_TAG` 改成新 tag，原来的值记到 `IMEMORY_PREVIOUS_TAG`；
3. `docker compose pull` + `docker compose up -d`，并轮询 `imemory_server` 的 healthcheck。

因为 tag 记在 NAS 的 `.env` 里，NAS 重启或在 NAS 上手动 `docker compose up -d` 都会起同一个版本。
只改了文档等不触发构建的提交，`nas-release` 会部署 main 上最近一次构建成功的版本。

| 指令                    | 作用                                                                              |
| ----------------------- | --------------------------------------------------------------------------------- |
| `just ci`               | 最近几次镜像构建                                                                  |
| `just nas-deploy [tag]` | 部署指定 tag（不传则为 main 上最近一次构建成功的版本）                            |
| `just nas-status`       | 当前 / 上一个 tag 与容器状态                                                      |
| `just nas-logs [服务]`  | 跟踪日志，服务名：`immich-server`、`immich-machine-learning`、`database`、`redis` |
| `just nas-images`       | NAS 上已有的 imemory 镜像                                                         |
| `just nas-prune`        | 删除旧镜像（保留最近 `KEEP_IMAGES` 个与当前 / 上一个 tag）                        |
| `just nas-down`         | 停止服务（不删数据）                                                              |

UGOS 的 Docker 应用里能在「容器」页看到 `imemory_*` 容器并查看日志、启停；但它们是 compose 命令行创建的，
不会出现在「项目」页，升级请用上面的指令。

### 推送前在本机自测（可选）

```bash
just local-build     # 本机构建与 CI 同名的镜像
just local-up        # 用同一份 nas/compose.yaml 在 http://localhost:2283 起一套
just local-down      # 停掉（加 -v 连数据一起删）
```

## 3. 回滚与数据库备份

```bash
just nas-rollback            # 回到 IMEMORY_PREVIOUS_TAG
just nas-rollback <tag>      # 回到指定 tag
```

**immich 的数据库迁移只能前进。** 如果新版本带了迁移（合并了上游新版本，或自己加了迁移），直接回滚到旧镜像
可能无法启动。这时需要先恢复迁移前的数据库备份：

1. 备份文件在 `/volume1/photos/imemory/backups/`（immich 自动生成的 `immich-db-backup-*.sql.gz`，默认每天 02:00，保留 14 份）。
2. 恢复方式见上游文档 `docs/docs/administration/backup-and-restore.md`。
3. 恢复后再 `just nas-rollback <旧 tag>`。

所以上线带迁移的版本前，先在「管理 → 任务」手动触发一次数据库备份。
照片本身请按 3-2-1 原则另行备份（例如 UGOS 的「同步与备份」到另一块盘 / 云端，或给 `photos` 共享文件夹开快照）。

## 4. 资源与模型

- 默认的多语言 CLIP 模型（XLM-Roberta-Large-ViT-H-14）推理时约占 4 GB 内存，**不是常驻的**：
  ML 服务在模型闲置 `MACHINE_LEARNING_MODEL_TTL`（默认 300 秒）后卸载模型并重启工作进程，只在建索引、搜索时才占用。
- 首次使用时 ML 服务会从 Hugging Face 下载模型（数 GB），NAS 需要能访问 huggingface.co。

## 5. 硬件加速（可选）

DXP8800 Plus 的 Intel 核显可以用来加速：

- **视频转码**：编辑 `nas/compose.yaml`，取消 `immich-server` 下 `extends` 的注释并选 `quicksync`（或 `vaapi`），
  部署后在「管理 → 设置 → 视频转码 → 硬件加速」里选择同样的后端。需要 NAS 上存在 `/dev/dri`。
- **机器学习**：把 CI 的 ML 构建参数改成 `DEVICE=openvino`（注意 openvino 版本要从源码编译 onnxruntime，CI 上耗时很长），
  并取消 `immich-machine-learning` 下 `extends` 的注释选 `openvino`。

## 6. 排错

| 现象                                                   | 原因 / 处理                                                                                                               |
| ------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------- |
| `just nas-check` 报 SSH 连不上                         | UGOS 的 SSH 被关了（检查「自动关闭」是否为「长期有效」），或公钥没放上去                                                  |
| `permission denied ... docker.sock`                    | `wen` 不在 docker 组，见 1 节第 4 步                                                                                      |
| `nas-deploy` 拉取失败                                  | CI 还没构建完（`just ci`），或 GHCR 包是私有的（见 1 节）                                                                 |
| 容器反复重启 / unhealthy                               | `just nas-logs immich-server`；常见是 `.env` 里的路径不存在或无权限、数据库密码改过                                       |
| 智能搜索报维度错误                                     | 换过 CLIP 模型后残留旧数据：在机器学习设置里切回旧模型保存，再切回新模型，然后对智能搜索点「全部」                        |
| 本机 Docker Desktop 起不来，日志里有 `dockerInference` | Docker Desktop 的已知问题：退出 Docker Desktop，`wsl --shutdown`，删除 `%LOCALAPPDATA%\Docker\run\dockerInference` 后重启 |
