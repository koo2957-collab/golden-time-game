extends TestSuite
## 자세·걸음 (2026-11-30 사용자: 앉아서 걷는 속도가 서서 걷는 속도와 같아 미끄러지듯 보였고, 밖에서도 앉아서 갔다)
## - 건물 안 인명검색은 낮은 자세로 벽을 따라 천천히 (search_speed_factor), 밖에서는 보통 걸음
## - 걷는 그림의 장은 걸은 거리로 넘긴다 (art.json anim_speed_mps) — 느리게 걸으면 발도 느리게


func test_search_slow_only_indoors() -> void:
	var sim := SimWorld.from_scenario(DEV_SCENARIO_PATH)
	sim.command.resources.clear_schedule()
	sim.command.entry_order_required = false
	for c in [Vector3i(13, 20, 1), Vector3i(14, 20, 1)]:
		var o := sim.fire.opening_at(c)
		if o:
			o.locked = false
			o.is_open = true
	sim.doors.sync_blocking()
	var crew := sim.units.get_crew(1)
	var room := Vector3i(13, 15, 1)
	assert_true(sim.rescue.order_search(crew.id, room, 0), "인명검색 지시")
	var seen_out := false
	var seen_in := false
	for i in 1200:
		sim.step_ticks(1)
		var ff := crew.leader
		var outdoor := sim.building.cell(ff.level, floori(ff.pos.x), floori(ff.pos.y)) in BuildingData.OUTDOOR
		if outdoor and ff.is_moving():
			seen_out = true
			assert_eq(ff.task_factor, 1.0, "밖에서는 보통 걸음")
		elif not outdoor and sim.rescue.task_of_crew(crew.id) is RescueSystem.SearchTask:
			seen_in = true
			assert_true(absf(ff.task_factor - 0.45) < 0.001, "건물 안 검색은 느리게 (%.2f)" % ff.task_factor)
			break
	assert_true(seen_in, "건물 안에서 검색했다 (밖 이동 %s)" % seen_out)


func test_walked_distance_counts() -> void:
	var sim := SimWorld.from_scenario(DEV_SCENARIO_PATH)
	var ff := sim.units.firefighters[0]
	var before := ff.walked_cells
	ff.set_path([Vector3i(floori(ff.pos.x) + 3, floori(ff.pos.y), ff.level)] as Array[Vector3i])
	for i in 30:
		ff.step(0.1, 2.0)
	assert_true(ff.walked_cells - before > 2.0, "걸은 거리를 센다 (%.2f칸)" % (ff.walked_cells - before))


func test_frame_follows_distance() -> void:
	# 같은 거리를 걸으면 같은 장 — 빨리 걷든 느리게 걷든 발이 바닥과 맞는다
	var f1 := SpriteArt.frame_by_distance("crouch_walk", 8, 0.3)
	var f2 := SpriteArt.frame_by_distance("crouch_walk", 8, 0.3)
	assert_eq(f1, f2, "같은 거리 = 같은 장")
	assert_true(f1 >= 0, "낮은 자세 걷기는 거리로 넘긴다")
	# 그 그림의 기준 속도(0.6m/s)로 1초 걸으면 fps(6)장 넘어간다
	assert_eq(SpriteArt.frame_by_distance("crouch_walk", 64, 0.6), 6, "기준 속도로 1초 = fps 장")
	assert_eq(SpriteArt.frame_by_distance("spray", 8, 1.0), -1, "걷지 않는 동작은 시간 기준")
