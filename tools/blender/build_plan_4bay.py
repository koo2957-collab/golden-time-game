"""docs/plans/apartment_4bay.json 격자를 3D 평면도로 세운다 (장면 '평면도_15층'만 새로 만든다). 한 칸 0.5m, 아래쪽이 남쪽."""
import json
import math

import bpy

ROOT = r"C:\GOLDEN TIME GAME"
D = json.load(open(ROOT + r"\docs\plans\apartment_4bay.json", encoding="utf-8"))
H, C = 1.92, 0.5
OFF = 0.0  # 층마다 놓는 자리 (m, 남쪽으로)
sc = bpy.data.scenes.get("평면도_15층") or bpy.data.scenes.new("평면도_15층")
for o in list(sc.objects):
    bpy.data.objects.remove(o, do_unlink=True)


def mat(n, rgb, a=1.0, spec=0.3):
    m = bpy.data.materials.get("4베이_" + n) or bpy.data.materials.new("4베이_" + n)
    m.use_nodes = True
    m.diffuse_color = (*rgb, a)
    b = next(x for x in m.node_tree.nodes if x.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = (*rgb, 1)
    b.inputs["Alpha"].default_value = a
    b.inputs["Roughness"].default_value = 0.7
    b.inputs["Specular IOR Level"].default_value = spec
    if a < 1:
        m.surface_render_method = "BLENDED"
    return m


WALL, CAP = mat("벽", (.86, .86, .87)), mat("윗면", (.004, .004, .004), spec=0)
WOOD, WET, DARK = mat("마루", (.60, .54, .47)), mat("타일", (.28, .33, .35)), mat("어두운 바닥", (.36, .32, .28))
LOBBY, DOOR, STEEL = mat("공용 바닥", (.42, .43, .45)), mat("방문", (.55, .36, .20)), mat("현관문", (.10, .11, .12))
GLASS, FRAME, PASS = mat("유리", (.6, .8, .9), .3), mat("창틀", (.9, .89, .86)), mat("통로 표시", (.95, .68, .08))
FUR = {"침대": mat("침대", (.88, .85, .78)), "소파": mat("소파", (.12, .13, .15)), "주방": mat("주방", (.5, .52, .52)),
       "목재가구": mat("목재가구", (.50, .36, .22)), "설비": mat("설비", (.9, .9, .9))}
TALL = {"침대": .5, "소파": .6, "탁자": .4, "식탁": .74, "거실장": .45, "조리대": .86, "아일랜드": .86, "책상": .74, "화장대": .74,
        "변기": .45, "세면대": .82, "냉장고": 1.8, "옷장": 1.85, "선반": 1.8, "신발장": 1.8, "책장": 1.6}


def box(n, x, y, w, h, z0, z1, m, cap=None, inset=0.0):
    """격자 좌표 (x, y, 폭, 깊이) 상자. y 는 아래(남쪽)로 커진다."""
    x0, x1, y1, y0 = x * C + inset, (x + w) * C - inset, (NY - y) * C - inset - OFF, (NY - y - h) * C + inset - OFF
    v = [(a, b, z) for z in (z0, z1) for a, b in ((x0, y0), (x1, y0), (x1, y1), (x0, y1))]
    me = bpy.data.meshes.new(n)
    me.from_pydata(v, [], [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)])
    me.materials.append(m)
    if cap:
        me.materials.append(cap)
        me.polygons[1].material_index = 1
    o = bpy.data.objects.new(n, me)
    sc.collection.objects.link(o)
    return o


def label(t, x, y, size=.8):
    """바닥에 눕힌 글자 (격자 좌표 가운데)."""
    cu = bpy.data.curves.new("글자_" + t, "FONT")
    cu.body, cu.size, cu.align_x, cu.align_y = t, size, "CENTER", "CENTER"
    cu.font = FONT
    cu.materials.append(CAP)
    o = bpy.data.objects.new("글자_" + t, cu)
    o.location = (x * C, (NY - y) * C - OFF, H + .03)
    sc.collection.objects.link(o)


FONT = bpy.data.fonts.load(r"C:\Windows\Fonts\malgunbd.ttf", check_existing=True)
CAR, EVDOOR, SHAFT = mat("승강기 칸", (.62, .64, .67)), mat("승강기 문", (.60, .07, .05)), mat("승강로", (.05, .055, .065))
FIREDOOR = mat("방화문", (.12, .28, .42))


def floor_of(key, off):
    global G, NX, NY, OFF
    F = D["floors"][key]
    G, OFF = F["grid"], off
    NX, NY = len(G[0]), len(G)
    inside = [(x, y) for y in range(NY) for x in range(NX) if G[y][x] != " "]
    top = min(y for x, y in inside if x == 0)
    box("바닥판", 0, top, NX, NY - top, -.12, 0, WALL, WOOD)
    cx = [x for x, y in inside if y < top]
    box("바닥판_공용부", min(cx), 0, max(cx) - min(cx) + 1, top, -.12, 0, WALL, LOBBY)
    for rid, name, (x, y, w, h) in F["rooms"]:
        m = LOBBY if rid in ("stair", "corridor", "lobby") else WET if "bath" in rid or "balcony" in rid else DARK if any(k in rid for k in ("entry", "pantry", "dress")) else None
        if m:
            box(name, x, y, w, h, 0, .006, m)
    used = set()  # 벽: 이어진 칸을 한 상자로
    for y in range(NY):
        for x in range(NX):
            if G[y][x] != "#" or (x, y) in used:
                continue
            w = 1
            while x + w < NX and G[y][x + w] == "#" and (x + w, y) not in used:
                w += 1
            h = 1
            while y + h < NY and all(G[y + h][x + i] == "#" and (x + i, y + h) not in used for i in range(w)):
                h += 1
            used |= {(x + i, y + j) for i in range(w) for j in range(h)}
            box("벽", x, y, w, h, 0, H, WALL, CAP)
    for y in range(NY):
        for x in range(NX):
            c = G[y][x]
            side = x in (0, NX - 1) or (0 < x < NX - 1 and G[y][x - 1] in ".SO " and G[y][x + 1] in ".SO ")
            t = .14
            thin = (x + .5 - t / 2, y, t, 1) if side else (x, y + .5 - t / 2, 1, t)
            if c == "W":
                box("창턱", x, y, 1, 1, 0, .85, WALL)
                box("유리", *thin, .85, H - .05, GLASS)
                box("창틀", *thin, H - .05, H, FRAME)
            elif c == "D":
                m = FIREDOOR if y == 7 else STEEL if y == top else GLASS if (y == NY - 1 or y == top + 14 and key == "typical") else DOOR
                box("방화문" if y == 7 else "문", *thin, .02, H - .02, m)
            elif c == "E":
                box("승강기 문", x, y + .62, 1, .2, 0, H - .05, EVDOOR)
            elif c == "O":
                box("통로", x, y, 1, 1, 0, .012, PASS)
    for i in range(5):  # 계단: 북쪽으로 갈수록 높다
        box(f"계단{i + 1}", 22, 5 - i, 4, 1, 0, .3 * (i + 1), LOBBY)
    for x, y, w, h in D["lifts"]:
        box("승강로", x, y, w, h + .6, 0, .01, SHAFT)
        box("승강기 칸_바닥", x + .2, y + .3, w - .4, h - .5, .02, .08, CAR)
        box("승강기 칸_뒤", x + .2, y + .3, w - .4, .12, .08, H - .15, CAR)
        box("승강기 칸_왼쪽", x + .2, y + .3, .12, h - .5, .08, H - .15, CAR)
        box("승강기 칸_오른쪽", x + w - .32, y + .3, .12, h - .5, .08, H - .15, CAR)
    for n, m, (x, y, w, h) in F["furniture"]:
        box(n, x, y, w, h, 0, TALL.get(n, .8), FUR[m], inset=.03)
    label("계단실", 24, -1.1)
    label("승강기", 28.5, -1.1)
    label("승강기", 32.5, -1.1)
    label("기준층 (2~15층)" if key == "typical" else "1층 — 공동현관 ▼", 9, 4, 1.3)


floor_of("typical", 0.0)
floor_of("first", 18.0)

w = bpy.data.worlds.get("평면도_배경") or bpy.data.worlds.new("평면도_배경")
w.use_nodes = True
b = next(n for n in w.node_tree.nodes if n.type == "BACKGROUND")
b.inputs["Color"].default_value, b.inputs["Strength"].default_value = (1, 1, 1, 1), .6
sc.world = w
sun = bpy.data.lights.new("4베이_해", "SUN")
sun.energy, sun.angle = 2.0, math.radians(12)
so = bpy.data.objects.new("4베이_해", sun)
so.rotation_euler = (math.radians(38), math.radians(14), math.radians(-25))
sc.collection.objects.link(so)
sc.view_settings.view_transform = "Standard"
print("평면도_15층", len(sc.objects))
