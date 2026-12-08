# imemory 常用指令。`just` 或 `just --list` 查看全部。
#
# Windows 上统一用 Git Bash 执行（PowerShell 里的 `bash` 指向 WSL，docker / ssh 配置都不同），
# 所以每条 recipe 只写一份 bash 版本，不再分 [unix] / [windows]。
# Git 装在别的位置时改这一行。

set windows-shell := ["C:/Program Files/Git/bin/bash.exe", "-cu"]
set shell := ["bash", "-cu"]

# 列出全部指令
default:
    @just --list --unsorted

# ---------------------------------------------------------------------------
# 环境准备
# ---------------------------------------------------------------------------
# 上游所有构建 / lint / 测试 / 代码生成任务都经 mise 执行（mise.toml），这里只是给常用的起短名。
# mise 安装：Windows `winget install jdx.mise`；macOS `brew install mise`。

alias setup := dev-setup

# 首次准备：信任并安装 mise 管理的工具链（node / pnpm / java 等），装 JS 依赖，

# 并构建 server / web 测试依赖的工作区包（@immich/sdk、@immich/plugin-sdk 等）
dev-setup:
    mise trust
    mise install
    mise exec -- pnpm install
    mise //:plugins

alias refresh := dev-refresh

# 切换分支或同步上游之后跑一次：重装依赖并重新生成 OpenAPI 客户端
dev-refresh:
    mise exec -- pnpm install
    mise //:plugins
    mise //:open-api

# ---------------------------------------------------------------------------
# 本地开发（docker/docker-compose.dev.yml，热重载）
# ---------------------------------------------------------------------------
# 需要先 `cp docker/example.env docker/.env` 并设置 UPLOAD_LOCATION。
# Web 在 http://localhost:3000，server API 在 :2283，postgres 暴露 5432。

alias dev := dev-up

# 启动完整开发栈（server + web + ML + redis + postgres），前台运行，Ctrl+C 退出并清理
dev-up:
    mise dev

alias devb := dev-rebuild

# 依赖或 Dockerfile 变了之后，重建开发镜像并启动
dev-rebuild:
    mise dev-update

alias devdown := dev-down

# 停止开发栈
dev-down:
    mise dev-down

alias wremote := web-remote

# 只跑 web，连到一个已有的后端（例如 NAS 上的实例）：just web-remote http://192.168.1.20:2283
web-remote url:
    IMMICH_SERVER_URL={{ url }} mise //web:start

# ---------------------------------------------------------------------------
# server（NestJS）
# ---------------------------------------------------------------------------

alias sinstall := server-install

# 安装 server 依赖
server-install:
    mise //server:install

alias stest := server-test

# 单元测试；可带 vitest 参数只跑部分：just stest src/services/smart-info.service.spec.ts
server-test *args:
    mise //server:test --run {{ args }}

alias stestm := server-test-medium

# medium 测试（需要 docker，会起真实 postgres）
server-test-medium *args:
    mise //server:test-medium --run {{ args }}

alias slint := server-lint

# lint + 格式 + 类型检查，提交前必跑
server-lint:
    mise //server:lint
    mise //server:format
    mise //server:check

alias sfix := server-fix

# 自动修复 lint 与格式
server-fix:
    mise //server:lint-fix
    mise //server:format-fix

alias mig := migration

# 根据实体变更生成数据库迁移：just migration AddFooColumn（开发栈的 postgres 需在运行）
migration name:
    mise //server:migrations generate {{ name }}

alias sql := server-sql

# 改了 repository 里的查询后，重新生成 server/src/queries/*.sql（需要开发栈的 postgres）
server-sql:
    mise //server:build
    mise //:sql

# ---------------------------------------------------------------------------
# web（SvelteKit）
# ---------------------------------------------------------------------------

alias winstall := web-install

# 安装 web 依赖
web-install:
    mise //web:install

alias wtest := web-test

# web 单元测试（vitest），可带参数只跑部分
web-test *args:
    mise //web:test --run {{ args }}

alias wlint := web-lint

# lint + 格式 + svelte/类型检查，提交前必跑
web-lint:
    mise //web:lint
    mise //web:format
    mise //web:check

alias wfix := web-fix

# 自动修复 lint 与格式
web-fix:
    mise //web:lint-fix
    mise //web:format-fix

# ---------------------------------------------------------------------------
# machine-learning（FastAPI + ONNX，Python/uv）
# ---------------------------------------------------------------------------

alias mlinstall := ml-install

# 用 uv 安装 ML 依赖（含 CPU 版 onnxruntime，与 CI 一致；测试收集阶段就需要它）
ml-install:
    mise //machine-learning:install --extra cpu

alias mltest := ml-test

# ML 单元测试（pytest）
ml-test:
    mise //machine-learning:test

alias mllint := ml-lint

# ruff lint + format + mypy
ml-lint:
    mise //machine-learning:lint
    mise //machine-learning:format
    mise //machine-learning:check

# ---------------------------------------------------------------------------
# mobile（Flutter）
# ---------------------------------------------------------------------------

alias mlint := mobile-lint

# Dart 官方分析器 + 格式检查（与 CI 的 Static Code Analysis 一致，不使用 DCM）
mobile-lint:
    mise //mobile:analyze:dart
    mise //mobile:format

alias apk := android-apk

# 触发 GitHub Actions 在 ubuntu-latest 上构建安卓 APK，等它结束并把产物下载到 mobile/build/imemory-apk/
# 用法：just apk [分支]（默认 main），签名与安装说明见 docs/imemory/android.md
android-apk ref="main":
    @set -eu; \
    ref={{ quote(ref) }}; \
    out="$(gh workflow run imemory-android.yml -R JH-Wen/imemory --ref "$ref")"; \
    run_id="$(printf '%s\n' "$out" | sed -n 's|.*/actions/runs/\([0-9][0-9]*\).*|\1|p' | head -n1)"; \
    [ -n "$run_id" ] || { echo "已经触发构建，但 gh 没返回 run id（gh 版本太旧？）：https://github.com/JH-Wen/imemory/actions" >&2; exit 1; }; \
    echo "运行：https://github.com/JH-Wen/imemory/actions/runs/$run_id"; \
    gh run watch "$run_id" -R JH-Wen/imemory --exit-status; \
    rm -rf mobile/build/imemory-apk; \
    gh run download "$run_id" -R JH-Wen/imemory -n imemory-android-apk -D mobile/build/imemory-apk; \
    ls -lh mobile/build/imemory-apk

# ---------------------------------------------------------------------------
# MCP server（packages/mcp，给 Claude Code / Hermes 等 agent 管理照片用，见 docs/imemory/mcp.md）
# ---------------------------------------------------------------------------

# 打包成单文件 packages/mcp/dist/imemory-mcp.mjs（先构建它依赖的 @immich/sdk）
mcp-build:
    pnpm --filter @immich/sdk build
    pnpm --filter @imemory/mcp build

# MCP 单元测试，可带 vitest 参数只跑部分：just mcp-test src/import
mcp-test *args:
    pnpm --filter @imemory/mcp test --run {{ args }}

# MCP 的 eslint + prettier + 类型检查
mcp-lint:
    pnpm --filter @imemory/mcp lint
    pnpm --filter @imemory/mcp format
    pnpm --filter @imemory/mcp check

# ---------------------------------------------------------------------------
# 跨模块
# ---------------------------------------------------------------------------

alias oapi := open-api

# 改了 server 的 controller / DTO 后必跑：重建 OpenAPI spec、TS SDK 与 Dart 客户端
open-api:
    mise //:open-api

alias i18n := i18n-fix

# 往 i18n/en.json 加了 key 后跑：按 key 排序（只改 en.json，其他语言来自 Weblate）
i18n-fix:
    mise //:i18n:format-fix

# 全部 lint
lint:
    just server-lint
    just web-lint
    just ml-lint

# 全部单元测试
test:
    just server-test
    just web-test
    just ml-test

alias e2eup := e2e-up

# e2e：先 `just e2e-up` 起测试环境（另开一个终端），再 `just e2e-test`
e2e-up:
    mise e2e

alias e2etest := e2e-test

# 运行 e2e API 测试
e2e-test:
    mise //e2e:test

# ---------------------------------------------------------------------------
# 发布到 NAS（逻辑都在 nas/scripts/nas.sh，配置在 nas/nas.env）
# ---------------------------------------------------------------------------
# 流程：git push → GitHub Actions 构建镜像推到 GHCR → just nas-release（等 CI 完成后让 NAS 拉取并启动）
# 首次：just nas-check → just nas-init → just nas-deploy。详见 docs/imemory/nas-deploy.md

alias nconf := nas-config

# 打印生效的部署配置与当前提交对应的镜像 tag
nas-config:
    @bash nas/scripts/nas.sh config

alias ncheck := nas-check

# 检查 SSH 免密登录、NAS 上的 docker / compose、CPU 架构
nas-check:
    @bash nas/scripts/nas.sh check

alias ninit := nas-init

# 首次部署：在 NAS 上建部署目录并生成 .env（随机数据库密码）
nas-init:
    @bash nas/scripts/nas.sh init

alias nrel := nas-release

# 推送之后执行：等 CI 构建完当前提交的镜像，再让 NAS 拉取并启动
nas-release:
    @bash nas/scripts/nas.sh release

alias ndeploy := nas-deploy

# 让 NAS 拉取并启动指定 tag（不传则为 main 上最近一次 CI 构建成功的版本）
nas-deploy tag="":
    @bash nas/scripts/nas.sh deploy {{ tag }}

alias nrb := nas-rollback

# 回滚：上次部署失败则回到最后健康的部署，否则回到上一个健康部署；也可指定部署记录或 tag
nas-rollback tag="":
    @bash nas/scripts/nas.sh rollback {{ tag }}

alias nrestore := nas-restore-db

# 用法：just nas-restore-db immich-db-backup-<时间>-v<版本>-pg<版本>.sql.gz [部署记录或 tag]

# 跨数据库迁移的回滚：恢复迁移前的数据库备份并启动旧版本（不传目标则同 nas-rollback 的默认目标）
nas-restore-db backup target="":
    @bash nas/scripts/nas.sh restore-db {{ quote(backup) }} {{ quote(target) }}

alias nps := nas-status

# 当前 tag、回滚记录与容器状态
nas-status:
    @bash nas/scripts/nas.sh status

alias nlogs := nas-logs

# 跟踪日志：just nas-logs immich-server（不带参数则全部服务）
nas-logs service="":
    @bash nas/scripts/nas.sh logs {{ service }}

alias nimages := nas-images

# 列出 NAS 上的 imemory 镜像
nas-images:
    @bash nas/scripts/nas.sh images

alias nprune := nas-prune

# 清理 NAS 上的旧镜像（保留最近 KEEP_IMAGES 个与当前 / 上一个 tag）
nas-prune:
    @bash nas/scripts/nas.sh prune

alias ndown := nas-down

# 停止 NAS 上的服务（compose stop：保留容器、数据和待处理任务；再启动用 just nas-start）
nas-down:
    @bash nas/scripts/nas.sh down

alias nstart := nas-start

# 重新启动 nas-down 停掉的服务（还是原来的版本；数据库恢复没收尾时会拒绝并提示）
nas-start:
    @bash nas/scripts/nas.sh start

alias ci := ci-status

# 查看 GitHub Actions 上最近的镜像构建
ci-status:
    gh run list -R JH-Wen/imemory -w imemory-images.yml -L 5

alias lbuild := local-build

# 本地构建与 CI 同名的镜像（all / server / ml），用于推送前自测
local-build target="all":
    @bash nas/scripts/nas.sh build {{ target }}

alias lup := local-up

# 在本机用同一份 nas/compose.yaml 跑本地构建的镜像（http://localhost:2283）
local-up:
    @bash nas/scripts/nas.sh local-up

alias ldown := local-down

# 停止本机自测实例；加 -v 连数据一起删：just local-down -v
local-down *args:
    @bash nas/scripts/nas.sh local-down {{ args }}

# ---------------------------------------------------------------------------
# 与上游 immich 同步
# ---------------------------------------------------------------------------
# main 基于上游的正式发布 tag（不是上游 main），升级时合并新的发布 tag。详见 docs/imemory/workflow.md

alias up-check := upstream-check

# 拉取上游，并显示当前基线与上游最新正式版
upstream-check:
    git fetch upstream --tags --prune --quiet
    @echo "当前基线：$(git describe --tags --abbrev=0 --match 'v[0-9]*' --exclude '*-rc*' HEAD)"
    @echo "上游最新：$(git tag --list 'v[0-9]*' --sort=-v:refname | grep -v -- '-rc' | head -n1)"

alias up-merge := upstream-merge

# 本分支删掉了用不着的上游工作流；上游改了这些文件时会出现「我方删除」冲突，这里自动保持删除，
# 上游新增的工作流会被列出来，需要自己判断要不要留（不要就 git rm 后提交）。

# 合并上游的某个发布 tag 到当前分支：just upstream-merge v3.5.0
upstream-merge tag:
    @[[ "{{ tag }}" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "只能合并上游的正式发布 tag（vX.Y.Z），收到：{{ tag }}" >&2; exit 1; }
    @test -z "$(git status --porcelain)" || { echo "工作区不干净，先提交或 stash" >&2; exit 1; }
    @# 直接从 upstream 取这个 tag 到独立的引用下，确保合并的是上游真实发布的提交，而不是本地同名 tag
    git fetch --no-tags upstream "+refs/tags/{{ tag }}:refs/imemory/upstream/{{ tag }}"
    @git merge --no-ff --no-edit -m "chore: merge upstream {{ tag }}" "refs/imemory/upstream/{{ tag }}" || [ -f "$(git rev-parse --git-dir)/MERGE_HEAD" ] || { echo "合并失败（不是冲突），见上面的 git 输出" >&2; exit 1; }
    @for f in $(git status --porcelain | awk '$1 == "DU" && $2 ~ /^\.github\/workflows\// {print $2}'); do echo "上游改了已删除的工作流 $f，保持删除"; git rm -q "$f"; done
    @if [ -n "$(git diff --name-only --diff-filter=U)" ]; then echo "还有冲突需要手动解决（对照 docs/imemory/README.md 的定制清单），解决后 git commit：" >&2; git diff --name-only --diff-filter=U >&2; exit 1; fi
    @if [ -f "$(git rev-parse --git-dir)/MERGE_HEAD" ]; then git commit --no-edit -q; fi
    @git merge-base --is-ancestor "refs/imemory/upstream/{{ tag }}" HEAD || { echo "合并没有完成：{{ tag }} 还不是 HEAD 的祖先" >&2; exit 1; }
    @git diff --name-only --diff-filter=A ORIG_HEAD HEAD -- .github/workflows | sed 's/^/注意：上游新增了工作流 /'
    @git log --oneline -1
