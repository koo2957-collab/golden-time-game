class_name TutorialUi
extends Control
## 튜토리얼 안내 (시나리오 tutorial: 단계 파일). 지금 할 일과 SOP 근거를 보여 주고,
## 조건이 이루어지면 다음 단계로 넘어간다. 시뮬레이션은 읽기만 한다 (시계 멈춤만 건드린다).
## 단계 조건(check) 종류는 _done()에 있다.
## 2026-12-13 사용자 결정(추천안 — 스마트폰 게임 튜토리얼처럼):
##   ① 새 단계가 시작되면 화면 가운데 카드로 할 일·이유(SOP)를 보여 주고, 그동안 현장 시계를 멈춘다 (무전 장면·대화창이 떠 있으면 닫힐 때까지 기다린다)
##   ② 눌러야 할 단추(focus)에 노란 테두리 + 움직이는 화살표. 묶음이 접혀 있으면 묶음을, 펼치면 세부 명령을 가리킨다
##   ③ 지휘관 명령(아래 바 묶음·세부 명령·360° 둘러보기) 가운데 이 단계에 쓰지 않는 것은 잠근다 (locks).
##      카메라·줌·선택·현장 정보·상황판·무전·조작 도움말·판단 카드는 늘 쓸 수 있다 (판단은 고른 뒤 설명)
## 2026-12-22 사용자 결정 (예전: 확인하면 왼쪽 위 작은 안내판으로 줄어들어 남았다 — 디자인이 마음에 들지 않고 계속 남아 있다):
##   · 눌러야 할 단추가 있는 단계: 화면을 어둡게 하고 그 단추 둘레만 밝게 뚫는다. 그 단추를 누르면(글쇠로 묶음을 펴도) 카드가 사라지고 시간이 흐른다.
##     다른 곳은 누를 수 없다 (카드 안 '단계 넘기기'·'끄기'는 된다)
##   · 단추가 없는 단계(지도에서 하는 일): 확인(Enter)하면 그 자리에서 사라진다
##   · 왼쪽 위 안내판은 없다. 아래 바 '조작(?)'을 누르면 지금 단계 카드를 다시 띄운다 (reopen)
##   · 카드 모양: 아래 명령 바와 같은 짙은 남색 판 + 노란 강조색(화살표와 같은 색) — 왼쪽 노란 띠, 진행 점, '왜?' 상자

signal step_changed

const CHECK_S := 0.25
const CARD_WIDTH := 560.0
const NUMS := ["①", "②", "③", "④", "⑤", "⑥"]
## 잠그지 않는 확인 단추 (명령이 아니다)
const ALWAYS := ["info"]
const ACCENT := Color("fde047")
## 카드 판·글 색 (아래 명령 바와 같은 짙은 남색)
const CARD_BG := Color(0.045, 0.07, 0.11, 0.97)
const CARD_EDGE := Color(0.55, 0.65, 0.8, 0.22)
const WHY_BG := Color(0.99, 0.88, 0.28, 0.08)
## 누를 단추 둘레를 밝게 뚫는 반지름 (px, 단추 크기에 더한다)
const HOLE_PAD := 14.0
## 카드가 사라지는 시간 (실제 초)
const FADE_S := 0.18

var sim: SimWorld
var selection: SelectionController
var steps: Array = []
var finish: Dictionary = {}
var index := 0
var finished := false
## 튜토리얼 끄기를 눌렀다 — 안내·잠금 모두 없다
var off := false
## 단추 id → Control (Hud 의 아래 바 단추). World 가 넣는다 — 없으면 화살표를 그리지 않는다
var target_fn: Callable
## 가운데 카드를 미룰 때인가 (무전 장면·대화창이 떠 있다). World 가 넣는다
var busy_fn: Callable
var _timer := 0.0
var _had_fire := false
## 가운데 카드
var _shade: ColorRect
var _spot_mat: ShaderMaterial
var _card: PanelContainer
var _head_label: RichTextLabel
var _dots: Control
var _card_label: RichTextLabel
var _why_box: PanelContainer
var _why_label: RichTextLabel
var _action_label: RichTextLabel
var _ok: Button
## 가운데 카드를 보여 줄 단계 (-1 = 없음, steps.size() = 완료 카드) · 지금 떠 있는가 · 띄우기 전 시계 멈춤 상태
var _card_for := -1
var card_open := false
var _paused_before := false
## 카드가 기다리는 단추 (누르면 닫힌다) — 단추가 없는 단계면 ""
var _wait_id := ""
var _wait_btn: BaseButton
## 강조 테두리·화살표를 그리는 겹
var _pointer: Control
## 잠글 수 있는 단추 id (지휘관 명령 묶음·세부 명령·확인 단추) → 그 단추가 든 묶음 id (묶음 자신은 "")
var _lockable: Dictionary = {}
## 단추 id → 화면 이름 (카드의 '[보고] 단추를 누르세요')
var _names: Dictionary = {"commander": "지휘관 초상", "board": "상황판", "radio": "무전"}


func setup(p_sim: SimWorld, p_selection: SelectionController, path: String) -> void:
	sim = p_sim
	selection = p_selection
	var data: Variant = JsonData.load_file(path)
	steps = data.get("steps", []) if data is Dictionary else []
	finish = data.get("finish", {}) if data is Dictionary else {}
	for g: Dictionary in CommandCard.load_board():
		_lockable[str(g.id)] = ""
		_names[str(g.id)] = str(g.get("label", g.id))
		for it: Dictionary in g.get("items", []):
			_lockable[str(it.id)] = str(g.id)
			_names[str(it.id)] = str(it.get("label", it.id))
	for it: Dictionary in CommandCard.load_tools():
		_names[str(it.id)] = str(it.get("label", it.id))
		if not str(it.id) in ALWAYS:
			_lockable[str(it.id)] = ""
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 뒤를 어둡게 (단추가 있는 단계는 그 단추 둘레만 밝게 — 무전 장면 스포트라이트와 같은 셰이더)
	_shade = ColorRect.new()
	_shade.color = Color(0, 0, 0, 0.55)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_shade.visible = false
	_spot_mat = ShaderMaterial.new()
	_spot_mat.shader = load("res://shaders/radio_spotlight.gdshader")
	_spot_mat.set_shader_parameter("feather_px", 24.0)
	_shade.material = _spot_mat
	add_child(_shade)
	# 강조 겹 (어두운 덮개 위 — 밝게 뚫린 단추 위 화살표가 또렷하게)
	_pointer = Control.new()
	_pointer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pointer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pointer.draw.connect(_draw_pointer)
	add_child(_pointer)
	_build_card()
	visible = not steps.is_empty()
	_card_for = 0 if not steps.is_empty() else -1


## 가운데 카드: 왼쪽 노란 띠 · 머리(튜토리얼 n/N + 진행 점) · 제목·할 일 · '왜?' 상자 · 할 일 안내(누를 단추) · 확인 · 넘기기·끄기
func _build_card() -> void:
	_card = PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = CARD_BG
	st.border_color = CARD_EDGE
	st.set_border_width_all(1)
	st.border_width_left = 0
	st.set_corner_radius_all(10)
	st.content_margin_left = 34
	st.content_margin_right = 28
	st.content_margin_top = 20
	st.content_margin_bottom = 16
	st.shadow_color = Color(0, 0, 0, 0.45)
	st.shadow_size = 16
	_card.add_theme_stylebox_override("panel", st)
	_card.custom_minimum_size = Vector2(CARD_WIDTH, 0)
	_card.draw.connect(_draw_card_band)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	var head := HBoxContainer.new()
	_head_label = _rich(200, 14)
	_head_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_head_label)
	_dots = Control.new()
	_dots.custom_minimum_size = Vector2(0, 16)
	_dots.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dots.draw.connect(_draw_dots)
	head.add_child(_dots)
	col.add_child(head)
	_card_label = _rich(CARD_WIDTH - 62, 18)
	col.add_child(_card_label)
	_why_box = PanelContainer.new()
	var ws := StyleBoxFlat.new()
	ws.bg_color = WHY_BG
	ws.border_color = Color(ACCENT, 0.55)
	ws.border_width_left = 3
	ws.set_corner_radius_all(4)
	ws.content_margin_left = 14
	ws.content_margin_right = 12
	ws.content_margin_top = 8
	ws.content_margin_bottom = 8
	_why_box.add_theme_stylebox_override("panel", ws)
	_why_label = _rich(CARD_WIDTH - 90, 16)
	_why_box.add_child(_why_label)
	col.add_child(_why_box)
	_action_label = _rich(CARD_WIDTH - 62, 16)
	col.add_child(_action_label)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	_ok = Button.new()
	_ok.text = "확인   Enter"
	_ok.focus_mode = Control.FOCUS_NONE
	_ok.custom_minimum_size = Vector2(170, 40)
	_ok.add_theme_font_size_override("font_size", 17)
	_ok.add_theme_color_override("font_color", Color(0.08, 0.08, 0.05))
	_ok.add_theme_color_override("font_hover_color", Color.BLACK)
	for state: String in ["normal", "hover", "pressed"]:
		var bs := StyleBoxFlat.new()
		bs.bg_color = {"normal": ACCENT.darkened(0.08), "hover": ACCENT, "pressed": ACCENT.darkened(0.2)}[state]
		bs.set_corner_radius_all(20)
		_ok.add_theme_stylebox_override(state, bs)
	_ok.pressed.connect(confirm)
	row.add_child(_ok)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(gap)
	row.add_child(_small_button("단계 넘기기 ▸", "이 단계를 하지 않고 다음 단계로 넘어갑니다", skip_step))
	row.add_child(_small_button("튜토리얼 끄기", "안내와 단추 잠금을 모두 끕니다 (훈련은 그대로 계속)", turn_off))
	col.add_child(row)
	var again := _rich(CARD_WIDTH - 62, 12)
	again.text = "[color=#64748b]닫은 뒤 다시 보려면 아래 바 ‘조작’ 단추[/color]"
	col.add_child(again)
	_card.add_child(col)
	_card.visible = false
	add_child(_card)


## 카드 왼쪽 노란 띠
func _draw_card_band() -> void:
	_card.draw_rect(Rect2(0, 10, 5, _card.size.y - 20), ACCENT)


## 진행 점: 지난 단계 노랑 · 지금 단계 큰 노랑 · 남은 단계 회색 (오른쪽 맞춤)
func _draw_dots() -> void:
	var n := steps.size()
	if n == 0:
		return
	var gap := minf(11.0, (_dots.size.x - 8.0) / maxf(1.0, n))
	var x0 := _dots.size.x - gap * (n - 1) - 4.0
	var y := _dots.size.y * 0.5
	for i in n:
		var p := Vector2(x0 + gap * i, y)
		if i < index or finished:
			_dots.draw_circle(p, 2.6, Color(ACCENT, 0.75))
		elif i == index:
			_dots.draw_circle(p, 4.0, ACCENT)
		else:
			_dots.draw_circle(p, 2.6, Color(0.55, 0.62, 0.72, 0.45))


static func _rich(width: float, font: int) -> RichTextLabel:
	var l := RichTextLabel.new()
	l.bbcode_enabled = true
	l.fit_content = true
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.custom_minimum_size = Vector2(width, 0)
	l.add_theme_font_size_override("normal_font_size", font)
	l.add_theme_constant_override("line_separation", 3)
	return l


static func _small_button(text: String, tip: String, fn: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.flat = true
	b.add_theme_font_size_override("font_size", 13)
	b.add_theme_color_override("font_color", Color("94a3b8"))
	b.add_theme_color_override("font_hover_color", Color("e2e8f0"))
	b.pressed.connect(fn)
	return b


func current() -> Dictionary:
	return steps[index] if index < steps.size() and not finished else {}


## 안내 중인가 (끄지 않았고 끝나지 않았다)
func active() -> bool:
	return not off and not finished and not steps.is_empty()


func _process(delta: float) -> void:
	if sim == null or steps.is_empty() or off:
		return
	_pointer.queue_redraw()
	if card_open:
		_card.position = ((size - _card.size) * 0.5).round()
		_update_hole()
		# 기다리던 단추가 눌렸거나(글쇠로 묶음을 펴 화살표가 세부 명령으로 옮겨 감), 창이 열렸으면 닫는다
		if _wait_id != "" and (_focus_target() != _wait_id or _busy()):
			_close_card(true)
		return
	if _card_for >= 0 and _card_for == index and not _busy():
		_show_card()
		return
	if finished:
		return
	_timer += delta
	if _timer < CHECK_S:
		return
	_timer = 0.0
	check()


func _busy() -> bool:
	return busy_fn.is_valid() and bool(busy_fn.call())


func _input(event: InputEvent) -> void:
	if not card_open or not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var k := (event as InputEventKey).keycode
		if k in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_ESCAPE]:
			confirm()
			get_viewport().set_input_as_handled()
		return
	# 단추를 기다리는 동안: 밝게 뚫린 단추와 카드만 누를 수 있다 (덮개는 단추를 누르게 마우스를 통과시킨다)
	if _wait_id != "" and event is InputEventMouseButton:
		var at := (event as InputEventMouseButton).position
		if not _hole_rect().has_point(at) and not _card.get_global_rect().has_point(at):
			get_viewport().set_input_as_handled()


## 조건을 확인하고 이루어진 단계만큼 넘어간다
func check() -> void:
	if finished or steps.is_empty() or off:
		return
	if sim.fire.grid.burning.size() > 0:
		_had_fire = true
	var advanced := false
	# 앞 단계보다 먼저 해 둔 것은 바로 넘어간다
	while index < steps.size() and _done(steps[index]):
		index += 1
		advanced = true
	if index >= steps.size():
		finished = true
	if advanced:
		_advanced()


func _advanced() -> void:
	_card_for = index
	step_changed.emit()


## 이 단계를 하지 않고 다음으로 (안내판 '단계 넘기기')
func skip_step() -> void:
	if not active():
		return
	if card_open:
		_close_card(false)
	index += 1
	if index >= steps.size():
		finished = true
	_advanced()


## 안내·잠금을 모두 끈다 (훈련은 계속)
func turn_off() -> void:
	if card_open:
		_close_card(false)
	off = true
	visible = false
	step_changed.emit()


## 단계 조건. 시뮬레이션 상태·기록과 현재 선택만 본다
func _done(step: Dictionary) -> bool:
	var ev := sim.events
	var cmd := sim.command
	match str(step.get("check", "")):
		"time":
			return sim.clock.tick * SimClock.TICK_DT >= float(step.get("s", 5))
		"declared":
			return cmd.declared()
		"selected":
			return not selection.selected.is_empty()
		"faces":
			return cmd.survey.faces_seen.size() >= int(step.get("count", 2))
		"rit":
			return not cmd.safety.crews_with(SafetySystem.Role.RIT).is_empty()
		"event":
			return not ev.of_type(str(step.get("event", ""))).is_empty()
		"knockdown":
			return _had_fire and sim.fire.grid.burning.size() == 0
		"ended":
			return sim.ended_tick >= 0
	return false


# --- 가운데 카드 ---

## 지금 단계 설명을 가운데에 띄우고 현장 시계를 멈춘다. 끝났으면 완료 카드
func _show_card() -> void:
	if off or steps.is_empty() or card_open:
		return
	_card_for = -1
	card_open = true
	_wait_id = ""
	if finished:
		_head_label.text = "[color=#94a3b8]튜토리얼[/color]"
		_card_label.text = finish_text(finish)
		_why_box.visible = false
		_action_label.visible = false
	else:
		var s: Dictionary = steps[index]
		_head_label.text = "[color=#94a3b8]튜토리얼  %d / %d[/color]" % [index + 1, steps.size()]
		_card_label.text = TextLines.split(card_text(s, index + 1, steps.size()))
		_why_box.visible = s.has("why") or s.has("sop")
		_why_label.text = why_text(s)
		_wait_id = _focus_target()
		_action_label.visible = _wait_id != ""
		if _wait_id != "":
			_action_label.text = "[color=#fde047]▼  아래 밝게 빛나는 [b]‘%s’[/b] 단추를 누르세요[/color]" % _names.get(_wait_id, _wait_id)
			var c: Variant = target_fn.call(_wait_id) if target_fn.is_valid() else null
			if c is BaseButton:
				_wait_btn = c
				_wait_btn.pressed.connect(_on_wait_pressed)
	_ok.visible = _wait_id == ""
	_dots.queue_redraw()
	_card.reset_size()
	_card.scale = Vector2.ONE
	_card.modulate.a = 1.0
	_card.visible = true
	_card.queue_redraw()
	_shade.visible = true
	# 단추를 기다리면 덮개는 마우스를 통과시키고(_input 이 구멍 밖을 막는다), 아니면 덮개가 막는다
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE if _wait_id != "" else Control.MOUSE_FILTER_STOP
	_update_hole()
	_paused_before = sim.clock.paused
	sim.clock.paused = true


## 아래 바 '조작(?)': 지금 단계 카드를 다시 띄운다
func reopen() -> void:
	if not off and not steps.is_empty() and not card_open:
		_show_card()


## 확인 (단추가 없는 단계 · Enter) → 그 자리에서 사라지고 시계를 다시 흘린다
func confirm() -> void:
	if card_open:
		_close_card(true)


func _on_wait_pressed() -> void:
	if card_open:
		_close_card(true)


func _close_card(animate: bool) -> void:
	card_open = false
	_shade.visible = false
	_wait_id = ""
	if _wait_btn != null and is_instance_valid(_wait_btn) and _wait_btn.pressed.is_connected(_on_wait_pressed):
		_wait_btn.pressed.disconnect(_on_wait_pressed)
	_wait_btn = null
	sim.clock.paused = _paused_before
	if not animate or not is_inside_tree():
		_card.visible = false
		return
	# 그 자리에서 살짝 줄며 사라진다
	_card.pivot_offset = _card.size * 0.5
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_property(_card, "scale", Vector2(0.96, 0.96), FADE_S)
	tw.tween_property(_card, "modulate:a", 0.0, FADE_S)
	tw.chain().tween_callback(func() -> void:
		if not card_open:
			_card.visible = false)


## 밝게 뚫을 곳: 기다리는 단추 둘레 (화면 좌표). 없으면 빈 사각형
func _hole_rect() -> Rect2:
	if _wait_id == "" or not target_fn.is_valid():
		return Rect2()
	var c: Variant = target_fn.call(_wait_id)
	if not c is Control or not _shown(c):
		return Rect2()
	return (c as Control).get_global_rect().grow(6.0)


func _update_hole() -> void:
	var r := _hole_rect()
	var on := r.has_area() and size.x > 0.0
	_spot_mat.set_shader_parameter("on", 1.0 if on else 0.0)
	if on:
		_spot_mat.set_shader_parameter("hole_uv", (r.get_center() - _shade.get_global_position()) / size)
		_spot_mat.set_shader_parameter("rect_px", size)
		_spot_mat.set_shader_parameter("hole_px", maxf(r.size.x, r.size.y) * 0.5 + HOLE_PAD)


## 가운데 카드 글: 제목 · 할 일(번호) · 참고(흐리게) · 조작
static func card_text(s: Dictionary, _number: int, _total: int) -> String:
	var lines: PackedStringArray = []
	lines.append("[font_size=26][color=#f8fafc][b]%s[/b][/color][/font_size]" % s.get("title", ""))
	lines.append("")
	var todo: Array = s.get("do", [])
	for i in todo.size():
		var num: String = "[color=#fde047]%s[/color]  " % NUMS[i] if todo.size() > 1 and i < NUMS.size() else ""
		lines.append("%s%s" % [num, todo[i]])
	for n: Variant in s.get("note", []):
		lines.append("[font_size=15][color=#94a3b8]·  %s[/color][/font_size]" % n)
	if s.has("keys"):
		lines.append("")
		lines.append("[font_size=14][color=#64748b]조작[/color]  [font_size=14][color=#cbd5e1]%s[/color][/font_size][/font_size]" % s.keys)
	return "\n".join(lines)


## '왜?' 상자 글: 이유 + 근거 SOP
static func why_text(s: Dictionary) -> String:
	var t := "[color=#fde047][b]왜?[/b][/color]   %s" % s.get("why", "")
	if s.has("sop"):
		t += "\n[font_size=13][color=#a5b4fc]근거 SOP %s[/color][/font_size]" % s.sop
	return t


## 완료 카드 글
static func finish_text(f: Dictionary) -> String:
	var lines: PackedStringArray = ["[font_size=26][color=#f8fafc][b]%s[/b][/color][/font_size]" % f.get("title", "튜토리얼 완료"), ""]
	for l: Variant in f.get("lines", []):
		lines.append(str(l))
	return "\n".join(lines)


# --- 단추 잠금·강조 ---

## 이 단추(지휘관 명령 id·묶음 id·확인 단추 id)를 지금 잠그는가. 단계의 focus·allow 에 든 것(과 그 묶음)만 연다
func locks(id: String) -> bool:
	if not active() or not _lockable.has(id):
		return false
	return not id in allowed()


## 지금 단계에서 누를 수 있는 단추 id (focus + allow, 세부 명령이 들면 그 묶음도)
func allowed() -> Array:
	var s := current()
	var out: Array = []
	for id: Variant in (s.get("focus", []) as Array) + (s.get("allow", []) as Array):
		out.append(str(id))
		var g := str(_lockable.get(str(id), ""))
		if g != "" and not g in out:
			out.append(g)
	return out


## 잠긴 단추를 눌렀을 때 알림 글
func lock_notice() -> String:
	return "튜토리얼: 지금은 '%s' 단계입니다 — 노란 화살표를 따라가세요 (안내판에서 넘기거나 끌 수 있습니다)" % current().get("title", "")


## 화살표가 가리킬 단추 id: focus 가운데 화면에 보이는 마지막 것 (펼친 묶음의 세부 명령 > 묶음 단추)
func pointer_target() -> String:
	if card_open and _wait_id == "":
		return ""
	return _focus_target()


## focus 가운데 화면에 보이는 마지막 단추 id (카드와 상관없이)
func _focus_target() -> String:
	if not active() or not target_fn.is_valid():
		return ""
	var focus: Array = current().get("focus", [])
	for i in range(focus.size() - 1, -1, -1):
		var c: Variant = target_fn.call(str(focus[i]))
		if c is Control and _shown(c):
			return str(focus[i])
	return ""


## 화면에 보이는 단추인가 (화면에 붙지 않은 단추 — 테스트 — 는 제 visible 로)
static func _shown(c: Control) -> bool:
	return c.is_visible_in_tree() if c.is_inside_tree() else c.visible


func _draw_pointer() -> void:
	var id := pointer_target()
	if id == "":
		return
	var c: Control = target_fn.call(id)
	var r := c.get_global_rect()
	r.position -= _pointer.get_global_position()
	var t := Time.get_ticks_msec() / 1000.0
	var pulse := 0.6 + 0.4 * sin(t * 5.0)
	var box := r.grow(4.0)
	_pointer.draw_rect(box.grow(3.0), Color(ACCENT, 0.18 * pulse), false, 6.0)
	_pointer.draw_rect(box, Color(ACCENT, 0.95), false, 3.0)
	# 위아래로 움직이는 화살표 (단추 위 — 화면 위쪽 끝이면 아래에)
	var bob := 6.0 * sin(t * 4.0)
	var above := box.position.y > 70.0
	var tip := Vector2(box.get_center().x, (box.position.y - 6.0 if above else box.end.y + 6.0) - (bob if above else -bob))
	var d := -1.0 if above else 1.0
	var tri := PackedVector2Array([tip, tip + Vector2(-14, 22 * d), tip + Vector2(14, 22 * d)])
	_pointer.draw_colored_polygon(PackedVector2Array([tri[0] + Vector2(0, 2), tri[1] + Vector2(0, 2), tri[2] + Vector2(0, 2)]), Color(0, 0, 0, 0.45))
	_pointer.draw_colored_polygon(tri, ACCENT)
	# 화살 꼬리 (삼각형 밑변에서 단추 반대쪽으로)
	_pointer.draw_rect(Rect2(Vector2(tip.x - 5.0, tip.y + 22.0 * d - (16.0 if above else 0.0)), Vector2(10, 16)), ACCENT)
