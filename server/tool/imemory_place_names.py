"""生成 iMemory 的中 / 日文地名对照表：server/imemory/place-names.json.gz。

immich 的反向地理编码把 GeoNames `cities500` 的 `name`（罗马字 / 拼音）写进照片的城市字段，
自带的数据里没有带语言标注的别名。这个脚本从 GeoNames 的 `alternateNamesV2` 里挑出中文与日文名，
只保留服务端会用到的三类：
- `cities500` 里的地点，按 geonameid 记；
- 一级行政区（日本的都道府县），按 `JP.40` 这样的编码记；
- 二级行政区（中国的地级市），按 `CN.32.5115` 这样的编码记。

数据来自 GeoNames（CC BY 4.0，https://www.geonames.org/）。地名随时间变化很慢，不需要每次构建都重做；
上游换了 geodata 版本、出现了新地点时重跑一次即可（缺名字的地点在服务端会退回原来的英文名）。

用法（下载的原始文件约 1GB，放在临时目录）：
    uv run python server/tool/imemory_place_names.py <下载目录>
下载目录里需要：cities500.txt、admin1CodesASCII.txt、admin2Codes.txt、alternateNamesV2.txt
（https://download.geonames.org/export/dump/）。
"""

from __future__ import annotations

import gzip
import json
import sys
from pathlib import Path

# 每种界面语言按顺序找；中文找不到时用日文汉字（日本地名对中文读者大多可读），反之亦然。
LANGUAGES = {
    "zh": ["zh-Hans", "zh-CN", "zh", "ja"],
    "ja": ["ja", "zh-TW", "zh-Hant", "zh"],
}
WANTED = {code for chain in LANGUAGES.values() for code in chain}

OUTPUT = Path(__file__).resolve().parent.parent / "imemory" / "place-names.json.gz"


def read_ids(directory: Path) -> tuple[set[int], dict[int, str]]:
    """返回 cities500 的 geonameid 集合，以及行政区 geonameid → 编码（JP.40 / CN.32.5115）。"""
    places: set[int] = set()
    with (directory / "cities500.txt").open(encoding="utf-8") as handle:
        for line in handle:
            places.add(int(line.split("\t", 1)[0]))

    admins: dict[int, str] = {}
    for name in ("admin1CodesASCII.txt", "admin2Codes.txt"):
        with (directory / name).open(encoding="utf-8") as handle:
            for line in handle:
                code, _name, _ascii, geonameid = line.rstrip("\n").split("\t")
                admins[int(geonameid)] = code
    return places, admins


def pick(candidates: list[tuple[int, int, str]]) -> str:
    """同一种语言有多个名字时：优先短名（「東京」而不是「東京都」），再优先首选名，最后取最短。"""
    short, preferred, _ = max(candidates, key=lambda c: (c[0], c[1], -len(c[2])))
    best = [c for c in candidates if c[0] == short and c[1] == preferred]
    return min(best, key=lambda c: len(c[2]))[2]


def main(directory: Path) -> None:
    places, admins = read_ids(directory)
    # key → language → [(isShort, isPreferred, name)]
    found: dict[str, dict[str, list[tuple[int, int, str]]]] = {}
    with (directory / "alternateNamesV2.txt").open(encoding="utf-8") as handle:
        for line in handle:
            fields = line.rstrip("\n").split("\t")
            language = fields[2]
            if language not in WANTED:
                continue
            geonameid = int(fields[1])
            if geonameid in admins:
                key = admins[geonameid]
            elif geonameid in places:
                key = str(geonameid)
            else:
                continue
            is_preferred, is_short, is_colloquial, is_historic = (fields[i] == "1" for i in (4, 5, 6, 7))
            if is_colloquial or is_historic or not fields[3].strip():
                continue
            found.setdefault(key, {}).setdefault(language, []).append((int(is_short), int(is_preferred), fields[3].strip()))

    output: dict[str, dict[str, str]] = {lang: {} for lang in LANGUAGES}
    for key, by_language in found.items():
        for lang, chain in LANGUAGES.items():
            for code in chain:
                if code in by_language:
                    output[lang][key] = pick(by_language[code])
                    break

    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    payload = json.dumps(
        {"source": "GeoNames alternateNamesV2 (CC BY 4.0)", "names": output},
        ensure_ascii=False,
        separators=(",", ":"),
        sort_keys=True,
    )
    with gzip.open(OUTPUT, "wt", encoding="utf-8", compresslevel=9) as handle:
        handle.write(payload)
    print(f"{OUTPUT}: zh={len(output['zh'])} ja={len(output['ja'])} ({OUTPUT.stat().st_size // 1024} KB)")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    main(Path(sys.argv[1]))
