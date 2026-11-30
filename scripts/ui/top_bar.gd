class_name TopBar
extends Control
## 위 가운데 상단 바 (2026-11-30 사용자 결정 — 시계·상황 줄·단계 줄·배속 단추 세 줄이 따로 놀아 어색했다).
## 한 줄 캡슐: 시간 | ● 전략 | ② 지금 단계 | ↘ 바람 | ❚❚ 1× 2× 4×. 자세한 것(신고 후 경과, 8단계 전체, 풍향 이름)은 마우스를 올리면 툴팁으로.
## 전략을 누르면 지휘권 선언·전략 변경 창, 배속 칸을 누르면 정지·배속. 모양 수치는 data/ui/top_bar.json

signal strategy_pressed
signal pause_pressed
signal speed_pressed(step: float)

const PATH := "res://data/ui/top_bar.json"
const DIRS := ["북", "북동", "동", "남동", "남", "남서", "서", "북서"]

var sim: SimWorld
## 배속 단계 (phase_params speed_steps)
var steps: Array = [1, 2, 4]
## 지도 방향(칸 단위) → 화면 방향. World 가 넣는다 (입체 화면은 북쪽이 화면 위가 아니다). 없으면 북쪽 = 화면 위
var map_dir_fn := Callable()

var height := 40.0
var radius := 12.0
var top := 8.0
var pad := 16.0
var gap := 26.0
var time_px := 21
var text_px := 14
var seg_w := 34.0
var shadow_px := 10.0
var _c: Dictionary = {}
var _strategy_colors: Dictionary = {}
var _bold: FontVariation

## 칸 자리 (그리기·클릭·툴팁): 이름 -> Rect2
var _rects: Dictionary = {}
var _hover := ""
var _refresh := 0.0


func setup(p_sim: SimWorld, p_steps: Array) -> void:
	sim = p_sim
	steps = p_steps
	mouse_filter = Control.MOUSE_FILTER_STOP
	tooltip_text = " "
	_load()
	_bold = FontVariation.new()
	_bold.base_font = get_theme_default_font()
	_bold.variation_embolden = 0.7


func _load() -> void:
	var data: Dictionary = {}
	var f := FileAccess.open(PATH, FileAccess.READ)
	if f:
		var parsed: Variant = JSON.parse_string(f.get_as_text())
		if parsed is Dictionary:
			data = parsed
	height = float(_v(data, "height", height))
	radius = float(_v(data, "radius", radius))
	top = float(_v(data, "top", top))
	pad = float(_v(data, "pad", pad))
	gap = float(_v(data, "gap", gap))
	time_px = int(_v(data, "time_px", time_px))
	text_px = int(_v(data, "text_px", text_px))
	seg_w = float(_v(data, "seg_w", seg_w))
	shadow_px = float(_v(data, "shadow_px", shadow_px))
	var cols: Dictionary = data.get("colors", {})
	for k in ["bg", "border", "highlight", "divider", "text", "dim", "time", "paused", "accent", "accent_ink", "hover", "track", "wind"]:
		_c[k] = Color(str(cols.get(k, "#ffffff")))
	var sc: Dictionary = cols.get("strategy", {})
	for k: String in sc:
		_strategy_colors[k] = Color(str(sc[k]))


static func _v(data: Dictionary, key: String, fallback: Variant) -> Variant:
	var e: Variant = data.get(key)
	if e is Dictionary and (e as Dictionary).has("value"):
		return e["value"]
	return fallback


func _process(delta: float) -> void:
	if sim == null:
		return
	_refresh -= delta
	# 미선언 전략 점이 숨 쉬듯 깜빡이므로 그동안은 매 프레임, 아니면 0.1초마다
	if _refresh <= 0.0 or not sim.command.declared():
		_refresh = 0.1
		_layout()
		size = custom_minimum_size
		queue_redraw()


# --- 보이는 값 (점검에도 쓴다) ---

## 시계 글 "06:11" (신고 후 경과)
func time_text() -> String:
	var t := int(sim.since_call_s())
	return "%02d:%02d" % [floori(t / 60.0), t % 60]


func strategy_text() -> String:
	if not sim.command.declared():
		return "전략 미선언"
	return "%s 전략" % CommandSystem.STRATEGY_NAMES[sim.command.strategy]


func _strategy_color() -> Color:
	var key: String = CommandSystem.STRATEGY_NAMES[sim.command.strategy] if sim.command.declared() else "미선언"
	return _strategy_colors.get(key, _c.accent)


## 지금 단계 이름 (번호는 원으로 따로 그린다)
func phase_text() -> String:
	return str(PhaseSystem.PHASE_NAMES[sim.phases.phase])


func wind_text() -> String:
	if sim.exposure.wind_mps <= 0.0:
		return "바람 없음"
	return "%.0fm/s" % sim.exposure.wind_mps


func wind_name() -> String:
	if sim.exposure.wind_mps <= 0.0:
		return "바람 없음"
	return "%s풍 %.0fm/s" % [DIRS[roundi(fposmod(sim.exposure.wind_from_deg, 360.0) / 45.0) % 8], sim.exposure.wind_mps]


## 바람이 불어 가는 화면 방향 (단위 벡터)
func wind_screen_dir() -> Vector2:
	var to := deg_to_rad(sim.exposure.wind_from_deg + 180.0)
	var map_dir := Vector2(sin(to), -cos(to))  # 칸 좌표: 북쪽 = -y
	if map_dir_fn.is_valid():
		var d: Vector2 = map_dir_fn.call(map_dir)
		if d.length() > 0.001:
			return d.normalized()
	return map_dir


func paused() -> bool:
	return sim.clock.paused


## 지금 고른 배속 칸 번호 (정지 중이면 -1)
func speed_index() -> int:
	if sim.clock.paused:
		return -1
	var base := 1.0 if sim.view_only else maxf(0.01, sim.field_scale)
	for i in steps.size():
		if is_equal_approx(sim.clock.speed / base, float(steps[i])):
			return i
	return -1


## 정지 칸을 쓸 수 있는가 (악조건은 정지 없음)
func pause_enabled() -> bool:
	return sim.view_only or sim.decision_pause


func press_pause() -> void:
	if pause_enabled():
		pause_pressed.emit()


func press_speed(i: int) -> void:
	if i >= 0 and i < steps.size():
		speed_pressed.emit(float(steps[i]))


# --- 자리 계산 ---

func _font() -> Font:
	return get_theme_default_font()


func _tw(text: String, px: int, bold := false) -> float:
	return (_bold if bold else _font()).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x


## 시계 숫자 한 칸 폭 (숫자마다 폭이 달라 시계가 흔들리지 않게 고정 폭 칸에 그린다)
func _digit_w() -> float:
	var w := 0.0
	for d in "0123456789":
		w = maxf(w, _tw(d, time_px, true))
	return w


func _layout() -> void:
	_rects.clear()
	var widths: Array[Array] = [
		["time", _digit_w() * 4.0 + _tw(":", time_px, true)],
		["strategy", 14.0 + _tw(strategy_text(), text_px, true)],
		["phase", 24.0 + _tw(phase_text(), text_px)],
		["wind", (22.0 if sim.exposure.wind_mps > 0.0 else 0.0) + _tw(wind_text(), text_px)],
		["speed", seg_w * (steps.size() + 1)],
	]
	var total := pad * 2.0
	for w in widths:
		total += float(w[1])
	total += gap * (widths.size() - 1)
	custom_minimum_size = Vector2(ceilf(total), height)
	var x := pad
	for w in widths:
		_rects[w[0]] = Rect2(x, 0, float(w[1]), height)
		x += float(w[1]) + gap
	var sp: Rect2 = _rects.speed
	_rects["seg_pause"] = Rect2(sp.position.x, 0, seg_w, height)
	for i in steps.size():
		_rects["seg_%d" % i] = Rect2(sp.position.x + seg_w * (i + 1), 0, seg_w, height)


# --- 그리기 ---

func _draw() -> void:
	if sim == null:
		return
	if _rects.is_empty():
		_layout()
	var r := Rect2(Vector2.ZERO, custom_minimum_size)
	# 캡슐: 부드러운 그림자 + 얇은 테두리 + 위쪽 안 빛
	var sb := StyleBoxFlat.new()
	sb.bg_color = _c.bg
	sb.set_corner_radius_all(int(radius))
	sb.set_border_width_all(1)
	sb.border_color = _c.border
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = int(shadow_px)
	sb.shadow_offset = Vector2(0, 3)
	sb.anti_aliasing = true
	draw_style_box(sb, r)
	draw_line(Vector2(radius, 1.5), Vector2(r.size.x - radius, 1.5), _c.highlight, 1.0)
	# 칸 사이 가는 구분선
	var keys := ["time", "strategy", "phase", "wind", "speed"]
	for i in range(1, keys.size()):
		var lx := roundf((_rects[keys[i]] as Rect2).position.x - gap * 0.5) + 0.5
		draw_line(Vector2(lx, height * 0.3), Vector2(lx, height * 0.7), _c.divider, 1.0)
	_draw_time()
	_draw_strategy()
	_draw_phase()
	_draw_wind()
	_draw_speed()


## 글을 세로 가운데에 (글꼴 기준선 맞춤)
func _text(at_x: float, text: String, px: int, col: Color, bold := false) -> void:
	var f: Font = _bold if bold else _font()
	var asc := f.get_ascent(px)
	var desc := f.get_descent(px)
	var y := height * 0.5 + (asc - desc) * 0.5
	draw_string(f, Vector2(at_x, roundf(y)), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)


func _pill(rect: Rect2, col: Color, rad: float) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(int(rad))
	sb.anti_aliasing = true
	draw_style_box(sb, rect)


func _draw_time() -> void:
	var rect: Rect2 = _rects.time
	var col: Color = _c.paused if paused() else _c.time
	var dw := _digit_w()
	var x := rect.position.x
	for ch in time_text():
		if ch == ":":
			_text(x, ch, time_px, Color(col, 0.7), true)
			x += _tw(":", time_px, true)
		else:
			_text(x + (dw - _tw(ch, time_px, true)) * 0.5, ch, time_px, col, true)
			x += dw


func _draw_strategy() -> void:
	var rect: Rect2 = _rects.strategy
	if _hover == "strategy":
		_pill(rect.grow_individual(8, -7, 8, -7), _c.hover, 8)
	var col := _strategy_color()
	var a := 1.0
	if not sim.command.declared():
		a = 0.55 + 0.45 * (0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * TAU * 0.8))
		draw_circle(Vector2(rect.position.x + 3.5, height * 0.5), 7.0, Color(col, 0.18 * a))
	draw_circle(Vector2(rect.position.x + 3.5, height * 0.5), 3.5, Color(col, a))
	_text(rect.position.x + 14.0, strategy_text(), text_px, col.lerp(Color.WHITE, 0.35), true)


func _draw_phase() -> void:
	var rect: Rect2 = _rects.phase
	var c := Vector2(rect.position.x + 9.0, height * 0.5)
	# 번호 원: 테두리 + 숫자
	draw_arc(c, 9.0, 0.0, TAU, 32, Color(_c.accent, 0.8), 1.5, true)
	var n := str(sim.phases.phase + 1)
	var f: Font = _bold
	var nw := f.get_string_size(n, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	draw_string(f, Vector2(c.x - nw * 0.5, roundf(c.y + (f.get_ascent(11) - f.get_descent(11)) * 0.5)), n, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, _c.accent)
	_text(rect.position.x + 24.0, phase_text(), text_px, _c.text)


func _draw_wind() -> void:
	var rect: Rect2 = _rects.wind
	if sim.exposure.wind_mps <= 0.0:
		_text(rect.position.x, wind_text(), text_px, _c.dim)
		return
	var c := Vector2(rect.position.x + 8.0, height * 0.5)
	var d := wind_screen_dir()
	var tail := c - d * 7.0
	var tip := c + d * 7.0
	var n := Vector2(-d.y, d.x)
	draw_line(tail, tip - d * 3.0, _c.wind, 2.0, true)
	draw_colored_polygon(PackedVector2Array([tip + d * 1.5, tip - d * 4.0 + n * 4.0, tip - d * 4.0 - n * 4.0]), _c.wind)
	_text(rect.position.x + 22.0, wind_text(), text_px, _c.text)


func _draw_speed() -> void:
	var rect: Rect2 = _rects.speed
	_pill(Rect2(rect.position.x, 7.0, rect.size.x, height - 14.0), _c.track, 8)
	var sel := speed_index()
	# 정지 칸
	var pr: Rect2 = _rects.seg_pause
	var inner := Rect2(pr.position.x + 2.0, 9.0, pr.size.x - 4.0, height - 18.0)
	if paused():
		_pill(inner, _c.paused, 6)
	elif _hover == "seg_pause" and pause_enabled():
		_pill(inner, _c.hover, 6)
	var ink: Color = _c.accent_ink if paused() else Color(_c.text, 1.0 if pause_enabled() else 0.3)
	var pc := pr.get_center()
	for k in [-1.0, 1.0]:
		_pill(Rect2(pc.x + k * 3.0 - 1.5, pc.y - 6.0, 3.0, 12.0), ink, 1)
	# 배속 칸
	for i in steps.size():
		var sr: Rect2 = _rects["seg_%d" % i]
		var ir := Rect2(sr.position.x + 2.0, 9.0, sr.size.x - 4.0, height - 18.0)
		if i == sel:
			_pill(ir, _c.accent, 6)
		elif _hover == "seg_%d" % i:
			_pill(ir, _c.hover, 6)
		var label := "%d×" % int(steps[i])
		var w := _tw(label, 13, true)
		_text(sr.get_center().x - w * 0.5, label, 13, _c.accent_ink if i == sel else Color(_c.text, 0.85), true)


# --- 조작 ---

func _region_at(p: Vector2) -> String:
	for k in ["seg_pause", "seg_0", "seg_1", "seg_2", "seg_3", "strategy", "phase", "wind", "time"]:
		if _rects.has(k) and (_rects[k] as Rect2).grow(gap * 0.4 if not k.begins_with("seg") else 0.0).has_point(p):
			return k
	return ""


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var h := _region_at(event.position)
		if h != _hover:
			_hover = h
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if h == "strategy" or h.begins_with("seg") else Control.CURSOR_ARROW
			queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var k := _region_at(event.position)
		if k == "strategy":
			strategy_pressed.emit()
		elif k == "seg_pause":
			press_pause()
		elif k.begins_with("seg_"):
			press_speed(int(k.substr(4)))
		accept_event()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and _hover != "":
		_hover = ""
		queue_redraw()


func _get_tooltip(at: Vector2) -> String:
	match _region_at(at):
		"time":
			return "신고 후 %s 경과%s" % [time_text(), " · 일시정지" if paused() else ""]
		"strategy":
			return "%s — 누르면 지휘권 선언 · 전략 변경" % strategy_text()
		"phase":
			var lines: PackedStringArray = []
			for i in PhaseSystem.PHASE_NAMES.size():
				var mark := "▶" if i == sim.phases.phase else ("✓" if sim.phases.reached.has(i) else "·")
				lines.append("%s %d. %s" % [mark, i + 1, PhaseSystem.PHASE_NAMES[i]])
			return "활동 단계\n" + "\n".join(lines)
		"wind":
			return "%s (화살표 = 바람이 불어 가는 쪽)" % wind_name()
		"seg_pause":
			return "Space — 현장을 멈춘다 (멈춘 채로 고르고 지시할 수 있다)" if pause_enabled() else "악조건: 멈출 수 없다"
		"seg_0", "seg_1", "seg_2", "seg_3":
			var i := int(_region_at(at).substr(4))
			if i < steps.size():
				return "F%d — 현장 시계 %d배" % [i + 1, int(steps[i])]
	return ""
