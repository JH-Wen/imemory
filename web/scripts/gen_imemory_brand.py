"""生成 iMemory 的品牌图片（网页图标、站内标志、分享预览图、手机端遗留页面用到的标志）。

运行（在仓库根目录）：
    uv run --with fonttools --with resvg-py --with pillow python web/scripts/gen_imemory_brand.py

图形与手机端启动图标同源（mobile/test/imemory/showcase/icon.dart）：一枚六叶光圈 + 陶土圆点。
字标取自 Fraunces，转成路径，因为 <img> 里的 SVG 用不到页面的 @font-face。
输出覆盖上游的同名文件，这样上游代码里的引用一处都不用改。
"""

import io
import math
from pathlib import Path

import resvg_py
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
STATIC = ROOT / "web/static"
BRAND = STATIC / "imemory/brand"
MOBILE = ROOT / "mobile/assets"

CREAM = "#f4efe6"
SAGE = "#3e5c4b"
TERRACOTTA = "#b4643c"
INK = {"light": "#2b2822", "dark": "#f2ebdd"}
STROKE = {"light": "#b96a52", "dark": "#d99a82"}


def n(value: float) -> str:
    return f"{value:.2f}".rstrip("0").rstrip(".")


def aperture(cx: float, cy: float, radius: float, stroke: float) -> str:
    blades = []
    for i in range(6):
        angle = i * math.pi / 3 - math.pi / 2
        x, y = math.cos(angle) * radius, math.sin(angle) * radius
        blades.append(f"M{n(cx + x * 0.22)} {n(cy + y * 0.22)}L{n(cx + x * 0.97)} {n(cy + y * 0.97)}")
    return (
        f'<g fill="none" stroke="{SAGE}"><circle cx="{n(cx)}" cy="{n(cy)}" r="{n(radius)}" stroke-width="{n(stroke)}"/>'
        f'<path stroke-width="{n(stroke * 0.72)}" stroke-linecap="round" d="{"".join(blades)}"/></g>'
        f'<circle cx="{n(cx)}" cy="{n(cy)}" r="{n(radius * 0.21)}" fill="{TERRACOTTA}"/>'
    )


def svg(width: float, height: float, body: str) -> str:
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {n(width)} {n(height)}">{body}</svg>\n'


def tile(radius: float, ring: float) -> str:
    """方形底。radius 是底的圆角（0 = 满幅，交给系统裁），ring 是光圈半径，画布 512。"""
    return svg(
        512,
        512,
        f'<rect width="512" height="512" rx="{n(radius)}" fill="{CREAM}"/>' + aperture(256, 256, ring, ring * 0.22),
    )


def coin() -> str:
    """站内标志：圆形纸底 + 光圈。自带底色，浅色深色都看得清；圆形也适合拿来旋转。"""
    return svg(512, 512, f'<circle cx="256" cy="256" r="256" fill="{CREAM}"/>' + aperture(256, 256, 186, 38))


def wordmark_path(size: float) -> tuple[str, float]:
    font = instantiateVariableFont(
        TTFont(ROOT / "web/src/lib/imemory/fonts/Fraunces.ttf"),
        {"wght": 500, "opsz": 72, "SOFT": 0, "WONK": 0},
        inplace=False,
    )
    glyphs, cmap, metrics = font.getGlyphSet(), font.getBestCmap(), font["hmtx"]
    scale = size / font["head"].unitsPerEm
    pen, x = SVGPathPen(glyphs, ntos=n), 0.0
    for char in "iMemory":
        name = cmap[ord(char)]
        glyphs[name].draw(TransformPen(pen, (scale, 0, 0, -scale, x, 0)))
        x += metrics[name][0] * scale - size * 0.012
    return pen.getCommands(), x


def wordmark(theme: str, x: float, baseline: float, size: float) -> tuple[str, float]:
    """与 ImLogo.svelte 相同的字标：衬线 iMemory + 一笔陶土色弧线。返回 (图形, 右边界)。"""
    path, width = wordmark_path(size)
    k = size / 22
    swoosh = (
        f'<path transform="translate({n(x + width + 5 * k)} {n(baseline - 10 * k)}) scale({n(k * 0.82)})" fill="none" '
        f'stroke="{STROKE[theme]}" stroke-width="1.5" stroke-linecap="round" '
        'd="M2 8.6c5.2-4.6 10.4-6.4 15.6-5.4 3.4.6 5.6 2.2 7 4.8"/>'
    )
    text = f'<path transform="translate({n(x)} {n(baseline)})" fill="{INK[theme]}" d="{path}"/>'
    return text + swoosh, x + width + 28 * k


def inline(theme: str) -> str:
    mark, right = wordmark(theme, 148, 88, 88)
    coin_mark = f'<circle cx="64" cy="64" r="58" fill="{CREAM}"/>' + aperture(64, 64, 42, 8.6)
    return svg(right, 128, coin_mark + mark)


def text_only(theme: str) -> str:
    mark, right = wordmark(theme, 4, 88, 88)
    return svg(right, 128, mark)


def stacked(theme: str) -> str:
    mark, right = wordmark(theme, 0, 0, 72)
    width = max(right, 260) + 20
    body = f'<circle cx="{n(width / 2)}" cy="96" r="90" fill="{CREAM}"/>' + aperture(width / 2, 96, 65, 13.4)
    return svg(width, 290, body + f'<g transform="translate({n((width - right) / 2)} 262)">{mark}</g>')


def panel() -> str:
    """1280×640 的分享预览图：没有封面的共享链接贴到聊天软件里时显示它。"""
    mark, right = wordmark("light", 0, 0, 132)
    defs = (
        '<defs><radialGradient id="a"><stop stop-color="#e6eee6"/><stop offset="1" stop-color="#e6eee6" stop-opacity="0"/>'
        '</radialGradient><radialGradient id="b"><stop stop-color="#f6e9d3"/><stop offset="1" stop-color="#f6e9d3" '
        'stop-opacity="0"/></radialGradient></defs>'
    )
    return svg(
        1280,
        640,
        defs
        + '<rect width="1280" height="640" fill="#faf7f1"/><circle cx="190" cy="90" r="470" fill="url(#a)"/>'
        + '<circle cx="1120" cy="590" r="480" fill="url(#b)"/>'
        + aperture(640, 226, 92, 20)
        + f'<g transform="translate({n((1280 - right) / 2 + 12)} 474)">{mark}</g>',
    )


def png(source: str, width: int, height: int | None = None) -> Image.Image:
    data = resvg_py.svg_to_bytes(svg_string=source, width=width)
    image = Image.open(io.BytesIO(bytes(data))).convert("RGBA")
    if height is None or image.height == height:
        return image
    # 手机端页面按原图比例摆放：放进同尺寸的透明画布，布局不会变
    canvas = Image.new("RGBA", (width, height))
    image.thumbnail((width, height), Image.Resampling.LANCZOS)
    canvas.paste(image, ((width - image.width) // 2, (height - image.height) // 2))
    return canvas


def save(image: Image.Image, path: Path) -> None:
    image.save(path, optimize=True)


def main() -> None:
    BRAND.mkdir(parents=True, exist_ok=True)

    favicon = tile(radius=112, ring=194)
    (STATIC / "icon.svg").write_text(favicon, encoding="utf-8", newline="\n")
    png(favicon, 256).save(STATIC / "favicon.ico", sizes=[(16, 16), (32, 32), (48, 48)])
    save(png(tile(0, 138), 180).convert("RGB"), STATIC / "apple-icon-180.png")
    # maskable：系统会裁成圆 / 圆角方，图形要落在中间 80% 的安全区里
    for size in (192, 512):
        save(png(tile(0, 128), size).convert("RGB"), STATIC / f"manifest-icon-{size}.maskable.png")
    save(png(panel(), 1280).convert("RGB"), STATIC / "feature-panel.png")

    # 时间线加载时平铺的占位格：沿用上游 474px 一格、四周 2px 缝的尺寸，缝留透明好露出纸底
    for theme, colour in (("light", "#ede5d7"), ("dark", "#2a2721")):
        cell = Image.new("RGBA", (474, 474))
        ImageDraw.Draw(cell).rectangle((2, 2, 471, 471), fill=colour)
        save(cell, STATIC / f"{theme}_skeleton.png")

    (BRAND / "icon.svg").write_text(coin(), encoding="utf-8", newline="\n")
    for theme in ("light", "dark"):
        (BRAND / f"inline-{theme}.svg").write_text(inline(theme), encoding="utf-8", newline="\n")
        (BRAND / f"stacked-{theme}.svg").write_text(stacked(theme), encoding="utf-8", newline="\n")

    (MOBILE / "immich-logo.svg").write_text(coin(), encoding="utf-8", newline="\n")
    save(png(coin(), 1024), MOBILE / "immich-logo.png")
    save(png(tile(0, 128), 1024).convert("RGB"), MOBILE / "immich-logo-w-bg.png")
    save(png(tile(0, 128), 1024).convert("RGB"), MOBILE / "immich-logo-w-bg-android.png")
    save(png(svg(512, 512, aperture(256, 256, 118, 26)), 324), MOBILE / "immich-logo-android-adaptive-icon.png")
    save(png(svg(512, 512, aperture(256, 256, 150, 33)), 320), MOBILE / "immich-splash.png")
    save(png(svg(512, 512, aperture(256, 256, 118, 26)), 1152), MOBILE / "immich-splash-android12.png")
    for theme in ("light", "dark"):
        (MOBILE / f"immich-logo-inline-{theme}.svg").write_text(inline(theme), encoding="utf-8", newline="\n")
        save(png(inline(theme), 1519, 371), MOBILE / f"immich-logo-inline-{theme}.png")
        save(png(text_only(theme), 1294, 323), MOBILE / f"immich-text-{theme}.png")


if __name__ == "__main__":
    main()
