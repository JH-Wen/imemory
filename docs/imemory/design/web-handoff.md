# 网页端复用指南

这份文档给「按同一套设计体系重做网页端」的会话使用。目标不是把移动端逐像素搬过去，而是让两边
看起来像**同一个品牌的两个房间**：同一套纸、同一套墨、同一套光的逻辑。

## 1. Token

### 色彩

```css
:root {
  --im-canvas: #faf7f1;
  --im-canvas-deep: #f2ece1;
  --im-surface: #fffdf8;
  --im-surface-muted: #f5efe4;
  --im-ink: #2b2822;
  --im-ink-soft: #5c564c;
  --im-ink-faint: #6f675b;
  --im-line: #e7dfd2;
  --im-sage: #5d7a69;
  --im-sage-deep: #3d5447;
  --im-sage-wash: #e6eee6;
  --im-terracotta: #b96a52;
  --im-terracotta-deep: #8c4a35;
  --im-terracotta-wash: #f7e4db;
  --im-gold: #c08a43;
  --im-gold-wash: #f6e9d3;
  --im-shadow: rgb(74 59 38 / 0.15);
  --im-viewer: #17140f;
  --im-on-sage: #fffdf8;
}

[data-theme='dark'] {
  --im-canvas: #14130f;
  --im-canvas-deep: #1c1a16;
  --im-surface: #211f1a;
  --im-surface-muted: #2a2721;
  --im-ink: #f2ebdd;
  --im-ink-soft: #bdb4a4;
  --im-ink-faint: #9a9183;
  --im-line: #373229;
  --im-sage: #a3c0ac;
  --im-sage-deep: #c9dbcd;
  --im-sage-wash: #23302a;
  --im-terracotta: #d99a82;
  --im-terracotta-deep: #f0c2b0;
  --im-terracotta-wash: #35241d;
  --im-gold: #e0b675;
  --im-gold-wash: #33291b;
  --im-viewer: #0d0c0a;
  --im-on-sage: #14201a;
}
```

不要用 Tailwind 的 `gray-*` / `white` / `black` 直接当纸与墨；把上面的变量映射进主题
（`@theme` 或 `theme.extend.colors`），页面只写语义名。

### 字体

```css
--im-font-serif: 'ImSerif', 'ImSerifSC', 'Noto Serif SC', serif;
--im-font-sans: 'GoogleSans', 'ImSansSC', 'Noto Sans SC', system-ui, sans-serif;
```

- 标题、数字、英文 eyebrow 用衬线；正文用无衬线。
- 网页端建议自托管 Fraunces（woff2）与 Noto Serif SC / Noto Sans SC 子集，避免外部字体请求；
  子集字符集可直接复用 `mobile/tool/gen_imemory_fonts.py` 的思路。
- 字号阶梯（桌面可按 1.0–1.1 放大）：

| Token | px / line-height | weight | letter-spacing |
| --- | --- | --- | --- |
| hero | 32 / 1.18 | 500 | -0.4px |
| display | 26 / 1.2 | 500 | -0.2px |
| title | 20 / 1.25 | 500 | 0 |
| body | 15 / 1.5 | 400 | 0.1px |
| label | 13 / 1.25 | 500 | 0.2px |
| caption | 11.5 / 1.35 | 400 | 0.35px |
| eyebrow | 10.5 / 1.2 | 600 | 2.2px uppercase |

### 间距 / 圆角 / 阴影

```css
--im-space-page: 20px;
--im-radius-xs: 10px;  --im-radius-sm: 14px;  --im-radius-md: 18px;
--im-radius-lg: 24px;  --im-radius-xl: 30px;  --im-radius-xxl: 38px;
--im-shadow-card: 0 18px 34px -8px rgb(74 59 38 / .08), 0 2px 8px rgb(74 59 38 / .04);
--im-shadow-float: 0 14px 30px -6px rgb(74 59 38 / .14);
```

页面左右留白 20–32（桌面 48–64）；卡片内边距 16–24；分区之间 20–24；所有可点区域 ≥ 44。

## 2. 组件配方

| 移动端 | 网页端做法 |
| --- | --- |
| `ImPaper` | `border-radius: 24px; background: var(--im-surface); border: 0.8px solid color-mix(in srgb, var(--im-line) 75%, transparent); box-shadow: var(--im-shadow-card);` 再叠一层 `inset 0 1px 0 rgb(255 255 255 / .5)` 高光 |
| `ImPress` | `transform: scale(.97)` on `:active`，160ms `cubic-bezier(.34,1.42,.58,1)`；`prefers-reduced-motion` 下取消 |
| `ImCircleButton` | 42px 圆、纸白 86%、0.8px 线、暖阴影；hover 提亮 2%，focus-visible 2px 鼠尾草外环 |
| `ImNavOrb` | 58px 圆、`linear-gradient(135deg, var(--im-sage), var(--im-sage-deep))`、奶白光圈图标；外圈 82px 径向光晕 4.2s 呼吸；右上金点 |
| `ImPrint` | 白边 4px、圆角 14、`box-shadow: var(--im-shadow-print)`、轻微 `rotate(-1.5deg~1.5deg)`；caption 9.5px |
| `ImPhotoMosaic` | CSS Grid 3 列 5px gap；当天首图 `grid-column: span 2; grid-row: span 2;`；其余 1×1，圆角 10–14 |
| `ImSectionLabel` | 标题 15/600 + 计数 11.5 淡墨 + `flex:1` 的 1px 渐隐线 + 右侧小动作 |
| `ImMenuPanel` | 右侧 drawer 88% 宽、max 380、左圆角 38、陶土光晕背景；主屏 `scale(.945) translateX(-18px) blur(8px)`；入口 70ms 错峰 |
| `ImViewerPage` | 全屏 `--im-viewer`；图片 `object-fit: contain`；顶部玻璃胶囊；底部纸卡 214px，可上拉到 334px；四个等宽动作 |
| `ImShimmer` | 暖色三段渐变 1.7s 平移；`prefers-reduced-motion` 下静态纸色 |
| 空状态 | 插画 35–50% 高 + 衬线标题 + 一句说明 + 一个 pill 按钮；不画插画边框 |

### 焦点与键盘

- 所有交互元素有 `:focus-visible`：2px `var(--im-sage)` 外环，offset 2px。
- 菜单打开时焦点困在面板内；Esc 关闭；打开时主内容 `aria-hidden`。
- 图片 `alt` 用日期 / 相册名，不写「图片」。
- 动效遵循 `prefers-reduced-motion: reduce`。

## 3. 页面布局（桌面）

| 页面 | 建议 |
| --- | --- |
| 首页 | 12 列网格：左侧 7 列「记忆之窗」（保持 4:5 或 3:4），右侧 5 列垂直排「今天金句 + 最近拾起（2×2 小图）+ 近七日脉冲」。右下角仍放光圈。 |
| 时光流 | 主列 3–5 列自适应；左侧可加一条 72px 的时间轴（年份 / 月份），但不要做常驻侧栏导航。 |
| 查看器 | 全屏 overlay：图片居中，右侧 320px 纸卡放元信息与动作；移动端是底部纸卡。 |
| 相册 | 3–4 列，卡片 0.74 比例；hover 时纸签轻微抬起 2px。 |
| 人物 | 5–6 列圆肖像；hover 时渐变环加宽 1px。 |
| 搜索 | 顶部大搜索框（max-width 720 居中）；下面 3 列「六扇门」；结果 4 列瀑布。 |
| 设置 | 单列 max-width 760 居中；账户卡 + 分段控件 + 分组纸卡。 |
| 登录 | 左 55% 插画、右 45% 纸卡表单（≥1024）；窄屏退化为移动端上下结构。 |

**不要**在网页端加回底部 Tab / 顶部一级导航条。一级入口仍然是「首页 + 光圈菜单」；
搜索可以通过 `⌘K` / `Ctrl K` 直接打开，但视觉入口仍是搜索门。

## 4. 图片

- 缩略图：`object-fit: cover`，圆角 10–14；查看器 `contain`。
- 首图大图可加 0.5px 内描边 `rgb(255 255 255 / .25)`，让它在暗背景上有边界。
- 拍立得式小图：白边 4px、暖阴影、`transform: rotate(-1.5deg)`；不要给每张都加旋转。
- 空状态插画：`assets/imemory/illustrations/*.webp` 可直接复用；网页端按 2x 提供宽度即可。
- 不要在照片上叠大面积文字；标题放在纸签或底部渐变上，最多两行。

## 5. 文案

- 中文是源语言；英文 / 日文见 `ImStrings`。网页端新增文案时保持同样的语气：
  短、具体、不喊口号、不用感叹号堆情绪。
- 按钮用动词（「进入 iMemory」「添加照片」），不用「确定 / 提交」这类系统词。
- 空状态先承认事实（「这里还没有照片」），再给下一步（「去设置备份」），不责怪用户。

## 6. 验收

网页端重做完成后，至少对齐这几张移动端基准的**结构**（不是像素）：

- `01-home`：一屏一个焦点；主图占 40–55% 高度。
- `02-menu`：无底部 Tab；右侧抽屉 + 主屏退后。
- `06-library`：按天分组 + 首图 2×2。
- `08-viewer`：照片全屏、信息在底部纸卡。
- `16-welcome` / `18-login`：插画 + 纸卡，而不是居中的登录框。
