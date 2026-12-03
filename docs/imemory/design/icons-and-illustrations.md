# 图标、插画与照片素材

## 1. 图标族

新 UI **不使用 Material / Cupertino 图标**。图标全部由 `ImGlyph` 枚举 + `CustomPainter` 绘制
（`mobile/lib/imemory/widgets/im_icon.dart`），原因是三件事必须同时成立：

- 同一套线条（1.7px、圆头、圆角），缩放不变形；
- 可随手着色（浅色墨、深色纸、绿底奶白字）而不用准备多套资源；
- 能做描边 / 呼吸等微动效，且不增加安装包。

### 几何规范

| 项 | 值 |
| --- | --- |
| 画布 | 24 × 24 |
| 描边 | 1.7（大尺寸可降到 1.5） |
| 端点 / 拐角 | round / round |
| 内边距 | 视觉上 3–4，不贴边 |
| 填充 | 仅 `heartFilled`、`play`、`sparkle`、`more`、`contrast` 的实心部分 |
| 尺寸 | 正文 15–18；按钮 20；空状态 26–34；装饰 9–14 |

### 现有字形

`sun`（首页 / 光）、`albums`（相册）、`faces` / `users`（人物）、`lens`（搜索）、`bookmark`（收藏）、
`leaf`（设置 / 自然）、`chevronLeft/Right/Down`、`close`、`plus`、`minus`、`share`、`info`、`heart`、
`heartFilled`、`trash`、`download`、`play`、`sparkle`、`check`、`calendar`、`pin`、`more`、`cloud`、`lock`、
`edit`、`grid`、`photo`、`video`、`clock`、`folder`、`aperture`（导航光圈）、`scan`（截图 / 取景）、
`globe`（语言）、`bell`（通知）、`moon`（深色）、`contrast`（跟随系统）、`arrowUpRight`、`refresh`。

### 使用规则

- 图标只是记号，**按钮必须有 ≥ 44×44 的热区**；圆形按钮用 `ImCircleButton`，普通点击用 `ImPress`。
- 图标与文字并排时，间距 5–8；不要用上下标点分隔。
- 不在图标里塞第二个含义（例如用齿轮表示「更多」）；拿不准时加一个新字形。
- 语义标签（`semanticLabel`）只在图标是唯一入口时提供；图标旁有文字时不重复朗读。

## 2. 插画

插画用来承担「这里还没有东西」「这是第一次」这类需要情绪的场景。它们是**羊皮纸上的水粉 / 彩铅**：
暖奶油底、鼠尾草绿、陶土、淡金，细灰褐线，纸纹和柔和侧光；不出现文字、边框、水印。

| 文件 | 用途 | 尺寸（入库） |
| --- | --- | --- |
| `onboarding_hero.webp` | 引导第一页：窗台、浮起的拍立得、尤加利 | 900×1350 |
| `login_scene.webp` | 登录页顶部 / 引导第三页：窗边书桌、相机、陶杯 | 900×1350 |
| `empty_library.webp` | 空时光流 / 空相册：摊开的空白相册与压花 | 900×900 |
| `empty_albums.webp` | 空相册架：三只空木框 | 900×900 |
| `empty_people.webp` | 空人物：一排椭圆肖像框 | 900×900 |
| `empty_search.webp` | 空搜索：放大镜与干花 | 900×900 |
| `empty_memories.webp` | 首页空态：一叠系着棉线的照片 | 900×900 |

规范：

- 统一 **暖奶油 / 鼠尾草 / 陶土** 三色主轴，避免高饱和纯色与冷蓝紫。
- 构图留白 ≥ 35%，主体偏中下；文字永远由 Flutter 绘制，不烧进图里。
- 输出 WebP，quality 84，method 6；单张 80–170KB。全量插画约 0.8MB。
- 展示时用 `BoxFit.contain`（空状态）或 `BoxFit.cover`（登录顶部），加 30–38 圆角与外层纸框；
  不要给插画再加投影，纸框本身已有阴影。

### 生成记录

素材由 `POLOAI_*` 生图接口生成（主目录 `.env` 读取，密钥不入库）。项目配置的
`gemini-3-pro-image-preview` 在该网关无可用渠道，实际使用同一网关的 `gpt-image-2.6-sunburst-c`；
这一取舍记在 PR 说明里。提示词统一为：

```text
soft gouache and colored-pencil editorial illustration, warm cream paper background (#FAF7F2),
muted sage green, dusty terracotta and pale sand palette, thin warm-grey ink outlines, subtle paper grain,
gentle diffused daylight, minimal composition, generous negative space, nostalgic and calm,
no text, no lettering, no watermark, no border. <场景>
```

生成后逐张检查构图与色温，裁切到目标比例、缩到 900px、转 WebP 入库；原始 PNG 不入库。

## 3. 照片素材（仅测试）

截图里的「照片」是另生成的暖调胶片人像 / 静物，只存在于 `mobile/test/imemory/samples/`，
**不会打进 APK**：

- 9 张静物 / 风景：`sample_*.jpg`（760×1010，JPEG 84）。
- 6 张人物肖像：`portrait_*.jpg`（640×640，JPEG 86）。

它们只用于 `flutter test test/imemory/showcase/shots.dart` 时通过 `FileImage` 注入，生产数据
一律走上游的 `Thumbnail` / `FullImage`。

## 4. 字体子集

内嵌三个字体文件，共约 2.2MB：

| 文件 | 家族 | 来源 |
| --- | --- | --- |
| `assets/imemory/fonts/Fraunces.ttf` | `ImSerif` | Google Fonts / Fraunces 可变字体（完整拉丁） |
| `assets/imemory/fonts/ImSerifSC-subset.ttf` | `ImSerifSC` | Noto Serif SC 可变字体，按 UI 字符集裁切 |
| `assets/imemory/fonts/ImSansSC-subset.ttf` | `ImSansSC` | Noto Sans SC 可变字体，按 UI 字符集裁切 |

子集字符 = `lib/imemory/**/*.dart` + `test/imemory/**/*.dart` 的全部字符 + ASCII + 约 3500 常用字。
子集缺字时 Flutter 会回退系统 CJK，所以用户姓名等动态文本不会变豆腐块；但**新 UI 的静态文案**
必须包含在子集里，否则截图与部分设备上会出现方框。

重新生成：

```bash
# 需要 fontTools：uv run --with fonttools python <脚本>
cd mobile
uv run --with fonttools python tool/gen_imemory_fonts.py
flutter test test/imemory/showcase/shots.dart   # 重出图检查豆腐块
```

脚本会从 Google Fonts 仓库下载 Noto Serif SC / Noto Sans SC 可变字体到临时目录，生成字符集，
裁切后写回 `assets/imemory/fonts/`，临时文件不留在仓库。

## 5. 体积预算

| 项 | 预算 | 当前 |
| --- | --- | --- |
| 插画（7 张 WebP） | ≤ 1.0MB | ≈ 0.8MB |
| 字体（Fraunces + 两个 CJK 子集） | ≤ 2.5MB | ≈ 2.2MB |
| 图标 | 0（CustomPainter） | 0 |
| 截图 / 测试照片 | 不进包 | — |
