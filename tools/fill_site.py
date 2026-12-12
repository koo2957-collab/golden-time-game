# -*- coding: utf-8 -*-
"""현장 지도의 쓰지 않는 빈 땅 채우기 (2026-12-12 사용자 결정 — 넓힌 땅을 쓰지 않고 자원만 쓴다 → 배경 구역).

작전 공간(건물 둘레 360° 둘러보기 띠·앞마당·도로·보도)은 그대로 두고, 나머지 빈 땅(',')을
  - 지도에서 빈 칸(' ', 못 지나감 — 길찾기·땅 그리기에서 빠진다)으로 칠하고
  - 건물 JSON surroundings 에 그림(다세대·상가·주차장·잔디·나무)을 더한다. 그림은 SurroundDraw 가 그린다.
참고 그림(도시배경.jpg, 판매용 사진이라 넣지 않고 모양만 참고): 크림색 3단 명암 상자, 옥상 옥탑, 잔디·동그란 나무.
이미 fill 표시가 붙은 그림이 있으면 건너뛴다 (다시 돌려도 안전).
쓰는 법: python tools/fill_site.py <건물 id> [--dry]
"""
import io
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# 지도마다: 빈 칸으로 칠할 사각형 [x, y, w, h] (1층 ',' 칸만 바꾼다), 더할 그림
FILLS = {
    "house_2f": {
        "void": [
            [72, 13, 36, 21],   # 동쪽 띠 너머 — 다세대·상가
            [74, 34, 34, 16],   # 앞마당 동쪽 — 주차장
            [68, 80, 40, 5],    # 남동쪽 길가 — 잔디
        ],
        "items": [
            {"kind": "house", "name": "다세대주택", "rect": [74, 14, 20, 18], "floors": 3, "roof": "stair"},
            {"kind": "house", "name": "상가", "rect": [96, 15, 16, 15], "floors": 1, "roof": "units"},
            {"kind": "parking", "name": "주차장", "rect": [76, 35, 32, 14]},
            {"kind": "park", "name": "잔디", "rect": [72, 35, 4, 14],
             "trees": [[74, 37], [74, 42], [74, 47]]},
            {"kind": "park", "name": "잔디", "rect": [68, 80, 40, 6],
             "trees": [[71, 82], [78, 82], [85, 82], [92, 82], [99, 82], [106, 82]]},
        ],
    },
}


def main() -> None:
    if len(sys.argv) < 2 or sys.argv[1] not in FILLS:
        print("쓰는 법: python tools/fill_site.py <%s> [--dry]" % "|".join(FILLS))
        sys.exit(1)
    bid = sys.argv[1]
    dry = "--dry" in sys.argv
    spec = FILLS[bid]
    path = os.path.join(ROOT, "data", "buildings", bid + ".json")
    data = json.load(io.open(path, encoding="utf-8"))
    sur = data.setdefault("surroundings", {"source": "게임 설정값", "items": []})
    if any(it.get("fill") for it in sur.get("items", [])):
        print("이미 채움: %s — 건너뜀" % bid)
        return
    grid = data["floors"][0]["grid"]
    rows = [list(r) for r in grid]
    changed = 0
    for x0, y0, w, h in spec["void"]:
        for y in range(max(0, y0), min(len(rows), y0 + h)):
            for x in range(max(0, x0), min(len(rows[y]), x0 + w)):
                if rows[y][x] == ",":
                    rows[y][x] = " "
                    changed += 1
    data["floors"][0]["grid"] = ["".join(r) for r in rows]
    for it in spec["items"]:
        it = dict(it)
        it["fill"] = True
        sur["items"].append(it)
    sur["note_fill"] = "fill = 쓰지 않던 빈 땅을 채운 배경 (2026-12-12, tools/fill_site.py) — 칸은 빈 칸, 그림만"
    print("%s: 빈 칸으로 바꾼 땅 %d칸, 그림 %d개" % (bid, changed, len(spec["items"])))
    if dry:
        return
    with io.open(path, "w", encoding="utf-8", newline="\n") as f:
        json.dump(data, f, ensure_ascii=False, indent=2)
        f.write("\n")


if __name__ == "__main__":
    main()
