# 코드로 만드는 차량 모형 (2026-12-13 사용자: 지휘차 참고 사진 — 주황색 높은 지붕 승합 지휘차).
# 상표·글자는 넣지 않고 모양과 색만 따른다: 주황 차체, 아래쪽 검은 띠·범퍼, 옆면·보닛 앞 노랑·빨강 바둑판 띠,
# 지붕 앞쪽 올린 상자 + 빨간 경광등 막대, 옆 유리창 줄, 큰 앞유리.
# bake.py bake_vehicle 이 spec.build 가 있으면 여기서 만든다. 단위 m, Blender Z 위, 차 앞은 Blender −Y (Kenney 차와 같다).

import math

import bpy
import bmesh


def _lin(h):
    h = h.lstrip("#")
    c = [int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)]
    c = [x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c]
    return (c[0], c[1], c[2], 1.0)


def _mat(name, color, rough=0.5, metal=0.0, emit=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    p = m.node_tree.nodes.get("Principled BSDF")
    p.inputs["Base Color"].default_value = _lin(color)
    p.inputs["Roughness"].default_value = rough
    p.inputs["Metallic"].default_value = metal
    if emit > 0.0:
        p.inputs["Emission Color"].default_value = _lin(color)
        p.inputs["Emission Strength"].default_value = emit
    return m


def _paint_mat(spec):
    """차체 도장: 높이(물체 좌표 z)로 아래 검은 띠, 띠 높이에서 바둑판 (노랑·빨강), 나머지는 주황"""
    m = bpy.data.materials.new("paint")
    m.use_nodes = True
    nt = m.node_tree
    p = nt.nodes.get("Principled BSDF")
    p.inputs["Roughness"].default_value = 0.32
    coord = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(coord.outputs["Object"], sep.inputs[0])
    # 바둑판: 물체 좌표 그대로 입체 바둑판 — 옆면·앞면·기운 보닛 모두 네모 칸
    chk = nt.nodes.new("ShaderNodeTexChecker")
    chk.inputs["Scale"].default_value = 1.0 / float(spec.get("check_m", 0.12))
    chk.inputs["Color1"].default_value = _lin(spec.get("check_a", "#D7E83A"))
    chk.inputs["Color2"].default_value = _lin(spec.get("check_b", "#E2341F"))
    nt.links.new(coord.outputs["Object"], chk.inputs["Vector"])

    def band(lo, hi):
        a = nt.nodes.new("ShaderNodeMath")
        a.operation = "GREATER_THAN"
        a.inputs[1].default_value = lo
        nt.links.new(sep.outputs[2], a.inputs[0])
        b = nt.nodes.new("ShaderNodeMath")
        b.operation = "LESS_THAN"
        b.inputs[1].default_value = hi
        nt.links.new(sep.outputs[2], b.inputs[0])
        mul = nt.nodes.new("ShaderNodeMath")
        mul.operation = "MULTIPLY"
        nt.links.new(a.outputs[0], mul.inputs[0])
        nt.links.new(b.outputs[0], mul.inputs[1])
        return mul.outputs[0]

    s0, s1 = spec.get("stripe_z", [0.86, 1.1])
    mix1 = nt.nodes.new("ShaderNodeMix")
    mix1.data_type = "RGBA"
    mix1.inputs[6].default_value = _lin(spec.get("body", "#E8531C"))
    nt.links.new(chk.outputs["Color"], mix1.inputs[7])
    nt.links.new(band(s0, s1), mix1.inputs["Factor"])
    mix2 = nt.nodes.new("ShaderNodeMix")
    mix2.data_type = "RGBA"
    nt.links.new(mix1.outputs[2], mix2.inputs[6])
    mix2.inputs[7].default_value = _lin(spec.get("lower", "#1C1D20"))
    nt.links.new(band(-1.0, float(spec.get("lower_z", 0.62))), mix2.inputs["Factor"])
    nt.links.new(mix2.outputs[2], p.inputs["Base Color"])
    return m


def _prism(name, profile, x0, x1, mat):
    """옆 모양(y, z 점들)을 x0 ~ x1 폭으로 밀어 만든 덩어리"""
    bm = bmesh.new()
    left = [bm.verts.new((x0, y, z)) for y, z in profile]
    right = [bm.verts.new((x1, y, z)) for y, z in profile]
    bm.faces.new(list(reversed(left)))
    bm.faces.new(right)
    n = len(profile)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new([left[i], left[j], right[j], right[i]])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    o.data.materials.append(mat)
    return o


def _box(name, center, size, mat, bevel=0.0):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=center)
    o = bpy.context.active_object
    o.name = name
    o.scale = size
    bpy.ops.object.transform_apply(scale=True)
    o.data.materials.append(mat)
    if bevel > 0.0:
        md = o.modifiers.new("bevel", "BEVEL")
        md.width = bevel
        md.segments = 2
    return o


def _quad(name, pts, mat):
    bm = bmesh.new()
    vs = [bm.verts.new(p) for p in pts]
    bm.faces.new(vs)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    o.data.materials.append(mat)
    return o


def _wheel(name, x, y, r, w, tire, rim):
    bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=r, depth=w, location=(x, y, r))
    t = bpy.context.active_object
    t.name = name
    t.rotation_euler = (0, math.radians(90), 0)
    bpy.ops.object.transform_apply(rotation=True)
    t.data.materials.append(tire)
    side = 1.0 if x > 0 else -1.0
    bpy.ops.mesh.primitive_cylinder_add(vertices=20, radius=r * 0.62, depth=0.02, location=(x + side * w * 0.5, y, r))
    h = bpy.context.active_object
    h.name = name + "_rim"
    h.rotation_euler = (0, math.radians(90), 0)
    bpy.ops.object.transform_apply(rotation=True)
    h.data.materials.append(rim)
    return [t, h]


def build_command_van(spec, L, W, H):
    """높은 지붕 승합 지휘차. L·W·H = 차량 제원(경광등 포함 높이). 앞 = −Y"""
    hy = L * 0.5
    hx = W * 0.5 - 0.04
    paint = _paint_mat(spec)
    glass = _mat("glass", "#16202B", rough=0.08, metal=0.3)
    black = _mat("trim", "#141517", rough=0.6)
    tire = _mat("tire", "#1A1A1A", rough=0.9)
    rim = _mat("rim", "#9AA1A8", rough=0.35, metal=0.8)
    lamp = _mat("lamp", "#F4F6F8", rough=0.2, emit=0.3)
    red = _mat("redlens", "#E0221B", rough=0.25, emit=0.6)
    roof_z = H - float(spec.get("roofbox_h", 0.26)) - 0.12  # 차체 지붕 높이
    # 옆 모양 (앞 −Y → 뒤 +Y): 범퍼 아래 → 범퍼 → 보닛 → 앞유리 → 높은 지붕 → 뒤
    prof = [
        (-hy, 0.30), (-hy, 0.62), (-hy + 0.06, 0.92), (-hy + 0.62, 1.10),  # 범퍼·보닛 앞 끝
        (-hy + 1.00, 1.20),                                                 # 보닛 뒤 (앞유리 아래)
        (-hy + 1.62, 2.05),                                                 # 앞유리 위
        (-hy + 1.85, roof_z), (hy - 0.05, roof_z), (hy, roof_z - 0.08),     # 높은 지붕
        (hy, 0.30),
    ]
    parts = [_prism("body", prof, -hx, hx, paint)]
    bev = parts[0].modifiers.new("bevel", "BEVEL")
    bev.width = 0.05
    bev.segments = 2
    bev.limit_method = "ANGLE"
    # 앞유리 (기운 면 바로 바깥)
    e = 0.012
    a = (-hy + 1.00, 1.20)
    b = (-hy + 1.62, 2.05)
    nrm = (-(b[1] - a[1]), (b[0] - a[0]))
    ln = math.hypot(*nrm)
    oy, oz = nrm[0] / ln * e * -1.0, nrm[1] / ln * e * -1.0
    inset = 0.12
    def lerp(p, q, t):
        return (p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t)
    a2 = lerp(a, b, 0.06)
    b2 = lerp(a, b, 0.95)
    parts.append(_quad("windshield", [(-hx + inset, a2[0] - oy, a2[1] + oz), (hx - inset, a2[0] - oy, a2[1] + oz),
                                      (hx - inset, b2[0] - oy, b2[1] + oz), (-hx + inset, b2[0] - oy, b2[1] + oz)], glass))
    # 옆 유리창: 앞문 창 + 뒤로 창 셋 (양쪽)
    win_z0, win_z1 = 1.42, roof_z - 0.38
    for side in (-1.0, 1.0):
        x = side * (hx + e)
        spans = [(-hy + 1.25, -hy + 1.95, 1.30, 1.98)]  # 앞문 창 (앞이 기울어 낮다)
        y = -hy + 2.25
        for w_len in (1.05, 1.05, 0.95):
            spans.append((y, y + w_len, win_z0, win_z1))
            y += w_len + 0.12
        for i, (y0, y1, z0, z1) in enumerate(spans):
            pts = [(x, y0, z0), (x, y1, z0), (x, y1, z1), (x, y0, z1)]
            if side < 0:
                pts.reverse()
            parts.append(_quad("win_%d_%d" % (int(side), i), pts, glass))
    # 뒤 유리
    parts.append(_quad("rear_win", [(-hx + 0.2, hy + e, 1.45), (hx - 0.2, hy + e, 1.45), (hx - 0.2, hy + e, roof_z - 0.4), (-hx + 0.2, hy + e, roof_z - 0.4)], glass))
    # 앞: 검은 그릴·전조등
    parts.append(_box("grille", (0, -hy - 0.005, 0.80), (W * 0.48, 0.03, 0.24), black))
    for side in (-1.0, 1.0):
        parts.append(_box("headlamp", (side * (hx - 0.22), -hy + 0.05, 0.93), (0.36, 0.06, 0.12), lamp))
        parts.append(_box("taillamp", (side * (hx - 0.06), hy + 0.005, 1.0), (0.12, 0.03, 0.42), red))
        # 사이드 미러
        parts.append(_box("mirror", (side * (hx + 0.16), -hy + 1.05, 1.62), (0.08, 0.12, 0.26), black))
    # 지붕 앞쪽 올린 상자 + 빨간 경광등 막대 (참고 사진)
    rb_h = float(spec.get("roofbox_h", 0.26))
    rb_y0, rb_y1 = -hy + 1.95, -hy + 3.4
    parts.append(_box("roofbox", (0, (rb_y0 + rb_y1) * 0.5, roof_z + rb_h * 0.5), (W * 0.86, rb_y1 - rb_y0, rb_h), paint, bevel=0.03))
    parts.append(_box("lightbar", (0, rb_y0 + 0.14, roof_z + rb_h + 0.05), (W * 0.78, 0.22, 0.1), black))
    for i in range(6):
        x = (i - 2.5) * W * 0.12
        parts.append(_box("bar_lens", (x, rb_y0 + 0.02, roof_z + rb_h + 0.06), (W * 0.09, 0.03, 0.07), red))
    # 바퀴 (앞 오버행 약 0.95m, 축간 3.67m)
    r = 0.36
    for side in (-1.0, 1.0):
        for y in (-hy + 0.95, -hy + 0.95 + 3.67):
            parts += _wheel("tire", side * (hx - 0.12), y, r, 0.24, tire, rim)
    return parts


BUILDERS = {"command_van": build_command_van}
