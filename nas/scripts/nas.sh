#!/usr/bin/env bash
# imemory 的「本地构建 → 直传 NAS → 远端 compose 启动」脚本。justfile 里的 nas-* / local-* 指令都转到这里。
#
# 设计要点：
# - 镜像只在本机构建，用 `docker save | gzip | ssh <nas> docker load` 直传，不经过任何镜像仓库，
#   NAS 上的 immich 镜像因此永远是自己仓库里某个提交构建出来的。
# - 镜像 tag = `<server/package.json 的版本>-<8 位提交 sha>`，能从 tag 反查到源码提交。
#   工作区不干净时拒绝构建（ALLOW_DIRTY=1 可强制，tag 会带 -dirty-<改动哈希> 后缀）。
# - NAS 上当前运行的 tag 记在 $NAS_DIR/.env 的 IMEMORY_TAG，上一个记在 IMEMORY_PREVIOUS_TAG，
#   所以在 NAS 上直接 `docker compose up -d` 也会起同一个版本，回滚只需改回 tag。
#
# 配置来自 nas/nas.env（参考 nas/nas.env.example）。已经在环境变量里设了的键以环境变量为准，
# 方便临时覆盖：`NAS_HOST=192.168.1.20 just nas-status`。
set -euo pipefail

# Git Bash 会把以 / 开头的参数（如 /volume1/docker）改写成 Windows 路径再交给 docker.exe，这里整体关掉
export MSYS_NO_PATHCONV=1
export MSYS2_ARG_CONV_EXCL='*'

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"

# 读取 KEY=VALUE 形式的配置文件；环境变量里已有的键不覆盖，并去掉 Windows 换行符
load_env_file() {
    local file="$1" line key
    [ -f "$file" ] || return 0
    while IFS= read -r line || [ -n "$line" ]; do
        line="${line%$'\r'}"
        [[ "$line" =~ ^[[:space:]]*(#|$) ]] && continue
        key="${line%%=*}"
        key="${key//[[:space:]]/}"
        [ -n "${!key+x}" ] && continue
        eval "export $line"
    done <"$file"
}

load_env_file nas/nas.env

NAS_HOST="${NAS_HOST:-nas}"
NAS_DIR="${NAS_DIR:-/volume1/docker/imemory}"
NAS_PLATFORM="${NAS_PLATFORM:-linux/amd64}"
NAS_DOCKER="${NAS_DOCKER:-docker}"
ML_DEVICE="${ML_DEVICE:-cpu}"
IMAGE_PREFIX="${IMAGE_PREFIX:-imemory}"
KEEP_IMAGES="${KEEP_IMAGES:-3}"
HEALTH_TIMEOUT="${HEALTH_TIMEOUT:-600}"

SERVER_IMAGE="$IMAGE_PREFIX/immich-server"
ML_IMAGE="$IMAGE_PREFIX/immich-machine-learning"
SERVER_CONTAINER="imemory_server"
SSH_OPTS=(-o BatchMode=yes -o ConnectTimeout=10)

# 上传到 NAS 的编排文件：compose 本体 + 上游的硬件加速片段（compose 里 extends 时要用）
COMPOSE_FILES=(nas/compose.yaml docker/hwaccel.ml.yml docker/hwaccel.transcoding.yml)

log() { printf '\033[1;34m==>\033[0m %s\n' "$*" >&2; }
warn() { printf '\033[1;33mwarn:\033[0m %s\n' "$*" >&2; }
die() {
    printf '\033[1;31merror:\033[0m %s\n' "$*" >&2
    exit 1
}
q() { printf '%q' "$1"; }

# 在 NAS 上执行一段 shell 命令字符串
remote() { ssh "${SSH_OPTS[@]}" "$NAS_HOST" "$1"; }

# 在 NAS 上用 bash 执行 stdin 里的脚本，后面的参数作为 $1 $2 ... 传进去
remote_script() {
    local args="" a
    for a in "$@"; do args+=" $(q "$a")"; done
    ssh "${SSH_OPTS[@]}" "$NAS_HOST" "bash -s --$args"
}

# 把本地文件内容写到 NAS 上的路径（不依赖 scp/sftp，UGOS 上 sftp 可能没开）
upload() {
    local src="$1" dst="$2"
    ssh "${SSH_OPTS[@]}" "$NAS_HOST" "cat > $(q "$dst")" <"$src"
}

# 根据当前提交计算镜像 tag；工作区不干净时默认拒绝
compute_tag() {
    if [ -n "${IMEMORY_TAG:-}" ]; then
        echo "$IMEMORY_TAG"
        return
    fi
    local version sha
    version="$(sed -n 's/^[[:space:]]*"version":[[:space:]]*"\([^"]*\)".*/\1/p' server/package.json | head -n1)"
    sha="$(git rev-parse --short=8 HEAD)"
    if [ -n "$(git status --porcelain --untracked-files=no)" ]; then
        if [ "${ALLOW_DIRTY:-0}" != "1" ]; then
            die "工作区有未提交的改动，构建出的镜像将无法对应到任何提交。先提交，或用 ALLOW_DIRTY=1 强制（tag 会带 -dirty 后缀）。"
        fi
        # 用未提交改动的哈希做后缀：同一份改动在 build / push / up 之间算出同一个 tag
        echo "${version}-${sha}-dirty-$(git diff HEAD --binary | git hash-object --stdin | cut -c1-8)"
        return
    fi
    echo "${version}-${sha}"
}

# Windows 上 core.autocrlf=true 会把 shell 脚本检出成 CRLF，COPY 进 Linux 镜像后无法执行
check_line_endings() {
    local bad
    bad="$(git ls-files --eol -- server/bin machine-learning docker nas | awk '$1 == "i/lf" && $2 == "w/crlf" {print $NF}' | head -n 10)"
    if [ -n "$bad" ]; then
        die "以下文件在工作区是 CRLF，会导致镜像里的脚本无法执行：
$bad
修复：git config core.autocrlf false，然后对这些文件执行 git checkout -- <文件>（会丢弃其中未提交的改动）。"
    fi
}

images_for() {
    case "${1:-all}" in
    all) echo "$SERVER_IMAGE $ML_IMAGE" ;;
    server) echo "$SERVER_IMAGE" ;;
    ml) echo "$ML_IMAGE" ;;
    *) die "目标只能是 all / server / ml，收到：$1" ;;
    esac
}

cmd_config() {
    local tag
    tag="$(ALLOW_DIRTY=1 compute_tag)"
    cat <<EOF
NAS_HOST=$NAS_HOST
NAS_DIR=$NAS_DIR
NAS_PLATFORM=$NAS_PLATFORM
NAS_DOCKER=$NAS_DOCKER
ML_DEVICE=$ML_DEVICE
IMAGE_PREFIX=$IMAGE_PREFIX
KEEP_IMAGES=$KEEP_IMAGES
当前提交对应的 tag=$tag
EOF
}

# 检查 SSH、NAS 上的 docker / compose，以及 CPU 架构是否与 NAS_PLATFORM 一致
cmd_check() {
    log "连接 $NAS_HOST"
    local arch expected
    arch="$(remote 'uname -m')" || die "SSH 连不上 $NAS_HOST。确认 NAS 已开启 SSH、~/.ssh/config 里配置了免密登录（见 docs/imemory/nas-deploy.md）。"
    case "$arch" in
    x86_64 | amd64) expected="linux/amd64" ;;
    aarch64 | arm64) expected="linux/arm64" ;;
    *) expected="unknown($arch)" ;;
    esac
    echo "NAS 架构：$arch（应构建 $expected，当前 NAS_PLATFORM=$NAS_PLATFORM）"
    [ "$expected" = "$NAS_PLATFORM" ] || warn "NAS_PLATFORM 与 NAS 架构不一致，请修改 nas/nas.env"
    remote "$NAS_DOCKER version --format 'docker: {{.Server.Version}}'" || die "NAS 上无法执行 '$NAS_DOCKER'。若需要 sudo，把 NAS_DOCKER 设为 'sudo -n docker' 并配置免密 sudo，或把用户加入 docker 组。"
    remote "$NAS_DOCKER compose version" || die "NAS 上没有 docker compose 插件"
    if remote "test -f $(q "$NAS_DIR/.env")"; then
        echo "部署目录：$NAS_DIR（.env 已存在）"
    else
        warn "$NAS_DIR/.env 不存在，先执行 just nas-init"
    fi
}

# 第一次部署前在 NAS 上建目录并生成 .env（随机数据库密码），已存在则不动
cmd_init() {
    remote "mkdir -p $(q "$NAS_DIR")"
    if remote "test -f $(q "$NAS_DIR/.env")"; then
        log "$NAS_DIR/.env 已存在，不覆盖"
        return
    fi
    local password tmp
    password="$(LC_ALL=C tr -dc 'A-Za-z0-9' </dev/urandom | head -c 32 || true)"
    tmp="$(mktemp)"
    sed "s/__DB_PASSWORD__/$password/" nas/example.env >"$tmp"
    upload "$tmp" "$NAS_DIR/.env"
    rm -f "$tmp"
    remote "chmod 600 $(q "$NAS_DIR/.env")"
    log "已生成 $NAS_DIR/.env（数据库密码已随机生成）"
    echo "下一步：ssh $NAS_HOST 编辑 $NAS_DIR/.env，确认 UPLOAD_LOCATION / DB_DATA_LOCATION / TZ，然后执行 just nas-release"
}

cmd_build() {
    local target="${1:-all}" tag sha ref img
    check_line_endings
    tag="$(compute_tag)"
    sha="$(git rev-parse HEAD)"
    ref="$(git rev-parse --abbrev-ref HEAD)"
    for img in $(images_for "$target"); do
        log "构建 $img:$tag（$NAS_PLATFORM）"
        local common=(
            buildx build --platform "$NAS_PLATFORM" --load
            -t "$img:$tag" -t "$img:latest"
            --label "org.opencontainers.image.revision=$sha"
            --label "org.opencontainers.image.source=https://github.com/JH-Wen/imemory"
            --label "org.opencontainers.image.version=$tag"
            --build-arg "BUILD_IMAGE=$tag"
            --build-arg "BUILD_SOURCE_REF=$ref"
            --build-arg "BUILD_SOURCE_COMMIT=$sha"
        )
        if [ "$img" = "$SERVER_IMAGE" ]; then
            docker "${common[@]}" -f server/Dockerfile .
        else
            docker "${common[@]}" --build-arg "DEVICE=$ML_DEVICE" -f machine-learning/Dockerfile machine-learning
        fi
    done
    log "构建完成：tag=$tag"
}

# 把本地镜像流式传到 NAS；NAS 上已有同名 tag 时跳过（tag 含提交 sha，同 tag 即同源码）
cmd_push() {
    local target="${1:-all}" tag img size
    tag="$(compute_tag)"
    for img in $(images_for "$target"); do
        docker image inspect "$img:$tag" >/dev/null 2>&1 || die "本地没有 $img:$tag，先执行 just nas-build"
        if [ "${FORCE:-0}" != "1" ] && remote "$NAS_DOCKER image inspect $(q "$img:$tag") >/dev/null 2>&1"; then
            log "NAS 上已有 $img:$tag，跳过（FORCE=1 可强制重传）"
            continue
        fi
        size="$(docker image inspect -f '{{.Size}}' "$img:$tag")"
        log "传输 $img:$tag（约 $((size / 1024 / 1024)) MiB，未压缩）"
        docker save "$img:$tag" | gzip -1 | ssh "${SSH_OPTS[@]}" "$NAS_HOST" "$NAS_DOCKER load"
        remote "$NAS_DOCKER tag $(q "$img:$tag") $(q "$img:latest")"
    done
}

# 等待 server 容器的 healthcheck 变成 healthy（首次启动要跑数据库迁移，可能较慢）
wait_healthy() {
    local waited=0 status
    log "等待 $SERVER_CONTAINER 就绪（最多 ${HEALTH_TIMEOUT}s）"
    while [ "$waited" -lt "$HEALTH_TIMEOUT" ]; do
        status="$(remote "$NAS_DOCKER inspect -f '{{.State.Health.Status}}' $SERVER_CONTAINER 2>/dev/null" || true)"
        case "$status" in
        healthy)
            log "已就绪：http://<NAS 的 IP>:<.env 里的 IMEMORY_PORT，默认 2283>"
            return 0
            ;;
        unhealthy) die "$SERVER_CONTAINER 变为 unhealthy，用 just nas-logs immich-server 查看日志" ;;
        esac
        sleep 5
        waited=$((waited + 5))
    done
    die "等待超时（当前状态：${status:-unknown}），用 just nas-logs immich-server 查看日志"
}

# 上传编排文件、把 IMEMORY_TAG 写进 NAS 上的 .env，然后 compose up
cmd_up() {
    local tag="${1:-}" img f
    [ -n "$tag" ] || tag="$(compute_tag)"
    remote "test -f $(q "$NAS_DIR/.env")" || die "$NAS_DIR/.env 不存在，先执行 just nas-init"
    for img in "$SERVER_IMAGE" "$ML_IMAGE"; do
        remote "$NAS_DOCKER image inspect $(q "$img:$tag") >/dev/null 2>&1" || die "NAS 上没有 $img:$tag，先执行 just nas-push（或 just nas-release）"
    done
    log "上传编排文件到 $NAS_HOST:$NAS_DIR"
    for f in "${COMPOSE_FILES[@]}"; do
        upload "$f" "$NAS_DIR/$(basename "$f")"
    done
    log "切换到 $tag"
    remote_script "$NAS_DIR" "$tag" <<'EOF'
set -eu
cd "$1"
tag="$2"
cur="$(sed -n 's/^IMEMORY_TAG=//p' .env | tail -n1)"
if [ -n "$cur" ] && [ "$cur" != "$tag" ]; then
    if grep -q '^IMEMORY_PREVIOUS_TAG=' .env; then
        sed -i "s|^IMEMORY_PREVIOUS_TAG=.*|IMEMORY_PREVIOUS_TAG=$cur|" .env
    else
        printf 'IMEMORY_PREVIOUS_TAG=%s\n' "$cur" >>.env
    fi
fi
if grep -q '^IMEMORY_TAG=' .env; then
    sed -i "s|^IMEMORY_TAG=.*|IMEMORY_TAG=$tag|" .env
else
    printf 'IMEMORY_TAG=%s\n' "$tag" >>.env
fi
echo "IMEMORY_TAG: ${cur:-<none>} -> $tag"
EOF
    remote "cd $(q "$NAS_DIR") && $NAS_DOCKER compose up -d --remove-orphans"
    wait_healthy
}

cmd_release() {
    cmd_check
    cmd_build all
    cmd_push all
    cmd_up
}

# 回滚到指定 tag，不传则回到 .env 里记录的 IMEMORY_PREVIOUS_TAG
cmd_rollback() {
    local tag="${1:-}"
    if [ -z "$tag" ]; then
        tag="$(remote "sed -n 's/^IMEMORY_PREVIOUS_TAG=//p' $(q "$NAS_DIR/.env") | tail -n1")"
        [ -n "$tag" ] || die "NAS 上没有记录上一个版本，请显式指定 tag（just nas-images 可列出）"
    fi
    warn "immich 的数据库迁移只能前进：如果新版本带了迁移，回滚后旧版本可能无法启动，需要先恢复数据库备份。"
    cmd_up "$tag"
}

cmd_status() {
    remote "grep -E '^IMEMORY_(PREVIOUS_)?TAG=' $(q "$NAS_DIR/.env") || true"
    remote "cd $(q "$NAS_DIR") && $NAS_DOCKER compose ps"
}

cmd_logs() {
    local service="${1:-}"
    ssh -t "$NAS_HOST" "cd $(q "$NAS_DIR") && $NAS_DOCKER compose logs -f --tail 200 $service"
}

cmd_images() {
    remote "$NAS_DOCKER images --format 'table {{.Repository}}\t{{.Tag}}\t{{.CreatedSince}}\t{{.Size}}' --filter reference='$IMAGE_PREFIX/*'"
}

# 只保留最近 KEEP_IMAGES 个 tag，以及当前 / 上一个正在使用的 tag
cmd_prune() {
    remote_script "$NAS_DIR" "$NAS_DOCKER" "$KEEP_IMAGES" "$SERVER_IMAGE" "$ML_IMAGE" <<'EOF'
set -eu
dir="$1"; dk="$2"; keep="$3"; shift 3
cur="$(sed -n 's/^IMEMORY_TAG=//p' "$dir/.env" | tail -n1)"
prev="$(sed -n 's/^IMEMORY_PREVIOUS_TAG=//p' "$dir/.env" | tail -n1)"
for repo in "$@"; do
    n=0
    $dk images --format '{{.Tag}}' "$repo" | grep -v '^latest$' | grep -v '^<none>$' | while read -r t; do
        n=$((n + 1))
        if [ "$n" -le "$keep" ] || [ "$t" = "$cur" ] || [ "$t" = "$prev" ]; then continue; fi
        echo "删除 $repo:$t"
        $dk rmi "$repo:$t" >/dev/null
    done
done
$dk image prune -f >/dev/null
EOF
    cmd_images
}

cmd_down() {
    remote "cd $(q "$NAS_DIR") && $NAS_DOCKER compose down"
}

# 在本机用同一份 nas/compose.yaml 跑刚构建的镜像，推到 NAS 之前先自测
cmd_local_up() {
    local tag
    tag="$(compute_tag)"
    if [ ! -f nas/local.env ]; then
        sed -e 's/__DB_PASSWORD__/postgres/' \
            -e 's|^UPLOAD_LOCATION=.*|UPLOAD_LOCATION=./.local/library|' \
            -e 's|^DB_DATA_LOCATION=.*|DB_DATA_LOCATION=pgdata|' \
            nas/example.env >nas/local.env
        log "已生成 nas/local.env（本地自测用，已被 gitignore）"
    fi
    IMEMORY_TAG="$tag" IMEMORY_ENV_FILE=local.env docker compose -p imemory-local -f nas/compose.yaml --env-file nas/local.env up -d --remove-orphans
    log "本地实例：http://localhost:${IMEMORY_PORT:-2283}（tag=$tag）"
}

cmd_local_down() {
    IMEMORY_TAG=unused IMEMORY_ENV_FILE=local.env docker compose -p imemory-local -f nas/compose.yaml --env-file nas/local.env down "$@"
}

usage() {
    cat <<'EOF'
用法：nas/scripts/nas.sh <命令> [参数]
  config              打印生效的配置与当前提交对应的 tag
  check               检查 SSH / NAS 上的 docker / CPU 架构
  init                首次部署：在 NAS 上建目录并生成 .env
  build [all|server|ml]   本地构建镜像
  push  [all|server|ml]   把镜像直传到 NAS
  up [tag]            上传编排文件并以指定 tag（默认当前提交）启动
  release             check + build + push + up
  rollback [tag]      回滚（默认回到上一个 tag）
  status              当前 tag 与容器状态
  logs [service]      跟踪日志
  images              列出 NAS 上的 imemory 镜像
  prune               清理旧镜像
  down                停止 NAS 上的服务（不删数据）
  local-up / local-down   在本机用同一份 compose 自测
EOF
}

main() {
    local cmd="${1:-}"
    [ $# -gt 0 ] && shift
    case "$cmd" in
    config) cmd_config ;;
    check) cmd_check ;;
    init) cmd_init ;;
    build) cmd_build "$@" ;;
    push) cmd_push "$@" ;;
    up) cmd_up "$@" ;;
    release) cmd_release ;;
    rollback) cmd_rollback "$@" ;;
    status) cmd_status ;;
    logs) cmd_logs "$@" ;;
    images) cmd_images ;;
    prune) cmd_prune ;;
    down) cmd_down ;;
    local-up) cmd_local_up ;;
    local-down) cmd_local_down "$@" ;;
    *)
        usage
        [ -z "$cmd" ] || exit 2
        ;;
    esac
}

main "$@"
