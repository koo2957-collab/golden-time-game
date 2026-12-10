class_name DispatchUi
extends Control
## 출동 중 장면 (기획안 4-4, 2026-11-14 사용자 결정 — 예전: 출동 지령 창 하나에 지령·배치·장비·임무를 한꺼번에).
## 소방차가 도시를 달리는 동안 결정을 한 번에 하나씩 묻는다 (프로스트펑크의 사건 창 방식):
##   오른쪽 = 장면 (먹물 바탕 + 차량 안에서 무전하는 소방관 그림 + 글 + 둥근 단추) — 가운데의 출동 경로·현장을 가리지 않는다
##   왼쪽 = 출동 준비판 (받은 상황실 무전, 신고 후 시각, 결정 목록과 고른 것, '현장 도착' 단추)
## 장면 순서 (data/ui/dispatch.json order): 출동 지령 → 상황실 요청 카드(관계자 조치·예비 소방용수) → 상황실 추가 무전
##   → 장비 챙기기(체크 목록) → 조마다 도착 후 임무 → 선착 차량 배치
## 시간: 실제 시간으로 흐른다 (phase_params dispatch_real_s). 현장 시계는 멈춰 있다 — 불은 이미 계산되어 있다
##   훈련: 차가 현장 앞에 닿아도 결정을 마칠 때까지 기다린다
##   실전·악조건: 시간이 다 되면 그대로 도착한다 — 정하지 않은 것은 준비하지 않은 것 (장비 없음, 임무 없음, 카드는 '정하지 않음')
##   결정을 모두 마치면 '현장 도착(Enter)'으로 남은 길을 건너뛴다 (결정은 건너뛸 수 없다)
##   마지막 결정 뒤에는 오른쪽에 마무리 안내 장면("건너뛰고 현장 도착")이 뜬다 (2026-11-15 — 차가 닿을 때까지 쳐다보지 않게)
## 결정은 여기서 바로 시뮬레이션에 넣지 않는다 — 도착할 때 CommandUi가 result()를 명령(기록·다시 하기 대상)으로 내린다

## 현장 도착 (차가 닿았거나 건너뜀). CommandUi가 결정을 명령으로 내리고 장면을 닫는다
signal finished

const PATH := "res://data/ui/dispatch.json"
const PANEL_BG := Color(0.07, 0.09, 0.12, 0.92)
const TEXT_COLOR := Color("e2e8f0")
const DIM_COLOR := Color("94a3b8")
const HEAD_COLOR := Color("fde68a")
const DONE_COLOR := Color("86efac")
## 준비판 위 띠 (차량 단말기 출동 지령 화면처럼 빨간 띠, 2026-12-10)
const BAND_COLOR := Color("a61b1b")
const ACCENT := Color("e2e8f0")
## _shown 에 쓰는 값: 마무리 안내 장면이 떠 있다
const CLOSING := -3

var sim: SimWorld
## 설정값 (data/ui/dispatch.json 의 value) · 장면 글
var p: Dictionary = {}
var texts: Dictionary = {}
## 장면 목록. 하나 = {kind, mode(pick 누르면 답 / multi 여럿 고르고 확인 / select 하나 고르고 확인), name, tag, who, portrait,
##   title, text, options [{text, value, note}], picked [고른 보기 순서], answered, cap, confirm, lines, card_id, crew_id}
var steps: Array[Dictionary] = []
## 지금 장면 (steps.size()면 모두 마침)
var index := 0
## 출동 단계에 흐른 실제 시간 (초)
var real_s := 0.0
## 출동 중인가 (장면·준비판이 떠 있다)
var active := false
## 남은 길을 건너뛰는 중
var skipping := false
## 장면의 위쪽 한계를 알려 주는 함수 (튜토리얼 안내판 아래로 내리기 — HUD가 넣는다). 없으면 0
var top_inset := Callable()
## 왼쪽 출동 준비판 위 끝의 최소 y (튜토리얼 안내판 아래 — Hud 가 정한다, 2026-12-07)
var prep_inset := Callable()
var _gap := 0.0
var _skip_rate := 1.0
var _shown := -2
var _scene: Control
var _portrait: TextureRect
var _badge: Label
var _tag: Label
var _ornament: Control
var _who: Label
var _head: Label
var _text: Label
## 말하는 것처럼 한 문장씩 (2026-12-08 사용자 결정)
var _reveal := SpeechReveal.new()
var _grid: GridContainer
var _desc: Label
var _confirm: Button
var _count: Label
var _buttons: Array[Button] = []
var _prep: PanelContainer
## 위 빨간 띠의 '신고 후 mm:ss'
var _head_clock: Label
var _clock: Label
var _bar: ProgressBar
## 무전 메시지 줄 (시각 + 한 사실). 받은 사실이 늘 때만 다시 만든다
var _msgs: VBoxContainer
var _msg_count := -1
## 사실마다 처음 받은 때 (출동 중 현장 초) — 메시지 앞 시각
var _fact_at: Array[int] = []
var _steps_head: Label
## 결정 점 8개 (마침 ● · 지금 ◐ · 남음 ○). 점에 마우스 = 결정 이름과 고른 답 (2026-12-10 사용자 결정)
var _step_dots: Array[Control] = []
var _now_label: Label
var _bold: FontVariation
var _go: Button
var _feedback: Label
var _feedback_box: PanelContainer
var _feedback_left := 0.0


## 설정 파일의 value 만 모은다 (texts·preassign 은 통째로)
static func load_params() -> Dictionary:
	var out: Dictionary = {}
	var data: Variant = JsonData.load_file(PATH)
	if data is Dictionary:
		for key: String in data:
			var entry: Variant = data[key]
			if entry is Dictionary and (entry as Dictionary).has("value"):
				out[key] = entry["value"]
			elif key in ["texts", "preassign"]:
				out[key] = entry
	return out


func num(key: String, fallback := 0.0) -> float:
	return float(p.get(key, fallback))


func t(key: String) -> String:
	return str(texts.get(key, key))


func setup(p_sim: SimWorld) -> void:
	sim = p_sim
	p = load_params()
	texts = p.get("texts", {})
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	build_steps()
	_build_scene()
	_build_prep()
	_build_feedback()
	visible = false


# --- 장면 목록 ---

## 시나리오로 장면 목록을 만든다 (지령 줄·출동 단계 카드·적재 장비·처음 오는 조·차량 배치 보기)
func build_steps() -> void:
	steps.clear()
	var d := sim.command.dispatch
	var lines: Array = d.get("lines", [])
	var first := clampi(int(num("brief_first_lines", 2)), 1, maxi(1, lines.size()))
	var stand_in := _portrait_path(str(p.get("portrait_key", "출동")))
	# 상황실이 말하는 지령 장면은 상황실 그림 (2026-11-25 사용자 제공 그림 — data/art.json portraits 에 그 이름이 있으면)
	var center := _portrait_path(t("brief_who"), stand_in)
	for part: String in p.get("order", ["brief", "cards", "brief_more", "loadout", "preassign", "placement"]):
		match part:
			"brief":
				if not lines.is_empty():
					steps.append(_step("brief", "pick", t("brief_title"), t("brief_tag"), t("brief_who"), center,
						str(d.get("title", t("brief_title"))), _joined(lines.slice(0, first)), [{"text": t("brief_ok"), "value": 0}],
						{"lines": lines.slice(0, first)}))
			"brief_more":
				if lines.size() > first:
					steps.append(_step("brief", "pick", t("brief_more_title"), t("brief_tag"), t("brief_who"), center,
						t("brief_more_title"), _joined(lines.slice(first)), [{"text": t("brief_more_ok"), "value": 0}],
						{"lines": lines.slice(first)}))
			"cards":
				for spec: Dictionary in sim.cards.dispatch_specs():
					var opts: Array = []
					var src: Array = spec.get("options", [])
					for i in _shuffled(src.size(), str(spec.get("id", ""))):
						opts.append({"text": str(src[i].get("text", "")), "value": i, "grade": str(src[i].get("grade", ""))})
					steps.append(_step("card", "pick", str(spec.get("title", "")), t("card_tag"), t("card_who"), stand_in,
						str(spec.get("title", "")), str(spec.get("text", "")), opts, {"card_id": str(spec.get("id", "")), "spec": spec}))
			"loadout":
				var data: Variant = JsonData.load_file("res://data/units/equipment.json")
				if data is Dictionary and not (data.get("items", []) as Array).is_empty():
					var cap := int(data.get("capacity", 3))
					var items: Array = []
					for it: Dictionary in data.get("items", []):
						items.append({"text": str(it.get("label", "")), "value": str(it.get("key", "")), "note": "%s (SOP %s)" % [it.get("note", ""), it.get("sop", "")]})
					steps.append(_step("loadout", "multi", t("loadout_title"), t("loadout_tag"), t("loadout_who"), stand_in,
						t("loadout_title"), t("loadout_text").format({"cap": cap}), items, {"cap": cap, "confirm": t("loadout_ok")}))
			"preassign":
				for c: Crew in sim.units.crews:
					if not sim.command.resources.on_scene(c.squad_id) or sim.ems.is_ems_crew(c.id):
						continue
					var squad := sim.units.squads[c.squad_id]
					var crew_name := sim.units.crew_name(c)
					var kinds: Array = []
					for k: Array in p.get("preassign", {}).get("options", []):
						if str(k[0]) == "office" and sim.plan.office.is_empty():
							continue
						kinds.append({"text": str(k[1]), "value": str(k[0])})
					steps.append(_step("preassign", "pick", "%s 임무" % crew_name, t("preassign_tag"),
						"%s · %s %s" % [crew_name, c.speaker().rank, c.speaker().name], _portrait_path(squad.type),
						t("preassign_title"), t("preassign_text").format({"crew": crew_name}), kinds, {"crew_id": c.id}))
			"placement":
				var opts := Placement.options(sim)
				if not opts.is_empty():
					var list: Array = []
					for i in opts.size():
						list.append({"text": str(opts[i].get("name", "")), "value": i, "note": str(opts[i].get("text", ""))})
					steps.append(_step("placement", "select", t("placement_title"), t("placement_tag"), t("placement_who"), stand_in,
						t("placement_title"), t("placement_text"), list, {"confirm": t("placement_ok")}))


func _step(kind: String, mode: String, step_name: String, tag: String, who: String, portrait: String, title: String, text: String,
		options: Array, more: Dictionary) -> Dictionary:
	var s := {"kind": kind, "mode": mode, "name": step_name, "tag": tag, "who": who, "portrait": portrait, "title": title, "text": text,
		"options": options, "picked": [], "answered": false}
	s.merge(more)
	return s


func _joined(lines: Array) -> String:
	return "\n".join(PackedStringArray(lines))


## 지령 글: 한 문장·한 사실이 한 줄 (" · "로 이은 사실도 줄을 나눈다, 2026-12-08)
static func _facts(text: String) -> String:
	return TextLines.split(text).replace(" · ", "\n")


## fallback: 그 이름의 그림이 없을 때 쓸 경로 (비우면 기본 그림)
func _portrait_path(key: String, fallback := "") -> String:
	var portraits: Dictionary = SpriteArt.config().get("portraits", {})
	return str(portraits.get(key, fallback if fallback != "" else portraits.get("default", "")))


## 보기 순서를 섞는다 (같은 시나리오·같은 카드는 늘 같은 순서 — 자리로 외우지 못하게, 다시 하기에서도 같게)
func _shuffled(count: int, key: String) -> Array:
	var order: Array = range(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("dispatch:%d:%s" % [sim.cards._seed, key])
	for i in range(count - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Variant = order[i]
		order[i] = order[j]
		order[j] = tmp
	return order


# --- 진행 ---

## 출동을 시작한다 (장면과 준비판을 띄운다)
func open() -> void:
	index = 0
	real_s = 0.0
	skipping = false
	_gap = num("next_delay_s", 0.6)
	_shown = -2
	_fact_at.clear()
	_msg_count = -1
	active = true
	visible = true
	_refresh()


## 도착하지 않고 닫는다 (디브리핑으로 넘어갈 때·조작 점검)
func cancel() -> void:
	active = false
	visible = false


## 결정을 모두 마쳤는가
func done() -> bool:
	return index >= steps.size()


## 지금 떠 있는 장면 (다음 장면을 기다리는 사이·모두 마친 뒤에는 빈 것)
func current() -> Dictionary:
	if not active or done() or _gap > 0.0:
		return {}
	return steps[index]


## 마무리 안내 장면이 떠 있는가: 결정을 모두 마쳤고, 차가 아직 달리는 중이고, 건너뛰기 전 (2026-11-15)
func closing_shown() -> bool:
	return active and done() and not skipping and _gap <= 0.0 and frac() < 1.0


## 마무리 안내 장면 (결정이 아니다 — steps 에 넣지 않는다). 단추 하나 = 남은 길 건너뛰기
func _closing_step() -> Dictionary:
	return _step("done", "pick", t("done_title"), t("done_tag"), t("done_who"), _portrait_path(str(p.get("portrait_key", "출동"))),
		t("done_title"), _closing_text(), [{"text": t("done_ok"), "value": 0}], {})


func _closing_text() -> String:
	return t("done_text").format({"left": ceili(real_total() - real_s)})


func real_total() -> float:
	return maxf(1.0, float(sim._phase_params.value("dispatch_real_s")))


## 출동 진행률 0~1
func frac() -> float:
	return clampf(real_s / real_total(), 0.0, 1.0)


## 도시 위 소방차가 쓰는 진행률 (출동 중이 아니면 -1)
func progress() -> float:
	return frac() if active and sim.dispatch_s > 0.0 else -1.0


## 시간이 다 되면 기다리지 않고 도착하는 방식인가 (실전·악조건)
func realtime() -> bool:
	return sim.realism in ["실전", "악조건"]


## 보기를 누른다: pick = 그 답으로 정함 / multi = 켜고 끔(정한 개수까지) / select = 고름(확인은 따로)
func choose(i: int) -> void:
	var s := current()
	if s.is_empty():
		# 마무리 안내 장면의 단추(숫자키 1) = 남은 길 건너뛰기
		if i == 0 and closing_shown():
			skip()
		return
	if i < 0 or i >= (s.options as Array).size():
		return
	var picked: Array = s.picked
	match str(s.mode):
		"pick":
			s.picked = [i]
			_answer(s)
		"multi":
			if i in picked:
				picked.erase(i)
			elif picked.size() < int(s.get("cap", 99)):
				picked.append(i)
			_fill_options(s)
		"select":
			s.picked = [i]
			_fill_options(s)


## 고른 것으로 정한다 (multi·select 장면의 확인 단추)
func confirm() -> void:
	var s := current()
	if s.is_empty() or str(s.mode) == "pick":
		return
	if str(s.mode) == "select" and (s.picked as Array).is_empty():
		return
	_answer(s)


func _answer(s: Dictionary) -> void:
	s.answered = true
	if str(s.kind) == "card" and not realtime():
		_show_feedback(s)
	index += 1
	_gap = num("next_delay_s", 0.6)
	_refresh()


## Enter: 확인할 것이 있으면 확인, 결정을 모두 마쳤으면 남은 길을 건너뛴다
func enter() -> void:
	var s := current()
	if not s.is_empty():
		if str(s.mode) != "pick":
			confirm()
		elif (s.options as Array).size() == 1:
			choose(0)
		return
	skip()


## 남은 길 건너뛰기 — 결정을 모두 마친 뒤에만 (결정은 건너뛸 수 없다, 기획안 4-4)
func skip() -> void:
	if not active or not done() or skipping:
		return
	skipping = true
	_skip_rate = maxf(1.0, (real_total() - real_s) / maxf(0.1, num("skip_s", 2.5)))
	_refresh()


## 남은 결정을 모두 첫 보기로 정한다 (조작 점검용 — 실제 화면에서는 쓰지 않는다)
func answer_rest() -> void:
	while active and not done():
		var s := steps[index]
		_gap = 0.0
		if str(s.mode) == "pick":
			choose(0)
		else:
			if str(s.mode) == "select":
				choose(0)
			confirm()
	_gap = 0.0


## 실제 시간 delta 만큼 진행한다 (_process 가 부른다)
func advance(delta: float) -> void:
	if not active:
		return
	_gap = maxf(0.0, _gap - delta)
	real_s = minf(real_total(), real_s + delta * (_skip_rate if skipping else 1.0))
	# 현장 앞: 결정을 마쳤거나, 기다리지 않는 방식이면 도착
	if frac() >= 1.0 and (done() or realtime()):
		active = false
		visible = false
		finished.emit()


## 도착할 때 명령으로 내릴 결정들.
##   cards {카드 id: 고른 선택지(카드 파일 순서) 또는 -1 = 정하지 않음} · loadout [장비 키] · has_loadout 장비 장면이 있었는가
##   placement 배치 보기 순서(-1 = 정하지 않음) · preassign {조 id(문자열): 임무 키}
func result() -> Dictionary:
	var out := {"cards": {}, "loadout": [], "has_loadout": false, "placement": -1, "preassign": {}}
	for s: Dictionary in steps:
		var picked: Array = s.picked if bool(s.answered) else []
		var opts: Array = s.options
		match str(s.kind):
			"card":
				out.cards[str(s.card_id)] = int(opts[picked[0]].value) if not picked.is_empty() else -1
			"loadout":
				out.has_loadout = true
				for i: int in picked:
					out.loadout.append(str(opts[i].value))
			"placement":
				out.placement = int(opts[picked[0]].value) if not picked.is_empty() else -1
			"preassign":
				if not picked.is_empty() and str(opts[picked[0]].value) != "":
					out.preassign[str(int(s.crew_id))] = str(opts[picked[0]].value)
	return out


## 출동 중에 정한 선착 차량 배치 (보기 순서, 아직 정하지 않았으면 -1) — 도시의 출동 행렬이 그 자리로 들어가는 길을 탄다
func placement_pick() -> int:
	for s: Dictionary in steps:
		if str(s.kind) == "placement" and bool(s.answered) and not (s.picked as Array).is_empty():
			return int(s.options[s.picked[0]].value)
	return -1


## 준비판에 적는 그 결정의 한 줄 요약
func summary(s: Dictionary) -> String:
	if not bool(s.answered):
		return ""
	var opts: Array = s.options
	var picked: Array = s.picked
	match str(s.kind):
		"brief":
			return "수신"
		"loadout":
			if picked.is_empty():
				return t("loadout_none")
			var names := PackedStringArray()
			for i: int in picked:
				names.append(str(opts[i].text))
			return ", ".join(names)
	return str(opts[picked[0]].text) if not picked.is_empty() else ""


## 지금까지 받은 상황실 무전 줄 (떠 있는 지령 장면까지)
func received_lines() -> Array:
	var out: Array = []
	for i in steps.size():
		if i > index or (i == index and _gap > 0.0):
			break
		if str(steps[i].kind) == "brief":
			out.append_array(steps[i].get("lines", []))
	return out


# --- 화면 ---

func _build_scene() -> void:
	var sw := num("scene_w", 900)
	var sh := num("scene_h", 660)
	_scene = Control.new()
	_scene.custom_minimum_size = Vector2(sw, sh)
	_scene.size = Vector2(sw, sh)
	_scene.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_scene)
	var blot := TextureRect.new()
	blot.texture = CardUi._texture(CardUi.BLOT_PATH)
	blot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	blot.stretch_mode = TextureRect.STRETCH_SCALE
	blot.size = Vector2(sw, sh)
	blot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scene.add_child(blot)
	var pr: Array = p.get("portrait_rect", [44, 120, 290, 410])
	_portrait = TextureRect.new()
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait.position = Vector2(float(pr[0]), float(pr[1]))
	_portrait.size = Vector2(float(pr[2]), float(pr[3]))
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scene.add_child(_portrait)
	_badge = Label.new()
	_badge.text = "무전"
	_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_badge.position = _portrait.position
	_badge.size = _portrait.size
	_badge.add_theme_font_size_override("font_size", 44)
	_badge.add_theme_color_override("font_color", Color(0.75, 0.82, 0.9, 0.6))
	_scene.add_child(_badge)
	var tw := num("text_w", 500)
	var box := VBoxContainer.new()
	box.position = Vector2(num("text_x", 356), num("text_y", 78))
	box.custom_minimum_size = Vector2(tw, 0)
	box.add_theme_constant_override("separation", 7)
	_scene.add_child(box)
	_tag = Label.new()
	_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tag.add_theme_font_size_override("font_size", 14)
	_tag.add_theme_color_override("font_color", CardUi.RADIO_TAG)
	box.add_child(_tag)
	_ornament = Control.new()
	_ornament.custom_minimum_size = Vector2(tw, 14)
	_ornament.draw.connect(func() -> void: CardUi.draw_ornament(_ornament, ACCENT))
	box.add_child(_ornament)
	_who = Label.new()
	_who.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_who.add_theme_font_size_override("font_size", 15)
	_who.add_theme_color_override("font_color", Color(0.78, 0.82, 0.88))
	box.add_child(_who)
	_head = Label.new()
	_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_head.custom_minimum_size = Vector2(tw, 0)
	_head.add_theme_font_size_override("font_size", 27)
	_head.add_theme_color_override("font_color", ACCENT)
	box.add_child(_head)
	_text = Label.new()
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(tw, 0)
	_text.add_theme_font_size_override("font_size", 17)
	_text.add_theme_color_override("font_color", Color(0.86, 0.88, 0.9))
	_text.add_theme_constant_override("line_spacing", 4)
	box.add_child(_text)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 6)
	box.add_child(gap)
	_grid = GridContainer.new()
	_grid.columns = 1
	_grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", 7)
	box.add_child(_grid)
	_desc = Label.new()
	_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc.custom_minimum_size = Vector2(tw, 0)
	_desc.add_theme_font_size_override("font_size", 15)
	_desc.add_theme_color_override("font_color", Color(0.8, 0.84, 0.88))
	box.add_child(_desc)
	_confirm = CardUi.pill(num("button_w", 470))
	_confirm.add_theme_color_override("font_color", HEAD_COLOR)
	_confirm.pressed.connect(confirm)
	box.add_child(_confirm)
	_count = Label.new()
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_count.add_theme_font_size_override("font_size", 14)
	_count.add_theme_color_override("font_color", DIM_COLOR)
	box.add_child(_count)
	_scene.visible = false


func _build_prep() -> void:
	# 차량 단말기(MDT) 화면 (2026-12-10 사용자 결정 — 예전: 제목·무전 문단·결정 8줄 목록, 종이 지령서 안은 되돌림)
	# 위 빨간 띠 = 사고 종류 · 신고 후 시각 → 도착까지 막대 → 시각 붙은 무전 메시지(새 것만 밝게) → 결정 점 8개 + 지금 결정 → 도착 단추
	var w := num("prep_w", 420)
	_bold = FontVariation.new()
	_bold.base_font = get_theme_default_font()
	_bold.variation_embolden = 0.7
	_prep = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL_BG
	style.border_color = Color("334155")
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(0)
	_prep.add_theme_stylebox_override("panel", style)
	_prep.custom_minimum_size = Vector2(w, 0)
	add_child(_prep)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 0)
	_prep.add_child(outer)
	# 빨간 띠
	var band := PanelContainer.new()
	var bs := StyleBoxFlat.new()
	bs.bg_color = BAND_COLOR
	bs.corner_radius_top_left = 8
	bs.corner_radius_top_right = 8
	bs.content_margin_left = 14
	bs.content_margin_right = 14
	bs.content_margin_top = 8
	bs.content_margin_bottom = 8
	band.add_theme_stylebox_override("panel", bs)
	outer.add_child(band)
	var hb := HBoxContainer.new()
	band.add_child(hb)
	var head := str(sim.command.dispatch.get("title", t("prep_title")))
	var kind := _label(head.get_slice("—", 1).strip_edges() if head.contains("—") else head, 19, Color.WHITE)
	kind.add_theme_font_override("font", _bold)
	kind.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(kind)
	_head_clock = _label("", 15, Color(1, 1, 1, 0.92))
	_head_clock.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_head_clock.size_flags_vertical = Control.SIZE_FILL
	hb.add_child(_head_clock)
	# 도착까지 막대 (띠 바로 밑, 폭 전체)
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.custom_minimum_size = Vector2(w, 4)
	_bar.max_value = 1.0
	var bar_bg := StyleBoxFlat.new()
	bar_bg.bg_color = Color(1, 1, 1, 0.08)
	var bar_fill := StyleBoxFlat.new()
	bar_fill.bg_color = HEAD_COLOR
	_bar.add_theme_stylebox_override("background", bar_bg)
	_bar.add_theme_stylebox_override("fill", bar_fill)
	outer.add_child(_bar)
	var pad := MarginContainer.new()
	for side: String in ["left", "right"]:
		pad.add_theme_constant_override("margin_" + side, 14)
	pad.add_theme_constant_override("margin_top", 8)
	pad.add_theme_constant_override("margin_bottom", 14)
	outer.add_child(pad)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	pad.add_child(box)
	var inner := w - 28.0
	_clock = _label("", 13, DIM_COLOR)
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_clock.custom_minimum_size = Vector2(inner, 0)
	box.add_child(_clock)
	box.add_child(_section(t("prep_lines")))
	_msgs = VBoxContainer.new()
	_msgs.add_theme_constant_override("separation", 3)
	box.add_child(_msgs)
	_lines_spacer(box)
	# 결정 점
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	_steps_head = _label("", 14, DIM_COLOR)
	_steps_head.add_theme_font_override("font", _bold)
	_steps_head.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_steps_head)
	var dots := HBoxContainer.new()
	dots.add_theme_constant_override("separation", 4)
	dots.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(dots)
	for i in steps.size():
		var d := Control.new()
		d.custom_minimum_size = Vector2(18, 18)
		d.mouse_filter = Control.MOUSE_FILTER_STOP
		d.set_meta("state", "todo")
		d.draw.connect(_draw_dot.bind(d))
		dots.add_child(d)
		_step_dots.append(d)
	_now_label = _label("", 15, HEAD_COLOR)
	_now_label.clip_text = true
	_now_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_now_label.custom_minimum_size = Vector2(inner, 0)
	box.add_child(_now_label)
	_go = Button.new()
	_go.focus_mode = Control.FOCUS_NONE
	_go.custom_minimum_size = Vector2(inner, 40)
	_go.add_theme_font_size_override("font_size", 16)
	# 켜지면 노란 테두리 (결정을 모두 마쳤다), 꺼져 있으면 흐린 판
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		var bs2 := StyleBoxFlat.new()
		bs2.set_corner_radius_all(6)
		bs2.set_border_width_all(1 if state == "disabled" else 2)
		bs2.border_color = Color(DIM_COLOR, 0.25) if state == "disabled" else HEAD_COLOR
		bs2.bg_color = {"normal": Color(HEAD_COLOR, 0.1), "hover": Color(HEAD_COLOR, 0.2), "pressed": Color(HEAD_COLOR, 0.3), "disabled": Color(1, 1, 1, 0.03)}[state]
		_go.add_theme_stylebox_override(state, bs2)
	_go.add_theme_color_override("font_color", HEAD_COLOR)
	_go.add_theme_color_override("font_hover_color", Color.WHITE)
	_go.add_theme_color_override("font_disabled_color", Color(DIM_COLOR, 0.7))
	_go.pressed.connect(skip)
	box.add_child(_go)


## 칸 제목 (작고 흐린 글 + 가는 줄)
func _section(text: String) -> Label:
	var l := _label(text, 13, DIM_COLOR)
	l.add_theme_font_override("font", _bold)
	return l


func _lines_spacer(box: VBoxContainer) -> void:
	var g := Control.new()
	g.custom_minimum_size = Vector2(0, 4)
	box.add_child(g)


## 결정 점 하나: done = 초록 꽉 찬 점, now = 노란 테두리 + 반쯤 찬 점, todo = 흐린 테두리
func _draw_dot(d: Control) -> void:
	var c := d.size * 0.5
	var r := 6.0
	match str(d.get_meta("state", "todo")):
		"done":
			d.draw_circle(c, r, DONE_COLOR)
		"now":
			d.draw_circle(c, r + 1.5, Color(HEAD_COLOR, 0.25))
			d.draw_arc(c, r, 0.0, TAU, 24, HEAD_COLOR, 2.0, true)
			d.draw_circle(c, r * 0.5, HEAD_COLOR)
		_:
			d.draw_arc(c, r - 0.5, 0.0, TAU, 24, Color(DIM_COLOR, 0.55), 1.5, true)


## 무전 메시지를 다시 만든다: [시각 | 사실] 한 줄씩. 마지막에 받은 묶음만 밝게
func _fill_msgs(facts: PackedStringArray) -> void:
	for c in _msgs.get_children():
		c.queue_free()
	var inner := num("prep_w", 420) - 28.0
	if facts.is_empty():
		_msgs.add_child(_label(t("prep_lines_none"), 14, DIM_COLOR))
		return
	var newest := _fact_at[facts.size() - 1]
	var old_a := num("prep_old_alpha", 0.5)
	for i in facts.size():
		var fresh := _fact_at[i] == newest
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		hb.modulate.a = 1.0 if fresh else old_a
		# 같은 때 받은 무전은 시각을 첫 줄에만 (메신저처럼)
		var same := i > 0 and _fact_at[i - 1] == _fact_at[i]
		var at := _label("" if same else _clock_at(_fact_at[i]), 13, DIM_COLOR if not fresh else HEAD_COLOR)
		at.custom_minimum_size = Vector2(42, 0)
		at.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		if not same and i > 0:
			_lines_spacer(_msgs)
		hb.add_child(at)
		var tx := _label(facts[i], 14, TEXT_COLOR)
		tx.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tx.custom_minimum_size = Vector2(inner - 50.0, 0)
		hb.add_child(tx)
		_msgs.add_child(hb)


## 시나리오 시각(신고 시각 HH:MM) + 흐른 현장 초 → 'HH:MM'. 시나리오에 시각이 없으면 '+m:ss'
func _clock_at(sec: int) -> String:
	var base := str(sim.scenario.get("clock", ""))
	if not base.contains(":"):
		return "+%d:%02d" % [sec / 60, sec % 60]
	var m := int(base.get_slice(":", 0)) * 60 + int(base.get_slice(":", 1)) + sec / 60
	return "%02d:%02d" % [(m / 60) % 24, m % 60]


func _build_feedback() -> void:
	_feedback_box = PanelContainer.new()
	var fb := StyleBoxFlat.new()
	fb.bg_color = Color(0.04, 0.05, 0.08, 0.9)
	fb.set_corner_radius_all(6)
	fb.set_content_margin_all(10)
	fb.content_margin_left = 18
	fb.content_margin_right = 18
	_feedback_box.add_theme_stylebox_override("panel", fb)
	_feedback_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_feedback_box.visible = false
	_feedback = Label.new()
	_feedback.add_theme_font_size_override("font_size", 20)
	_feedback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_feedback.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_feedback_box.add_child(_feedback)
	add_child(_feedback_box)


func _label(text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l


func _process(delta: float) -> void:
	if sim == null:
		return
	# 고른 직후 한 줄은 도착한 뒤에도 마저 보인다
	if _feedback_left > 0.0:
		_feedback_left -= delta
		_feedback_box.modulate.a = clampf(_feedback_left, 0.0, 1.0)
		_feedback_box.position = Vector2((size.x - _feedback_box.size.x) * 0.5, 150.0)
		if _feedback_left <= 0.0:
			_feedback_box.visible = false
	if not active:
		_scene.visible = false
		_prep.visible = false
		visible = _feedback_left > 0.0
		return
	advance(delta)
	if not active:
		return
	_refresh()
	_reveal.step(delta)
	_place()


## 장면은 화면 오른쪽에, 준비판은 왼쪽에. 화면이 작으면 장면을 줄여서 넣는다
func _place() -> void:
	var sw := num("scene_w", 900)
	var sh := num("scene_h", 660)
	var k := minf(1.0, minf(size.x * 0.5 / sw, size.y / (sh + 40.0)))
	_scene.scale = Vector2(k, k)
	var y := maxf(20.0, (size.y - sh * k) * 0.46)
	if top_inset.is_valid():
		y = maxf(y, float(top_inset.call()) - num("text_y", 78) * k * 0.5)
	_scene.position = Vector2(size.x - sw * k - num("scene_right_px", 0), minf(y, maxf(20.0, size.y - sh * k - 60.0)))
	_prep.reset_size()
	var prep_y := num("prep_top_px", 76)
	if prep_inset.is_valid():
		prep_y = maxf(prep_y, float(prep_inset.call()))
	_prep.position = Vector2(12.0, prep_y)


## 장면·준비판 내용을 지금 상태로 맞춘다
func _refresh() -> void:
	if _scene == null:
		return
	var s := current()
	var closing := closing_shown()
	_scene.visible = active and (not s.is_empty() or closing)
	_prep.visible = active
	var at := index if not s.is_empty() else (CLOSING if closing else -1)
	if at != _shown:
		_shown = at
		if not s.is_empty():
			_fill(s)
		elif closing:
			_fill(_closing_step())
	if closing:
		# 남은 시간은 계속 줄어든다
		_text.text = _closing_text()
	# 준비판: 시각·받은 무전·결정 목록
	var total := int(sim.dispatch_s)
	var now := roundi(sim.dispatch_s * frac())
	var fmt := {"now": "%02d:%02d" % [now / 60, now % 60], "eta": "%02d:%02d" % [total / 60, total % 60]}
	_head_clock.text = t("prep_head_clock").format(fmt)
	_clock.text = (t("prep_clock_wait") if not done() else t("prep_clock_arrived")).format(fmt) if frac() >= 1.0 else t("prep_clock").format(fmt)
	_bar.value = frac()
	# 지금 지령 장면에 떠 있는 줄은 준비판에 겹쳐 쓰지 않는다 (2026-12-08 글자 줄이기 — 같은 글이 두 곳에)
	var got := received_lines()
	if not s.is_empty() and str(s.kind) == "brief":
		got = got.slice(0, got.size() - (s.get("lines", []) as Array).size())
	var facts := _facts(_joined(got)).split("\n", false) if not got.is_empty() else PackedStringArray()
	while _fact_at.size() < facts.size():
		_fact_at.append(now)
	if facts.size() != _msg_count:
		_msg_count = facts.size()
		_fill_msgs(facts)
	var answered := 0
	for i in steps.size():
		var st := steps[i]
		var dot := _step_dots[i]
		var state := "todo"
		if bool(st.answered):
			answered += 1
			state = "done"
			dot.tooltip_text = "✓ %s — %s" % [st.name, summary(st)]
		elif i == index:
			state = "now"
			dot.tooltip_text = "▶ %s" % st.name
		else:
			dot.tooltip_text = "· %s" % st.name
		if str(dot.get_meta("state")) != state:
			dot.set_meta("state", state)
			dot.queue_redraw()
	_steps_head.text = t("prep_steps").format({"done": answered, "all": steps.size()})
	_now_label.text = t("prep_all_done") if done() else t("prep_now").format({"name": steps[index].name})
	_now_label.add_theme_color_override("font_color", DONE_COLOR if done() else HEAD_COLOR)
	_go.disabled = not done() or skipping
	_go.text = t("prep_skipping") if skipping else (t("prep_go") if done() else t("prep_left").format({"n": steps.size() - answered}))


## 장면 하나를 채운다
func _fill(s: Dictionary) -> void:
	var tex := CardUi._texture(str(s.portrait))
	_portrait.texture = tex
	_portrait.visible = tex != null
	_badge.visible = tex == null
	_tag.text = str(s.tag)
	_who.text = str(s.who)
	_head.text = str(s.title)
	_text.text = TextLines.split(CardUi.spoken(str(s.text)) if str(s.kind) == "card" else str(s.text))
	if str(s.kind) == "brief":
		_text.text = _facts(_text.text)
	var closing := str(s.kind) == "done"
	# 말하듯 한 문장씩 (남은 시간이 줄어드는 마지막 장면은 바로)
	_reveal.start(_text)
	if closing:
		_reveal.finish()
	_count.text = "" if closing else "%d / %d" % [index + 1, steps.size()]
	_ornament.queue_redraw()
	for b in _buttons:
		_grid.remove_child(b)
		b.queue_free()
	_buttons.clear()
	var opts: Array = s.options
	var two := str(s.mode) == "multi" and opts.size() > 3
	_grid.columns = 2 if two else 1
	var bw := (num("text_w", 500) - 8.0) * 0.5 if two else num("button_w", 470)
	for i in opts.size():
		var b := CardUi.pill(bw)
		b.toggle_mode = str(s.mode) != "pick"
		b.tooltip_text = "숫자키 %d%s" % [i + 1, " — " + str(opts[i].note) if str(s.mode) == "multi" and str(opts[i].get("note", "")) != "" else ""]
		# 꺼진 단추(정한 개수를 다 채움)는 흐리게
		b.add_theme_stylebox_override("disabled", b.get_theme_stylebox("normal"))
		b.add_theme_color_override("font_disabled_color", Color(0.55, 0.6, 0.66, 0.6))
		if closing:
			# 건너뛰기 단추는 눈에 띄게
			b.add_theme_color_override("font_color", HEAD_COLOR)
		b.pressed.connect(choose.bind(i))
		_grid.add_child(b)
		_buttons.append(b)
	_fill_options(s)


## 보기 단추의 글·눌림·꺼짐, 고른 보기의 설명, 확인 단추
func _fill_options(s: Dictionary) -> void:
	var opts: Array = s.options
	var picked: Array = s.picked
	var mode := str(s.mode)
	var full := mode == "multi" and picked.size() >= int(s.get("cap", 99))
	for i in _buttons.size():
		var b := _buttons[i]
		var on := i in picked
		b.text = ("✓ " if on and mode != "pick" else "") + str(opts[i].text)
		if mode != "pick":
			b.set_pressed_no_signal(on)
			b.disabled = full and not on
	# 고른 보기의 설명 (차량 배치: 그 자리의 장단점)
	var note := ""
	if mode == "select" and not picked.is_empty():
		note = str(opts[picked[0]].get("note", ""))
	_desc.text = TextLines.split(note)
	_desc.visible = note != ""
	_confirm.visible = mode != "pick"
	_confirm.disabled = mode == "select" and picked.is_empty()
	_confirm.text = str(s.get("confirm", "")).format({"n": picked.size(), "cap": int(s.get("cap", 0))}) + " (Enter)"


## 훈련 방식: 카드에 답한 직후 등급과 근거를 한 줄로 (무전 장면과 같다). 실전에서는 부르지 않는다
func _show_feedback(s: Dictionary) -> void:
	if _feedback == null or (s.picked as Array).is_empty():
		return
	_feedback.text = TextLines.split(feedback_text(s))
	_feedback.add_theme_color_override("font_color", CardUi.GRADE_COLORS.get(str(s.options[s.picked[0]].get("grade", "")), Color.WHITE))
	_feedback_box.modulate.a = 1.0
	_feedback_box.visible = true
	_feedback_box.reset_size()
	_feedback_left = num("feedback_s", 4.0)


## 등급 — 근거 조항 (예: "최선 — SOP 200-2.2")
func feedback_text(s: Dictionary) -> String:
	var grade := str(s.options[s.picked[0]].get("grade", ""))
	var refs: Array = (s.get("spec", {}) as Dictionary).get("sop_ref", [])
	return grade if refs.is_empty() else "%s — %s" % [grade, ", ".join(PackedStringArray(refs))]


## 장면을 누르면 나오던 글이 바로 다 보인다 (단추를 누른 것이면 그 단추도 그대로 눌린다)
func _input(event: InputEvent) -> void:
	if not active or _scene == null or not _scene.visible or _reveal.done():
		return
	if event is InputEventMouseButton and event.pressed and _scene.get_global_rect().has_point(event.position):
		_reveal.finish()


func _unhandled_key_input(event: InputEvent) -> void:
	if not active or not event is InputEventKey or not event.pressed or event.echo:
		return
	var k: int = event.keycode
	if k >= KEY_1 and k <= KEY_9:
		# 출동 중에는 숫자키를 장면의 보기에만 쓴다 (팀 선택으로 넘기지 않는다)
		get_viewport().set_input_as_handled()
		choose(k - KEY_1)
	elif k in [KEY_ENTER, KEY_KP_ENTER]:
		get_viewport().set_input_as_handled()
		enter()
