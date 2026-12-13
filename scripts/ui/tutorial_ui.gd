class_name TutorialUi
extends Control
## 튜토리얼 안내 (시나리오 tutorial: 단계 파일). 지금 할 일과 SOP 근거를 보여 주고,
## 조건이 이루어지면 다음 단계로 넘어간다. 시뮬레이션은 읽기만 한다 (시계 멈춤만 건드린다).
## 단계 조건(check) 종류는 _done()에 있다.
## 2026-12-07 사용자 결정: 왼쪽 위(왼쪽 열 맨 위 — 자리는 Hud 가 place()로 정한다), 한 줄에 한 문장.
##   단계 글: do(할 일 — ①②③ 번호) · note(참고, 흐리게) · keys(조작 한 줄) · sop + why(근거 한 줄)
## 2026-12-13 사용자 결정(추천안 — 스마트폰 게임 튜토리얼처럼):
##   ① 새 단계가 시작되면 화면 가운데 카드로 할 일·이유(SOP)를 보여 주고, 그동안 현장 시계를 멈춘다.
##      확인(Enter)하면 왼쪽 위 작은 안내판으로 줄어든다 (무전 장면·대화창이 떠 있으면 닫힐 때까지 기다린다)
##   ② 눌러야 할 단추(focus)에 노란 테두리 + 움직이는 화살표. 묶음이 접혀 있으면 묶음을, 펼치면 세부 명령을 가리킨다
##   ③ 지휘관 명령(아래 바 묶음·세부 명령·360° 둘러보기) 가운데 이 단계에 쓰지 않는 것은 잠근다 (locks).
##      카메라·줌·선택·현장 정보·상황판·무전·조작 도움말·판단 카드는 늘 쓸 수 있다 (판단은 고른 뒤 설명)
##   ④ 안내판에 '단계 넘기기'·'튜토리얼 끄기'

signal step_changed

const CHECK_S := 0.25
const WIDTH := 400.0
const CARD_WIDTH := 540.0
const NUMS := ["①", "②", "③", "④", "⑤", "⑥"]
## 잠그지 않는 확인 단추 (명령이 아니다)
const ALWAYS := ["info"]
const ACCENT := Color("fde047")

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
var _panel: PanelContainer
var _label: RichTextLabel
var _timer := 0.0
var _had_fire := false
## 가운데 카드
var _shade: ColorRect
var _card: PanelContainer
var _card_label: RichTextLabel
## 가운데 카드를 보여 줄 단계 (-1 = 없음) · 지금 떠 있는가 · 띄우기 전 시계 멈춤 상태
var _card_for := -1
var card_open := false
var _paused_before := false
## 강조 테두리·화살표를 그리는 겹
var _pointer: Control
## 잠글 수 있는 단추 id (지휘관 명령 묶음·세부 명령·확인 단추) → 그 단추가 든 묶음 id (묶음 자신은 "")
var _lockable: Dictionary = {}


func setup(p_sim: SimWorld, p_selection: SelectionController, path: String) -> void:
	sim = p_sim
	selection = p_selection
	var data: Variant = JsonData.load_file(path)
	steps = data.get("steps", []) if data is Dictionary else []
	finish = data.get("finish", {}) if data is Dictionary else {}
	for g: Dictionary in CommandCard.load_board():
		_lockable[str(g.id)] = ""
		for it: Dictionary in g.get("items", []):
			_lockable[str(it.id)] = str(g.id)
	for it: Dictionary in CommandCard.load_tools():
		if not str(it.id) in ALWAYS:
			_lockable[str(it.id)] = ""
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 강조 겹 (맨 아래 — 안내판·카드가 그 위)
	_pointer = Control.new()
	_pointer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pointer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pointer.draw.connect(_draw_pointer)
	add_child(_pointer)
	# 왼쪽 위 작은 안내판
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_PASS
	_panel.add_theme_stylebox_override("panel", _box(Color(0.05, 0.12, 0.1, 0.96), 12))
	_panel.custom_minimum_size = Vector2(WIDTH, 0)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 8)
	_label = _rich(WIDTH - 24, 16)
	col.add_child(_label)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 6)
	row.add_child(_small_button("다시 보기", "이 단계 설명을 가운데에 다시 띄웁니다", func() -> void: _show_card()))
	row.add_child(_small_button("단계 넘기기 ▸", "이 단계를 하지 않고 다음 단계로 넘어갑니다", skip_step))
	row.add_child(_small_button("튜토리얼 끄기", "안내와 단추 잠금을 모두 끕니다 (훈련은 그대로 계속)", turn_off))
	col.add_child(row)
	_panel.add_child(col)
	add_child(_panel)
	# 가운데 카드 (뒤를 어둡게 덮어 누르지 못하게)
	_shade = ColorRect.new()
	_shade.color = Color(0, 0, 0, 0.45)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_shade.visible = false
	add_child(_shade)
	_card = PanelContainer.new()
	_card.add_theme_stylebox_override("panel", _box(Color(0.04, 0.1, 0.09, 0.98), 22))
	_card.custom_minimum_size = Vector2(CARD_WIDTH, 0)
	var ccol := VBoxContainer.new()
	ccol.add_theme_constant_override("separation", 14)
	_card_label = _rich(CARD_WIDTH - 44, 18)
	ccol.add_child(_card_label)
	var crow := HBoxContainer.new()
	crow.alignment = BoxContainer.ALIGNMENT_CENTER
	crow.add_theme_constant_override("separation", 10)
	var ok := Button.new()
	ok.text = "확인  (Enter)"
	ok.focus_mode = Control.FOCUS_NONE
	ok.custom_minimum_size = Vector2(180, 40)
	ok.add_theme_font_size_override("font_size", 17)
	ok.pressed.connect(confirm)
	crow.add_child(ok)
	crow.add_child(_small_button("튜토리얼 끄기", "안내와 단추 잠금을 모두 끕니다", turn_off))
	ccol.add_child(crow)
	_card.add_child(ccol)
	_card.visible = false
	add_child(_card)
	visible = not steps.is_empty()
	place(Vector2(16.0, 40.0))
	_card_for = 0 if not steps.is_empty() else -1
	_refresh()


static func _box(bg: Color, margin: float) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = Color("34d399")
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(margin)
	return style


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


## 안내판 왼쪽 위 모서리 (Hud 가 매 프레임 왼쪽 열 자리에 맞춘다)
func place(pos: Vector2) -> void:
	if _panel:
		_panel.position = pos.round()


## 떠 있는 안내판의 아래 끝 화면 y (안 보이면 0) — Hud 가 층 막대·출동 준비판을 그 아래에서 시작한다
func bottom() -> float:
	if _panel == null or not visible or not _panel.visible:
		return 0.0
	return _panel.position.y + _panel.size.y


## 떠 있는 안내판의 오른쪽 끝 화면 x (안 보이면 0) — 위쪽 알림이 이보다 오른쪽에서 시작한다
func right() -> float:
	if _panel == null or not visible or not _panel.visible:
		return 0.0
	return _panel.position.x + _panel.size.x


func _process(delta: float) -> void:
	if sim == null or steps.is_empty() or off:
		return
	_pointer.queue_redraw()
	if card_open:
		_card.position = ((size - _card.size) * 0.5).round()
		return
	if _card_for >= 0 and _card_for == index and not finished and not _busy():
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
	_card_for = index if not finished else -1
	_refresh()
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

## 지금 단계 설명을 가운데에 띄우고 현장 시계를 멈춘다
func _show_card() -> void:
	if not active() or card_open:
		return
	_card_for = -1
	card_open = true
	_card_label.text = TextLines.split(card_text(steps[index], index + 1, steps.size()))
	_card.reset_size()
	_card.scale = Vector2.ONE
	_card.modulate.a = 1.0
	_card.visible = true
	_shade.visible = true
	_panel.visible = false
	_paused_before = sim.clock.paused
	sim.clock.paused = true


## 가운데 카드 확인 → 왼쪽 위 안내판으로 줄어들고 시계를 다시 흘린다
func confirm() -> void:
	if card_open:
		_close_card(true)


func _close_card(animate: bool) -> void:
	card_open = false
	_shade.visible = false
	sim.clock.paused = _paused_before
	_panel.visible = true
	if not animate or not is_inside_tree():
		_card.visible = false
		return
	# 안내판 자리로 줄어들며 사라진다 (실제 시간 0.25초)
	_card.pivot_offset = Vector2.ZERO
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_property(_card, "position", _panel.position, 0.25)
	tw.tween_property(_card, "scale", Vector2(WIDTH / CARD_WIDTH, WIDTH / CARD_WIDTH) * 0.9, 0.25)
	tw.tween_property(_card, "modulate:a", 0.0, 0.25)
	tw.chain().tween_callback(func() -> void: _card.visible = false)


## 가운데 카드 글: 제목 · 할 일(번호) · 왜(SOP) · 조작
static func card_text(s: Dictionary, number: int, total: int) -> String:
	var lines: PackedStringArray = []
	lines.append("[center][font_size=14][color=#94a3b8]튜토리얼 %d / %d[/color][/font_size][/center]" % [number, total])
	lines.append("[center][font_size=26][color=#6ee7b7][b]%s[/b][/color][/font_size][/center]" % s.get("title", ""))
	lines.append("")
	var todo: Array = s.get("do", [])
	for i in todo.size():
		var num: String = NUMS[i] + " " if todo.size() > 1 and i < NUMS.size() else ""
		lines.append("%s%s" % [num, todo[i]])
	if s.has("sop") or s.has("why"):
		lines.append("")
		lines.append("[color=#fde68a][b]왜?[/b][/color]  %s" % s.get("why", ""))
		if s.has("sop"):
			lines.append("[font_size=14][color=#a5b4fc]근거 SOP %s[/color][/font_size]" % s.sop)
	if s.has("keys"):
		lines.append("[font_size=14][color=#94a3b8]조작  %s[/color][/font_size]" % s.keys)
	if not (s.get("focus", []) as Array).is_empty():
		lines.append("[font_size=14][color=#fde047]노란 화살표가 가리키는 단추를 누르세요[/color][/font_size]")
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
	if not active() or card_open or not target_fn.is_valid():
		return ""
	var focus: Array = current().get("focus", [])
	for i in range(focus.size() - 1, -1, -1):
		var c: Variant = target_fn.call(str(focus[i]))
		if c is Control and (c as Control).is_visible_in_tree():
			return str(focus[i])
	return ""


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


func _refresh() -> void:
	if steps.is_empty():
		return
	if finished:
		var lines: PackedStringArray = ["[font_size=19][color=#6ee7b7][b]%s[/b][/color][/font_size]" % finish.get("title", "튜토리얼 완료")]
		for l: Variant in finish.get("lines", []):
			lines.append(str(l))
		_label.text = "\n".join(lines)
		return
	var text := step_text(steps[index], index + 1, steps.size())
	if index > 0:
		text += "\n[font_size=13][color=#475569]✓ %s[/color][/font_size]" % steps[index - 1].get("title", "")
	_label.text = TextLines.split(text)


## 안내판 글 (bbcode). 한 줄에 한 문장
static func step_text(s: Dictionary, number: int, total: int) -> String:
	var lines: PackedStringArray = []
	lines.append("[font_size=13][color=#94a3b8]튜토리얼 %d / %d[/color][/font_size]" % [number, total])
	lines.append("[font_size=19][color=#6ee7b7][b]%s[/b][/color][/font_size]" % s.get("title", ""))
	var todo: Array = s.get("do", [])
	if todo.is_empty() and s.has("text"):
		todo = [str(s.text)]
	for i in todo.size():
		var num: String = NUMS[i] + " " if todo.size() > 1 and i < NUMS.size() else ""
		lines.append("%s%s" % [num, todo[i]])
	for n: Variant in s.get("note", []):
		lines.append("[color=#a8b3c2]· %s[/color]" % n)
	if s.has("keys"):
		lines.append("[font_size=14][color=#fde68a]조작  %s[/color][/font_size]" % s.keys)
	if s.has("sop"):
		lines.append("[font_size=14][color=#a5b4fc]SOP %s[/color]  [color=#94a3b8]%s[/color][/font_size]" % [s.sop, s.get("why", "")])
	return "\n".join(lines)
