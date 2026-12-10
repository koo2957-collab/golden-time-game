extends TestSuite
## 사람·차량 (2026-12-10 사용자 결정): 사람은 멈춘 차를 지나가거나 차와 겹쳐 서지 못한다 — 몸통 칸은 사람 길에서 막고,
## 차 안에 멈춰 선 사람은 가까운 바깥 칸으로 비켜 선다. 움직이는 차·떠난 차는 막지 않는다


func _sim() -> SimWorld:
	var sim := SimWorld.from_scenario(DEV_SCENARIO_PATH, false)
	sim.command.resources.clear_schedule()
	sim.command.entry_order_required = false
	return sim


func _parked(sim: SimWorld) -> Vehicle:
	for v in sim.units.vehicles:
		if not v.away and not v.is_moving():
			return v
	return null


func test_parked_body_blocks_path() -> void:
	var sim := _sim()
	sim.step_ticks(1)
	var v := _parked(sim)
	assert_true(v != null, "멈춘 차가 있다")
	var center := Vector2i(v.pos.floor())
	assert_true(not sim.pathfinder.passable(v.level, center.x, center.y), "차 가운데 칸은 사람이 못 지나간다")
	# 차 양옆(몸통 폭 바깥)을 잇는 길은 몸통 칸을 밟지 않는다
	var side := Vector2(-v.heading.y, v.heading.x) * (v.width_cells * 0.5 + 2.0)
	var a := sim.pathfinder.nearest_walkable(v.level, Vector2i((v.pos + side).floor()))
	var b := sim.pathfinder.nearest_walkable(v.level, Vector2i((v.pos - side).floor()))
	var path := sim.pathfinder.find_path(Vector3i(a.x, a.y, v.level), Vector3i(b.x, b.y, v.level))
	assert_true(not path.is_empty(), "차를 돌아가는 길이 있다")
	var through := 0
	for p in path:
		if v.contains(Vector2(p.x + 0.5, p.y + 0.5)):
			through += 1
	assert_eq(through, 0, "길이 차 몸통을 지나지 않는다")


func test_person_inside_steps_out() -> void:
	var sim := _sim()
	sim.step_ticks(1)
	var v := _parked(sim)
	var ff := sim.units.get_crew(0).leader
	ff.level = v.level
	ff.pos = v.pos
	ff.prev_pos = ff.pos
	ff.path.clear()
	sim.step_ticks(40)
	assert_true(not v.contains(ff.pos), "차 안에 선 대원은 바깥으로 비켜 선다 (%s)" % ff.pos)


func test_moving_vehicle_does_not_block() -> void:
	var sim := _sim()
	sim.step_ticks(1)
	var v := _parked(sim)
	var center := Vector2i(v.pos.floor())
	v.away = true
	sim.step_ticks(1)
	assert_true(sim.pathfinder.passable(v.level, center.x, center.y), "떠난 차 자리는 다시 지나갈 수 있다")
	v.away = false
	sim.step_ticks(1)
	assert_true(not sim.pathfinder.passable(v.level, center.x, center.y), "돌아와 서면 다시 막는다")
