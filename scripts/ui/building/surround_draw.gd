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


static func col(key: String, fallback := Color.GRAY) -> Color:
	var c: Dictionary = cfg().get("colors", {})
	return Color(str(c[key])) if c.has(key) else fallback


static func wall_color(i: int) -> Color:
	var list: Array = (cfg().get("colors", {}) as Dictionary).get("walls", [])
	return Color(str(list[i % list.size()])) if not list.is_empty() else Color(0.7, 0.68, 0.64)


## 집·담장의 그릴 높이 (m). 외부 화면이 아니면 cut_m 아래로
static func height_of(b: BuildingData, proj: IsoProjection, item: Dictionary, exterior: bool) -> float:
	var cut := num("cut_m", 1.0)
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
static func chunks(b: BuildingData, proj: IsoProjection, exterior: bool) -> Array:
	var out: Array = []
	var max_d := b.width + b.height - 2
	for i in b.surroundings.size():
		var item: Dictionary = b.surroundings[i]
		if item.kind == "zone":
			continue
		var h := height_of(b, proj, item, exterior)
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
			var ch := {"rect": wr, "item": item, "index": i, "h": h, "d": d}
			ch["mesh"] = build_mesh(proj, ch)
			out.append(ch)
	return out


## 조각 하나를 그린다: 미리 만든 삼각형 묶음을 한 번에 (2026-12-11 성능 — 다각형을 하나씩 그리면 외부 화면이 약 15ms 느렸다)
static func draw_chunk(ci: CanvasItem, ch: Dictionary) -> void:
	var m: Tris = ch.mesh
	if not m.idx.is_empty():
		RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), m.idx, m.pts, m.cols)


## 조각 하나의 삼각형 묶음: 보는 쪽 옆면 + 바깥 면의 창 + 지붕 + 지붕 가장자리 선 (화면 방향이 바뀔 때만 만든다)
static func build_mesh(proj: IsoProjection, ch: Dictionary) -> Tris:
	var m := Tris.new()
	var r: Rect2 = ch.rect
	var item: Dictionary = ch.item
	var h: float = ch.h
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
			_windows(m, proj, item, a, e, n, whole)
	var roof := [proj.to_screen(r.position, h), proj.to_screen(Vector2(r.end.x, r.position.y), h),
		proj.to_screen(r.end, h), proj.to_screen(Vector2(r.position.x, r.end.y), h)]
	_quad(m, roof[0], roof[1], roof[2], roof[3], top)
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
static func _windows(m: Tris, proj: IsoProjection, item: Dictionary, a: Vector2, e: Vector2, n: Vector2, whole: Rect2) -> void:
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
			_quad(m, proj.to_screen(p0, z0), proj.to_screen(p1, z0), proj.to_screen(p1, z1), proj.to_screen(p0, z1), color)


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
		if item.kind == "zone":
			continue
		out.append([Rect2(item.rect), height_of(b, proj, item, exterior)])
	return out
