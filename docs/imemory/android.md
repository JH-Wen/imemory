# 安卓 APK：构建、签名与安装

imemory 自己构建安卓 App，不再只依赖官方 Immich App。工作流在
[`.github/workflows/imemory-android.yml`](../../.github/workflows/imemory-android.yml)，在 GitHub 托管的
`ubuntu-latest` 上从源码编译 Flutter App（含 `native/` 的 Rust 核心），手动触发，产物是可直接安装的 release APK。

上游的 `build-mobile.yml` 仍然保留但**在 GitHub 上禁用**：它要求自托管 runner `mich` 和 immich 官方的签名密钥，
本仓库两者都没有。这份工作流是独立的新文件，不改上游文件，合并上游时不会冲突。

## 应用身份

| 项                | 值                                    | 说明                                                                                       |
| ----------------- | ------------------------------------- | ------------------------------------------------------------------------------------------ |
| applicationId     | `com.jhwen.imemory`                   | 与官方 App 的 `app.alextran.immich` 不同，两个 App 可以同时安装                            |
| 显示名            | `iMemory`                             |                                                                                            |
| namespace         | `app.alextran.immich`（未改）         | Kotlin 源码包名、`R` / `BuildConfig`、桌面小组件的 receiver 全名都依赖它，改它会牵连一大片 |
| versionName / Code | 跟随 `mobile/pubspec.yaml` 的 version | APK 文件名里还会带上构建提交的 8 位 sha                                                    |

## 怎么构建

```bash
just apk            # 触发 main 上的 imemory android，等它结束并把 APK 下载到 mobile/build/imemory-apk/
just apk <分支>     # 构建某个分支（工作流文件本身要已经在这个分支上）
```

`just apk` 用 `gh workflow run` 返回的 run URL 定位本次运行（gh 2.8x 起会打印），拿不到时会提示去网页看。

也可以去 GitHub 网页 Actions → `imemory android` → Run workflow，或：

```bash
gh workflow run imemory-android.yml -R JH-Wen/imemory --ref <分支>
```

工作流有两个可选输入：

- `ref`：要构建的分支 / tag，留空就用触发时选择的分支。
- `release_tag`：填了就把 APK 挂到这个 GitHub Release（不存在则在本次构建的提交上创建）。

一次构建通常需要 15–30 分钟，冷缓存（第一次或 Rust 依赖变动后）更久。构建结束的 job summary 会写明用的是
正式签名还是 debug 回退，以及 APK 文件名。

产物同时以 artifact `imemory-android-apk` 保留 30 天（仓库 Settings → Actions → Artifacts，或 `just apk` 自动下载）。

## 安装

```bash
adb install -r mobile/build/imemory-apk/imemory-<版本>-<sha>.apk
```

或者把 APK 传到手机上直接点开安装（需要在系统里允许安装未知来源应用）。

## 签名

工作流在**四个 secret 同时存在**时用正式签名，否则回退到 debug 签名：

- `ANDROID_KEYSTORE_BASE64`：keystore 文件的 base64（工作流解码成 `mobile/android/key.jks`，该路径已被 gitignore）
- `ANDROID_KEYSTORE_PASSWORD`：store password
- `ANDROID_KEY_ALIAS`：key alias
- `ANDROID_KEY_PASSWORD`：key password

签名材料已经在本机生成好，放在仓库外的 `~/.keys/imemory-android/`（keystore、密码、base64 和指纹都在那里，
目录里的 `README.md` 有清单）。**不要把它提交进仓库**，也不要贴到任何地方；请连同这个目录一起备份。

只需要执行这一条命令把四项写成仓库 secret（用自己登录了 `gh` 的账号）：

```bash
bash ~/.keys/imemory-android/set-secrets.sh
```

等价的手动命令（在 `~/.keys/imemory-android/` 里执行）：

```bash
gh secret set ANDROID_KEYSTORE_BASE64 -R JH-Wen/imemory < ANDROID_KEYSTORE_BASE64
gh secret set ANDROID_KEYSTORE_PASSWORD -R JH-Wen/imemory --body "$(cat keystore-password.txt)"
gh secret set ANDROID_KEY_ALIAS -R JH-Wen/imemory --body "$(cat key-alias.txt)"
gh secret set ANDROID_KEY_PASSWORD -R JH-Wen/imemory --body "$(cat key-password.txt)"
```

设置之前（或 secret 不全时）构建仍然能成功，但用的是 debug 签名：

- debug 签名的 APK **每次换新包都要先在手机上卸载旧版**，否则会报签名不一致、装不上；
- 设置正式签名后，第一次也要卸载一次 debug 签名的版本，之后就能原地覆盖升级。

**keystore 一旦丢失就无法给已安装的 App 做原地升级**，只能卸载重装（照片和服务器上的数据不受影响，
但 App 内的本地设置、未同步的待上传项会没）。所以务必保留 `~/.keys/imemory-android/` 的备份。

## 已知限制

这些都是「只在 Android 构建配置里做最小改动」的代价，记录在这里，以后想处理再说：

- **OAuth 登录的回调**：服务端常量 `MOBILE_REDIRECT` 和 App 里都写死了 `app.immich:///oauth-callback`。
  两个 App 同时安装时，系统可能弹出「用哪个应用打开」；如果官方 App 被设成默认，回调会进官方 App，
  OAuth 登录会失败。用账号密码登录不受影响。
- **Passkey**：`my.immich.app` 的 Digital Asset Links 绑定的是官方包名与官方签名，本 APK 的签名对不上，
  passkey 登录不可用（`BuildConfig.PASSKEYS` 仍是 `true`，没有为此改动上游代码）。
- **下载目录**：从 App 下载的照片存到 `DCIM/iMemory`（官方 App 是 `DCIM/Immich`）。改名之前下载的照片仍留在
  手机的 `Immich` 相册里，不会自动搬过来。
- **桌面小组件**：receiver 全名是 `app.alextran.immich.widget.*`（跟随 namespace），与官方 App 不同包但同前缀，
  不影响同时安装。

## 工作流做了什么

1. `ubuntu-latest` 上清理 runner 用不到的大件（.NET、GHC、多装的 NDK），腾出磁盘。
2. 用仓库已有的 `immich-app/devtools/actions/use-mise` 安装 `mobile/` 的工具链
   （Flutter 3.47.2、Java 21、Rust 1.98.0 + Android targets 等）。
3. `android-actions/setup-android` 准备 Android SDK；Flutter 默认的 NDK（28.2.13676358）由 Gradle 自动下载，
   runner 预装的 NDK 27.3 也在。
4. `mise //mobile:install:ci` 装 Flutter 依赖，`mise //mobile:codegen` 重新生成 OpenAPI 客户端、build_runner、
   drift、pigeon、翻译和 Rust 的 ffigen 绑定（这些生成文件不入库，必须在 CI 里生成）。
5. `mise exec -- flutter build apk --release`：`native_core` 的 build hook 会为 arm64 / armv7 / x86_64
   各编译一次 Rust 核心（release + LTO），然后 Gradle 打包成通用 APK。
6. 上传 artifact、按需挂到 Release，并在 job summary 里写明签名类型。

Gradle 缓存与 Cargo 的 registry / `native/target`（宿主的 codegen 构建）有缓存，key 按 `pubspec.lock` /
`Cargo.lock` / `rust-toolchain.toml` 取。Android 交叉编译的中间产物由 `native_toolchain_rust` 放在 Flutter 的
临时目录里，没有缓存，所以改了 Rust 代码或依赖后的第一次构建会明显更慢。失败时先看是安装、codegen 还是
Rust 编译阶段。上游合并后如果 Flutter 大版本变了，`mobile/mise.toml` 会跟着变，这里不用改。
