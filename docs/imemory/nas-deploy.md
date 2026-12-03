# 部署到 UGREEN NAS

镜像在本机构建，通过 SSH 直接传到 NAS（`docker save | gzip | ssh nas docker load`），在 NAS 上用
`docker compose` 运行。全程不经过任何镜像仓库，NAS 上的 immich 永远是自己仓库某个提交构建出的版本。

涉及的文件：

| 文件                  | 作用                                                                                         |
| --------------------- | -------------------------------------------------------------------------------------------- |
| `nas/compose.yaml`    | NAS 上运行的编排文件（基于上游 `docker/docker-compose.yml`，镜像换成本地构建的 `imemory/*`） |
| `nas/example.env`     | NAS 上 `.env` 的模板（首次 `just nas-init` 时上传并生成随机数据库密码）                      |
| `nas/nas.env.example` | 本机的部署配置模板，复制为 `nas/nas.env`（不入库）                                           |
| `nas/scripts/nas.sh`  | 全部逻辑；justfile 的 `nas-*` / `local-*` 指令都调用它                                       |

## 1. 一次性准备

### 1.1 NAS 侧（UGOS Pro）

1. 在应用中心安装 **Docker**（会创建共享文件夹 `docker`，路径一般是 `/volume1/docker`）。
2. 控制面板 → 终端机 → 开启 **SSH**。只有管理员组的用户能登录 SSH。
3. 准备照片存储位置，例如新建共享文件夹 `photos`（`/volume1/photos`）。数据库目录最好放在 SSD 存储池上。
4. 让 SSH 用户不用 sudo 就能执行 docker（部署脚本以非交互方式执行远程命令）：

   ```bash
   ssh <用户>@<NAS IP>
   sudo usermod -aG docker $USER    # 退出后重新登录生效
   docker ps                        # 不报权限错误即可
   ```

   如果系统更新后组成员丢失，或不想这样做：配置免密 sudo，然后在 `nas/nas.env` 里设 `NAS_DOCKER=sudo -n docker`。

### 1.2 本机侧

1. SSH 免密登录。生成密钥（已有可跳过）并把公钥放到 NAS：

   ```powershell
   ssh-keygen -t ed25519 -f $env:USERPROFILE\.ssh\id_nas
   Get-Content $env:USERPROFILE\.ssh\id_nas.pub | ssh <用户>@<NAS IP> "mkdir -p ~/.ssh && chmod 700 ~/.ssh && cat >> ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys"
   ```

   在 `~/.ssh/config` 加一个别名：

   ```
   Host nas
     HostName <NAS IP>
     User <用户>
     IdentityFile ~/.ssh/id_nas
   ```

   验证：`ssh nas uname -m` 不需要输入密码。若仍要密码，检查 NAS 上家目录权限不能是组 / 其他人可写（`chmod 755 ~`）。

2. 部署配置：

   ```bash
   cp nas/nas.env.example nas/nas.env    # 按注释修改：NAS_HOST、NAS_DIR、NAS_PLATFORM……
   just nas-check                        # 检查 SSH、docker、compose、CPU 架构
   ```

   UGREEN DXP 系列是 Intel CPU（`linux/amd64`，默认值）；DH 系列是 ARM（`linux/arm64`），
   在 x86 的 Windows 上构建 arm64 镜像要走 QEMU 模拟，会非常慢。

3. Docker Desktop 正常运行（`docker info` 不报错），磁盘留出 20 GB 以上给构建缓存。

## 2. 首次部署

```bash
just nas-init       # 在 NAS 上创建 $NAS_DIR 并生成 .env（随机数据库密码）
ssh nas             # 编辑 $NAS_DIR/.env：UPLOAD_LOCATION、DB_DATA_LOCATION、TZ、IMEMORY_PORT
just nas-release    # 检查 → 构建 → 直传 → 启动并等待 healthy
```

首次构建 server 镜像需要较长时间（拉基础镜像、装依赖、编译 web），之后有缓存会快很多。
首次启动会执行数据库初始化和迁移。然后浏览器打开 `http://<NAS IP>:2283` 创建管理员账号。

第一次进入后建议：

- 「管理 → 设置 → 机器学习」确认智能搜索模型是 `XLM-Roberta-Large-ViT-H-14__frozen_laion5b_s13b_b90k`（本分支的默认值）。
  首次使用时 ML 服务会从 Hugging Face 下载模型（约 2 GB 以上），NAS 需要能访问 huggingface.co。
- 「管理 → 设置 → 备份」确认数据库备份已开启（默认每天 02:00，保留 14 份，写到 `UPLOAD_LOCATION/backups`）。
- 手机上安装官方 Immich App，服务器地址填 `http://<NAS IP>:2283`。

## 3. 日常发布

```bash
git push                 # 先提交并推送
just nas-release         # 构建当前提交 → 直传 → 切换 tag → 等待 healthy
```

部署脚本会：

1. 用 `<版本>-<提交 sha>` 作为 tag 构建 `imemory/immich-server` 和 `imemory/immich-machine-learning`；
2. NAS 上已有同 tag 的镜像就跳过传输（`FORCE=1` 强制重传）；
3. 上传 `nas/compose.yaml` 和上游的硬件加速片段到 `$NAS_DIR`；
4. 把 NAS 上 `.env` 里的 `IMEMORY_TAG` 改成新 tag，原来的值记到 `IMEMORY_PREVIOUS_TAG`；
5. `docker compose up -d`，并轮询 `imemory_server` 的 healthcheck。

因为 tag 记在 NAS 的 `.env` 里，NAS 重启或在 NAS 上手动 `docker compose up -d` 都会起同一个版本。

其他指令：

| 指令                   | 作用                                                                              |
| ---------------------- | --------------------------------------------------------------------------------- |
| `just nas-status`      | 当前 / 上一个 tag 与容器状态                                                      |
| `just nas-logs [服务]` | 跟踪日志，服务名：`immich-server`、`immich-machine-learning`、`database`、`redis` |
| `just nas-images`      | NAS 上已有的 imemory 镜像                                                         |
| `just nas-prune`       | 删除旧镜像（保留最近 `KEEP_IMAGES` 个与当前 / 上一个 tag）                        |
| `just nas-up <tag>`    | 切换到 NAS 上已有的任意 tag                                                       |
| `just nas-down`        | 停止服务（不删数据）                                                              |

## 4. 回滚与数据库备份

```bash
just nas-rollback            # 回到 IMEMORY_PREVIOUS_TAG
just nas-rollback <tag>      # 回到指定 tag
```

**immich 的数据库迁移只能前进。** 如果新版本带了迁移（合并了上游新版本，或自己加了迁移），直接回滚到旧镜像
可能无法启动。这时需要先恢复迁移前的数据库备份：

1. 备份文件在 `UPLOAD_LOCATION/backups/`（immich 自动生成的 `immich-db-backup-*.sql.gz`）。
2. 恢复方式见上游文档 `docs/docs/administration/backup-and-restore.md`。
3. 恢复后再 `just nas-rollback <旧 tag>`。

所以上线带迁移的版本前，先在「管理 → 任务」手动触发一次数据库备份。

照片本身（`UPLOAD_LOCATION`）请按 3-2-1 原则另行备份（例如 UGOS 的备份应用同步到另一块盘 / 云端）。

## 5. 硬件加速（可选）

UGREEN 的 Intel 机型带核显，可以用来加速：

- **视频转码**：编辑 `nas/compose.yaml`，取消 `immich-server` 下 `extends` 的注释并选 `quicksync`（或 `vaapi`），
  重新部署；然后在「管理 → 设置 → 视频转码 → 硬件加速」里选择同样的后端。需要 NAS 上存在 `/dev/dri`。
- **机器学习**：在 `nas/nas.env` 设 `ML_DEVICE=openvino`，取消 `immich-machine-learning` 下 `extends` 的注释并选
  `openvino`。注意 openvino 版本的构建要从源码编译 onnxruntime，耗时很长且吃内存。

## 6. 资源与模型

- 默认的多语言 CLIP 模型（XLM-Roberta-Large-ViT-H-14）推理时约占 4 GB 内存，闲置 5 分钟后卸载
  （`MACHINE_LEARNING_MODEL_TTL`）。NAS 只有 8 GB 内存时，首次全库建索引期间可以在「管理 → 设置 → 任务设置」里
  把智能搜索的并发调成 1。
- 内存实在吃紧，可以在「管理 → 设置 → 机器学习」改用轻量的多语言模型
  `XLM-Roberta-Base-ViT-B-32__laion5b_s13b_b90k`（中日英检索效果略差，速度快很多），然后对智能搜索点「全部」重建。

## 7. 排错

| 现象                                                   | 原因 / 处理                                                                                                               |
| ------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------- |
| `just nas-check` 报 SSH 连不上                         | 确认 SSH 已开启、`ssh nas` 能免密登录（脚本使用 `BatchMode=yes`，不会弹密码）                                             |
| `permission denied ... docker.sock`                    | SSH 用户不在 docker 组，见 1.1 第 4 步                                                                                    |
| 构建报「以下文件在工作区是 CRLF」                      | 本仓库需要 `git config core.autocrlf false`，然后 `git checkout -- <文件>`                                                |
| 容器反复重启 / unhealthy                               | `just nas-logs immich-server`；常见是 `.env` 里的路径不存在或无权限、数据库密码改过                                       |
| 智能搜索报维度错误                                     | 换过 CLIP 模型后残留旧数据：在机器学习设置里切回旧模型保存，再切回新模型，然后对智能搜索点「全部」                        |
| 构建很慢                                               | 首次正常；之后 BuildKit 有缓存。`docker builder prune` 会清掉缓存                                                         |
| 本机 Docker Desktop 起不来，日志里有 `dockerInference` | Docker Desktop 的已知问题：退出 Docker Desktop，`wsl --shutdown`，删除 `%LOCALAPPDATA%\Docker\run\dockerInference` 后重启 |
