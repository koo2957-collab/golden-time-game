# 지상식 소화전 (2026-12-09 사용자: 소화전 그림을 고쳐 달라 — 지금은 빨간 상자)
#   실행: blender -b --factory-startup -P tools/blender/build_hydrant.py
#   결과: tools/blender/scenes/hydrant.blend (빈 장면에 바로 선 소화전 하나, 원점 = 밑동 가운데 바닥)
# 모양 (국내 지상식 쌍구형 소화전의 흔한 모습): 바닥 받침 테 → 빨간 몸통 원기둥 → 위 테 → 둥근 머리(뚜껑) → 꼭대기 오각 개폐 나사.
#   몸통 위쪽 양옆으로 65mm 방수구 2개(은색 마개, 사슬), 몸통에 흰 반사띠 한 줄. 높이 약 0.9m.
# 모델은 -Y(굽기의 앞)를 본다 — 방수구는 ±X (옆), 반사띠·명판은 앞.
import bpy, math, os, sys
from mathutils import Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "scenes", "hydrant.blend")

# 치수 (m)
BASE_R = 0.17       # 바닥 받침 테
BASE_H = 0.05
BODY_R = 0.105      # 몸통
BODY_H = 0.62
COLLAR_R = 0.125    # 몸통 위 테
COLLAR_H = 0.045
DOME_R = 0.115      # 머리
NUT_R = 0.03        # 꼭대기 개폐 나사 (오각)
NUT_H = 0.04
OUTLET_Z = 0.52     # 방수구 높이 (바닥에서)
OUTLET_R = 0.045    # 65mm 방수구 관
OUTLET_LEN = 0.09
CAP_R = 0.055       # 방수구 마개
CAP_LEN = 0.035

RED = (0.72, 0.05, 0.04)
DARK = (0.12, 0.12, 0.13)
SILVER = (0.72, 0.74, 0.76)
WHITE = (0.95, 0.95, 0.92)
YELLOW = (0.95, 0.75, 0.08)

sc = bpy.context.scene
for o in list(bpy.data.objects):
    bpy.data.objects.remove(o, do_unlink=True)

_mats = {}


def mat(name, color, rough=0.5, metal=0.0):
    key = "hyd_" + name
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


def cylinder(name, parent, material, r, depth, loc, axis="Z", verts=32, r2=None):
    """원기둥(또는 원뿔대) — axis 방향으로 depth 길이, loc = 가운데"""
    import bmesh
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=verts, radius1=r, radius2=r if r2 is None else r2, depth=depth)
    rot = {"X": Matrix.Rotation(math.radians(90), 4, "Y"), "Y": Matrix.Rotation(math.radians(-90), 4, "X"), "Z": Matrix.Identity(4)}[axis]
    bmesh.ops.transform(bm, matrix=rot, verts=bm.verts)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = verts > 8
    ob = bpy.data.objects.new(name, me)
    ob.location = loc
    return link(ob, parent, material)


def dome(name, parent, material, r, loc):
    """반구 (위로 볼록)"""
    import bmesh
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=32, v_segments=16, radius=r)
    for v in [v for v in bm.verts if v.co.z < -1e-4]:
        v.co.z = 0.0
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    ob = bpy.data.objects.new(name, me)
    ob.location = loc
    ob.scale = (1.0, 1.0, 0.62)
    return link(ob, parent, material)


def chain(name, parent, material, a, b, sag=0.05, n=10):
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth = 0.004
    cu.bevel_resolution = 1
    sp = cu.splines.new("POLY")
    sp.points.add(n)
    for i in range(n + 1):
        t = i / n
        x = a[0] + (b[0] - a[0]) * t
        y = a[1] + (b[1] - a[1]) * t
        z = a[2] + (b[2] - a[2]) * t - sag * math.sin(math.pi * t)
        sp.points[i].co = (x, y, z, 1.0)
    ob = bpy.data.objects.new(name, cu)
    return link(ob, parent, material)


holder = bpy.data.objects.new("hydrant", None)
holder.empty_display_type = "PLAIN_AXES"
holder.empty_display_size = 0.2
sc.collection.objects.link(holder)

m_red = mat("red", RED, 0.8)  # 칠한 주철 — 광택이 높으면 아래 몸통이 검은 받침을 비춰 투명해 보였다 (2026-12-10)
m_dark = mat("dark", DARK, 0.6, 0.3)
m_silver = mat("silver", SILVER, 0.3, 0.85)
m_white = mat("white", WHITE, 0.7)
m_yellow = mat("yellow", YELLOW, 0.7)

# 바닥 받침 테 (짙은 쇠) + 볼트
cylinder("hyd_base", holder, m_dark, BASE_R, BASE_H, (0, 0, BASE_H / 2))
for k in range(6):
    a = k * math.tau / 6 + 0.3
    cylinder("hyd_bolt_%d" % k, holder, m_silver, 0.012, 0.02, (math.cos(a) * (BASE_R - 0.025), math.sin(a) * (BASE_R - 0.025), BASE_H + 0.008), verts=6)
# 몸통 (아래가 조금 굵다)
z0 = BASE_H
cylinder("hyd_body", holder, m_red, BODY_R * 1.08, BODY_H, (0, 0, z0 + BODY_H / 2), r2=BODY_R)
# 흰 반사띠 한 줄 (2026-12-10: 2.5cm 두 줄은 게임 크기(전체 43px)에서 1px보다 얇아 빨강과 섞여 아래 몸통이 분홍빛으로 바랬다 → 5cm 한 줄)
zz = z0 + 0.19
cylinder("hyd_band_0", holder, m_white, BODY_R * 1.07 - (zz - z0) * 0.012 + 0.003, 0.05, (0, 0, zz), r2=None)
# 위 테
zc = z0 + BODY_H
cylinder("hyd_collar", holder, m_red, COLLAR_R, COLLAR_H, (0, 0, zc + COLLAR_H / 2))
# 머리 (둥근 뚜껑) + 꼭대기 오각 개폐 나사
dome("hyd_dome", holder, m_red, DOME_R, (0, 0, zc + COLLAR_H))
nut_z = zc + COLLAR_H + DOME_R * 0.62 - 0.01
cylinder("hyd_nut", holder, m_silver, NUT_R, NUT_H, (0, 0, nut_z + NUT_H / 2), verts=5)
# 양옆 65mm 방수구 (관 + 마개 + 마개 귀 + 사슬)
for sx in (1.0, -1.0):
    cx = sx * (BODY_R + OUTLET_LEN / 2 - 0.02)
    cylinder("hyd_outlet_%d" % sx, holder, m_red, OUTLET_R, OUTLET_LEN, (cx, 0, OUTLET_Z), axis="X")
    capx = sx * (BODY_R + OUTLET_LEN - 0.02 + CAP_LEN / 2)
    cylinder("hyd_cap_%d" % sx, holder, m_silver, CAP_R, CAP_LEN, (capx, 0, OUTLET_Z), axis="X", verts=8)
    cylinder("hyd_lug_%d" % sx, holder, m_silver, 0.014, 0.03, (capx + sx * CAP_LEN / 2, 0, OUTLET_Z), axis="X", verts=6)
    chain("hyd_chain_%d" % sx, holder, m_silver, (capx, -CAP_R * 0.6, OUTLET_Z - 0.02), (sx * BODY_R * 0.8, -BODY_R * 0.65, OUTLET_Z - 0.12))
# 앞 명판 (노란 판 — "소화전")
import bmesh
me = bpy.data.meshes.new("hyd_plate")
bm = bmesh.new()
bmesh.ops.create_cube(bm, size=1.0)
bmesh.ops.scale(bm, vec=(0.09, 0.01, 0.05), verts=bm.verts)
bm.to_mesh(me)
bm.free()
plate = bpy.data.objects.new("hyd_plate", me)
plate.location = (0, -(BODY_R * 1.03), z0 + 0.36)
link(plate, holder, m_yellow)

bpy.context.view_layer.update()
sc.frame_start, sc.frame_end = 1, 1
bpy.ops.wm.save_as_mainfile(filepath=OUT, check_existing=False)
print("SAVED", OUT)
