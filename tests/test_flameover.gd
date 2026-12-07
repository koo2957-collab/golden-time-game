extends TestSuite
## 플래임오버 (SOP 210-2 — 2026-12-08 B5): 표면 가연물(방음재)로 마감한 통로(지하 노래방 복도)의 상부층이 뜨거워지면
## 안의 조가 징후를 묻고(FLAMEOVER-01), 더 뜨거워지면 벽·바닥 표면으로 가장 가까운 불에서부터 화염이 빠르게 번진다

const SCENARIO := "res://data/scenarios/stage3_2_basement.json"


func _hall(sim: SimWorld) -> Compartment:
	for idx in sim.hazards.flameover_rooms():
		return sim.fire.comps[idx]
	return null


func test_only_combustible_corridor_qualifies() -> void:
	var sim := SimWorld.from_scenario(SCENARIO, false)
	var hall := _hall(sim)
	assert_true(hall != null and hall.id == "B1_hall", "방음재 복도만 플래임오버 통로 (%s)" % (hall.id if hall else "없음"))
	assert_eq(sim.hazards.flameover_rooms().size(), 1, "다른 방은 해당 없음")
	var house := SimWorld.from_scenario(DEV_SCENARIO_PATH)
	assert_true(house.hazards.flameover_rooms().is_empty(), "보통 내장재 주택은 해당 없음")


func test_sign_then_rapid_spread_behind_crew() -> void:
	var sim := SimWorld.from_scenario(SCENARIO, false)
	var hall := _hall(sim)
	var crew: Crew = sim.units.crews[0]
	# 조를 복도 서쪽 끝에 세운다
	var west: Vector2i = hall.cells[0]
	for cc in hall.cells:
		if cc.x < west.x:
			west = cc
	for ff in crew.members():
		ff.aboard = false
		ff.path.clear()
		ff.level = hall.level
		ff.pos = Vector2(west) + Vector2(0.5, 0.5)
	hall.t_upper = 320.0
	sim.hazards.step(sim.clock.tick)
	var signs := sim.events.of_type("flameover_sign")
	assert_eq(signs.size(), 1, "상부층이 뜨거워지면 징후")
	assert_eq(int(signs[0].crew_id), crew.id, "안의 조가 본다")
	assert_true(sim.events.of_type("flameover").is_empty(), "아직 번지지 않음")
	# 복도 동쪽 끝 곁에 불이 있고 상부층이 더 뜨거워지면 그 쪽부터 번진다
	var east: Vector2i = hall.cells[0]
	for cc in hall.cells:
		if cc.x > east.x:
			east = cc
	var fire_cell := sim.fire.grid.index(hall.level, east.x, east.y)
	sim.fire.grid.ignite(fire_cell, 0.5)
	sim.fire.grid.burning.append(fire_cell)
	hall.t_upper = 470.0
	sim.hazards.step(sim.clock.tick)
	var fo := sim.events.of_type("flameover")
	assert_eq(fo.size(), 1, "플래임오버")
	assert_true(str(fo[0].crews).contains(sim.units.crew_name(crew)), "안에 있던 조를 알린다 (%s)" % fo[0].crews)
	var burning_at := func() -> int:
		var n := 0
		for cc in hall.cells:
			if sim.fire.grid.state[sim.fire.grid.index(hall.level, cc.x, cc.y)] != FuelGrid.State.UNBURNED:
				n += 1
		return n
	var first: int = burning_at.call()
	for i in 30:
		sim.hazards.step(sim.clock.tick + i + 1)
	var later: int = burning_at.call()
	assert_true(later > first, "번진다 (%d → %d칸)" % [first, later])
	# 9칸(4.5m) 복도는 1.5m/s 로 몇 초 안에 끝까지
	for i in 40:
		sim.hazards.step(sim.clock.tick + 31 + i)
	assert_eq(burning_at.call(), hall.cells.size(), "통로 표면 전체 (대원 뒤쪽까지)")
