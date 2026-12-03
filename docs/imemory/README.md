# imemory 文档

imemory 是 [immich](https://github.com/immich-app/immich) 的个人定制分支。这里是本分支自己的文档；
immich 本身的用户 / 开发文档在 `docs/docs/`（即 https://docs.immich.app ）。

| 文档                               | 内容                                                            |
| ---------------------------------- | --------------------------------------------------------------- |
| [workflow.md](workflow.md)         | 开发 → 测试 → 发布的完整流程、架构速览、上游 CI、同步上游       |
| [android.md](android.md)           | 自建安卓 APK：构建、签名、安装与已知限制                        |
| [nas-deploy.md](nas-deploy.md)     | 部署到 UGREEN NAS：一次性准备、发布、回滚、备份、硬件加速、排错 |
| [../../AGENTS.md](../../AGENTS.md) | 开发准则（给人和 AI Agent 看的）                                |

## 基线

| 项       | 值                                                                   |
| -------- | -------------------------------------------------------------------- |
| 上游基线 | `v3.4.2`（2026-11-18）                                               |
| 分支策略 | `main` 基于上游正式 tag，升级时合并新的正式 tag（见 workflow.md §8） |

升级上游后更新这张表。

## 定制清单

**所有对上游文件的改动都登记在这里**，合并上游遇到冲突时逐项对照，确认自己的改动没有丢。
imemory 新增的文件（不会和上游冲突）单独列在后面。

### 修改的上游文件

| 文件                                                | 改动                                                                                                                | 原因                                                                                                                    | 合并上游时                                                     |
| --------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------- |
| `server/src/dtos/config.dto.ts`                     | `machineLearning.clip.modelName` 默认值 `ViT-B-32__openai` → `XLM-Roberta-Large-ViT-H-14__frozen_laion5b_s13b_b90k` | 默认模型只适合英文；该模型在上游的评测里中文 / 日文召回率都是第一梯队，英文也不差，且不依赖界面语言设置（可中日英混搜） | 保留我们的默认值；若上游重构了配置结构，在新位置重新设置       |
| `server/src/services/system-config.service.spec.ts` | 默认配置快照里的 CLIP 模型名                                                                                        | 跟随默认值                                                                                                              | 同上                                                           |
| `server/src/services/smart-info.service.spec.ts`    | 依赖默认模型的断言（模型名、向量维度 512 → 1024）                                                                   | 跟随默认值                                                                                                              | 同上                                                           |
| `docs/docs/install/config-file.md`                  | 配置示例里的 CLIP 模型名                                                                                            | 跟随默认值                                                                                                              | 同上                                                           |
| `README.md`                                         | 顶部加 imemory 简介与中文版链接                                                                                     | —                                                                                                                       | 保留顶部这段，其余用上游版本                                   |
| `mobile/android/app/build.gradle`                   | `defaultConfig` 里 `applicationId` 改为 `com.jhwen.imemory`、`app_name` 改为 `iMemory`；`namespace` 与签名配置不动  | 自建 APK 要和官方 Immich App 共存，显示名也要能区分（见 [android.md](android.md)）                                      | 保留这两处取值；上游若重排 `defaultConfig`，在新位置设成同样的值 |
| `.github/workflows/test.yml`                        | `Lint Web` 的 runner 从 `mich` 改为 `ubuntu-latest`；删除 `e2e-tests-ml` job 及 `success-check-e2e` 对它的依赖      | 上游自托管 runner / GPU 服务器在本仓库不存在，会一直排队                                                                | 保留我们的改动；上游若新增指定自托管 runner 的 job 也照此处理  |
| `.github/workflows/static_analysis.yml`             | `mise //mobile:analyze --full` 改为 `mise //mobile:analyze:dart`                                                    | 去掉需要付费授权的 DCM，只用 Dart 官方分析器                                                                            | 保留我们的改动                                                 |
| `.github/workflows/` 下 23 个上游工作流             | 删除（列表见 workflow.md §7）                                                                                       | 只对 immich 官方仓库有意义，在本仓库失败或排队                                                                          | `just upstream-merge` 自动保持删除；上游新增的工作流需自行判断 |

### 新增的文件

| 文件                                   | 作用                                                                                                                                                           |
| -------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `AGENTS.md`、`CLAUDE.md`               | 开发准则（`CLAUDE.md` 只引用 `AGENTS.md`）。上游 `main` 之后也加了 `AGENTS.md`，合并到含该文件的版本时会冲突：保留我们的版本，把上游新增的有用内容翻译合并进来 |
| `README.zh-CN.md`                      | 中文版 README                                                                                                                                                  |
| `justfile`                             | 常用指令                                                                                                                                                       |
| `.github/workflows/imemory-images.yml` | 构建 NAS 用的镜像并推到 GHCR（上游不会有同名文件，不会冲突）                                                                                                   |
| `.github/workflows/imemory-android.yml` | 手动触发、在 `ubuntu-latest` 上构建自建安卓 APK（artifact，可选挂 Release）。详见 [android.md](android.md)                                                     |
| `nas/`                                 | NAS 编排文件、部署脚本、配置模板                                                                                                                               |
| `.claude/skills/codex-review-loop/`    | Codex 循环外审的项目级 skill（从个人 skill 复制，末尾加了本项目的审查要点）                                                                                    |
| `docs/imemory/`                        | 本分支文档                                                                                                                                                     |

### 仓库设置（不在文件里）

- 本地 `git config core.autocrlf false`、`core.longpaths true`（Windows）。
- `upstream` 远程的 push 地址设为 `DISABLED`。

## 机器学习模型选择

| 功能             | 默认模型                                                             | 说明                                                                                                                |
| ---------------- | -------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------- |
| 智能搜索（CLIP） | `XLM-Roberta-Large-ViT-H-14__frozen_laion5b_s13b_b90k`（本分支修改） | 多语言，中文召回 75.2%、日文 84.0%、英文 82.4%（上游 `docs/docs/features/searching.md` 的评测），约 4 GB 内存       |
| 人脸识别         | `buffalo_l`（未改）                                                  | 与语言无关                                                                                                          |
| OCR              | `PP-OCRv5_mobile`（未改）                                            | 本身就支持中文、日文、英文；想要更高精度可在设置里换成 `PP-OCRv6_small` / `PP-OCRv6_medium`（同样支持中日英，更慢） |

备选（都可在「管理 → 设置 → 机器学习」里切换，切换 CLIP 后需对智能搜索点「全部」重建）：

- `nllb-clip-base-siglip__v1`：中日效果接近、速度更快，但**按界面语言解释搜索词**，不适合混合语言搜索。
- `XLM-Roberta-Base-ViT-B-32__laion5b_s13b_b90k`：轻量，适合内存紧张的 NAS，效果明显差一些。
