# -*- coding: utf-8 -*-
"""현장 지도의 쓰지 않는 빈 땅 채우기 (2026-12-12 사용자 결정 — 넓힌 땅을 쓰지 않고 자원만 쓴다 → 배경 구역).

작전 공간(건물 둘레 360° 둘러보기 띠·앞마당·도로·보도)은 그대로 두고, 나머지 빈 땅(',')을
  - 지도에서 빈 칸(' ', 못 지나감 — 길찾기·땅 그리기에서 빠진다)으로 칠하고
  - 건물 JSON surroundings 에 그림(다세대·상가·주차장·잔디·나무)을 더한다. 그림은 SurroundDraw 가 그린다.
참고 그림(도시배경.jpg, 판매용 사진이라 넣지 않고 모양만 참고): 크림색 3단 명암 상자, 옥상 옥탑, 잔디·동그란 나무.
단계마다 다시 돌려도 안전하다 (빈 땅만 칠하고, 같은 그림은 다시 넣지 않고, 이미 자른 지도는 그대로).
쓰는 법: python tools/fill_site.py <건물 id … | all> [--dry]
"""
import io
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# 지도마다: void 빈 칸으로 칠할 사각형 [x, y, w, h] (1층 ',' 만), pave 포장('-')으로 칠할 사각형, items 더할 그림,
# cut_h 남길 줄 수 (아래쪽 길 건너 공터를 잘라낸다 — 2026-12-12 사용자 결정: 맞은편 보도 + 약 5m 만, 잘린 자리는 도시 배경이 채운다)
FILLS = {
    "house_2f": {
        "void": [
            [72, 13, 36, 21],   # 동쪽 띠 너머 — 다세대·상가
            [74, 34, 34, 16],   # 앞마당 동쪽 — 주차장
            [68, 80, 40, 5],    # 남동쪽 길가 (잘라낸다)
        ],
        "items": [
            {"kind": "house", "name": "다세대주택", "rect": [74, 14, 20, 18], "floors": 3, "roof": "stair"},
            {"kind": "house", "name": "상가", "rect": [96, 15, 12, 15], "floors": 1, "roof": "units"},
            {"kind": "parking", "name": "주차장", "rect": [76, 35, 32, 14]},
            {"kind": "park", "name": "잔디", "rect": [72, 35, 4, 14],
             "trees": [[74, 37], [74, 42], [74, 47]]},
        ],
        # 후착대 대기 줄 y69·y75 (차 폭 2.4m) 아래까지
        "cut_h": 80,
        # 길 건너 보도 차도 쪽 끝에 가로등 (팔은 길 쪽 = 북 −y, dir 0)
        "lamps": [[6, 66, 0], [26, 66, 0], [46, 66, 0]],
    },
}

# 표준 현장 지도 (100×72 — 위에 건물, 앞마당, 보도 38~39줄, 도로 40~51줄, 맞은편 보도 52~55줄, 공터 56~71줄 + 오른쪽 옆길 x60~)
# floors: 이웃 건물 층수 — 2층 이하 (2026-12-12: 기본 화면에서 현장·360° 둘러보기 띠를 가리지 않는 높이가 약 5.8m라, 더 높으면 낮춰 그려야 해서 Kenney 그림을 못 쓴다)
# x0: 동쪽 빈 마당을 채우기 시작하는 열 = max(건물 동쪽 끝 + 16칸(8m — 360° 둘러보기 띠), 시나리오가 쓰는 마당 좌표 + 6)
STANDARD = {
    "commercial_3f": {"x0": 63, "floors": 2},
    "apartment_5f": {"x0": 69, "floors": 2},
    "apartment_15f": {"x0": 69, "floors": 2},
    "highrise_25f": {"x0": 69, "floors": 2},
    "training_tower": {"x0": 57, "floors": 2},
    "piloti_4f": {"x0": 63, "floors": 2},
    "market_2f": {"x0": 83, "floors": 2},
    "basement_karaoke": {"x0": 60, "floors": 2},
    "warehouse_panel": {"x0": 83, "floors": 1},
    "supertall_52f": {"x0": 73, "floors": 2},
    "house_alley": {"x0": -1, "floors": 0},
}


def _standard(cfg: dict) -> dict:
    x0 = int(cfg["x0"])
    out = {"void": [], "pave": [[0, 56, 60, 10]], "items": [], "cut_h": 66,
           # 가로등 (2026-12-12 사용자: Kenney 나무·가로등): 길 건너 보도(52줄) 차도 쪽 끝, 20m 마다, 팔은 길 쪽(북 −y, dir 0).
           # 건물 쪽 보도는 차·대원이 일하는 곳이라 비운다
           "lamps": [[6, 52, 0], [26, 52, 0], [46, 52, 0]]}
    if x0 > 0:
        w = 100 - x0
        out["void"].append([x0, 0, w, 38])
        roof = "stair" if cfg["floors"] >= 2 else "units"
        out["items"] += [
            {"kind": "house", "name": "이웃 건물", "rect": [x0 + 2, 1, w - 4, 20], "floors": cfg["floors"], "roof": roof},
            {"kind": "parking", "name": "주차장", "rect": [x0 + 2, 23, w - 4, 10]},
            {"kind": "park", "name": "잔디", "rect": [x0, 34, w, 4],
             "trees": [[x, 36] for x in range(x0 + 3, 100 - 1, 7)]},
        ]
    # 길 건너 남은 5m 띠: 현장지휘소·구급 자리 표시 (SOP 104-1.1 ①·1.3 — 바닥 표시만, 차가 자동으로 쓰는 것은 다음 작업)
    out["items"] += [
        {"kind": "zone", "id": "command_post", "name": "현장지휘소 자리", "rect": [4, 57, 14, 8]},
        {"kind": "zone", "id": "ems", "name": "구급차·환자 자리", "rect": [22, 57, 30, 8]},
    ]
    return out


for _bid, _cfg in STANDARD.items():
    FILLS[_bid] = _standard(_cfg)


def _paint(rows: list, rects: list, src: str, dst: str) -> int:
    n = 0
    for x0, y0, w, h in rects:
        for y in range(max(0, y0), min(len(rows), y0 + h)):
            for x in range(max(0, x0), min(len(rows[y]), x0 + w)):
                if rows[y][x] == src:
                    rows[y][x] = dst
                    n += 1
    return n


def fill(bid: str, dry: bool) -> None:
    spec = FILLS[bid]
    path = os.path.join(ROOT, "data", "buildings", bid + ".json")
    data = json.load(io.open(path, encoding="utf-8"))
    sur = data.setdefault("surroundings", {"source": "게임 설정값", "items": []})
    sur.setdefault("items", [])
    rows = [list(r) for r in data["floors"][0]["grid"]]
    voided = _paint(rows, spec.get("void", []), ",", " ")
    paved = _paint(rows, spec.get("pave", []), ",", "-")
    data["floors"][0]["grid"] = ["".join(r) for r in rows]
    added = 0
    items = list(spec.get("items", []))
    for x, y, d in spec.get("lamps", []):
        # 보도('-') 칸에만 (지도마다 길 모양이 조금 다르다)
        if 0 <= y < len(rows) and 0 <= x < len(rows[y]) and rows[y][x] == "-":
            items.append({"kind": "lamp", "name": "가로등", "rect": [x, y, 1, 1], "dir": d})
        else:
            print("  %s: lamp (%d, %d) not sidewalk '%s'" % (bid, x, y, rows[y][x] if 0 <= y < len(rows) else "?"))
    for it in items:
        if any(o.get("kind") == it["kind"] and o.get("rect") == it["rect"] for o in sur["items"]):
            continue
        it = dict(it)
        it["fill"] = True
        sur["items"].append(it)
        added += 1
    cut = 0
    h = int(spec.get("cut_h", data["height"]))
    if data["height"] > h:
        cut = data["height"] - h
        data["height"] = h
        for f in data["floors"]:
            f["grid"] = f["grid"][:h]
        # 잘린 아래쪽에만 있던 채움 그림은 뺀다 (지도 밖은 도시 배경이 그린다)
        sur["items"] = [o for o in sur["items"] if not (o.get("fill") and o["rect"][1] >= h)]
    sur["note_fill"] = ("fill = 쓰지 않던 빈 땅을 채운 배경 (2026-12-12, tools/fill_site.py) — 칸은 빈 칸, 그림만. "
                        "아래쪽 길 건너는 맞은편 보도 + 약 5m 만 남기고 잘랐다 (잘린 자리는 도시 배경)")
    print("%s: 빈 칸 %d · 포장 %d · 그림 +%d · 아래 %d줄 자름 → %d×%d" % (bid, voided, paved, added, cut, data["width"], data["height"]))
    if dry:
        return
    with io.open(path, "w", encoding="utf-8", newline="\n") as f:
        json.dump(data, f, ensure_ascii=False, indent=2)
        f.write("\n")


def main() -> None:
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    dry = "--dry" in sys.argv
    if not args:
        print("쓰는 법: python tools/fill_site.py <건물 id … | all> [--dry]")
        sys.exit(1)
    ids = list(FILLS) if args == ["all"] else args
    for bid in ids:
        if bid not in FILLS:
            print("모르는 지도: %s" % bid)
            sys.exit(1)
        fill(bid, dry)


if __name__ == "__main__":
    main()
