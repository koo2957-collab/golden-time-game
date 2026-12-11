class_name ScenarioMenu
extends Control
## 시작 화면 (2026-12-11 첫 화면 — 프로스트펑크·도어 키커스 방식):
##   제목 화면: 큰 메뉴(훈련 시작·캠페인·내 기록·설정, 종료), 오른쪽 위 교육생 프로필
##   훈련 시작 → 훈련 고르기(ScenarioPicker: 건물 종류 탭·카드), 설정 → 화면·소리·교관 설정·편집기·프로필·자료 출처
## 문제가 있는 시나리오는 시작할 수 없다. 개발용 시나리오는 교관 설정에서 켤 때만 보인다.

signal start_requested(path: String)
## 게임 종료 버튼 (확인 창은 main이 띄운다, 기획안 8-4)
signal quit_requested

const BG := Color(0.05, 0.07, 0.1)
## 시작 화면 배경 그림과 그 위를 덮는 어둡기 (화면 설정값)
const OPENING_PATH := "res://art/ui/opening.jpg"
const OPENING_SHADE := 0.45
const OPENING_SHADE_PICKER := 0.7

enum Page { TITLE, PICKER, SETTINGS }

var scenarios: Array[Dictionary] = []
var page := Page.TITLE
## 열려 있는 내 기록·교관 설정 등 덮개 화면
var overlay: Control
var picker: ScenarioPicker
var _title_page: Control
var _settings_page: Control
var _shade: ColorRect
var _profile_label: Label
var _profile_panel: PanelContainer
var _profile_name: LineEdit
var _profile_unit: LineEdit
var _built := false


func _ready() -> void:
	build()


## 화면을 만든다 (한 번만 — 자동 테스트는 _ready 가 불리지 않는 때라 직접 부른다)
func build() -> void:
	if _built:
		return
	_built = true
	if not GameManager.defaults_applied:
		GameManager.defaults_applied = true
		var defs: Dictionary = InstructorSettings.load_settings().get("defaults", {})
		GameManager.mode = str(defs.get("mode", GameManager.mode))
		GameManager.difficulty = str(defs.get("difficulty", GameManager.difficulty))
		GameManager.realism = str(defs.get("realism", GameManager.realism))
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	# 배경 그림 (2026-11-27 사용자 제공 '오프닝 화면' — art/ui/opening.jpg): 화면을 꽉 채우고, 글이 읽히게 어둡게 덮는다
	if ResourceLoader.exists(OPENING_PATH):
		var pic := TextureRect.new()
		pic.texture = load(OPENING_PATH)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(pic)
	_shade = ColorRect.new()
	_shade.color = Color(BG, OPENING_SHADE)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shade)
	_title_page = _menu_page("FIRE COMMANDER", "현장지휘 훈련", "재난현장 표준작전절차(2025)로 익히는 선착대장·지휘대장 훈련", [
		["훈련 시작", open_picker, true],
		["캠페인", open_campaign, false],
		["내 기록", open_history, false],
		["설정", open_settings, false],
		["종료", func() -> void: quit_requested.emit(), false],
	])
	add_child(_title_page)
	_settings_page = _menu_page("", "설정", "", [
		["화면·소리", open_display, false],
		["교관 설정", open_instructor, false],
		["시나리오 편집기", open_editor, false],
		["교육생 프로필", open_profile, false],
		["자료 출처", open_credits, false],
		["←  뒤로", show_title, false],
	])
	add_child(_settings_page)
	picker = ScenarioPicker.new()
	picker.build()
	picker.start_requested.connect(func(path: String) -> void: start_requested.emit(path))
	picker.back_requested.connect(show_title)
	picker.blocked = _covered
	add_child(picker)
	# 오른쪽 위: 교육생 프로필 (기획안 8-4 화면 흐름: 타이틀 → 프로필 → 스테이지 선택). 결과 파일·CSV에만 쓴다
	var prow := HBoxContainer.new()
	prow.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	prow.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	prow.offset_top = 28
	prow.offset_right = -40
	prow.add_theme_constant_override("separation", 10)
	_profile_label = Label.new()
	_profile_label.add_theme_font_size_override("font_size", 16)
	_profile_label.add_theme_color_override("font_color", Color("cbd5e1"))
	prow.add_child(_profile_label)
	var pb := Button.new()
	pb.text = "바꾸기"
	pb.flat = true
	pb.focus_mode = Control.FOCUS_NONE
	pb.add_theme_color_override("font_color", Color("fde68a"))
	pb.pressed.connect(open_profile)
	prow.add_child(pb)
	_title_page.add_child(prow)
	_refresh_profile()
	reload()
	show_title()


## 제목 화면·설정 화면: 왼쪽 가운데의 큰 글자 메뉴 (마우스를 올리면 빨간 막대와 밝은 바탕)
func _menu_page(eyebrow: String, title: String, sub: String, items: Array) -> Control:
	var page_root := Control.new()
	page_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	v.grow_vertical = Control.GROW_DIRECTION_BOTH
	v.offset_left = 120
	v.add_theme_constant_override("separation", 6)
	page_root.add_child(v)
	if eyebrow != "":
		var e := Label.new()
		e.text = eyebrow
		e.add_theme_font_size_override("font_size", 18)
		e.add_theme_color_override("font_color", Color("f87171"))
		v.add_child(e)
	var t := Label.new()
	t.text = title
	t.add_theme_font_size_override("font_size", 56)
	t.add_theme_color_override("font_color", Color("fde68a"))
	t.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	t.add_theme_constant_override("shadow_offset_y", 3)
	v.add_child(t)
	if sub != "":
		var s := Label.new()
		s.text = sub
		s.add_theme_font_size_override("font_size", 17)
		s.add_theme_color_override("font_color", Color("cbd5e1"))
		v.add_child(s)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 36)
	v.add_child(gap)
	for spec: Array in items:
		v.add_child(_menu_button(str(spec[0]), spec[1], bool(spec[2])))
	return page_root


func _menu_button(text: String, cb: Callable, main: bool) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(380, 60)
	b.add_theme_font_size_override("font_size", 32 if main else 28)
	var off := StyleBoxFlat.new()
	off.bg_color = Color(0, 0, 0, 0)
	off.content_margin_left = 20
	off.content_margin_top = 6
	off.content_margin_bottom = 6
	var on: StyleBoxFlat = off.duplicate()
	on.bg_color = Color(1, 1, 1, 0.08)
	on.border_color = Color("dc2626")
	on.border_width_left = 5
	b.add_theme_stylebox_override("normal", off)
	b.add_theme_stylebox_override("hover", on)
	b.add_theme_stylebox_override("pressed", on)
	b.add_theme_color_override("font_color", Color("fde68a") if main else Color("e2e8f0"))
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	b.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	b.pressed.connect(cb)
	return b


func _show_page(p: Page) -> void:
	page = p
	_title_page.visible = p == Page.TITLE
	_settings_page.visible = p == Page.SETTINGS
	picker.visible = p == Page.PICKER
	_shade.color = Color(BG, OPENING_SHADE_PICKER if p != Page.TITLE else OPENING_SHADE)


func show_title() -> void:
	_show_page(Page.TITLE)


func open_picker() -> void:
	_show_page(Page.PICKER)


func open_settings() -> void:
	_show_page(Page.SETTINGS)


## 자료 출처 (P15): data/credits.json
func open_credits() -> void:
	var d: Variant = JsonData.load_file("res://data/credits.json")
	var lines: Array = d.get("lines", []) if d is Dictionary else []
	var dlg := AcceptDialog.new()
	dlg.title = "자료 출처"
	dlg.dialog_text = "
".join(lines)
	dlg.ok_button_text = "닫기"
	add_child(dlg)
	dlg.confirmed.connect(dlg.queue_free)
	dlg.canceled.connect(dlg.queue_free)
	dlg.popup_centered()


func _refresh_profile() -> void:
	var p := Profile.load_profile()
	_profile_label.text = "교육생: %s" % (Profile.text(p) if not p.is_empty() and Profile.text(p) != "" else "이름을 넣어 주세요")


## 프로필 입력 창 (처음 실행하면 자동으로 뜬다)
func open_profile() -> void:
	if _profile_panel == null:
		_profile_panel = PanelContainer.new()
		_profile_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		_profile_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_profile_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
		_profile_panel.custom_minimum_size = Vector2(460, 0)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 10)
		_profile_panel.add_child(v)
		var t := Label.new()
		t.text = "교육생 프로필"
		t.add_theme_font_size_override("font_size", 24)
		v.add_child(t)
		var n := Label.new()
		n.text = "이름과 소속은 결과 파일·결과 CSV(교관 제출용)에만 들어갑니다.\n순위는 만들지 않습니다."
		n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		n.custom_minimum_size = Vector2(420, 0)
		v.add_child(n)
		_profile_name = LineEdit.new()
		_profile_name.placeholder_text = "이름"
		v.add_child(_profile_name)
		_profile_unit = LineEdit.new()
		_profile_unit.placeholder_text = "소속 (예: ○○119안전센터)"
		v.add_child(_profile_unit)
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_END
		var cancel := Button.new()
		cancel.text = "나중에"
		cancel.pressed.connect(func() -> void: _profile_panel.visible = false)
		row.add_child(cancel)
		var ok := Button.new()
		ok.text = "저장"
		ok.pressed.connect(func() -> void:
			Profile.save_profile(_profile_name.text, _profile_unit.text)
			_profile_panel.visible = false
			_refresh_profile())
		row.add_child(ok)
		v.add_child(row)
		add_child(_profile_panel)
	var p := Profile.load_profile()
	_profile_name.text = str(p.get("name", ""))
	_profile_unit.text = str(p.get("unit", ""))
	_profile_panel.visible = true


## 시나리오 목록을 다시 읽어 훈련 고르기 카드를 만든다 (편집기·교관 설정 저장 뒤에도)
func reload() -> void:
	scenarios = ScenarioLoader.list()
	picker.load_scenarios(scenarios, InstructorSettings.show_dev())


func open_campaign() -> void:
	var ui := CampaignUi.new()
	ui.scenario_chosen.connect(select_id)
	_open(ui)


## 시나리오 id로 훈련 고르기를 열고 그 카드를 고른다
func select_id(id: String) -> void:
	if picker.select_id(id):
		open_picker()


func open_editor() -> void:
	var ui := ScenarioEditorUi.new()
	ui.saved.connect(reload)
	_open(ui)


func open_history() -> void:
	_open(HistoryUi.new())


func open_instructor() -> void:
	var ui := InstructorUi.new()
	ui.saved.connect(reload)
	_open(ui)


func open_display() -> void:
	_open(DisplayUi.new())


func _open(ui: Control) -> void:
	if is_instance_valid(overlay):
		overlay.queue_free()
	overlay = ui
	add_child(ui)


## 위에 덮개 화면이나 프로필 창이 떠 있는가
func _covered() -> bool:
	return (is_instance_valid(overlay) and not overlay.is_queued_for_deletion()) or (is_instance_valid(_profile_panel) and _profile_panel.visible)


## 제목 화면: Enter = 훈련 시작, 설정 화면: Esc = 뒤로 (훈련 고르기의 키는 ScenarioPicker 가 받는다)
func _unhandled_key_input(event: InputEvent) -> void:
	if _covered() or not (event is InputEventKey and event.pressed and not event.echo):
		return
	var key := (event as InputEventKey).keycode
	if page == Page.TITLE and key in [KEY_ENTER, KEY_KP_ENTER]:
		_consume()
		open_picker()
	elif page == Page.SETTINGS and key == KEY_ESCAPE:
		_consume()
		show_title()


## 키를 받았다고 표시 (창에 붙어 있지 않은 자동 테스트에서는 건너뛴다)
func _consume() -> void:
	var vp := get_viewport()
	if vp:
		vp.set_input_as_handled()
