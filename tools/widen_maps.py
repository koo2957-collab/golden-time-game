# -*- coding: utf-8 -*-
"""현장 지도 넓히기 (2026-12-07 사용자 결정 — 지도 A안).

72×40 건물 지도를 72×72 정사각형으로 늘린다.
  - 건물 앞마당: 첫 보도('-') 줄 바로 앞에 마당 줄 INSERT 개를 끼운다 (바로 위 줄을 복사 — 골목 '=' 열도 그대로 이어진다).
    차량이 건물에서 6m 떨어져 대원 활동이 보이고, 차량 배치·소화전 점령 공간이 생긴다.
  - 차도 건너편: 맨 아래에 APPEND 줄을 덧붙인다 (맞은편 보도 SIDEWALK 줄 + 공터 ',').
  - 좌표 이동: 끼운 자리 아래(y >= 끼운 자리)의 좌표에 +INSERT.
    건물 hydrants, 시나리오 spawn·pos·staging lanes y, 편성(data/units) 차량·대원 spawn.
손으로 맞춘 JSON 서식을 지키려고 글자에서 바꾼다 (격자 줄은 한 줄에 하나씩 있다).
이미 height 가 TARGET 인 지도는 건너뛴다 (house_real_2f 등). 다시 돌려도 안전하다.
쓰는 법: python tools/widen_maps.py [--dry]
"""
import glob
import io
import json
import os
import re
import sys

INSERT = 12
APPEND = 20
SIDEWALK = 3
TARGET = 72
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PAIR = r"\[(\s*)(\d+)(\s*,\s*)(\d+)(\s*)\]"


def read(path):
    with io.open(path, encoding="utf-8") as f:
        return f.read()


def write(path, text):
    with io.open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)


def insert_row(b):
    """차도가 있는 층(보통 1층)에서 첫 보도 줄"""
    floors = b["floors"] if isinstance(b["floors"], list) else [b["floors"]]
    for f in floors:
        if any("=" in r for r in f["grid"]):
            for y, r in enumerate(f["grid"]):
                if "-" in r:
                    return y, r
    return -1, ""


def shift_pairs(text, at, key_re):
    """key_re 뒤의 [x, y] 좌표에서 y >= at 이면 +INSERT (서식은 그대로)"""
    def fix(m):
        y = int(m.group(5))
        if y >= at:
            y += INSERT
        return "%s[%s%s%s%d%s]" % (m.group(1), m.group(2), m.group(3), m.group(4), y, m.group(6))
    return re.sub(r"(%s\s*:\s*)%s" % (key_re, PAIR), fix, text)


def widen_building_text(text, at, side_row):
    lines = text.split("\n")
    out = []
    i = 0
    ground_done = False
    while i < len(lines):
        line = lines[i]
        out.append(line)
        i += 1
        if not re.search(r'"grid"\s*:\s*\[\s*$', line):
            continue
        rows = []
        while not re.match(r"\s*\]", lines[i]):
            rows.append(lines[i])
            i += 1
        indent = re.match(r"\s*", rows[0]).group(0)
        vals = [json.loads(r.strip().rstrip(",")) for r in rows]
        is_ground = (not ground_done) and any("=" in v for v in vals)
        new = vals[:at] + [vals[at - 1]] * INSERT + vals[at:]
        if is_ground:
            ground_done = True
            for k in range(APPEND):
                ch = "-" if k < SIDEWALK else ","
                new.append("".join("=" if side_row[x] == "=" else ch for x in range(len(side_row))))
        else:
            new += [vals[-1]] * APPEND
        for k, v in enumerate(new):
            out.append(indent + json.dumps(v, ensure_ascii=False) + ("," if k < len(new) - 1 else ""))
    text = "\n".join(out)
    text = re.sub(r'("height"\s*:\s*)40\b', r"\g<1>%d" % TARGET, text, count=1)
    # 소화전 목록 안의 좌표
    m = re.search(r'"hydrants"\s*:\s*\[', text)
    if m:
        depth, j = 1, m.end()
        while depth > 0:
            depth += {"[": 1, "]": -1}.get(text[j], 0)
            j += 1
        block = text[m.end():j]
        def fix(mm):
            y = int(mm.group(4))
            return "[%s%s%s%d%s]" % (mm.group(1), mm.group(2), mm.group(3), y + INSERT if y >= at else y, mm.group(5))
        text = text[:m.end()] + re.sub(PAIR, fix, block) + text[j:]
    return text


def widen_scenario_text(text, at):
    text = shift_pairs(text, at, r'"(?:spawn|pos)"')
    # 대기 차로 y
    m = re.search(r'"lanes"\s*:\s*\[', text)
    if m:
        j = text.index("]", m.end())
        block = re.sub(r'("y"\s*:\s*)(\d+)', lambda mm: "%s%d" % (mm.group(1), int(mm.group(2)) + (INSERT if int(mm.group(2)) >= at else 0)), text[m.end():j])
        text = text[:m.end()] + block + text[j:]
    return text


def main():
    dry = "--dry" in sys.argv
    rows = {}
    for path in sorted(glob.glob(os.path.join(ROOT, "data", "buildings", "*.json"))):
        text = read(path)
        b = json.loads(text)
        if b.get("height", 0) >= TARGET:
            print("건너뜀(이미 넓음):", os.path.basename(path))
            continue
        at, side = insert_row(b)
        if at < 0:
            raise SystemExit("보도 줄을 못 찾음: " + path)
        new = widen_building_text(text, at, side)
        nb = json.loads(new)
        floors = nb["floors"] if isinstance(nb["floors"], list) else [nb["floors"]]
        assert nb["height"] == TARGET and all(len(f["grid"]) == TARGET for f in floors), path
        rows["res://data/buildings/" + os.path.basename(path)] = at
        print("%s: %d줄 앞에 %d줄, 아래 %d줄 → %d×%d" % (os.path.basename(path), at, INSERT, APPEND, nb["width"], nb["height"]))
        if not dry:
            write(path, new)
    for path in sorted(glob.glob(os.path.join(ROOT, "data", "scenarios", "*.json"))):
        text = read(path)
        at = rows.get(json.loads(text).get("building", ""), -1)
        if at < 0:
            print("건너뜀(시나리오):", os.path.basename(path))
            continue
        new = widen_scenario_text(text, at)
        json.loads(new)
        if not dry:
            write(path, new)
    # 편성 spawn 은 단독주택 지도(house_2f) 기준. 대원은 건물 앞 마당(23줄)에 서 있다 → 차 곁으로 함께 옮긴다
    at = rows.get("res://data/buildings/house_2f.json", -1)
    if at >= 0:
        for name in ("squad_roster.json", "test_roster.json"):
            path = os.path.join(ROOT, "data", "units", name)
            new = shift_pairs(read(path), at - 2, r'"spawn"')
            json.loads(new)
            if not dry:
                write(path, new)


if __name__ == "__main__":
    main()
