"""15층 아파트용 4베이 평면 (2026-12-15 사용자 결정: 큰방 - 거실·주방 - 작은방1 - 작은방2,
현관은 뒤쪽(북쪽), 그 뒤에 공용복도·계단실·승강기).

게임 데이터는 고치지 않는다. 격자(한 칸 0.5m)를 만들어 규칙을 점검하고
docs/plans/apartment_4bay.png (그림) 과 docs/plans/apartment_4bay.json (Blender·다음 단계용) 을 쓴다.
글자: # 벽 · . 바닥 · D 문 · W 창 · S 계단 · O 문짝 없는 통로 · E 승강기 문 · V 승강로
"""
import json
from collections import deque
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "docs" / "plans"
W, Y0, UH = 61, 11, 18  # 전체 폭(두 집이 가운데 벽 x=30 을 같이 쓴다), 세대가 시작하는 행, 세대 깊이
H = Y0 + UH

# 세대 A (01호, 서쪽). y 는 세대 북쪽 벽이 0 · 아래가 남쪽(도로) · [x, y, 폭, 깊이]
ROOMS = [
    ("bath1", "안방욕실", [1, 1, 3, 5]), ("dress", "드레스룸", [5, 1, 3, 5]), ("master", "큰방", [1, 7, 7, 7]),
    ("balcony", "발코니(대피공간)", [1, 15, 7, 2]), ("living", "거실·주방", [9, 1, 10, 16]), ("pantry", "팬트리", [19, 1, 3, 6]),
    ("entry", "현관", [23, 1, 3, 6]), ("bath2", "공용욕실", [27, 1, 3, 6]), ("hall", "안쪽 복도", [19, 8, 11, 2]),
    ("room1", "작은방1", [19, 11, 5, 6]), ("room2", "작은방2", [25, 11, 5, 6]),
]
FRONT = (24, 0)  # 현관문 (공용복도 쪽)
DOORS = [(4, 4), (6, 6), (8, 8), (4, 14), (5, 14), (20, 7), (24, 7), (28, 7), (20, 10), (26, 10), FRONT]
OPEN = [(18, 8), (18, 9)]
WINDOWS = [(0, 9), (0, 10), (0, 11), (12, 0), (13, 0), (14, 0)] + [(x, 17) for x in (2, 3, 4, 5, 6, 11, 12, 13, 14, 15, 20, 21, 22, 26, 27, 28)]
FURN = [
    ("침대", "침대", [1, 9, 4, 3]), ("책상", "목재가구", [7, 11, 1, 2]), ("장롱", "목재가구", [5, 1, 3, 1]), ("장롱", "목재가구", [7, 2, 1, 3]),
    ("변기", "설비", [1, 1, 1, 1]), ("세면대", "설비", [1, 3, 1, 1]), ("소파", "소파", [9, 11, 2, 4]), ("거실장", "목재가구", [17, 11, 1, 4]),
    ("탁자", "목재가구", [12, 12, 2, 2]), ("조리대", "주방", [9, 1, 7, 1]), ("냉장고", "설비", [17, 1, 1, 1]),
    ("조리대", "주방", [12, 3, 4, 1]), ("식탁", "목재가구", [12, 6, 3, 2]), ("선반", "목재가구", [19, 1, 3, 1]), ("선반", "목재가구", [19, 2, 1, 3]),
    ("신발장", "목재가구", [23, 2, 1, 3]), ("변기", "설비", [29, 1, 1, 1]), ("세면대", "설비", [29, 3, 1, 1]),
    ("책상", "목재가구", [21, 11, 3, 1]), ("책장", "목재가구", [23, 13, 1, 3]), ("장롱", "목재가구", [28, 11, 2, 1]), ("침대", "침대", [28, 13, 2, 4]),
]
# 공용부 (전체 좌표)
STAIR, CORR, LIFTS = [22, 1, 4, 6], [22, 8, 17, 3], [[27, 1, 3, 6], [31, 1, 3, 6]]
PIPES = [35, 1, 4, 6]  # 전기·배관 샤프트
COLORS = {"침대": (214, 190, 160), "소파": (120, 130, 145), "목재가구": (190, 160, 120), "주방": (150, 165, 160), "설비": (170, 195, 205)}


def build(level=3):
    g = [["#"] * W for _ in range(H)]
    for y in range(Y0):  # 공용부 양옆은 건물 밖
        for x in range(W):
            if x < 21 or x > 39:
                g[y][x] = " "
    rooms, furn = [], []

    def area(r, c="."):
        for yy in range(r[1], r[1] + r[3]):
            for xx in range(r[0], r[0] + r[2]):
                g[yy][xx] = c

    def put(cells, c):
        for x, y in cells:
            assert g[y][x] == "#", (x, y, c, g[y][x])
            g[y][x] = c

    area(STAIR); area([STAIR[0], 1, 4, 5], "S"); rooms.append(("stair", "계단실", STAIR))
    area(CORR); rooms.append(("corridor", "공용복도", CORR))
    put([(23, 7), (24, 7)], "D")  # 계단실 방화문
    for x, y, w, h in LIFTS:
        area([x, y, w, h], "V"); put([(x, 7), (x + 1, 7), (x + 2, 7)], "E")
    area(PIPES, "V")
    put([(23, 0), (24, 0), (21, 9), (39, 9)], "W")  # 계단실·공용복도 창 (배연)
    if level == 1:
        for rid, name, r in (("common1", "주민공동시설", [1, Y0 + 1, 26, 16]), ("lobby", "현관홀", [28, Y0, 5, 17]), ("common2", "경로당", [34, Y0 + 1, 26, 16])):
            area(r if rid != "lobby" else [28, Y0 + 1, 5, 16]); rooms.append((rid, name, r))
        furn += [("회의탁자", "목재가구", [5, 18, 6, 3]), ("책장", "목재가구", [1, 13, 1, 6]), ("소파", "소파", [18, 23, 6, 2]), ("탁자", "목재가구", [19, 20, 4, 2]),
                 ("조리대", "주방", [54, 12, 6, 1]), ("탁자", "목재가구", [46, 18, 4, 2]), ("소파", "소파", [45, 22, 6, 2]), ("거실장", "목재가구", [46, 13, 4, 1])]
        put([(x, Y0) for x in range(28, 33)], "O")
        put([(29, H - 1), (30, H - 1), (31, H - 1), (27, Y0 + 8), (33, Y0 + 8)], "D")
        put([(x, H - 1) for x in (4, 5, 6, 12, 13, 14, 20, 21, 22, 38, 39, 40, 46, 47, 48, 54, 55, 56)], "W")
        return ["".join(r) for r in g], rooms, furn
    for uid, mir in (("01", False), ("02", True)):
        fx = (lambda x, w=1: W - x - w) if mir else (lambda x, w=1: x)
        for rid, name, (x, y, w, h) in ROOMS:
            r = [fx(x, w), Y0 + y, w, h]
            area(r if rid != "living" else [fx(x, w - 1), Y0 + y, w - 1, h]); rooms.append((f"{uid}_{rid}", name, r))
        for cells, c in ((DOORS, "D"), (WINDOWS, "W"), (OPEN, "O")):
            put([(fx(x), Y0 + y) for x, y in cells], c)
        furn += [(n, m, [fx(x, w), Y0 + y, w, h]) for n, m, (x, y, w, h) in FURN]
    return ["".join(r) for r in g], rooms, furn


def check(g, rooms, furn):
    """모든 방에 걸어서 닿는지, 문·통로·창이 양쪽 방(또는 바깥)에 바르게 걸리는지, 가구가 문을 막지 않는지."""
    at = {(x, y): rid for rid, _, (rx, ry, rw, rh) in rooms for y in range(ry, ry + rh) for x in range(rx, rx + rw) if g[y][x] in ".S"}
    block = {(x, y) for n, m, (fx, fy, fw, fh) in furn for y in range(fy, fy + fh) for x in range(fx, fx + fw)}
    assert all(g[y][x] == "." for x, y in block), "가구가 바닥 밖"
    near = lambda x, y: ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1))
    start = (STAIR[0] + 1, STAIR[1] + 5)
    seen, q = {start}, deque([start])
    while q:
        for n in near(*q.popleft()):
            if 0 <= n[0] < W and 0 <= n[1] < H and n not in seen and n not in block and g[n[1]][n[0]] in ".SDO":
                seen.add(n); q.append(n)
    miss = [r[0] for r in rooms if not any(at.get(c) == r[0] for c in seen)]
    assert not miss, miss
    shut = [c for c in at if c not in seen and c not in block]
    assert not shut, f"가구에 갇힌 칸 {shut}"
    for y in range(H):
        for x in range(W):
            if g[y][x] in "DWO":
                s = {at.get(c, "밖" if not (0 <= c[0] < W and 0 <= c[1] < H) or g[c[1]][c[0]] == " " else None) for c in near(x, y)} - {None}
                assert len(s) == 2, (x, y, g[y][x], s)
                assert g[y][x] == "W" or not any(c in block for c in near(x, y)), (x, y, "문 앞 가구")


def draw(floors):
    S, MX, TOP = 27, 50, 70
    GAP = 100
    im = Image.new("RGB", (W * S + MX * 2, TOP + (H * S + GAP) * len(floors) + 10), (250, 250, 248))
    d = ImageDraw.Draw(im)
    font = lambda n, b=True: ImageFont.truetype("malgunbd.ttf" if b else "malgun.ttf", n)
    fill = {".": (238, 230, 216), "#": (38, 40, 44), "D": (196, 120, 60), "W": (120, 185, 225), "O": (250, 214, 90), "S": (200, 204, 212), "E": (225, 80, 70), "V": (96, 102, 112)}
    oy = TOP
    for title, (g, rooms, furn) in floors:
        ox = MX
        d.text((MX, oy - 48), title, font=font(26), fill=(20, 30, 45))
        tint = {}
        for rid, _, (x, y, w, h) in rooms:
            c = (205, 222, 230) if "bath" in rid or "balcony" in rid else (226, 228, 233) if rid in ("stair", "corridor", "lobby") else (226, 219, 203) if any(k in rid for k in ("entry", "pantry", "dress")) else None
            tint |= {(xx, yy): c for yy in range(y, y + h) for xx in range(x, x + w) if c}
        for y, r in enumerate(g):
            for x, c in enumerate(r):
                if c == " ":
                    continue
                col = tint.get((x, y), fill["."]) if c == "." else fill[c]
                d.rectangle([ox + x * S, oy + y * S, ox + x * S + S - 1, oy + y * S + S - 1], fill=col)
                if c == "S":
                    d.line([ox + x * S, oy + y * S, ox + x * S + S, oy + y * S], fill=(110, 115, 125), width=2)
        for x, y, w, h in LIFTS:
            d.rectangle([ox + x * S + 5, oy + y * S + 5, ox + (x + w) * S - 6, oy + (y + h) * S - 6], outline=(220, 224, 230), width=2)
            d.text((ox + (x + w / 2) * S, oy + (y + h / 2) * S), "승강기", font=font(17), fill="white", anchor="mm")
        d.text((ox + 37 * S, oy + 4 * S), "전기·배관\n샤프트", font=font(15), fill=(200, 205, 212), anchor="mm", align="center")
        for n, m, (x, y, w, h) in furn:
            d.rounded_rectangle([ox + x * S + 2, oy + y * S + 2, ox + (x + w) * S - 3, oy + (y + h) * S - 3], 4, fill=COLORS[m], outline=(140, 130, 115))
        for rid, name, (x, y, w, h) in rooms:
            cy = y + (5 if "master" not in rid and h == 6 and w == 3 else h / 2)
            cy = y + 9 if "living" in rid else y + 1 if "master" in rid else cy
            n = 14 if w <= 3 else 18
            one = any(k in rid for k in ("living", "balcony", "hall", "corridor", "stair", "lobby"))
            t = name if any(k in rid for k in ("balcony", "stair", "lobby")) else f"{name}{'  ' if one else chr(10)}{w * .5:g}×{h * .5:g}m"
            d.multiline_text((ox + (x + w / 2) * S, oy + cy * S), t, font=font(n), fill=(20, 30, 45), anchor="mm", align="center", stroke_width=3, stroke_fill=(250, 248, 242))
        if "1층" not in title:
            d.text((ox + 8 * S, oy + 5 * S), "01호", font=font(24), fill=(170, 70, 30), anchor="mm")
            d.text((ox + 52 * S, oy + 5 * S), "02호 (좌우를 뒤집은 같은 집)", font=font(24), fill=(170, 70, 30), anchor="mm")
            lx, ly = ox, oy + 7.2 * S
            for c, t in ((fill["D"], "문"), (fill["E"], "승강기 문"), (fill["W"], "창"), (fill["O"], "문짝 없는 통로")):
                d.rectangle([lx, ly, lx + 22, ly + 22], fill=c); d.text((lx + 28, ly + 11), t, font=font(16, False), fill=(30, 40, 55), anchor="lm"); lx += 60 + len(t) * 15
        else:
            d.text((ox + 30.5 * S, oy + (H - 2.2) * S), "공동현관", font=font(18), fill=(170, 70, 30), anchor="mm", stroke_width=3, stroke_fill="white")
        d.text((ox + W * S / 2, oy + H * S + 6), "▼ 남쪽 (도로·차량 쪽)", font=font(17), fill=(60, 70, 85), anchor="ma")
        oy += H * S + GAP
    im.save(OUT / "apartment_4bay.png")


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    typ, first = build(3), build(1)
    check(*typ); check(*first)
    draw([("2~15층 기준층 — 4베이 두 집, 뒤쪽에 공용복도·계단실·승강기 2대", typ), ("1층 — 남쪽 공동현관에서 현관홀을 지나 승강기·계단실로", first)])
    (OUT / "apartment_4bay.json").write_text(json.dumps({"lifts": LIFTS, "floors": {k: {"grid": g, "rooms": r, "furniture": f} for k, (g, r, f) in (("typical", typ), ("first", first))}}, ensure_ascii=False, indent=1), encoding="utf-8")
    print("\n".join(typ[0])); print(); print("\n".join(first[0]))
    n = lambda gr: sum(c in ".SDO" for r in gr for c in r)
    print("바닥 칸 기준층", n(typ[0]), "1층", n(first[0]), "(지금 558)")
