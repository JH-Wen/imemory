#!/usr/bin/env bash
# 远程命令字符串里的变量（NAS_DIR、NAS_DOCKER 等）本来就要在本机展开后再发给 NAS，忽略 SC2029
# shellcheck disable=SC2029
# imemory 的 NAS 部署脚本。justfile 里的 nas-* / local-* 指令都转到这里。
#
# 流程：push 到 main → GitHub Actions（.github/workflows/imemory-images.yml）构建镜像推到 GHCR
#       → 本脚本经 SSH 让 NAS 拉取指定 tag 并 docker compose up。
#
# 设计要点：
# - 镜像 tag = `<server/package.json 的版本>-<8 位提交 sha>`，能从 tag 反查到源码提交。
# - NAS 上当前运行的 tag 记在 $NAS_DIR/.env 的 IMEMORY_TAG，上一个记在 IMEMORY_PREVIOUS_TAG，
#   所以在 NAS 上直接 `docker compose up -d` 也会起同一个版本，回滚只需改回 tag。
# - 本地也能用同名镜像构建（build / local-up），推到 NAS 之前在本机自测。
#
# 配置来自 nas/nas.env（参考 nas/nas.env.example）。已经在环境变量里设了的键以环境变量为准，
# 方便临时覆盖：`NAS_HOST=admin@192.168.1.20 just nas-status`。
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
NAS_SSH_KEY="${NAS_SSH_KEY:-}"
NAS_DIR="${NAS_DIR:-/volume1/docker/imemory}"
NAS_DOCKER="${NAS_DOCKER:-docker}"
IMEMORY_REGISTRY="${IMEMORY_REGISTRY:-ghcr.io/jh-wen}"
GITHUB_REPO="${GITHUB_REPO:-JH-Wen/imemory}"
IMAGES_WORKFLOW="${IMAGES_WORKFLOW:-imemory-images.yml}"
KEEP_IMAGES="${KEEP_IMAGES:-3}"
HEALTH_TIMEOUT="${HEALTH_TIMEOUT:-600}"
LOCAL_PLATFORM="${LOCAL_PLATFORM:-linux/amd64}"

SERVER_IMAGE="$IMEMORY_REGISTRY/imemory-server"
ML_IMAGE="$IMEMORY_REGISTRY/imemory-machine-learning"
SERVER_CONTAINER="imemory_server"
SSH_OPTS=(-o BatchMode=yes -o ConnectTimeout=10)
if [ -n "$NAS_SSH_KEY" ]; then
    SSH_OPTS+=(-i "${NAS_SSH_KEY/#\~/$HOME}" -o IdentitiesOnly=yes)
fi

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

# 把本地文件内容写到 NAS 上的路径（不依赖 scp/sftp）
upload() {
    local src="$1" dst="$2"
    ssh "${SSH_OPTS[@]}" "$NAS_HOST" "cat > $(q "$dst")" <"$src"
}

# 某个提交对应的镜像 tag
tag_for_commit() {
    local sha="$1" version
    version="$(git show "$sha:server/package.json" | sed -n 's/^[[:space:]]*"version":[[:space:]]*"\([^"]*\)".*/\1/p' | head -n1)"
    echo "${version}-${sha:0:8}"
}

# 当前工作区对应的 tag；不干净时默认拒绝（ALLOW_DIRTY=1 可强制，带 -dirty-<改动哈希> 后缀）
compute_local_tag() {
    local tag
    tag="$(tag_for_commit "$(git rev-parse HEAD)")"
    if [ -n "$(git status --porcelain --untracked-files=no)" ]; then
        if [ "${ALLOW_DIRTY:-0}" != "1" ]; then
            die "工作区有未提交的改动，构建出的镜像将无法对应到任何提交。先提交，或用 ALLOW_DIRTY=1 强制。"
        fi
        # 用未提交改动的哈希做后缀：同一份改动在 build / local-up 之间算出同一个 tag
        tag="${tag}-dirty-$(git diff HEAD --binary | git hash-object --stdin | cut -c1-8)"
    fi
    echo "$tag"
}

# main 上最近一次镜像构建成功的提交 sha（需要 gh CLI）
latest_built_sha() {
    command -v gh >/dev/null || die "需要 gh CLI 查询 CI 结果，或显式指定 tag：just nas-deploy <tag>"
    gh run list -R "$GITHUB_REPO" -w "$IMAGES_WORKFLOW" -b main -s success -L 1 --json headSha --jq '.[0].headSha // empty'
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

cmd_config() {
    cat <<EOF
NAS_HOST=$NAS_HOST
NAS_SSH_KEY=${NAS_SSH_KEY:-<ssh 默认>}
NAS_DIR=$NAS_DIR
NAS_DOCKER=$NAS_DOCKER
IMEMORY_REGISTRY=$IMEMORY_REGISTRY
GITHUB_REPO=$GITHUB_REPO
KEEP_IMAGES=$KEEP_IMAGES
当前提交对应的 tag=$(ALLOW_DIRTY=1 compute_local_tag)
EOF
}

# 检查 SSH、NAS 上的 docker / compose、CPU 架构
cmd_check() {
    log "连接 $NAS_HOST"
    local arch
    arch="$(remote 'uname -m')" || die "SSH 连不上 $NAS_HOST。确认 NAS 已开启 SSH、能免密登录（见 docs/imemory/nas-deploy.md）。"
    echo "NAS 架构：$arch"
    case "$arch" in
    x86_64 | amd64) ;;
    *) warn "CI 只构建 linux/amd64 镜像，这台 NAS 是 $arch，需要修改 .github/workflows/imemory-images.yml 的 platforms" ;;
    esac
    remote "$NAS_DOCKER version --format 'docker: {{.Server.Version}}'" || die "NAS 上无法执行 '$NAS_DOCKER'。把 SSH 用户加入 docker 组（sudo usermod -aG docker \$USER，重新登录生效）。"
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
    echo "下一步：确认 $NAS_DIR/.env 里的 UPLOAD_LOCATION / DB_DATA_LOCATION / TZ，然后执行 just nas-deploy"
}

# 本地构建镜像（与 CI 同名同 tag），用于 local-up 自测
cmd_build() {
    local target="${1:-all}" tag sha ref
    check_line_endings
    tag="$(compute_local_tag)"
    sha="$(git rev-parse HEAD)"
    ref="$(git rev-parse --abbrev-ref HEAD)"
    local common=(
        buildx build --platform "$LOCAL_PLATFORM" --load
        --label "org.opencontainers.image.revision=$sha"
        --label "org.opencontainers.image.version=$tag"
        --build-arg "BUILD_IMAGE=$tag"
        --build-arg "BUILD_SOURCE_REF=$ref"
        --build-arg "BUILD_SOURCE_COMMIT=$sha"
    )
    case "$target" in all | server) ;; ml) ;; *) die "目标只能是 all / server / ml" ;; esac
    if [ "$target" != "ml" ]; then
        log "构建 $SERVER_IMAGE:$tag"
        docker "${common[@]}" -t "$SERVER_IMAGE:$tag" -f server/Dockerfile .
    fi
    if [ "$target" != "server" ]; then
        log "构建 $ML_IMAGE:$tag"
        docker "${common[@]}" -t "$ML_IMAGE:$tag" --build-arg DEVICE=cpu -f machine-learning/Dockerfile machine-learning
    fi
    log "构建完成：tag=$tag"
}

# 等待 server 容器的 healthcheck 变成 healthy（首次启动要跑数据库迁移，可能较慢）
wait_healthy() {
    local waited=0 status=""
    log "等待 $SERVER_CONTAINER 就绪（最多 ${HEALTH_TIMEOUT}s）"
    while [ "$waited" -lt "$HEALTH_TIMEOUT" ]; do
        status="$(remote "$NAS_DOCKER inspect -f '{{.State.Health.Status}}' $SERVER_CONTAINER 2>/dev/null" || true)"
        case "$status" in
        healthy)
            log "已就绪"
            return 0
            ;;
        unhealthy) die "$SERVER_CONTAINER 变为 unhealthy，用 just nas-logs immich-server 查看日志" ;;
        esac
        sleep 5
        waited=$((waited + 5))
    done
    die "等待超时（当前状态：${status:-unknown}），用 just nas-logs immich-server 查看日志"
}

# 上传编排文件、把 IMEMORY_TAG 写进 NAS 上的 .env，拉取镜像后 compose up。
# 不指定 tag 时部署 main 上最近一次 CI 构建成功的版本。
cmd_deploy() {
    local tag="${1:-}" sha f
    if [ -z "$tag" ]; then
        sha="$(latest_built_sha)"
        [ -n "$sha" ] || die "main 上还没有构建成功的镜像，先看 GitHub Actions 的 imemory images"
        git cat-file -e "$sha" 2>/dev/null || git fetch --quiet origin main
        tag="$(tag_for_commit "$sha")"
        log "main 上最近构建成功的提交：${sha:0:8}（$(git log -1 --format=%s "$sha")）"
    fi
    remote "test -f $(q "$NAS_DIR/.env")" || die "$NAS_DIR/.env 不存在，先执行 just nas-init"
    log "上传编排文件到 $NAS_HOST:$NAS_DIR"
    for f in "${COMPOSE_FILES[@]}"; do
        upload "$f" "$NAS_DIR/$(basename "$f")"
    done
    log "切换到 $tag"
    remote_script "$NAS_DIR" "$tag" "$IMEMORY_REGISTRY" <<'EOF'
set -eu
cd "$1"
tag="$2"
registry="$3"
set_key() {
    if grep -q "^$1=" .env; then
        sed -i "s|^$1=.*|$1=$2|" .env
    else
        printf '%s=%s\n' "$1" "$2" >>.env
    fi
}
cur="$(sed -n 's/^IMEMORY_TAG=//p' .env | tail -n1)"
if [ -n "$cur" ] && [ "$cur" != "$tag" ]; then
    set_key IMEMORY_PREVIOUS_TAG "$cur"
fi
set_key IMEMORY_TAG "$tag"
set_key IMEMORY_REGISTRY "$registry"
echo "IMEMORY_TAG: ${cur:-<none>} -> $tag"
EOF
    log "拉取镜像"
    remote "cd $(q "$NAS_DIR") && $NAS_DOCKER compose pull" || die "拉取失败。镜像不存在（CI 还没构建完？）或 GHCR 包是私有的（见 docs/imemory/nas-deploy.md）"
    remote "cd $(q "$NAS_DIR") && $NAS_DOCKER compose up -d --remove-orphans"
    wait_healthy
}

# 推送后的一条龙：确认已推送 → 等 CI 构建当前提交 → 部署
cmd_release() {
    local head
    [ -z "$(git status --porcelain --untracked-files=no)" ] || die "工作区有未提交的改动"
    head="$(git rev-parse HEAD)"
    git fetch --quiet origin main
    [ "$(git rev-parse origin/main)" = "$head" ] || die "HEAD 与 origin/main 不一致，先 git push"
    local run
    run="$(gh run list -R "$GITHUB_REPO" -w "$IMAGES_WORKFLOW" -c "$head" -L 1 --json databaseId --jq '.[0].databaseId // empty')"
    if [ -n "$run" ]; then
        log "等待 CI 构建 ${head:0:8}（gh run $run）"
        gh run watch "$run" -R "$GITHUB_REPO" --exit-status --interval 30 >/dev/null || die "CI 构建失败：gh run view $run -R $GITHUB_REPO --log-failed"
    else
        warn "这个提交没有触发镜像构建（只改了文档等），部署 main 上最近一次构建成功的版本"
    fi
    cmd_check
    cmd_deploy
}

# 回滚到指定 tag，不传则回到 .env 里记录的 IMEMORY_PREVIOUS_TAG
cmd_rollback() {
    local tag="${1:-}"
    if [ -z "$tag" ]; then
        tag="$(remote "sed -n 's/^IMEMORY_PREVIOUS_TAG=//p' $(q "$NAS_DIR/.env") | tail -n1")"
        [ -n "$tag" ] || die "NAS 上没有记录上一个版本，请显式指定 tag（just nas-images 可列出）"
    fi
    warn "immich 的数据库迁移只能前进：如果新版本带了迁移，回滚后旧版本可能无法启动，需要先恢复数据库备份。"
    cmd_deploy "$tag"
}

cmd_status() {
    remote "grep -E '^IMEMORY_(PREVIOUS_)?TAG=' $(q "$NAS_DIR/.env") || true"
    remote "cd $(q "$NAS_DIR") && $NAS_DOCKER compose ps"
}

cmd_logs() {
    local service="${1:-}"
    ssh -t "${SSH_OPTS[@]}" "$NAS_HOST" "cd $(q "$NAS_DIR") && $NAS_DOCKER compose logs -f --tail 200 $service"
}

cmd_images() {
    remote "$NAS_DOCKER images --format 'table {{.Repository}}\t{{.Tag}}\t{{.CreatedSince}}\t{{.Size}}' | grep -E '^(REPOSITORY|$IMEMORY_REGISTRY/imemory-)'"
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
    $dk images --format '{{.Tag}}' "$repo" | grep -v -e '^main$' -e '^<none>$' | while read -r t; do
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

# 在本机用同一份 nas/compose.yaml 跑本地构建的镜像，推到 NAS 之前先自测
cmd_local_up() {
    local tag
    tag="$(compute_local_tag)"
    if [ ! -f nas/local.env ]; then
        sed -e 's/__DB_PASSWORD__/postgres/' \
            -e 's|^UPLOAD_LOCATION=.*|UPLOAD_LOCATION=./.local/library|' \
            -e 's|^DB_DATA_LOCATION=.*|DB_DATA_LOCATION=pgdata|' \
            -e 's|^DB_STORAGE_TYPE=.*|# DB_STORAGE_TYPE=HDD|' \
            nas/example.env >nas/local.env
        log "已生成 nas/local.env（本地自测用，已被 gitignore）"
    fi
    IMEMORY_TAG="$tag" IMEMORY_REGISTRY="$IMEMORY_REGISTRY" IMEMORY_ENV_FILE=local.env \
        docker compose -p imemory-local -f nas/compose.yaml --env-file nas/local.env up -d --remove-orphans
    log "本地实例：http://localhost:2283（tag=$tag）"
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
  deploy [tag]        让 NAS 拉取并启动指定 tag（默认 main 上最近一次 CI 构建成功的版本）
  release             等 CI 构建完当前提交后部署
  rollback [tag]      回滚（默认回到上一个 tag）
  status              当前 tag 与容器状态
  logs [service]      跟踪日志
  images              列出 NAS 上的 imemory 镜像
  prune               清理旧镜像
  down                停止 NAS 上的服务（不删数据）
  build [all|server|ml]   本地构建镜像（自测用）
  local-up / local-down   在本机用同一份 compose 跑本地构建的镜像
EOF
}

main() {
    local cmd="${1:-}"
    [ $# -gt 0 ] && shift
    case "$cmd" in
    config) cmd_config ;;
    check) cmd_check ;;
    init) cmd_init ;;
    deploy) cmd_deploy "$@" ;;
    release) cmd_release ;;
    rollback) cmd_rollback "$@" ;;
    status) cmd_status ;;
    logs) cmd_logs "$@" ;;
    images) cmd_images ;;
    prune) cmd_prune ;;
    down) cmd_down ;;
    build) cmd_build "$@" ;;
    local-up) cmd_local_up ;;
    local-down) cmd_local_down "$@" ;;
    *)
        usage
        [ -z "$cmd" ] || exit 2
        ;;
    esac
}

main "$@"
