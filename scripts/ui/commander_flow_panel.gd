class_name CommanderFlowPanel
extends VBoxContainer
## 오른쪽 위 '지휘 순서' 목록 (2026-12-22 사용자 결정 — 지휘관 명령이 두 번씩 들어가야 하고 이름이 직관적이지 않다):
## 지휘관만 할 수 있는 명령을 시간 순서 묶음(도착·전개·구조·구급·마무리)으로, 한 줄 한 번 누르면 바로 지시 (아래 바와 같은 명령 — pressed).
##   · 지금 활동 단계의 묶음이 펼쳐지고 다른 묶음은 접힌다 (머리를 누르면 펴고 접기)
##   · 한 명령은 ✓ + 한 시각(신고 뒤), 교육·훈련은 다음 할 일에 노란 '다음' (teaches_fn — 실전·악조건은 표시 없음, 평가)
##   · 아래에 되풀이 칩(보완 보고·인원 점검·전략)과 빨간 긴급 줄(전원 철수·긴급탈출)
## 순서·이름은 data/command/commander_flow.json (CommanderFlow)

signal pressed(id: String)

const ROW_H := 30.0
const REFRESH_S := 0.3
const NEXT := Color("fde047")
const DONE := Color("64748b")
const TEXT := Color("e2e8f0")
const DANGER_BG := Color(0.45, 0.08, 0.08, 0.92)

var sim: SimWorld
var flow: CommanderFlow
## 다음 할 일을 보여 주는가 (World: 교육·훈련)
var teaches_fn := Callable()
## 그 명령이 잠겼는가 (튜토리얼 — Hud._locked)
var locked_fn := Callable()
var _rows: Dictionary = {}
var _times: Dictionary = {}
var _heads: Dictionary = {}
var _counts: Dictionary = {}
var _bodies: Dictionary = {}
## 사용자가 펴고 접은 묶음 (id → bool). 없으면 활동 단계를 따른다
var _open: Dictionary = {}
var _chips: Dictionary = {}
var _danger: Dictionary = {}
var _hints: Dictionary = {}
var _left := 0.0


func setup(p_sim: SimWorld) -> void:
	sim = p_sim
	flow = CommanderFlow.new(sim)
	add_theme_constant_override("separation", 2)
	for g: Dictionary in CommandCard.load_board():
		for it: Dictionary in g.get("items", []):
			_hints[str(it.id)] = str(it.get("hint", ""))
	for it: Dictionary in CommandCard.load_tools():
		_hints[str(it.id)] = str(it.get("hint", ""))
	var title := Label.new()
	title.text = "지휘 순서 — 누르면 바로 지시"
	title.add_theme_font_size_override("font_size", 12)
	title.add_theme_color_override("font_color", SidePanelStyle.DIM)
	add_child(title)
	var n := 0
	for g: Dictionary in flow.groups:
		n += 1
		var gid := str(g.id)
		var head := _row_button(14, true)
		head.pressed.connect(_toggle.bind(gid))
		_heads[gid] = head
		_counts[gid] = _right_label(head, 12)
		head.set_meta("title", "%d. %s" % [n, str(g.label)])
		add_child(head)
		var body := VBoxContainer.new()
		body.add_theme_constant_override("separation", 1)
		for id: Variant in g.get("items", []):
			var b := _row_button(15, false)
			var sid := str(id)
			b.pressed.connect(func() -> void: pressed.emit(sid))
			b.tooltip_text = _tip(sid)
			_rows[sid] = b
			_times[sid] = _right_label(b, 12)
			body.add_child(b)
		_bodies[gid] = body
		add_child(body)
	var sep := HSeparator.new()
	sep.add_theme_color_override("separator", SidePanelStyle.LINE)
	add_child(sep)
	var chips := HBoxContainer.new()
	chips.add_theme_constant_override("separation", 4)
	for id: Variant in CommanderFlow.repeat_ids():
		var c := _chip(str(id), Color(0.12, 0.17, 0.25, 0.95))
		chips.add_child(c)
		_chips[str(id)] = c
	add_child(chips)
	var danger := HBoxContainer.new()
	danger.add_theme_constant_override("separation", 4)
	for id: Variant in CommanderFlow.emergency_ids():
		var c := _chip(str(id), DANGER_BG)
		c.add_theme_color_override("font_color", Color("fecaca"))
		danger.add_child(c)
		_danger[str(id)] = c
	add_child(danger)
	refresh()


func _tip(id: String) -> String:
	var t := CommanderFlow.label(id)
	if str(_hints.get(id, "")) != "":
		t += "\n" + str(_hints[id])
	return t


## 줄 단추: 글은 왼쪽, 오른쪽 끝에 작은 글(시각·개수)
func _row_button(font: int, head: bool) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(0, ROW_H - (4.0 if head else 0.0))
	b.add_theme_font_size_override("font_size", font)
	b.add_theme_color_override("font_color", TEXT)
	b.add_theme_color_override("font_disabled_color", DONE)
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		var st := StyleBoxFlat.new()
		st.bg_color = {"normal": Color(0, 0, 0, 0.0) if not head else Color(0.08, 0.12, 0.18, 0.9),
			"hover": Color(0.13, 0.22, 0.32, 0.95), "pressed": Color(0.2, 0.32, 0.45, 1.0), "disabled": Color(0, 0, 0, 0.0)}[state]
		st.set_corner_radius_all(4)
		st.content_margin_left = 8 if head else 14
		st.content_margin_right = 52
		b.add_theme_stylebox_override(state, st)
	return b


func _right_label(b: Button, font: int) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", font)
	l.add_theme_color_override("font_color", SidePanelStyle.DIM)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.offset_right = -8
	b.add_child(l)
	return l


func _chip(id: String, bg: Color) -> Button:
	var c := Button.new()
	c.text = CommanderFlow.label(id)
	c.focus_mode = Control.FOCUS_NONE
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.custom_minimum_size = Vector2(0, 30)
	c.add_theme_font_size_override("font_size", 13)
	c.tooltip_text = _tip(id)
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		var st := StyleBoxFlat.new()
		st.bg_color = bg.lightened({"normal": 0.0, "hover": 0.15, "pressed": 0.3, "disabled": 0.0}[state])
		st.set_corner_radius_all(4)
		st.set_content_margin_all(4)
		c.add_theme_stylebox_override(state, st)
	c.pressed.connect(func() -> void: pressed.emit(id))
	return c


func _toggle(gid: String) -> void:
	_open[gid] = not _is_open(flow.groups.filter(func(g: Dictionary) -> bool: return str(g.id) == gid)[0])
	refresh()


func _is_open(g: Dictionary) -> bool:
	var gid := str(g.id)
	if _open.has(gid):
		return bool(_open[gid])
	# 교육·훈련: 다음 할 일이 든 묶음도 펼친다 (앞 단계에서 빠뜨린 일)
	if teaches_fn.is_valid() and bool(teaches_fn.call()) and flow.next_id() in (g.get("items", []) as Array):
		return true
	return flow.group_current(g)


func _process(delta: float) -> void:
	if sim == null or not is_visible_in_tree():
		return
	_left -= delta
	if _left <= 0.0:
		_left = REFRESH_S
		refresh()


## 줄마다 ✓·다음·시각, 묶음 펴고 접기, 잠금
func refresh() -> void:
	if flow == null:
		return
	var next := flow.next_id() if teaches_fn.is_valid() and bool(teaches_fn.call()) else ""
	for g: Dictionary in flow.groups:
		var gid := str(g.id)
		var open := _is_open(g)
		var cnt := flow.group_count(g)
		var head: Button = _heads[gid]
		head.text = "%s %s" % ["▾" if open else "▸", str(head.get_meta("title"))]
		(_counts[gid] as Label).text = ("✓ " if cnt.x == cnt.y else "") + "%d/%d" % [cnt.x, cnt.y]
		(_bodies[gid] as Control).visible = open
		for id: Variant in g.get("items", []):
			var sid := str(id)
			var b: Button = _rows[sid]
			var tick := flow.done_tick(sid)
			var done := tick >= 0
			var mark := "✓" if done else ("●" if sid == next else "○")
			b.text = "%s  %s" % [mark, CommanderFlow.label(sid)]
			b.add_theme_color_override("font_color", NEXT if sid == next else TEXT)
			b.disabled = done or _locked(sid)
			var tl: Label = _times[sid]
			tl.text = TeamStrip.clock_text(flow.since_call_at(tick)) if done else ("다음" if sid == next else "")
			tl.add_theme_color_override("font_color", NEXT if sid == next else SidePanelStyle.DIM)
	for id: String in _chips:
		var t := flow.done_tick(id)
		var c: Button = _chips[id]
		c.disabled = _locked(id)
		c.tooltip_text = _tip(id) + ("\n마지막: %s" % TeamStrip.clock_text(flow.since_call_at(t)) if t >= 0 else "")
	for id: String in _danger:
		(_danger[id] as Button).disabled = _locked(id)


func _locked(id: String) -> bool:
	return (sim != null and sim.view_only) or (locked_fn.is_valid() and bool(locked_fn.call(id)))
