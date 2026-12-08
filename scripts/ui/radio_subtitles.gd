class_name RadioSubtitles
extends VBoxContainer
## 무전 자막 줄 (2026-11-27 사용자 결정 — 위쪽 알림 칩에서 무전을 빼고 무전은 여기 한 곳에):
##   화면 아래 가운데(팀 초상화 줄 위, 2026-12-08), 최근 무전 2~3줄 + 지금 송신 중인 무전. 줄마다 말한 쪽 배지(분대 색 원 + 짧은 이름)·이름·본문
##   (레인보우 식스 자막처럼 누가 말하는지 색으로). 대원 안전 무전은 빨간 테두리. 5초 뒤 사라진다 (실제 시간이 아니라 현장 시간)
## 말한 쪽이 대원이면 그 분대 머리 위에 짧은 말풍선(bark), 대원 안전 무전이면 위 가운데 긴급 띠(urgent) — HUD 가 받아 그린다

## 대원이 무전으로 말하는 문장: 그 자리 머리 위 짧은 말풍선 (pos 칸 좌표, lv 층). 문장이 바뀔 때마다 그 문장으로 (2026-12-08 — 말하듯).
## rings = 처음 문장만 자리 고리를 퍼뜨린다
signal bark(pos: Vector2, lv: int, color: Color, text: String, seconds: float, rings: bool)
## 대원 안전 무전이 시작됐다: 위 가운데 긴급 띠
signal urgent(speaker: String, body: String, color: Color, label: String, pos: Vector2, lv: int)

const SHOW_S := 5.0
const MAX_LINES := 3
const FONT_PX := 17
const BADGE_PX := 26.0
const BARK_S := 3.0
const BARK_MAX := 24
const SAFETY_COLOR := Color("f87171")
const BARK_COLOR := Color("7dd3fc")

var sim: SimWorld
var _shown_key := ""
var _last_current := -1
## 송신 중인 무전의 본문 글자 칸 — 송신 시간에 맞춰 한 글자씩 보인다 (2026-12-08 사용자: 말처럼)
var _live_body: Label
var _live_msg: Radio.Message
## 지금 말풍선에 띄운 문장 번호 (송신 중인 무전)
var _bark_line := -1
var _bark_at := {}


func setup(p_sim: SimWorld) -> void:
	sim = p_sim
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 5)


## 매 프레임: 보일 무전이 바뀌었으면 줄을 다시 만든다. 새로 송신을 시작한 무전이면 말풍선·긴급 띠
func refresh() -> void:
	var radio := sim.command.radio
	var now := sim.clock.tick
	var list: Array = []
	for i in range(radio.history.size() - 1, -1, -1):
		var m: Radio.Message = radio.history[i]
		if (now - m.end_tick) * SimClock.TICK_DT > SHOW_S or list.size() >= MAX_LINES:
			break
		list.push_front([m, false])
	if radio.current:
		list.append([radio.current, true])
		if radio.current.seq != _last_current:
			_last_current = radio.current.seq
			_on_start(radio.current)
		_speak(radio.current, now)
	var key := ""
	for it: Array in list:
		key += "%d%s," % [(it[0] as Radio.Message).seq, "*" if it[1] else ""]
	if key == _shown_key:
		return
	_shown_key = key
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_live_body = null
	_live_msg = null
	for it: Array in list:
		add_child(_row(it[0], it[1]))
	visible = not list.is_empty()
	if radio.current:
		_speak(radio.current, now)


## 떠 있는 자막 글 (화면 점검용)
func lines_text() -> String:
	var out: PackedStringArray = []
	for row in get_children():
		var parts: PackedStringArray = []
		for l in row.find_children("*", "Label", true, false):
			parts.append((l as Label).text)
		out.append(" ".join(parts))
	return "\n".join(out)


## 말한 쪽 {color, label(배지 글), name, crew(없으면 null)}
func speaker_of(sender: String) -> Dictionary:
	for c in sim.units.crews:
		if sim.units.crew_name(c) == sender or (sim.units.whole_squad(c) and sim.units.squads[c.squad_id].name == sender):
			return {"color": sim.units.squads[c.squad_id].color, "label": TeamStrip.short_label(sim, c), "name": sender, "crew": c}
	# 출동대 이름 또는 "진압1 펌프차"처럼 출동대 이름으로 시작하는 쪽 (차량 운전원)
	for s in sim.units.squads:
		if s.name == sender or sender.begins_with(s.name + " "):
			return {"color": s.color, "label": s.name, "name": sender, "crew": null}
	if sender == CommandSystem.COMMANDER:
		return {"color": SpriteArt.helmet_color("지휘"), "label": "지휘", "name": sender, "crew": null}
	return {"color": Color("64748b"), "label": sender.substr(0, 2), "name": sender, "crew": null}


func _on_start(m: Radio.Message) -> void:
	var sp := speaker_of(m.sender)
	var crew: Crew = sp.crew
	var pos := Vector2(-1, -1)
	var lv := 0
	_bark_line = -1
	_bark_at = {}
	if crew != null and not crew.leader.aboard:
		pos = crew.leader.pos
		lv = crew.leader.level
		_bark_at = {"pos": pos, "lv": lv}
	if m.priority == Radio.Priority.SAFETY:
		urgent.emit(str(sp.name), m.body, sp.color, str(sp.label), pos, lv)


## 송신 진행(0~1): 무전 길이 가운데 지금까지 흐른 몫 (현장 시간)
static func progress(m: Radio.Message, now: int) -> float:
	if m.start_tick < 0 or m.duration_s <= 0.0:
		return 1.0
	return clampf((now - m.start_tick) * SimClock.TICK_DT / m.duration_s, 0.0, 1.0)


## 송신 중인 무전: 본문을 송신 시간에 맞춰 보이고, 대원이면 지금 말하는 문장을 머리 위 말풍선으로
func _speak(m: Radio.Message, now: int) -> void:
	var k := progress(m, now)
	var lines := TextLines.split(m.body).split("\n")
	var total := 0
	for l in lines:
		total += l.length()
	var said := roundi(k * total)
	if _live_body != null and _live_msg == m:
		# 줄바꿈 글자 수를 더해 Label 글자 수로
		var shown := 0
		var left := said
		for i in lines.size():
			if left <= lines[i].length():
				shown += left
				break
			shown += lines[i].length() + 1
			left -= lines[i].length()
		_live_body.visible_characters = -1 if k >= 1.0 else shown
	if _bark_at.is_empty():
		return
	var line := 0
	var acc := 0
	for i in lines.size():
		acc += lines[i].length()
		line = i
		if said < acc:
			break
	if line == _bark_line:
		return
	_bark_line = line
	var t: String = lines[line]
	if t.length() > BARK_MAX:
		t = t.substr(0, BARK_MAX - 1) + "…"
	# 이 문장을 말하는 시간 + 조금 (마지막 문장은 BARK_S 동안 남는다)
	var secs := BARK_S if line == lines.size() - 1 else maxf(1.2, m.duration_s * float(lines[line].length()) / maxf(1.0, total) + 0.4)
	bark.emit(_bark_at.pos, int(_bark_at.lv), SAFETY_COLOR if m.priority == Radio.Priority.SAFETY else BARK_COLOR, t, secs, line == 0)


func _row(m: Radio.Message, live: bool) -> Control:
	var safety := m.priority == Radio.Priority.SAFETY
	var sp := speaker_of(m.sender)
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.03, 0.05, 0.08, 0.8)
	st.set_corner_radius_all(6)
	st.content_margin_left = 6
	st.content_margin_right = 12
	st.content_margin_top = 3
	st.content_margin_bottom = 3
	if safety:
		st.set_border_width_all(2)
		st.border_color = SAFETY_COLOR
	panel.add_theme_stylebox_override("panel", st)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 7)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(row)
	var badge := Control.new()
	badge.custom_minimum_size = Vector2(BADGE_PX, BADGE_PX)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var col: Color = sp.color
	var lab := str(sp.label)
	badge.draw.connect(func() -> void: draw_badge(badge, badge.size * 0.5, BADGE_PX * 0.5, col, lab))
	row.add_child(badge)
	var who := str(sp.name)
	if m.receiver != CommandSystem.COMMANDER:
		who += " → " + m.receiver
	row.add_child(_label(("▶ " if live else "") + who, col.lightened(0.45) if col.v < 0.85 else col, true))
	# 한 문장은 한 줄 (2026-12-07 사용자) — 폭은 가장 긴 줄에 맞춘다
	var body_text := TextLines.split(m.body)
	var body := _label(body_text, Color("fecaca") if safety else Color("f1f5f9"), false)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var w := 0.0
	for line in body_text.split("\n"):
		w = maxf(w, get_theme_default_font().get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_PX).x)
	body.custom_minimum_size = Vector2(minf(w + 4.0, 620.0), 0)
	row.add_child(body)
	if live:
		body.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
		_live_body = body
		_live_msg = m
	return panel


func _label(text: String, color: Color, strong: bool) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", FONT_PX - (1 if strong else 0))
	l.add_theme_color_override("font_color", color)
	if strong:
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
		l.add_theme_constant_override("outline_size", 2)
	return l


## 말한 쪽 배지: 어두운 테두리 + 분대 색 원 + 짧은 이름 (아래 팀 초상과 같은 모양)
static func draw_badge(ci: CanvasItem, at: Vector2, r: float, color: Color, label: String) -> void:
	ci.draw_circle(at, r, Color(0.06, 0.09, 0.14, 0.95))
	ci.draw_circle(at, r - 2.5, color.darkened(0.15))
	var font := ThemeDB.fallback_font
	var fs := 9 if label.length() > 3 else 10
	var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	ci.draw_string(font, at + Vector2(-w * 0.5, fs * 0.38), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
