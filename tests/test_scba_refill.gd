extends TestSuite
## 공기호흡기 교체·바깥 공기 (2026-12-13 사용자 결정):
##   교체는 자기 출동대 차 옆에서만 (예비용기는 자기 차에). 공기가 모자란 채 밖에서 쉬는 조는 자기 차로 걸어가 바꾸고
##   "교체 완료 — 지시 대기"를 보고한다. 바깥(바깥으로 난 문 칸 포함)에서는 공기가 줄지 않는다

const SCENARIO := "res://data/scenarios/dev_squad_house_fire.json"


func _sim() -> SimWorld:
	var sim := SimWorld.from_scenario(SCENARIO, false)
	sim.tactical.set_level("입문")
	# 차가 다 들어오고 대원이 내릴 때까지
	for i in 3000:
		if not sim.command.resources.arriving_now():
			break
		sim.step_ticks(5)
		sim.cards.queue.clear()
	sim.step_ticks(200)
	sim.cards.queue.clear()
	return sim


## 바깥으로 난 문 칸 하나 (층, 칸)
func _outer_door(sim: SimWorld) -> Vector3i:
	for o in sim.fire.openings:
		if o.room_b == Opening.OUTSIDE and o.kind == Opening.Kind.DOOR and not o.cells.is_empty():
			if sim.building.cell(o.level, o.cells[0].x, o.cells[0].y) == BuildingData.Cell.DOOR:
				return Vector3i(o.cells[0].x, o.cells[0].y, o.level)
	return Vector3i(-1, -1, -1)


func test_door_threshold_keeps_air() -> void:
	var sim := _sim()
	var door := _outer_door(sim)
	assert_true(door.x >= 0, "바깥 문 칸이 있다")
	var ff: Firefighter = sim.units.firefighters[0]
	ff.path.clear()
	ff.level = door.z
	ff.pos = Vector2(door.x, door.y) + Vector2(0.5, 0.5)
	ff.prev_pos = ff.pos
	var before := ff.air_l
	sim.conditions.after_move(1.0, sim.clock.tick)
	sim.conditions.after_move(1.0, sim.clock.tick)
	assert_eq(ff.air_l, before, "문턱에서는 공기가 줄지 않는다")
	assert_true(not ff.on_air, "문턱은 바깥")


## 남의 차 옆에서는 바꾸지 않고 자기 차로 가서 바꾼 뒤 보고한다
func test_refill_at_own_vehicle() -> void:
	var sim := _sim()
	var crew: Crew = null
	for c in sim.units.crews:
		if not c.leader.aboard and not sim.ems.is_ems_crew(c.id) and not sim.conditions.own_vehicles(c.squad_id).is_empty():
			crew = c
			break
	assert_true(crew != null, "내린 조가 있다")
	# 다른 출동대 차 옆 (자기 차에서 교체 거리 밖)에 세운다
	var near := Vector2i(-1, -1)
	for v in sim.units.vehicles:
		if v.squad_id == crew.squad_id or v.away:
			continue
		for off in [Vector2(0, 4), Vector2(0, -4), Vector2(4, 0), Vector2(-4, 0)]:
			var cell := sim.pathfinder.nearest_walkable(v.level, Vector2i(v.closest_body_point(v.pos + off).floor()))
			if cell != Pathfinder.NO_CELL and v.distance_to_body(Vector2(cell) + Vector2(0.5, 0.5)) < 3.0 					and not sim.conditions.near_own_vehicle(crew.squad_id, v.level, Vector2(cell) + Vector2(0.5, 0.5)):
				near = cell
				break
		if near.x >= 0:
			break
	assert_true(near.x >= 0, "자기 차에서 먼 남의 차 옆 칸")
	for ff in crew.members():
		ff.path.clear()
		ff.pos = Vector2(near) + Vector2(0.5, 0.5)
		ff.prev_pos = ff.pos
		ff.air_l = ff.air_capacity * 0.3
	# 남의 차 옆에 멈춰 있어도 그 자리에서는 바꾸지 않는다
	sim.conditions.after_move(70.0, sim.clock.tick)
	assert_true(crew.leader.air_ratio() < 0.5, "남의 차 옆에서는 바꾸지 않는다")
	var done := false
	for i in 20000:
		sim.step_ticks(1)
		sim.cards.queue.clear()
		if not sim.events.of_type("air_swap_done").filter(func(e: Dictionary) -> bool: return int(e.get("crew_id", -1)) == crew.id).is_empty():
			done = true
			break
	assert_true(not sim.events.of_type("air_refill_go").is_empty(), "교체하러 차로 간다고 보고")
	assert_true(done, "교체 완료 보고")
	assert_true(sim.conditions.near_own_vehicle(crew.squad_id, crew.leader.level, crew.leader.pos), "자기 차 옆에서 바꿨다")
	for ff in crew.members():
		assert_true(ff.air_ratio() >= 0.95, "공기를 채웠다 (%.2f)" % ff.air_ratio())
