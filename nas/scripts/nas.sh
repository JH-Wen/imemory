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
# - 每次部署都有一个部署编号 `<时间>_<tag>`。通过健康检查后，这次实际使用的编排文件和 tag 存进
#   $NAS_DIR/releases/<部署编号>/，同一个镜像 tag 的多次发布（例如只改了编排）也能区分。
# - $NAS_DIR/.env 的 IMEMORY_TAG 是 compose 当前使用的 tag（在 NAS 上直接 `docker compose up -d` 也会起它）。
# - 回滚记录放在 $NAS_DIR/deploy.state（不放 .env：.env 会作为环境变量文件传进容器，改它会让容器被重建）：
#     IMEMORY_HEALTHY_DEPLOY   最后一次通过健康检查的部署编号
#     IMEMORY_PREVIOUS_DEPLOY  再往前一次通过健康检查的部署编号
#   $NAS_DIR/.deploying 存在表示上一次部署没有走到健康检查通过。
# - 部署先在 .staging/ 里准备好编排文件和候选 .env，校验并拉取镜像，这一步失败时线上什么都没动；
#   只有全部容器健康后才登记部署记录、轮换回滚目标。
# - restore-db 把「跨数据库迁移的回滚」做成一条带检查的命令，不靠手敲删库命令。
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
KEEP_RELEASES="${KEEP_RELEASES:-5}"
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

# 把本地文件内容写到 NAS 上的路径（不依赖 scp/sftp）。以 umask 077 创建，避免含密码的文件短暂可读
upload() {
    local src="$1" dst="$2"
    ssh "${SSH_OPTS[@]}" "$NAS_HOST" "umask 077 && cat > $(q "$dst")" <"$src"
}

# 确认 SSH 可用
require_ssh() {
    remote true || die "SSH 连不上 $NAS_HOST。确认 NAS 已开启 SSH、能免密登录（见 docs/imemory/nas-deploy.md）。"
}

# 在 NAS 上做一次是 / 否判断（参数是 test 表达式）。只接受明确的 yes / no，
# SSH 失败或输出异常直接退出——不能把「连不上」当成「不存在」
remote_yes() {
    local out
    out="$(remote "if $1; then echo yes; else echo no; fi")" || die "SSH 查询失败：$1"
    case "$out" in
    yes) return 0 ;;
    no) return 1 ;;
    *) die "无法判断：$1（输出：$out）" ;;
    esac
}

# 读取 NAS 上 .env 里某个键的值（不存在则为空）；SSH 失败直接退出
remote_env_get() {
    remote "sed -n 's/^$1=//p' $(q "$NAS_DIR/.env") | tail -n1" || die "读取 NAS 上的 .env 失败"
}

# 读取 NAS 上 deploy.state 里某个键的值（文件或键不存在则为空）；SSH 失败直接退出
remote_state_get() {
    remote "sed -n 's/^$1=//p' $(q "$NAS_DIR/deploy.state") 2>/dev/null | tail -n1; true" || die "读取 NAS 上的 deploy.state 失败"
}

# 读取某条部署记录对应的镜像 tag
release_tag() {
    remote "cat $(q "$NAS_DIR/releases/$1/TAG")" || die "读取部署记录 $1 失败"
}

# 某个提交对应的镜像 tag
tag_for_commit() {
    local sha="$1" version
    version="$(git show "$sha:server/package.json" | sed -n 's/^[[:space:]]*"version":[[:space:]]*"\([^"]*\)".*/\1/p' | head -n1)"
    echo "${version}-${sha:0:8}"
}

# 当前工作区对应的 tag。有未提交的改动或未跟踪（且未被忽略）的文件时默认拒绝——
# 这些文件会被 docker build 的 COPY 带进镜像，却不属于这个提交。
# ALLOW_DIRTY=1 可强制，tag 带 -dirty-<改动哈希> 后缀（哈希包含未跟踪文件的路径与内容）。
compute_local_tag() {
    local tag f
    tag="$(tag_for_commit "$(git rev-parse HEAD)")"
    if [ -n "$(git status --porcelain)" ]; then
        if [ "${ALLOW_DIRTY:-0}" != "1" ]; then
            die "工作区有未提交的改动或未跟踪的文件，构建出的镜像将无法对应到任何提交。先提交，或用 ALLOW_DIRTY=1 强制。"
        fi
        local digest="" h
        # 未跟踪文件用 NUL 分隔读取原始路径（中文路径不会被转义），逐个计算内容哈希并检查退出码
        while IFS= read -r -d '' f; do
            h="$(git hash-object -- "$f")" || die "计算未跟踪文件的哈希失败：$f"
            digest+="$h $f"$'\n'
        done < <(git ls-files -z --others --exclude-standard)
        tag="${tag}-dirty-$({
            git diff HEAD --binary
            printf '%s' "$digest"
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
KEEP_RELEASES=$KEEP_RELEASES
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
    if remote_yes "[ -f $(q "$NAS_DIR/.env") ]"; then
        echo "部署目录：$NAS_DIR（.env 已存在）"
    else
        warn "$NAS_DIR/.env 不存在，先执行 just nas-init"
    fi
}

# 第一次部署前在 NAS 上建目录并生成 .env（随机数据库密码）。
# 先以 umask 077 写临时文件，校验完整后以「目标已存在就不覆盖」的方式放到位，绝不截断已有的 .env。
cmd_init() {
    require_ssh
    remote "mkdir -p $(q "$NAS_DIR")" || die "创建 $NAS_DIR 失败"
    if remote_yes "[ -f $(q "$NAS_DIR/.env") ]"; then
        log "$NAS_DIR/.env 已存在，不覆盖"
        return
    fi
    local password tmp remote_tmp result
    password="$(LC_ALL=C tr -dc 'A-Za-z0-9' </dev/urandom | head -c 32 || true)"
    [ "${#password}" -eq 32 ] || die "生成数据库密码失败"
    tmp="$(mktemp)"
    sed "s/__DB_PASSWORD__/$password/" nas/example.env >"$tmp"
    remote_tmp="$NAS_DIR/.env.init.$$"
    if ! upload "$tmp" "$remote_tmp"; then
        rm -f "$tmp"
        remote "rm -f $(q "$remote_tmp")" || true
        die "上传 .env 失败，NAS 上没有任何改动"
    fi
    rm -f "$tmp"
    result="$(remote_script "$NAS_DIR" "$remote_tmp" "$(wc -l <nas/example.env)" <<'EOF'
set -eu
cd "$1"
tmp="$2"
expected="$3"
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
if [ -e "$tmp" ]; then
    rm -f "$tmp"
    echo exists
    exit 0
fi
echo created
EOF
)" || die "初始化失败（SSH 中断？），重新执行 just nas-init"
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

# 本项目全部容器的「服务 状态 健康」列表
container_states() {
    remote "cd $(q "$NAS_DIR") && $NAS_DOCKER compose ps -a --format '{{.Service}} {{.State}} {{.Health}}'"
}

# 全部容器都在运行，且带 healthcheck 的都是 healthy
all_healthy() {
    [ -n "$1" ] && ! grep -qvE '^[^ ]+ running (healthy)?$' <<<"$1"
}

# 等待全部容器就绪（首次启动要跑数据库迁移，可能较慢）。成功返回 0；失败或超时返回 1 并打印状态
wait_healthy() {
    local waited=0 states=""
    log "等待全部容器就绪（最多 ${HEALTH_TIMEOUT}s）"
    while [ "$waited" -lt "$HEALTH_TIMEOUT" ]; do
        states="$(container_states || true)"
        if all_healthy "$states"; then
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

# 旧版本脚本部署的实例没有部署记录：第一次用本脚本部署前，如果当前运行的确实是 .env 里的版本、
# 四个服务齐全且都健康，先把它（连同线上编排文件）登记为一条部署记录，作为回滚目标。
# 核对不通过只跳过登记、不阻止部署（这时往往正需要靠部署来修复）
bootstrap_release() {
    local healthy current states images
    healthy="$(remote_state_get IMEMORY_HEALTHY_DEPLOY)"
    [ -z "$healthy" ] || return 0
    current="$(remote_env_get IMEMORY_TAG)"
    [ -n "$current" ] || return 0
    states="$(container_states || true)"
    images="$(remote "cd $(q "$NAS_DIR") && $NAS_DOCKER compose ps -a --format '{{.Service}} {{.Image}}'" || true)"
    if ! all_healthy "$states" || [ "$(grep -c . <<<"$states")" -ne 4 ] ||
        ! grep -qxF "immich-server $SERVER_IMAGE:$current" <<<"$images" ||
        ! grep -qxF "immich-machine-learning $ML_IMAGE:$current" <<<"$images"; then
        warn "当前运行的服务与 .env 里的 $current 对不上或不健康，跳过登记；这次部署失败时没有自动回滚目标。
$images"
        return 0
    fi
    local id
    id="$(date +%Y%m%d-%H%M%S)_$current"
    remote_script "$NAS_DIR" "$id" "$current" <<'EOF' || die "登记当前版本 $current 为部署记录失败"
set -euo pipefail
cd "$1"
mkdir -p releases
rm -rf "releases/$2.tmp"
mkdir "releases/$2.tmp"
cp compose.yaml hwaccel.*.yml "releases/$2.tmp/"
printf '%s\n' "$3" >"releases/$2.tmp/TAG"
mv "releases/$2.tmp" "releases/$2"
printf 'IMEMORY_HEALTHY_DEPLOY=%s\n' "$2" >deploy.state.new
mv -f deploy.state.new deploy.state
EOF
    log "已把当前运行的 $current 登记为部署记录 $id"
}

# 准备阶段：编排文件与候选 .env 放进 .staging/，校验镜像引用，并拉取缺少的镜像。
# 失败时线上文件与 .env 都没动。第二个参数是部署记录编号（回滚时用记录里的编排文件）
stage_release() {
    local tag="$1" record="${2:-}" staging="$NAS_DIR/.staging" f images
    remote_script "$NAS_DIR" "$tag" "$IMEMORY_REGISTRY" "$record" <<'EOF' || die "准备暂存目录失败，线上没有任何改动"
set -euo pipefail
cd "$1"
rm -rf .staging
mkdir .staging
if [ -n "$4" ]; then
    for f in "releases/$4"/*.yml "releases/$4"/*.yaml; do
        [ -e "$f" ] && cp "$f" .staging/
    done
    [ -s .staging/compose.yaml ]
fi
# 候选 .env：线上 .env 的副本，只改 tag 与镜像仓库。compose 直接读它，不依赖环境变量能否穿过 sudo
umask 077
sed -e '/^IMEMORY_TAG=/d' -e '/^IMEMORY_REGISTRY=/d' .env >.staging/.env
printf 'IMEMORY_TAG=%s\nIMEMORY_REGISTRY=%s\n' "$2" "$3" >>.staging/.env
EOF
    if [ -n "$record" ]; then
        log "使用部署记录 $record 的编排文件"
    else
        log "上传编排文件到 $NAS_HOST:$staging"
        for f in "${COMPOSE_FILES[@]}"; do
            upload "$f" "$staging/$(basename "$f")" || die "上传 $f 失败，线上没有任何改动"
        done
    fi
    images="$(remote "cd $(q "$staging") && $NAS_DOCKER compose -p $COMPOSE_PROJECT config --images")" ||
        die "编排文件校验失败，线上没有任何改动"
    if ! grep -qxF "$SERVER_IMAGE:$tag" <<<"$images" || ! grep -qxF "$ML_IMAGE:$tag" <<<"$images"; then
        die "编排解析出的应用镜像不是 $tag：
$images"
    fi
    log "拉取 $tag 缺少的镜像"
    remote "cd $(q "$staging") && $NAS_DOCKER compose -p $COMPOSE_PROJECT pull --policy missing" ||
        die "拉取失败，线上没有任何改动。镜像不存在（CI 还没构建完？just ci 查看）或 GHCR 不可访问"
}

# 切换阶段：用 .staging/ 替换线上编排文件与 .env。每一步失败都立即停下并说明替换到了哪里
activate_release() {
    remote_script "$NAS_DIR" "$1" <<'EOF' || die "切换编排文件失败（见上面的输出）；.env 没被替换时线上仍是原来的版本"
set -euo pipefail
cd "$1"
printf '%s\n' "$2" >.deploying
for f in .staging/*.yml .staging/*.yaml; do
    [ -e "$f" ] || continue
    name="$(basename "$f")"
    cp "$f" "$name.new" || { echo "复制 $name 失败" >&2; exit 1; }
    mv -f "$name.new" "$name" || { echo "替换 $name 失败" >&2; exit 1; }
    echo "已替换 $name"
done
# 绿联 Docker 的「项目」读的是 docker-compose.yaml（在它的界面里「导入该配置」接管后才会有这份），
# 有它就同步成与 compose.yaml 一致，免得在绿联界面里启动 / 停止时用的是旧编排
if [ -e docker-compose.yaml ]; then
    cp compose.yaml docker-compose.yaml.new || { echo "复制 docker-compose.yaml 失败" >&2; exit 1; }
    mv -f docker-compose.yaml.new docker-compose.yaml || { echo "替换 docker-compose.yaml 失败" >&2; exit 1; }
    echo "已同步 docker-compose.yaml（绿联 Docker 项目）"
fi
cp .staging/.env .env.new || { echo "复制 .env 失败" >&2; exit 1; }
chmod 600 .env.new
mv -f .env.new .env || { echo "替换 .env 失败" >&2; exit 1; }
EOF
}

# 登记阶段：健康检查通过后，先把编排快照完整写好，再更新回滚记录，最后清理旧记录
record_release() {
    local id="$1" tag="$2"
    remote_script "$NAS_DIR" "$id" "$tag" "$KEEP_RELEASES" <<'EOF' || die "部署已健康，但登记部署记录失败；回滚目标没有更新"
set -euo pipefail
cd "$1"
id="$2"; tag="$3"; keep="$4"
mkdir -p releases
rm -rf "releases/$id.tmp"
mkdir "releases/$id.tmp"
for f in .staging/*.yml .staging/*.yaml; do
    [ -e "$f" ] && cp "$f" "releases/$id.tmp/"
done
printf '%s\n' "$tag" >"releases/$id.tmp/TAG"
[ -s "releases/$id.tmp/compose.yaml" ]
mv "releases/$id.tmp" "releases/$id"
state_get() { sed -n "s/^$1=//p" deploy.state 2>/dev/null | tail -n1 || true; }
old="$(state_get IMEMORY_HEALTHY_DEPLOY)"
prev="$(state_get IMEMORY_PREVIOUS_DEPLOY)"
if [ -n "$old" ] && [ "$old" != "$id" ]; then
    prev="$old"
fi
{
    printf 'IMEMORY_HEALTHY_DEPLOY=%s\n' "$id"
    if [ -n "$prev" ]; then printf 'IMEMORY_PREVIOUS_DEPLOY=%s\n' "$prev"; fi
} >deploy.state.new
mv -f deploy.state.new deploy.state
rm -f .deploying .restored-db
rm -rf .staging
# 只保留最近 keep 条记录，以及健康 / 上一个健康的记录
find releases -mindepth 2 -maxdepth 2 -type f -name TAG ! -path '*.tmp/*' -printf '%h\n' | sed 's|.*/||' | sort -r | tail -n +"$((keep + 1))" |
    while read -r r; do
        if [ "$r" != "$id" ] && [ "$r" != "$prev" ]; then rm -rf "releases/$r"; fi
    done
EOF
}

# 读取 .restored-db 标记里的某个键
marker_get() {
    remote_script "$NAS_DIR/.restored-db" "$1" <<'EOF' || die "读取 .restored-db 失败"
set -euo pipefail
[ -f "$1" ] || { echo "标记文件不存在：$1" >&2; exit 1; }
sed -n "s/^$2=//p" "$1" | tail -n1
EOF
}

# restore-db 标记的状态，结果放在全局变量 RESTORE_STATE（不用命令替换，这样里面的 die 能直接终止脚本）：
#   none      没有标记
#   stale     有标记但数据库没切换（找不到原库 OLD_DB），标记是残留，已清掉
#   switched  数据库已切换，恢复还没收尾（旧版本还没成功启动）
check_restored_db() {
    RESTORE_STATE=none
    remote_yes "[ -f $(q "$NAS_DIR/.restored-db") ]" || return 0
    local old user exists
    old="$(marker_get OLD_DB)"
    user="$(remote_env_get DB_USERNAME)"
    exists="$(remote "$NAS_DOCKER exec imemory_postgres psql --username=$(q "${user:-postgres}") --dbname=postgres -tAc \"SELECT count(*) FROM pg_database WHERE datname = '$old'\" </dev/null")" ||
        die "查询数据库是否已切换失败（数据库容器没在运行？可以先 just nas-start 启动它），没有做任何改动"
    if [ "$exists" = 1 ]; then
        RESTORE_STATE=switched
    else
        warn "restore-db 没有完成数据库切换（找不到原库 $old），清除残留的标记"
        remote "rm -f $(q "$NAS_DIR/.restored-db")" || die "清除 .restored-db 失败"
        RESTORE_STATE=stale
    fi
}

# 恢复已切库但还没收尾时，启动任何 worker 之前确保遗留队列已清空：标记里没有 QUEUE_CLEARED=1 就移除
# server / ML / redis 并记下来。已经清过就不再清——那之后 redis 里可能已有恢复后新产生的任务
clear_restored_queue() {
    local cleared
    cleared="$(marker_get QUEUE_CLEARED)"
    [ "$cleared" = 1 ] && return 0
    log "restore-db 已切换数据库，但遗留的任务队列还没确认清空：先移除 server / ML / redis"
    remote "cd $(q "$NAS_DIR") && $NAS_DOCKER compose -p $COMPOSE_PROJECT rm -s -f immich-server immich-machine-learning redis </dev/null && printf 'QUEUE_CLEARED=1\n' >>.restored-db" ||
        die "清空任务队列失败，没有继续部署"
}

# 部署指定 tag（不指定时为 main 上最近一次 CI 构建成功的版本）。第二个参数是部署记录编号（回滚用）。
# restore-db 切库后还没收尾时：不指定 tag 就部署恢复的目标版本；指定了别的版本则拒绝（会再次迁移刚恢复的库）
cmd_deploy() {
    local tag="${1:-}" record="${2:-}" sha id healthy mtag mrec
    require_ssh
    remote_yes "[ -f $(q "$NAS_DIR/.env") ]" || die "$NAS_DIR/.env 不存在，先执行 just nas-init"
    check_restored_db
    if [ "$RESTORE_STATE" = switched ]; then
        mtag="$(marker_get TAG)"
        mrec="$(marker_get RECORD)"
        if [ -z "$tag" ]; then
            tag="$mtag"
            record="$mrec"
            log "数据库已由 restore-db 恢复到 $mtag 的备份，部署这个版本以完成恢复"
        elif [ "$tag" != "$mtag" ]; then
            die "数据库已由 restore-db 恢复到 $mtag 的备份，恢复还没收尾。部署 $tag 会再次迁移刚恢复的数据库。
  先执行 just nas-rollback 完成恢复（启动 $mtag），之后再决定是否升级。"
        elif [ -n "$mrec" ] && [ "$record" != "$mrec" ]; then
            # 同一个 tag 可能有多条部署记录（编排不同）；恢复前校验过的是 mrec 那份，只能用它
            [ -z "$record" ] || log "恢复时选定的是部署记录 $mrec，改用它（而不是 $record）"
            record="$mrec"
        fi
    fi
    if [ -z "$tag" ]; then
        sha="$(latest_built_sha)"
        [ -n "$sha" ] || die "main 上还没有构建成功的镜像，先看 GitHub Actions 的 imemory images"
        git cat-file -e "$sha" 2>/dev/null || git fetch --quiet origin main
        tag="$(tag_for_commit "$sha")"
        log "main 上最近构建成功的提交：${sha:0:8}（$(git log -1 --format=%s "$sha")）"
    fi
    bootstrap_release

    stage_release "$tag" "$record"
    [ "$RESTORE_STATE" != switched ] || clear_restored_queue

    id="$(date +%Y%m%d-%H%M%S)_$tag"
    healthy="$(remote_state_get IMEMORY_HEALTHY_DEPLOY)"
    log "切换到 $tag（部署编号 $id）"
    activate_release "$id"
    if ! remote "cd $(q "$NAS_DIR") && $NAS_DOCKER compose up -d --remove-orphans" || ! wait_healthy; then
        if remote_yes "[ -f $(q "$NAS_DIR/.restored-db") ]"; then
            die "数据库已经恢复到 $tag 的备份，但 $tag 没有正常启动。不要回滚到更新的版本（会再次迁移刚恢复的数据库）。
  查看日志：just nas-logs immich-server
  排查后重试：just nas-rollback（默认就是 restore-db 的目标 ${record:-$tag}）"
        fi
        die "部署 $tag 失败。最后一次健康的部署是 ${healthy:-<无记录>}。
  查看日志：just nas-logs immich-server
  如果新版本已经执行了数据库迁移：just nas-restore-db <迁移前的备份文件>（见 docs/imemory/nas-deploy.md「回滚」）；
  否则直接执行 just nas-rollback 回到 ${healthy:-上一个版本}。"
    fi
    record_release "$id" "$tag"
    log "部署完成：$tag（部署编号 $id）"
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
    # 没有运行：只有当自上次成功构建以来的改动都不触发构建时，才部署上次构建的镜像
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

# NAS 上有效的部署记录编号（目录里有 TAG 文件的才算；旧格式目录与写了一半的 .tmp 不算），每行一个
# 记录目录还不存在时输出为空、正常返回；目录存在但读取失败时返回非零（调用方必须检查）
remote_releases() {
    remote_script "$NAS_DIR/releases" <<'EOF'
set -euo pipefail
[ -d "$1" ] || exit 0
find "$1" -mindepth 2 -maxdepth 2 -type f -name TAG ! -path '*.tmp/*' -printf '%h\n' | sed 's|.*/||' | sort -r
EOF
}

# 把回滚参数解析成部署记录编号（输出到 stdout）：
#   不传：刚做过 restore-db 且应用还没起来（.restored-db 存在）→ 恢复时的目标记录；
#         上次部署没成功（.deploying 存在）→ 最后健康的记录；否则 → 上一个健康的记录
#   部署编号：就是它；镜像 tag：该 tag 最新的一条记录；都没有则输出空
resolve_rollback_record() {
    local arg="${1:-}" record="" r list
    if [ -z "$arg" ]; then
        if remote_yes "[ -f $(q "$NAS_DIR/.restored-db") ]"; then
            record="$(remote "sed -n 's/^RECORD=//p' $(q "$NAS_DIR/.restored-db")")" || die "读取 .restored-db 失败"
            [ -n "$record" ] || die "数据库已恢复到 $(remote "sed -n 's/^TAG=//p' $(q "$NAS_DIR/.restored-db")") 的备份，但没有对应的部署记录；请显式执行 just nas-rollback <该 tag>"
        elif remote_yes "[ -f $(q "$NAS_DIR/.deploying") ]"; then
            record="$(remote_state_get IMEMORY_HEALTHY_DEPLOY)"
        else
            record="$(remote_state_get IMEMORY_PREVIOUS_DEPLOY)"
        fi
        [ -n "$record" ] || die "NAS 上没有可回滚的部署记录，请显式指定 tag（just nas-status 可列出记录）"
    elif remote_yes "[ -f $(q "$NAS_DIR/releases/$arg/TAG") ]"; then
        record="$arg"
    else
        list="$(remote_releases)" || die "读取部署记录失败，没有做任何改动"
        while IFS= read -r r; do
            if [[ "$r" == *"_$arg" ]]; then
                record="$r"
                break
            fi
        done <<<"$list"
    fi
    echo "$record"
}

# 回滚到某条部署记录（或某个 tag）。用记录里保存的编排文件；NAS 上已有的镜像不会重新拉取
cmd_rollback() {
    local arg="${1:-}" record tag
    require_ssh
    check_restored_db
    record="$(resolve_rollback_record "$arg")"
    warn "immich 的数据库迁移只能前进：如果要回滚的新版本带了迁移，用 just nas-restore-db（见 docs/imemory/nas-deploy.md「回滚」）。"
    if [ -n "$record" ]; then
        tag="$(release_tag "$record")"
        log "回滚到部署记录 $record（$tag）"
        cmd_deploy "$tag" "$record"
    else
        warn "NAS 上没有 $arg 的部署记录，使用当前工作区的 nas/compose.yaml"
        cmd_deploy "$arg"
    fi
}

# 跨数据库迁移的回滚：把数据库恢复到迁移前的备份，再启动旧版本。
#   $1 备份文件（UPLOAD_LOCATION/backups 下的文件名，或 NAS 上的绝对路径）
#   $2 目标部署记录或 tag（不传则同 rollback 的默认目标）
# 切换数据库之前的每一步失败都不影响线上（应用照常运行，或被自动重新启动）：
#   准备旧版本（编排 + 镜像）并确认数据库实例不变 → 校验备份 → 恢复到临时库，核验管理员、
#   以及备份里的迁移全部是旧版本认识的 → 停止并移除 server / ML → 备份当前库
#   → 同一个事务里两次改名切换（原库保留）→ .env 指向旧版本、留下 .restored-db 标记、移除 redis 清空任务队列
#   → 用旧版本的编排启动
cmd_restore_db() {
    local backup="${1:-}" arg="${2:-}" record tag ts images running_db
    [ -n "$backup" ] || die "用法：just nas-restore-db <备份文件> [部署记录或 tag]"
    require_ssh
    check_restored_db
    if [ "$RESTORE_STATE" = switched ]; then
        die "上一次 restore-db 已经切换了数据库（恢复到 $(marker_get TAG)），但还没收尾。
  先执行 just nas-rollback 完成它；确认之后如果还需要恢复别的备份，再执行 restore-db。"
    fi
    record="$(resolve_rollback_record "$arg")"
    if [ -n "$record" ]; then
        tag="$(release_tag "$record")"
    else
        [ -n "$arg" ] || die "需要指定要回到的 tag"
        tag="$arg"
        warn "NAS 上没有 $arg 的部署记录，使用当前工作区的 nas/compose.yaml"
    fi
    log "目标版本：$tag${record:+（部署记录 $record）}"
    stage_release "$tag" "$record"
    # 恢复是对当前的 imemory_postgres 做的；目标编排的数据库镜像必须与它相同，否则旧版本启动后用的不是这个库
    images="$(remote "cd $(q "$NAS_DIR/.staging") && $NAS_DOCKER compose -p $COMPOSE_PROJECT config --images")" || die "读取目标编排失败"
    running_db="$(remote "$NAS_DOCKER inspect -f '{{.Config.Image}}' imemory_postgres")" || die "读取当前数据库容器失败"
    grep -qxF "$running_db" <<<"$images" || die "目标版本的数据库镜像与当前运行的不同（$running_db），restore-db 不处理这种情况，线上没有任何改动"
    local running_dir target_dir dirs
    dirs="$(remote_script "$NAS_DIR" "$NAS_DOCKER" "$COMPOSE_PROJECT" <<'EOF'
set -euo pipefail
command -v jq >/dev/null || { echo "NAS 上没有 jq，无法比较数据库挂载" >&2; exit 1; }
$2 inspect imemory_postgres </dev/null | jq -r '.[0].Mounts[] | select(.Destination == "/var/lib/postgresql/data") | .Source'
cd "$1/.staging"
$2 compose -p "$3" config --format json </dev/null | jq -r '.services.database.volumes[] | select(.target == "/var/lib/postgresql/data") | .source'
EOF
)" || die "读取数据库挂载失败，线上没有任何改动"
    running_dir="$(sed -n 1p <<<"$dirs")"
    target_dir="$(sed -n 2p <<<"$dirs")"
    if [ -z "$running_dir" ] || [ "$running_dir" != "$target_dir" ]; then
        die "当前数据库挂载的是 ${running_dir:-<无>}，目标编排会挂载 ${target_dir:-<无>}，两者不同（改过 DB_DATA_LOCATION 还没重建容器？）。restore-db 不处理这种情况，线上没有任何改动"
    fi
    ts="$(date +%Y%m%d%H%M%S)"
    remote_script "$NAS_DIR" "$backup" "$ts" "$NAS_DOCKER" "$COMPOSE_PROJECT" "$SERVER_IMAGE:$tag" "$record" "$tag" <<'EOF' || die "数据库恢复没有完成（见上面的输出）。"
set -euo pipefail
cd "$1"
backup="$2"; ts="$3"; dk="$4"; project="$5"; image="$6"; record="$7"; tag="$8"
get() { sed -n "s/^$1=//p" .env | tail -n1; }
db="$(get DB_DATABASE_NAME)"; user="$(get DB_USERNAME)"; upload="$(get UPLOAD_LOCATION)"
db="${db:-immich}"; user="${user:-postgres}"
# 注意：这段脚本本身是经 stdin（bash -s）传给 NAS 的。只有明确从管道喂数据的命令才能用 docker exec -i，
# 其他 docker 命令一律把 stdin 接到 /dev/null，否则会吞掉脚本的剩余部分
pg() { $dk exec imemory_postgres psql --username="$user" --set ON_ERROR_STOP=1 "$@" </dev/null; }
pg_in() { $dk exec -i imemory_postgres psql --username="$user" --set ON_ERROR_STOP=1 "$@"; }

case "$backup" in /*) ;; *) backup="$upload/backups/$backup" ;; esac
[ -r "$backup" ] || { echo "备份文件不存在或不可读：$backup（线上没有任何改动）" >&2; exit 1; }
gzip -t "$backup" || { echo "备份文件损坏：$backup（线上没有任何改动）" >&2; exit 1; }
echo "备份文件：$backup"

# 1. 应用照常运行时，先把备份恢复到临时库并核验
known="$($dk run --rm --entrypoint sh "$image" -c 'ls /usr/src/app/server/dist/schema/migrations' </dev/null | sed -n 's/\.js$//p')"
[ -n "$known" ] || { echo "读不到 $image 的迁移列表（线上没有任何改动）" >&2; exit 1; }
new="${db}_restore_$ts"
pg --dbname=postgres -c "CREATE DATABASE \"$new\";"
gunzip --stdout "$backup" |
    sed "s/SELECT pg_catalog.set_config('search_path', '', false);/SELECT pg_catalog.set_config('search_path', 'public, pg_catalog', true);/g" |
    pg_in --dbname="$new" --single-transaction >/dev/null
admins="$(pg --dbname="$new" -tAc 'SELECT count(*) FROM "user" WHERE "isAdmin"')"
assets="$(pg --dbname="$new" -tAc 'SELECT count(*) FROM asset')"
applied="$(pg --dbname="$new" -tAc 'SELECT name FROM kysely_migrations ORDER BY name')"
unknown="$(grep -vxF -f <(printf '%s\n' "$known") <<<"$applied" || true)"
echo "恢复出的库：管理员 $admins 个，资源 $assets 个，迁移 $(grep -c . <<<"$applied") 条"
if [ "$admins" -lt 1 ] || [ -n "$unknown" ]; then
    [ "$admins" -ge 1 ] || echo "恢复出的库没有管理员。" >&2
    [ -z "$unknown" ] || echo "备份里有 $tag 不认识的迁移（备份比目标版本新，选错备份了？）：
$unknown" >&2
    echo "放弃切换，线上没有任何改动；临时库 $new 保留以便排查，不需要时删掉它" >&2
    exit 1
fi

# 2. 停止并移除 server / ML（不只是 stop：避免重启策略把新版拉起来）。从这里到切换完成之前失败，
#    自动用原来的编排和 .env 重新启动原来的服务
switched=0
marker_written=0
restart_original() {
    if [ "$switched" = 0 ]; then
        [ "$marker_written" = 0 ] || rm -f .restored-db
        echo "恢复中止，重新启动原来的服务（数据库未切换；临时库 $new 不再需要，可以删掉）" >&2
        $dk compose -p "$project" up -d </dev/null || true
    fi
}
trap restart_original EXIT
$dk compose -p "$project" rm -s -f immich-server immich-machine-learning </dev/null

# 3. 备份当前库：整条管道成功、压缩包校验通过才落盘
snap="$upload/backups/before-restore-$ts.sql.gz"
$dk exec imemory_postgres pg_dump --clean --if-exists --dbname="$db" --username="$user" </dev/null | gzip >"$snap.tmp"
gzip -t "$snap.tmp"
mv "$snap.tmp" "$snap"
echo "当前库已备份到：$snap"

# 4. 先写标记再切换：标记里的 OLD_DB 是否存在于 pg_database，就是事务有没有提交的证据。
#    之后无论哪一步失败（包括 SSH 断开），下一次部署都会据此补做清队列，提示和默认回滚也都指向这个版本。
#    同一个事务里完成两次改名：要么都成功，要么正式库名仍属于原库
old="${db}_before_restore_$ts"
printf 'RECORD=%s\nTAG=%s\nBACKUP=%s\nOLD_DB=%s\n' "$record" "$tag" "$backup" "$old" >.restored-db
marker_written=1
echo "切换：$db → $old，$new → $db"
pg --dbname=postgres -c "SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE datname IN ('$db', '$new') AND pid <> pg_backend_pid();" >/dev/null
pg --dbname=postgres -c "ALTER DATABASE \"$db\" RENAME TO \"$old\"; ALTER DATABASE \"$new\" RENAME TO \"$db\";"
switched=1

# 5. .env 指向旧版本；移除 redis，清空恢复点之后的遗留任务（redis 没有持久化）。
#    这一步失败也没关系：下一次部署检测到标记会先补做
cp .staging/.env .env.new
chmod 600 .env.new
mv -f .env.new .env
$dk compose -p "$project" rm -s -f redis </dev/null
printf 'QUEUE_CLEARED=1\n' >>.restored-db
echo "已切换。原数据库保留为 $old"
EOF
    cmd_deploy "$tag" "$record"
    log "恢复完成。确认旧版本工作正常后，可以删除保留的原数据库（见 docs/imemory/nas-deploy.md「回滚」）"
}

cmd_status() {
    remote "grep -E '^IMEMORY_TAG=' $(q "$NAS_DIR/.env"); cat $(q "$NAS_DIR/deploy.state") 2>/dev/null; true"
    if remote_yes "[ -f $(q "$NAS_DIR/.restored-db") ]"; then
        warn "数据库已由 restore-db 恢复，应用尚未成功启动：
$(remote "cat $(q "$NAS_DIR/.restored-db")")"
    fi
    if remote_yes "[ -f $(q "$NAS_DIR/.deploying") ]"; then
        warn "上一次部署没有通过健康检查：$(remote "cat $(q "$NAS_DIR/.deploying")")"
    fi
    local list
    list="$(remote_releases)" || die "读取部署记录失败"
    echo "部署记录："
    local r
    while IFS= read -r r; do
        [ -n "$r" ] && printf '  %s
' "$r"
    done <<<"$list"
    remote "cd $(q "$NAS_DIR") && $NAS_DOCKER compose ps"
}

cmd_logs() {
    local service="${1:-}"
    ssh -t "${SSH_OPTS[@]}" "$NAS_HOST" "cd $(q "$NAS_DIR") && $NAS_DOCKER compose logs -f --tail 200 $service"
}

cmd_images() {
    remote "$NAS_DOCKER images --format 'table {{.Repository}}\t{{.Tag}}\t{{.CreatedSince}}\t{{.Size}}' | grep -E '^(REPOSITORY|$IMEMORY_REGISTRY/imemory-)'"
}

# 只保留最近 KEEP_IMAGES 个 tag，以及当前在用、各部署记录用到的 tag。只动 imemory 自己的镜像
cmd_prune() {
    remote_script "$NAS_DIR" "$NAS_DOCKER" "$KEEP_IMAGES" "$SERVER_IMAGE" "$ML_IMAGE" <<'EOF'
set -euo pipefail
dir="$1"; dk="$2"; keep="$3"; shift 3
used=" $(sed -n 's/^IMEMORY_TAG=//p' "$dir/.env" | tail -n1) $(cat "$dir"/releases/*/TAG 2>/dev/null | tr '\n' ' ') "
for repo in "$@"; do
    n=0
    $dk images --format '{{.Tag}}' "$repo" | grep -v -e '^main$' -e '^<none>$' | while read -r t; do
        n=$((n + 1))
        if [ "$n" -le "$keep" ] || [[ "$used" == *" $t "* ]]; then continue; fi
        echo "删除 $repo:$t"
        $dk rmi "$repo:$t" >/dev/null
    done
done
EOF
    cmd_images
}

cmd_down() {
    # 用 stop 而不是 down：down 会移除容器，redis 没有持久化，待处理的任务（缩略图、识别等）会随之丢失
    remote "cd $(q "$NAS_DIR") && $NAS_DOCKER compose stop"
}

# 重新启动 nas-down 停掉的容器（还是原来的版本，不会去部署别的版本）。
# restore-db 还没收尾时不在这里启动：要先按恢复记录收尾，避免启动错误的版本
cmd_start() {
    require_ssh
    if remote_yes "[ -f $(q "$NAS_DIR/.restored-db") ]"; then
        # 只启动数据库：收尾（nas-rollback）要先查数据库确认切库状态，应用和队列由它按顺序启动
        remote "cd $(q "$NAS_DIR") && $NAS_DOCKER compose start database" || die "启动数据库失败"
        die "数据库恢复还没收尾（存在 .restored-db），只启动了数据库。执行 just nas-rollback 按恢复记录完成它。"
    fi
    remote "cd $(q "$NAS_DIR") && $NAS_DOCKER compose start" || die "启动失败，用 just nas-status 查看"
    wait_healthy || die "启动后没有全部变为健康，用 just nas-logs immich-server 查看"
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
  rollback [记录|tag] 回滚（默认：上次部署失败则回到最后健康的记录，否则回到上一个健康记录）
  restore-db <备份> [记录|tag]  跨数据库迁移的回滚：恢复数据库备份并启动旧版本
  status              当前 tag、回滚记录与容器状态
  logs [service]      跟踪日志
  images              列出 NAS 上的 imemory 镜像
  prune               清理旧的 imemory 镜像
  down                停止 NAS 上的服务（compose stop，保留容器与待处理任务）
  start               重新启动 down 停掉的服务（原版本）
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
    rollback) cmd_rollback "${1:-}" ;;
    restore-db) cmd_restore_db "${1:-}" "${2:-}" ;;
    status) cmd_status ;;
    logs) cmd_logs "$@" ;;
    images) cmd_images ;;
    prune) cmd_prune ;;
    down) cmd_down ;;
    start) cmd_start ;;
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
