extends TestSuite
## 송풍기 운반 길 (2026-12-09 사용자: 운전원이 송풍기를 끌고 건물을 통과해 가던 버그):
## 운전원은 자기 차 → 송풍기 실린 차 → 문 앞까지 바깥 땅으로 둘러 가고, 돌아올 때도 바깥 길로 온다.


func _sim() -> SimWorld:
	var sim := SimWorld.from_scenario(DEV_SCENARIO_PATH)
	sim.command.resources.clear_schedule()
	sim.command.entry_order_required = false
	return sim


## 길을 0.25칸마다 짚어 모두 바깥 땅인가
func _outdoors(sim: SimWorld, route: PackedVector2Array, lv: int) -> bool:
	var total := VentSystem.route_length(route)
	var d := 0.0
	while d <= total:
		var p := VentSystem.route_at(route, d)
		if not sim.building.cell(lv, floori(p.x), floori(p.y)) in BuildingData.OUTDOOR:
			return false
		d += 0.25
	return true


func test_driver_walks_around_building() -> void:
	var sim := _sim()
	for d: Vector3i in [Vector3i(31, 12, 1), Vector3i(44, 19, 1)]:
		var door := sim.fire.opening_at(d)
		assert_true(door != null and door.room_b == Opening.OUTSIDE, "%s 바깥 문" % d)
		door.locked = false
		door.is_open = true
	sim.doors.sync_blocking()
	for d: Vector3i in [Vector3i(31, 12, 1), Vector3i(44, 19, 1)]:
		assert_true(sim.vent.order(-1, d, sim.pathfinder, sim.clock.tick), "송풍기 %s" % d)
		var f := sim.vent.latest()
		var path: PackedVector2Array = f.plan.path
		assert_true(path.size() >= 2, "끄는 길")
		assert_true(_outdoors(sim, path, 1), "%s: 끌고 가는 길은 바깥 땅으로만" % d)
		for walk: PackedVector2Array in f.plan.fetch:
			assert_true(_outdoors(sim, walk, 1), "%s: 꺼내러 가는 길도 바깥" % d)
		var straight := (f.plan.a as Vector2).distance_to(f.plan.b)
		assert_true(VentSystem.route_length(path) >= straight - 0.01, "둘러 가는 길은 직선보다 짧지 않다")
		# 운반 중 송풍기 자리도 그 길 위
		f.remain = f.total * (1.0 - (float(f.plan.p[0]) + float(f.plan.p[1])) * 0.5)
		var at := sim.vent.carried_pos(f)
		assert_true(sim.building.cell(1, floori(at.x), floori(at.y)) in BuildingData.OUTDOOR, "%s: 끌려가는 송풍기는 바깥에 (%s)" % [d, at])
		for i in 400:
			sim.step_ticks(10)
			if f.active():
				break
		assert_true(f.active(), "%s 가동" % d)
		var v := sim.units.get_vehicle(f.carriers[0])
		assert_eq(str(v.work.get("kind", "")), "fan_return", "운전원 복귀")
		assert_true(_outdoors(sim, v.work.route, 1), "%s: 돌아오는 길도 바깥" % d)
		for i in 400:
			sim.step_ticks(10)
			if v.work.is_empty():
				break
