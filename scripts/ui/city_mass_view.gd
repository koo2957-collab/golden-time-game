class_name CityMassView
extends Node2D
## 전체 지도의 도시 배경 (기획안 4-4, 결정 ①): 화재 건물·도로·소화전·차량 등 활동에 영향을 주는 것만 색을 넣고,
## 나머지 건물은 흰색 매스 모형(아이소 박스, 윗면 밝게·옆면 조금 어둡게)으로만 그린다.
## 2026-11-14 (사용자 결정): 화면을 꽉 채우는 도시 — 배치는 CityPlan(격자 도로망·필지·안전센터·출동 경로)이 만들고
## 여기서는 그리기만 한다. 길·블록 바닥·중앙선·횡단보도·건물·옥탑, 밤에는 창문 불빛과 가로등 점.
## 출동 중에는 그 위에 선착 소방차(구운 그림)가 안전센터에서 길을 따라 달리고, 대상 건물에서 연기 기둥이 오른다.
## 땅은 사진 무늬(GroundTexture, 2026-12-12), 건물은 색만 (건물 땅 그림자는 미리 넣는 사각형 — ShadowDraw, 2026-11-22). 도시 전체를 사각형 묶음 몇 개로 한 번 만들어 두고 다시 만들지 않는다 (사무용 PC, 기획안 9-5).
## 수치·색은 data/ui/city.json.

## 횡단보도를 그리는 범위 (현장 가운데에서, 칸) — 멀리서는 보이지 않아 가까운 교차로만
const CROSSWALK_REACH := 170.0

var proj: IsoProjection
var plan: CityPlan
## 밤 정도 (0 = 낮 … 1 = 밤). setup 전에 넣는다
var night := 0.0
## 출동 진행률 (0~1, 출동 중이 아니면 음수) — World가 넣는다 (P9-1 출동 단계)
var progress: Callable
## 출동 중에 고른 선착 차량 배치 (보기 순서, 아직 정하지 않았으면 음수) — World가 넣는다
var placement: Callable
## 만든 그림량 (점검용)
var quad_count := 0
var window_count := 0
var lamp_count := 0
## 나무·가로등 그림 수 (PropArt, 2026-12-12)
var prop_count := 0
## 현장 지도 땅에 잎·팔이 걸치는 가로수·가로등 (2026-12-13 사용자: 대기1단계 도로 아래 나무 잎이 도로 쪽으로 잘린다).
## 이 배경은 현장 지도보다 먼저(아래) 그리므로 지도 바깥 보도의 나무가 지도 쪽으로 넘어온 잎이 지도 땅에 덮였다.
## 외부 화면(edge_in_site)에서는 이 배경에서 빼고 현장 지도(FloorLayer)가 사람·차와 같은 깊이 순서로 그린다
var site_edge_props: Array = []
## 외부 화면이면 true (World 가 화면을 바꿀 때 넣는다). 내부 화면은 지도 바깥 땅을 안 그리므로 이 배경이 그대로 그린다
var edge_in_site := true
## 출동 중 화면(소방차·연기 기둥·이름표)을 그리는 겹
var _icons: Node2D
var _overlay_drawn := false
## 도착 직후(출동 장면이 닫히고 차량이 들어오기 시작하기 전 몇 프레임) 행렬을 마지막 자리에 그대로 그려 두기: 마지막 진행률과 남은 시간(실제 초)
var _hold_f := -1.0
var _hold_s := 0.0
var _sim: SimWorld
## 그리기 묶음 [{points, colors, indices}]
var _batches: Array[Dictionary] = []
var _points := PackedVector2Array()
var _colors := PackedColorArray()
var _indices := PackedInt32Array()
## 텍스처 좌표 — 소품 그림(PropArt)이 있으면 모든 삼각형을 그 텍스처 한 장으로 그린다 (색 상자는 흰 칸)
var _uvs := PackedVector2Array()
var _white := Vector2.ZERO
var _batch_limit := 2400
## 땅 사진 무늬 묶음 (2026-12-12 — 현장 지도 땅과 같은 GroundTexture, 같은 칸 좌표라 지도 경계에서 무늬가 이어진다).
## 깐 순서대로 [{kind, points, colors, indices, uvs}] — 다른 그림보다 먼저 그린다
var _ground: Array[Dictionary] = []


func setup(building: BuildingData, p_proj: IsoProjection, p_seed: int, p_sim: SimWorld = null) -> void:
	proj = p_proj
	_sim = p_sim
	# 소품 그림은 멀리서 작게 보이므로 밉맵으로 (번쩍임 없이)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	# 땅 무늬는 반복해서 깐다
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	if _icons == null:
		_icons = Node2D.new()
		# 현장 그림(건물·바닥)보다 위에 그린다 — 소방차가 현장 지도 가장자리에 닿아도 가려지지 않게
		_icons.z_index = 20
		_icons.draw.connect(_draw_overlay)
		add_child(_icons)
	var rows := Vector2i(-1, -1)
	for lv in building.levels():
		rows = building.road_rows(lv)
		if rows.x >= 0:
			break
	var lane_y := -1.0
	if _sim and not _sim.units.vehicles.is_empty():
		lane_y = _sim.units.vehicles[0].pos.y
	plan = CityPlan.new()
	plan.generate(Vector2i(building.width, building.height), rows, hash("city:%s:%d" % [building.id, p_seed]), lane_y)
	build_mesh()
	queue_redraw()


func _color(key: String, fallback: Color) -> Color:
	var c: Dictionary = plan.p.get("colors", {})
	return Color(str(c[key])) if c.has(key) else fallback


## 도시 전체를 사각형 묶음으로 만든다 (뒤에서 앞 순서 — 그리는 순서가 곧 가림 순서)
func build_mesh() -> void:
	_batches.clear()
	_ground.clear()
	_points = PackedVector2Array()
	_colors = PackedColorArray()
	_indices = PackedInt32Array()
	_uvs = PackedVector2Array()
	_white = PropArt.white_uv() if PropArt.ready() else Vector2.ZERO
	quad_count = 0
	window_count = 0
	lamp_count = 0
	prop_count = 0
	_batch_limit = maxi(200, int(plan.num("quads_per_batch", 2400)))
	var road := _color("road", Color("313a45"))
	var lane := _color("lane", Color("d9cf9c"))
	var bounds := Rect2(plan.bounds)
	# 땅: 길 색으로 전체를 깔고 그 위에 블록 바닥
	_ground_rect(bounds, "road", road)
	for pad in plan.pads:
		_ground_rect(Rect2(pad), "sidewalk", _color("pad", Color("d4d6d1")))
	for yard in plan.yards:
		_ground_rect(Rect2(yard), "ground", _color("yard", Color("c3c6c1")))
	for lot in plan.parking:
		_parking(Rect2(lot))
	# 중앙선: 길마다 한 줄
	for r in plan.row_streets:
		_rect(Rect2(bounds.position.x, (r.x + r.y) * 0.5 - 0.15, bounds.size.x, 0.3), 0.0, Color(lane, 0.6))
	for c in plan.col_streets:
		_rect(Rect2((c.x + c.y) * 0.5 - 0.15, bounds.position.y, 0.3, bounds.size.y), 0.0, Color(lane, 0.6))
	_crosswalks()
	var lit := night > 0.05 and not DisplaySettings.low_spec
	var props := street_props() if PropArt.ready() and not DisplaySettings.low_spec else []
	if lit:
		_lamps(props)
	# 현장 지도 땅에 걸치는 소품은 따로 (현장 지도가 그린다 — site_edge_props)
	site_edge_props = []
	var own: Array = []
	var site_poly := PackedVector2Array()
	var mr := Rect2(plan.map_rect)
	for c: Vector2 in [mr.position, Vector2(mr.end.x, mr.position.y), mr.end, Vector2(mr.position.x, mr.end.y)]:
		site_poly.append(proj.to_screen(c, 0.0))
	for pr: Dictionary in props:
		var box := PropArt.screen_rect(str(pr.prop), int(pr.dir), proj.turn, proj.to_screen(pr.at as Vector2, 0.0))
		var quad := PackedVector2Array([box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)])
		if box.has_area() and not Geometry2D.intersect_polygons(site_poly, quad).is_empty():
			site_edge_props.append(pr)
			if edge_in_site:
				continue
		own.append(pr)
	props = own
	var floor_m := plan.num("floor_m", 3.0)
	# 건물 땅 그림자 (입체감 1단계, 2026-11-22 — ShadowDraw): 건물보다 먼저 모두 깔아, 건물이 제 자리와 뒤 건물 그림자를 덮는다.
	# 한 번 만들어 두는 그림에 사각형만 더할 뿐이다 (실시간 그림자 아님). 저사양 모드에서는 넣지 않는다
	if ShadowDraw.on() and not DisplaySettings.low_spec:
		var shade := ShadowDraw.color("city_alpha", ShadowDraw.sun_scale(night))
		for lot: Dictionary in plan.lots:
			var off := ShadowDraw.cast_offset(proj, float(lot.floors) * floor_m, CityPlan.CELL_M, "city_max_m")
			for q in ShadowDraw.sweep_quads(ShadowDraw.rect_points(Rect2(lot.rect as Rect2i)), off):
				_quad(proj.to_screen(q[0]), proj.to_screen(q[1]), proj.to_screen(q[2]), proj.to_screen(q[3]), shade)
	# 건물 (뒤에서 앞으로 — 외부 화면을 돌렸으면 돌린 방향의 깊이로 다시 줄 세운다, 2026-12-11)
	# 가로수·가로등(구운 그림, 2026-12-12): 블록마다 [안 보이는 쪽(뒤) 보도 소품 → 블록 건물 → 보이는 쪽(앞) 보도 소품],
	# 블록은 깊이 순. 큰 건물은 가운데 깊이 하나로는 옆 보도의 나무와 앞뒤가 틀린다
	for g: Dictionary in _draw_groups(props):
		for pr: Dictionary in g.back:
			_draw_prop(pr, lit)
		for lot: Dictionary in g.lots:
			_draw_lot(lot, lit, floor_m)
		for pr: Dictionary in g.front:
			_draw_prop(pr, lit)
	_flush()


func _depth_of(item: Dictionary) -> float:
	if item.has("prop"):
		return proj.depth(item.at as Vector2)
	return proj.depth(Rect2(item.rect as Rect2i).get_center())


## 그리는 묶음 [{back, lots, front}] — 블록(plan.pads)마다, 블록 가운데 깊이 순. 블록 밖 건물은 따로 한 묶음씩
func _draw_groups(props: Array) -> Array:
	var groups: Array = []
	var by_pad := {}
	for i in plan.pads.size():
		var g := {"key": proj.depth(Rect2(plan.pads[i]).get_center()), "back": [], "lots": [], "front": []}
		by_pad[i] = g
		groups.append(g)
	for lot: Dictionary in plan.lots:
		var c := Rect2(lot.rect as Rect2i).get_center()
		var home := -1
		for i in plan.pads.size():
			if Rect2(plan.pads[i]).has_point(c):
				home = i
				break
		if home >= 0:
			by_pad[home].lots.append(lot)
		else:
			groups.append({"key": proj.depth(c), "back": [], "lots": [lot], "front": []})
	for pr: Dictionary in props:
		var g: Dictionary = by_pad.get(int(pr.get("pad", -1)), {})
		if g.is_empty():
			continue
		# 길 쪽 법선이 화면 앞(보는 사람 쪽)을 보면 앞 보도
		(g.front if proj.front(pr.n as Vector2) else g.back).append(pr)
	for g: Dictionary in groups:
		(g.lots as Array).sort_custom(func(a: Dictionary, c: Dictionary) -> bool: return _depth_of(a) < _depth_of(c))
		(g.back as Array).sort_custom(func(a: Dictionary, c: Dictionary) -> bool: return _depth_of(a) < _depth_of(c))
		(g.front as Array).sort_custom(func(a: Dictionary, c: Dictionary) -> bool: return _depth_of(a) < _depth_of(c))
	groups.sort_custom(func(a: Dictionary, c: Dictionary) -> bool: return float(a.key) < float(c.key))
	return groups


func _draw_prop(pr: Dictionary, lit: bool) -> void:
	var feet := proj.to_screen(pr.at as Vector2, 0.0)
	if PropArt.add(_points, _uvs, _colors, _indices, str(pr.prop), int(pr.dir), proj.turn, feet, 1.0, PropArt.tint_of(str(pr.prop))):
		prop_count += 1
		if lit and pr.prop == "street_lamp":
			_lamp_head(pr)
		if _points.size() >= _batch_limit * 4:
			_flush()


func _draw_lot(lot: Dictionary, lit: bool, floor_m: float) -> void:
	var rect := Rect2(lot.rect as Rect2i)
	var h := float(lot.floors) * floor_m
	var shade := float(lot.shade)
	var station: bool = lot.kind == "station"
	var top := _color("station_top", Color("c0392b")) if station else _shade(_color("top", Color("f5f5f2")), shade)
	var south := _color("station_south", Color("e7d9d6")) if station else _shade(_color("south", Color("dbdee0")), shade)
	var east := _color("station_east", Color("cdbcb9")) if station else _shade(_color("east", Color("c2c5c9")), shade)
	_box(rect, 0.0, h, top, south, east)
	if lit:
		_windows(lot, rect, floor_m, 0.9 if station else plan.num("window_lit_ratio", 0.3) * night)
	var roof: Rect2i = lot.roof
	if roof.size.x > 0 and not DisplaySettings.low_spec:
		_box(Rect2(roof), h, h + plan.num("roof_m", 2.5), top, south, east)


## 가로수·가로등 자리 [{prop, at(칸), dir}] — 현장 가까운 블록 보도에. 가로등 팔은 길 쪽 (dir 0 −y, 1 −x, 2 +y, 3 +x).
## 현장 지도에 닿는 변·교차로 모서리는 비운다
func street_props() -> Array:
	var out: Array = []
	var tree_gap := maxf(4.0, PropArt.num("city_tree_spacing_cells", 16))
	var lamp_gap := maxf(8.0, PropArt.num("city_lamp_spacing_cells", 40))
	var corner := PropArt.num("city_corner_gap_cells", 6)
	var reach := PropArt.num("city_reach_cells", 220)
	# 현장 지도 가장자리에서 3칸(1.5m) 안은 비운다 — 지도 끝에 선 둘레 집 밑에 나무가 끼지 않게
	var site := Rect2(plan.map_rect).grow(3.0)
	for pi in plan.pads.size():
		var r := Rect2(plan.pads[pi])
		if r.grow(reach).has_point(plan.site_center) == false:
			continue
		# 변: [시작, 끝, 길 쪽 법선, 가로등 방향]
		for e: Array in [[r.position, Vector2(r.end.x, r.position.y), Vector2(0, -1), 0],
				[Vector2(r.position.x, r.end.y), r.end, Vector2(0, 1), 2],
				[r.position, Vector2(r.position.x, r.end.y), Vector2(-1, 0), 1],
				[Vector2(r.end.x, r.position.y), r.end, Vector2(1, 0), 3]]:
			var a: Vector2 = e[0]
			var b: Vector2 = e[1]
			var n: Vector2 = e[2]
			var length := a.distance_to(b)
			var along := (b - a) / maxf(0.001, length)
			for kind in 2:
				var gap := tree_gap if kind == 0 else lamp_gap
				var inset := 1.0 if kind == 0 else 0.4
				var t := corner + (0.0 if kind == 0 else 4.0)
				while t <= length - corner:
					var at := a + along * t - n * inset
					t += gap
					if site.has_point(at) or at.distance_to(plan.site_center) > reach:
						continue
					if kind == 0:
						out.append({"prop": PropArt.tree_at(at), "at": at, "dir": 0, "pad": pi, "n": n})
					else:
						out.append({"prop": "street_lamp", "at": at, "dir": int(e[3]), "pad": pi, "n": n})
	return out


static func _shade(c: Color, amount: float) -> Color:
	return c.lightened(amount) if amount >= 0.0 else c.darkened(-amount)


## 현장 가까운 교차로의 횡단보도 (흰 줄 다섯)
func _crosswalks() -> void:
	var white := _color("crosswalk", Color("c9ced3"))
	for r in plan.row_streets:
		for c in plan.col_streets:
			var mid := Vector2((c.x + c.y) * 0.5, (r.x + r.y) * 0.5)
			if mid.distance_to(plan.site_center) > CROSSWALK_REACH:
				continue
			# 교차로의 동·서쪽 (남북으로 놓인 줄), 남·북쪽 (동서로 놓인 줄)
			for x0: float in [c.x - 5.0, c.y + 1.0]:
				var y := r.x + 1.0
				while y + 1.0 <= r.y - 1.0:
					_rect(Rect2(x0, y, 4.0, 1.0), 0.0, white)
					y += 2.0
			for y0: float in [r.x - 5.0, r.y + 1.0]:
				var x := c.x + 1.0
				while x + 1.0 <= c.y - 1.0:
					_rect(Rect2(x, y0, 1.0, 4.0), 0.0, white)
					x += 2.0


## 주차장: 아스팔트 + 긴 변을 따라 두 줄 주차 칸 선
func _parking(r: Rect2) -> void:
	_ground_rect(r, "road", _color("parking", Color("4a525c")))
	var line := _color("stall_line", Color("d9dde1"))
	var along_x := r.size.x >= r.size.y
	var step := maxf(2.0, plan.num("parking_stall_cells", 5))
	var depth := (r.size.y if along_x else r.size.x) * 0.38
	var t := (r.position.x if along_x else r.position.y) + step
	var end := r.end.x if along_x else r.end.y
	while t < end - 1.0:
		for side in 2:
			var a: Vector2
			if along_x:
				a = Vector2(t - 0.1, r.position.y + 0.5 if side == 0 else r.end.y - 0.5 - depth)
				_rect(Rect2(a, Vector2(0.2, depth)), 0.0, line)
			else:
				a = Vector2(r.position.x + 0.5 if side == 0 else r.end.x - 0.5 - depth, t - 0.1)
				_rect(Rect2(a, Vector2(depth, 0.2)), 0.0, line)
		t += step


## 가로등 (밤): 길가에 따뜻한 점 + 옅은 빛 번짐. 화면에 들어오는 곳만.
## 가로등 그림이 있으면(props) 그 등 머리 아래 땅에 빛 번짐만 — 불 켜진 머리는 그림 위에 _lamp_head 로
func _lamps(props: Array = []) -> void:
	var any_prop := false
	for pr: Dictionary in props:
		if pr.prop == "street_lamp":
			any_prop = true
			var glow := _color("lamp_glow", Color("ffcf7040"))
			glow.a *= night
			var size := plan.num("lamp_m", 0.8) / CityPlan.CELL_M
			var head := _head_cell(pr)
			if plan.in_view(head):
				_rect(Rect2(head - Vector2(size, size) * 2.5, Vector2(size, size) * 5.0), 0.0, glow)
				lamp_count += 1
	if any_prop:
		return
	var gap := maxf(8.0, plan.num("lamp_spacing_cells", 40))
	var size := plan.num("lamp_m", 0.8) / CityPlan.CELL_M
	var lamp := Color(_color("lamp", Color("ffcf70")), minf(1.0, night))
	var glow := _color("lamp_glow", Color("ffcf7040"))
	glow.a *= night
	var b := plan.bounds
	for r in plan.row_streets:
		var x := float(b.position.x)
		while x < b.end.x:
			_lamp(Vector2(x, r.x + 0.5), size, lamp, glow)
			x += gap
	for c in plan.col_streets:
		var y := float(b.position.y) + gap * 0.5
		while y < b.end.y:
			_lamp(Vector2(c.x + 0.5, y), size, lamp, glow)
			y += gap


## 가로등 그림의 등 머리 아래 칸 (기둥에서 팔 방향으로 lamp_reach_m)
func _head_cell(pr: Dictionary) -> Vector2:
	return (pr.at as Vector2) + PropArt.arm_dir(int(pr.dir)) * PropArt.num("lamp_reach_m", 1.6) / CityPlan.CELL_M


## 소품 하나를 남의 삼각형 묶음 pm {pts, uvs, cols, idx} 에 (현장 지도가 site_edge_props 를 그릴 때 — 텍스처는 PropArt.texture())
func add_prop_to(pm: Dictionary, pr: Dictionary) -> void:
	var name := str(pr.prop)
	PropArt.add(pm.pts, pm.uvs, pm.cols, pm.idx, name, int(pr.dir), proj.turn, proj.to_screen(pr.at as Vector2, 0.0), 1.0, PropArt.tint_of(name))
	if name == "street_lamp" and night > 0.05 and not DisplaySettings.low_spec:
		var c := Color(PropArt.color("lamp_head", Color("ffe7a6")), minf(1.0, night))
		var p := proj.to_screen(_head_cell(pr), PropArt.num("lamp_head_m", 5.6))
		PropArt.add_color(pm.pts, pm.uvs, pm.cols, pm.idx, p + Vector2(-3, -1), p + Vector2(3, -1), p + Vector2(3, 2), p + Vector2(-3, 2), c)


## 밤에 불 켜진 등 머리 (그림 위에 작은 따뜻한 점)
func _lamp_head(pr: Dictionary) -> void:
	var c := Color(PropArt.color("lamp_head", Color("ffe7a6")), minf(1.0, night))
	var p := proj.to_screen(_head_cell(pr), PropArt.num("lamp_head_m", 5.6))
	_quad(p + Vector2(-3, -1), p + Vector2(3, -1), p + Vector2(3, 2), p + Vector2(-3, 2), c)


func _lamp(at: Vector2, size: float, lamp: Color, glow: Color) -> void:
	if not plan.in_view(at) or plan.map_rect.has_point(Vector2i(at)):
		return
	_rect(Rect2(at - Vector2(size, size) * 2.5, Vector2(size, size) * 5.0), 0.0, glow)
	_rect(Rect2(at - Vector2(size, size) * 0.5, Vector2(size, size)), 0.2, lamp)
	lamp_count += 1


## 불 켜진 창 (밤): 보이는 두 면(남·동)의 창 칸 가운데 일부만. 건물마다 정해진 시드라 늘 같은 창이 켜진다
func _windows(lot: Dictionary, rect: Rect2, floor_m: float, ratio: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(lot.seed) + 7
	var bay := maxf(1.0, plan.num("window_bay_m", 3.0))
	var half_w := plan.num("window_w_m", 1.3) / CityPlan.CELL_M * 0.5
	var win_h := plan.num("window_h_m", 1.4)
	var sill := plan.num("window_sill_m", 0.9)
	var max_cols := int(plan.num("window_max_cols", 10))
	var color := _color("window", Color("ffd873"))
	var cols_s := clampi(floori(rect.size.x * CityPlan.CELL_M / bay), 1, max_cols)
	var cols_e := clampi(floori(rect.size.y * CityPlan.CELL_M / bay), 1, max_cols)
	# 보는 쪽 두 면 (외부 화면 돌리기 — 기본은 남·동). 가로로 놓인 면(남·북)의 y, 세로 면(동·서)의 x
	var ns_y := rect.end.y if proj.front(Vector2(0, 1)) else rect.position.y
	var ew_x := rect.end.x if proj.front(Vector2(1, 0)) else rect.position.x
	var ns_dark := 0.0 if proj.view_vec(Vector2(0, 1 if ns_y == rect.end.y else -1)).y > 0.5 else 0.12
	for f in int(lot.floors):
		var h0 := f * floor_m + sill
		var h1 := h0 + win_h
		for k in cols_s:
			if rng.randf() < ratio:
				var x := rect.position.x + (k + 0.5) * rect.size.x / cols_s
				_quad(proj.to_screen(Vector2(x - half_w, ns_y), h0), proj.to_screen(Vector2(x + half_w, ns_y), h0),
					proj.to_screen(Vector2(x + half_w, ns_y), h1), proj.to_screen(Vector2(x - half_w, ns_y), h1), color.darkened(ns_dark))
				window_count += 1
		for k in cols_e:
			if rng.randf() < ratio:
				var y := rect.position.y + (k + 0.5) * rect.size.y / cols_e
				_quad(proj.to_screen(Vector2(ew_x, y - half_w), h0), proj.to_screen(Vector2(ew_x, y + half_w), h0),
					proj.to_screen(Vector2(ew_x, y + half_w), h1), proj.to_screen(Vector2(ew_x, y - half_w), h1), color.darkened(0.12 - ns_dark))
				window_count += 1


## 땅(또는 높이 h)의 네모
## 땅 한 판 (높이 0): 사진 무늬가 있으면 땅 묶음에 (무늬 좌표 = 칸 좌표 ÷ 되풀이 칸 수 — 현장 지도 FloorLayer 와 같게), 없으면 색만
func _ground_rect(r: Rect2, kind: String, color: Color) -> void:
	var tex := GroundTexture.texture(kind) if not DisplaySettings.low_spec else null
	if tex == null:
		_rect(r, 0.0, color)
		return
	if _ground.is_empty() or _ground[-1].kind != kind:
		_ground.append({"kind": kind, "points": PackedVector2Array(), "colors": PackedColorArray(), "indices": PackedInt32Array(), "uvs": PackedVector2Array()})
	var g: Dictionary = _ground[-1]
	var rp := GroundTexture.repeat_cells(kind)
	var corners: Array[Vector2] = [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	# Packed 배열은 사전에서 꺼내면 복사본이라 고친 뒤 다시 넣는다
	var pts: PackedVector2Array = g.points
	var cols: PackedColorArray = g.colors
	var idx: PackedInt32Array = g.indices
	var uvs: PackedVector2Array = g.uvs
	var at := pts.size()
	for c: Vector2 in corners:
		pts.append(proj.to_screen(c, 0.0))
		uvs.append(c / rp)
		cols.append(color)
	idx.append_array(PackedInt32Array([at, at + 1, at + 2, at, at + 2, at + 3]))
	g.points = pts
	g.colors = cols
	g.indices = idx
	g.uvs = uvs
	quad_count += 1


func _rect(r: Rect2, h: float, color: Color) -> void:
	_quad(proj.to_screen(r.position, h), proj.to_screen(Vector2(r.end.x, r.position.y), h),
		proj.to_screen(r.end, h), proj.to_screen(Vector2(r.position.x, r.end.y), h), color)


## 아이소 박스: 보이는 두 옆면(남·동)과 윗면. h0 = 밑 높이, h1 = 윗면 높이 (m)
func _box(r: Rect2, h0: float, h1: float, top: Color, south: Color, east: Color) -> void:
	var b := Vector2(r.end.x, r.position.y)
	var c := r.end
	var d := Vector2(r.position.x, r.end.y)
	var a := r.position
	# 네 옆면 중 보는 쪽 두 면 (외부 화면 돌리기, 2026-12-11). 화면 왼쪽 아래를 보는 면은 south 색, 오른쪽 아래는 east 색
	for f: Array in [[Vector2(0, 1), d, c], [Vector2(1, 0), b, c], [Vector2(0, -1), a, b], [Vector2(-1, 0), a, d]]:
		if not proj.front(f[0]):
			continue
		var col := south if proj.view_vec(f[0]).y > 0.5 else east
		_quad(proj.to_screen(f[1], h0), proj.to_screen(f[2], h0), proj.to_screen(f[2], h1), proj.to_screen(f[1], h1), col)
	_rect(r, h1, top)


func _quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, color: Color) -> void:
	var at := _points.size()
	_points.append_array(PackedVector2Array([a, b, c, d]))
	_colors.append_array(PackedColorArray([color, color, color, color]))
	_indices.append_array(PackedInt32Array([at, at + 1, at + 2, at, at + 2, at + 3]))
	_uvs.append_array(PackedVector2Array([_white, _white, _white, _white]))
	quad_count += 1
	if _points.size() >= _batch_limit * 4:
		_flush()


func _flush() -> void:
	if _points.is_empty():
		return
	_batches.append({"points": _points, "colors": _colors, "indices": _indices, "uvs": _uvs})
	_points = PackedVector2Array()
	_colors = PackedColorArray()
	_indices = PackedInt32Array()
	_uvs = PackedVector2Array()


func _draw() -> void:
	for g: Dictionary in _ground:
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), g.indices, g.points, g.colors, g.uvs,
			PackedInt32Array(), PackedFloat32Array(), GroundTexture.texture(str(g.kind)).get_rid())
	var tex := PropArt.texture() if PropArt.ready() else null
	for b: Dictionary in _batches:
		if tex:
			RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), b.indices, b.points, b.colors, b.uvs,
				PackedInt32Array(), PackedFloat32Array(), tex.get_rid())
		else:
			RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), b.indices, b.points, b.colors)


func _process(delta: float) -> void:
	if _icons == null or not progress.is_valid():
		return
	var f := float(progress.call())
	if f >= 0.0:
		_hold_f = f
		_hold_s = plan.num("handoff_hold_s", 1.5)
	elif _hold_f >= 0.0:
		_hold_s -= delta
		if _hold_s <= 0.0 or (_sim != null and not _sim.command.resources.arriving.is_empty()):
			_hold_f = -1.0
	# 출동 중과 뒤차가 아직 들어오는 동안에만 매 프레임 다시 그린다 (차·연기가 움직인다). 끝나면 한 번 지우고 멈춘다
	var active := f >= 0.0 or _hold_f >= 0.0 or (_sim != null and _sim.command.resources.arriving.any(func(a: Dictionary) -> bool: return not a.started))
	if active or _overlay_drawn:
		_icons.queue_redraw()
	_overlay_drawn = active


# --- 출동 행렬 (2026-11-15 출동 4단계: 도시의 차가 현장에 들어오는 차량으로 끊김 없이 이어진다) ---
#   · 행렬 = 처음 현장에 오는 모든 차량, 들어오는 순서대로 (선착 펌프차 먼저 — ResourceSystem.arrival_order)
#   · 차마다 자기가 들어올 자리(지도 끝 밖 — 2026-12-09부터 동쪽, 자기 차로)로 간다. 출동 중에 차량 배치를 고르면 그 자리로 맞춘다
#   · 차 사이 간격 = 현장에 들어올 때의 간격 (arrival_gap_s × 차 속도) — 도착하면 뒤차가 같은 자리에서 이어 달려 들어온다
#   · 들어올 자리에 가까워지면 그림을 실제 크기로 줄인다 (현장 차량 그림과 크기가 같아지게)

## 출동 행렬의 차량 (들어오는 순서)
func convoy() -> Array[Vehicle]:
	var none: Array[Vehicle] = []
	# 늦게 오는 선착대(1착 구조대)는 다른 곳에서 따로 출동하므로 행렬에 넣지 않는다 (2026-11-30)
	return _sim.command.resources.arrival_order(false) if _sim else none


## 그 차가 현장 지도에 들어오기 시작하는 자리 {start 차 중심(칸), heading, along 출동 경로 끝 방향으로 들어오는가}.
## 출동 중에 차량 배치를 골랐으면(아직 시뮬레이션에 넣기 전) 그 자리 기준
func entry_of(v: Vehicle) -> Dictionary:
	var target := v.pos
	var heading := v.heading
	var pick := int(placement.call()) if placement.is_valid() else -1
	if pick >= 0 and _sim.command.placement.is_empty():
		var opts := Placement.options(_sim)
		var j := _sim.units.vehicles_of_squad(Placement.squad_id(_sim)).find(v)
		var specs: Array = opts[pick].get("vehicles", []) if pick < opts.size() else []
		if j >= 0 and j < specs.size():
			var spec: Dictionary = specs[j]
			var sp: Array = spec.get("spawn", [floori(target.x), floori(target.y)])
			var h: Array = spec.get("heading", [heading.x, heading.y])
			target = Vector2(int(sp[0]) + 0.5, int(sp[1]) + 0.5)
			heading = Vector2(float(h[0]), float(h[1])).normalized()
	return {"start": _sim.command.resources.entry_start(v, target, heading), "heading": heading, "along": _along(heading)}


## 출동 경로 끝 방향(큰길을 따라 현장 지도로)으로 달려 들어오는 차인가 — 그런 차만 행렬에서 자기 차로로 곧장 이어진다
func _along(heading: Vector2) -> bool:
	return plan != null and plan.route.size() >= 2 and heading.dot(plan.end_heading()) > 0.7


## 그 차가 길 끝(지도에 닿는 곳)을 지나 더 달리는 거리 (칸, 음수 = 지도 밖에서 멈춤).
## 경로 끝 방향으로 들어오지 않는 차는 지도 바로 밖에서 멈춘다 (2026-12-09: 동쪽에서 들어오면 지도 동쪽 끝)
func _end_x(v: Vehicle) -> float:
	var e := entry_of(v)
	if plan == null or plan.route.is_empty():
		return -(v.length_cells * 0.5 + 1.0)
	var end := plan.route[plan.route.size() - 1]
	return ((e.start as Vector2) - end).dot(plan.end_heading()) if bool(e.along) else -(v.length_cells * 0.5 + 1.0)


## 행렬에서 index번째 차가 맨 앞차보다 늦게 들어오는 만큼의 거리 (칸)
func convoy_lag(index: int, v: Vehicle) -> float:
	return index * v.speed_cells * float(_sim._phase_params.value("arrival_gap_s"))


## 그 차가 경로를 따라 달린 거리 (칸, 음수 = 아직 안전센터를 나서기 전).
## 진행률 1에서 맨 앞차는 자기가 들어올 자리(시뮬레이션 차량이 출발하는 자리)에 닿고, 뒤차는 도착 간격만큼 뒤에 있다
func truck_distance(f: float, index: int, v: Vehicle) -> float:
	var lead_x := _end_x(convoy()[0]) if not convoy().is_empty() else _end_x(v)
	return clampf(f, 0.0, 1.0) * (plan.route_length() + lead_x) - convoy_lag(index, v) + (_end_x(v) - lead_x)


## 출동 중인 차의 자리 (칸): 안전센터에서 길을 따라 큰길로, 끝에서는 자기가 들어올 차로로 옮겨 탄다.
## 아직 안전센터를 나서지 않은 뒤차는 x가 아주 작은 값(-100000)
func truck_cell(f: float, index: int, v: Vehicle) -> Vector2:
	var d := truck_distance(f, index, v)
	if d < 0.0:
		return Vector2(-100000, 0)
	var total := maxf(1.0, plan.route_length())
	var at := plan.route_point(d / total)
	var e := entry_of(v)
	if bool(e.along):
		# 마지막 구간에서 자기 차로로 (큰길은 동서로 뻗어 있다). 맨 앞차가 도착하는 순간(진행률 1)의 자기 자리보다 앞서 끝낸다
		# — 뒤차는 그때 아직 지도에서 떨어져 있고, 거기서부터는 자기 차로를 따라 곧장 들어온다
		var shift := plan.num("lane_shift_cells", 40)
		var last := truck_distance(1.0, index, v)
		at.y += (float((e.start as Vector2).y) - plan.route[plan.route.size() - 1].y) * smoothstep(last - shift, last - shift * 0.4, d)
	return at


## 들어올 자리까지 남은 거리(칸)에 따른 그림 배율: 멀리서는 크게(원경에서 보이게), 다 오면 실제 크기
func truck_scale(remain: float) -> float:
	return lerpf(1.0, plan.num("truck_scale", 1.5), smoothstep(0.0, maxf(1.0, plan.num("truck_shrink_cells", 30)), remain))


## 도착한 뒤 아직 지도에 들어오지 않은 뒤차 [{vehicle, pos 칸, heading, remain 남은 거리}]:
## 들어올 자리로 달려오는 중 — 그 자리에 닿는 순간 시뮬레이션 차량이 이어받는다 (경로 끝 방향으로 들어오는 차만)
func followers() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _sim == null:
		return out
	var now := _sim.clock.tick + _sim.clock.alpha()
	for a in _sim.command.resources.arriving:
		# 늦게 오는 선착대(1착 구조대)는 출동 행렬 뒤차가 아니다 — 자기 시각에 지도 끝에서 들어온다
		if bool(a.started) or bool(a.get("late", false)):
			continue
		var v := _sim.units.get_vehicle(int(a.vehicle))
		if v == null or not _along(v.heading):
			continue
		var remain := maxf(0.0, (int(a.start_tick) - now) * SimClock.TICK_DT) * v.speed_cells
		out.append({"vehicle": v, "pos": (a.start as Vector2) - v.heading * remain, "heading": v.heading, "remain": remain})
	return out


## 출동 중 화면: 대상 건물의 연기 기둥, 길을 따라 달리는 출동 행렬, 안전센터 이름. 도착한 뒤에는 아직 들어오지 않은 뒤차만
func _draw_overlay() -> void:
	if _sim == null or not progress.is_valid() or plan == null:
		return
	var f := float(progress.call())
	# 도착 직후: 차량이 들어오기 시작할 때까지 행렬을 마지막 자리에 그대로 둔다 (그사이 사라졌다 나타나지 않게)
	var held := f < 0.0 and _hold_f >= 0.0 and _sim.command.resources.arriving.is_empty()
	if held:
		f = _hold_f
	# 화면 배율과 상관없이 같은 크기로 보이게 하는 배수 (멀리 본 도시에서도 글자·표시가 보이도록)
	var k := 1.0 / maxf(0.01, _icons.get_global_transform_with_canvas().get_scale().x)
	var font := PlanStyle.font()
	var trucks: Array[Dictionary] = []
	if f >= 0.0:
		_draw_plume()
		# 안전센터 이름
		var st: Rect2i = plan.station.rect
		_label(proj.to_screen(Vector2(st.get_center()), float(plan.station.floors) * plan.num("floor_m", 3.0)) + Vector2(0, -10) * k,
			str(plan.p.get("station_name", "119안전센터")), k, font, _color("station_top", Color("c0392b")))
		var list := convoy()
		var total := maxf(1.0, plan.route_length())
		var lead_end := total + (_end_x(list[0]) if not list.is_empty() else 0.0)
		for i in list.size():
			var v := list[i]
			var d := truck_distance(f, i, v)
			if d < 0.0:
				continue
			trucks.append({"vehicle": v, "pos": truck_cell(f, i, v), "heading": plan.route_heading(d / total),
				"remain": (1.0 - clampf(f, 0.0, 1.0)) * lead_end + convoy_lag(i, v), "moving": f < 1.0 and not held})
	else:
		trucks = followers()
	var now := Time.get_ticks_msec() / 1000.0
	for i in trucks.size():
		var t := trucks[i]
		var v: Vehicle = t.vehicle
		var sp := proj.to_screen(t.pos, 0.0)
		# 눈에 띄게: 차 둘레에 번쩍이는 빨간 빛 (화면에서 늘 같은 크기)
		var pulse := 0.5 + 0.5 * sin(now * 9.0 + i)
		_icons.draw_circle(sp, (15.0 + 5.0 * pulse) * k, Color(1.0, 0.15, 0.1, 0.16 + 0.14 * pulse))
		var art := SpriteArt.vehicle_set(v.type)
		var drawn := false
		if art != null:
			var anim := "drive" if art.frames("drive") > 0 and bool(t.get("moving", true)) else "idle"
			drawn = art.draw(_icons, anim, SpriteArt.dir8(t.heading), SpriteArt.frame_at(anim, art.frames(anim), v.id * 0.5), sp,
				Color.WHITE, Color(0, 0, 0, 0), truck_scale(float(t.remain)))
		if not drawn:
			_icons.draw_circle(sp, 9.0 * k, Color(v.color, 0.95))
			_icons.draw_arc(sp, 9.0 * k, 0.0, TAU, 20, Color.WHITE, 2.0 * k)
		_label(sp + Vector2(0, -26) * k, v.short_name, k, font, _color("label_box", Color("1f2933")))


## 화면에서 늘 같은 크기의 이름표: 짙은 바탕(box)에 흰 글자 — 밤 화면 분위기(어둡게·무채색)에서도 읽히게
func _label(at: Vector2, text: String, k: float, font: Font, box: Color) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	_icons.draw_set_transform(at, 0.0, Vector2(k, k))
	_icons.draw_rect(Rect2(-w * 0.5 - 6.0, -16.0, w + 12.0, 22.0), Color(box, 0.92))
	_icons.draw_string(font, Vector2(-w * 0.5, 0.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, _color("label_text", Color.WHITE))
	_icons.draw_set_transform(Vector2.ZERO)


## 대상 건물에서 오르는 연기 기둥 (기획안 4-4): 멀리서도 어디로 가는지 보인다. 바람이 부는 쪽으로 기운다.
## 밤에는 밑동에 불빛. 연기 덩이가 천천히 올라가며 커지고 옅어진다
func _draw_plume() -> void:
	var b := _sim.building
	var fp := b.footprint(b.levels()[0])
	var floors := 0
	for lv in b.levels():
		if b.floor_number(lv) >= 1:
			floors += 1
	var floor_m := plan.num("floor_m", 3.0)
	var base_h := maxf(1, floors) * floor_m
	var height := plan.num("plume_height_m", 45)
	var puffs := maxi(4, int(plan.num("plume_puffs", 12)))
	var r0 := plan.num("plume_radius_m", 4.0) * IsoProjection.PX_PER_M
	# 바람이 불어 가는 쪽 (칸 좌표): 불어 오는 쪽의 반대
	var rad := deg_to_rad(_sim.exposure.wind_from_deg)
	var lean := -Vector2(sin(rad), -cos(rad)) * plan.num("plume_lean_cells", 30)
	var center := Vector2(fp.get_center())
	var now := Time.get_ticks_msec() / 1000.0 * plan.num("plume_speed", 0.08)
	var col := _color("plume", Color("2b2d31"))
	# 가까이 보면(건물 외관) 옅게 — 둥근 판이 옥상·외벽을 덮었다 (2026-11-30 사용자)
	var zs := _icons.get_global_transform_with_canvas().get_scale().x
	var near := plan.num("plume_near_zoom", 0.6)
	var fade := lerpf(1.0, plan.num("plume_near_alpha", 0.3), smoothstep(near * 0.5, near, zs))
	if night > 0.3:
		# 밑동 불빛: 딱딱한 원 대신 바깥으로 옅어지는 여러 겹
		var glow := _color("plume_glow", Color("ff7a1a"))
		var gc := proj.to_screen(center, base_h)
		for g in 6:
			var gr := r0 * (0.5 + 0.25 * g)
			_icons.draw_circle(gc, gr, Color(glow, 0.1 * night * fade * (1.0 - g / 6.0)))
	# 덩이를 위(오래된 것)부터 그려 아래 새 덩이가 앞에 오게
	var order: Array = []
	for i in puffs:
		order.append([fposmod(float(i) / puffs + now, 1.0), i])
	order.sort_custom(func(m: Array, n: Array) -> bool: return float(m[0]) > float(n[0]))
	var base_a := plan.num("plume_alpha", 0.8) * fade
	for o: Array in order:
		var u: float = o[0]
		var i: int = o[1]
		# 덩이마다 조금씩 옆으로 비켜 뭉게뭉게, 위로 갈수록 커지고 옅어진다 (2026-11-30: 단색 원 → 연기 그림)
		var sway := Vector2(sin(i * 2.4) * r0 * 0.5 * (0.3 + u), cos(i * 1.7) * r0 * 0.25)
		var at := proj.to_screen(center + lean * u * u, base_h + height * u) + sway
		var size := r0 * 2.0 * (0.8 + 2.4 * u)
		var a := col.a * (1.0 - pow(u, 1.5)) * minf(1.0, u * 8.0) * base_a
		# 연기 그림은 밝은 결이 있어 색을 조금 밝혀 곱한다 (검은 단색 판이 되지 않게)
		if not FxArt.draw_billow(_icons, at, size, i * 7 + 3, Color(col.lightened(0.35), a)):
			_icons.draw_circle(at, size * 0.5, Color(col, a * 0.5))
