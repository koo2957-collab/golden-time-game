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

    # 높이 띠 [[아래 z, 위 z, 색 또는 "checker"], …] — 뒤에 적은 띠가 위에 칠해진다. 없으면 지휘차 띠 (아래 검은 띠 + 바둑판)
    bands = spec.get("bands", [[-1.0, float(spec.get("lower_z", 0.62)), spec.get("lower", "#1C1D20")],
                               list(spec.get("stripe_z", [0.86, 1.1])) + ["checker"]])
    color_out = None
    for z0, z1, col in bands:
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        if color_out is None:
            mix.inputs[6].default_value = _lin(spec.get("body", "#E8531C"))
        else:
            nt.links.new(color_out, mix.inputs[6])
        if col == "checker":
            nt.links.new(chk.outputs["Color"], mix.inputs[7])
        else:
            mix.inputs[7].default_value = _lin(col)
        nt.links.new(band(float(z0), float(z1)), mix.inputs["Factor"])
        color_out = mix.outputs[2]
    nt.links.new(color_out, p.inputs["Base Color"])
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


def _bez(p0, c, p1, n):
    """2차 베지에 곡선 점 n개 (p0 제외)"""
    return [((1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * c[0] + t * t * p1[0],
             (1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * c[1] + t * t * p1[1]) for t in [i / n for i in range(1, n + 1)]]


def _round_body(prof, hx, mat, round_m):
    """옆 모양을 밀어 만든 차체 + 큰 둥근 모서리·부드러운 면"""
    body = _prism("body", prof, -hx, hx, mat)
    for f in body.data.polygons:
        f.use_smooth = True
    bev = body.modifiers.new("bevel", "BEVEL")
    bev.width = round_m
    bev.segments = 6
    bev.limit_method = "ANGLE"
    bev.harden_normals = True
    return body


def _slant_glass(name, a, b, hx_g, t0, t1, mat, e=0.02):
    """옆 모양의 곧은 구간 a→b 바깥에 붙이는 유리 (앞유리)"""
    nrm = (-(b[1] - a[1]), (b[0] - a[0]))
    ln = math.hypot(*nrm)
    oy, oz = -nrm[0] / ln * e, nrm[1] / ln * e
    p0 = (a[0] + (b[0] - a[0]) * t0, a[1] + (b[1] - a[1]) * t0)
    p1 = (a[0] + (b[0] - a[0]) * t1, a[1] + (b[1] - a[1]) * t1)
    return _quad(name, [(-hx_g, p0[0] - oy, p0[1] + oz), (hx_g, p0[0] - oy, p0[1] + oz),
                        (hx_g, p1[0] - oy, p1[1] + oz), (-hx_g, p1[0] - oy, p1[1] + oz)], mat)


def build_command_van(spec, L, W, H):
    """높은 지붕 승합 지휘차 (2026-12-13 사용자 참고 사진 — "너무 각지고 실제 차 같지 않다" → 둥글게 다시):
    짧고 기운 보닛, 크게 누운 앞유리, 앞으로 둥글게 나온 높은 지붕, 둥근 모서리, 모서리 둥근 옆창 넷,
    지붕 앞 둥근 상자 + 빨간 경광등 막대, 아래 검은 띠, 허리·보닛 앞 바둑판 띠. 상표·글자 없음. 앞 = −Y"""
    hy = L * 0.5
    hx = W * 0.5 - 0.04
    paint = _paint_mat(spec)
    glass = _mat("glass", "#121A22", rough=0.22, metal=0.0)
    black = _mat("trim", "#141517", rough=0.6)
    tire = _mat("tire", "#1A1A1A", rough=0.9)
    rim = _mat("rim", "#9AA1A8", rough=0.35, metal=0.8)
    lamp = _mat("lamp", "#F4F6F8", rough=0.2, emit=0.3)
    red = _mat("redlens", "#E0221B", rough=0.25, emit=0.6)
    rb_h = float(spec.get("roofbox_h", 0.24))
    roof_z = H - rb_h - 0.14  # 차체 지붕 높이
    hood_front = (-hy + 0.42, 1.08)
    hood_back = (-hy + 1.02, 1.27)
    glass_top = (-hy + 1.72, 2.12)
    prof = [(-hy + 0.04, 0.32)]
    prof += _bez(prof[-1], (-hy - 0.04, 0.62), (-hy + 0.08, 0.92), 5)     # 범퍼·그릴 (조금 볼록)
    prof += _bez(prof[-1], (-hy + 0.12, 1.07), hood_front, 4)             # 보닛 앞 끝 둥글게
    prof.append(hood_back)                                                # 보닛 (조금 오르막)
    prof.append(glass_top)                                                # 앞유리 (곧게, 많이 누움)
    prof += _bez(glass_top, (-hy + 1.86, roof_z + 0.02), (-hy + 2.30, roof_z), 6)  # 높은 지붕 앞 둥글게
    prof.append((hy - 0.24, roof_z))
    prof += _bez(prof[-1], (hy, roof_z), (hy, roof_z - 0.24), 4)          # 지붕 뒤
    prof.append((hy, 0.32))
    parts = [_round_body(prof, hx, paint, float(spec.get("round_m", 0.2)))]
    parts.append(_slant_glass("windshield", hood_back, glass_top, hx - 0.14, 0.06, 0.93, glass))
    # 옆 유리창: 앞문 창(사다리꼴) + 뒤로 모서리 둥근 창 셋 (양쪽)
    win_z0, win_z1 = 1.45, roof_z - 0.36
    for side in (-1.0, 1.0):
        x = side * (hx + 0.02)
        pts = [(x, -hy + 1.30, 1.36), (x, -hy + 2.05, 1.36), (x, -hy + 2.05, 2.06), (x, -hy + 1.78, 2.06)]
        if side < 0:
            pts.reverse()
        parts.append(_quad("win_front_%d" % int(side), pts, glass))
        y = -hy + 2.35
        for w_len in (1.0, 1.0, 0.92):
            parts.append(_box("win", (side * (hx + 0.005), y + w_len * 0.5, (win_z0 + win_z1) * 0.5), (0.03, w_len, win_z1 - win_z0), glass, bevel=0.06))
            y += w_len + 0.14
        # 사이드 미러 (검은 팔 + 거울)
        parts.append(_box("mirror", (side * (hx + 0.17), -hy + 1.22, 1.58), (0.07, 0.14, 0.28), black, bevel=0.03))
        # 전조등: 보닛 앞 모서리에 비스듬한 큰 등 (참고 사진)
        parts.append(_box("headlamp_house", (side * (hx - 0.30), -hy + 0.16, 0.99), (0.46, 0.16, 0.15), black, bevel=0.03))
        parts.append(_box("headlamp", (side * (hx - 0.30), -hy + 0.075, 0.99), (0.40, 0.03, 0.09), lamp, bevel=0.012))
        parts.append(_box("taillamp", (side * (hx - 0.26), hy + 0.005, 1.15), (0.14, 0.03, 0.5), red, bevel=0.01))
    # 뒤 유리
    parts.append(_box("rear_win", (0, hy + 0.005, (1.5 + roof_z - 0.42) * 0.5), (W * 0.7, 0.03, roof_z - 0.42 - 1.5), glass, bevel=0.06))
    # 앞 그릴: 검은 가로 판 (범퍼 위)
    parts.append(_box("grille", (0, -hy + 0.02, 0.76), (W * 0.56, 0.03, 0.22), black, bevel=0.03))
    # 지붕 앞쪽 둥근 상자 + 빨간 경광등 막대 (참고 사진)
    rb_y0, rb_y1 = -hy + 2.05, -hy + 3.55
    parts.append(_box("roofbox", (0, (rb_y0 + rb_y1) * 0.5, roof_z + rb_h * 0.5 - 0.02), (W * 0.84, rb_y1 - rb_y0, rb_h), paint, bevel=0.08))
    parts.append(_box("lightbar", (0, rb_y0 + 0.16, roof_z + rb_h + 0.03), (W * 0.76, 0.24, 0.09), black, bevel=0.03))
    for i in range(6):
        x = (i - 2.5) * W * 0.12
        parts.append(_box("bar_lens", (x, rb_y0 + 0.04, roof_z + rb_h + 0.04), (W * 0.09, 0.03, 0.06), red))
    # 바퀴 (앞 오버행 약 0.95m, 축간 3.67m)
    r = 0.36
    for side in (-1.0, 1.0):
        for y in (-hy + 0.95, -hy + 0.95 + 3.67):
            parts += _wheel("tire", side * (hx - 0.12), y, r, 0.24, tire, rim)
    return parts


def build_ambulance_van(spec, L, W, H):
    """119 구급차 (2026-12-13 사용자 참고 사진): 높은 지붕 원박스 승합 — 짧고 둥근 앞코, 넓은 앞유리,
    아래 연두·노랑 / 위 흰색 / 사이 빨간 줄, 지붕 위 짙은 빨강 면과 작은 경광등. 상표·글자·엠블럼은 넣지 않는다. 앞 = −Y"""
    hy = L * 0.5
    hx = W * 0.5 - 0.04
    paint = _paint_mat(spec)
    glass = _mat("glass", "#121A22", rough=0.22, metal=0.0)
    black = _mat("trim", "#25272B", rough=0.6)
    white = _mat("white", "#EEF0EE", rough=0.4)
    roofred = _mat("roofred", spec.get("roof_color", "#8E1F24"), rough=0.4)
    tire = _mat("tire", "#1A1A1A", rough=0.9)
    rim = _mat("rim", "#B5BBC1", rough=0.3, metal=0.8)
    lamp = _mat("lamp", "#F4F6F8", rough=0.2, emit=0.3)
    red = _mat("redlens", "#E0221B", rough=0.25, emit=0.6)
    roof_z = H - 0.12
    # 둥근 옆 모양 (2026-12-13 사용자: "너무 각진데 좀 둥글게 그림처럼"): 앞코·지붕 앞뒤를 곡선으로
    def bez(p0, c, p1, n):
        return [((1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * c[0] + t * t * p1[0],
                 (1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * c[1] + t * t * p1[1]) for t in [i / n for i in range(1, n + 1)]]
    nose_top = (-hy + 0.50, 1.24)
    glass_top = (-hy + 1.36, 2.04)
    prof = [(-hy + 0.04, 0.30)]
    prof += bez(prof[-1], (-hy - 0.05, 0.95), nose_top, 8)                            # 둥근 앞코
    prof.append(glass_top)                                                             # 앞유리 (곧게)
    prof += bez(glass_top, (-hy + 1.62, roof_z), (-hy + 2.15, roof_z), 6)             # 지붕 앞 둥글게
    prof.append((hy - 0.28, roof_z))
    prof += bez(prof[-1], (hy, roof_z), (hy, roof_z - 0.28), 4)                       # 지붕 뒤 둥글게
    prof.append((hy, 0.30))
    parts = [_prism("body", prof, -hx, hx, paint)]
    for f in parts[0].data.polygons:
        f.use_smooth = True
    bev = parts[0].modifiers.new("bevel", "BEVEL")
    bev.width = float(spec.get("round_m", 0.22))
    bev.segments = 6
    bev.limit_method = "ANGLE"
    bev.harden_normals = True
    # 앞유리 (넓게) — 곧은 앞유리 구간 안쪽
    e = 0.02
    a = nose_top
    b = glass_top
    nrm = (-(b[1] - a[1]), (b[0] - a[0]))
    ln = math.hypot(*nrm)
    oy, oz = -nrm[0] / ln * e, nrm[1] / ln * e

    def lerp(p, q, t):
        return (p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t)
    a2 = lerp(a, b, 0.10)
    b2 = lerp(a, b, 0.90)
    hx_g = hx - 0.16
    parts.append(_quad("windshield", [(-hx_g, a2[0] - oy, a2[1] + oz), (hx_g, a2[0] - oy, a2[1] + oz),
                                      (hx_g, b2[0] - oy, b2[1] + oz), (-hx_g, b2[0] - oy, b2[1] + oz)], glass))
    # 옆: 앞문 창만 (뒤 환자실은 창 없이 흰 면 — 참고 사진)
    for side in (-1.0, 1.0):
        x = side * (hx + e)
        pts = [(x, -hy + 1.05, 1.36), (x, -hy + 1.95, 1.36), (x, -hy + 1.95, 2.0), (x, -hy + 1.42, 2.0)]
        if side < 0:
            pts.reverse()
        parts.append(_quad("win_%d" % int(side), pts, glass))
        parts.append(_box("mirror", (side * (hx + 0.15), -hy + 1.0, 1.55), (0.08, 0.14, 0.22), white, bevel=0.03))
        parts.append(_box("headlamp", (side * (hx - 0.30), -hy + 0.09, 0.86), (0.30, 0.05, 0.13), lamp, bevel=0.02))
        parts.append(_box("taillamp", (side * (hx - 0.3), hy + 0.005, 1.3), (0.14, 0.03, 0.6), red))
    # 앞 그릴: 흰 바탕에 검은 가로 줄 (넓은 판 하나 + 줄 셋)
    parts.append(_box("grille", (0, -hy + 0.035, 0.60), (W * 0.58, 0.02, 0.34), white))
    for i in range(3):
        parts.append(_box("slat", (0, -hy + 0.027, 0.49 + i * 0.11), (W * 0.54, 0.02, 0.04), black))
    # 뒤 유리 (작게) — 뒷문 위쪽
    parts.append(_quad("rear_win", [(-hx + 0.3, hy + e, 1.6), (hx - 0.3, hy + e, 1.6), (hx - 0.3, hy + e, 2.05), (-hx + 0.3, hy + e, 2.05)], glass))
    # 지붕: 짙은 빨강 면 + 앞쪽 작은 경광등
    parts.append(_box("roofpanel", (0, (-hy + 2.25 + hy - 0.35) * 0.5, roof_z + 0.012), (W * 0.62, hy - 0.35 + hy - 2.25, 0.03), roofred, bevel=0.012))
    parts.append(_box("rooflamp_base", (0, -hy + 2.35, roof_z + 0.06), (0.42, 0.22, 0.08), black))
    parts.append(_box("rooflamp", (0, -hy + 2.26, roof_z + 0.08), (0.36, 0.03, 0.06), lamp))
    # 바퀴 (앞 오버행 약 0.85m, 축간 3.27m)
    r = 0.34
    for side in (-1.0, 1.0):
        for y in (-hy + 0.85, -hy + 0.85 + 3.27):
            parts += _wheel("tire", side * (hx - 0.12), y, r, 0.23, tire, rim)
    return parts


BUILDERS = {"command_van": build_command_van, "ambulance_van": build_ambulance_van}
