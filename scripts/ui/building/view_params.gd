class_name ViewParams
extends RefCounted
## 건물 화면(외부 보기·인형집 단면) 설정. data/ui/view_params.json에서 읽는다 (R17).

const PATH := "res://data/ui/view_params.json"

var floor_height_px := 143.0
## 화면 분위기 (2026-11-14): 시나리오 시각에 따라 낮 값과 밤 값 사이를 쓴다 (mood_at)
var mood_enabled := true
var mood_hours: Array = [5.0, 8.0, 17.0, 20.0]
var mood_day: Dictionary = {"desat": 0.2, "dark": 0.93, "vignette": 0.3, "tint": [0.93, 0.96, 1.0], "warm_boost": 1.04}
var mood_night: Dictionary = {"desat": 0.5, "dark": 0.7, "vignette": 0.6, "tint": [0.66, 0.76, 0.92], "warm_boost": 1.12}
var visible_floors_below := 1
var visible_floors_above := 1
var stub_height_ratio := 0.9
var above_alpha := 0.25
var pick_w_px := 48.0
var pick_h_px := 64.0
var pick_magnet_px := 30.0
var below_modulate: Array[float] = [0.75, 0.55]
## "cut"(잘린 벽) 또는 "hidden"(숨김)
var front_wall := "glass"
var front_wall_alpha := 0.15
## 내부 화면에서 낮게 자른 앞벽의 문 진하기 (2026-11-27)
var cut_door_alpha := 0.6
## 다시 그리기 간격 (실제 ms, 2026-12-08 성능): 지금 층 흑백 바탕 / 함께 보이는 이웃 층
var base_redraw_ms := 200
var neighbor_redraw_ms := 200
## 지금 층 색 겹의 연기 판을 다시 그리는 간격 (실제 ms, 2026-12-22 성능)
var smoke_redraw_ms := 100
## 무전한 분대 보여 주기: 가장 작은 배율·옮겨 가는 시간(초)
## 무전한 분대로 옮겨 가기: 가까우면 미끄러지는 시간, 멀면(화면 너비 radio_far_screens 넘게·다른 층) 물러났다 다가가는 시간 (초)
var radio_pan_s := 0.7
var radio_fly_s := 1.4
var radio_far_screens := 1.0
## 무전 장면 왼쪽으로 비켜 서기 (2026-12-22 사용자 결정 ③): 가운데서 기다리는 시간·미끄러지는 시간(초)·왼쪽 여백(px)
var radio_dock_delay_s := 0.4
var radio_dock_s := 0.6
var radio_dock_margin_px := 16.0
var radio_blink_hz := 1.5
var radio_body_alpha := 0.7
## 흑백 바탕을 다른 바탕·틱과 겹치지 않게 미룰 수 있는 가장 긴 시간 (실제 ms)
var base_spread_max_ms := 200
## 외부 화면 화면 밖 건너뛰기 여유 (m, 2026-12-20 성능): 좌우 / 아래쪽(위로 솟은 물체 높이)
var cull_side_m := 6.0
var cull_tall_m := 14.0
## 문 그림 (view_params.json door_look, 2026-11-30): 종류별 그림 폭(m)·문짝 두께·문틀 폭·열린 각도
var door_widths := {"wood": 0.9, "steel": 0.9, "fire": 1.0}
var door_leaf_m := 0.05
var door_frame_m := 0.06
var door_open_deg := 80.0
var door_fallen_cells := 1.0
## 공용 공간(복도·계단실 등) 방 이름에 든 말 — 세대 현관문은 이쪽으로 열린다
var common_room_words: Array[String] = ["복도", "계단"]
var wall_cap_alpha := 0.75
var inner_wall_m := 2.4
var inner_wall_alpha_bottom := 0.95
var inner_wall_alpha_top := 0.6
var inner_wall_cap_alpha := 0.8
var inner_wall_cap_light := 0.15
var inner_wall_edge_alpha := 0.55
var stack_mode := "stagger"
var partner_alpha := 1.0
var partner_dim := 0.72
var current_gray := 0.85
var fire_hole_px := 160.0
var partner_gray := 1.0
var partner_live_alpha := 0.9
var corner_post_alpha := 0.8
var inner_wall_thick := 0.34
var open_wall_alpha := 0.5
var unit_hole_px := 60.0
var unit_hole_alpha := 0.3
var upper_shadow_alpha := 0.2
var stagger_guide_alpha := 0.45
var stagger_back_ratio := 0.3
var stagger_floor_px := 260.0
## 내부 화면 = 층 분리 (2026-11-14)
var split_lift_ratio := 1.0
var split_gap_px := -20.0
var split_lift_px := 0.0
var split_outdoor_darken := 0.45
var split_city_dim := 0.5
var split_focus_zoom_max := 1.0
var split_default_span := 1
var split_info_width_px := 240.0
var split_glide_s := 0.8
## 360° 둘러보는 동안 화면이 지휘관에게 다가가는 빠르기 (1초에 남은 거리를 이 비율로 줄인다, 0이면 따라가지 않음)
var tour_follow_rate := 3.0
## 숫자키를 이 시간(실제 초) 안에 두 번 누르면 그 조로 화면 이동 (2026-12-18 묶음 3, 스타크래프트 관례)
var group_double_tap_s := 0.35
var floor_slide_s := 0.35
## 멈춘 지휘관이 건물 쪽으로 몸을 돌릴 때 45°마다 걸리는 실제 초 (2026-12-12 사용자 결정, 0이면 바로)
var commander_turn_step_s := 0.09
var floor_toast_s := 1.1
var split_step_px := 60.0
var split_min_px := 120.0
var split_zoom_min := 0.25
var smoke_puff_spacing_m := 1.0
var smoke_max_puffs := 90
var smoke_top_alpha := 0.4
var smoke_front_alpha := 0.85
var smoke_dark_density := 0.45
var smoke_row_m := 0.4
var smoke_max_rows := 6
var smoke_sink_s := 6.0
var smoke_style := "curtain"
## billow 방식 (2026-11-26 사용자: 천장 연기가 상자처럼 보인다): 판 가장자리 흐림(m) · 앞 가장자리 덩어리 간격(m) · 아랫면 덩어리 간격(m)
var smoke_sheet_feather_m := 0.8
var smoke_billow_edge_m := 1.0
var smoke_billow_under_m := 1.6
var smoke_billow_top_m := 1.2
var smoke_billow_top_alpha := 0.45
var smoke_billow_top_swell := 0.15
var smoke_max_opacity := 0.75
var smoke_opacity_k := 1.2
var smoke_curtain_low := 0.15
var smoke_sheet_flow_mps := 0.06
var smoke_plume_alpha := 0.55
var smoke_spill_alpha := 0.75
var smoke_outline_opacity := 0.35
var wall_fade_px := 80.0
var wall_fade_alpha := 0.15
var wall_fade_fire_rooms := false
var ghost_line_alpha := 0.45
var ghost_back_wall_alpha := 0.7
var ghost_ledge_m := 1.1
var ghost_ledge_jag_m := 0.2
var ghost_ledge_bow_m := 1.2
var ghost_ledge_round_m := 1.5
var ghost_slab_m := 0.3
var ghost_dash_px := 6.0
var ghost_body_alpha := 0.25
## 고른 대원 외곽선 (2026-11-26): 두께 px · 색 / 차량에 가려진 대원: 안쪽 진하기 · 외곽선 두께 px
var select_outline_px := 0.9
var select_color := Color("fde047")
## 고른 사람 발밑 고리 반지름 (그림 px, 가로) — 세로는 절반 (2026-12-13)
var select_ring_px := 18.0
var occluded_fill := 0.35
var occluded_outline_px := 1.5
## 가려진(연기 속·다른 층) 대원 표시 방식: "outline" 노란 테두리(지금) · "silhouette" 출동대 색 반투명 실루엣 ·
## "badge" 머리 위 표식만 · "mix" 실루엣 + 표식 (2026-11-24 사용자: 노란 테두리가 캐릭터와 맞지 않고 촌스럽다 — 견본 비교용)
var ghost_style := "outline"
var ghost_outline_px := 1.5
var ghost_other_fill := 0.0
var wall_cut_m := 0.2
var slab_m := 0.3
var transition_s := 0.3
var transition_rise_px := 30.0
var zoom_switch := true
var zoom_enter_interior := 1.3
var zoom_exit_exterior := 0.6


static func load_default() -> ViewParams:
	return from_file(PATH)


static func from_file(path: String) -> ViewParams:
	var p := ViewParams.new()
	var text := FileAccess.get_file_as_string(path)
	var data: Variant = JSON.parse_string(text)
	if not data is Dictionary:
		push_error("화면 설정을 읽지 못했습니다: %s" % path)
		return p
	p.apply(data)
	return p


func apply(data: Dictionary) -> void:
	floor_height_px = float(_value(data, "floor_height_px", floor_height_px))
	mood_enabled = bool(_value(data, "mood_enabled", mood_enabled))
	mood_hours = _value(data, "mood_hours", mood_hours)
	mood_day = _value(data, "mood_day", mood_day)
	mood_night = _value(data, "mood_night", mood_night)
	visible_floors_below = int(_value(data, "visible_floors_below", visible_floors_below))
	visible_floors_above = int(_value(data, "visible_floors_above", visible_floors_above))
	stub_height_ratio = float(_value(data, "stub_height_ratio", stub_height_ratio))
	above_alpha = float(_value(data, "above_alpha", above_alpha))
	pick_w_px = float(_value(data, "pick_w_px", pick_w_px))
	pick_h_px = float(_value(data, "pick_h_px", pick_h_px))
	pick_magnet_px = float(_value(data, "pick_magnet_px", pick_magnet_px))
	# 저사양 모드: 함께 쌓는 층을 하나로 (효과 축소, P14)
	if DisplaySettings.low_spec:
		visible_floors_below = mini(visible_floors_below, 1)
		visible_floors_above = mini(visible_floors_above, 1)
	below_modulate.clear()
	for m: Variant in _value(data, "below_modulate", [0.75, 0.55]):
		below_modulate.append(float(m))
	front_wall = str(_value(data, "front_wall", front_wall))
	front_wall_alpha = float(_value(data, "front_wall_alpha", front_wall_alpha))
	cut_door_alpha = float(_value(data, "cut_door_alpha", cut_door_alpha))
	base_redraw_ms = int(_value(data, "base_redraw_ms", base_redraw_ms))
	neighbor_redraw_ms = int(_value(data, "neighbor_redraw_ms", neighbor_redraw_ms))
	smoke_redraw_ms = int(_value(data, "smoke_redraw_ms", smoke_redraw_ms))
	radio_pan_s = float(_value(data, "radio_pan_s", radio_pan_s))
	radio_fly_s = float(_value(data, "radio_fly_s", radio_fly_s))
	radio_far_screens = float(_value(data, "radio_far_screens", radio_far_screens))
	radio_dock_delay_s = float(_value(data, "radio_dock_delay_s", radio_dock_delay_s))
	radio_dock_s = float(_value(data, "radio_dock_s", radio_dock_s))
	radio_dock_margin_px = float(_value(data, "radio_dock_margin_px", radio_dock_margin_px))
	radio_blink_hz = float(_value(data, "radio_blink_hz", radio_blink_hz))
	radio_body_alpha = float(_value(data, "radio_body_alpha", radio_body_alpha))
	base_spread_max_ms = int(_value(data, "base_spread_max_ms", base_spread_max_ms))
	cull_side_m = float(_value(data, "cull_side_m", cull_side_m))
	cull_tall_m = float(_value(data, "cull_tall_m", cull_tall_m))
	var dl: Dictionary = data.get("door_look", {})
	for k: String in door_widths.keys():
		door_widths[k] = float(_value(dl, "width_%s_m" % k, door_widths[k]))
	door_leaf_m = float(_value(dl, "leaf_m", door_leaf_m))
	door_frame_m = float(_value(dl, "frame_m", door_frame_m))
	door_open_deg = float(_value(dl, "open_deg", door_open_deg))
	door_fallen_cells = float(_value(dl, "fallen_cells", door_fallen_cells))
	common_room_words.clear()
	for w: Variant in _value(dl, "common_room_words", ["복도", "계단"]):
		common_room_words.append(str(w))
	wall_cap_alpha = float(_value(data, "wall_cap_alpha", wall_cap_alpha))
	inner_wall_m = float(_value(data, "inner_wall_m", inner_wall_m))
	inner_wall_alpha_bottom = float(_value(data, "inner_wall_alpha_bottom", inner_wall_alpha_bottom))
	inner_wall_alpha_top = float(_value(data, "inner_wall_alpha_top", inner_wall_alpha_top))
	inner_wall_cap_alpha = float(_value(data, "inner_wall_cap_alpha", inner_wall_cap_alpha))
	inner_wall_cap_light = float(_value(data, "inner_wall_cap_light", inner_wall_cap_light))
	inner_wall_edge_alpha = float(_value(data, "inner_wall_edge_alpha", inner_wall_edge_alpha))
	stack_mode = str(_value(data, "stack_mode", stack_mode))
	partner_alpha = float(_value(data, "partner_alpha", partner_alpha))
	partner_dim = float(_value(data, "partner_dim", partner_dim))
	current_gray = float(_value(data, "current_gray", current_gray))
	fire_hole_px = float(_value(data, "fire_hole_px", fire_hole_px))
	partner_gray = float(_value(data, "partner_gray", partner_gray))
	partner_live_alpha = float(_value(data, "partner_live_alpha", partner_live_alpha))
	corner_post_alpha = float(_value(data, "corner_post_alpha", corner_post_alpha))
	inner_wall_thick = float(_value(data, "inner_wall_thick", inner_wall_thick))
	open_wall_alpha = float(_value(data, "open_wall_alpha", open_wall_alpha))
	unit_hole_px = float(_value(data, "unit_hole_px", unit_hole_px))
	unit_hole_alpha = float(_value(data, "unit_hole_alpha", unit_hole_alpha))
	upper_shadow_alpha = float(_value(data, "upper_shadow_alpha", upper_shadow_alpha))
	stagger_guide_alpha = float(_value(data, "stagger_guide_alpha", stagger_guide_alpha))
	stagger_back_ratio = float(_value(data, "stagger_back_ratio", stagger_back_ratio))
	stagger_floor_px = float(_value(data, "stagger_floor_px", stagger_floor_px))
	split_lift_ratio = float(_value(data, "split_lift_ratio", split_lift_ratio))
	split_gap_px = float(_value(data, "split_gap_px", split_gap_px))
	split_lift_px = float(_value(data, "split_lift_px", split_lift_px))
	split_outdoor_darken = float(_value(data, "split_outdoor_darken", split_outdoor_darken))
	split_city_dim = float(_value(data, "split_city_dim", split_city_dim))
	split_focus_zoom_max = float(_value(data, "split_focus_zoom_max", split_focus_zoom_max))
	split_default_span = int(_value(data, "split_default_span", split_default_span))
	split_info_width_px = float(_value(data, "split_info_width_px", split_info_width_px))
	split_glide_s = float(_value(data, "split_glide_s", split_glide_s))
	tour_follow_rate = float(_value(data, "tour_follow_rate", tour_follow_rate))
	group_double_tap_s = float(_value(data, "group_double_tap_s", group_double_tap_s))
	floor_slide_s = float(_value(data, "floor_slide_s", floor_slide_s))
	commander_turn_step_s = float(_value(data, "commander_turn_step_s", commander_turn_step_s))
	floor_toast_s = float(_value(data, "floor_toast_s", floor_toast_s))
	split_step_px = float(_value(data, "split_step_px", split_step_px))
	split_min_px = float(_value(data, "split_min_px", split_min_px))
	split_zoom_min = float(_value(data, "split_zoom_min", split_zoom_min))
	smoke_puff_spacing_m = float(_value(data, "smoke_puff_spacing_m", smoke_puff_spacing_m))
	smoke_max_puffs = int(_value(data, "smoke_max_puffs", smoke_max_puffs))
	smoke_top_alpha = float(_value(data, "smoke_top_alpha", smoke_top_alpha))
	smoke_front_alpha = float(_value(data, "smoke_front_alpha", smoke_front_alpha))
	smoke_dark_density = float(_value(data, "smoke_dark_density", smoke_dark_density))
	smoke_row_m = float(_value(data, "smoke_row_m", smoke_row_m))
	smoke_max_rows = int(_value(data, "smoke_max_rows", smoke_max_rows))
	smoke_sink_s = float(_value(data, "smoke_sink_s", smoke_sink_s))
	smoke_style = str(_value(data, "smoke_style", smoke_style))
	smoke_sheet_feather_m = float(_value(data, "smoke_sheet_feather_m", smoke_sheet_feather_m))
	smoke_billow_edge_m = float(_value(data, "smoke_billow_edge_m", smoke_billow_edge_m))
	smoke_billow_under_m = float(_value(data, "smoke_billow_under_m", smoke_billow_under_m))
	smoke_billow_top_m = float(_value(data, "smoke_billow_top_m", smoke_billow_top_m))
	smoke_billow_top_alpha = float(_value(data, "smoke_billow_top_alpha", smoke_billow_top_alpha))
	smoke_billow_top_swell = float(_value(data, "smoke_billow_top_swell", smoke_billow_top_swell))
	smoke_max_opacity = float(_value(data, "smoke_max_opacity", smoke_max_opacity))
	smoke_opacity_k = float(_value(data, "smoke_opacity_k", smoke_opacity_k))
	smoke_curtain_low = float(_value(data, "smoke_curtain_low", smoke_curtain_low))
	smoke_sheet_flow_mps = float(_value(data, "smoke_sheet_flow_mps", smoke_sheet_flow_mps))
	smoke_plume_alpha = float(_value(data, "smoke_plume_alpha", smoke_plume_alpha))
	smoke_spill_alpha = float(_value(data, "smoke_spill_alpha", smoke_spill_alpha))
	smoke_outline_opacity = float(_value(data, "smoke_outline_opacity", smoke_outline_opacity))
	wall_fade_px = float(_value(data, "wall_fade_px", wall_fade_px))
	wall_fade_alpha = float(_value(data, "wall_fade_alpha", wall_fade_alpha))
	wall_fade_fire_rooms = bool(_value(data, "wall_fade_fire_rooms", wall_fade_fire_rooms))
	ghost_line_alpha = float(_value(data, "ghost_line_alpha", ghost_line_alpha))
	ghost_back_wall_alpha = float(_value(data, "ghost_back_wall_alpha", ghost_back_wall_alpha))
	ghost_ledge_m = float(_value(data, "ghost_ledge_m", ghost_ledge_m))
	ghost_ledge_jag_m = float(_value(data, "ghost_ledge_jag_m", ghost_ledge_jag_m))
	ghost_ledge_bow_m = float(_value(data, "ghost_ledge_bow_m", ghost_ledge_bow_m))
	ghost_ledge_round_m = float(_value(data, "ghost_ledge_round_m", ghost_ledge_round_m))
	ghost_slab_m = float(_value(data, "ghost_slab_m", ghost_slab_m))
	ghost_dash_px = float(_value(data, "ghost_dash_px", ghost_dash_px))
	ghost_body_alpha = float(_value(data, "ghost_body_alpha", ghost_body_alpha))
	select_outline_px = float(_value(data, "select_outline_px", select_outline_px))
	select_color = Color(str(_value(data, "select_color", select_color.to_html(false))))
	select_ring_px = float(_value(data, "select_ring_px", select_ring_px))
	occluded_fill = float(_value(data, "occluded_fill", occluded_fill))
	occluded_outline_px = float(_value(data, "occluded_outline_px", occluded_outline_px))
	ghost_style = str(_value(data, "ghost_style", ghost_style))
	ghost_outline_px = float(_value(data, "ghost_outline_px", ghost_outline_px))
	ghost_other_fill = float(_value(data, "ghost_other_fill", ghost_other_fill))
	wall_cut_m = float(_value(data, "wall_cut_m", wall_cut_m))
	slab_m = float(_value(data, "slab_m", slab_m))
	transition_s = float(_value(data, "transition_s", transition_s))
	transition_rise_px = float(_value(data, "transition_rise_px", transition_rise_px))
	zoom_switch = bool(_value(data, "zoom_switch", zoom_switch))
	zoom_enter_interior = float(_value(data, "zoom_enter_interior", zoom_enter_interior))
	zoom_exit_exterior = float(_value(data, "zoom_exit_exterior", zoom_exit_exterior))


## "14:20" → 14.33 (시). 읽을 수 없으면 낮 12시
static func clock_hour(clock: String) -> float:
	var parts := clock.split(":")
	if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return 12.0
	return clampf(float(int(parts[0])) + float(int(parts[1])) / 60.0, 0.0, 24.0)


## 그 시각의 밤 정도 (0 = 낮, 1 = 밤). 새벽·저녁에는 서서히 바뀐다
func night_factor(hour: float) -> float:
	var dawn := float(mood_hours[0])
	var day := float(mood_hours[1])
	var dusk := float(mood_hours[2])
	var night := float(mood_hours[3])
	if hour >= night or hour < dawn:
		return 1.0
	if hour >= day and hour < dusk:
		return 0.0
	if hour < day:
		return 1.0 - (hour - dawn) / maxf(0.01, day - dawn)
	return (hour - dusk) / maxf(0.01, night - dusk)


## 그 시각의 분위기 값 {desat, dark, vignette, tint: Vector3, warm_boost} — 낮 값과 밤 값을 밤 정도로 섞는다
func mood_at(hour: float) -> Dictionary:
	var k := night_factor(hour)
	var out := {}
	for key: String in ["desat", "dark", "vignette", "warm_boost"]:
		out[key] = lerpf(float(mood_day.get(key, 0.0)), float(mood_night.get(key, 0.0)), k)
	var a: Array = mood_day.get("tint", [1.0, 1.0, 1.0])
	var b: Array = mood_night.get("tint", [1.0, 1.0, 1.0])
	out["tint"] = Vector3(lerpf(float(a[0]), float(b[0]), k), lerpf(float(a[1]), float(b[1]), k), lerpf(float(a[2]), float(b[2]), k))
	return out


static func _value(data: Dictionary, key: String, fallback: Variant) -> Variant:
	var entry: Variant = data.get(key)
	if entry is Dictionary and (entry as Dictionary).has("value"):
		return entry["value"]
	return fallback
