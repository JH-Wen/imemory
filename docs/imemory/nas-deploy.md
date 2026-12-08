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
cp nas/nas.env.example nas/nas.env    # 模板里已是这台 NAS 的值（wen@wengreen.local、~/.ssh/id_wen），换机器时改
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

### 在绿联 Docker 的「项目」里显示

绿联 Docker 应用的「项目」页只列它自己登记过的 Compose（记在它的数据库里），部署脚本经 SSH 起的 `imemory`
默认只出现在「容器」页。接管一次即可（不会重建容器）：Docker →「项目」→「创建」，项目名称填 `imemory`，
存放路径自动填成 `共享文件夹/docker/imemory` 并提示「该路径已存在 Compose 配置」时点「导入该配置」，
再点「立即部署」。部署日志里 4 个容器都应是 `Running`（0.0s），表示原样保留。

接管前目录里要有一份 `docker-compose.yaml`（绿联只认这个文件名，内容与 `compose.yaml` 相同：
`cp -p compose.yaml docker-compose.yaml`）。之后部署脚本每次切换版本都会把它同步成最新的 `compose.yaml`，
所以在绿联界面里点启动 / 停止用的也是当前版本；镜像 tag 仍由 `.env` 决定。

- 不要在绿联界面里编辑这个项目的 Compose，下次部署会被仓库里的 `nas/compose.yaml` 覆盖。
- 发布、回滚仍然用 `just nas-*`；绿联界面只用来查看、启动、停止。
- 目录里同时有两份编排文件时，`docker compose` 会提示 `Found multiple config files`，并使用 `compose.yaml`。
  两份内容一致，这个提示可以忽略。

## 2. 日常发布

```bash
git push            # 改了应用代码的推送会触发 CI 构建镜像（server 约十几到二十分钟，有缓存会快很多）
just nas-release    # 等当前提交的 CI 构建完成 → 让 NAS 拉取并启动这个提交的镜像 → 等全部容器健康
```

镜像只有不可变的提交 tag（`<版本>-<sha>`），不发布 `main` / `latest` 这类会变的 tag。
只改了文档、`nas/`、`justfile`、`mobile/` 的推送不触发构建，这时 `nas-release` 会确认改动确实都不需要构建，
再部署上一次构建成功的镜像（编排文件用当前的）。

`nas-release` / `nas-deploy` 的步骤（前两步失败时线上的编排文件和 `.env` 都不会被改动）：

1. 把 `nas/compose.yaml`、上游的硬件加速片段和「只改了 tag 的候选 `.env`」放进 `/volume1/docker/imemory/.staging/`，
   校验编排解析出的两个应用镜像确实是目标 tag；
2. 只拉取 NAS 上还没有的镜像（已有的直接用，GHCR 暂时不可用也不影响已有版本）；
3. 替换线上编排文件和 `.env`，`docker compose up -d`；
4. 等**全部容器**都在运行、带健康检查的都变成 healthy（`imemory_server` 首次启动要跑数据库迁移）；
5. 通过后把这次实际用的编排文件存进 `releases/<部署编号>/`，再更新回滚记录。

每次部署都有一个部署编号 `<时间>_<tag>`，同一个镜像 tag 的多次发布（比如只改了编排）也能区分。

| 位置                    | 内容                                                                                            |
| ----------------------- | ----------------------------------------------------------------------------------------------- |
| `.env` 的 `IMEMORY_TAG` | compose 当前使用的 tag。NAS 重启或在 NAS 上手动 `docker compose up -d` 都会起它                 |
| `deploy.state`          | `IMEMORY_HEALTHY_DEPLOY`（最后一次通过健康检查的部署）、`IMEMORY_PREVIOUS_DEPLOY`（再往前一次） |
| `.deploying`            | 存在表示上一次部署没有走到健康检查通过                                                          |
| `releases/<部署编号>/`  | 那次部署实际使用的编排文件与 tag，保留最近 `KEEP_RELEASES`（默认 5）份                          |

回滚记录不放在 `.env` 里：`.env` 会作为环境变量文件传进容器，改它会让容器被重建。
部署失败时脚本会停下，并打印最后一次健康的部署和恢复方法，回滚记录不会被这次失败冲掉。

| 指令                    | 作用                                                                                                                              |
| ----------------------- | --------------------------------------------------------------------------------------------------------------------------------- |
| `just ci`               | 最近几次镜像构建                                                                                                                  |
| `just nas-deploy [tag]` | 部署指定 tag（不传则为 main 上最近一次构建成功的版本）                                                                            |
| `just nas-status`       | 当前 tag、回滚记录、部署记录与容器状态                                                                                            |
| `just nas-logs [服务]`  | 跟踪日志，服务名：`immich-server`、`immich-machine-learning`、`database`、`redis`                                                 |
| `just nas-images`       | NAS 上已有的 imemory 镜像                                                                                                         |
| `just nas-prune`        | 删除旧的 imemory 镜像（保留最近 `KEEP_IMAGES` 个，以及当前和各部署记录用到的）；不碰 NAS 上其他应用的镜像                         |
| `just nas-down`         | 停止服务（`compose stop`：保留容器、数据和待处理任务）                                                                            |
| `just nas-start`        | 重新启动 `nas-down` 停掉的服务（原来的版本，不会部署别的版本）；数据库恢复没收尾时只启动数据库，并提示用 `just nas-rollback` 收尾 |

UGOS 的 Docker 应用里能在「容器」页看到 `imemory_*` 容器并查看日志、启停；但它们是 compose 命令行创建的，
不会出现在「项目」页，升级请用上面的指令。

### 推送前在本机自测（可选）

```bash
just local-build     # 本机构建与 CI 同名的镜像（有未提交 / 未跟踪的文件时拒绝，ALLOW_DIRTY=1 可强制）
just local-up        # 用同一份 nas/compose.yaml 在 http://localhost:2283 起一套
just local-down      # 停掉，数据保留
```

`just local-down -v` 会删除本地实例的数据库和模型缓存（docker 卷），但照片目录 `nas/.local/library` 还在；
要完全重置，再删掉 `nas/.local/` 和 `nas/local.env`。

## 3. 回滚与数据库备份

```bash
just nas-rollback                 # 上次部署失败 → 回到最后健康的部署；否则 → 回到上一个健康部署
just nas-rollback <部署编号或 tag>  # 回到指定的部署（tag 取该 tag 最新的一次部署）
```

回滚使用部署记录里保存的、当时实际用的编排文件；NAS 上已有的镜像不会重新拉取。

### 跨数据库迁移的回滚

**immich 的数据库迁移只能前进。** 新版本如果带了迁移（合并了上游新版本，或自己加了迁移），旧版本面对迁移后的数据库
可能无法启动，必须把数据库恢复到迁移前的备份。这件事用一条命令完成，不要手敲删库命令：

```bash
just nas-restore-db <备份文件名> [部署编号或 tag]
```

备份在 `/volume1/photos/imemory/backups/`：immich 自动生成的 `immich-db-backup-<时间>-v<版本>-pg<版本>.sql.gz`，
默认每天 02:00，保留 14 份。选文件名里 `-v<版本>` 与要回到的版本一致、时间在升级之前的那份。
**上线带迁移的版本前，先在「管理 → 任务」手动触发一次数据库备份。**

`nas-restore-db` 依次做这些事。**切换数据库之前任何一步失败，线上都不受影响**（应用照常运行，或被自动重新启动）：

1. 准备好旧版本的编排与镜像，并确认它用的数据库镜像和当前运行的一致（拉不到镜像或不一致就什么都不动）；
2. 检查备份文件存在、压缩包完好；
3. 应用照常运行的同时，把备份恢复到一个新的临时库，核验：有管理员；备份里执行过的迁移全部是旧版本认识的
   （选错了备份、比如选了升级之后的那份，会在这里被拒绝）；
4. **移除** server 和机器学习容器（不只是停止：避免重启策略把新版拉起来）；
5. 把当前数据库完整备份成 `backups/before-restore-<时间>.sql.gz`（整条管道成功、压缩包校验通过才落盘）；
6. 写下 `.restored-db` 标记（目标版本、保留的原库名），然后在同一个事务里完成两次改名：
   原库改名为 `immich_before_restore_<时间>`，临时库改名为 `immich`。改名没有发生时会删掉标记、重启原服务；
7. 把 `.env` 指向旧版本，再移除 redis 容器清空遗留的任务队列
   （redis 没有持久化；避免恢复点之后的删除任务按路径删掉恢复出来的照片）；
8. 用旧版本的编排启动全部服务并等健康检查通过，成功后清除标记。

只要 `.restored-db` 还在，之后的任何一次部署（包括重试）都会先确认数据库是否真的已经切换：

- 没切换：把标记当残留清掉，正常部署；
- 已切换：恢复还没收尾。`just nas-deploy` 不带参数会直接部署恢复的目标版本；指定别的版本会被拒绝（会再次迁移刚恢复的库），
  `restore-db` 也会拒绝再次执行，先用 `just nas-rollback` 收尾；
- 已切换但标记里还没有 `QUEUE_CLEARED=1`（第 7 步中途失败，比如 SSH 断开）：启动服务前先移除 server、机器学习和 redis
  容器补上清队列。已经清过就不再清——那之后 redis 里可能已经有恢复后新上传的照片产生的任务。

如果第 8 步旧版本没能正常启动，脚本会明确提示「数据库已恢复」，此时 `just nas-rollback` 的默认目标就是这个旧版本，
**不要回滚到更新的版本**（会再次迁移刚恢复的数据库）。`just nas-status` 也会显示这个状态。

`restore-db` 只处理「目标版本用的是同一个数据库」的情况：目标编排的数据库镜像或数据目录（`DB_DATA_LOCATION`）
和当前运行的不同时，它会在动任何东西之前拒绝。

备份文件参数传文件名即可（脚本会到 `UPLOAD_LOCATION/backups/` 里找），也可以传 NAS 上的绝对路径。

确认旧版本工作正常后，删除保留的原库（在 NAS 上执行，库名换成实际的；中途放弃时留下的 `immich_restore_<时间>` 临时库同样可以删）：

```bash
docker exec imemory_postgres psql -U postgres -d postgres -c 'DROP DATABASE "immich_before_restore_<时间>";'
```

备份时间点之后上传的照片，文件还在磁盘上，但数据库里没有记录：手机 App 会把它们当成未备份的重新上传；
其他来源的需要重新导入。

照片本身请按 3-2-1 原则另行备份（例如 UGOS 的「同步与备份」到另一块盘 / 云端，或给 `photos` 共享文件夹开快照）。
数据库备份就在 `photos/imemory/backups` 里，备份照片文件夹时会一起带上。

## 4. 资源与模型

- 默认的多语言 CLIP 模型（XLM-Roberta-Large-ViT-H-14）推理时约占 4 GB 内存，**不是常驻的**：
  ML 服务在模型闲置 `MACHINE_LEARNING_MODEL_TTL`（默认 300 秒）后卸载模型并重启工作进程，只在建索引、搜索时才占用。
- 首次使用时 ML 服务会从 Hugging Face 下载模型（数 GB），NAS 需要能访问 huggingface.co。
- **已有照片库换 CLIP 模型**（包括从上游默认模型升级到本分支的默认值）：server 启动时会按新模型调整向量维度，
  旧向量随之清空，但**不会自动重建**——表现是旧照片搜不到，不一定有报错。换模型后到「管理 → 任务」对智能搜索点「全部」，
  等队列跑完再用旧照片验证搜索。本 NAS 是新装的，不受影响。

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
| 旧照片用智能搜索搜不到                                 | 换过 CLIP 模型后旧向量被清空、没有重建：「管理 → 任务」对智能搜索点「全部」，见第 4 节                                    |
| 智能搜索报维度错误                                     | 换过 CLIP 模型后残留旧数据：在机器学习设置里切回旧模型保存，再切回新模型，然后对智能搜索点「全部」                        |
| 本机 Docker Desktop 起不来，日志里有 `dockerInference` | Docker Desktop 的已知问题：退出 Docker Desktop，`wsl --shutdown`，删除 `%LOCALAPPDATA%\Docker\run\dockerInference` 后重启 |
