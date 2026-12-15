# -*- coding: utf-8 -*-
"""15층·25층 아파트 건물 파일 만들기 (2026-12-15 사용자 결정: 요즘 4베이 평면 — docs/plans/apartment_4bay.png).

평면은 tools/plan_apartment_4bay.py 하나에만 적는다. 이 도구가 그 평면을 지도 위(BX, BY)에 놓고
1층 땅·둘레·승강기·방화문·방수구·세대 자리를 맞춰 data/buildings/ 의 apartment_15f.json·highrise_25f.json 을 다시 쓴다 (아래 BUILDINGS).
집기 세트(data/furnishings/apartment_b.json)의 '일반'도 평면의 가구에서 만든다 — 나머지 세트는 아래 SETS.
다시 돌려도 같은 파일이 나온다.
쓰는 법: python tools/make_apartment_4bay.py
"""
import io
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import plan_apartment_4bay as plan

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FURNISH = os.path.join(ROOT, "data", "furnishings", "apartment_b.json")
VARIANT = os.path.join(ROOT, "data", "unit_variants", "apartment_b.json")
BX, BY = 6, 4            # 평면의 (0, 0) 이 놓이는 지도 칸
MW, MH, YARD = 100, 79, 83  # 지도 크기, 마당이 끝나는 열 (그 동쪽은 이웃 건물·주차장 그림)
# 건물마다 다른 것: 층수, 도면과 실제가 다른 세대 {층: 덧붙임}
BUILDINGS = {
    "apartment_15f": {"floors": 15, "diffs": {8: "도면에는 거실과 발코니 사이 벽이 있지만 실제로는 터져 있다", 13: "도면과 달리 터져 있다"}},
    "highrise_25f": {"floors": 25, "diffs": {18: "도면에는 거실과 발코니 사이 벽이 있지만 실제로는 터져 있다"}},
}
UX, UY = 1, plan.Y0 + 1  # 01호 안쪽 왼쪽 위 (평면 칸)
UW, UH = 29, 16          # 세대 안쪽 크기 (칸)

# 집기마다 통과·잔불·숨는 곳 (apartment_a 와 같은 값 — 게임 설정값)
TRAITS = {
    "소파": {"pass": "slow", "ember": 1.5, "hide": 0.5}, "침대": {"pass": "slow", "ember": 2.0, "hide": 1.0},
    "장롱": {"pass": "block", "ember": 1.3, "hide": 1.5}, "책장": {"pass": "block", "ember": 1.3},
    "조리대": {"pass": "block", "ember": 1.2}, "탁자": {"pass": "slow"}, "식탁": {"pass": "slow"},
    "책상": {"pass": "slow"}, "요·이불": {"pass": "slow", "ember": 2.0, "hide": 1.5},
}
FIXED = ["변기", "세면대", "조리대", "냉장고"]


def item(name, material, rect, **kw):
    return {"name": name, "material": material, "rect": rect, **(kw or TRAITS.get(name, {"pass": "block"}))}


def furnish_sets():
    """세대 안쪽 왼쪽 위가 (0, 0). 평면의 가구 좌표에서 벽 한 칸을 뺀다."""
    base = [item(n, m, [x - 1, y - 1, w, h]) for n, m, (x, y, w, h) in plan.FURN]
    fixed = [i for i in base if i["name"] in FIXED]
    return {
        "일반": {"label": "일반 가정", "items": base},
        "노인1인": {"label": "노인 1인 가구", "items": fixed + [
            item("요·이불", "침대", [0, 8, 3, 3]), item("장롱", "목재가구", [4, 0, 3, 1]), item("거실장", "목재가구", [16, 10, 1, 4]),
            item("탁자", "목재가구", [11, 11, 2, 2]), item("소파", "소파", [8, 10, 2, 4]), item("식탁", "목재가구", [11, 5, 3, 2]),
            item("신발장", "목재가구", [22, 1, 1, 3])]},
        "짐많음": {"label": "짐이 많이 쌓인 세대", "items": base + [
            item("짐 더미", "적재물", [12, 14, 3, 2], **{"pass": "block", "ember": 2.5, "hide": 0.5}),
            item("옷 더미", "적재물", [0, 11, 2, 2], **{"pass": "block", "ember": 2.5}),
            item("상자 더미", "적재물", [18, 13, 2, 3], **{"pass": "block", "ember": 2.0}),
            item("상자 더미", "적재물", [24, 13, 2, 3], **{"pass": "block", "ember": 2.0}),
            item("현관 짐", "적재물", [24, 1, 1, 3], **{"pass": "slow", "ember": 2.0})]},
        "공실": {"label": "공실·이사 중", "items": fixed + [item("이삿짐 상자", "적재물", [12, 10, 2, 2], **{"pass": "block", "ember": 1.5})]},
        "리모델링": {"label": "리모델링 중 (자재 적치)", "items": fixed + [
            item("합판 더미", "목재가구", [10, 10, 4, 2], **{"pass": "block", "ember": 2.5}),
            item("단열재 더미", "방음재", [2, 9, 3, 2], **{"pass": "block", "ember": 2.0}),
            item("자재 포대", "적재물", [19, 13, 3, 2], **{"pass": "block", "ember": 1.5})]},
    }


EXTEND = [[x, 13] for x in range(8, 17)]  # 거실 앞 발코니 벽이 있던 줄
VARIANTS = {
    "표준": {"label": "표준 평면"},
    "발코니확장": {"label": "발코니 확장", "plan_wall": EXTEND, "note": "도면에는 거실과 발코니 사이 벽이 있지만 실제로는 터져 있다"},
    "현관잠김": {"label": "현관문 잠김", "door": "locked"},
    "도어체크": {"label": "도어체크 걸림", "door": "door_check", "note": "안에 사람이 있다는 단서"},
    "피난막힘": {"label": "대피공간에 쌓아 둔 짐", "evac_blocked": {"name": "발코니 짐", "material": "적재물", "rect": [5, 14, 2, 2], "pass": "block", "ember": 2.0}},
}


def at(rect):
    return [rect[0] + BX, rect[1] + BY, rect[2], rect[3]]


def ground():
    rows = []
    for y in range(MH):
        if y < 50:
            rows.append([","] * YARD + [" "] * (MW - YARD))
        elif y < 53:
            rows.append(["-"] * MW)
        elif y < 65:
            rows.append(["="] * MW)
        else:
            rows.append(["," if y == 68 else "-"] * 60 + ["="] * (MW - 60))
    return rows


def floors(count):
    out = []
    for lv in range(1, count + 1):
        grid, rooms, furn = plan.build(lv)
        plan.check(grid, rooms, furn)
        rows = ground() if lv == 1 else [[" "] * MW for _ in range(MH)]
        for y, r in enumerate(grid):
            for x, c in enumerate(r):
                if c != " ":
                    rows[BY + y][BX + x] = c
        rs = []
        for rid, name, rect in rooms:
            unit = rid[:2] if rid[:2] in ("01", "02") else ""
            room = {"id": "%dF_%s" % (lv, rid), "name": "%d%s호 %s" % (lv, unit, name) if unit else name, "rect": at(rect)}
            if rid in ("stair", "corridor", "lobby"):
                room["lining"] = "불연"
            rs.append(room)
        out.append({"level": lv, "name": "%d층" % lv, "grid": ["".join(r) for r in rows], "rooms": rs,
                    "furniture": [{"name": n, "material": m, "rect": at(r)} for n, m, r in furn]})
    return out


def building(b, spec):
    b.update({"width": MW, "height": MH, "structures": [{"id": "main", "name": "아파트", "rect": at([0, 0, plan.W, plan.H])}]})
    b["hydrants"] = [[66, 51]]
    b["standpipe"].update({
        "note": "연결송수관 (SOP 200-3.3.1, 213-1.3). 펌프차가 송수구에 연결하면 층마다 공용복도 방수구에서 수관을 연장할 수 있다",
        "fdc": [39, 49], "outlets": [[BX + 25, BY + 8, lv] for lv in range(1, spec["floors"] + 1)]})
    b["indoor_hydrant"]["note"] = "옥내소화전 (SOP 235, 소방시설: 층마다 공용복도 소화전함). 송수구 연결 없이 건물 수조 물로 방수구 수관을 쓸 수 있다. 수조가 바닥나면 송수구에 펌프차를 연결해야 한다"
    b["fire_doors"] = [[BX + 24, BY + plan.Y0], [BX + 36, BY + plan.Y0], [BX + 23, BY + 7], [BX + 24, BY + 7]]
    b["elevator"] = {"name": "비상용승강기", "cell": [BX + 28, BY + 8], "per_floor_s": 2.0, "door_s": 10.0,
                     "note": "공용복도 승강장 (SOP 222-2.5: 안전하다고 판명되면 화재층 2개층 아래까지만, 그 위는 계단). 두 대 가운데 한 대. 시간은 게임 설정값(검수 필요)"}
    b["plan_office"]["cell"] = [74, 30]
    cells = [[BX + UX + x, BY + UY + y] for x, y in EXTEND]
    b["plan_diffs"] = [{"level": lv, "cells": cells, "plan": "wall", "note": "%d01호 발코니 확장 — %s" % (lv, n)} for lv, n in spec["diffs"].items()]
    b["legend"] = {" ": "빈 공간", ",": "마당", "=": "차도", "-": "보도", ".": "실내 바닥", "#": "벽", "D": "문", "W": "창", "S": "계단",
                   "O": "문짝 없는 통로", "E": "승강기 문", "V": "승강로·배관 샤프트"}
    b["roster_shift"] = [0, 13]
    b["units"] = {
        "note": "세대 (기획안 4-2-1, P2-2): 같은 동 틀 + 세대마다 변형·집기 세트. rect는 세대 범위, mirror는 타입 B를 좌우로 뒤집음. 층마다 이름은 <층><id>호. 1층은 세대가 없다 (주민공동시설·현관홀·경로당)",
        "type": "apartment_b", "furnishings": "res://data/furnishings/apartment_b.json", "variants": "res://data/unit_variants/apartment_b.json",
        "list": [{"id": "01", "rect": [BX + UX, BY + UY, UW, UH]}, {"id": "02", "rect": [BX + plan.W - UX - UW, BY + UY, UW, UH], "mirror": True}]}
    b["floors"] = floors(spec["floors"])
    b["surroundings"] = {"source": "게임 설정값", "items": [
        {"kind": "house", "name": "이웃 건물", "rect": [84, 3, 15, 26], "floors": 5, "roof": "stair", "fill": True},
        {"kind": "parking", "name": "주차장", "rect": [84, 32, 15, 10], "fill": True},
        {"kind": "park", "name": "잔디", "rect": [83, 45, 17, 5], "trees": [[87, 47], [95, 47]], "fill": True},
        {"kind": "zone", "id": "command_post", "name": "현장지휘소 자리", "rect": [4, 70, 14, 8], "fill": True},
        {"kind": "zone", "id": "ems", "name": "구급차·환자 자리", "rect": [22, 70, 30, 8], "fill": True}] + [
        {"kind": "lamp", "name": "가로등", "rect": [x, 65, 1, 1], "dir": 0, "fill": True} for x in (6, 26, 46)]}
    b["source_plan"] = "tools/plan_apartment_4bay.py → tools/make_apartment_4bay.py (2026-12-15 사용자 결정: 큰방·거실·작은방1·작은방2, 뒤쪽 공용복도·계단실·승강기). 손으로 고치지 않는다. 치수·시설 위치는 게임 설정값"
    return b


def write(path, text):
    with io.open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)


def main():
    for name, spec in BUILDINGS.items():
        path = os.path.join(ROOT, "data", "buildings", name + ".json")
        with io.open(path, encoding="utf-8") as f:
            b = json.load(f)
        write(path, json.dumps(building(b, spec), ensure_ascii=False, indent=2) + "\n")
        print("%s %d×%d, 층 %d" % (name, b["width"], b["height"], len(b["floors"])))
    line = lambda o: json.dumps(o, ensure_ascii=False)
    out = ['{', '  "note": %s,' % line("아파트 세대 타입 B(4베이 — 왼쪽부터 큰방·거실·작은방1·작은방2, 현관은 북쪽) 집기 세트. 왼쪽 세대 안쪽 왼쪽 위가 0,0, 오른쪽 세대는 좌우를 뒤집어 쓴다. pass·ember·hide 의 뜻은 apartment_a 와 같다. tools/make_apartment_4bay.py 가 만든다 — 직접 고치지 않는다."),
           '  "source": %s,' % line("게임 설정값 (기획안 4-2-1, 화재1 260쪽, SOP 202 4.1~4.2)"),
           '  "pass_weight": %s,' % line({"walk": 1.0, "slow": 2.0, "block": 4.0}), '  "sets": {']
    sets = furnish_sets()
    for k, (name, s) in enumerate(sets.items()):
        out += ['    %s: {' % line(name), '      "label": %s,' % line(s["label"]), '      "items": [']
        out += ["        %s%s" % (line(i), "," if j < len(s["items"]) - 1 else "") for j, i in enumerate(s["items"])]
        out += ['      ]', '    }%s' % ("," if k < len(sets) - 1 else "")]
        blocked = [i["rect"] for i in s["items"]]
        for x, y, w, h in blocked:
            assert 0 <= x and x + w <= UW and 0 <= y and y + h <= UH, (name, x, y, w, h)
        grid, rooms, _ = plan.build(3)
        plan.check(grid, rooms, [("", "", [UX + x, UY + y, w, h]) for x, y, w, h in blocked])
    write(FURNISH, "\n".join(out + ['  }', '}']) + "\n")
    out = ['{', '  "note": %s,' % line("아파트 세대 타입 B 변형. 표준 평면에 대한 차이로 적는다 (세대 안쪽 왼쪽 위 0,0). 항목의 뜻은 apartment_a 와 같다. 대피공간은 2025년판 SOP에 없는 게임 설정값이다. tools/make_apartment_4bay.py 가 만든다."),
           '  "source": %s,' % line("게임 설정값 (기획안 4-2-1)"), '  "variants": {']
    out += ["    %s: %s%s" % (line(n), line(v), "," if k < len(VARIANTS) - 1 else "") for k, (n, v) in enumerate(VARIANTS.items())]
    write(VARIANT, "\n".join(out + ['  }', '}']) + "\n")


if __name__ == "__main__":
    main()
