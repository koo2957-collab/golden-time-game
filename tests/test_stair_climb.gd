extends TestSuite
## 계단 오르내리기 (2026-12-10 사용자: 아파트 1층 계단에서 5층으로 가라고 하면 2·3·4층을 건너뛰고 바로 5층에 가 있다 —
## 계단을 오르는 시간과 모습이 필요하다). 한 층 오름 15초·내림 10초 (data/units/firefighter.json, 게임 설정값)

const APT := "res://data/scenarios/sop213_1_apartment_3f.json"


func _sim() -> SimWorld:
	return SimWorld.from_scenario(APT, false)


## 1층 계단 칸에 대원 하나를 세운다
func _stair_walker(sim: SimWorld) -> Firefighter:
	var lv := sim.building.levels()[0]
	var cell := Vector2i(-1, -1)
	for y in sim.building.height:
		for x in sim.building.width:
			if cell.x < 0 and sim.building.cell(lv, x, y) == BuildingData.Cell.STAIRS and sim.building.cell(lv + 1, x, y) == BuildingData.Cell.STAIRS:
				cell = Vector2i(x, y)
	assert_true(cell.x >= 0, "1층과 2층이 이어진 계단 칸")
	var ff: Firefighter = sim.units.firefighters[0]
	ff.level = lv
	ff.prev_level = lv
	ff.pos = Vector2(cell) + Vector2(0.5, 0.5)
	ff.prev_pos = ff.pos
	return ff


func test_climbing_takes_time_floor_by_floor() -> void:
	var sim := _sim()
	var ff := _stair_walker(sim)
	var units := sim.units
	assert_eq(units.stair_seconds(1, 2), 5.0, "한 층 오름 5초 (오르는 그림에 맞춤)")
	assert_eq(units.stair_seconds(2, 1), 5.0, "한 층 내림 5초")
	var top := 5
	var goal := Vector3i(floori(ff.pos.x), floori(ff.pos.y), top)
	ff.set_path(sim.pathfinder.find_path(ff.cell3(), goal))
	assert_true(not ff.path.is_empty(), "5층까지 길")
	var seen: Array[int] = [ff.level]
	var t := 0.0
	var climbing_seen := false
	while ff.level != top and t < 200.0:
		units.step(SimClock.TICK_DT)
		t += SimClock.TICK_DT
		climbing_seen = climbing_seen or ff.climbing()
		if ff.level != seen[-1]:
			seen.append(ff.level)
	assert_eq(ff.level, top, "5층에 닿는다")
	assert_eq(seen, [1, 2, 3, 4, 5] as Array[int], "층을 하나씩 지난다")
	assert_true(climbing_seen, "오르는 동안 climbing")
	var need := 4 * units.stair_up_s
	assert_true(t >= need - 0.2, "1층→5층 최소 %.0f초 (걸린 %.1f초)" % [need, t])
	assert_true(t <= need + 10.0, "너무 오래 걸리지 않는다 (%.1f초)" % t)


func test_carrying_slows_climb_and_new_order_cancels() -> void:
	var sim := _sim()
	var ff := _stair_walker(sim)
	ff.carry_factor = 0.5
	ff.set_path(sim.pathfinder.find_path(ff.cell3(), Vector3i(floori(ff.pos.x), floori(ff.pos.y), 2)))
	var t := 0.0
	while ff.level != 2 and t < 100.0:
		sim.units.step(SimClock.TICK_DT)
		t += SimClock.TICK_DT
	assert_true(t >= 2.0 * sim.units.stair_up_s - 0.2, "업고 오르면 두 배 (%.1f초)" % t)
	# 오르는 중에 다른 지시(같은 층 안 이동)를 받으면 오르기를 멈춘다
	var ff2: Firefighter = sim.units.firefighters[1]
	ff2.level = 1
	ff2.prev_level = 1
	ff2.pos = Vector2(ff.pos.x, ff.pos.y)
	ff2.set_path(sim.pathfinder.find_path(ff2.cell3(), Vector3i(floori(ff2.pos.x), floori(ff2.pos.y), 2)))
	for i in 20:
		ff2.step(SimClock.TICK_DT, sim.units.walk_speed_cells, 0.0, sim.units.stair_seconds)
	assert_true(ff2.climbing(), "오르는 중")
	ff2.set_path([] as Array[Vector3i])
	assert_true(not ff2.climbing(), "새 지시(멈춤)면 오르기를 그만둔다")
	assert_eq(ff2.level, 1, "층은 그대로")


## 계단에서 움직이는 동안은 고강도 호흡 (구조·계단 80 L/min) — 오르는 시간이 있어야 적용된다
func test_climbing_is_heavy_breathing() -> void:
	var sim := _sim()
	var ff := _stair_walker(sim)
	ff.set_path(sim.pathfinder.find_path(ff.cell3(), Vector3i(floori(ff.pos.x), floori(ff.pos.y), 3)))
	for i in 30:
		sim.units.step(SimClock.TICK_DT)
	assert_true(ff.climbing(), "오르는 중")
	assert_eq(sim.activity_level(ff), 3, "계단 = 고강도")
