class_name FloorBarView
extends Control
## 왼쪽 층 막대 = 반투명 입체 건물 모형 (2026-12-11 사용자 결정 — 예전 평면 입면 R16·기획안 9-2를 바꿈).
## 층마다 유리 상자 하나를 쌓는다: 본 불(빨강·불꽃)·짙은 연기(회색)·대원 수, 지금 보는 층은 노란 테두리.
## 아래 땅판 = 외부(누르면 외부 화면, A면 쪽 도로·면 글자·북쪽 표시). 땅판 아래: ↺ ↻ 외부 화면 돌리기·보이는 면·자동 돌리기
## (예전 따로 있던 나침반을 합침 — 모형도 화면과 같은 방향으로 돈다). 지하층은 땅판 아래에, 상세하지 않은 층은 한 덩어리로.
## 층 클릭 = 그 층 내부 화면, 땅판 클릭 = 외부 화면, 층 우클릭 = 고른 분대에게 그 층 임무, 휠 = 한 칸씩.
## 불·연기는 본 것만 (정보 안개 규칙). 수치·색은 data/ui/floor_model.json.

signal floor_pressed(level: int, exterior: bool)
## 층 칸을 우클릭했다 (화면 좌표) — 분대를 골랐으면 그 층 임무 지시 창이 뜬다
signal floor_ordered(level: int, screen_pos: Vector2)
## 휠: 한 칸 오르내림 (+1 위, -1 아래). 순서(외부 보기 포함)는 world가 정한다
signal floor_step(direction: int)
## 외부 화면 돌리기 (-1 왼쪽 · +1 오른쪽)
signal turn_requested(step: int)

const PATH := "res://data/ui/floor_model.json"

static var _cfg: Dictionary = {}

var sim: SimWorld
## 지금 보는 층, 외부 보기 중인가 (땅판이 강조된다)
var current := 1
var exterior := false
## 층 -> true (본 불 / 짙은 연기), 층 -> 대원 수
var fire: Dictionary = {}
var smoke: Dictionary = {}
var crews: Dictionary = {}
## 모형을 그리는 방향 (화면과 같은 0~3), 돌리기 단추가 듣는가 (외부 입체 화면에서만), 보이는 면 글자
var turn := 0
var rotatable := false
var faces_text := ""
## 위 → 아래 순서의 항목 {kind: "floor"|"gap"|"ground", level, text, rect(누르는 곳), y(위 가운데), h}
var _rows: Array[Dictionary] = []
## 아래 → 위 순서의 층 (휠 이동용)
var _order: Array[int] = []
var _row_h := 30.0
## 마우스를 올린 항목 (_rows index, -1 = 없음) / 단추 ("left"·"right"·"auto", "" = 없음)
var _hover := -1
var _hover_btn := ""
## 단추 자리
var _btns: Dictionary = {}
## 모형 기하: 화면 방향 바닥 크기(칸 비율) W·H, 한 칸의 화면 x·y 크기, 땅판 여유
var _w := 1.0
var _h := 1.0
var _kx := 1.0
var _ky := 1.0
var _margin := 0.0
var _ground_y := 0.0
var _slab_d2 := 0.0


static func cfg() -> Dictionary:
	if _cfg.is_empty():
		var data: Variant = JsonData.load_file(PATH)
		_cfg = data if data is Dictionary else {}
	return _cfg


static func num(key: String, fallback := 0.0) -> float:
	return float(cfg().get(key, fallback))


static func col(key: String, fallback := Color.WHITE) -> Color:
	var c: Dictionary = cfg().get("colors", {})
	return Color(str(c[key])) if c.has(key) else fallback


func setup(p_sim: SimWorld) -> void:
	sim = p_sim
	mouse_filter = Control.MOUSE_FILTER_STOP
	_order = sim.building.levels()
	_order.sort_custom(func(a: int, b: int) -> bool: return sim.building.floor_number(a) < sim.building.floor_number(b))
	fit(600.0)


## 화면 방향을 바꾼다 (World가 부른다)
func set_turn(p_turn: int, p_rotatable: bool, p_faces: String) -> void:
	if p_turn == turn and p_rotatable == rotatable and p_faces == faces_text:
		return
	turn = p_turn
	rotatable = p_rotatable
	faces_text = p_faces
	_layout()


## 쓸 수 있는 높이에 맞춰 층 칸 높이를 정한다
func fit(max_h: float) -> void:
	_geometry()
	var above := 0
	var below := 0
	var extras := 4.0 + _diamond_h() * 0.5 + _slab_d2 * 2.0 + num("controls_h", 54)
	for i in _order.size():
		if sim.building.floor_number(_order[i]) >= 1:
			above += 1
		else:
			below += 1
		if i > 0 and _gap_between(_order[i - 1], _order[i]) != "":
			extras += num("gap_h", 14)
	if below > 0:
		extras += num("basement_gap", 6) + _diamond_h() * 0.5
	_row_h = clampf((max_h - extras) / maxf(1.0, above + below), num("row_min", 12), num("row_max", 30))
	_layout()


func _gap_between(lower: int, upper: int) -> String:
	var a: int = sim.building.floor_number(lower)
	var b: int = sim.building.floor_number(upper)
	# 지하1층 바로 위는 1층 (0층 없음)
	if b - a <= 1 or a == -1 and b == 1:
		return ""
	var lo: int = a + 1 if a + 1 != 0 else 1
	var hi: int = b - 1 if b - 1 != 0 else -1
	return _short(lo) if lo == hi else "%s~%s" % [_short(lo).trim_suffix("층"), _short(hi)]


static func _short(n: int) -> String:
	return "지하%d층" % -n if n < 0 else "%d층" % n


## 바닥 크기(화면 방향으로 돌림)와 한 칸 크기: 모형 바닥 마름모 너비가 building_w 가 되게
func _geometry() -> void:
	var fp := sim.building.footprint(_ground_level())
	var fw := maxf(1.0, float(fp.size.x))
	var fh := maxf(1.0, float(fp.size.y))
	_w = fh if turn % 2 == 1 else fw
	_h = fw if turn % 2 == 1 else fh
	_kx = num("building_w", 92) / (_w + _h)
	_ky = _kx * IsoProjection.HALF_H / IsoProjection.HALF_W
	_margin = (num("slab_w", 156) - num("building_w", 92)) / 4.0 / _kx
	_slab_d2 = (_w + _h + 4.0 * _margin) * _ky * 0.5


func _diamond_h() -> float:
	return (_w + _h) * _ky


## 바닥 칸 좌표(화면 방향, 바닥 가운데가 0) → 모형 화면 위치 (바닥 가운데의 화면 y = cy)
func _iso(u: float, v: float, cy: float) -> Vector2:
	return Vector2(num("model_x", 82) + (u - v) * _kx, cy + (u + v) * _ky)


## 바닥 네 모서리 (위·오른쪽·아래·왼쪽) — 여유 m 만큼 넓힌 것 (땅판)
func _diamond(cy: float, m := 0.0) -> PackedVector2Array:
	var hw := _w * 0.5 + m
	var hh := _h * 0.5 + m
	return PackedVector2Array([_iso(-hw, -hh, cy), _iso(hw, -hh, cy), _iso(hw, hh, cy), _iso(-hw, hh, cy)])


## 위에서 아래로 쌓아 자리를 정한다 (그리기 좌표는 위가 0)
func _layout() -> void:
	_geometry()
	var d2 := _diamond_h() * 0.5
	var ground_lv := _ground_level()
	var items: Array[Dictionary] = []
	var basements: Array[Dictionary] = []
	for i in _order.size():
		var lv := _order[i]
		var it := {"kind": "floor", "level": lv, "text": _short(sim.building.floor_number(lv))}
		var gap := _gap_between(_order[i - 1], lv) if i > 0 else ""
		if sim.building.floor_number(lv) >= 1:
			if gap != "" and sim.building.floor_number(_order[i - 1]) >= 1:
				items.append({"kind": "gap", "level": -999, "text": gap})
			items.append(it)
		else:
			basements.append(it)
	items.reverse()
	basements.reverse()
	# 위층부터: y = 그 층 바닥 가운데의 위쪽 끝(천장 가운데) 화면 y
	var y := 4.0 + d2
	var label_x := _label_x()
	for idx in items.size():
		var it := items[idx]
		var h: float = _row_h if it.kind == "floor" else num("gap_h", 14)
		it.y = y
		it.h = h
		_shape(it, label_x)
		y += h
	_ground_y = y
	var ground := {"kind": "ground", "level": ground_lv, "text": "외부"}
	ground.y = y
	ground.h = 0.0
	ground.rect = Rect2(num("model_x", 82) - 30.0, y + d2 + 2.0, 60.0, maxf(6.0, _slab_d2 - d2 - 2.0))
	items.append(ground)
	# 지하층: 땅판 아래
	var by := y + _slab_d2 + num("basement_gap", 6)
	for it in basements:
		it.y = by
		it.h = _row_h
		_shape(it, label_x)
		items.append(it)
		by += _row_h
	var bottom := (by + d2) if not basements.is_empty() else (y + _slab_d2)
	# 단추 줄: ↺ 보이는 면 ↻ / 자동 돌리기
	var bw := num("button_w", 30)
	var bh := num("button_h", 24)
	var left := num("model_x", 82) - num("slab_w", 156) * 0.5
	var cy := bottom + 6.0 + num("slab_thick", 5)
	_btns = {
		"left": Rect2(left, cy, bw, bh),
		"right": Rect2(left + num("slab_w", 156) - bw, cy, bw, bh),
		"auto": Rect2(left, cy + bh + 4.0, num("slab_w", 156), 18.0),
	}
	_rows = items
	custom_minimum_size = Vector2(num("width", 200), cy + bh + 26.0)
	size = custom_minimum_size
	queue_redraw()


## 층 글자 왼쪽 x (땅판 오른쪽 끝 바깥)
func _label_x() -> float:
	return num("model_x", 82) + num("slab_w", 156) * 0.5 + 4.0


## 층 상자의 누르는 곳: 보이는 모양(옆면 둘 + 윗면) 다각형과 글자 칸. rect = 앞 모서리 가운데를 둘러싼 칸 (테스트·도움말 자리)
func _shape(it: Dictionary, label_x: float) -> void:
	var y: float = it.y
	var h: float = it.h
	var base := _diamond(y + h)
	var top := _diamond(y)
	it.poly = PackedVector2Array([base[1], base[2], base[3], top[3], top[0], top[1]])
	var my := (base[1].y + top[1].y) * 0.5
	it.label_y = my
	it.label = Rect2(label_x - 2.0, my - h * 0.5, num("width", 200) - label_x, h)
	var front := (base[2] + top[2]) * 0.5
	it.rect = Rect2(front - Vector2(8.0, h * 0.3), Vector2(16.0, h * 0.6))


## 바깥이 있는 층 (맨 아래 index 층)
func _ground_level() -> int:
	return sim.building.levels()[0]


## 점이 있는 항목: 층 → 땅판 (단추는 따로)
func _row_at(p: Vector2) -> Dictionary:
	for it in _rows:
		if it.kind != "ground" and (Geometry2D.is_point_in_polygon(p, it.poly) or (it.label as Rect2).has_point(p)):
			return it
	for it in _rows:
		if it.kind == "ground" and Geometry2D.is_point_in_polygon(p, _diamond(_ground_y, _margin)):
			return it
	return {}


func _button_at(p: Vector2) -> String:
	for k: String in _btns:
		if (_btns[k] as Rect2).has_point(p):
			return k
	return ""


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and (_hover >= 0 or _hover_btn != ""):
		_hover = -1
		_hover_btn = ""
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var btn := _button_at(event.position)
		var it := _row_at(event.position) if btn == "" else {}
		var h := _rows.find(it) if not it.is_empty() and it.kind != "gap" else -1
		if h != _hover or btn != _hover_btn:
			_hover = h
			_hover_btn = btn
			queue_redraw()
		return
	if not event is InputEventMouseButton or not event.pressed:
		return
	match event.button_index:
		MOUSE_BUTTON_LEFT:
			var btn := _button_at(event.position)
			if btn == "left" or btn == "right":
				if rotatable:
					turn_requested.emit(-1 if btn == "left" else 1)
			elif btn == "auto":
				ViewTurn.auto_on = not ViewTurn.auto_on
				queue_redraw()
			else:
				var it := _row_at(event.position)
				if not it.is_empty() and it.kind != "gap":
					floor_pressed.emit(int(it.level), it.kind == "ground")
			accept_event()
		MOUSE_BUTTON_RIGHT:
			# 분대를 고른 채 층 우클릭 → 그 층 임무 지시 창 (2026-11-16)
			var it := _row_at(event.position)
			if not it.is_empty() and it.kind == "floor":
				floor_ordered.emit(int(it.level), get_global_rect().position + event.position)
			accept_event()
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			floor_step.emit(1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1)
			accept_event()


func _get_tooltip(at_position: Vector2) -> String:
	match _button_at(at_position):
		"left":
			return "외부 화면 왼쪽으로 돌리기 ( , 키)" if rotatable else "내부 화면은 늘 기본 방향입니다 (무전·상황판과 같은 방향)"
		"right":
			return "외부 화면 오른쪽으로 돌리기 ( . 키)" if rotatable else "내부 화면은 늘 기본 방향입니다 (무전·상황판과 같은 방향)"
		"auto":
			return "자동 돌리기: 지휘관이 건물 모퉁이를 돌아 안 보이던 면 쪽으로 가면 그 면이 보이게 화면을 돌립니다"
	var it := _row_at(at_position)
	if it.is_empty():
		return ""
	match it.kind:
		"gap":
			return "%s — 이 판에서는 계단·승강기로 지나가는 층 (상세 계산 없음)" % it.text
		"ground":
			return "외부 (%s 바깥) — 클릭: 외부 화면\n휠: 한 층씩 오르내림 (PgUp·PgDn)" % sim.building.floor_name(int(it.level))
	var lv := int(it.level)
	var parts: PackedStringArray = [sim.building.floor_name(lv)]
	if fire.has(lv):
		parts.append("불 확인")
	elif smoke.has(lv):
		parts.append("짙은 연기 확인")
	parts.append("대원 %d명" % int(crews.get(lv, 0)))
	return " · ".join(parts) + "\n클릭: 이 층 내부 화면 · 우클릭: 고른 분대에게 이 층 임무 · 휠: 한 층씩 오르내림 (PgUp·PgDn)"


func _draw() -> void:
	if sim == null:
		return
	draw_rect(Rect2(Vector2.ZERO, size), col("bg"))
	var font := get_theme_default_font()
	_draw_slab(font)
	# 아래층부터 위로 (위층 상자가 아래층 위 모서리를 덮는다)
	var tops := _rows.filter(func(it: Dictionary) -> bool: return it.kind != "ground")
	tops.reverse()
	var top_floor: Dictionary = {}
	for it: Dictionary in _rows:
		if it.kind == "floor" and sim.building.floor_number(int(it.level)) >= 1:
			top_floor = it
			break
	for it: Dictionary in tops:
		_draw_box(it, it == top_floor, font)
	_draw_controls(font)


## 층 상자 하나 (반투명 유리): 뒤 모서리 → 보이는 두 면(불·연기 색, 창) → 앞 모서리 → (맨 위층) 지붕
func _draw_box(it: Dictionary, roof: bool, font: Font) -> void:
	var y: float = it.y
	var h: float = it.h
	var base := _diamond(y + h)
	var top := _diamond(y)
	var gap: bool = it.kind == "gap"
	var lv := int(it.level)
	var basement: bool = not gap and sim.building.floor_number(lv) < 1
	var on_fire := not gap and fire.has(lv)
	var smoky := not gap and smoke.has(lv)
	var back := col("edge_back")
	# 뒤 모서리 (유리 너머로 흐리게)
	draw_line(base[0], top[0], back, 1.0)
	draw_line(base[3], base[0], back, 1.0)
	draw_line(base[0], base[1], back, 1.0)
	# 보이는 두 면: 오른쪽 아래(1→2), 왼쪽 아래(2→3)
	var face_u := PackedVector2Array([base[1], base[2], top[2], top[1]])
	var face_v := PackedVector2Array([base[2], base[3], top[3], top[2]])
	var cu := col("basement") if basement else col("wall_u")
	var cv := col("basement") if basement else col("wall_v")
	if gap:
		cu = Color(cu, cu.a * 0.4)
		cv = Color(cv, cv.a * 0.4)
	draw_colored_polygon(face_u, cu)
	draw_colored_polygon(face_v, cv)
	for f in [face_u, face_v]:
		if smoky:
			draw_colored_polygon(f, col("smoke"))
		if on_fire:
			draw_colored_polygon(f, col("fire"))
	if not gap:
		_draw_windows(base, top, on_fire)
	else:
		# 줄인 층: 물결 두 줄
		for k in 2:
			var yy := y + _diamond_h() * 0.5 + 4.0 + k * 5.0
			var pts := PackedVector2Array()
			var x0 := num("model_x", 82) - num("building_w", 92) * 0.5
			for s in 9:
				pts.append(Vector2(x0 + s * num("building_w", 92) / 8.0, yy + (2.0 if s % 2 == 0 else -2.0)))
			draw_polyline(pts, col("edge"), 1.0)
	if roof:
		draw_colored_polygon(top, col("roof"))
		draw_polyline(PackedVector2Array([top[0], top[1], top[2], top[3], top[0]]), col("edge"), 1.0)
	# 앞 모서리
	var edge := col("edge")
	for k in [1, 2, 3]:
		draw_line(base[k], top[k], edge, 1.0)
	draw_polyline(PackedVector2Array([base[1], base[2], base[3]]), edge, 1.0)
	draw_polyline(PackedVector2Array([top[1], top[2], top[3]]), edge, 1.0)
	# 글자: 층 이름 · 불 · 대원 수 (오른쪽)
	var lx := _label_x() + 2.0
	var my: float = it.label_y
	var fs := int(num("label_font", 13)) if _row_h >= 18.0 else int(num("small_font", 11))
	if gap:
		draw_string(font, Vector2(lx, my + 4.0), it.text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(num("small_font", 11)), col("dim"))
		return
	var tc := Color("f87171") if on_fire else (Color("cbd5e1") if smoky else col("text"))
	draw_string_outline(font, Vector2(lx, my + fs * 0.38), it.text, HORIZONTAL_ALIGNMENT_LEFT, 52, fs, 3, Color(0, 0, 0, 0.6))
	draw_string(font, Vector2(lx, my + fs * 0.38), it.text, HORIZONTAL_ALIGNMENT_LEFT, 52, fs, tc)
	if on_fire:
		_draw_flame(Vector2(lx + 50.0, my), minf(h * 0.42, 9.0))
	var n := int(crews.get(lv, 0))
	if n > 0:
		var cx := lx + 64.0
		draw_circle(Vector2(cx, my), minf(h * 0.25, 5.0), col("crew"))
		draw_string(font, Vector2(cx + 6.0, my + fs * 0.38), str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col("crew"))
	# 지금 보는 층 / 마우스를 올린 층: 보이는 두 면 둘레
	var outline := PackedVector2Array([base[1], base[2], base[3], top[3], top[2], top[1], base[1]])
	if lv == current and not exterior:
		draw_polyline(outline, PlanStyle.SELECTION, 2.0)
		draw_colored_polygon(PackedVector2Array([Vector2(0, my - 5), Vector2(6, my), Vector2(0, my + 5)]), PlanStyle.SELECTION)
	if _hover >= 0 and _hover < _rows.size() and _rows[_hover] == it:
		draw_polyline(outline, PlanStyle.ENTRY_POINT, 2.5)


## 보이는 두 면의 창 (불이 보인 층은 주황 불빛)
func _draw_windows(base: PackedVector2Array, top: PackedVector2Array, on_fire: bool) -> void:
	var n := int(num("windows_per_face", 3))
	var c := col("fire_window") if on_fire else col("window")
	for pair: Array in [[1, 2], [2, 3]]:
		var a0: Vector2 = base[pair[0]]
		var a1: Vector2 = base[pair[1]]
		var up: Vector2 = top[pair[0]] - base[pair[0]]
		for k in n:
			var t0 := (k + 0.22) / n
			var t1 := (k + 0.78) / n
			var p0 := a0.lerp(a1, t0)
			var p1 := a0.lerp(a1, t1)
			draw_colored_polygon(PackedVector2Array([p0 + up * 0.3, p1 + up * 0.3, p1 + up * 0.72, p0 + up * 0.72]), c)


## 땅판: 바닥 칠·A면 쪽 도로·면 글자(보이는 면은 노랑)·북쪽 표시, 외부 화면이면 노란 테두리
func _draw_slab(font: Font) -> void:
	var gy := _ground_y
	var slab := _diamond(gy, _margin)
	var th := Vector2(0, num("slab_thick", 5))
	draw_colored_polygon(PackedVector2Array([slab[1], slab[2], slab[2] + th, slab[1] + th]), col("slab_side").darkened(0.2))
	draw_colored_polygon(PackedVector2Array([slab[2], slab[3], slab[3] + th, slab[2] + th]), col("slab_side"))
	draw_colored_polygon(slab, col("slab"))
	# A면 쪽 도로 띠
	var faces: Dictionary = sim.building.faces
	var a_n := _view_normal(str(faces.get("A", "south")))
	if a_n != Vector2.ZERO:
		var strip := _side_strip(a_n, gy, 0.5, 1.0)
		draw_colored_polygon(strip, col("road"))
		var mid0 := strip[0].lerp(strip[3], 0.5)
		var mid1 := strip[1].lerp(strip[2], 0.5)
		draw_dashed_line(mid0, mid1, col("road_line"), 1.0, 4.0)
	var on := exterior
	var hov: bool = _hover >= 0 and _hover < _rows.size() and _rows[_hover].kind == "ground"
	var ec := PlanStyle.ENTRY_POINT if hov else (PlanStyle.SELECTION if on else col("slab_edge"))
	draw_polyline(PackedVector2Array([slab[0], slab[1], slab[2], slab[3], slab[0]]), ec, 2.5 if (on or hov) else 1.0)
	# 면 글자
	var ff := int(num("face_font", 12))
	for key: String in faces:
		var n := _view_normal(str(faces[key]))
		if n == Vector2.ZERO:
			continue
		var reach := (_w * 0.5 if absf(n.x) > 0.5 else _h * 0.5) + _margin * 0.32
		var p := _iso(n.x * reach, n.y * reach, gy)
		var front := n.x + n.y > 0.01
		draw_string_outline(font, p + Vector2(-4, 5), key, HORIZONTAL_ALIGNMENT_LEFT, -1, ff, 3, Color(0, 0, 0, 0.7))
		draw_string(font, p + Vector2(-4, 5), key, HORIZONTAL_ALIGNMENT_LEFT, -1, ff, col("face_front") if front else col("face"))
	# 북쪽 표시 (땅판 가장자리 바깥쪽)
	var nn := IsoProjection._rot(Vector2(0, -1), turn)
	var nreach := (_w * 0.5 if absf(nn.x) > 0.5 else _h * 0.5) + _margin * 0.85
	var np := _iso(nn.x * nreach, nn.y * nreach, gy)
	var dir := (_iso(nn.x, nn.y, gy) - _iso(0, 0, gy)).normalized()
	var side := Vector2(-dir.y, dir.x) * 4.0
	draw_colored_polygon(PackedVector2Array([np + dir * 6.0, np + side, np - side]), col("north"))
	draw_string_outline(font, np - dir * 9.0 + Vector2(-4, 4), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, 3, Color.BLACK)
	draw_string(font, np - dir * 9.0 + Vector2(-4, 4), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color.WHITE)
	# 외부 글자 (땅판 오른쪽)
	var lx := _label_x() + 2.0
	draw_string_outline(font, Vector2(lx, gy + _slab_d2 * 0.62), "외부", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 3, Color(0, 0, 0, 0.7))
	draw_string(font, Vector2(lx, gy + _slab_d2 * 0.62), "외부", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, PlanStyle.SELECTION if on else Color("86efac"))


## 땅판에서 한쪽 가장자리 띠 (건물 쪽 a ~ 바깥 b, 여유 비율)
func _side_strip(n: Vector2, gy: float, a: float, b: float) -> PackedVector2Array:
	var hw := _w * 0.5 + _margin
	var hh := _h * 0.5 + _margin
	var pts: Array[Vector2] = []
	if absf(n.y) > 0.5:
		var v0 := n.y * (_h * 0.5 + _margin * a)
		var v1 := n.y * (_h * 0.5 + _margin * b)
		pts = [Vector2(-hw, v0), Vector2(hw, v0), Vector2(hw, v1), Vector2(-hw, v1)]
	else:
		var u0 := n.x * (_w * 0.5 + _margin * a)
		var u1 := n.x * (_w * 0.5 + _margin * b)
		pts = [Vector2(u0, -hh), Vector2(u0, hh), Vector2(u1, hh), Vector2(u1, -hh)]
	var out := PackedVector2Array()
	for p in pts:
		out.append(_iso(p.x, p.y, gy))
	return out


## 건물 면 방향(south·north·east·west) → 모형 방향으로 돌린 바깥 법선
func _view_normal(dir: String) -> Vector2:
	var n := Vector2.ZERO
	match dir:
		"south":
			n = Vector2(0, 1)
		"north":
			n = Vector2(0, -1)
		"east":
			n = Vector2(1, 0)
		"west":
			n = Vector2(-1, 0)
	return IsoProjection._rot(n, turn) if n != Vector2.ZERO else n


## 땅판 아래: ↺ 보이는 면 ↻, 자동 돌리기
func _draw_controls(font: Font) -> void:
	for k: String in ["left", "right"]:
		var r: Rect2 = _btns[k]
		var bg := col("button_hover") if _hover_btn == k and rotatable else col("button")
		draw_rect(r, bg)
		draw_rect(r, col("edge_back"), false, 1.0)
		var t := "↺" if k == "left" else "↻"
		draw_string(font, Vector2(r.position.x, r.position.y + r.size.y * 0.5 + 6.0), t, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 17, col("text") if rotatable else col("dim"))
	var l: Rect2 = _btns["left"]
	var mid := Rect2(l.end.x, l.position.y, (_btns["right"] as Rect2).position.x - l.end.x, l.size.y)
	var text := ("보이는 면 %s" % faces_text) if rotatable and faces_text != "" else "내부 — 기본 방향"
	draw_string(font, Vector2(mid.position.x, mid.position.y + mid.size.y * 0.5 + 5.0), text, HORIZONTAL_ALIGNMENT_CENTER, mid.size.x, int(num("small_font", 11)) + 1, col("text") if rotatable else col("dim"))
	var a: Rect2 = _btns["auto"]
	var box := Rect2(a.position.x + 2.0, a.position.y + 3.0, 12.0, 12.0)
	draw_rect(box, col("button"))
	draw_rect(box, col("edge") if _hover_btn == "auto" else col("edge_back"), false, 1.0)
	if ViewTurn.auto_on:
		draw_polyline(PackedVector2Array([box.position + Vector2(2, 6), box.position + Vector2(5, 9), box.position + Vector2(10, 3)]), col("face_front"), 2.0)
	draw_string(font, Vector2(box.end.x + 5.0, a.position.y + 14.0), "자동 돌리기", HORIZONTAL_ALIGNMENT_LEFT, -1, int(num("small_font", 11)) + 1, col("text"))


func _draw_flame(c: Vector2, s: float) -> void:
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s), c + Vector2(s * 0.7, s * 0.6), c + Vector2(-s * 0.7, s * 0.6)]), Color("f97316"))
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s * 0.3), c + Vector2(s * 0.35, s * 0.6), c + Vector2(-s * 0.35, s * 0.6)]), Color("fde047"))
