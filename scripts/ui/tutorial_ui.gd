class_name TutorialUi
extends Control
## 튜토리얼 안내판 (시나리오 tutorial: 단계 파일). 지금 할 일과 SOP 근거를 보여 주고,
## 조건이 이루어지면 다음 단계로 넘어간다. 게임을 멈추지 않는다. 시뮬레이션은 읽기만 한다.
## 단계 조건(check) 종류는 _done()에 있다.
## 2026-12-07 사용자 결정: 왼쪽 위(왼쪽 열 맨 위 — 자리는 Hud 가 place()로 정한다), 한 줄에 한 문장.
##   단계 글: do(할 일 — ①②③ 번호) · note(참고, 흐리게) · keys(조작 한 줄) · sop + why(근거 한 줄)

const CHECK_S := 0.25
const WIDTH := 400.0
const NUMS := ["①", "②", "③", "④", "⑤", "⑥"]

var sim: SimWorld
var selection: SelectionController
var steps: Array = []
var finish: Dictionary = {}
var index := 0
var finished := false
var _panel: PanelContainer
var _label: RichTextLabel
var _timer := 0.0
var _had_fire := false


func setup(p_sim: SimWorld, p_selection: SelectionController, path: String) -> void:
	sim = p_sim
	selection = p_selection
	var data: Variant = JsonData.load_file(path)
	steps = data.get("steps", []) if data is Dictionary else []
	finish = data.get("finish", {}) if data is Dictionary else {}
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.12, 0.1, 0.96)
	style.border_color = Color("34d399")
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(12)
	_panel.add_theme_stylebox_override("panel", style)
	_panel.custom_minimum_size = Vector2(WIDTH, 0)
	_label = RichTextLabel.new()
	_label.bbcode_enabled = true
	_label.fit_content = true
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.custom_minimum_size = Vector2(WIDTH - 24, 0)
	_label.add_theme_font_size_override("normal_font_size", 16)
	_label.add_theme_constant_override("line_separation", 3)
	_panel.add_child(_label)
	add_child(_panel)
	visible = not steps.is_empty()
	place(Vector2(16.0, 40.0))
	_refresh()


func current() -> Dictionary:
	return steps[index] if index < steps.size() else {}


## 안내판 왼쪽 위 모서리 (Hud 가 매 프레임 왼쪽 열 자리에 맞춘다)
func place(pos: Vector2) -> void:
	if _panel:
		_panel.position = pos.round()


## 떠 있는 안내판의 아래 끝 화면 y (안 보이면 0) — Hud 가 층 막대·출동 준비판을 그 아래에서 시작한다
func bottom() -> float:
	if _panel == null or not visible:
		return 0.0
	return _panel.position.y + _panel.size.y


## 떠 있는 안내판의 오른쪽 끝 화면 x (안 보이면 0) — 위쪽 알림이 이보다 오른쪽에서 시작한다
func right() -> float:
	if _panel == null or not visible:
		return 0.0
	return _panel.position.x + _panel.size.x


func _process(delta: float) -> void:
	if sim == null or finished or steps.is_empty():
		return
	_timer += delta
	if _timer < CHECK_S:
		return
	_timer = 0.0
	check()


## 조건을 확인하고 이루어진 단계만큼 넘어간다
func check() -> void:
	if finished or steps.is_empty():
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
		_refresh()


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
