# -*- coding: utf-8 -*-
"""현장 지도 둘레 넓히기 (2026-12-11 사용자 결정 — 지도 ③안: 앞은 그대로, 뒤·옆에 걸을 수 있는 띠 + 길 건너 꾸미기).

외부 화면을 돌리면(2026-12-11) 건물 뒤·옆도 보이는데, 예전 지도는 뒤가 1.5m라 지도 끝이 벽처럼 보였다.
  - 북쪽에 PAD_N 줄, 서쪽에 PAD_W 열을 덧붙이고 좌표를 모두 옮긴다 (x + PAD_W, y + PAD_N).
  - 1층 땅을 새로 칠한다 (LAYOUT): 뒷집('' = 빈 칸, 그림은 surroundings) · 뒷골목('-') · 담장(빈 칸, 문 틈) ·
    서쪽 옆집 · 길 건너 집 3채 · 현장지휘소 자리 · 구급차·환자 자리('-' 포장).
  - 건물 JSON에 surroundings(둘레 집·담장·자리 표시)를 넣는다. 지도 밖으로 나가는 그림 범위는 그림에만 쓴다.
  - 시나리오(SCENARIOS)의 칸 좌표(spawn·pos·door·cell·valve·stove·문 목록·대기 장소 줄)를 옮긴다. heading 은 방향이라 그대로.
건물 JSON은 json.dump(indent=2) 서식 그대로, 시나리오는 손으로 맞춘 서식을 지키려고 글자에서 바꾼다.
이미 surroundings 가 있는 지도는 건너뛴다 (다시 돌려도 안전).
쓰는 법: python tools/pad_site.py <건물 id> [--dry]
"""
import io
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# 지도마다: 덧붙일 줄·열, 새 좌표로 칠할 땅, 둘레 그림, 옮길 시나리오
SITES = {
    "house_2f": {
        "pad_n": 13,
        "pad_w": 8,
        "scenarios": ["sop214_1_day_living", "sop214_2_night_upstairs", "sop214_3_kitchen_lpg", "tutorial_basics"],
        # 새 좌표 [x, y, w, h] — 칠할 글자
        "paint": [
            [[0, 0, 999, 4], " "],      # 뒷집 (그림은 surroundings)
            [[0, 4, 999, 8], "-"],      # 뒷골목 4m (포장)
            [[8, 12, 12, 1], " "],      # 담장 (뒷문 쪽 틈 x 20~23)
            [[24, 12, 24, 1], " "],     # 담장 (옆집 뒤 틈 x 48~51)
            [[52, 12, 10, 1], " "],
            [[0, 13, 4, 22], " "],      # 서쪽 옆집
            [[0, 70, 20, 99], " "],     # 길 건너 집 1
            [[22, 77, 20, 99], " "],    # 길 건너 집 2
            [[44, 77, 22, 99], " "],    # 길 건너 집 3
            [[22, 68, 14, 8], "-"],     # 현장지휘소 자리 (포장)
            [[38, 68, 28, 8], "-"],     # 구급차·환자 자리 (포장)
        ],
        "surroundings": {
            "source": "게임 설정값",
            "note": "건물 둘레 (2026-12-11 사용자 결정 — 지도 ③안). 집·담장 칸은 지도에서 빈 칸(못 지나감)이고 그림은 이 목록으로 그린다. 지도 밖으로 나가는 범위는 그림에만 쓴다. 자리(zone)는 바닥 표시와 이름만 — 대원·차량이 자동으로 쓰는 것은 아직 없다",
            "items": [
                {"kind": "house", "name": "뒷집", "rect": [-6, -14, 30, 18], "floors": 2},
                {"kind": "house", "name": "뒷집", "rect": [24, -14, 34, 18], "floors": 2},
                {"kind": "house", "name": "뒷집", "rect": [58, -14, 26, 18], "floors": 3},
                {"kind": "house", "name": "뒷집", "rect": [84, -14, 30, 18], "floors": 2},
                {"kind": "house", "name": "서쪽 옆집", "rect": [-14, 13, 18, 22], "floors": 2},
                {"kind": "house", "name": "길 건너 집", "rect": [-6, 70, 26, 18], "floors": 2},
                {"kind": "house", "name": "길 건너 집", "rect": [22, 77, 20, 12], "floors": 1},
                {"kind": "house", "name": "길 건너 집", "rect": [44, 77, 22, 12], "floors": 2},
                {"kind": "fence", "rect": [8, 12, 12, 1]},
                {"kind": "fence", "rect": [24, 12, 24, 1]},
                {"kind": "fence", "rect": [52, 12, 10, 1]},
                {"kind": "zone", "id": "command_post", "name": "현장지휘소 자리", "rect": [22, 68, 14, 8]},
                {"kind": "zone", "id": "ems", "name": "구급차·환자 자리", "rect": [38, 68, 28, 8]},
            ],
        },
    },
}

# 시나리오에서 [x, y] 또는 [x, y, 층] 하나를 값으로 갖는 키
POINT_KEYS = ["spawn", "pos", "door", "cell", "valve", "stove", "facility", "panel", "refuge_cell", "window"]
# 점 목록을 값으로 갖는 키
LIST_KEYS = ["doors_locked", "doors_open"]
NUM = r"-?\d+"


def read(path):
    with io.open(path, encoding="utf-8") as f:
        return f.read()


def write(path, text):
    with io.open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)


def pad_building(b, cfg):
    n, w = cfg["pad_n"], cfg["pad_w"]
    for fl in b["floors"]:
        grid = fl["grid"]
        rows = [r[0] * w + r for r in grid]
        fill = rows[0][0]
        width = len(rows[0])
        fl["grid"] = [fill * width for _ in range(n)] + rows
        for key in ("rooms", "furniture"):
            for it in fl.get(key, []):
                it["rect"][0] += w
                it["rect"][1] += n
    b["width"] += w
    b["height"] += n
    for st in b.get("structures", []):
        st["rect"][0] += w
        st["rect"][1] += n
    b["hydrants"] = [[h[0] + w, h[1] + n] for h in b.get("hydrants", [])]
    # 1층(차도가 있는 층) 땅 칠하기
    for fl in b["floors"]:
        if not any("=" in r for r in fl["grid"]):
            continue
        rows = [list(r) for r in fl["grid"]]
        for rect, ch in cfg["paint"]:
            x0, y0, rw, rh = rect
            for y in range(max(0, y0), min(b["height"], y0 + rh)):
                for x in range(max(0, x0), min(b["width"], x0 + rw)):
                    rows[y][x] = ch
        fl["grid"] = ["".join(r) for r in rows]
    b["surroundings"] = cfg["surroundings"]
    # 편성 파일(data/units — 여러 지도가 같이 쓰는 예전 좌표)의 spawn 은 불러올 때 이만큼 옮긴다
    rs = b.get("roster_shift", [0, 0])
    b["roster_shift"] = [rs[0] + w, rs[1] + n]
    return b


def shift_scenario(text, n, w):
    def pt(m):
        vals = [int(v) for v in re.findall(NUM, m.group(2))]
        if len(vals) < 2:
            return m.group(0)
        vals[0] += w
        vals[1] += n
        inner = m.group(2)
        nums = iter(vals)
        inner = re.sub(NUM, lambda _: str(next(nums)), inner)
        return m.group(1) + "[" + inner + "]"
    key = "|".join(POINT_KEYS)
    text = re.sub(r'("(?:%s)"\s*:\s*)\[([^\[\]]*)\]' % key, pt, text)

    def lst(m):
        return m.group(1) + re.sub(r"\[([^\[\]]*)\]", lambda q: pt(re.match(r"()\[(.*)\]", q.group(0), re.S)), m.group(2))
    text = re.sub(r'("(?:%s)"\s*:\s*)(\[(?:[^\[\]]|\[[^\[\]]*\])*\])' % "|".join(LIST_KEYS), lst, text)
    # 대기 장소 줄
    text = re.sub(r'("y"\s*:\s*)(\d+)', lambda m: m.group(1) + str(int(m.group(2)) + n), text)
    text = re.sub(r'("x_min"\s*:\s*)(\d+)', lambda m: m.group(1) + str(int(m.group(2)) + w), text)
    return text


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    dry = "--dry" in sys.argv
    bid = args[0] if args else "house_2f"
    cfg = SITES[bid]
    path = os.path.join(ROOT, "data", "buildings", bid + ".json")
    b = json.loads(read(path))
    if "surroundings" in b:
        print("이미 넓힘:", bid)
        return
    b = pad_building(b, cfg)
    out = json.dumps(b, ensure_ascii=False, indent=2) + "\n"
    print("건물 %s → %d×%d" % (bid, b["width"], b["height"]))
    for sid in cfg["scenarios"]:
        sp = os.path.join(ROOT, "data", "scenarios", sid + ".json")
        t = read(sp)
        nt = shift_scenario(t, cfg["pad_n"], cfg["pad_w"])
        json.loads(nt)  # 깨지지 않았는지
        print("시나리오", sid, "바뀐 글자 수", sum(1 for a, c in zip(t, nt) if a != c))
        if not dry:
            write(sp, nt)
    if not dry:
        write(path, out)


if __name__ == "__main__":
    main()
