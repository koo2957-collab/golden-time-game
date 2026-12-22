class_name DebriefUi
extends Control
## 디브리핑 화면 (SOP 113-2.1). 활동이 끝나면 전체 화면으로 띄운다. (2026-12-11 사용자 결정 — 부분별 카드)
##   위: 등급 배지 · 시나리오와 종료 사유 · 5축 막대 / 기록 칸 6개 (초진·완진·사용 수량·수손·재발화·소실)
##   왼쪽 목차: 요약(잘한 점·고칠 점) · ① 무엇을 계획했나 · ② 실제로 무슨 일이 · ③ 왜 일어났나(축별 카드·SOP·왜?) · ④ 다음에는
##   아래: [다시 보기] 시점 고르기 · 이 시점부터 다시 하기 · 리플레이 보기 | [나가기] 보고서 저장 · 다시 시작 · 다음 스테이지 · 메인 메뉴로 · 게임 종료(확인)
## 모양 수치는 data/ui/debrief.json

signal restart_requested
signal menu_requested
## tick 시점(그 사건 직전)부터 다시 하기
signal replay_requested(tick: int)
## 리플레이 보기 (명령 없이 기록대로, R12)
signal view_requested(tick: int)
## 인쇄용 보고서·CSV 저장 (R12)
signal export_requested
## 다음 스테이지 (캠페인 순서의 다음 시나리오 파일 경로, P11-1)
signal next_requested(path: String)
## 게임 종료 (확인 창에서 한 번 더 누른 뒤)
signal quit_requested

const STYLE_PATH := "res://data/ui/debrief.json"
const SECTIONS := ["요약", "① 무엇을 계획했나", "② 실제로 무슨 일이", "③ 왜 일어났나", "④ 다음에는"]

static var _style: Dictionary = {}

var report: Dictionary = {}
## 지금 보이는 목차 번호 (SECTIONS)
var section := 0
## 아래 단추 {id: Button} — replay, view, export, restart, next, menu, quit
var buttons: Dictionary = {}
var _saved := false
var _nav: Array[Button] = []
var _content: VBoxContainer
var _scroll: ScrollContainer
var _moments: OptionButton
var _bar: HBoxContainer
var _confirm: Control


static func style() -> Dictionary:
	if _style.is_empty():
		var data: Variant = JsonData.load_file(STYLE_PATH)
		_style = data if data is Dictionary else {}
	return _style


static func col(key: String) -> Color:
	return Color(str(style().get("colors", {}).get(key, "#ffffff")))


static func num(key: String) -> float:
	return float(style().get(key, 0.0))


static func font(key: String) -> int:
	return int(style().get("font", {}).get(key, 16))


func show_report(p_report: Dictionary, saved_path: String) -> void:
	report = p_report
	_saved = saved_path != ""
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	for c in get_children():
		remove_child(c)
		c.queue_free()
	buttons.clear()
	_nav.clear()
	var bg := ColorRect.new()
	bg.color = col("bg")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, int(num("margin")))
	add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", int(num("gap")))
	margin.add_child(box)
	box.add_child(_header())
	box.add_child(_tiles())
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", int(num("gap")) + 4)
	box.add_child(body)
	body.add_child(_nav_column())
	_scroll = ScrollContainer.new()
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(_scroll)
	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", int(num("gap")))
	_scroll.add_child(_content)
	box.add_child(_bottom_bar())
	_confirm = _quit_confirm()
	add_child(_confirm)
	show_section(0)
	visible = true


## 목차 수 (조작 점검용)
func section_count() -> int:
	return SECTIONS.size()


## 예전 이름 (ui_smoke)
func tab_count() -> int:
	return section_count()


## 고를 수 있는 다시 하기 시점 수 (조작 점검용)
func moment_count() -> int:
	return _moments.item_count


## 목차 i번을 본문에 그린다
func show_section(i: int) -> void:
	section = clampi(i, 0, SECTIONS.size() - 1)
	for k in _nav.size():
		_nav[k].button_pressed = k == section
	for c in _content.get_children():
		_content.remove_child(c)
		c.queue_free()
	match section:
		0: _summary()
		1: _plan()
		2: _actual()
		3: _why()
		4: _next()
	if _scroll.is_inside_tree():
		_scroll.scroll_vertical = 0


## 지금 본문의 글자 전부 (점검용)
func section_text() -> String:
	var out: PackedStringArray = []
	_collect_text(_content, out)
	return "\n".join(out)


## 아래 단추 줄이 차지하는 최소 너비 (화면 안에 들어가는지 점검용)
func bar_min_width() -> float:
	return _bar.get_combined_minimum_size().x


func open_quit_confirm() -> void:
	_confirm.visible = true


func quit_confirm_visible() -> bool:
	return _confirm != null and _confirm.visible


func confirm_quit() -> void:
	_confirm.visible = false
	quit_requested.emit()


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE):
		return
	if quit_confirm_visible():
		_confirm.visible = false
		if get_viewport():
			get_viewport().set_input_as_handled()


# --- 위: 등급·축 막대·기록 칸 ---

func _grade_color(grade: String) -> Color:
	return col("good") if grade in ["S", "A"] else (col("warn") if grade in ["B", "C"] else col("bad"))


func _score_color(score: float) -> Color:
	return col("good") if score >= Evaluator.STRENGTH_MIN else (col("bad") if score < Evaluator.WEAKNESS_MAX else col("warn"))


func _header() -> Control:
	var r := report
	var panel := _panel(col("panel"), col("card_border"), 0)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	panel.add_child(row)
	# 등급 배지
	var gc := _grade_color(str(r.get("grade", "D")))
	var badge := _panel(Color(gc, 0.12), gc, 3)
	badge.custom_minimum_size = Vector2(num("badge"), num("badge"))
	var bbox := VBoxContainer.new()
	bbox.alignment = BoxContainer.ALIGNMENT_CENTER
	bbox.add_theme_constant_override("separation", -6)
	badge.add_child(bbox)
	bbox.add_child(_label(str(r.get("grade", "")), font("badge"), gc, HORIZONTAL_ALIGNMENT_CENTER))
	bbox.add_child(_label("%.1f점" % float(r.get("points", 0.0)), font("body"), col("text"), HORIZONTAL_ALIGNMENT_CENTER))
	row.add_child(badge)
	# 시나리오·종료
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.add_theme_constant_override("separation", 4)
	row.add_child(info)
	info.add_child(_label("디브리핑", font("head"), col("warn")))
	info.add_child(_label("%s · %s 모드 · 난이도 %s · 활동 시간 %s" % [r.get("scenario_title", ""), r.get("mode", "평가"),
		r.get("difficulty", ""), _clock(float(r.get("end_time_s", 0.0)))], font("small"), col("dim")))
	var end_text := "종료: %s" % r.get("end_reason", "")
	var end_color := col("text")
	if str(r.get("result", "완료")) == "미완료":
		end_text = "미완료 — %s. 등급은 참고용이며 캠페인 진행에는 넣지 않습니다" % r.get("end_reason", "")
		end_color = col("warn")
	elif str(r.get("end_type", "")) != "":
		var burnout := str(r.end_type) == MissionEndChecker.END_BURNOUT
		end_text = "종료: %s%s" % [r.end_type, " — 재산 보호·화재 안정화 0점 (기획안 8-3)" if burnout else ""]
		end_color = col("bad") if burnout else col("text")
	info.add_child(_label(end_text, font("body"), end_color))
	if bool(r.get("capped", false)):
		info.add_child(_label("등급 상한: %s" % "; ".join(PackedStringArray(r.get("cap_reasons", []))), font("small"), col("bad")))
	var foot := "판정 근거: %s · 결과는 지도·개선 용도로만 씁니다 (SOP 113-3.1.6)" % r.get("basis", "")
	if _saved:
		foot += " · 내 기록에 저장함"
	info.add_child(_label(foot, font("small"), col("dim")))
	# 5축 막대
	var axes := VBoxContainer.new()
	axes.alignment = BoxContainer.ALIGNMENT_CENTER
	axes.add_theme_constant_override("separation", 6)
	row.add_child(axes)
	for a: Dictionary in r.get("axes", []):
		axes.add_child(_axis_row(str(a.name), float(a.score), bool(a.applicable), num("axis_name_width"), style().get("axis_bar", [210, 10])))
	return panel


## 축 한 줄: 이름 · 막대 · 점수
func _axis_row(name_text: String, score: float, applicable: bool, name_w: float, bar_size: Array, fsize := -1) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	var fs := fsize if fsize > 0 else font("small")
	var n := _label(name_text, fs, col("text"))
	n.custom_minimum_size.x = name_w
	h.add_child(n)
	var bar := _meter(score if applicable else 0.0, _score_color(score), Vector2(float(bar_size[0]), float(bar_size[1])))
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(bar)
	var v := _label("%d%%" % roundi(score * 100.0) if applicable else "해당 없음", fs, _score_color(score) if applicable else col("dim"))
	v.custom_minimum_size.x = 64
	h.add_child(v)
	return h


func _tiles() -> Control:
	var r := report
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(num("gap")))
	var kd := float(r.get("knockdown_s", -1.0))
	var ac := float(r.get("all_clear_s", -1.0))
	var rek := int(r.get("rekindles", 0))
	var tiles := [
		["초진", _clock(kd) if kd >= 0.0 else "없음", col("text") if kd >= 0.0 else col("dim")],
		["완진 선언", _clock(ac) if ac >= 0.0 else "없음", col("text") if ac >= 0.0 else col("dim")],
		["사용 수량", "%sL" % _thousands(int(r.get("water_total_l", 0))), col("text")],
		["수관 채움", "%sL" % _thousands(int(r.get("hose_fill_l", 0))), col("dim")],
		["수손", "%sL" % _thousands(int(r.get("water_damage_l", 0))), col("text")],
		["재발화", "%d건" % rek, col("bad") if rek > 0 else col("good")],
		["소실 정도", "%s %d%%" % [r.get("loss_class", ""), roundi(float(r.get("loss_ratio", 0.0)) * 100.0)], col("text")],
	]
	for t: Array in tiles:
		var p := _panel(col("panel"), col("card_border"), 0)
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 0)
		p.add_child(v)
		v.add_child(_label(str(t[0]), font("small"), col("dim")))
		v.add_child(_label(str(t[1]), font("tile_value"), t[2]))
		row.add_child(p)
	return row


func _nav_column() -> Control:
	var v := VBoxContainer.new()
	v.custom_minimum_size.x = num("nav_width")
	v.add_theme_constant_override("separation", 6)
	for i in SECTIONS.size():
		var b := Button.new()
		b.text = SECTIONS[i]
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size.y = num("button_h")
		b.add_theme_font_size_override("font_size", font("body"))
		var off := _box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0)
		var on := _box(col("nav_on"), col("accent"), 0)
		on.border_width_left = 4
		var hover := _box(Color(col("nav_on"), 0.5), Color(0, 0, 0, 0), 0)
		b.add_theme_stylebox_override("normal", off)
		b.add_theme_stylebox_override("hover", hover)
		b.add_theme_stylebox_override("pressed", on)
		b.add_theme_stylebox_override("hover_pressed", on)
		b.add_theme_color_override("font_color", col("dim"))
		b.add_theme_color_override("font_pressed_color", col("text"))
		b.add_theme_color_override("font_hover_pressed_color", col("text"))
		b.add_theme_color_override("font_hover_color", col("text"))
		b.pressed.connect(show_section.bind(i))
		_nav.append(b)
		v.add_child(b)
	return v


# --- 본문 ---

func _summary() -> void:
	var n := int(num("summary_max"))
	var good := _card("잘한 점 — 계속 유지", col("good"))
	var strengths: Array = report.get("strengths", [])
	if strengths.is_empty():
		good.add_child(_rich("[color=#%s]기준을 넉넉히 넘은 항목이 아직 없습니다.[/color]" % _hex("dim")))
	for s: Dictionary in strengths.slice(0, n):
		good.add_child(_rich("[b]%s[/b]  [color=#%s]SOP %s[/color]\n[color=#%s]%s[/color]" % [s.title, _hex("quote"), s.sop, _hex("dim"), s.detail]))
	var bad := _card("고칠 점 — 다음에는", col("warn"))
	var weak: Array = report.get("weaknesses", [])
	if weak.is_empty():
		bad.add_child(_rich("기준에 크게 못 미친 항목이 없습니다."))
	for w: Dictionary in weak.slice(0, n):
		bad.add_child(_weak_rich(w))
	if strengths.size() > n or weak.size() > n:
		_content.add_child(_rich("[color=#%s]나머지는 ④ 다음에는, 판정 근거는 ③ 왜 일어났나에서 봅니다.[/color]" % _hex("dim")))


func _weak_rich(w: Dictionary) -> RichTextLabel:
	return _rich("[b]%s[/b]  [color=#%s]SOP %s[/color]\n[color=#%s]결과: %s[/color]\n[color=#%s]→ %s[/color]" % [
		w.title, _hex("quote"), w.sop, _hex("dim"), w.detail, _hex("good"), w.advice])


func _plan() -> void:
	var p: Dictionary = report.get("plan", {})
	var goal := _card("학습 목표", col("quote"))
	var lines: PackedStringArray = []
	for o in p.get("objectives", []):
		lines.append("• %s" % o)
	lines.append("[color=#%s]바람직한 종결 상태: %s[/color]" % [_hex("dim"), p.get("end_state", "")])
	goal.add_child(_rich("\n".join(lines)))
	var first := _card("최초 상황보고 (SOP 101-2.1)", col("warn"))
	lines = ["[b]지휘권 선언[/b]  %s" % p.get("declared", "")]
	for it: Dictionary in p.get("report_items", []):
		var mark := ""
		if it.scored:
			mark = "  [color=#%s]✓[/color]" % _hex("good") if it.correct else "  [color=#%s]✗ 확인 가능했던 사실: %s[/color]" % [_hex("bad"), it.truth]
		lines.append("%s %s: %s%s" % [_circled(int(it.no)), it.name, it.answer, mark])
	first.add_child(_rich("\n".join(lines)))
	var cmd := _card("지휘 결정", col("text"))
	var changes: Array = p.get("strategy_changes", [])
	var org: Array = p.get("organization", [])
	cmd.add_child(_rich("[b]전략 변경[/b]  %s\n[b]단위대[/b]  %s\n[b]지원 요청[/b]  %s" % [
		", ".join(PackedStringArray(changes)) if not changes.is_empty() else "없음",
		", ".join(PackedStringArray(org)) if not org.is_empty() else "지정하지 않음", p.get("support", "")]))


func _actual() -> void:
	var h: Dictionary = report.get("hidden", {})
	var hid := _card("숨은 정보 공개", col("warn"))
	var parts: PackedStringArray = []
	parts.append(_list_block("구조대상자", h.get("victims", [])))
	var st: PackedStringArray = []
	for s in h.get("statements", []):
		st.append("• [color=#%s]%s[/color]" % [_hex("bad") if str(s).contains("— 틀림") else _hex("text"), s])
	if not st.is_empty():
		parts.append("[color=#%s][b]관계인 진술의 진위[/b][/color]\n%s" % [_hex("warn"), "\n".join(st)])
	if not (h.get("faces", []) as Array).is_empty():
		parts.append(_list_block("면별 정보", h.faces))
	parts.append(_list_block("불이 난 구획", h.get("fire_rooms", [])))
	hid.add_child(_rich("\n\n".join(parts)))
	var tl := _card("타임라인", col("text"))
	tl.add_child(_rich("\n".join(PackedStringArray(report.get("timeline", [])))))


func _list_block(title: String, items: Array) -> String:
	var lines: PackedStringArray = ["[color=#%s][b]%s[/b][/color]" % [_hex("warn"), title]]
	if items.is_empty():
		lines.append("[color=#%s]없음[/color]" % _hex("dim"))
	for x in items:
		lines.append("• %s" % x)
	return "\n".join(lines)


func _why() -> void:
	_content.add_child(_rich("[color=#%s]'누가'가 아니라 '무엇'이 결과를 만들었는지 봅니다 (SOP 113-2.1③). 판단 → 결과 → SOP 조항 → 왜(소방전술). 기준값 중 '추정'은 현장 검수 전 값이고, 초 단위 기준 시간과 출동대 수 기준은 SOP 원문에 없는 훈련 설정값입니다.[/color]" % _hex("dim"), font("small")))
	for a: Dictionary in report.get("axes", []):
		var card := _card("", _score_color(float(a.score)) if a.applicable else col("dim"))
		card.add_child(_axis_row(str(a.name), float(a.score), bool(a.applicable), 160.0, style().get("card_bar", [180, 8]), font("title")))
		var lines: PackedStringArray = []
		var skipped: PackedStringArray = []
		for r: Dictionary in report.get("rules", []):
			if r.axis != a.id:
				continue
			if not r.applicable:
				skipped.append("%s (SOP %s)" % [r.title, r.sop])
				continue
			var c := _score_color(float(r.score)).to_html(false)
			var crit := "  [color=#%s][등급 상한 %s][/color]" % [_hex("bad"), r.cap.grade] if r.violated else ""
			var block: PackedStringArray = ["[color=#%s][b]%d%%[/b][/color]  [b]%s[/b]  [color=#%s](SOP %s, %s)[/color]%s" % [c, roundi(float(r.score) * 100.0), r.title, _hex("dim"), r.sop, r.source, crit]]
			block.append(str(r.detail))
			block.append("[color=#%s]SOP %s「%s」[/color]" % [_hex("quote"), r.sop, r.text])
			if str(r.get("tactic_text", "")) != "":
				block.append("[color=#%s]왜? %s — %s[/color]" % [_hex("dim"), r.tactic, r.tactic_text])
			lines.append("\n".join(block))
		if not skipped.is_empty():
			lines.append("[color=#%s]이번 판에 해당 없음: %s[/color]" % [_hex("dim"), " · ".join(skipped)])
		if not lines.is_empty():
			card.add_child(_rich("\n\n".join(lines)))
	_text_card("판단 요청 해설 — 내 지시 · SOP · 해설", report.get("card_lines", []))
	_text_card("도면과 구조 정보", report.get("intel_lines", []))
	var decisions: Array = report.get("decisions", [])
	if not decisions.is_empty():
		var lines: PackedStringArray = []
		for d: Dictionary in decisions:
			lines.append("[b]%s[/b]  %s\n[color=#%s]%s[/color]" % [d.time, d.decision, _hex("dim"), d.context])
		_card("주요 의사결정과 그때 알던 정보 (SOP 111-2.2)", col("quote")).add_child(_rich("\n".join(lines)))


func _next() -> void:
	var good := _card("잘한 점 — 계속 유지", col("good"))
	var strengths: Array = report.get("strengths", [])
	if strengths.is_empty():
		good.add_child(_rich("[color=#%s]기준을 넉넉히 넘은 항목이 아직 없습니다.[/color]" % _hex("dim")))
	for s: Dictionary in strengths:
		good.add_child(_rich("[b]%s[/b]  [color=#%s]SOP %s[/color] — %s" % [s.title, _hex("quote"), s.sop, s.detail]))
	var bad := _card("고칠 점 — 다음에는", col("warn"))
	var weak: Array = report.get("weaknesses", [])
	if weak.is_empty():
		bad.add_child(_rich("기준에 크게 못 미친 항목이 없습니다."))
	for w: Dictionary in weak:
		bad.add_child(_weak_rich(w))
	_text_card("지휘관의 판단 시간 (실제 초)", report.get("decision_lines", []))


## 글 줄 목록 카드 (비어 있으면 만들지 않는다)
func _text_card(title: String, lines: Array) -> void:
	if lines.is_empty():
		return
	_card(title, col("text")).add_child(_rich("\n".join(PackedStringArray(lines))))


# --- 아래 단추 ---

func _bottom_bar() -> Control:
	var panel := _panel(col("panel"), col("card_border"), 0)
	_bar = HBoxContainer.new()
	_bar.add_theme_constant_override("separation", 10)
	panel.add_child(_bar)
	_bar.add_child(_label("다시 보기", font("small"), col("dim")))
	_moments = OptionButton.new()
	_moments.focus_mode = Control.FOCUS_NONE
	_moments.custom_minimum_size = Vector2(num("moments_width"), num("button_h"))
	_moments.clip_text = true
	_moments.fit_to_longest_item = false
	var mbox := _box(col("card"), col("card_border"), 1)
	mbox.content_margin_top = 6
	mbox.content_margin_bottom = 6
	_moments.add_theme_stylebox_override("normal", mbox)
	var ticks: Array = report.get("timeline_ticks", [])
	var timeline: Array = report.get("timeline", [])
	for i in mini(ticks.size(), timeline.size()):
		if int(ticks[i]) > 0:
			_moments.add_item("%s 직전" % timeline[i])
			_moments.set_item_metadata(_moments.item_count - 1, int(ticks[i]))
	_bar.add_child(_moments)
	var can_replay: bool = report.get("replayable", true) and _moments.item_count > 0
	_moments.disabled = not can_replay
	var replay := _button("replay", "이 시점부터 다시 하기", func() -> void:
		if _moments.selected >= 0:
			replay_requested.emit(int(_moments.get_item_metadata(_moments.selected))))
	replay.disabled = not can_replay
	if not report.get("replayable", true):
		replay.tooltip_text = "개발용 기능(즉시 발화·정보 안개 끄기)을 쓴 판은 다시 하기를 할 수 없습니다."
	var view := _button("view", "리플레이 보기", func() -> void:
		if _moments.selected >= 0:
			view_requested.emit(int(_moments.get_item_metadata(_moments.selected))))
	view.disabled = not can_replay
	view.tooltip_text = "고른 시점부터 명령 없이 기록대로 다시 봅니다.\nT로 열화상(온도), 연기는 화면에 그대로 보입니다"
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bar.add_child(spacer)
	_button("export", "보고서 저장", func() -> void: export_requested.emit()).tooltip_text = "인쇄용 보고서(HTML)와 CSV 한 줄을 저장합니다"
	_button("restart", "다시 시작 (F5)", func() -> void: restart_requested.emit())
	var next := Campaign.next_path(str(report.get("scenario_id", "")))
	if next != "":
		_button("next", "다음 스테이지 ▶", func() -> void: next_requested.emit(next))
	_button("menu", "메인 메뉴로", func() -> void: menu_requested.emit(), "primary")
	_button("quit", "게임 종료", open_quit_confirm, "danger")
	return panel


func _button(id: String, text: String, on_press: Callable, kind := "") -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size.y = num("button_h")
	b.add_theme_font_size_override("font_size", font("button"))
	if kind == "":
		var plain := _box(col("card"), col("card_border"), 1)
		plain.content_margin_left = 16
		plain.content_margin_right = 16
		var lit := plain.duplicate() as StyleBoxFlat
		lit.bg_color = col("nav_on")
		lit.border_color = col("dim")
		b.add_theme_stylebox_override("normal", plain)
		b.add_theme_stylebox_override("hover", lit)
		b.add_theme_stylebox_override("pressed", lit)
		b.add_theme_stylebox_override("disabled", plain)
	else:
		var c := col("accent") if kind == "primary" else col("bad")
		var normal := _box(Color(c, 0.85) if kind == "primary" else Color(0, 0, 0, 0), c, 2)
		normal.content_margin_left = 18
		normal.content_margin_right = 18
		var hover := normal.duplicate() as StyleBoxFlat
		hover.bg_color = c if kind == "primary" else Color(c, 0.2)
		b.add_theme_stylebox_override("normal", normal)
		b.add_theme_stylebox_override("hover", hover)
		b.add_theme_stylebox_override("pressed", hover)
		b.add_theme_color_override("font_color", Color.WHITE if kind == "primary" else c)
		b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.pressed.connect(on_press)
	buttons[id] = b
	_bar.add_child(b)
	return b


func _quit_confirm() -> Control:
	var shade := ColorRect.new()
	shade.color = col("shade")
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	shade.visible = false
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.add_child(center)
	var panel := _panel(col("panel"), col("bad"), 2)
	panel.custom_minimum_size.x = 460
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	panel.add_child(v)
	v.add_child(_label("게임을 끝낼까요?", font("head") - 4, col("text")))
	v.add_child(_label("결과는 이미 내 기록에 저장했습니다." if _saved else "이 판의 결과는 저장하지 않았습니다.", font("body"), col("dim")))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	var cancel := Button.new()
	cancel.text = "취소"
	cancel.focus_mode = Control.FOCUS_NONE
	cancel.custom_minimum_size = Vector2(110, num("button_h"))
	cancel.pressed.connect(func() -> void: shade.visible = false)
	row.add_child(cancel)
	var ok := Button.new()
	ok.text = "게임 종료"
	ok.focus_mode = Control.FOCUS_NONE
	ok.custom_minimum_size = Vector2(130, num("button_h"))
	var box := _box(col("bad"), col("bad"), 0)
	ok.add_theme_stylebox_override("normal", box)
	ok.add_theme_stylebox_override("hover", box)
	ok.add_theme_color_override("font_color", Color.BLACK)
	ok.add_theme_color_override("font_hover_color", Color.BLACK)
	ok.pressed.connect(confirm_quit)
	row.add_child(ok)
	return shade


# --- 도움 ---

## 본문 카드: 왼쪽 색 띠 + 제목. 안에 넣을 VBox를 돌려준다
func _card(title: String, accent: Color) -> VBoxContainer:
	var p := _panel(col("card"), accent, 0)
	(p.get_theme_stylebox("panel") as StyleBoxFlat).border_width_left = 4
	_content.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	if title != "":
		v.add_child(_label(title, font("title"), accent))
	return v


func _panel(bg: Color, border: Color, border_w: int) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _box(bg, border, border_w))
	return p


func _box(bg: Color, border: Color, border_w: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(10)
	s.content_margin_left = 18
	s.content_margin_right = 18
	s.content_margin_top = 12
	s.content_margin_bottom = 12
	return s


## 가로 막대 (0~1)
func _meter(ratio: float, color: Color, size_px: Vector2) -> Control:
	var back := ColorRect.new()
	back.color = col("bar_bg")
	back.custom_minimum_size = size_px
	var fill := ColorRect.new()
	fill.color = color
	fill.anchor_right = clampf(ratio, 0.0, 1.0)
	fill.anchor_bottom = 1.0
	back.add_child(fill)
	return back


func _label(text: String, fsize: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.add_theme_font_size_override("font_size", fsize)
	l.add_theme_color_override("font_color", color)
	return l


func _rich(bbcode: String, fsize := -1) -> RichTextLabel:
	var l := RichTextLabel.new()
	l.bbcode_enabled = true
	l.fit_content = true
	l.scroll_active = false
	l.selection_enabled = true
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var s := fsize if fsize > 0 else font("body")
	l.add_theme_font_size_override("normal_font_size", s)
	l.add_theme_font_size_override("bold_font_size", s + 1)
	l.text = "[color=#%s]%s[/color]" % [_hex("text"), TextLines.split_indented(bbcode)]
	return l


func _collect_text(n: Node, out: PackedStringArray) -> void:
	if n is Label:
		out.append((n as Label).text)
	elif n is RichTextLabel:
		out.append((n as RichTextLabel).get_parsed_text())
	for c in n.get_children():
		_collect_text(c, out)


static func _hex(key: String) -> String:
	return col(key).to_html(false)


static func _thousands(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.right(3) + out
		s = s.left(s.length() - 3)
	return ("-" if n < 0 else "") + s + out


static func _clock(seconds: float) -> String:
	var s := int(seconds)
	return "%02d:%02d" % [floori(s / 60.0), s % 60]


static func _circled(n: int) -> String:
	var marks := ["①", "②", "③", "④", "⑤", "⑥", "⑦", "⑧", "⑨"]
	return marks[n - 1] if n >= 1 and n <= marks.size() else str(n)
