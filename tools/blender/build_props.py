# 실사 소품 만들기 (2026-12-12 사용자 결정: 실사 느낌 — Kenney 원뿔 나무·둥근 가로등 대신).
# Poly Haven 은 이 PC 망에서 막혀 있어, ambientCG(CC0) 사진 재질로 Blender 안에서 모양을 만든다:
#   tree: 나무껍질 사진(Bark) 줄기·가지 + 잎 사진 묶음(LeafSet, 투명) 카드 수천 장을 둥근 수관(타원체 몇 개) 겉에 흩뿌림
#   street_lamp: 한국 길가에 흔한 곧은 기둥 + 길 쪽으로 뻗은 팔 + 납작한 LED 등 머리 (도장 금속)
# bake.py bake_prop 이 spec.build 가 있으면 여기서 만든다. 단위 m, Blender Z 위, 팔은 Blender +Y (= 칸 −y, dir 0)

import math
import os
import random

import bpy
import bmesh
import mathutils


def _tex_node(nt, path, non_color=False):
    t = nt.nodes.new("ShaderNodeTexImage")
    t.image = bpy.data.images.load(path, check_existing=True)
    if non_color:
        t.image.colorspace_settings.name = "Non-Color"
    return t


def _bark_mat(src_dir, spec):
    m = bpy.data.materials.new("bark")
    m.use_nodes = True
    nt = m.node_tree
    p = nt.nodes.get("Principled BSDF")
    p.inputs["Roughness"].default_value = 0.95
    col = _tex_node(nt, os.path.join(src_dir, spec["bark"], spec["bark"] + "_1K-JPG_Color.jpg"))
    mapping = nt.nodes.new("ShaderNodeMapping")
    mapping.inputs["Scale"].default_value = (2.0, 1.0, 1.0)
    coord = nt.nodes.new("ShaderNodeTexCoord")
    nt.links.new(coord.outputs["UV"], mapping.inputs["Vector"])
    nt.links.new(mapping.outputs["Vector"], col.inputs["Vector"])
    nt.links.new(col.outputs["Color"], p.inputs["Base Color"])
    return m


def _leaf_mat(src_dir, spec):
    m = bpy.data.materials.new("leaf")
    m.use_nodes = True
    nt = m.node_tree
    p = nt.nodes.get("Principled BSDF")
    p.inputs["Roughness"].default_value = 0.7
    base = os.path.join(src_dir, spec["leaf"], spec["leaf"] + "_1K-JPG_")
    col = _tex_node(nt, base + "Color.jpg")
    op = _tex_node(nt, base + "Opacity.jpg", non_color=True)
    # 카드마다 조금 다른 색 (꼭짓점 색 tint)
    attr = nt.nodes.new("ShaderNodeAttribute")
    attr.attribute_name = "tint"
    mul = nt.nodes.new("ShaderNodeMix")
    mul.data_type = "RGBA"
    mul.blend_type = "MULTIPLY"
    mul.inputs["Factor"].default_value = 1.0
    nt.links.new(col.outputs["Color"], mul.inputs[6])
    nt.links.new(attr.outputs["Color"], mul.inputs[7])
    nt.links.new(mul.outputs[2], p.inputs["Base Color"])
    nt.links.new(op.outputs["Color"], p.inputs["Alpha"])
    try:
        m.surface_render_method = "DITHERED"
    except AttributeError:
        m.blend_method = "CLIP"
    try:
        m.use_backface_culling = False
    except AttributeError:
        pass
    return m


def _limb(name, a, b, r0, r1, mat, sc):
    """a → b 원뿔대 가지 (반지름 r0 → r1)"""
    a = mathutils.Vector(a)
    b = mathutils.Vector(b)
    d = b - a
    bpy.ops.mesh.primitive_cone_add(vertices=10, radius1=r0, radius2=r1, depth=d.length, location=(a + b) / 2)
    o = bpy.context.active_object
    o.name = name
    o.rotation_mode = "QUATERNION"
    o.rotation_quaternion = mathutils.Vector((0, 0, 1)).rotation_difference(d.normalized())
    o.data.materials.append(mat)
    return o


def build_tree(spec, src_dir):
    """spec: h_m(전체 높이), crown_r(수관 반지름 m), trunk_m(수관 아래 줄기 높이), cards(잎 카드 수), card_m(카드 한 변), seed"""
    rng = random.Random(int(spec.get("seed", 7)))
    sc = bpy.context.scene
    bark = _bark_mat(src_dir, spec)
    leaf = _leaf_mat(src_dir, spec)
    H = float(spec["h_m"])
    R = float(spec["crown_r"])
    T = float(spec["trunk_m"])
    objs = []
    # 줄기 + 굵은 가지 몇 개 (수관 안으로)
    objs.append(_limb("trunk", (0, 0, 0), (0, 0, T + (H - T) * 0.45), 0.16 * H / 6.0, 0.07, bark, sc))
    branches = []
    for i in range(int(spec.get("branches", 5))):
        ang = (i + rng.random() * 0.5) * math.tau / 5.0
        z0 = T * (0.85 + 0.25 * rng.random())
        top = mathutils.Vector((math.cos(ang) * R * 0.6, math.sin(ang) * R * 0.6, z0 + (H - T) * (0.35 + 0.3 * rng.random())))
        objs.append(_limb("branch%d" % i, (0, 0, z0), top, 0.06 * H / 6.0, 0.025, bark, sc))
        branches.append(top)
    # 수관: 가운데 타원체 + 가지 끝·둘레 덩어리 여럿 (둥근 공 하나처럼 보이지 않게 울퉁불퉁)
    cz = T + (H - T) * 0.52
    blobs = [(mathutils.Vector((0, 0, cz)), mathutils.Vector((R * 0.85, R * 0.8, (H - T) * 0.42)))]
    for top in branches:
        c = top.lerp(mathutils.Vector((0, 0, cz)), 0.1)
        rr = R * (0.5 + 0.2 * rng.random())
        blobs.append((c, mathutils.Vector((rr, rr * rng.uniform(0.85, 1.1), rr * 0.8))))
    for i in range(int(spec.get("lumps", 4))):
        ang = rng.uniform(0, math.tau)
        c = mathutils.Vector((math.cos(ang) * R * 0.55, math.sin(ang) * R * 0.55, cz + (H - T) * rng.uniform(-0.25, 0.3)))
        rr = R * rng.uniform(0.4, 0.6)
        blobs.append((c, mathutils.Vector((rr, rr, rr * 0.85))))
    # 해 쪽 (bake.py render_setup 의 해와 같은 방향): 해를 보는 잎은 밝게, 반대쪽·속은 어둡게
    sun = mathutils.Euler((math.radians(40), 0, math.radians(-20))).to_matrix() @ mathutils.Vector((0, 0, 1))
    n = int(spec.get("cards", 2000))
    s = float(spec.get("card_m", 0.32))
    me = bpy.data.meshes.new("leaves")
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    tint = bm.loops.layers.float_color.new("tint")
    for i in range(n):
        c, rad = blobs[rng.randrange(len(blobs))] if rng.random() < 0.7 else blobs[0]
        # 겉 껍질 쪽에 몰리게 (속이 빈 수관은 안 보인다)
        u = rng.uniform(-1, 1)
        th = rng.uniform(0, math.tau)
        rr = rng.uniform(0.62, 1.0) ** 0.5
        dirv = mathutils.Vector((math.sqrt(1 - u * u) * math.cos(th), math.sqrt(1 - u * u) * math.sin(th), u))
        p = mathutils.Vector((c.x + dirv.x * rad.x * rr, c.y + dirv.y * rad.y * rr, c.z + dirv.z * rad.z * rr))
        if p.z < T * 0.95:
            p.z = T * 0.95 + rng.random() * 0.3
        q = mathutils.Euler((rng.uniform(0, math.tau), rng.uniform(0, math.tau), rng.uniform(0, math.tau))).to_quaternion()
        k = s * rng.uniform(0.8, 1.25)
        corners = [q @ mathutils.Vector((x * k / 2, y * k / 2, 0)) + p for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        verts = [bm.verts.new(v) for v in corners]
        f = bm.faces.new(verts)
        # 아래·안쪽 잎은 조금 어둡게, 위는 밝게 + 색 흔들림
        out = (p - mathutils.Vector((0, 0, cz))).normalized()
        face_sun = max(0.0, out.dot(sun))
        lit = (0.55 + 0.25 * max(0.0, min(1.0, (p.z - T) / max(0.1, H - T))) + 0.45 * face_sun) * (0.65 + 0.35 * rr)
        g = lit * rng.uniform(0.85, 1.1)
        col = (g * rng.uniform(0.9, 1.05), g, g * rng.uniform(0.82, 1.0), 1.0)
        for loop, (a, b) in zip(f.loops, ((0, 0), (1, 0), (1, 1), (0, 1))):
            loop[uv].uv = (a, b)
            loop[tint] = col
    bm.to_mesh(me)
    bm.free()
    lo = bpy.data.objects.new("leaves", me)
    sc.collection.objects.link(lo)
    me.materials.append(leaf)
    objs.append(lo)
    return objs


def build_street_lamp(spec, src_dir):
    """spec: h_m(기둥 높이), reach_m(팔이 뻗는 길이), head_m([길이, 폭, 두께]), color(도장), head_color"""
    sc = bpy.context.scene
    H = float(spec["h_m"])
    reach = float(spec.get("reach_m", 1.6))
    paint = bpy.data.materials.new("lamp_paint")
    paint.use_nodes = True
    p = paint.node_tree.nodes.get("Principled BSDF")
    h = spec.get("color", "#8d949b").lstrip("#")
    srgb = [int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)]
    lin = [c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in srgb]
    p.inputs["Base Color"].default_value = (*lin, 1.0)
    p.inputs["Metallic"].default_value = 0.55
    p.inputs["Roughness"].default_value = 0.45
    glass = bpy.data.materials.new("lamp_glass")
    glass.use_nodes = True
    g = glass.node_tree.nodes.get("Principled BSDF")
    g.inputs["Base Color"].default_value = (0.82, 0.84, 0.86, 1.0)
    g.inputs["Roughness"].default_value = 0.25
    objs = []
    # 기둥: 아래 굵고 위로 가늘게 (팔각) + 바닥 받침
    objs.append(_limb("base", (0, 0, 0), (0, 0, 0.45), 0.13, 0.11, paint, sc))
    objs.append(_limb("pole", (0, 0, 0.4), (0, 0, H - 0.35), 0.085, 0.055, paint, sc))
    # 팔: 위로 조금 꺾여 길 쪽(+Y)으로
    bend = mathutils.Vector((0, reach * 0.35, H))
    objs.append(_limb("arm0", (0, 0, H - 0.4), bend, 0.05, 0.045, paint, sc))
    tip = mathutils.Vector((0, reach, H + 0.08))
    objs.append(_limb("arm1", bend, tip, 0.045, 0.04, paint, sc))
    # 등 머리: 납작한 상자, 아래 면은 밝은 유리(LED)
    L, W, D = spec.get("head_m", [0.75, 0.32, 0.12])
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, reach + L * 0.35, H + 0.04))
    head = bpy.context.active_object
    head.name = "head"
    head.scale = (W, L, D)
    head.rotation_euler = (math.radians(-6), 0, 0)
    head.data.materials.append(paint)
    objs.append(head)
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, reach + L * 0.35, H - 0.025))
    lens = bpy.context.active_object
    lens.name = "lens"
    lens.scale = (W * 0.8, L * 0.85, 0.03)
    lens.rotation_euler = (math.radians(-6), 0, 0)
    lens.data.materials.append(glass)
    objs.append(lens)
    return objs


def _paint_mat(name, hex_color, metallic=0.0, rough=0.6):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    p = m.node_tree.nodes.get("Principled BSDF")
    h = hex_color.lstrip("#")
    srgb = [int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)]
    lin = [c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in srgb]
    p.inputs["Base Color"].default_value = (*lin, 1.0)
    p.inputs["Metallic"].default_value = metallic
    p.inputs["Roughness"].default_value = rough
    return m


def _wood_mat(spec):
    """나뭇결 (2026-12-18): ambientCG 받는 곳이 이 PC 망에서 막혀 나무 사진 대신 Blender 무늬(물결 + 잡음)로 결을 만든다.
    판 길이 방향(물체 X)으로 결이 흐른다. spec.wood = [밝은 색, 어두운 색]"""
    m = bpy.data.materials.new("wood")
    m.use_nodes = True
    nt = m.node_tree
    p = nt.nodes.get("Principled BSDF")
    p.inputs["Roughness"].default_value = 0.75
    coord = nt.nodes.new("ShaderNodeTexCoord")
    mapping = nt.nodes.new("ShaderNodeMapping")
    mapping.inputs["Scale"].default_value = (0.25, 4.0, 4.0)
    nt.links.new(coord.outputs["Object"], mapping.inputs["Vector"])
    noise = nt.nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 3.0
    noise.inputs["Detail"].default_value = 6.0
    nt.links.new(mapping.outputs["Vector"], noise.inputs["Vector"])
    wave = nt.nodes.new("ShaderNodeTexWave")
    wave.inputs["Scale"].default_value = 6.0
    wave.inputs["Distortion"].default_value = 4.0
    nt.links.new(mapping.outputs["Vector"], wave.inputs["Vector"])
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "FLOAT"
    mix.inputs["Factor"].default_value = 0.5
    nt.links.new(wave.outputs["Fac"], mix.inputs[2])
    nt.links.new(noise.outputs["Fac"], mix.inputs[3])
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    light, dark = spec.get("wood", ["#a8794a", "#6b4527"])
    for el, hx in zip(ramp.color_ramp.elements, (dark, light)):
        h = hx.lstrip("#")
        srgb = [int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)]
        el.color = (*[c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in srgb], 1.0)
    nt.links.new(mix.outputs[0], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], p.inputs["Base Color"])
    return m


def _photo_box_mat(src_dir, name, tex, scale=1.0):
    """사진 재질을 상자에 상자 투영(Box)으로 — 펼침(UV) 없이 면마다 고르게 (콘크리트 화단)"""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    p = nt.nodes.get("Principled BSDF")
    p.inputs["Roughness"].default_value = 0.9
    col = _tex_node(nt, os.path.join(src_dir, tex, tex + "_1K-JPG_Color.jpg"))
    col.projection = "BOX"
    col.projection_blend = 0.2
    coord = nt.nodes.new("ShaderNodeTexCoord")
    mapping = nt.nodes.new("ShaderNodeMapping")
    mapping.inputs["Scale"].default_value = (scale, scale, scale)
    nt.links.new(coord.outputs["Object"], mapping.inputs["Vector"])
    nt.links.new(mapping.outputs["Vector"], col.inputs["Vector"])
    nt.links.new(col.outputs["Color"], p.inputs["Base Color"])
    return m


def _box(name, center, size, mat):
    bpy.ops.mesh.primitive_cube_add(size=1, location=center)
    o = bpy.context.active_object
    o.name = name
    o.scale = size
    o.data.materials.append(mat)
    return o


def build_bench(spec, src_dir):
    """공원 벤치 (2026-12-18 묶음 4): 나무판 앉는 자리·등받이 + 짙은 쇠 옆틀. 길이 방향 = Blender X (dir 0 이면 칸 x 방향으로 놓임),
    등받이는 −Y 쪽. spec: len_m, seat_h_m, depth_m, back_h_m, slats, frame_color"""
    L = float(spec.get("len_m", 1.8))
    SH = float(spec.get("seat_h_m", 0.45))
    D = float(spec.get("depth_m", 0.45))
    BH = float(spec.get("back_h_m", 0.82))
    wood = _wood_mat(spec)
    iron = _paint_mat("bench_iron", spec.get("frame_color", "#2f3336"), metallic=0.6, rough=0.5)
    objs = []
    n = int(spec.get("slats", 5))
    t = 0.035
    w = D / n * 0.82
    for i in range(n):
        y = -D / 2 + (i + 0.5) * D / n
        objs.append(_box("seat%d" % i, (0, y, SH), (L, w, t), wood))
    # 등받이 판 3장: 뒤쪽(−Y) 위로 조금 눕혀
    for i in range(3):
        z = SH + 0.12 + i * (BH - SH - 0.12) / 3.0
        o = _box("back%d" % i, (0, -D / 2 - 0.02 - 0.03 * i, z), (L, t, 0.09), wood)
        o.rotation_euler = (math.radians(-12), 0, 0)
        objs.append(o)
    # 옆틀 2개 (앞다리·뒷다리·팔걸이)
    for sx in (-L / 2 + 0.12, L / 2 - 0.12):
        objs.append(_box("leg_f", (sx, D / 2 - 0.04, SH / 2), (0.05, 0.05, SH), iron))
        objs.append(_box("leg_b", (sx, -D / 2 + 0.02, BH / 2), (0.05, 0.05, BH), iron))
        objs.append(_box("rail", (sx, 0, SH - 0.04), (0.05, D, 0.04), iron))
        objs.append(_box("arm", (sx, 0, SH + 0.2), (0.06, D * 0.9, 0.04), iron))
    return objs


def build_planter(spec, src_dir):
    """콘크리트 화단 (2026-12-18 묶음 4): 사진 재질(ambientCG Concrete) 상자 + 위에 잎 사진(LeafSet) 덤불.
    spec: size_m [가로, 세로, 높이], concrete, leaf, cards, card_m, bush_h_m, seed"""
    rng = random.Random(int(spec.get("seed", 3)))
    sc = bpy.context.scene
    X, Y, Z = spec.get("size_m", [1.6, 0.8, 0.45])
    conc = _photo_box_mat(src_dir, "planter_concrete", spec.get("concrete", "Concrete030"), 1.2)
    soil = _paint_mat("soil", "#3b2f25", rough=1.0)
    leaf = _leaf_mat(src_dir, spec)
    objs = []
    wall = 0.08
    objs.append(_box("wall_n", (0, Y / 2 - wall / 2, Z / 2), (X, wall, Z), conc))
    objs.append(_box("wall_s", (0, -Y / 2 + wall / 2, Z / 2), (X, wall, Z), conc))
    objs.append(_box("wall_e", (X / 2 - wall / 2, 0, Z / 2), (wall, Y, Z), conc))
    objs.append(_box("wall_w", (-X / 2 + wall / 2, 0, Z / 2), (wall, Y, Z), conc))
    objs.append(_box("soil", (0, 0, Z - 0.06), (X - 2 * wall, Y - 2 * wall, 0.04), soil))
    # 덤불: 흙 위 납작한 타원체 몇 개 겉에 잎 카드
    bh = float(spec.get("bush_h_m", 0.45))
    blobs = []
    nb = max(2, int(X / 0.5))
    for i in range(nb):
        cx = -X / 2 + wall + (i + 0.5) * (X - 2 * wall) / nb + rng.uniform(-0.05, 0.05)
        blobs.append((mathutils.Vector((cx, rng.uniform(-0.05, 0.05), Z + bh * 0.4)),
                      mathutils.Vector(((X - 2 * wall) / nb * 0.75, (Y - 2 * wall) * 0.55, bh * 0.6))))
    me = bpy.data.meshes.new("bush")
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    tint = bm.loops.layers.float_color.new("tint")
    s = float(spec.get("card_m", 0.16))
    for i in range(int(spec.get("cards", 700))):
        c, rad = blobs[rng.randrange(len(blobs))]
        u = rng.uniform(-0.2, 1)
        th = rng.uniform(0, math.tau)
        rr = rng.uniform(0.6, 1.0) ** 0.5
        p = mathutils.Vector((c.x + math.sqrt(1 - u * u) * math.cos(th) * rad.x * rr,
                              c.y + math.sqrt(1 - u * u) * math.sin(th) * rad.y * rr, c.z + u * rad.z * rr))
        p.z = max(p.z, Z - 0.03)
        q = mathutils.Euler((rng.uniform(0, math.tau), rng.uniform(0, math.tau), rng.uniform(0, math.tau))).to_quaternion()
        k = s * rng.uniform(0.8, 1.25)
        f = bm.faces.new([bm.verts.new(q @ mathutils.Vector((x * k / 2, y * k / 2, 0)) + p) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
        g = (0.6 + 0.4 * max(0.0, u)) * rng.uniform(0.85, 1.1)
        col = (g * rng.uniform(0.9, 1.05), g, g * rng.uniform(0.82, 1.0), 1.0)
        for loop, (a, b) in zip(f.loops, ((0, 0), (1, 0), (1, 1), (0, 1))):
            loop[uv].uv = (a, b)
            loop[tint] = col
    bm.to_mesh(me)
    bm.free()
    lo = bpy.data.objects.new("bush", me)
    sc.collection.objects.link(lo)
    me.materials.append(leaf)
    objs.append(lo)
    return objs


BUILDERS = {"tree": build_tree, "street_lamp": build_street_lamp, "bench": build_bench, "planter": build_planter}
