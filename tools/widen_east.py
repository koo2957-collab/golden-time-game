# -*- coding: utf-8 -*-
"""현장 지도 동쪽 넓히기 + 차량 진입 방향·배치 (2026-12-09 사용자 결정).

사용자:
  1. 차량이 위에서 내려오니 운전원이 잘 보이지 않는다 → 아래에서 위로 올라와 도착, 차 뒷부분이 오른쪽.
     = 지도 동쪽 끝에서 서쪽을 보고(heading [-1, 0]) 들어온다 (화면 오른쪽 아래 → 왼쪽 위).
  2. 차량이 뒷차에 너무 바짝 붙는다 → 차 사이 2m (gap_cells 4, 게임 설정값).
  3. 펌프차·물탱크차가 두 차로를 다 막으면 다른 차가 오도 가도 못한다 → 물탱크차는 펌프차 뒤 같은 차로.
     (SOP 200-3.1.1.1 후착대 배치 공간 고려, 200-3.1.2.1 선착대 퇴각로·특수차 진입에 장애가 없는 곳)
  지도 폭 36m 에 펌프차+물탱크차 한 줄(17m)과 후착대 대기 장소가 들어가지 않아 지도를 동쪽으로 넓혔다 (사용자 선택).

하는 일 (다시 돌려도 안전하다 — 이미 넓힌 지도·바꾼 시나리오는 건너뛴다):
  - 건물 지도(data/buildings): 폭 72 → 100. 모든 층 격자 줄 끝에 그 줄의 마지막 글자를 28개 이어 붙인다
    (동쪽 끝은 도로·보도·마당이 곧게 이어진다). 차도가 있는 층은 길 건너편 공터 x 60~99, y 52~66 을 포장('=')해
    후착대 대기 장소로 쓴다 (차는 도로 칸에만 설 수 있다). 건물·소화전 좌표는 그대로다.
    house_real_2f 는 동쪽이 남북 도로라 건너뛴다 (시나리오에서 쓰지 않음).
  - 시나리오(data/scenarios): 대기 장소 = 공터 두 줄 (y 56, 62, x_min 60), gap_cells 4.
    선착 차량 배치 선택지(approach)는 묶음(주택·상가·아파트·골목)마다 새 자리·방향·글.
  - 편성(data/units/squad_roster.json): 선착 펌프차·물탱크차·자동 배치 차는 서쪽을 본다, 물탱크차는 펌프차 뒤 같은 차로.
쓰는 법: python tools/widen_east.py [--dry]
"""
import glob
import io
import json
import os
import re
import sys

OLD_W = 72
NEW_W = 100
LOT = (60, NEW_W, 52, 67)  # x0, x1, y0, y1 (끝 제외) — 길 건너편 포장 공터
SKIP = ("house_real_2f.json",)
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WEST = [-1, 0]

STAGING_LANES = '[{"y": 56, "x_min": 60}, {"y": 62, "x_min": 60}]'
STAGING_NOTE = ("대기1단계 장소 (SOP 103-2.1) — 동쪽 길 건너 공터 두 줄 (2026-12-09 사용자: 도로 두 차로를 막지 않는다). "
                "후착 차량은 지도 동쪽 끝에서 서쪽을 보고 들어와 줄(y)의 x_min부터 2m 간격(gap_cells 4, 게임 설정값)으로 선다. "
                "자리가 없으면 진입로에서 기다린다")
STAGING_NAME = "동쪽 길 건너 공터"
APPROACH_TAIL = " 2026-12-09 사용자 결정: 동쪽에서 서쪽을 보고 들어온다(화면 아래 → 위, 차 뒤가 오른쪽), 물탱크차는 펌프차 뒤 같은 차로 — 두 차로를 다 막지 않는다 (200-3.1.1.1·3.1.2.1)."

# 묶음별 배치 선택지: id → (펌프차 [x, y, heading], 물탱크차 [x, y, heading], 바꿀 글 {name, text, feedback})
H = WEST
FAMILIES = {
    "house": {
        "front": ([20, 42, H], [39, 42, H], {
            "text": "펌프차를 A면 한가운데 앞에 세우고 물탱크차는 그 뒤에 둔다. 수관은 가장 짧지만 2층 창 화염 분출·유리 낙하 범위 안이고, 사다리차·후착대가 건물 앞에 설 자리가 없다."}),
        "corner": ([41, 42, H], [60, 42, H], {
            "name": "건물 모서리(D면 쪽) 소화전 옆, 물탱크차는 뒤에",
            "text": "건물에 닿기 전 동쪽 모서리 앞, 소화전 옆에 펌프차를 세우고 물탱크차는 같은 차로 뒤에 둔다. 낙하물 범위를 피하고, 건물 정면은 사다리차 자리로, 반대 차로는 다른 차가 지나가도록 비워 둔다.",
            "feedback": "피해 범위를 피하고 특수차 공간과 반대 차로를 남겼다 (200-3.1.1.1)"}),
        "past": ([9, 42, H], [28, 42, H], {
            "name": "건물을 지나 서쪽 끝",
            "text": "건물 앞을 지나 서쪽 끝에 펌프차를 세우고 물탱크차는 그 뒤에 둔다. 낙하물 범위는 피하지만 물탱크차가 건물 정면에 서서 사다리차 자리를 막고, 소화전(동쪽)에서 멀어 급수 수관이 길어진다.",
            "feedback": "건물을 지나쳐 물탱크차가 특수차 공간을 막고 소화전에서 멀어졌다 (200-3.1.1.1)"}),
    },
    "commercial": {
        "front": ([20, 42, H], [39, 42, H], {
            "text": "식당 정문 앞에 펌프차를, 그 뒤에 물탱크차를 세운다. 수관은 짧지만 2층 간판과 창 바로 아래라 낙하물·화염 위험이 크고 사다리차 자리를 막는다."}),
        "west": ([9, 42, H], [60, 42, H], {
            "name": "건물 서쪽 끝(비상구 쪽) 앞, 물탱크차는 뒤 소화전 옆",
            "text": "펌프차는 간판 범위를 벗어난 서쪽 끝 앞(비상구·계단 쪽)에, 물탱크차는 같은 차로 뒤쪽 소화전 옆에 세워 펌프차에 급수한다. 정면과 반대 차로는 비워 둔다.",
            "feedback": "낙하물 범위를 피하고 비상구·계단 쪽 접근과 정면 공간을 남겼다 (200-3.1.1.1·3.1.1.2)"}),
        "east": ([57, 42, H], [76, 42, H], {
            "name": "건물에 닿기 전 소화전 가까이",
            "text": "건물에 닿기 전 동쪽 소화전 가까이에 펌프차를, 그 뒤에 물탱크차를 세운다. 소화전 점령은 빠르지만 계단·비상구(서쪽)와 멀어 진입 수관이 길어진다.",
            "feedback": "소화전은 가까웠지만 계단 쪽 진입이 멀어졌다 (200-3.1.1.1)"}),
    },
    "apartment": {
        "front": ([30, 42, H], [49, 42, H], {
            "text": "공동현관 앞에 펌프차를, 그 뒤에 물탱크차를 세운다. 송수구·현관은 가깝지만 굴절·사다리차가 설 정면 자리를 막고 창 유리 낙하 범위에 가깝다."}),
        "far_lane": ([33, 48, H], [57, 48, H], {
            "name": "건너편 차로, 송수구 맞은편 (물탱크차는 뒤 소화전 쪽)",
            "text": "건너편 차로에 펌프차를 세우고 물탱크차는 같은 차로 뒤 소화전 맞은편에 둔다. 건물 앞 차로는 굴절차·후착대에 비워 둔다. 송수구까지 수관 한두 본이면 닿는다."}),
        "west": ([9, 42, H], [60, 42, H], {
            "text": "건물 서쪽 끝 앞에 펌프차를 세우고 물탱크차는 같은 차로 뒤 소화전 옆에 둔다. 낙하물 범위는 피하지만 송수구가 멀어 연결송수관을 쓰려면 차를 옮겨야 한다."}),
    },
    "alley": {
        "mouth": ([26, 42, H], [60, 42, H], {
            "text": "큰길 골목 입구 옆에 펌프차를 세우고 물탱크차는 같은 차로 뒤 소화전 옆에 둔다. 수관 2~3본으로 골목을 따라 들어간다. 수관은 길어지지만 골목이 비어 있어 후착대·구급차가 드나들 수 있고 펌프차는 언제든 움직일 수 있다."}),
        "alley_in": ([35, 14, [0, -1]], [60, 42, H], {
            "text": "펌프차를 골목 안 집 옆(D면)까지 넣고 물탱크차는 큰길 소화전 옆에 둔다. 수관은 짧지만 골목 끝에서 차를 돌릴 수 없어 후진으로만 나올 수 있고, 골목을 막아 다른 차량·구급차가 들어오지 못한다."}),
        "alley_deep": None,  # 두 차 모두 골목 안 (북쪽을 본다) — 그대로
    },
}
FAMILY_OF = {"tutorial_basics": "house", "sop214_1_day_living": "house", "sop214_2_night_upstairs": "house", "sop214_3_kitchen_lpg": "house",
             "sop212_1_commercial_kitchen": "commercial", "sop214_4_alley": "alley",
             "sop213_1_apartment_3f": "apartment", "sop213_2_apartment_night": "apartment", "sop213_3_15f_day_low": "apartment",
             "sop213_4_15f_night_mid": "apartment", "sop213_5_15f_winter_high": "apartment", "sop222_1_highrise_25f": "apartment"}


def read(path):
    with io.open(path, encoding="utf-8") as f:
        return f.read()


def write(path, text):
    with io.open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)


def jstr(s):
    return json.dumps(s, ensure_ascii=False)


def widen_building_text(text):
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
        assert all(len(v) == OLD_W for v in vals), "폭이 %d 이 아닌 줄" % OLD_W
        is_ground = (not ground_done) and any("=" in v for v in vals)
        new = [v + v[-1] * (NEW_W - OLD_W) for v in vals]
        if is_ground:
            ground_done = True
            x0, x1, y0, y1 = LOT
            for y in range(y0, y1):
                seg = new[y][x0:x1]
                assert set(seg) <= {"-", ",", "="}, "공터 자리에 다른 것: y=%d %r" % (y, seg)
                new[y] = new[y][:x0] + "=" * (x1 - x0) + new[y][x1:]
        for k, v in enumerate(new):
            out.append(indent + json.dumps(v, ensure_ascii=False) + ("," if k < len(new) - 1 else ""))
    text = "\n".join(out)
    return re.sub(r'("width"\s*:\s*)%d\b' % OLD_W, r"\g<1>%d" % NEW_W, text, count=1)


def _vehicles_json(pump, tanker):
    return '"vehicles": [{"spawn": [%d, %d], "heading": [%d, %d]}, {"spawn": [%d, %d], "heading": [%d, %d]}]' % (
        pump[0], pump[1], pump[2][0], pump[2][1], tanker[0], tanker[1], tanker[2][0], tanker[2][1])


def fix_scenario_text(text, name):
    # 대기 장소: 공터 두 줄, 2m 간격
    m = re.search(r'"staging"\s*:\s*\{', text)
    if m:
        depth, j = 1, m.end()
        while depth > 0:
            depth += {"{": 1, "}": -1}.get(text[j], 0)
            j += 1
        block = text[m.start():j]
        nb = re.sub(r'"lanes"\s*:\s*\[[^\]]*\]', '"lanes": ' + STAGING_LANES, block)
        nb = re.sub(r'"gap_cells"\s*:\s*[\d.]+', '"gap_cells": 4', nb)
        nb = re.sub(r'("note"\s*:\s*)"(?:[^"\\]|\\.)*"', lambda mm: mm.group(1) + jstr(STAGING_NOTE), nb, count=1)
        nb = re.sub(r'("name"\s*:\s*)"도로 동쪽"', lambda mm: mm.group(1) + jstr(STAGING_NAME), nb, count=1)
        text = text[:m.start()] + nb + text[j:]
    text = text.replace("대기1단계 장소는 도로 동쪽입니다.", "대기1단계 장소는 동쪽 길 건너 공터입니다.")
    # 선착 차량 배치 선택지
    fam = FAMILIES.get(FAMILY_OF.get(name, ""))
    if fam is None:
        return text
    a = text.find('"approach"')
    assert a >= 0, name
    if APPROACH_TAIL.strip() not in text:
        text = re.sub(r'("approach"\s*:\s*\{\s*"note"\s*:\s*")((?:[^"\\]|\\.)*)"', lambda mm: mm.group(1) + mm.group(2) + APPROACH_TAIL + '"', text, count=1)
    for oid, spec in fam.items():
        if spec is None:
            continue
        start = text.find('"id": "%s"' % oid, a)
        assert start >= 0, (name, oid)
        nxt = text.find('"id": "', start + 5)
        end = nxt if nxt >= 0 else len(text)
        seg = text[start:end]
        pump, tanker, texts = spec
        seg2, n = re.subn(r'"vehicles"\s*:\s*\[(?:\s*\{[^{}]*\}\s*,?)*\s*\]', _vehicles_json(pump, tanker), seg, count=1)
        assert n == 1, (name, oid, "vehicles")
        for key, val in texts.items():
            seg2, n = re.subn(r'("%s"\s*:\s*)"(?:[^"\\]|\\.)*"' % key, lambda mm: mm.group(1) + jstr(val), seg2, count=1)
            assert n == 1, (name, oid, key)
        text = text[:start] + seg2 + text[end:]
    return text


def fix_roster_text(text):
    # 선착 펌프차·물탱크차는 서쪽을 보고, 물탱크차는 펌프차 뒤(동쪽) 같은 차로 2m. 자동 배치 차(구조공작차)도 서쪽
    text = text.replace('{"type": "펌프차", "spawn": [10, 42], "heading": [1, 0]', '{"type": "펌프차", "spawn": [10, 42], "heading": [-1, 0]')
    text = text.replace('{"type": "물탱크차", "spawn": [26, 42], "heading": [1, 0]', '{"type": "물탱크차", "spawn": [29, 42], "heading": [-1, 0]')
    text = text.replace('"spawn": "auto", "heading": [1, 0]', '"spawn": "auto", "heading": [-1, 0]')
    return text


def main():
    dry = "--dry" in sys.argv
    for path in sorted(glob.glob(os.path.join(ROOT, "data", "buildings", "*.json"))):
        base = os.path.basename(path)
        text = read(path)
        b = json.loads(text)
        if base in SKIP or b.get("width") != OLD_W:
            print("건너뜀(건물):", base)
            continue
        new = widen_building_text(text)
        nb = json.loads(new)
        floors = nb["floors"] if isinstance(nb["floors"], list) else [nb["floors"]]
        assert nb["width"] == NEW_W and all(len(r) == NEW_W for f in floors for r in f["grid"]), base
        print("%s: 폭 %d → %d, 공터 포장" % (base, OLD_W, NEW_W))
        if not dry:
            write(path, new)
    for path in sorted(glob.glob(os.path.join(ROOT, "data", "scenarios", "*.json"))):
        base = os.path.basename(path)
        text = read(path)
        if STAGING_NOTE in text:
            print("건너뜀(시나리오, 이미 바꿈):", base)
            continue
        new = fix_scenario_text(text, base[:-5])
        json.loads(new)
        print("시나리오:", base)
        if not dry:
            write(path, new)
    path = os.path.join(ROOT, "data", "units", "squad_roster.json")
    new = fix_roster_text(read(path))
    json.loads(new)
    if not dry:
        write(path, new)


if __name__ == "__main__":
    main()
