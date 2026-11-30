extends TestSuite
## 화점 접근과 3D 주수 (2026-11-30 사용자 결정)
## - 화점이 보여야 가연물에 직접 (SOP 202-1.5, 206-2.2), 직사는 멀수록 효과가 준다, 화점 가까이 진입 (SOP 202-3.1.2, 232-2.2)
## - 3D 주수 (소방전술1 화재1 제11절 12. 3D 주수 기법 202~207쪽): 펄싱(숏·미디움·롱)·페인팅은 화점실까지 도달하게 돕고,
##   펜슬링만이 실제 진압. 화점이 여러 곳이면 펜슬링 → 펄싱 → 펜슬링 → 페인팅 반복. 숏 펄싱으로 문 너머 온도 판단

const LIVING := Vector3i(13, 15, 1)


func _sim() -> SimWorld:
	var sim := SimWorld.from_scenario(DEV_SCENARIO_PATH)
	sim.command.resources.clear_schedule()
	sim.command.entry_order_required = false
	for c in [Vector3i(13, 20, 1), Vector3i(14, 20, 1)]:
		var o := sim.fire.opening_at(c)
		if o:
			o.locked = false
			o.is_open = true
	sim.doors.sync_blocking()
	return sim


func test_range_and_attack_distance() -> void:
	var sim := _sim()
	var w := sim.water
	var cm := sim.building.cell_size_m
	assert_eq(w.range_eff(HoseLine.Pattern.STRAIGHT, 5.0 / cm), 1.0, "직사 6m 안은 효과 그대로")
	assert_true(absf(w.range_eff(HoseLine.Pattern.STRAIGHT, 12.0 / cm) - 0.4) < 0.01, "직사 12m 끝은 40%")
	var mid: float = w.range_eff(HoseLine.Pattern.STRAIGHT, 9.0 / cm)
	assert_true(mid > 0.4 and mid < 1.0, "그 사이는 줄어든다 (%.2f)" % mid)
	assert_eq(w.range_eff(HoseLine.Pattern.FOG, 3.0 / cm), 1.0, "분무는 거리 감쇠 없음 (사거리가 짧다)")
	assert_true(absf(w.attack_cells(HoseLine.Pattern.STRAIGHT) * cm - 4.0) < 0.01, "직사 진입 거리 4m")
	assert_true(absf(w.attack_cells(HoseLine.Pattern.FOG) * cm - 2.5) < 0.01, "분무 진입 거리 2.5m")
	assert_true(absf(w.attack_cells(HoseLine.Pattern.PENCIL) * cm - 3.0) < 0.01, "펜슬링 진입 거리 3m")
	assert_eq(w.attack_cells(HoseLine.Pattern.COVER), INF, "엄호는 물만 닿으면 된다")


func test_approach_goes_within_attack_distance() -> void:
	var sim := _sim()
	var c := sim.units.get_crew(0)
	for ff in c.members():
		ff.pos = Vector2(13.5, 24.5)
		ff.aboard = false
		ff.prev_pos = ff.pos
		ff.level = 1
	var goal := Vector2(LIVING.x + 0.5, LIVING.y + 0.5)
	var spot := sim.water._approach_cell(c, goal, 1, HoseLine.Pattern.STRAIGHT)
	assert_true(spot != Pathfinder.NO_CELL, "방수 자리를 찾는다")
	var d := (Vector2(spot) + Vector2(0.5, 0.5)).distance_to(goal) * sim.building.cell_size_m
	assert_true(d <= 4.0 + 0.01, "화점에서 직사 진입 거리(4m) 안 (%.1fm)" % d)


func test_blind_needs_sight() -> void:
	var sim := _sim()
	sim.water.can_see = func(_l: int, _x: int, _y: int) -> bool: return false
	assert_true(not sim.water.sees(1, LIVING.x, LIVING.y), "시야 밖")
	sim.water.can_see = Callable()
	assert_true(sim.water.sees(1, LIVING.x, LIVING.y), "시야 계산이 없으면 보인다")


func test_three_d_stage_choice() -> void:
	var w := _sim().water
	# [펄싱/펜슬링/페인팅, 펄싱 종류]
	assert_eq(w.three_d_choice(600.0, false, "", true, true), [HoseLine.Pattern.PULSE, 2], "아주 뜨거우면 롱 펄싱 (상부 화염·가스층)")
	assert_eq(w.three_d_choice(350.0, false, "", true, true), [HoseLine.Pattern.PULSE, 1], "뜨거우면 미디움 펄싱")
	assert_eq(w.three_d_choice(200.0, false, "", true, true), [HoseLine.Pattern.PULSE, 0], "머리 위 가스층 숏 펄싱")
	assert_eq(w.three_d_choice(200.0, true, "", true, true), [HoseLine.Pattern.PENCIL, 0], "화점이 보이면 펜슬링")
	assert_eq(w.three_d_choice(200.0, true, "pencil", true, true), [HoseLine.Pattern.PULSE, 0], "펜슬링 뒤 가스층이 아직 뜨거우면 펄싱 (펜슬링 → 펄싱 → 펜슬링)")
	assert_eq(w.three_d_choice(60.0, true, "pencil", true, true), [HoseLine.Pattern.PENCIL, 0], "식었으면 계속 펜슬링")
	assert_eq(w.three_d_choice(60.0, false, "", true, true), [HoseLine.Pattern.PULSE, 0], "화점이 안 보이면 숏 펄싱하며 찾는다 (SOP 202-1.5)")
	assert_eq(w.three_d_choice(60.0, false, "", false, true), [HoseLine.Pattern.PAINT, 0], "불꽃이 없고 벽이 뜨거우면 페인팅")


func test_paint_cools_walls() -> void:
	var sim := _sim()
	var room := sim.fire.compartment_at(1, LIVING.x, LIVING.y)
	var grid := sim.fire.grid
	grid.wall_t[room.index] = 400.0
	var before := grid.wall_t[room.index]
	sim.water.paint_walls(room, 1.0, 1.0)
	assert_true(grid.wall_t[room.index] < before, "페인팅으로 벽·천장 온도가 내려간다 (%.0f → %.0f)" % [before, grid.wall_t[room.index]])


func test_door_pulse_reading() -> void:
	var sim := _sim()
	assert_true(sim.tactical.pulse_reading(450.0).contains("바로 증발"), "아주 뜨거우면 물이 바로 증발")
	assert_true(sim.tactical.pulse_reading(150.0).contains("일부"), "뜨거우면 일부 증발")
	assert_true(sim.tactical.pulse_reading(40.0).contains("흘러내림"), "식었으면 흘러내린다")


func test_names() -> void:
	assert_eq(HoseLine.PATTERN_NAMES[HoseLine.Pattern.PENCIL], "펜슬링", "펜슬링 = 화점 직접 (교재)")
	assert_eq(HoseLine.PATTERN_NAMES[HoseLine.Pattern.PULSE], "펄싱", "펄싱 = 가스층 냉각")
	assert_eq(HoseLine.PATTERN_NAMES[HoseLine.Pattern.PAINT], "페인팅", "페인팅 = 벽·천장 냉각")
