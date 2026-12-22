class_name CardUi
extends Control
## 무전 장면 (2026-11-14 사용자 결정, 프로스트펑크의 사건 창 방식 — 사용자 예시 그림. 예전: 화면 위쪽의 질문 카드, P7).
## 대원·상황실이 지휘관에게 판단을 물어 오면 화면 가운데에 띄운다:
##   먹물이 번진 어두운 바탕(테두리 상자 없음) · 왼쪽에 말하는 사람 큰 그림 · 작은 글씨로 누구·어디 · 큰 제목 · 무전 내용 · 둥근 선택 단추
##   훈련 방식: 장면이 떠 있는 동안 현장 시간이 멈춘다(World가 scene_changed를 받아 멈춤). 지휘권을 선언하기 전에는 멈추지 않는다 (2026-12-17). 고르면 등급과 근거를 한 줄로 알려 준다
##   실전·악조건: 멈추지 않는다 — 답할 때까지 장면이 남고 그 조는 기다린다 (제한 시간·막대 없음, 2026-11-14 사용자 결정). 등급은 끝난 뒤 평가 화면에서만 본다
##   뒤에서 기다리는 무전은 '+N 대기'. 답은 order_issued로 CommandOrder "card_answer"를 내보낸다 (기록·다시 하기)
## 누가 말하는지: 묻는 조의 조장(이름·계급) + 출동대 종류별 그림(data/art.json portraits). 조가 아니면 카드의 asker 글자
## 조장의 판단 장면 (카드 scene: judgment, 2026-11-14 사용자 결정 — 프로스트펑크의 독백 방식, 사용자 예시 그림):
##   대원이 스스로 판단할 일은 무전이 아니라 그 조장의 속말로 보여 준다. 왼쪽에 얼굴 반쪽 그림(portraits_half), 세로 줄,
##   오른쪽에 작은따옴표(‘ ’)로 감싼 주황빛 속말과 선택 단추 (2026-12-08 사용자: 기울인 글씨는 어색하다 — 한국어에서 속으로 한 말은 작은따옴표). 꼬리표가 '무전' 대신 '조장의 판단'이고 색이 다르다 (누구로서 고르는지 헷갈리지 않게)

signal order_issued(order: CommandOrder)
## 장면이 뜨거나 닫힘 (World가 훈련 방식에서 시간을 멈추고 푼다)
signal scene_changed(open: bool)
## 현장 보기: 무전한 조로 화면을 옮겨 달라 (World)
signal peek_requested(crew_id: int)
## 무전한 분대를 보여 달라 (2026-12-22 사용자 결정 ②): 장면의 카드가 바뀔 때 그 조 id, 장면이 닫히면 -1. World 가 화면을 옮긴다
signal focus_changed(crew_id: int)

## 장면 크기 (먹물 바탕) — 화면 설정값
const SCENE := Vector2(1180, 640)
const PORTRAIT := 400.0
const TEXT_W := 560.0
const BUTTON_W := 470.0
const BLOT_PATH := "res://art/ui/ink_blot.png"
const URGENCY_COLORS := {"긴급": Color("f87171"), "중요": Color("fcd34d"), "일반": Color("e2e8f0")}
## 고른 직후 알려 주는 한 줄의 색 (훈련 방식)
## 보고 창을 쓰는 동안에도 바로 뜨는 긴급도 (2026-12-17)
const URGENT := "긴급"
const GRADE_COLORS := {"최선": Color("4ade80"), "허용": Color("facc15"), "오답": Color("fb923c"), "치명": Color("f87171")}
## 고른 직후 한 줄이 떠 있는 실제 시간 (초) — 화면 설정값
const FEEDBACK_S := 4.0
const LINE_COLOR := Color(0.78, 0.9, 0.95, 0.85)
## 꼬리표 색: 지휘관에게 오는 무전 / 조장의 판단
const RADIO_TAG := Color("7dd3fc")
const JUDGMENT_TAG := Color("fdba74")
## 속말 글자 색 (꼬리표보다 밝은 주황)
const MONOLOGUE_COLOR := Color("fed7aa")
const SPOKEN_COLOR := Color(0.86, 0.88, 0.9)
## 현장 보기 중 장면의 불투명도 — 화면 설정값
const PEEK_ALPHA := 0.05

var sim: SimWorld
## 장면이 뜨면 시간이 멈추는 방식인가 (World가 준다: 훈련 = true). 없으면 멈추지 않는 것으로 본다
var pauses := Callable()
## 고른 직후 등급·근거를 알려 주는 방식인가 (훈련) — World가 넣는다. 없으면 pauses 를 따른다 (2026-11-15: 실전도 멈추지만 등급은 알려 주지 않는다)
var teaches := Callable()
## 긴급이 아닌 무전을 미루는가 (World가 준다: 보고 창을 쓰는 동안 — 2026-12-17 사용자 결정). 없으면 미루지 않는다
var defers := Callable()
var _shade: ColorRect
var _panel: Control
var _glow: TextureRect
var _portrait: TextureRect
var _badge: Label
var _who: Label
var _tag: Label
var _vline: ColorRect
var _box: VBoxContainer
## 말하는 것처럼 한 문장씩 (2026-12-08)
var _reveal := SpeechReveal.new()
var _ornament: Control
var _head: Label
var _text: Label
var _buttons: Array[Button] = []
var _more: Label
var _feedback: Label
var _feedback_box: PanelContainer
var _feedback_left := 0.0
var _shown_uid := -1
## 방금 답한 카드 — 시간이 멈춰 있으면 시뮬레이션이 답을 처리할 때까지 대기열에 남아 있으므로, 그동안은 닫힌 것으로 본다
var _answered_uid := -1
var _open := false
var _accent := Color.WHITE
## 동시 진입 허가 (P4-5): 진입 허가를 묻는 출동대가 둘 이상이면 진입 카드 아래에
var _all: Button
## 누가 무전했는지 (2026-11-27 사용자 결정): 분대 색 원 + 큰 분대 이름 (아래 팀 초상·지도 표시와 같은 색)
var _squad_row: HBoxContainer
var _squad_dot: Control
var _squad_name: Label
var _squad_color := Color.WHITE
var _squad_short := ""
## 현장 보기 (Space 누르고 있기 / 단추 누르고 있기): 장면이 투명해지고 화면이 그 조로 간다. 떼면 장면이 돌아온다
var _peek_btn: Button
var peeking := false
var _focus_crew := -1
## 무전한 분대(차에 탔으면 그 차)의 화면 좌표를 돌려주는 함수 (World 가 넣는다, 못 구하면 Vector2.INF) — 스포트라이트 자리
var focus_point := Callable()
var _spot_mat: ShaderMaterial
var _blot: TextureRect
## 왼쪽으로 비켜 서기 (2026-12-22 사용자 결정 ③): 분대가 무전하면 장면이 가운데에서 뜨고, dock_delay_s 뒤 dock_s 동안
## 왼쪽 끝으로 미끄러지며 큰 초상을 접는다 (질문·단추는 원래 크기). 무전한 분대는 화면 가운데에 온다. 값은 World 가 view_params 에서 넣는다
var dock_delay_s := 0.4
var dock_s := 0.6
var dock_margin_px := 16.0
## 0 = 가운데 (초상까지 다), 1 = 왼쪽에 비켜 섬 (질문 칸만)
var _dock := 0.0
var _dock_on := false
var _dock_wait := 0.0
static var _textures: Dictionary = {}


func setup(p_sim: SimWorld) -> void:
	sim = p_sim
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 뒤 화면을 어둡게 (장면이 떠 있는 동안. 시간이 멈추는 방식에서는 뒤 화면 조작도 막는다)
	_shade = ColorRect.new()
	_shade.color = Color(0.02, 0.03, 0.05, 0.5)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_shade.visible = false
	_spot_mat = ShaderMaterial.new()
	_spot_mat.shader = load("res://shaders/radio_spotlight.gdshader")
	_shade.material = _spot_mat
	add_child(_shade)
	_panel = Control.new()
	_panel.custom_minimum_size = SCENE
	_panel.size = SCENE
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel)
	var blot := TextureRect.new()
	_blot = blot
	blot.texture = _texture(BLOT_PATH)
	blot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	blot.stretch_mode = TextureRect.STRETCH_SCALE
	blot.size = SCENE
	blot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(blot)
	# 말하는 사람 뒤의 따뜻한 빛 (손전등·불빛)
	_glow = TextureRect.new()
	var grad := Gradient.new()
	grad.set_color(0, Color(1.0, 0.62, 0.25, 0.42))
	grad.set_color(1, Color(1.0, 0.5, 0.15, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 128
	gt.height = 128
	_glow.texture = gt
	_glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_glow.position = Vector2(110, 90)
	_glow.size = Vector2(PORTRAIT + 60, PORTRAIT + 60)
	_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_glow)
	# 왼쪽: 말하는 사람 (큰 그림)
	_portrait = TextureRect.new()
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait.position = Vector2(140, 96)
	_portrait.size = Vector2(PORTRAIT, PORTRAIT)
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_portrait)
	_badge = Label.new()
	_badge.text = "무전"
	_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_badge.position = _portrait.position
	_badge.size = _portrait.size
	_badge.add_theme_font_size_override("font_size", 44)
	_badge.add_theme_color_override("font_color", Color(0.75, 0.82, 0.9, 0.6))
	_panel.add_child(_badge)
	# 판단 장면에서 얼굴 반쪽과 글 사이의 세로 줄
	_vline = ColorRect.new()
	_vline.color = Color(0.85, 0.9, 0.95, 0.55)
	_vline.position = Vector2(452, 44)
	_vline.size = Vector2(2, 552)
	_vline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vline.visible = false
	_panel.add_child(_vline)
	# 오른쪽: 꼬리표 → 꾸밈 줄 → 누구·어디(작게) → 제목(크게) → 무전 내용 → 선택 단추
	var box := VBoxContainer.new()
	box.position = Vector2(530, 96)
	box.custom_minimum_size = Vector2(TEXT_W, 0)
	box.add_theme_constant_override("separation", 8)
	_panel.add_child(box)
	_box = box
	_tag = Label.new()
	_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tag.add_theme_font_size_override("font_size", 14)
	box.add_child(_tag)
	_ornament = Control.new()
	_ornament.custom_minimum_size = Vector2(TEXT_W, 14)
	_ornament.draw.connect(_draw_ornament)
	box.add_child(_ornament)
	_squad_row = HBoxContainer.new()
	_squad_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_squad_row.add_theme_constant_override("separation", 10)
	_squad_dot = Control.new()
	_squad_dot.custom_minimum_size = Vector2(40, 40)
	_squad_dot.draw.connect(_draw_squad_dot)
	_squad_row.add_child(_squad_dot)
	_squad_name = Label.new()
	_squad_name.add_theme_font_size_override("font_size", 26)
	_squad_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_squad_row.add_child(_squad_name)
	box.add_child(_squad_row)
	_who = Label.new()
	_who.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_who.add_theme_font_size_override("font_size", 15)
	_who.add_theme_color_override("font_color", Color(0.78, 0.82, 0.88))
	box.add_child(_who)
	_head = Label.new()
	_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_head.add_theme_font_size_override("font_size", 28)
	box.add_child(_head)
	_text = Label.new()
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(TEXT_W, 0)
	# 제목·선택지와 같이 가운데 맞춤 (2026-12-07 — 문장마다 줄을 바꾸니 왼쪽 맞춤이면 들쭉날쭉했다)
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text.add_theme_font_size_override("font_size", 18)
	_text.add_theme_color_override("font_color", SPOKEN_COLOR)
	_text.add_theme_constant_override("line_spacing", 5)
	box.add_child(_text)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 10)
	box.add_child(gap)
	for i in 4:
		var b := pill()
		b.pressed.connect(choose.bind(i))
		box.add_child(b)
		_buttons.append(b)
	_all = pill()
	_all.add_theme_color_override("font_color", Color("fde68a"))
	_all.pressed.connect(approve_all)
	_all.visible = false
	box.add_child(_all)
	_more = Label.new()
	_more.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_more.add_theme_color_override("font_color", Color("94a3b8"))
	box.add_child(_more)
	_peek_btn = pill(260)
	_peek_btn.text = "현장 보기 (Space 누르고 있기)"
	_peek_btn.add_theme_font_size_override("font_size", 14)
	_peek_btn.custom_minimum_size = Vector2(260, 34)
	_peek_btn.add_theme_color_override("font_color", Color(0.75, 0.82, 0.9))
	_peek_btn.button_down.connect(func() -> void: set_peek(true))
	_peek_btn.button_up.connect(func() -> void: set_peek(false))
	box.add_child(_peek_btn)
	_panel.visible = false
	# 고른 직후 한 줄 (훈련 방식): 화면 위쪽 가운데에 잠깐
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


## 둥근 선택 단추 (가운데 정렬, 얇은 밝은 테두리). 출동 중 장면(DispatchUi)도 같은 단추를 쓴다
static func pill(width := BUTTON_W) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.custom_minimum_size = Vector2(width, 46)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", 17)
	b.add_theme_color_override("font_color", Color(0.92, 0.95, 0.97))
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	for state: String in ["normal", "hover", "pressed"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = {"normal": Color(0.07, 0.1, 0.13, 0.82), "hover": Color(0.13, 0.22, 0.27, 0.95), "pressed": Color(0.2, 0.33, 0.4, 1.0)}[state]
		sb.set_corner_radius_all(22)
		sb.set_border_width_all(2 if state != "normal" else 1)
		sb.border_color = LINE_COLOR if state != "normal" else Color(LINE_COLOR, 0.5)
		sb.content_margin_left = 22
		sb.content_margin_right = 22
		sb.content_margin_top = 9
		sb.content_margin_bottom = 9
		b.add_theme_stylebox_override(state, sb)
	return b


## 제목 위의 꾸밈 줄: 가운데 마름모와 양쪽으로 가늘어지는 선
func _draw_ornament() -> void:
	draw_ornament(_ornament, _accent)


## 꾸밈 줄을 그 칸에 그린다 (출동 중 장면도 같은 줄을 쓴다)
static func draw_ornament(ci: Control, accent: Color) -> void:
	var w := ci.size.x
	var y := 7.0
	var c := Color(accent, 0.9)
	var mid := w * 0.5
	ci.draw_colored_polygon(PackedVector2Array([Vector2(mid, y - 5), Vector2(mid + 5, y), Vector2(mid, y + 5), Vector2(mid - 5, y)]), c)
	for side: float in [-1.0, 1.0]:
		ci.draw_line(Vector2(mid + side * 12, y), Vector2(mid + side * 70, y), c, 1.5)
		ci.draw_line(Vector2(mid + side * 70, y), Vector2(mid + side * 130, y), Color(c, 0.25), 1.0)
		ci.draw_circle(Vector2(mid + side * 76, y), 2.0, c)


## 이 방식에서는 장면이 뜨면 시간이 멈추는가 (훈련)
func pausing() -> bool:
	return pauses.is_valid() and bool(pauses.call())


## 지금 보여 줄 무전 (방금 답해 아직 처리되지 않은 것은 뺀다)
func current() -> CardSystem.Card:
	var c := sim.cards.active()
	if c == null:
		_answered_uid = -1
		return null
	if c.urgency != URGENT and defers.is_valid() and bool(defers.call()):
		return null
	return null if c.uid == _answered_uid else c


## 장면이 떠 있는가 (화면 점검·World)
func scene_open() -> bool:
	return _open


func _process(delta: float) -> void:
	if sim == null:
		return
	if _feedback_left > 0.0:
		_feedback_left -= delta
		_feedback_box.modulate.a = clampf(_feedback_left, 0.0, 1.0)
		_feedback_box.position = Vector2((size.x - _feedback_box.size.x) * 0.5, 150.0)
		if _feedback_left <= 0.0:
			_feedback_box.visible = false
	var c := current()
	var open := c != null and not sim.ended()
	if open != _open:
		_open = open
		scene_changed.emit(open)
	if not open and peeking:
		peeking = false
	_panel.visible = open
	_panel.modulate.a = PEEK_ALPHA if peeking else 1.0
	_shade.visible = open and not peeking
	_shade.mouse_filter = Control.MOUSE_FILTER_STOP if pausing() else Control.MOUSE_FILTER_IGNORE
	# 무전한 분대 둘레만 밝게 — 그 둘레가 잘 보이게 뒤 화면은 조금 더 어둡게 (2026-12-22)
	var spot: Vector2 = focus_point.call(_focus_crew) if _focus_crew >= 0 and focus_point.is_valid() else Vector2.INF
	var lit := spot.is_finite() and Rect2(Vector2.ZERO, size).has_point(spot)
	_shade.color.a = (0.62 if lit else 0.5) if pausing() else (0.4 if lit else 0.22)
	_spot_mat.set_shader_parameter("on", 1.0 if lit else 0.0)
	if lit:
		_spot_mat.set_shader_parameter("hole_uv", spot / size)
		_spot_mat.set_shader_parameter("rect_px", size)
		_spot_mat.set_shader_parameter("hole_px", 95.0)
	if not open:
		_shown_uid = -1
		_set_focus(-1)
		_dock = 0.0
		_dock_on = false
		_dock_wait = 0.0
		return
	if c.uid != _shown_uid:
		_shown_uid = c.uid
		_fill(c)
		var fc := sim.units.get_crew(c.crew_id)
		# 분대가 없는 카드(관계인·상황실 등)는 화면을 그대로 둔다 — 앞 카드의 분대를 보여 주던 중이면 그대로
		if fc != null:
			_set_focus(fc.id)
	if not peeking:
		_reveal.step(delta)
	# 화면 정가운데에 (2026-11-14 사용자 결정 — 예전에는 오른쪽 무전 기록 패널을 뺀 지도 영역 가운데라 왼쪽으로 쏠려 보였다).
	# 장면은 다른 화면 요소 위에 그린다. 화면이 작으면 줄여서 넣는다
	var k := minf(1.0, minf(size.x / (SCENE.x + 40.0), size.y / (SCENE.y + 40.0)))
	_panel.scale = Vector2(k, k)
	_step_dock(delta)
	_place_panel(k)
	var waiting := sim.cards.queue.size() - 1
	var entries := sim.command.waiting_squads().size()
	_all.visible = c.id == CommandOrder.ENTRY_CARD and entries >= 2
	if _all.visible:
		_all.text = "5. 기다리는 %d개 출동대 모두 진입 허가" % entries
	_more.text = "+%d 대기" % waiting if waiting > 0 else ""
	_more.visible = waiting > 0


## 말하는 사람: {name: 이름 줄, where: 층·공기, portrait: 그림 경로(없으면 "")}
static func speaker(p_sim: SimWorld, c: CardSystem.Card) -> Dictionary:
	var portraits: Dictionary = SpriteArt.config().get("portraits", {})
	var crew := p_sim.units.get_crew(c.crew_id)
	if crew == null:
		var asker := str(c.spec.get("asker", "무전"))
		return {"name": asker, "where": "", "portrait": str(portraits.get(asker, ""))}
	var squad := p_sim.units.squad_of_crew(crew.id)
	# 말하는 사람 = 팀장(없으면 선두), 공기는 조원 중 가장 낮은 값
	var ff: Firefighter = crew.speaker()
	var air := 1.0
	for m in crew.list:
		air = minf(air, m.air_ratio())
	var halves: Dictionary = SpriteArt.config().get("portraits_half", {})
	var kind := squad.type if squad else ""
	return {
		"name": "%s · %s %s" % [p_sim.units.crew_name(crew), ff.rank, ff.name],
		"where": "%s · 공기 %s" % [p_sim.building.floor_name(ff.level), Firefighter.bar_text(air)],
		"portrait": str(portraits.get(kind, portraits.get("default", ""))),
		"half": str(halves.get(kind, halves.get("default", ""))),
	}


func _fill(c: CardSystem.Card) -> void:
	_accent = URGENCY_COLORS.get(c.urgency, Color.WHITE)
	var sp := speaker(sim, c)
	var judgment := c.judgment() and str(sp.get("half", "")) != ""
	var crew := sim.units.get_crew(c.crew_id)
	# 분대가 말하면 비켜 선다 (이미 비켜 서 있으면 기다리지 않고 그대로)
	var dock := crew != null and not (crew.leader.aboard and _crew_away(crew))
	if dock and not _dock_on:
		_dock_wait = dock_delay_s if _dock < 0.01 else 0.0
	_dock_on = dock
	_squad_row.visible = crew != null
	_peek_btn.visible = crew != null and not crew.leader.aboard
	if crew != null:
		_squad_color = sim.units.squads[crew.squad_id].color
		_squad_short = TeamStrip.short_label(sim, crew)
		_squad_name.text = sim.units.crew_name(crew)
		_squad_name.add_theme_color_override("font_color", _squad_color.lightened(0.45))
		_squad_dot.queue_redraw()
		# 이름 줄에서 분대 이름은 빼고 사람·층·공기만 (분대 이름은 위 배지가 크게 보여 준다)
		var person := ff_part(str(sp.name))
		_who.text = "%s%s" % [person, "  ·  " + str(sp.where) if str(sp.where) != "" else ""]
	else:
		_who.text = "%s%s" % [str(sp.name), "  ·  " + str(sp.where) if str(sp.where) != "" else ""]
	var tex := _texture(str(sp.half) if judgment else str(sp.portrait))
	_portrait.texture = tex
	_portrait.visible = tex != null
	# 초상 뒤 빛: 분대 색 (무전한 분대를 색으로도 잇는다)
	_glow.visible = crew != null and not judgment
	if _glow.visible:
		var g := (_glow.texture as GradientTexture2D).gradient
		g.set_color(0, Color(_squad_color.lightened(0.2), 0.5))
		g.set_color(1, Color(_squad_color, 0.0))
		_glow.position = Vector2(86, 79)  # 초상(86,118 · 460×382) 가운데에 맞춤
		_glow.size = Vector2(460, 460)
	_badge.visible = tex == null
	_vline.visible = judgment
	# 무전: 왼쪽에 말하는 사람 온 모습 / 판단: 왼쪽에 얼굴 반쪽 (오른쪽 변이 세로 줄에 맞닿는다)
	if judgment:
		_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		_portrait.position = Vector2(162, 44)
		_portrait.size = Vector2(290, 552)
		_box.position = Vector2(486, 92)
	else:
		_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_portrait.position = Vector2(86, 118)
		_portrait.size = Vector2(460, 382)
		_box.position = Vector2(548, 96)
	_tag.text = "조장의 판단" if judgment else "무전"
	_tag.add_theme_color_override("font_color", JUDGMENT_TAG if judgment else RADIO_TAG)
	_head.text = str(c.spec.get("title", ""))
	_head.add_theme_color_override("font_color", _accent)
	_ornament.queue_redraw()
	if judgment:
		_text.text = monologue_text(c.monologue if c.monologue != "" else spoken(c.text))
		_text.add_theme_color_override("font_color", MONOLOGUE_COLOR)
	else:
		_text.text = TextLines.split(spoken(c.text))
		_text.add_theme_color_override("font_color", SPOKEN_COLOR)
	_reveal.start(_text)
	for i in _buttons.size():
		var b := _buttons[i]
		b.visible = i < c.options.size()
		if b.visible:
			b.text = str(c.options[i].text)
			b.tooltip_text = "숫자키 %d" % (i + 1)


## 속말: 문장마다 줄을 나누고 전체를 작은따옴표로 감싼다 (한국어 문장 부호 — 마음속으로 한 말)
static func monologue_text(text: String) -> String:
	var t := TextLines.split(text.strip_edges())
	if t == "" or t.begins_with("‘"):
		return t
	return "‘%s’" % t


## 분대 배지: 아래 팀 초상과 같은 모양 (분대 색 원 + 짧은 이름 + 노란 무전 표시)
func _draw_squad_dot() -> void:
	var r := _squad_dot.size * 0.5
	var rad := minf(r.x, r.y)
	_squad_dot.draw_circle(r, rad, Color(0.06, 0.09, 0.14, 0.95))
	_squad_dot.draw_circle(r, rad - 3.0, _squad_color.darkened(0.15))
	_squad_dot.draw_arc(r, rad - 0.5, 0.0, TAU, 40, TeamStrip.RADIO_COLOR, 2.0)
	var font := get_theme_default_font()
	var fs := 11 if _squad_short.length() > 3 else 12
	var w := font.get_string_size(_squad_short, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	_squad_dot.draw_string(font, r + Vector2(-w * 0.5, 4.0), _squad_short, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)


func _set_focus(crew_id: int) -> void:
	if crew_id == _focus_crew:
		return
	_focus_crew = crew_id
	focus_changed.emit(crew_id)


## 무전한 분대를 세울 화면 자리: 장면(먹물) 오른쪽 기둥에서 떠 있는 창(오른쪽 위 분대 명령 칸 등 — blocked)을 피한 가장 긴 빈 곳 가운데
## (2026-12-22 사용자: 오른쪽 위 명령 칸에 대원이 가려진다). 오른쪽이 좁으면(작은 화면) 화면 오른쪽 위 1/4
var blocked := Callable()


func focus_spot() -> Vector2:
	var k := _panel.scale.x
	var cx: float
	if _dock_on:
		# 비켜 선 뒤: 화면 가운데 (장면 오른쪽 끝이 가운데에 가까우면 그 오른쪽 빈 곳 가운데)
		var docked_right := dock_margin_px + (TEXT_W + DOCK_PAD * 2.0) * k
		cx = maxf(size.x * 0.5, docked_right + 110.0)
		if cx > size.x - 110.0:
			cx = (docked_right + size.x) * 0.5
	else:
		var right := _panel.position.x + SCENE.x * k
		var free := size.x - right
		if free < 180.0:
			return Vector2(size.x * 0.75, size.y * 0.25)
		cx = right + free * 0.5
	# 기둥 위아래 여유: 위 시계 줄·아래 명령 막대
	var top := 70.0
	var bottom := size.y - 90.0
	var cuts: Array = []
	if blocked.is_valid():
		for r: Rect2 in blocked.call():
			# 기둥 가운데 ±80px 에 걸치는 창만
			if r.position.x < cx + 80.0 and r.end.x > cx - 80.0:
				cuts.append([r.position.y - 10.0, r.end.y + 10.0])
	cuts.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var best := [top, bottom]
	var best_len := -1.0
	var y := top
	for c: Array in cuts + [[bottom, bottom]]:
		var y1 := minf(float(c[0]), bottom)
		if y1 - y > best_len:
			best_len = y1 - y
			best = [y, y1]
		y = maxf(y, float(c[1]))
	return Vector2(cx, (float(best[0]) + float(best[1])) * 0.5)


## 비켜 선 장면의 질문 칸 둘레 먹물 여백 (장면 좌표 px)
const DOCK_PAD := 60.0


## 차에 탄 채 아직 현장에 오지 않은 조 (World 도 그때는 화면을 옮기지 않는다)
func _crew_away(crew: Crew) -> bool:
	var v := FloorLayer.vehicle_of_crew(sim, crew)
	return v == null or v.away


## 비켜 서기 진행: 기다린 뒤 dock_s 동안 0 ↔ 1
func _step_dock(delta: float) -> void:
	if _dock_on and _dock_wait > 0.0:
		_dock_wait -= delta
		return
	var step := delta / maxf(0.01, dock_s)
	_dock = clampf(_dock + (step if _dock_on else -step), 0.0, 1.0)


## 카메라가 분대로 옮겨 가기 전에 기다릴 시간 (장면이 가운데에서 먼저 읽히고, 비켜 서는 것과 같이 움직이게 — World)
func dock_wait() -> float:
	return maxf(0.0, _dock_wait) if _dock_on else 0.0


## 비켜 서기 정도 (0~1, 화면 점검·테스트)
func dock_amount() -> float:
	return _dock


## 장면 자리: 가운데(0) → 질문 칸이 왼쪽 끝에 붙은 자리(1). 큰 초상·빛·세로 줄은 흐려지고, 먹물은 질문 칸 둘레로 줄어든다
func _place_panel(k: float) -> void:
	var e := _dock * _dock * (3.0 - 2.0 * _dock)
	var center := Vector2((size.x - SCENE.x * k) * 0.5, maxf(20.0, (size.y - SCENE.y * k) * 0.46))
	var box_x := _box.position.x
	var left := box_x - DOCK_PAD
	var docked_x := dock_margin_px - left * k
	_panel.position = Vector2(lerpf(center.x, docked_x, e), center.y)
	_blot.position.x = lerpf(0.0, left, e)
	_blot.size.x = lerpf(SCENE.x, TEXT_W + DOCK_PAD * 2.0, e)
	var fade := 1.0 - clampf(e * 1.6, 0.0, 1.0)
	for n: CanvasItem in [_portrait, _glow, _badge, _vline]:
		n.modulate.a = fade


## 이름 줄 "진압1 · 소방위 최현수"에서 사람 부분만 ("소방위 최현수")
static func ff_part(name_line: String) -> String:
	var i := name_line.find(" · ")
	return name_line.substr(i + 3) if i >= 0 else name_line


## 현장 보기 켜기·끄기 (Space·단추를 누르고 있는 동안)
func set_peek(on: bool) -> void:
	var c := current()
	if on and (c == null or sim.units.get_crew(c.crew_id) == null):
		return
	if on == peeking:
		return
	peeking = on
	if on:
		peek_requested.emit(c.crew_id)


## 무전 내용에서 맨 앞의 "진압1 1조: " 같은 이름표를 뗀다 — 누가 말하는지는 그림과 이름 줄이 보여 준다
static func spoken(text: String) -> String:
	var i := text.find(": ")
	return text.substr(i + 2) if i > 0 and i <= 14 and not text.substr(0, i).contains(".") else text


static func _texture(path: String) -> Texture2D:
	if path == "":
		return null
	if not _textures.has(path):
		_textures[path] = load(path) as Texture2D if ResourceLoader.exists(path) else null
	return _textures[path]


## 동시 진입 허가 (5번 키)
func approve_all() -> void:
	if sim.command.waiting_squads().size() >= 2:
		var c := current()
		if c:
			_answered_uid = c.uid
		order_issued.emit(CommandOrder.make("entry_all"))


## 지금 무전에 답한다 (화면에 보인 순서 index)
func choose(index: int) -> void:
	var c := current()
	if c == null or index >= c.options.size():
		return
	if bool(teaches.call()) if teaches.is_valid() else pausing():
		_show_feedback(c, index)
	_answered_uid = c.uid
	order_issued.emit(CommandOrder.make("card_answer", [], index, Vector3i.ZERO, {"uid": c.uid}))


## 훈련 방식: 고른 직후 등급과 근거를 한 줄로 (2026-11-14 사용자 결정). 실전에서는 부르지 않는다
func _show_feedback(c: CardSystem.Card, index: int) -> void:
	_feedback.text = TextLines.split(feedback_text(c, index))
	_feedback.add_theme_color_override("font_color", GRADE_COLORS.get(str(c.options[index].get("grade", "")), Color.WHITE))
	_feedback_box.modulate.a = 1.0
	_feedback_box.visible = true
	_feedback_box.reset_size()
	_feedback_left = FEEDBACK_S


## 등급 — 근거 조항 (예: "최선 — SOP 102-4.1"). 진입 허가 요청은 그때 상황으로 본 까닭을 붙인다 (예: "오답 — 출동대 3개인데 RIT 미지정 (SSG 9)")
static func feedback_text(c: CardSystem.Card, index: int) -> String:
	var grade := str(c.options[index].get("grade", ""))
	var reason := str(c.ctx.get("reason", ""))
	if c.id == CommandOrder.ENTRY_CARD and reason != "":
		return "%s — %s" % [grade, reason]
	var refs: Array = c.spec.get("sop_ref", [])
	var ref := ", ".join(PackedStringArray(refs)) if not refs.is_empty() else ""
	return grade if ref == "" else "%s — %s" % [grade, ref]


## 장면을 누르면 나오던 글이 바로 다 보인다 (단추를 누른 것이면 그 단추도 그대로 눌린다)
func _input(event: InputEvent) -> void:
	if not _panel.visible or _reveal.done():
		return
	if event is InputEventMouseButton and event.pressed and _panel.get_global_rect().has_point(event.position):
		_reveal.finish()


func _unhandled_key_input(event: InputEvent) -> void:
	if not _panel.visible or not event is InputEventKey:
		return
	# Space: 누르고 있는 동안 현장 보기 (장면이 떠 있으면 일시정지 대신)
	if event.keycode == KEY_SPACE:
		get_viewport().set_input_as_handled()
		if not event.echo:
			set_peek(event.pressed)
		return
	if not event.pressed or event.echo:
		return
	# 방금 답해서 무전이 없는데 아직 화면이 안 바뀐 사이에는 숫자키를 팀 선택(1~9)에 넘긴다
	if current() == null:
		return
	var k: int = event.keycode
	if k >= KEY_1 and k <= KEY_4:
		get_viewport().set_input_as_handled()
		choose(k - KEY_1)
	elif k == KEY_5 and _all.visible:
		get_viewport().set_input_as_handled()
		approve_all()
