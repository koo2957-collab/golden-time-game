class_name ScenarioPicker
extends Control
## 훈련 고르기 (2026-12-11 첫 화면 — 프로스트펑크·도어 키커스 방식):
## 위에 건물 종류 탭, 왼쪽에 카드(외관 사진·이름·난이도 점·시간), 오른쪽에 고른 카드의
## 한 줄 요약·목표 3줄·교육/평가 스위치·접힌 세부 설정·시작. 카드 두 번 누르기·Enter = 시작, Esc = 뒤로

signal start_requested(path: String)
signal back_requested

const CARD_SIZE := Vector2(250, 258)
const IMAGE_SIZE := Vector2(234, 146)
## 목표는 3줄까지 (나머지는 '외 N개')
const MAX_OBJECTIVES := 3
const DOT_COLORS := [Color("94a3b8"), Color("86efac"), Color("fde68a"), Color("fca5a5")]

var tabs: Array[Dictionary] = []
var current_tab := -1
## 위에 다른 창이 떠 있으면 true 를 돌려주는 함수 (그동안 Enter·Esc 를 받지 않는다)
var blocked := Callable()
## 고른 시나리오 (ScenarioLoader.list() 항목, 없으면 빈 사전)
var chosen: Dictionary = {}
var _tab_bar: HBoxContainer
var _tab_group := ButtonGroup.new()
var _grid: GridContainer
var _card_group := ButtonGroup.new()
var _cards: Array[Button] = []
var _title: Label
var _facts: Label
var _weekly: Label
var _lead: Label
var _body: Label
var _goals: VBoxContainer
var _errors: Label
var _mode_edu: Button
var _mode_eval: Button
var _more_button: Button
var _more: VBoxContainer
var _realism: OptionButton
var _judgment: OptionButton
var _difficulty: OptionButton
var _start: Button
var _built := false


func _ready() -> void:
	build()


## 화면을 만든다 (한 번만 — 트리에 붙기 전에 불러도 된다)
func build() -> void:
	if _built:
		return
	_built = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 40)
	add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	margin.add_child(box)
	# 윗줄: 뒤로 · 제목
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 20)
	var back := Button.new()
	back.text = "←  뒤로 (Esc)"
	back.focus_mode = Control.FOCUS_NONE
	back.custom_minimum_size = Vector2(150, 44)
	back.pressed.connect(func() -> void: back_requested.emit())
	head.add_child(back)
	var title := Label.new()
	title.text = "훈련 고르기"
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", Color("fde68a"))
	head.add_child(title)
	box.add_child(head)
	_tab_bar = HBoxContainer.new()
	_tab_bar.add_theme_constant_override("separation", 6)
	box.add_child(_tab_bar)
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 24)
	box.add_child(row)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	row.add_child(scroll)
	_grid = GridContainer.new()
	_grid.columns = 3
	_grid.add_theme_constant_override("h_separation", 16)
	_grid.add_theme_constant_override("v_separation", 16)
	scroll.add_child(_grid)
	row.add_child(_build_detail())
	resized.connect(_fit_columns)


## 오른쪽 설명판
func _build_detail() -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(500, 0)
	panel.add_theme_stylebox_override("panel", glass())
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	_title = _label(26, Color("fde68a"))
	v.add_child(_title)
	_facts = _label(15, Color("94a3b8"))
	v.add_child(_facts)
	_weekly = _label(15, Color("fbbf24"))
	v.add_child(_weekly)
	_lead = _label(18, Color("f1f5f9"))
	v.add_child(_lead)
	_body = _label(15, Color("cbd5e1"))
	v.add_child(_body)
	_goals = VBoxContainer.new()
	_goals.add_theme_constant_override("separation", 4)
	v.add_child(_goals)
	_errors = _label(15, Color("fca5a5"))
	v.add_child(_errors)
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(gap)
	# 교육/평가 스위치
	var sw := HBoxContainer.new()
	sw.add_theme_constant_override("separation", 0)
	var g := ButtonGroup.new()
	_mode_edu = _switch("교육 — SOP 힌트", g)
	_mode_eval = _switch("평가 — 힌트 없음", g)
	sw.add_child(_mode_edu)
	sw.add_child(_mode_eval)
	(_mode_edu if GameManager.mode == "교육" else _mode_eval).button_pressed = true
	v.add_child(sw)
	# 세부 설정 (접힘)
	_more_button = Button.new()
	_more_button.flat = true
	_more_button.focus_mode = Control.FOCUS_NONE
	_more_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_more_button.pressed.connect(func() -> void: set_more_open(not _more.visible))
	v.add_child(_more_button)
	_more = VBoxContainer.new()
	_more.add_theme_constant_override("separation", 6)
	v.add_child(_more)
	_realism = _option(["난이도: 훈련 (카드 시간 2배·일시정지)", "난이도: 실전 (1배속 고정)", "난이도: 악조건 (강풍·지연·소화전 고장)"], maxi(0, ["훈련", "실전", "악조건"].find(GameManager.realism)))
	_realism.tooltip_text = "훈련·실전: 무전에 답하거나 창을 연 동안 현장이 멈춥니다(판단은 지휘관의 시간). 단 지휘권을 선언할 때까지와 상황보고 창을 쓰는 동안은 계속 흐릅니다. 훈련은 답의 등급을 그 자리에서 알려 줍니다.\n악조건: 현장이 멈추지 않고 일시정지도 없습니다.\n실전·악조건은 출동 중 정한 시간(약 90초)이 지나면 결정을 기다리지 않고 도착합니다 — 정하지 않은 것은 준비하지 않은 것으로 남습니다.\n배속(1·2·4배)은 어느 난이도에서나 쓸 수 있습니다."
	_judgment = _option(["대원 판단: 직접 고름 (전 직원 훈련)", "대원 판단: 대원이 알아서 (지휘관 훈련)"], 0 if GameManager.crew_judgment else 1)
	_judgment.tooltip_text = "롤오버 징후·문 개방·주수 방법처럼 대원이 스스로 판단할 일을 조장의 눈으로 직접 고를지, 대원이 SOP대로 알아서 하게 할지"
	_difficulty = _option(["자동화: 시나리오 난이도", "자동화: 입문 (문·이송 자동)", "자동화: 중급 (보고 후 대기)", "자동화: 상급 (직접 지휘)"], maxi(0, ["", "입문", "중급", "상급"].find(GameManager.difficulty)))
	set_more_open(false)
	_start = Button.new()
	_start.text = "▶  시작 (Enter)"
	_start.focus_mode = Control.FOCUS_NONE
	_start.custom_minimum_size = Vector2(0, 64)
	_start.add_theme_font_size_override("font_size", 24)
	var go := StyleBoxFlat.new()
	go.bg_color = Color("b91c1c")
	go.set_corner_radius_all(8)
	go.set_content_margin_all(10)
	_start.add_theme_stylebox_override("normal", go)
	var go_hover: StyleBoxFlat = go.duplicate()
	go_hover.bg_color = Color("dc2626")
	_start.add_theme_stylebox_override("hover", go_hover)
	_start.add_theme_stylebox_override("pressed", go_hover)
	var go_off: StyleBoxFlat = go.duplicate()
	go_off.bg_color = Color("44403c")
	_start.add_theme_stylebox_override("disabled", go_off)
	_start.add_theme_color_override("font_color", Color.WHITE)
	_start.add_theme_color_override("font_hover_color", Color.WHITE)
	_start.pressed.connect(start)
	v.add_child(_start)
	return panel


## 시나리오 목록으로 탭·카드를 다시 만든다 (고른 것이 있으면 그대로 둔다)
func load_scenarios(scenarios: Array[Dictionary], show_dev: bool) -> void:
	var keep := str(chosen.get("id", ""))
	tabs = ScenarioGroups.tabs(scenarios, show_dev)
	for c in _tab_bar.get_children():
		c.queue_free()
	for i in tabs.size():
		var b := Button.new()
		b.text = str(tabs[i].name)
		b.toggle_mode = true
		b.button_group = _tab_group
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(140, 44)
		b.add_theme_font_size_override("font_size", 18)
		_style_tab(b)
		b.pressed.connect(select_tab.bind(i))
		_tab_bar.add_child(b)
	current_tab = -1
	chosen = {}
	if keep != "" and select_id(keep):
		return
	# 처음: 이번 주 훈련이 있으면 그것, 없으면 첫 탭의 첫 카드
	var weekly := str(InstructorSettings.weekly().get("scenario", ""))
	if weekly == "" or not select_id(weekly):
		if not tabs.is_empty():
			select_tab(0)


func select_tab(i: int) -> void:
	if i < 0 or i >= tabs.size():
		return
	(_tab_bar.get_child(i) as Button).button_pressed = true
	if i == current_tab:
		return
	current_tab = i
	for c in _cards:
		c.queue_free()
	_cards.clear()
	var weekly := str(InstructorSettings.weekly().get("scenario", ""))
	for s: Dictionary in tabs[i].items:
		var card := _card(s, str(s.id) == weekly and weekly != "")
		_grid.add_child(card)
		_cards.append(card)
	_fit_columns()
	var first := 0
	for k in tabs[i].items.size():
		if (tabs[i].items[k] as Dictionary).errors.is_empty():
			first = k
			break
	if not _cards.is_empty():
		choose(first)


## 지금 탭의 k번째 카드를 고른다
func choose(k: int) -> void:
	if current_tab < 0 or k < 0 or k >= _cards.size():
		return
	_cards[k].button_pressed = true
	chosen = tabs[current_tab].items[k]
	_show(chosen)


## 그 id 의 카드가 있는 탭을 열고 고른다 (없으면 false)
func select_id(id: String) -> bool:
	for i in tabs.size():
		var items: Array = tabs[i].items
		for k in items.size():
			if str(items[k].id) == id:
				select_tab(i)
				choose(k)
				return true
	return false


func set_more_open(open: bool) -> void:
	_more.visible = open
	_more_button.text = ("세부 설정 ▾" if open else "세부 설정 ▸") + "   " + _more_summary()


## 접힌 세부 설정의 지금 값 한 줄
func _more_summary() -> String:
	var parts: PackedStringArray = [["훈련", "실전", "악조건"][_realism.selected], "직접 고름" if _judgment.selected == 0 else "대원이 알아서"]
	if _difficulty.selected > 0:
		parts.append("자동화 " + ["", "입문", "중급", "상급"][_difficulty.selected])
	return " · ".join(parts)


## 고른 시나리오로 시작 (오류가 있으면 시작하지 않는다)
func start() -> void:
	if chosen.is_empty() or not (chosen.errors as PackedStringArray).is_empty():
		return
	GameManager.mode = "교육" if _mode_edu.button_pressed else "평가"
	GameManager.difficulty = ["", "입문", "중급", "상급"][_difficulty.selected]
	GameManager.realism = ["훈련", "실전", "악조건"][_realism.selected]
	GameManager.crew_judgment = _judgment.selected == 0
	start_requested.emit(str(chosen.path))


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey and event.pressed and not event.echo):
		return
	if blocked.is_valid() and bool(blocked.call()):
		return
	var key := (event as InputEventKey).keycode
	if key in [KEY_ENTER, KEY_KP_ENTER]:
		_consume()
		start()
	elif key == KEY_ESCAPE:
		_consume()
		back_requested.emit()


## 카드: 외관 사진 · 이름 · 난이도 점과 예상 시간 (이번 주 훈련 ★, 오류 ⚠)
func _card(s: Dictionary, weekly: bool) -> Button:
	var m: Dictionary = s.meta
	var card := Button.new()
	card.toggle_mode = true
	card.button_group = _card_group
	card.focus_mode = Control.FOCUS_NONE
	card.custom_minimum_size = CARD_SIZE
	card.tooltip_text = str(s.title)
	for st: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		card.add_theme_stylebox_override(st, _card_style(st))
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.add_theme_constant_override("separation", 6)
	for side in ["left", "top", "right"]:
		v.set("offset_" + side, 8 if side != "right" else -8)
	card.add_child(v)
	var pic_path := ScenarioGroups.image_path(str(s.id))
	if pic_path != "":
		var pic := TextureRect.new()
		pic.texture = load(pic_path)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		pic.custom_minimum_size = IMAGE_SIZE
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(pic)
	else:
		var blank := ColorRect.new()
		blank.color = Color(1, 1, 1, 0.05)
		blank.custom_minimum_size = IMAGE_SIZE
		blank.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(blank)
	var card_name := _label(16, Color("f1f5f9"))
	card_name.text = ("★ " if weekly else "") + str(s.title)
	# 이름은 두 줄까지 (넘치면 …)
	card_name.max_lines_visible = 2
	card_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	card_name.custom_minimum_size = Vector2(IMAGE_SIZE.x, 44)
	card_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(card_name)
	var foot := HBoxContainer.new()
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var diff := str(m.get("difficulty", ""))
	var dots := _label(16, DOT_COLORS[clampi(ScenarioGroups.dots(diff), 0, 3)])
	dots.text = "%s  %s" % [ScenarioGroups.dots_text(diff), diff]
	dots.autowrap_mode = TextServer.AUTOWRAP_OFF
	dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foot.add_child(dots)
	var time := _label(15, Color("94a3b8"))
	time.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	time.autowrap_mode = TextServer.AUTOWRAP_OFF
	time.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	time.text = "⚠ 오류" if not (s.errors as PackedStringArray).is_empty() else ("약 %d분" % int(m.estimated_min) if m.has("estimated_min") else "")
	if not (s.errors as PackedStringArray).is_empty():
		time.add_theme_color_override("font_color", Color("fca5a5"))
	time.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foot.add_child(time)
	v.add_child(foot)
	var k := _cards.size()
	card.pressed.connect(choose.bind(k))
	card.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.double_click and e.button_index == MOUSE_BUTTON_LEFT:
			choose(k)
			start())
	return card


func _show(s: Dictionary) -> void:
	var m: Dictionary = s.meta
	_title.text = str(s.title)
	var facts: PackedStringArray = []
	if m.has("sop"):
		facts.append("SOP " + str(m.sop))
	if m.has("role"):
		facts.append(str(m.role))
	if m.has("estimated_min"):
		facts.append("약 %d분" % int(m.estimated_min))
	_facts.text = "  ·  ".join(facts)
	var weekly := InstructorSettings.weekly()
	var is_weekly := str(weekly.get("scenario", "")) == str(s.id) and str(s.id) != ""
	_weekly.visible = is_weekly
	_weekly.text = "★ 이번 주 훈련" + (" — " + str(weekly.note) if is_weekly and str(weekly.get("note", "")) != "" else "")
	var parts := ScenarioGroups.split_summary(str(m.get("summary", "")))
	_lead.text = parts[0]
	_body.text = parts[1]
	_body.visible = parts[1] != ""
	for c in _goals.get_children():
		c.queue_free()
	var objectives: Array = s.objectives
	if not objectives.is_empty():
		var head := _label(16, Color("e2e8f0"))
		head.text = "학습 목표"
		_goals.add_child(head)
		for i in mini(objectives.size(), MAX_OBJECTIVES):
			var l := _label(15, Color("cbd5e1"))
			l.text = "•  " + str(objectives[i])
			_goals.add_child(l)
		if objectives.size() > MAX_OBJECTIVES:
			var more := _label(14, Color("64748b"))
			more.text = "   외 %d개 — 결과 화면에서 모두 확인" % (objectives.size() - MAX_OBJECTIVES)
			_goals.add_child(more)
	var errors: PackedStringArray = s.errors
	_errors.visible = not errors.is_empty()
	_errors.text = "시나리오 오류 — 고친 뒤 다시 실행하세요\n" + "\n".join(Array(errors).map(func(e: String) -> String: return "•  " + e))
	_start.disabled = not errors.is_empty()


## 카드 칸 수를 너비에 맞춘다
func _fit_columns() -> void:
	if _grid == null:
		return
	var w := size.x - 80 - 500 - 24
	_grid.columns = maxi(1, int((w + 16) / (CARD_SIZE.x + 16)))


func _label(px: int, color: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _option(items: Array, selected: int) -> OptionButton:
	var o := OptionButton.new()
	o.focus_mode = Control.FOCUS_NONE
	o.custom_minimum_size = Vector2(0, 40)
	for t: String in items:
		o.add_item(t)
	o.select(selected)
	o.item_selected.connect(func(_i: int) -> void: set_more_open(_more.visible))
	_more.add_child(o)
	return o


func _switch(text: String, group: ButtonGroup) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.button_group = group
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 46)
	b.add_theme_font_size_override("font_size", 17)
	_style_tab(b)
	return b


## 탭·스위치: 고른 것은 밝은 바탕 + 노란 밑줄
func _style_tab(b: Button) -> void:
	var off := StyleBoxFlat.new()
	off.bg_color = Color(0.04, 0.05, 0.08, 0.72)
	off.set_content_margin_all(8)
	var hover: StyleBoxFlat = off.duplicate()
	hover.bg_color = Color(0.12, 0.14, 0.18, 0.85)
	var on: StyleBoxFlat = off.duplicate()
	on.bg_color = Color(0.2, 0.22, 0.27, 0.95)
	on.border_color = Color("fbbf24")
	on.border_width_bottom = 3
	b.add_theme_stylebox_override("normal", off)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", on)
	b.add_theme_stylebox_override("hover_pressed", on)
	b.add_theme_color_override("font_color", Color("94a3b8"))
	b.add_theme_color_override("font_hover_color", Color("e2e8f0"))
	b.add_theme_color_override("font_pressed_color", Color("fde68a"))
	b.add_theme_color_override("font_hover_pressed_color", Color("fde68a"))


func _card_style(state: String) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.04, 0.05, 0.08, 0.78)
	st.border_color = Color(1, 1, 1, 0.1)
	st.set_border_width_all(1)
	st.set_corner_radius_all(8)
	if state == "hover":
		st.bg_color = Color(0.1, 0.12, 0.16, 0.9)
		st.border_color = Color(1, 1, 1, 0.35)
	elif state in ["pressed", "hover_pressed"]:
		st.bg_color = Color(0.12, 0.13, 0.17, 0.95)
		st.border_color = Color("fbbf24")
		st.set_border_width_all(3)
	return st


## 배경 그림 위의 반투명 어두운 판
static func glass() -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.04, 0.05, 0.08, 0.78)
	st.border_color = Color(1, 1, 1, 0.12)
	st.set_border_width_all(1)
	st.set_corner_radius_all(8)
	st.set_content_margin_all(18)
	return st


## 키를 받았다고 표시 (창에 붙어 있지 않은 자동 테스트에서는 건너뛴다)
func _consume() -> void:
	var vp := get_viewport()
	if vp:
		vp.set_input_as_handled()
