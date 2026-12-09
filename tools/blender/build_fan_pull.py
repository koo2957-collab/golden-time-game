# 운전원이 바퀴 달린 송풍기(양압 배연기)를 끌고 걷는 장면 (2026-12-09 사용자: 송풍기를 가지고 가는 모습이 어색하다 —
#   운전원 1명이 바퀴가 있는 송풍기를 끌고 가는 것 하나만. 참고 그림: 저장소 맨 위 송풍기.jpg)
#   실행: blender -b --factory-startup tools/blender/scenes/driver_walk.blend -P tools/blender/build_fan_pull.py
#   결과: tools/blender/scenes/fan_pull.blend (운전원 걷기 장면에 송풍기를 더한다 — 걷기 동작을 그대로 쓰고 오른팔만 손잡이로)
#   진압대원 차림: ... driver_walk.blend -P tools/blender/build_fan_pull.py -- crew → scenes/fan_pull_crew.blend
#     (안쪽 문 송풍기는 진압대·구조대 조가 끈다 — 2026-12-09 사용자. 운전원 장면의 사람에 숨어 있는 진압대원 차림 조각을 켠다, build_hose_carry.py 와 같다)
#   놓인 송풍기만: blender -b --factory-startup -P tools/blender/build_fan_pull.py -- placed
#     → tools/blender/scenes/fan_placed.blend (빈 장면에 바로 선 송풍기 하나, 철망이 -Y(굽기의 앞)를 보고 원통 가운데가 원점)
# 참고 그림의 송풍기: 빨간 원통 테(앞은 검은 철망·가운데 둥근 상표), 은색 파이프 틀, 뒤로 솟은 높은 U자 손잡이,
#   뒤쪽 아래 바퀴 2개(흰 휠·검은 타이어), 앞쪽 아래 검은 받침발 2개.
# 끌기: 손수레처럼 손잡이를 몸 쪽으로 당겨 뒤로 기울이면 받침발이 들리고 바퀴로 굴러 따라온다. 철망은 뒤(+Y)를 본다.
# 모델은 -Y를 보고 선다. 모델의 오른쪽 = -X.
import bpy, math, os, sys
from mathutils import Vector, Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
_ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
PLACED = "placed" in _ARGS
CREW_LOOK = "crew" in _ARGS
OUT = os.path.join(HERE, "scenes", "fan_placed.blend" if PLACED else ("fan_pull_crew.blend" if CREW_LOOK else "fan_pull.blend"))
# 진압대원 차림으로 보일 조각 (build_hose_carry.py CREW 와 같다 — 공기호흡기·방화복·헬멧)
CREW = """badge band_chest band_chest_s band_fa1_L band_fa1_L_s band_fa1_R band_fa1_R_s band_fa2_L band_fa2_L_s band_fa2_R band_fa2_R_s
band_sh1_L band_sh1_L_s band_sh1_R band_sh1_R_s band_sh2_L band_sh2_L_s band_sh2_R band_sh2_R_s band_ua_L band_ua_L_s band_ua_R band_ua_R_s
belt boot_L boot_R boot_shaft_L boot_shaft_R brim buckle coat_skirt coat_upper collar cuff_L cuff_R elbow_L elbow_R forearm_L forearm_R
glove_L glove_R harness_plate helmet helmet_band helmet_crest hood knee_L knee_R mask patch regulator scba scba_bottom scba_strap scba_top
scba_valve shin_L shin_R shoulder_L shoulder_R sole_L sole_R strap_L strap_R strap_top_L strap_top_R thigh_L thigh_R thumb_L thumb_R
upper_arm_L upper_arm_R""".split()

# 송풍기 치수 (m, 바로 선 모습, 원점 = 바퀴 축 가운데). 앞(철망) = +Y, 뒤(바퀴·손잡이) = -Y
WHEEL_R = 0.10
WHEEL_W = 0.045
WHEEL_X = 0.25
SHROUD_R = 0.25
SHROUD_LEN = 0.30
SHROUD_Y = 0.20       # 원통 가운데 (축에서 앞으로)
SHROUD_Z = 0.37       # 원통 가운데 높이 (축에서 위로 — 바닥에서 0.47)
TUBE_R = 0.013        # 은색 파이프 반지름
FOOT_Y = 0.42         # 앞 받침발 자리
HANDLE_TOP = 0.90     # 손잡이 가로대 높이 (축에서)
HANDLE_BACK = -0.08   # 손잡이 가로대 앞뒤 자리 (축에서 뒤로)
HANDLE_W = 0.20       # 손잡이 반폭
GRIP_X = -0.07        # 오른손이 잡는 곳 (가로대 위, 운전원 쪽에서 보아 오른쪽)
# 끄는 손: 어깨에서 팔 길이의 몇 배만큼, 어느 쪽으로 뻗는가 (뒤·아래, 조금 바깥)
REACH = 0.98
REACH_DIR = Vector((-0.2, 0.3, -1.0))
# 걷기 한 바퀴(8장)에 굴러가는 거리 (m) — 바퀴살 5개라 72°의 배수로 맞춰 이음매가 없게
CYCLE_M = 1.2

RED = (0.78, 0.07, 0.05)
SILVER = (0.72, 0.74, 0.76)
BLACK = (0.035, 0.035, 0.04)
GRILLE = (0.06, 0.06, 0.065)
WHITE = (0.92, 0.92, 0.9)
BADGE = (0.1, 0.2, 0.45)

sc = bpy.context.scene


def upd():
    bpy.context.view_layer.update()


_mats = {}


def mat(name, color, rough=0.6, metal=0.0):
    key = "fan_" + name
    if key in _mats:
        return _mats[key]
    m = bpy.data.materials.new(key)
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    if b is not None:
        b.inputs["Base Color"].default_value = (*color, 1.0)
        b.inputs["Roughness"].default_value = rough
        b.inputs["Metallic"].default_value = metal
    _mats[key] = m
    return m


def link(ob, parent, material):
    sc.collection.objects.link(ob)
    if material is not None:
        ob.data.materials.append(material)
    ob.parent = parent
    return ob


def cylinder(name, parent, material, r, depth, loc, axis="Y", verts=24, r2=None):
    """원기둥(또는 원뿔대) — axis 방향으로 depth 길이"""
    import bmesh
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=verts, radius1=r, radius2=r if r2 is None else r2, depth=depth)
    rot = {"X": Matrix.Rotation(math.radians(90), 4, "Y"), "Y": Matrix.Rotation(math.radians(-90), 4, "X"), "Z": Matrix.Identity(4)}[axis]
    bmesh.ops.transform(bm, matrix=rot, verts=bm.verts)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    ob = bpy.data.objects.new(name, me)
    ob.location = loc
    return link(ob, parent, material)


def tube_ring(name, parent, material, r_out, r_in, depth, loc, verts=40):
    """원통 테 (속이 빈 관) — Y 방향"""
    import bmesh
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    rings = []
    for (r, y) in ((r_out, -depth / 2), (r_out, depth / 2), (r_in, depth / 2), (r_in, -depth / 2)):
        rings.append([bm.verts.new((math.cos(2 * math.pi * i / verts) * r, y, math.sin(2 * math.pi * i / verts) * r)) for i in range(verts)])
    for k in range(4):
        a, b = rings[k], rings[(k + 1) % 4]
        for i in range(verts):
            j = (i + 1) % verts
            bm.faces.new((a[i], a[j], b[j], b[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    ob = bpy.data.objects.new(name, me)
    ob.location = loc
    return link(ob, parent, material)


def pipe(name, parent, material, pts, r=TUBE_R):
    """은색 파이프 (점을 잇는 곡선에 두께)"""
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth = r
    cu.bevel_resolution = 2
    sp = cu.splines.new("POLY")
    sp.points.add(len(pts) - 1)
    for i, p in enumerate(pts):
        sp.points[i].co = (p[0], p[1], p[2], 1.0)
    ob = bpy.data.objects.new(name, cu)
    return link(ob, parent, material)


def box(name, parent, material, size, loc):
    import bmesh
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=size, verts=bm.verts)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    ob.location = loc
    return link(ob, parent, material)


def arc(cx, cz, r, a0, a1, y, n=12):
    return [(cx + math.cos(a) * r, y, cz + math.sin(a) * r) for a in [a0 + (a1 - a0) * i / n for i in range(n + 1)]]


# ── 1) 운전원 (걷기 장면의 FF_A). 놓인 송풍기만 만들 때는 빈 장면에서
if PLACED:
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    ff = None
else:
    ff = bpy.data.objects["FF_A"]
sc.frame_set(1)
upd()

# ── 2) 송풍기 모델 (바로 선 모습으로 만든 뒤 뿌리를 기울인다)
root = bpy.data.objects.new("fan_root", None)
root.empty_display_type = "PLAIN_AXES"
root.empty_display_size = 0.15
sc.collection.objects.link(root)

m_red = mat("red", RED, 0.45)
m_silver = mat("silver", SILVER, 0.3, 0.8)
m_black = mat("black", BLACK, 0.7)
m_grille = mat("grille", GRILLE, 0.5)
m_white = mat("white", WHITE, 0.5)
m_badge = mat("badge", BADGE, 0.4)

# 원통 테 (빨강) + 앞뒤 둥근 테두리 (은색)
tube_ring("fan_shroud", root, m_red, SHROUD_R, SHROUD_R - 0.02, SHROUD_LEN, (0, SHROUD_Y, SHROUD_Z))
for side, y in (("f", SHROUD_Y + SHROUD_LEN / 2), ("b", SHROUD_Y - SHROUD_LEN / 2)):
    tube_ring("fan_lip_" + side, root, m_silver, SHROUD_R + 0.012, SHROUD_R - 0.025, 0.03, (0, y, SHROUD_Z))
# 앞 철망: 검은 판 + 둥근 줄 + 살 + 가운데 상표
fy = SHROUD_Y + SHROUD_LEN / 2 - 0.02
cylinder("fan_grille", root, m_grille, SHROUD_R - 0.02, 0.006, (0, fy, SHROUD_Z), "Y", 40)
for i, rr in enumerate((0.07, 0.11, 0.15, 0.19, 0.225)):
    tube_ring("fan_grille_ring%d" % i, root, m_black, rr + 0.004, rr - 0.004, 0.012, (0, fy + 0.006, SHROUD_Z), 32)
for i in range(12):
    a = 2 * math.pi * i / 12
    pipe("fan_grille_bar%d" % i, root, m_black,
         [(math.cos(a) * 0.05, fy + 0.008, SHROUD_Z + math.sin(a) * 0.05), (math.cos(a) * 0.23, fy + 0.008, SHROUD_Z + math.sin(a) * 0.23)], 0.004)
cylinder("fan_badge", root, m_badge, 0.055, 0.02, (0, fy + 0.012, SHROUD_Z), "Y", 24)
cylinder("fan_badge_rim", root, m_white, 0.06, 0.012, (0, fy + 0.006, SHROUD_Z), "Y", 24)
# 뒤 전동기 덮개 (검정)
cylinder("fan_motor", root, m_black, 0.12, 0.10, (0, SHROUD_Y - SHROUD_LEN / 2 - 0.04, SHROUD_Z), "Y", 24, r2=0.09)
# 조작함 (뒤 왼쪽, 손잡이 사이)
box("fan_switch", root, m_black, (0.09, 0.05, 0.07), (0.12, -0.04, 0.30))

# 바퀴 2개 (검은 타이어 + 흰 휠) — 돌게 바퀴마다 빈 물체 아래
wheels = []
for side, sx in (("L", 1.0), ("R", -1.0)):
    hub = bpy.data.objects.new("fan_wheel_" + side, None)
    hub.empty_display_size = 0.05
    sc.collection.objects.link(hub)
    hub.parent = root
    hub.location = (sx * WHEEL_X, 0, 0)
    cylinder("fan_tire_" + side, hub, m_black, WHEEL_R, WHEEL_W, (0, 0, 0), "X", 24)
    cylinder("fan_rim_" + side, hub, m_white, WHEEL_R * 0.66, WHEEL_W + 0.006, (0, 0, 0), "X", 20)
    for s in range(5):
        a = 2 * math.pi * s / 5
        pipe("fan_spoke_%s%d" % (side, s), hub, m_black,
             [(sx * (WHEEL_W / 2 + 0.004), 0, 0), (sx * (WHEEL_W / 2 + 0.004), math.cos(a) * WHEEL_R * 0.6, math.sin(a) * WHEEL_R * 0.6)], 0.008)
    wheels.append(hub)
# 바퀴 축
pipe("fan_axle", root, m_silver, [(-WHEEL_X, 0, 0), (WHEEL_X, 0, 0)], 0.01)

# 은색 틀: 아래 레일 2줄(축 → 앞 받침발), 원통을 받치는 옆 고리, 뒤로 솟은 U자 손잡이
rail_z = -0.03
for sx in (1.0, -1.0):
    x = sx * (WHEEL_X - 0.04)
    pipe("fan_rail_%d" % sx, root, m_silver, [(x, 0, 0), (x, 0.06, rail_z), (x, FOOT_Y, rail_z)])
    # 앞 받침발 (검은 고무)
    cylinder("fan_foot_%d" % sx, root, m_black, 0.025, 0.07, (x, FOOT_Y, -WHEEL_R + 0.035), "Z", 12)
    # 원통 옆을 받치는 기둥 (레일 → 원통 가운데 높이)
    pipe("fan_post_%d" % sx, root, m_silver, [(x, SHROUD_Y + 0.12, rail_z), (sx * (SHROUD_R + 0.025), SHROUD_Y + 0.12, SHROUD_Z)])
# 앞 테를 감싸는 은색 고리 (참고 그림의 앞 고리)
ring_pts = arc(0, SHROUD_Z, SHROUD_R + 0.03, math.radians(-20), math.radians(200), SHROUD_Y + SHROUD_LEN / 2 + 0.01, 24)
pipe("fan_hoop", root, m_silver, ring_pts)
# 앞 가로 레일
pipe("fan_rail_front", root, m_silver, [(-(WHEEL_X - 0.04), FOOT_Y, rail_z), ((WHEEL_X - 0.04), FOOT_Y, rail_z)])
# U자 손잡이: 축 옆에서 위로, 가로대에서 둥글게 이어진다
hl = []
for sx in (1.0, -1.0):
    x = sx * HANDLE_W
    hl.append([(sx * (WHEEL_X - 0.04), 0.0, 0.0), (x, -0.03, 0.25), (x, HANDLE_BACK, HANDLE_TOP - 0.10)])
top = arc(0, HANDLE_TOP - 0.10, HANDLE_W, 0.0, math.pi, HANDLE_BACK, 12)
pipe("fan_handle", root, m_silver, hl[0] + top[1:-1] + list(reversed(hl[1])))
# 손잡이 → 원통 위 버팀 (참고 그림의 옆 파이프)
for sx in (1.0, -1.0):
    pipe("fan_brace_%d" % sx, root, m_silver, [(sx * HANDLE_W, -0.04, 0.45), (sx * (SHROUD_R - 0.02), SHROUD_Y - 0.05, SHROUD_Z + 0.17)])
# 잡는 곳 (오른손 목표)
grip = bpy.data.objects.new("fan_grip", None)
grip.empty_display_size = 0.04
sc.collection.objects.link(grip)
grip.parent = root
gx = GRIP_X
grip.location = (gx, HANDLE_BACK, HANDLE_TOP - 0.10 + math.sqrt(max(0.0, HANDLE_W ** 2 - gx ** 2)))
upd()

if PLACED:
    # 바로 세워 철망이 -Y(굽기의 앞 = 바람 방향)를 보게, 원통 가운데가 원점 위에 (바퀴·받침발은 바닥)
    root.rotation_euler = (0.0, 0.0, math.pi)
    root.location = (0.0, SHROUD_Y, WHEEL_R)
    # 굽기는 묶음 뿌리(actor)를 그림 기준점으로 삼는다 — 원통 가운데 아래 바닥(원점)에 빈 물체를 두고 묶는다
    holder = bpy.data.objects.new("fan_placed", None)
    sc.collection.objects.link(holder)
    root.parent = holder
    upd()
    sc.frame_start, sc.frame_end = 1, 1
    bpy.ops.wm.save_as_mainfile(filepath=OUT, check_existing=False)
    print("SAVED", OUT)
    sys.exit(0)

# ── 3) 손잡이를 쥘 자리와 기울기: 어깨에서 뒤·아래로 팔을 뻗은 곳에 손잡이가, 바퀴는 바닥에
pb_ua = ff.pose.bones["upper_arm.R"]
pb_fa = ff.pose.bones["forearm.R"]
shoulder = ff.matrix_world @ pb_ua.head
arm_len = (pb_ua.length + pb_fa.length) * ff.matrix_world.to_scale().x
hand = shoulder + REACH_DIR.normalized() * arm_len * REACH
g_local = Vector(grip.location)
best = None
for i in range(0, 700):
    th = math.radians(i * 0.1)
    R = Matrix.Rotation(th, 3, "X")
    g = R @ g_local
    z = WHEEL_R + g.z
    if best is None or abs(z - hand.z) < best[0]:
        best = (abs(z - hand.z), th, g)
_, tilt, g = best
root.rotation_euler = (tilt, 0.0, 0.0)
root.location = (hand.x - g.x, hand.y - g.y, WHEEL_R)
upd()
# 운전원 몸에 매단다 (굽기에서 운전원 그림의 몫이 된다)
mw = root.matrix_world.copy()
root.parent = ff
root.matrix_parent_inverse = ff.matrix_world.inverted()
root.matrix_world = mw
upd()
print("FAN tilt %.1f deg, axle at %s, hand %s, shoulder %s, arm %.2f" % (math.degrees(tilt), tuple(round(v, 3) for v in root.matrix_world.translation), tuple(round(v, 3) for v in hand), tuple(round(v, 3) for v in shoulder), arm_len))

# ── 4) 오른팔: 손잡이를 잡는다 (IK). 걷기 동작의 오른팔 흔들기는 IK가 덮는다
ik = None
for c in pb_fa.constraints:
    if c.type == "IK":
        ik = c
if ik is None:
    ik = pb_fa.constraints.new("IK")
ik.target = grip
ik.subtarget = ""
ik.chain_count = 2
ik.influence = 1.0
ik.mute = False
# 걷기 동작에 IK 세기가 키로 들어 있으면 지운다
act = ff.animation_data.action if ff.animation_data else None
if act is not None:
    try:
        curves = list(act.fcurves)
        owner = act.fcurves
    except AttributeError:
        curves, owner = [], None
        for l in act.layers:
            for s in l.strips:
                for cb in s.channelbags:
                    for fc in cb.fcurves:
                        curves.append((cb, fc))
    for item in curves:
        cb, fc = item if isinstance(item, tuple) else (owner, item)
        if 'forearm.R"].constraints' in fc.data_path:
            cb.fcurves.remove(fc)

# ── 5) 바퀴 굴리기: 걷기 한 바퀴(8장) 동안 CYCLE_M 굴러간다 — 바퀴살 5개(72°)의 배수로 맞춰 이음매 없이
turn = CYCLE_M / (2 * math.pi * WHEEL_R) * 360.0
turn = round(turn / 72.0) * 72.0
f0, f1 = sc.frame_start, sc.frame_end
for hub in wheels:
    for f, ang in ((f0, 0.0), (f1 + 1, turn)):
        # 뒤로 끌려 오며 구른다 (앞 = -Y 로 걸으니 바퀴 위쪽이 -Y 로)
        hub.rotation_euler = (math.radians(ang), 0.0, 0.0)
        hub.keyframe_insert("rotation_euler", index=0, frame=f)
    ad = hub.animation_data
    if ad and ad.action:
        try:
            fcs = ad.action.fcurves
        except AttributeError:
            fcs = [fc for l in ad.action.layers for s in l.strips for cb in s.channelbags for fc in cb.fcurves]
        for fc in fcs:
            for kp in fc.keyframe_points:
                kp.interpolation = "LINEAR"

if CREW_LOOK:
    # 진압대원 차림: 사람 조각 중 정해 둔 것만 보이고 운전원 옷·얼굴·도구는 숨긴다 (송풍기 조각은 그대로)
    todo, mine = [ff], []
    while todo:
        cur = todo.pop()
        for o in bpy.data.objects:
            if o.parent == cur:
                mine.append(o)
                todo.append(o)
    for o in mine:
        if o.type in ("MESH", "CURVE") and not o.name.startswith("fan_"):
            show = o.name.split(".")[0] in CREW
            o.hide_render = not show
    for o in bpy.data.objects:
        if o.name.startswith(("hdrag_", "hyd_", "hroll_", "hcon_")):
            o.hide_render = True
    for o in bpy.data.objects:
        if o.type in ("MESH", "CURVE"):
            o.hide_viewport = o.hide_render
            try:
                o.hide_set(o.hide_render)
            except RuntimeError:
                pass

sc.frame_set(1)
upd()
bpy.ops.wm.save_as_mainfile(filepath=OUT, check_existing=False)
print("SAVED", OUT)
