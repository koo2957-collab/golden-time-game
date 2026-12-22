class_name TeamStrip
extends Control
## 팀 초상 줄 (기획안 9-2, P10-1): 하단 콘솔 가운데에 현장의 조마다 헬멧 카드 + 공기 3칸 막대 + 질문 대기 "?".
## 누르면 선택 + 그 조로 화면 이동 (2026-12-22). 숫자키 1~9는 이 순서의 조를 고른다 (질문 카드가 떠 있으면 1~4는 카드 답).
## 전술상황판을 닫아도 공기와 질문 상태는 늘 보인다.

signal picked(crew_id: int)
signal jump(crew_id: int)

## 헬멧 카드 (2026-12-08 사용자 결정 B안): 위 분대 색 띠 + 가운데 헬멧(지도 대원 헬멧 색) + 이름 칸 + 공기 3칸 막대
const CARD_W := 52.0
const CARD_H := 56.0
const GAP := 8.0
## 카드 아래 번호·대기 글 자리
const FOOT_H := 14.0
const BAND_H := 7.0
const CARD_BG := Color("1a2332")
const CARD_EDGE := Color("2d3a4f")
const CHIP_BG := Color("0b1220")
const IDLE_COLOR := Color("7dd3fc")
## 무전 표시 색 (무전 카드의 분대 배지·지도 위 표시와 같은 색)
const RADIO_COLOR := Color("fde047")
## 대기1단계 대기 시간 글 색 (명령을 기다리는 후착대)
const STAGED_COLOR := Color("fbbf24")
const NOTICES_PATH := "res://data/ui/notices.json"

var sim: SimWorld
var selected: Array[int] = []
## 지금 떠 있는 무전을 보낸 조 (-1 = 없음)
var speaking := -1
var _refresh := 0.0
## 후착대 도착 깜빡임 현장 시간(초) — data/ui/notices.json arrival_flash_s
var arrival_flash_s := 6.0


func setup(p_sim: SimWorld) -> void:
	sim = p_sim
	mouse_filter = Control.MOUSE_FILTER_STOP
	tooltip_text = " "
	var f := FileAccess.open(NOTICES_PATH, FileAccess.READ)
	if f:
		var data: Variant = JSON.parse_string(f.get_as_text())
		if data is Dictionary:
			arrival_flash_s = float(((data as Dictionary).get("arrival_flash_s", {}) as Dictionary).get("value", arrival_flash_s))


## 막 도착한 후착대인가 (도착 깜빡임 — 도착 알림 칩 대신, 2026-11-30)
func just_arrived(crew_id: int) -> bool:
	var c := sim.units.get_crew(crew_id)
	var t := sim.command.resources.seconds_since_arrival(c.squad_id, sim.clock.tick)
	return t >= 0.0 and t < arrival_flash_s


## 대기1단계에서 투입 명령을 기다린 현장 시간(초). 대기 중이 아니면 -1
func staged_seconds(crew_id: int) -> float:
	var c := sim.units.get_crew(crew_id)
	if not sim.command.resources.is_staged(c.squad_id):
		return -1.0
	return maxf(0.0, sim.command.resources.seconds_since_arrival(c.squad_id, sim.clock.tick))


static func clock_text(secs: float) -> String:
	var s := floori(secs)
	return "%d:%02d" % [s / 60, s % 60]


## 줄에 보이는 조 (현장에 있는 조, 출동 순서)
func crews() -> Array[int]:
	var out: Array[int] = []
	for c in sim.units.crews:
		# 한 명 보내기로 나간 대원은 줄에 없다 (고르거나 명령하지 않는다)
		if not c.solo and not sim.command.resources.is_en_route(c.squad_id) and not c.leader.aboard:
			out.append(c.id)
	return out


func _process(delta: float) -> void:
	if sim == null:
		return
	var card := sim.cards.active()
	var now_speaking := card.crew_id if card != null else -1
	if now_speaking != speaking or speaking >= 0 or crews().any(just_arrived):
		speaking = now_speaking
		queue_redraw()
	_refresh -= delta
	if _refresh <= 0.0:
		_refresh = 0.25
		var n := crews().size()
		custom_minimum_size = Vector2(n * (CARD_W + GAP), CARD_H + FOOT_H)
		queue_redraw()


func _slot(i: int) -> Rect2:
	return Rect2(Vector2(i * (CARD_W + GAP), 0), Vector2(CARD_W, CARD_H))


func index_at(p: Vector2) -> int:
	var list := crews()
	for i in list.size():
		if _slot(i).grow(2).has_point(p):
			return i
	return -1


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var i := index_at(event.position)
		if i >= 0:
			var id: int = crews()[i]
			# 한 번 누르면 고르고 그 조로 화면 이동 (2026-12-22 사용자: 도착해 깜빡이는 카드를 누르면 그 분대로 카메라가 가고 선택도 되게 —
			# 전에는 한 번 = 고르기, 두 번 = 이동이라 깜빡이는 카드를 눌러도 화면이 그대로였다)
			picked.emit(id)
			if not event.double_click:
				jump.emit(id)
			accept_event()


func _get_tooltip(at_position: Vector2) -> String:
	var i := index_at(at_position)
	if i < 0:
		return ""
	var c := sim.units.get_crew(crews()[i])
	var wait := staged_seconds(c.id)
	var state := " · 질문 대기" if asking(c.id) else (" · 대기1단계 %s (명령하면 투입)" % clock_text(wait) if wait >= 0.0 		else (" · 임무 없음 (대기)" if idle(c.id) else ""))
	return "%s · 공기 %s%s (%d번 키)" % [sim.units.crew_name(c), Firefighter.bar_text(air(c.id)), state, i + 1]


## 조원 중 낮은 쪽 공기 비율
func air(crew_id: int) -> float:
	var c := sim.units.get_crew(crew_id)
	var low := 1.0
	for ff in c.members():
		low = minf(low, ff.air_ratio())
	return low


## 이 조가 낸 질문 카드가 답을 기다리는가
func asking(crew_id: int) -> bool:
	return sim.cards.queue.any(func(q: CardSystem.Card) -> bool: return q.crew_id == crew_id)


## 할 일 없이 서 있는가 (구급대는 처치·이송을 따로 보여 주므로 빼고)
func idle(crew_id: int) -> bool:
	return not sim.ems.is_ems_crew(crew_id) and sim.squad_idle(crew_id)


func _draw() -> void:
	if sim == null:
		return
	var font := get_theme_default_font()
	var bold := _bold_font(font)
	var list := crews()
	var t_s := Time.get_ticks_msec() / 1000.0
	for i in list.size():
		var c := sim.units.get_crew(list[i])
		var r := _slot(i)
		var color: Color = sim.units.squads[c.squad_id].color
		var down := c.leader.incapacitated
		var band := color.darkened(0.5) if down else color
		# 몸통: 어두운 판 + 위쪽 분대 색 띠 (분대 = 띠 색)
		draw_style_box(_box(CARD_BG, 6, CARD_EDGE), r)
		draw_style_box(_box(band, 6, Color.TRANSPARENT, true), Rect2(r.position, Vector2(r.size.x, BAND_H)))
		# 인원 점: 조원 수만큼 띠 위에 (쓰러진 대원은 빨강) — 3명 이상일 때만
		if c.list.size() > 2:
			var pip := Color(0.06, 0.09, 0.14, 0.85) if band.get_luminance() > 0.6 else Color(1, 1, 1, 0.9)
			for k in c.list.size():
				var dot := Vector2(r.get_center().x + (k - (c.list.size() - 1) * 0.5) * 6.0, r.position.y + BAND_H * 0.5)
				draw_rect(Rect2(dot - Vector2(1.5, 1.5), Vector2(3, 3)), Color("ef4444") if c.list[k].incapacitated else pip)
		# 헬멧: 지도 위 대원 헬멧과 같은 색 (종류 = 헬멧 색 — 진압 검정·구조 주황·구급 흰색·지휘 파랑)
		var helmet := SpriteArt.helmet_color(sim.units.squads[c.squad_id].type)
		if down:
			helmet = helmet.darkened(0.55)
		draw_helmet(self, r.position + Vector2(CARD_W * 0.5, 23.0), 13.0, helmet)
		# 이름 칸
		var chip := Rect2(r.position + Vector2(3, 35), Vector2(CARD_W - 6, 14))
		draw_style_box(_box(CHIP_BG, 3), chip)
		var label := short_label(sim, c)
		var fs := 12
		while fs > 9 and bold.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > chip.size.x - 2.0:
			fs -= 1
		var w := bold.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(bold, Vector2(chip.get_center().x - w * 0.5, chip.get_center().y + fs * 0.36), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
		# 공기 3칸 막대: 초록 → 주황 → 빨강 (한 칸 ≈ 33%)
		var a := air(c.id)
		var air_col := Color("22c55e") if a > 0.5 else (Color("f59e0b") if a > 0.25 else Color("ef4444"))
		var seg := (CARD_W - 10.0 - 4.0) / 3.0
		for k in 3:
			var sr := Rect2(r.position + Vector2(5.0 + k * (seg + 2.0), CARD_H - 5.5), Vector2(seg, 3.0))
			draw_rect(sr, CHIP_BG)
			var fill := clampf(a * 3.0 - k, 0.0, 1.0)
			if fill > 0.0:
				draw_rect(Rect2(sr.position, Vector2(sr.size.x * fill, sr.size.y)), air_col)
		if c.id in selected:
			draw_style_box(_frame(Color.WHITE, 2, 8), r.grow(2.5))
		if just_arrived(c.id):
			# 막 도착한 후착대: 분대 색 테두리가 퍼지며 깜빡인다 (스타크래프트·CoH 새 부대 표시처럼 — 도착 알림 칩 대신, 2026-11-30)
			var blink := 0.5 + 0.5 * sin(t_s * TAU * 2.0)
			draw_style_box(_frame(Color(color.lightened(0.4), 0.35 + 0.65 * blink), 3, 8), r.grow(2.0 + blink * 3.0))
		draw_string(font, Vector2(r.position.x + 1, r.end.y + FOOT_H - 2.0), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("94a3b8"))
		var badge := r.position + Vector2(CARD_W - 3.0, 3.0)
		if c.id == speaking:
			# 지금 떠 있는 무전을 보낸 조: 노란 테두리가 맥박치듯 + 무전기 표시 (2026-11-27 사용자 결정 — 어느 분대가 무전했는지)
			var pulse := 0.5 + 0.5 * sin(t_s * TAU * 1.6)
			draw_style_box(_frame(Color(RADIO_COLOR, 0.45 + 0.55 * pulse), 3, 8), r.grow(3.0 + pulse * 2.0))
			draw_circle(badge, 9.0, RADIO_COLOR)
			draw_radio_icon(self, badge, 6.5, Color.BLACK)
		elif asking(c.id):
			draw_circle(badge, 8.5, RADIO_COLOR)
			_draw_centered(bold, badge, "?", 13, Color.BLACK)
		elif staged_seconds(c.id) >= 0.0:
			# 대기1단계에서 투입 명령을 기다리는 후착대: 기다린 시간 (놀고 있는 대기 분대가 눈에 보이게, 2026-11-30)
			var txt := clock_text(staged_seconds(c.id))
			var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
			draw_string(font, Vector2(r.end.x - tw, r.end.y + FOOT_H - 2.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, STAGED_COLOR)
			draw_circle(badge, 8.0, STAGED_COLOR)
			_draw_centered(bold, badge, "대", 10, Color.BLACK)
		elif idle(c.id):
			# 할 일 없이 서 있는 분대 (노는 일꾼 알림처럼 — 다음 임무를 줄 분대를 한눈에, 2026-11-17)
			var iw := font.get_string_size("대기", HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
			draw_string(font, Vector2(r.end.x - iw, r.end.y + FOOT_H - 2.0), "대기", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, IDLE_COLOR)
		if down:
			var hc := r.position + Vector2(CARD_W * 0.5, 22.0)
			draw_line(hc + Vector2(-8, -8), hc + Vector2(8, 8), Color("ef4444"), 3.0, true)
			draw_line(hc + Vector2(-8, 8), hc + Vector2(8, -8), Color("ef4444"), 3.0, true)


var _boxes := {}
var _bold: Font


## 굵은 글자 (기본 글꼴을 두껍게 — 글꼴 파일을 더 싣지 않는다)
func _bold_font(base: Font) -> Font:
	if _bold == null:
		var fv := FontVariation.new()
		fv.base_font = base
		fv.variation_embolden = 0.7
		_bold = fv
	return _bold


## 둥근 판 (색·모서리·테두리마다 한 번 만들어 둔다). top_only = 위 두 모서리만 둥글게 (분대 색 띠)
func _box(bg: Color, radius: int, edge := Color.TRANSPARENT, top_only := false) -> StyleBoxFlat:
	var key := "%s|%d|%s|%s" % [bg.to_html(), radius, edge.to_html(), top_only]
	if not _boxes.has(key):
		var sb := StyleBoxFlat.new()
		sb.bg_color = bg
		sb.corner_radius_top_left = radius
		sb.corner_radius_top_right = radius
		sb.corner_radius_bottom_left = 0 if top_only else radius
		sb.corner_radius_bottom_right = 0 if top_only else radius
		sb.anti_aliasing = true
		if edge.a > 0.0:
			sb.set_border_width_all(1)
			sb.border_color = edge
		_boxes[key] = sb
	return _boxes[key]


## 테두리만 (선택·무전·도착 표시)
func _frame(col: Color, width: int, radius: int) -> StyleBoxFlat:
	var key := "f|%s|%d|%d" % [col.to_html(), width, radius]
	if not _boxes.has(key):
		var sb := StyleBoxFlat.new()
		sb.draw_center = false
		sb.set_border_width_all(width)
		sb.border_color = col
		sb.set_corner_radius_all(radius)
		sb.anti_aliasing = true
		_boxes[key] = sb
		# 깜빡이는 테두리는 투명도마다 새 판이 생기므로 쌓이지 않게 비운다
		if _boxes.size() > 64:
			_boxes.clear()
			_boxes[key] = sb
	return _boxes[key]


func _draw_centered(f: Font, at: Vector2, s: String, size_px: int, col: Color) -> void:
	var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
	draw_string(f, Vector2(at.x - w * 0.5, at.y + size_px * 0.36), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, col)


## 정면 소방 헬멧 그림: 넓은 챙 + 둥근 머리 + 가운데 등줄 + 앞 방패판. at = 머리 가운데, s = 크기(반폭 기준)
static func draw_helmet(ci: CanvasItem, at: Vector2, s: float, col: Color) -> void:
	var edge := Color(0.82, 0.86, 0.92, 0.9) if col.get_luminance() < 0.35 else Color(0.08, 0.1, 0.14, 0.9)
	# 챙 (납작한 타원)
	var brim := PackedVector2Array()
	for k in 24:
		var t := TAU * k / 24.0
		brim.append(at + Vector2(cos(t) * s * 1.15, s * 0.38 + sin(t) * s * 0.22))
	ci.draw_colored_polygon(brim, col.darkened(0.25))
	brim.append(brim[0])
	ci.draw_polyline(brim, edge, 1.0, true)
	# 머리 (반원 + 아래 띠)
	var dome := PackedVector2Array()
	for k in 17:
		var t := PI + PI * k / 16.0
		dome.append(at + Vector2(cos(t) * s * 0.8, s * 0.3 + sin(t) * s * 1.0))
	dome.append(at + Vector2(s * 0.8, s * 0.4))
	dome.append(at + Vector2(-s * 0.8, s * 0.4))
	ci.draw_colored_polygon(dome, col)
	dome.append(dome[0])
	ci.draw_polyline(dome, edge, 1.0, true)
	# 등줄
	ci.draw_line(at + Vector2(0, -s * 0.68), at + Vector2(0, -s * 0.1), col.lightened(0.35), maxf(1.0, s * 0.1), true)
	# 앞 방패판 (노랑)
	var shield := PackedVector2Array([at + Vector2(-s * 0.28, -s * 0.18), at + Vector2(s * 0.28, -s * 0.18), at + Vector2(s * 0.28, s * 0.12), at + Vector2(0, s * 0.3), at + Vector2(-s * 0.28, s * 0.12)])
	ci.draw_colored_polygon(shield, Color("facc15"))
	shield.append(shield[0])
	ci.draw_polyline(shield, Color(0, 0, 0, 0.7), 1.0, true)


## 분대 짧은 이름: 나누지 않은 분대는 분대 이름("진압2"), 나뉜 조는 앞 두 글자 + 조 번호 (팀 초상·무전 카드 배지)
static func short_label(p_sim: SimWorld, c: Crew) -> String:
	if p_sim.units.whole_squad(c):
		return p_sim.units.squads[c.squad_id].name
	return "%s%d" % [p_sim.units.squads[c.squad_id].name.substr(0, 2), c.number]


## 작은 무전기 그림 (몸통 + 안테나 + 스피커 줄). at = 가운데, s = 반 높이
static func draw_radio_icon(ci: CanvasItem, at: Vector2, s: float, col: Color) -> void:
	ci.draw_rect(Rect2(at + Vector2(-s * 0.5, -s * 0.45), Vector2(s, s * 1.4)), col)
	ci.draw_line(at + Vector2(s * 0.25, -s * 0.45), at + Vector2(s * 0.25, -s * 1.05), col, maxf(1.0, s * 0.22))
	var hole := Color(1.0 - col.r, 1.0 - col.g, 1.0 - col.b, 0.8)
	for k in 2:
		var y := at.y + s * 0.32 * k
		ci.draw_line(Vector2(at.x - s * 0.28, y), Vector2(at.x + s * 0.28, y), hole, maxf(1.0, s * 0.14))
