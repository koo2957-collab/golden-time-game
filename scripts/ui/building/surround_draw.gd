class_name SurroundDraw
extends RefCounted
## 건물 둘레 그림 (2026-12-11 사용자 결정 — 지도 ③안): 뒷집·옆집·길 건너 집·담장은 상자로, 현장지휘소·구급 자리는 바닥 표시로.
## 집·담장 칸은 격자에서 빈 칸이라 지나가지 못하고, 그림만 여기서 그린다 (BuildingData.surroundings).
## 깊이 순서: 상자를 보는 방향의 정사각형 조각으로 나눠, 조각마다 그 대각선 차례에 사람·차와 함께 그린다
##   (정사각형이면 대각선 하나로 앞뒤가 정해진다 — 긴 상자를 통째로 그리면 옆을 지나는 사람과 순서가 틀린다).
## 가리기: 화재 건물 둘레(site_margin_cells)를 cover_cells 넘게 가리는 집은 낮춰 그린다 (돌린 방향마다 다르다).
## 수치는 data/ui/surroundings.json.

const PATH := "res://data/ui/surroundings.json"


## 삼각형 묶음 (Packed 배열은 사전·인자로 넘기면 복사되므로 객체 멤버로 둔다)
class Tris extends RefCounted:
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()

static var _cfg: Dictionary = {}


static func cfg() -> Dictionary:
	if _cfg.is_empty():
		var data: Variant = JsonData.load_file(PATH)
		_cfg = data if data is Dictionary else {}
	return _cfg


static func num(key: String, fallback := 0.0) -> float:
	var e: Variant = cfg().get(key, null)
	if e is Dictionary:
		return float((e as Dictionary).get("value", fallback))
	return fallback


## 수치 목록 (예: roof_stair_m [가로, 세로, 높이])
static func nums(key: String, fallback: Array) -> Array:
	var e: Variant = cfg().get(key, null)
	if e is Dictionary and (e as Dictionary).get("value") is Array:
		return e.value
	return fallback


## 땅에 붙은 판(잔디·주차장)인가 — 높이가 없고 창·그림자가 없다 (2026-12-12)
## 그림 하나로만 그리는 소품 (가로등 — 2026-12-12)
static func prop(item: Dictionary) -> bool:
	return item.kind == "lamp"


static func flat(item: Dictionary) -> bool:
	return item.kind == "park" or item.kind == "parking"


static func col(key: String, fallback := Color.GRAY) -> Color:
	var c: Dictionary = cfg().get("colors", {})
	return Color(str(c[key])) if c.has(key) else fallback


static func wall_color(i: int) -> Color:
	var list: Array = (cfg().get("colors", {}) as Dictionary).get("walls", [])
	return Color(str(list[i % list.size()])) if not list.is_empty() else Color(0.7, 0.68, 0.64)


## 집·담장의 그릴 높이 (m). 외부 화면이 아니면 cut_m 아래로
static func height_of(b: BuildingData, proj: IsoProjection, item: Dictionary, exterior: bool) -> float:
	var cut := num("cut_m", 1.0)
	if flat(item) or prop(item):
		return 0.03
	if item.kind == "fence":
		return minf(num("fence_m", 1.6), cut) if not exterior else num("fence_m", 1.6)
	var full := float(item.floors) * num("floor_m", 3.0)
	if not exterior:
		return minf(full, cut)
	var margin := int(num("site_margin_cells", 12))
	var site := view_rect(proj, Rect2(b.footprint(b.levels()[0]).grow(margin)))
	var it := view_rect(proj, Rect2(item.rect))
	# 땅에서 상자를 화면 위쪽(돌린 x·y 모두 −)으로 c칸 밀었을 때 가리는 곳과 겹치기 시작하는 c
	var lo := maxf(maxf(it.position.x - site.end.x, it.position.y - site.end.y), 0.0)
	var hi := minf(it.end.x - site.position.x, it.end.y - site.position.y)
	if lo >= hi:
		return full
	var allowed := (lo + num("cover_cells", 2.0)) / CityPlan.SHIFT_PER_M
	return clampf(allowed, cut, full) if allowed < full else full


## 칸 사각형을 화면 방향으로 돌린 칸 좌표의 사각형
static func view_rect(proj: IsoProjection, r: Rect2) -> Rect2:
	var a := proj.view_cell(r.position)
	var c := proj.view_cell(r.end)
	return Rect2(Vector2(minf(a.x, c.x), minf(a.y, c.y)), (a - c).abs())


## 그릴 조각 [{rect: Rect2(칸), item: 사전, index, h, d: 대각선}] — 화면 방향·외부 여부가 바뀔 때만 다시 만든다
## night (0~1): 밤이면 창 일부에 불을 켠다 (도시 배경 CityMassView 와 같은 생각, 2026-12-12)
static func chunks(b: BuildingData, proj: IsoProjection, exterior: bool, night := 0.0) -> Array:
	var out: Array = []
	var max_d := b.width + b.height - 2
	for i in b.surroundings.size():
		var item: Dictionary = b.surroundings[i]
		if item.kind == "zone":
			continue
		# 가로등은 외부 화면에서만 (내부 화면은 둘레를 낮게 잘라 보여 준다), 그림이 없으면 그리지 않는다
		if prop(item) and (not exterior or not PropArt.ready()):
			continue
		var h := height_of(b, proj, item, exterior)
		# Kenney 건물 그림 (2026-12-12 그림 바꾸기 2단계): 외부 화면이고 다 높이로 그릴 때만 — 낮춰 그려야 하면(현장을 가림) 상자
		var art := building_art(item) if exterior and item.kind == "house" and h >= float(item.floors) * num("floor_m", 3.0) - num("art_cap_tolerance_m", 0.5) else null
		var v := view_rect(proj, Rect2(item.rect))
		var s := minf(v.size.x, v.size.y)
		if s <= 0.0:
			continue
		var long_x := v.size.x >= v.size.y
		var length := v.size.x if long_x else v.size.y
		var starts: Array[float] = []
		var t := 0.0
		while t + s < length - 0.001:
			starts.append(t)
			t += s
		starts.append(length - s)
		for st in starts:
			var cv := Rect2(v.position + (Vector2(st, 0) if long_x else Vector2(0, st)), Vector2(s, s))
			var d := roundi(cv.end.x + cv.position.y) - 1
			if proj.turn == 0:
				d = clampi(d, 0, max_d)
			var w0 := proj.world_cell(cv.position)
			var w1 := proj.world_cell(cv.end)
			var wr := Rect2(Vector2(minf(w0.x, w1.x), minf(w0.y, w1.y)), (w0 - w1).abs())
			var ch := {"rect": wr, "item": item, "index": i, "h": h, "d": d, "night": night, "exterior": exterior}
			if art:
				ch["mesh"] = Tris.new()
				ch["props"] = building_piece(proj, ch, art)
			else:
				ch["mesh"] = build_mesh(proj, ch)
				ch["props"] = prop_mesh(proj, ch)
			out.append(ch)
	return out


## 조각 하나를 그린다: 미리 만든 삼각형 묶음을 한 번에 (2026-12-11 성능 — 다각형을 하나씩 그리면 외부 화면이 약 15ms 느렸다)
static func draw_chunk(ci: CanvasItem, ch: Dictionary) -> void:
	var m: Tris = ch.mesh
	if not m.idx.is_empty():
		RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), m.idx, m.pts, m.cols)
	var pm: Dictionary = ch.get("props", {})
	if not pm.is_empty() and not (pm.idx as PackedInt32Array).is_empty():
		var tex: Texture2D = pm.get("tex", PropArt.texture())
		RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), pm.idx, pm.pts, pm.cols, pm.uvs,
			PackedInt32Array(), PackedFloat32Array(), tex.get_rid())


## 둘레 집의 구운 그림 묶음 (tools/blender/bake.py buildings — 크기·층수마다 하나, 이름 buildings_<가로>x<세로>_<층>). 없으면 null
static func building_art(item: Dictionary) -> SpriteArt.SpriteSet:
	var r: Rect2i = item.rect
	var front := "_n" if str(item.get("front", "s")) == "n" else ""
	return SpriteArt.get_set("buildings_%dx%d_%d%s" % [r.size.x, r.size.y, int(item.floors), front])


## 건물 그림에서 이 조각(땅 띠 ch.rect)에 속하는 부분: 띠를 높이까지 세운 상자의 화면 모양으로 잘라 그린다.
## 사람·차와 앞뒤 순서를 지금 상자 조각과 같게 맞추려고 (그림 하나를 통째로 그리면 옆을 지나는 대원이 잘못 가려진다)
static func building_piece(proj: IsoProjection, ch: Dictionary, art: SpriteArt.SpriteSet) -> Dictionary:
	var item: Dictionary = ch.item
	var cell: Array = (art.anims.idle.cells as Dictionary).get("%d_0" % posmod(proj.turn, 4), [])
	if cell.is_empty():
		return {}
	var tex: Texture2D = art.pages[int(cell[0])]
	var k := 1.0 / art.scale
	var feet := proj.to_screen(Rect2(item.rect).get_center(), 0.0)
	var tl := feet + Vector2(float(cell[5]), float(cell[6])) * k
	var size := Vector2(float(cell[3]), float(cell[4])) * k
	var src := Vector2(float(cell[1]), float(cell[2]))
	var ts := Vector2(tex.get_width(), tex.get_height())
	var r: Rect2 = ch.rect
	var top := float(item.floors) * num("floor_m", 3.0) + num("art_roof_m", 3.5)
	var ground: Array[Vector2] = [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	var hull := PackedVector2Array()
	for g: Vector2 in ground:
		hull.append(proj.to_screen(g, 0.0))
		hull.append(proj.to_screen(g, top))
	hull = Geometry2D.convex_hull(hull)
	var box := PackedVector2Array([tl, tl + Vector2(size.x, 0), tl + size, tl + Vector2(0, size.y)])
	var pm := {"pts": PackedVector2Array(), "uvs": PackedVector2Array(), "cols": PackedColorArray(), "idx": PackedInt32Array(), "tex": tex}
	for poly: PackedVector2Array in Geometry2D.intersect_polygons(hull, box):
		var at: int = (pm.pts as PackedVector2Array).size()
		for p: Vector2 in poly:
			pm.pts.append(p)
			pm.uvs.append(((p - tl) / k + src) / ts)
			pm.cols.append(Color.WHITE)
		for t in range(1, poly.size() - 1):
			pm.idx.append_array(PackedInt32Array([at, at + t, at + t + 1]))
	return pm


## 조각 안의 구운 그림 (잔디의 나무·가로등 — PropArt, 2026-12-12). 외부 화면이고 그림이 있을 때만 — 없으면 빈 것 (나무는 build_mesh 가 도형으로)
static func prop_mesh(proj: IsoProjection, ch: Dictionary) -> Dictionary:
	var item: Dictionary = ch.item
	if not bool(ch.get("exterior", true)) or not PropArt.ready():
		return {}
	var pm := {"pts": PackedVector2Array(), "uvs": PackedVector2Array(), "cols": PackedColorArray(), "idx": PackedInt32Array()}
	var r: Rect2 = ch.rect
	if item.kind == "park":
		for t: Array in item.get("trees", []):
			var at := Vector2(float(t[0]), float(t[1]))
			if r.has_point(at):
				var tree := PropArt.tree_at(at)
				PropArt.add(pm.pts, pm.uvs, pm.cols, pm.idx, tree, 0, proj.turn, proj.to_screen(at, 0.0), 1.0, PropArt.tint_of(tree))
	elif prop(item):
		var at := Vector2(item.rect.position) + Vector2(0.5, 0.5)
		if r.has_point(at):
			var dir := int(item.get("dir", 0))
			var night := float(ch.get("night", 0.0))
			var head := at + PropArt.arm_dir(dir) * PropArt.num("lamp_reach_m", 1.6) / 0.5
			# 밤: 등 머리 아래 땅에 옅은 빛 번짐 (기둥보다 먼저) → 기둥 → 불 켜진 등 머리
			if night > 0.05:
				var glow := PropArt.color("lamp_glow", Color("ffcf7038"))
				glow.a *= night
				var g := 1.4 / 0.5
				PropArt.add_color(pm.pts, pm.uvs, pm.cols, pm.idx, proj.to_screen(head + Vector2(-g, -g), 0.02),
					proj.to_screen(head + Vector2(g, -g), 0.02), proj.to_screen(head + Vector2(g, g), 0.02),
					proj.to_screen(head + Vector2(-g, g), 0.02), glow)
			PropArt.add(pm.pts, pm.uvs, pm.cols, pm.idx, "street_lamp", dir, proj.turn, proj.to_screen(at, 0.0), 1.0, PropArt.tint_of("street_lamp"))
			if night > 0.05:
				var hc := Color(PropArt.color("lamp_head", Color("ffe7a6")), minf(1.0, night))
				var p := proj.to_screen(head, PropArt.num("lamp_head_m", 5.6))
				PropArt.add_color(pm.pts, pm.uvs, pm.cols, pm.idx, p + Vector2(-3, -1), p + Vector2(3, -1), p + Vector2(3, 2), p + Vector2(-3, 2), hc)
	return pm


## 조각 하나의 삼각형 묶음: 보는 쪽 옆면 + 바깥 면의 창 + 지붕 + 지붕 가장자리 선 (화면 방향이 바뀔 때만 만든다)
static func build_mesh(proj: IsoProjection, ch: Dictionary) -> Tris:
	var m := Tris.new()
	var r: Rect2 = ch.rect
	var item: Dictionary = ch.item
	var h: float = ch.h
	if prop(item):
		return m
	if flat(item):
		_flat_mesh(m, proj, ch)
		return m
	var fence: bool = item.kind == "fence"
	var wall := col("fence") if fence else wall_color(int(ch.index))
	var top := col("fence_top") if fence else col("roof")
	var whole := Rect2(item.rect)
	# 면: [바깥 법선, 시작 칸, 끝 칸]
	var faces := [
		[Vector2(0, 1), Vector2(r.position.x, r.end.y), r.end],
		[Vector2(1, 0), Vector2(r.end.x, r.position.y), r.end],
		[Vector2(0, -1), r.position, Vector2(r.end.x, r.position.y)],
		[Vector2(-1, 0), r.position, Vector2(r.position.x, r.end.y)],
	]
	var full := not fence and h >= float(item.floors) * num("floor_m", 3.0) - 0.01
	var south := num("south_shade", 0.18)
	var east := num("east_shade", 0.34)
	for f: Array in faces:
		var n: Vector2 = f[0]
		if not proj.front(n):
			continue
		var v := proj.view_vec(n)
		var a: Vector2 = f[1]
		var e: Vector2 = f[2]
		_quad(m, proj.to_screen(a, 0.0), proj.to_screen(e, 0.0), proj.to_screen(e, h), proj.to_screen(a, h), wall.darkened(south if v.y > 0.5 else east))
		if full and _outer(n, r, whole):
			_windows(m, proj, item, a, e, n, whole, float(ch.get("night", 0.0)), int(ch.index))
	var roof := [proj.to_screen(r.position, h), proj.to_screen(Vector2(r.end.x, r.position.y), h),
		proj.to_screen(r.end, h), proj.to_screen(Vector2(r.position.x, r.end.y), h)]
	_quad(m, roof[0], roof[1], roof[2], roof[3], top)
	# 옥상 난간: 지붕 안쪽을 조금 어둡게 (난간 폭만큼 밝은 테두리가 남는다) + 옥탑·실외기 (참고 그림 '도시배경', 2026-12-12)
	if full:
		var inner := whole.grow(-num("parapet_m", 0.4) / 0.5).intersection(r)
		if inner.has_area():
			_quad(m, proj.to_screen(inner.position, h), proj.to_screen(Vector2(inner.end.x, inner.position.y), h),
				proj.to_screen(inner.end, h), proj.to_screen(Vector2(inner.position.x, inner.end.y), h), col("roof_inner", top.darkened(0.06)))
		for bx: Array in roof_boxes(item):
			_box_part(m, proj, bx[0], r, h, h + float(bx[1]), wall, top)
	# 지붕 가장자리 선 (전체 상자의 바깥 변만 — 조각 사이 이음새는 그리지 않는다): 1px 띠
	var line := col("roof_line")
	var edges := [[Vector2(0, -1), 0, 1], [Vector2(1, 0), 1, 2], [Vector2(0, 1), 2, 3], [Vector2(-1, 0), 3, 0]]
	for eg: Array in edges:
		if _outer(eg[0], r, whole):
			var p: Vector2 = roof[int(eg[1])]
			var q: Vector2 = roof[int(eg[2])]
			var off := (q - p).orthogonal().normalized() * 0.5
			_quad(m, p - off, q - off, q + off, p + off, line)
	return m


## 옥상 위 상자 [[Rect2 칸, 높이 m], …] — roof: stair = 옥탑 하나(북서 모서리 쪽), units = 실외기 둘
static func roof_boxes(item: Dictionary) -> Array:
	var whole := Rect2(item.rect)
	var inset := num("parapet_m", 0.4) / 0.5 + 1.0
	match str(item.get("roof", "")):
		"stair":
			var st := nums("roof_stair_m", [3.0, 3.0, 2.6])
			var size := Vector2(float(st[0]), float(st[1])) / 0.5
			if whole.size.x < size.x + inset * 2.0 or whole.size.y < size.y + inset * 2.0:
				return []
			return [[Rect2(whole.position + Vector2(inset, inset), size), float(st[2])]]
		"units":
			var un := nums("roof_unit_m", [1.4, 1.0, 0.9])
			var size := Vector2(float(un[0]), float(un[1])) / 0.5
			var out := []
			for k in 2:
				var at := Vector2(whole.end.x - inset - size.x - k * (size.x + 1.0), whole.position.y + inset)
				if at.x > whole.position.x + inset:
					out.append([Rect2(at, size), float(un[2])])
			return out
	return []


## 상자 whole 중 조각 r 안의 부분 (보는 쪽 바깥 면 + 윗면) — 조각마다 제 몫을 그려 깊이 순서가 맞는다
static func _box_part(m: Tris, proj: IsoProjection, whole: Rect2, r: Rect2, z0: float, z1: float, wall: Color, top: Color) -> void:
	var part := whole.intersection(r)
	if not part.has_area():
		return
	var faces := [
		[Vector2(0, 1), Vector2(part.position.x, part.end.y), part.end],
		[Vector2(1, 0), Vector2(part.end.x, part.position.y), part.end],
	]
	for f: Array in faces:
		var n: Vector2 = f[0]
		if not proj.front(n) or not _outer(n, part, whole):
			continue
		var v := proj.view_vec(n)
		var a: Vector2 = f[1]
		var e: Vector2 = f[2]
		_quad(m, proj.to_screen(a, z0), proj.to_screen(e, z0), proj.to_screen(e, z1), proj.to_screen(a, z1),
			wall.darkened(num("south_shade", 0.07) if v.y > 0.5 else num("east_shade", 0.2)))
	# 돌린 화면에서는 북·서 면이 앞일 수 있다
	var back := [
		[Vector2(0, -1), part.position, Vector2(part.end.x, part.position.y)],
		[Vector2(-1, 0), part.position, Vector2(part.position.x, part.end.y)],
	]
	for f: Array in back:
		var n: Vector2 = f[0]
		if not proj.front(n) or not _outer(n, part, whole):
			continue
		var v := proj.view_vec(n)
		_quad(m, proj.to_screen(f[1], z0), proj.to_screen(f[2], z0), proj.to_screen(f[2], z1), proj.to_screen(f[1], z1),
			wall.darkened(num("south_shade", 0.07) if v.y > 0.5 else num("east_shade", 0.2)))
	_quad(m, proj.to_screen(part.position, z1), proj.to_screen(Vector2(part.end.x, part.position.y), z1),
		proj.to_screen(part.end, z1), proj.to_screen(Vector2(part.position.x, part.end.y), z1), top)


## 땅 판 (2026-12-12): 잔디(park — 테두리 + 나무) · 주차장(parking — 흰 칸 줄)
static func _flat_mesh(m: Tris, proj: IsoProjection, ch: Dictionary) -> void:
	var r: Rect2 = ch.rect
	var item: Dictionary = ch.item
	var whole := Rect2(item.rect)
	var z := 0.02
	var park: bool = item.kind == "park"
	var base := col("lawn") if park else col("parking")
	# 잔디는 가장자리 색으로 먼저 깔고 안쪽(전체 판에서 0.2m 들어간 곳)을 잔디색으로 — 바깥 변에 띠가 남는다
	_quad(m, proj.to_screen(r.position, z), proj.to_screen(Vector2(r.end.x, r.position.y), z),
		proj.to_screen(r.end, z), proj.to_screen(Vector2(r.position.x, r.end.y), z), col("lawn_edge") if park else base)
	if park:
		var inner := whole.grow(-0.4).intersection(r)
		if inner.has_area():
			_quad(m, proj.to_screen(inner.position, z), proj.to_screen(Vector2(inner.end.x, inner.position.y), z),
				proj.to_screen(inner.end, z), proj.to_screen(Vector2(inner.position.x, inner.end.y), z), base)
		# 나무: 구운 그림이 있으면 prop_mesh 가 그린다 (외부 화면). 없거나 내부 화면이면 예전 도형 나무
		var sprite_trees := bool(ch.get("exterior", true)) and PropArt.ready()
		for t: Array in item.get("trees", []):
			var at := Vector2(float(t[0]), float(t[1]))
			if r.has_point(at) and not sprite_trees:
				_tree(m, proj, at)
	else:
		# 주차 칸 줄: 긴 변을 따라 stall_m 마다 짧은 흰 줄 (칸 길이의 절반)
		var line := col("stall_line")
		var along_x := whole.size.x >= whole.size.y
		var step := num("stall_m", 2.5) / 0.5
		var depth := (whole.size.y if along_x else whole.size.x) * 0.42
		var t := (whole.position.x if along_x else whole.position.y) + step
		var end := whole.end.x if along_x else whole.end.y
		while t < end - 0.5:
			for side in 2:
				var a: Vector2
				var b: Vector2
				if along_x:
					a = Vector2(t, whole.position.y if side == 0 else whole.end.y - depth)
					b = Vector2(t, a.y + depth)
				else:
					a = Vector2(whole.position.x if side == 0 else whole.end.x - depth, t)
					b = Vector2(a.x + depth, t)
				var seg_a := Vector2(clampf(a.x, r.position.x, r.end.x), clampf(a.y, r.position.y, r.end.y))
				var seg_b := Vector2(clampf(b.x, r.position.x, r.end.x), clampf(b.y, r.position.y, r.end.y))
				if seg_a.distance_to(seg_b) > 0.01 and (r.has_point(a) or r.has_point(b) or r.has_point((a + b) * 0.5)):
					var pa := proj.to_screen(seg_a, z + 0.01)
					var pb := proj.to_screen(seg_b, z + 0.01)
					var off := (pb - pa).orthogonal().normalized() * 1.0
					_quad(m, pa - off, pb - off, pb + off, pa + off, line)
			t += step


## 동그란 나무 (참고 그림 '도시배경'): 줄기 + 어두운 수관 + 왼쪽 위 밝은 수관
static func _tree(m: Tris, proj: IsoProjection, at: Vector2) -> void:
	var tm := nums("tree_m", [1.5, 3.2, 1.2])
	var rpx := float(tm[0]) / 0.5 * IsoProjection.HALF_W * sqrt(2.0)
	var c := proj.to_screen(at, float(tm[1]))
	var foot := proj.to_screen(at, 0.0)
	var top_trunk := proj.to_screen(at, float(tm[2]) + 0.6)
	var tw := rpx * 0.09
	_quad(m, foot + Vector2(-tw, 0), foot + Vector2(tw, 0), top_trunk + Vector2(tw, 0), top_trunk + Vector2(-tw, 0), col("trunk"))
	_disc(m, c + Vector2(0, rpx * 0.06), rpx * 1.02, col("tree_dark"))
	_disc(m, c, rpx * 0.94, col("tree"))
	_disc(m, c + Vector2(-rpx * 0.22, -rpx * 0.26), rpx * 0.55, col("tree_light"))


static func _disc(m: Tris, c: Vector2, r: float, color: Color) -> void:
	var n := 12
	var base := m.pts.size()
	m.pts.append(c)
	m.cols.append(color)
	for k in n:
		var ang := TAU * k / n
		m.pts.append(c + Vector2(cos(ang), sin(ang)) * r)
		m.cols.append(color)
	for k in n:
		m.idx.append_array([base, base + 1 + k, base + 1 + (k + 1) % n])


static func _quad(m: Tris, a: Vector2, b: Vector2, c: Vector2, d: Vector2, color: Color) -> void:
	var base := m.pts.size()
	m.pts.append_array([a, b, c, d])
	m.cols.append_array([color, color, color, color])
	m.idx.append_array([base, base + 1, base + 2, base, base + 2, base + 3])


## 조각의 이 면이 전체 상자의 바깥 면인가
static func _outer(n: Vector2, r: Rect2, whole: Rect2) -> bool:
	if n.y > 0.5:
		return is_equal_approx(r.end.y, whole.end.y)
	if n.y < -0.5:
		return is_equal_approx(r.position.y, whole.position.y)
	if n.x > 0.5:
		return is_equal_approx(r.end.x, whole.end.x)
	return is_equal_approx(r.position.x, whole.position.x)


## 면 위 창: 전체 상자 모서리 기준으로 간격을 두어 조각이 나뉘어도 같은 자리에. 조각 밖으로 나간 부분은 자른다
static func _windows(m: Tris, proj: IsoProjection, item: Dictionary, a: Vector2, e: Vector2, n: Vector2, whole: Rect2, night := 0.0, seed := 0) -> void:
	var cell := 0.5
	var along_x := absf(n.y) > 0.5
	var w0 := whole.position.x if along_x else whole.position.y
	var w1 := whole.end.x if along_x else whole.end.y
	var c0 := minf(a.x, e.x) if along_x else minf(a.y, e.y)
	var c1 := maxf(a.x, e.x) if along_x else maxf(a.y, e.y)
	var bay := num("window_bay_m", 3.2) / cell
	var half := num("window_w_m", 1.4) / cell * 0.5
	var count := floori((w1 - w0) / bay)
	if count < 1:
		return
	var pad := ((w1 - w0) - count * bay) * 0.5
	var color := col("window")
	var lit := col("window_lit", Color("ffd873"))
	var lit_ratio := num("window_lit_ratio", 0.3) * night
	var fm := num("floor_m", 3.0)
	var sill := num("window_sill_m", 0.9)
	var head := num("window_head_m", 2.1)
	for k in count:
		var mid := w0 + pad + bay * (k + 0.5)
		var u0 := maxf(mid - half, c0)
		var u1 := minf(mid + half, c1)
		if u1 <= u0:
			continue
		var p0 := Vector2(u0, a.y) if along_x else Vector2(a.x, u0)
		var p1 := Vector2(u1, a.y) if along_x else Vector2(a.x, u1)
		for fl in int(item.floors):
			var z0 := fl * fm + sill
			var z1 := fl * fm + head
			# 불 켠 창: 집·면·창·층으로 정한 값이라 다시 그려도 같은 창이 켜진다
			var on := lit_ratio > 0.0 and float(absi(hash([seed, n, k, fl])) % 1000) / 1000.0 < lit_ratio
			_quad(m, proj.to_screen(p0, z0), proj.to_screen(p1, z0), proj.to_screen(p1, z1), proj.to_screen(p0, z1), lit if on else color)


## 자리 바닥 표시 (현장지휘소·구급): 옅은 칠 + 점선 테두리
static func draw_zones(ci: CanvasItem, proj: IsoProjection, b: BuildingData) -> void:
	var fill_a := float((cfg().get("colors", {}) as Dictionary).get("zone_fill_alpha", 0.14))
	for item: Dictionary in b.surroundings:
		if item.kind != "zone":
			continue
		var r := Rect2(item.rect)
		var c := col(str(item.id), Color("e2e8f0"))
		var pts := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
		var sp := PackedVector2Array()
		for p: Vector2 in pts:
			sp.append(proj.to_screen(p, 0.02))
		ci.draw_colored_polygon(sp, Color(c, fill_a))
		for k in 4:
			ci.draw_dashed_line(sp[k], sp[(k + 1) % 4], c, 2.0, 8.0)


## 자리 이름 (차량에 가리지 않게 맨 위에)
static func draw_zone_labels(ci: CanvasItem, proj: IsoProjection, b: BuildingData) -> void:
	var fs := int(num("zone_font", 14))
	var font := PlanStyle.font()
	for item: Dictionary in b.surroundings:
		if item.kind != "zone":
			continue
		var r := Rect2(item.rect)
		var c := col(str(item.id), Color("e2e8f0"))
		var p := proj.to_screen(r.get_center(), 0.02)
		var w := font.get_string_size(str(item.name), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		ci.draw_string_outline(font, p + Vector2(-w * 0.5, fs * 0.35), str(item.name), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, 0.7))
		ci.draw_string(font, p + Vector2(-w * 0.5, fs * 0.35), str(item.name), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, c.lightened(0.2))


## 땅 그림자를 드리울 덩어리 [[Rect2, 높이 m], …]
static func shadow_masses(b: BuildingData, proj: IsoProjection, exterior: bool) -> Array:
	var out: Array = []
	for item: Dictionary in b.surroundings:
		if item.kind == "zone" or flat(item) or prop(item):
			continue
		out.append([Rect2(item.rect), height_of(b, proj, item, exterior)])
	return out
