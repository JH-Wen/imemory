#!/usr/bin/env python3
"""重新生成 iMemory 的中文字体子集。

用法（在 mobile/ 下）：

    uv run --with fonttools python tool/gen_imemory_fonts.py

脚本会：
1. 从 lib/imemory 与 test/imemory 的 Dart 源码里收集全部字符，补上 ASCII 与常用汉字；
2. 从 Google Fonts 仓库下载 Noto Serif SC / Noto Sans SC 可变字体到临时目录；
3. 用 fontTools 子集化，写回 assets/imemory/fonts/ImSerifSC-subset.ttf 与 ImSansSC-subset.ttf；
4. 删除临时文件。

改了新 UI 的静态文案后重跑一次，再用 showcase 截图检查有没有豆腐块。完整字体不入库。
"""

from __future__ import annotations

import subprocess
import sys
import tempfile
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT_DIR = ROOT / "assets" / "imemory" / "fonts"
SOURCE_DIRS = [ROOT / "lib" / "imemory", ROOT / "test" / "imemory"]

SERIF_URL = "https://raw.githubusercontent.com/google/fonts/main/ofl/notoserifsc/NotoSerifSC%5Bwght%5D.ttf"
SANS_URL = "https://raw.githubusercontent.com/google/fonts/main/ofl/notosanssc/NotoSansSC%5Bwght%5D.ttf"

# 常用汉字：覆盖用户姓名、地点、相册名等动态文本里最可能出现的一批字。
COMMON = (
    "的一是了我不人在他有这个上们来到时大地为子中你说生国年着就那和要她出也得里后自以会家可下而过天去能对小多然于心学么之都好看起发当没成只如事把还用第样道想作种开美总从无情己面最女但现前些所同日手又行意动方期它头经长儿回位分爱老因很给名法间斯知世什两次使身者被高已亲其进此话常与活正感见明问力理尔点文几定本公特做外孩相西果走将月十实向声车全信重三机工物气每并别真打太新比才便夫再书部水像眼等体却加电主界门利海受听表德少克代员许先口由死安写性马光白或住难望教命花结乐色更拉东神记处让母父应直字场平报友关放至张认接告入笑内英军候民岁往何度山觉路带万男边风解叫任金快原吃妈变通师立象数四失满战远格士音轻目条呢病始达深完今提求清王化空业思切怎非找片罗钱吗语元喜曾离飞科言干流欢约各即指合反题必该论交终林请医晚制球决传画保读运及则房早院量苦火布品近坐产答星精视五连司巴奇管类未朋且婚台夜青北队久乎越观落尽形影红爸百令周吧识步希亚术留市半热送兴造谈容极随演收首根讲整式取照办强石古华拿计您装似足双妻尼转诉米称丽客南领节衣站黑刻统断福城故历惊脸选包紧争另建维绝树系伤示愿持千史谁准联妇纪基买志静阿诗独复痛消社算义竟确酒需单治卡幸兰念举仅钟怕共毛句息功官待究跟穿室易游程号居考突皮哪费倒价图具刚脑永歌响商礼细专黄块脚味灵改据般破引食仍存众注笔甚某沉血备习校默务土微娘须试怀料调广苏显赛查密议底列富梦错座参八除跑亮假印设线温虽掉京初养香停际致阳纸李纳验助激够严证帝饭忘趣支春集丈木研班普导顿睡展跳获艺六波察群皇段急庭创区奥器谢弟店否害草排背止组州朝封睛板角况曲馆育忙质河续哥呼若推境遇雨标姐充围案伦护冷警贝著雪索剧啊船险烟依斗值帮汉慢佛肯闻唱沙局伯族低玩资屋击速顾泪洲团圣旁堂兵七露园牛哭旅街劳型烈姑陈莫鱼异抱宝权鲁简态级票怪寻杀律胜份汽右洋范床舞秘午登楼贵吸责例追较职属渐左录丝牙党继托赶章智冲叶胡吉卖坚喝肉遗救修松临藏担戏善卫药悲敢靠伊村戴词森耳差短祖云规窗散迷油旧适乡架恩投弹铁博雷府压超负勒杂醒洗采毫嘴毕九冰既状乱景席珍童顶派素脱农疑练野按犯拍征坏骨余承置臂彩灯巨琴免环姆暗换技翻束增忍餐洛塞缺忆判欧层付阵玛批岛项狗休懂武革良恶恋委拥娜妙探呀营退摇弄桌熟诺宣银势奖宫忽套康供优课鸟喊降夏困刘罪亡鞋健模败伴守挥鲜财孤枪禁恐伙杰迹妹遍盖副坦牌江顺秋萨菜划授归浪凡预奶雄升编典袋莱含盛济蒙棋端腿招释介烧误厨冬猫哲婆川"
)


def collect_chars() -> str:
    chars = {chr(code) for code in range(32, 127)}
    for directory in SOURCE_DIRS:
        for path in directory.rglob("*.dart"):
            chars.update(path.read_text(encoding="utf-8"))
    chars.update(COMMON)
    return "".join(sorted(chars))


def download(url: str, target: Path) -> None:
    if target.exists() and target.stat().st_size > 0:
        return
    print(f"下载 {url.rsplit('/', 1)[-1]} …")
    target.parent.mkdir(parents=True, exist_ok=True)
    urllib.request.urlretrieve(url, target)


def subset(source: Path, target: Path, charset: Path) -> None:
    command = [
        sys.executable,
        "-m",
        "fontTools.subset",
        str(source),
        f"--text-file={charset}",
        f"--output-file={target}",
        "--layout-features=*",
        "--glyph-names",
        "--symbol-cmap",
        "--legacy-cmap",
        "--notdef-glyph",
        "--notdef-outline",
        "--recommended-glyphs",
        "--name-IDs=*",
        "--name-legacy",
        "--name-languages=*",
    ]
    subprocess.run(command, check=True)


def main() -> None:
    try:
        import fontTools  # noqa: F401
    except ImportError:
        print("缺少 fontTools。请用：uv run --with fonttools python tool/gen_imemory_fonts.py")
        raise SystemExit(1)

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="imemory-fonts-") as temp:
        temp_dir = Path(temp)
        charset = temp_dir / "chars.txt"
        charset.write_text(collect_chars(), encoding="utf-8")
        print(f"字符集：{len(charset.read_text(encoding='utf-8'))} 个字符")

        serif = temp_dir / "NotoSerifSC.ttf"
        sans = temp_dir / "NotoSansSC.ttf"
        download(SERIF_URL, serif)
        download(SANS_URL, sans)

        subset(serif, OUT_DIR / "ImSerifSC-subset.ttf", charset)
        subset(sans, OUT_DIR / "ImSansSC-subset.ttf", charset)

    for path in (OUT_DIR / "ImSerifSC-subset.ttf", OUT_DIR / "ImSansSC-subset.ttf"):
        print(f"已生成 {path.relative_to(ROOT)}（{path.stat().st_size / 1024:.0f} KB）")


if __name__ == "__main__":
    main()
