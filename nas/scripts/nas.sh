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
# - NAS 上 $NAS_DIR/.env 记录三个 tag：
#     IMEMORY_TAG           compose 当前使用的 tag（在 NAS 上直接 `docker compose up -d` 也会起它）
#     IMEMORY_HEALTHY_TAG   最后一次通过健康检查的 tag
#     IMEMORY_PREVIOUS_TAG  再往前一个通过健康检查的 tag
#   只有健康检查通过后才轮换后两个，所以部署失败不会冲掉可用的回滚目标。
# - 部署先把编排文件传到暂存目录并拉取镜像，都成功后才替换线上文件、改 .env；
#   每次成功部署的编排文件存一份在 releases/<tag>/，回滚时用它而不是当前工作区的版本。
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

# 读取 KEY=VALUE 形式的配置文件（不经 shell 求值）；环境变量里已有的键不覆盖，
# 去掉 Windows 换行符与值两端的引号，值开头的 ~ 展开为家目录
load_env_file() {
    local file="$1" line key value
    [ -f "$file" ] || return 0
    while IFS= read -r line || [ -n "$line" ]; do
        line="${line%$'\r'}"
        [[ "$line" =~ ^[[:space:]]*(#|$) ]] && continue
        key="${line%%=*}"
        key="${key//[[:space:]]/}"
        [[ "$key" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || continue
        [ -n "${!key+x}" ] && continue
        value="${line#*=}"
        if [[ "$value" =~ ^\"(.*)\"$ ]] || [[ "$value" =~ ^\'(.*)\'$ ]]; then
            value="${BASH_REMATCH[1]}"
        fi
        [[ "$value" == \~/* ]] && value="$HOME/${value#\~/}"
        export "$key=$value"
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
COMPOSE_PROJECT="imemory"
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

# 确认 SSH 可用；把「连不上」与「文件不存在」区分开，避免把连接失败当成需要初始化
require_ssh() {
    remote true || die "SSH 连不上 $NAS_HOST。确认 NAS 已开启 SSH、能免密登录（见 docs/imemory/nas-deploy.md）。"
}

# NAS 上 .env 是否存在：输出 yes / no；SSH 失败直接退出
remote_env_exists() {
    local out
    out="$(remote "if [ -f $(q "$NAS_DIR/.env") ]; then echo yes; else echo no; fi")" || die "SSH 连不上 $NAS_HOST"
    [ "$out" = yes ] || [ "$out" = no ] || die "无法判断 $NAS_DIR/.env 是否存在（输出：$out）"
    echo "$out"
}

# 读取 NAS 上 .env 里某个键的值（不存在则为空）
remote_env_get() {
    remote "sed -n 's/^$1=//p' $(q "$NAS_DIR/.env") | tail -n1"
}

# 某个提交对应的镜像 tag
tag_for_commit() {
    local sha="$1" version
    version="$(git show "$sha:server/package.json" | sed -n 's/^[[:space:]]*"version":[[:space:]]*"\([^"]*\)".*/\1/p' | head -n1)"
    echo "${version}-${sha:0:8}"
}

# 当前工作区对应的 tag。有未提交的改动或未跟踪（且未被忽略）的文件时默认拒绝——
# 这些文件会被 docker build 的 COPY 带进镜像，却不属于这个提交。
# ALLOW_DIRTY=1 可强制，tag 带 -dirty-<改动哈希> 后缀（哈希包含未跟踪文件的内容）。
compute_local_tag() {
    local tag
    tag="$(tag_for_commit "$(git rev-parse HEAD)")"
    if [ -n "$(git status --porcelain)" ]; then
        if [ "${ALLOW_DIRTY:-0}" != "1" ]; then
            die "工作区有未提交的改动或未跟踪的文件，构建出的镜像将无法对应到任何提交。先提交，或用 ALLOW_DIRTY=1 强制。"
        fi
        tag="${tag}-dirty-$({
            git diff HEAD --binary
            git ls-files --others --exclude-standard -z | xargs -0 -r git hash-object --
        } | git hash-object --stdin | cut -c1-8)"
    fi
    echo "$tag"
}

# main 上最近一次镜像构建成功的提交 sha（需要 gh CLI）
latest_built_sha() {
    command -v gh >/dev/null || die "需要 gh CLI 查询 CI 结果，或显式指定 tag：just nas-deploy <tag>"
    gh run list -R "$GITHUB_REPO" -w "$IMAGES_WORKFLOW" -b main -s success -L 1 --json headSha --jq '.[0].headSha // empty'
}

# 文件改动是否会触发镜像构建。与 imemory-images.yml 的 paths-ignore 保持一致
needs_image_build() {
    local f
    for f in "$@"; do
        case "$f" in
        docs/* | *.md | readme_i18n/* | design/* | mobile/* | fastlane/* | nas/* | justfile) ;;
        *) return 0 ;;
        esac
    done
    return 1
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
    require_ssh
    local arch
    arch="$(remote 'uname -m')"
    echo "NAS 架构：$arch"
    case "$arch" in
    x86_64 | amd64) ;;
    *) warn "CI 只构建 linux/amd64 镜像，这台 NAS 是 $arch，需要修改 .github/workflows/imemory-images.yml 的 platforms" ;;
    esac
    remote "$NAS_DOCKER version --format 'docker: {{.Server.Version}}'" || die "NAS 上无法执行 '$NAS_DOCKER'。把 SSH 用户加入 docker 组（sudo usermod -aG docker \$USER，重新登录生效）。"
    remote "$NAS_DOCKER compose version" || die "NAS 上没有 docker compose 插件"
    if [ "$(remote_env_exists)" = yes ]; then
        echo "部署目录：$NAS_DIR（.env 已存在）"
    else
        warn "$NAS_DIR/.env 不存在，先执行 just nas-init"
    fi
}

# 第一次部署前在 NAS 上建目录并生成 .env（随机数据库密码）。
# 先写临时文件，再以「目标已存在就不覆盖」的方式放到位，绝不截断已有的 .env。
cmd_init() {
    require_ssh
    remote "mkdir -p $(q "$NAS_DIR")"
    if [ "$(remote_env_exists)" = yes ]; then
        log "$NAS_DIR/.env 已存在，不覆盖"
        return
    fi
    local password tmp remote_tmp result
    password="$(LC_ALL=C tr -dc 'A-Za-z0-9' </dev/urandom | head -c 32 || true)"
    [ "${#password}" -eq 32 ] || die "生成数据库密码失败"
    tmp="$(mktemp)"
    sed "s/__DB_PASSWORD__/$password/" nas/example.env >"$tmp"
    remote_tmp="$NAS_DIR/.env.init.$$"
    upload "$tmp" "$remote_tmp" || {
        rm -f "$tmp"
        die "上传 .env 失败，NAS 上没有任何改动（可能残留 $remote_tmp，可删除）"
    }
    rm -f "$tmp"
    result="$(remote_script "$NAS_DIR" "$remote_tmp" "$(wc -l <nas/example.env)" <<'EOF'
set -eu
cd "$1"
tmp="$2"
expected="$3"
chmod 600 "$tmp"
if [ "$(wc -l <"$tmp")" -ne "$expected" ] || ! grep -q '^DB_PASSWORD=[A-Za-z0-9]\{32\}$' "$tmp"; then
    rm -f "$tmp"
    echo incomplete
    exit 0
fi
if [ -e .env ]; then
    rm -f "$tmp"
    echo exists
    exit 0
fi
mv -n "$tmp" .env
[ -e "$tmp" ] && { rm -f "$tmp"; echo exists; exit 0; }
echo created
EOF
)"
    case "$result" in
    created)
        log "已生成 $NAS_DIR/.env（数据库密码已随机生成）"
        echo "下一步：确认 $NAS_DIR/.env 里的 UPLOAD_LOCATION / DB_DATA_LOCATION / TZ，然后执行 just nas-deploy"
        ;;
    exists) log "$NAS_DIR/.env 已存在，不覆盖" ;;
    *) die "上传的 .env 不完整（$result），已丢弃，NAS 上没有任何改动；重新执行 just nas-init" ;;
    esac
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
    case "$target" in all | server | ml) ;; *) die "目标只能是 all / server / ml" ;; esac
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

# 等待本项目的全部容器都在运行，且带 healthcheck 的都是 healthy（首次启动要跑数据库迁移，可能较慢）。
# 成功返回 0；失败或超时返回 1 并打印各容器状态，由调用方决定怎么提示恢复。
wait_healthy() {
    local waited=0 states=""
    log "等待全部容器就绪（最多 ${HEALTH_TIMEOUT}s）"
    while [ "$waited" -lt "$HEALTH_TIMEOUT" ]; do
        states="$(remote "cd $(q "$NAS_DIR") && $NAS_DOCKER compose ps -a --format '{{.Service}} {{.State}} {{.Health}}'" || true)"
        if [ -n "$states" ] && ! grep -qvE '^[^ ]+ running (healthy)?$' <<<"$states"; then
            log "已就绪"
            return 0
        fi
        if grep -qE ' (exited|dead) | unhealthy$' <<<"$states" && [ "$waited" -ge 60 ]; then
            break
        fi
        sleep 5
        waited=$((waited + 5))
    done
    warn "容器状态：
${states:-<无法获取>}"
    return 1
}

# 部署指定 tag（不指定时为 main 上最近一次 CI 构建成功的版本）。
# 第二个参数 snapshot=1 表示使用 NAS 上 releases/<tag>/ 里保存的编排文件（回滚用）。
cmd_deploy() {
    local tag="${1:-}" use_snapshot="${2:-0}" sha f staging
    if [ -z "$tag" ]; then
        sha="$(latest_built_sha)"
        [ -n "$sha" ] || die "main 上还没有构建成功的镜像，先看 GitHub Actions 的 imemory images"
        git cat-file -e "$sha" 2>/dev/null || git fetch --quiet origin main
        tag="$(tag_for_commit "$sha")"
        log "main 上最近构建成功的提交：${sha:0:8}（$(git log -1 --format=%s "$sha")）"
    fi
    require_ssh
    [ "$(remote_env_exists)" = yes ] || die "$NAS_DIR/.env 不存在，先执行 just nas-init"

    # 1. 暂存编排文件并校验、拉取镜像。这一步失败时线上文件与 .env 都没动
    staging="$NAS_DIR/.staging"
    remote "rm -rf $(q "$staging") && mkdir -p $(q "$staging") && ln -s ../.env $(q "$staging/.env")"
    if [ "$use_snapshot" = 1 ]; then
        log "使用 NAS 上保存的 $tag 的编排文件"
        remote "cp $(q "$NAS_DIR/releases/$tag")/* $(q "$staging")/"
    else
        log "上传编排文件到 $NAS_HOST:$staging"
        for f in "${COMPOSE_FILES[@]}"; do
            upload "$f" "$staging/$(basename "$f")"
        done
    fi
    remote "cd $(q "$staging") && IMEMORY_TAG=$(q "$tag") IMEMORY_REGISTRY=$(q "$IMEMORY_REGISTRY") $NAS_DOCKER compose -p $COMPOSE_PROJECT config -q" ||
        die "编排文件校验失败，线上没有任何改动"
    log "拉取 $tag 缺少的镜像"
    remote "cd $(q "$staging") && IMEMORY_TAG=$(q "$tag") IMEMORY_REGISTRY=$(q "$IMEMORY_REGISTRY") $NAS_DOCKER compose -p $COMPOSE_PROJECT pull --policy missing" ||
        die "拉取失败，线上没有任何改动。镜像不存在（CI 还没构建完？just ci 查看）或 GHCR 不可访问"

    # 2. 切换：替换线上编排文件、写 .env，然后启动
    log "切换到 $tag"
    remote_script "$NAS_DIR" "$tag" "$IMEMORY_REGISTRY" <<'EOF'
set -eu
cd "$1"
for f in .staging/*.yml .staging/*.yaml; do
    [ -e "$f" ] || continue
    cp "$f" "$(basename "$f").new" && mv -f "$(basename "$f").new" "$(basename "$f")"
done
set_key() {
    if grep -q "^$1=" .env; then
        sed -i "s|^$1=.*|$1=$2|" .env
    else
        printf '%s=%s\n' "$1" "$2" >>.env
    fi
}
echo "IMEMORY_TAG: $(sed -n 's/^IMEMORY_TAG=//p' .env | tail -n1) -> $2"
set_key IMEMORY_TAG "$2"
set_key IMEMORY_REGISTRY "$3"
EOF
    local healthy
    healthy="$(remote_env_get IMEMORY_HEALTHY_TAG)"
    if ! remote "cd $(q "$NAS_DIR") && $NAS_DOCKER compose up -d --remove-orphans" || ! wait_healthy; then
        die "部署 $tag 失败。最后一次健康的版本是 ${healthy:-<无记录>}。
  查看日志：just nas-logs immich-server
  如果新版本已经执行了数据库迁移，先按 docs/imemory/nas-deploy.md「回滚」一节恢复数据库，再回滚；
  否则直接执行 just nas-rollback 回到 ${healthy:-上一个版本}。"
    fi

    # 3. 健康检查通过：轮换健康记录，并保存这次实际使用的编排文件
    remote_script "$NAS_DIR" "$tag" "$healthy" <<'EOF'
set -eu
cd "$1"
tag="$2"
old="$3"
set_key() {
    if grep -q "^$1=" .env; then
        sed -i "s|^$1=.*|$1=$2|" .env
    else
        printf '%s=%s\n' "$1" "$2" >>.env
    fi
}
if [ -n "$old" ] && [ "$old" != "$tag" ]; then
    set_key IMEMORY_PREVIOUS_TAG "$old"
fi
set_key IMEMORY_HEALTHY_TAG "$tag"
mkdir -p "releases/$tag"
for f in .staging/*.yml .staging/*.yaml; do
    [ -e "$f" ] && cp "$f" "releases/$tag/"
done
rm -rf .staging
EOF
    log "部署完成：$tag"
}

# 推送后的一条龙：确认已推送 → 等 CI 构建当前提交 → 部署这个提交的镜像
cmd_release() {
    local head run="" i last f changed=()
    [ -z "$(git status --porcelain --untracked-files=no)" ] || die "工作区有未提交的改动"
    head="$(git rev-parse HEAD)"
    git fetch --quiet origin main
    [ "$(git rev-parse origin/main)" = "$head" ] || die "HEAD 与 origin/main 不一致，先 git push"
    # 刚 push 完 GitHub 可能还没登记这次运行，稍等重试
    for i in 1 2 3 4 5 6; do
        run="$(gh run list -R "$GITHUB_REPO" -w "$IMAGES_WORKFLOW" -c "$head" -L 1 --json databaseId --jq '.[0].databaseId // empty')"
        [ -n "$run" ] && break
        [ "$i" -lt 6 ] && sleep 10
    done
    if [ -n "$run" ]; then
        log "等待 CI 构建 ${head:0:8}（gh run $run）"
        gh run watch "$run" -R "$GITHUB_REPO" --exit-status --interval 30 >/dev/null || die "CI 构建失败：gh run view $run -R $GITHUB_REPO --log-failed"
        cmd_check
        cmd_deploy "$(tag_for_commit "$head")"
        return
    fi
    # 没有运行：只有当自上次成功构建以来的改动都不触发构建时，才部署上次构建的版本
    last="$(latest_built_sha)"
    [ -n "$last" ] || die "找不到任何构建成功的镜像"
    git cat-file -e "$last" 2>/dev/null || git fetch --quiet origin main
    while IFS= read -r f; do changed+=("$f"); done < <(git diff --name-only "$last" "$head")
    if needs_image_build "${changed[@]}"; then
        die "${head:0:8} 有需要构建镜像的改动，但 GitHub Actions 上找不到它的 imemory images 运行，请到 Actions 页面确认"
    fi
    warn "${head:0:8} 相对上次构建 ${last:0:8} 只改了文档 / nas/ 等不需要构建镜像的文件，部署 ${last:0:8} 的镜像"
    cmd_check
    cmd_deploy "$(tag_for_commit "$last")"
}

# 回滚。不传 tag 时：上次部署失败（当前 tag ≠ 最后健康的 tag）就回到最后健康的版本，否则回到上一个健康版本。
# 优先使用 NAS 上为该 tag 保存的编排文件；本地已有的镜像不会重新拉取（GHCR 不可用时也能回滚）。
cmd_rollback() {
    local tag="${1:-}" current healthy previous
    require_ssh
    if [ -z "$tag" ]; then
        current="$(remote_env_get IMEMORY_TAG)"
        healthy="$(remote_env_get IMEMORY_HEALTHY_TAG)"
        previous="$(remote_env_get IMEMORY_PREVIOUS_TAG)"
        if [ -n "$healthy" ] && [ "$current" != "$healthy" ]; then
            tag="$healthy"
        else
            tag="$previous"
        fi
        [ -n "$tag" ] || die "NAS 上没有可回滚的版本记录，请显式指定 tag（just nas-images 可列出）"
    fi
    warn "immich 的数据库迁移只能前进：如果要回滚的新版本带了迁移，需要先按 docs/imemory/nas-deploy.md「回滚」一节恢复数据库。"
    if remote "test -d $(q "$NAS_DIR/releases/$tag")"; then
        cmd_deploy "$tag" 1
    else
        warn "NAS 上没有保存 $tag 的编排文件，使用当前工作区的 nas/compose.yaml"
        cmd_deploy "$tag"
    fi
}

cmd_status() {
    remote "grep -E '^IMEMORY_(HEALTHY_|PREVIOUS_)?TAG=' $(q "$NAS_DIR/.env") || true"
    remote "cd $(q "$NAS_DIR") && $NAS_DOCKER compose ps"
}

cmd_logs() {
    local service="${1:-}"
    ssh -t "${SSH_OPTS[@]}" "$NAS_HOST" "cd $(q "$NAS_DIR") && $NAS_DOCKER compose logs -f --tail 200 $service"
}

cmd_images() {
    remote "$NAS_DOCKER images --format 'table {{.Repository}}\t{{.Tag}}\t{{.CreatedSince}}\t{{.Size}}' | grep -E '^(REPOSITORY|$IMEMORY_REGISTRY/imemory-)'"
}

# 只保留最近 KEEP_IMAGES 个 tag，以及当前 / 最后健康 / 上一个健康的 tag。只动 imemory 自己的镜像
cmd_prune() {
    remote_script "$NAS_DIR" "$NAS_DOCKER" "$KEEP_IMAGES" "$SERVER_IMAGE" "$ML_IMAGE" <<'EOF'
set -eu
dir="$1"; dk="$2"; keep="$3"; shift 3
get() { sed -n "s/^$1=//p" "$dir/.env" | tail -n1; }
cur="$(get IMEMORY_TAG)"
healthy="$(get IMEMORY_HEALTHY_TAG)"
prev="$(get IMEMORY_PREVIOUS_TAG)"
for repo in "$@"; do
    n=0
    $dk images --format '{{.Tag}}' "$repo" | grep -v -e '^main$' -e '^<none>$' | while read -r t; do
        n=$((n + 1))
        if [ "$n" -le "$keep" ] || [ "$t" = "$cur" ] || [ "$t" = "$healthy" ] || [ "$t" = "$prev" ]; then continue; fi
        echo "删除 $repo:$t"
        $dk rmi "$repo:$t" >/dev/null
    done
done
EOF
    cmd_images
}

cmd_down() {
    remote "cd $(q "$NAS_DIR") && $NAS_DOCKER compose down"
}

# 本地自测时 compose 的 extends 按 compose 文件所在目录找硬件加速片段，复制一份到 nas/（已被 gitignore）
stage_local_hwaccel() {
    cp docker/hwaccel.ml.yml docker/hwaccel.transcoding.yml nas/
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
    stage_local_hwaccel
    IMEMORY_TAG="$tag" IMEMORY_REGISTRY="$IMEMORY_REGISTRY" IMEMORY_ENV_FILE=local.env \
        docker compose -p imemory-local -f nas/compose.yaml --env-file nas/local.env up -d --remove-orphans
    log "本地实例：http://localhost:2283（tag=$tag）"
}

cmd_local_down() {
    stage_local_hwaccel
    IMEMORY_TAG=unused IMEMORY_ENV_FILE=local.env docker compose -p imemory-local -f nas/compose.yaml --env-file nas/local.env down "$@"
}

usage() {
    cat <<'EOF'
用法：nas/scripts/nas.sh <命令> [参数]
  config              打印生效的配置与当前提交对应的 tag
  check               检查 SSH / NAS 上的 docker / CPU 架构
  init                首次部署：在 NAS 上建目录并生成 .env（已存在则不动）
  deploy [tag]        让 NAS 拉取并启动指定 tag（默认 main 上最近一次 CI 构建成功的版本）
  release             等 CI 构建完当前提交后部署它
  rollback [tag]      回滚（默认：上次部署失败则回到最后健康的版本，否则回到上一个健康版本）
  status              当前 / 健康 / 上一个 tag 与容器状态
  logs [service]      跟踪日志
  images              列出 NAS 上的 imemory 镜像
  prune               清理旧的 imemory 镜像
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
    deploy) cmd_deploy "${1:-}" ;;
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
