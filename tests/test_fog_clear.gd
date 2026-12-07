extends TestSuite
## 똑똑히 본 칸·방 (2026-12-07 사용자: 문을 열고 들어가 시야 안에 든 곳만 화염이 보여야 한다):
## 닫힌 유리창 너머로 보이는 칸은 '보이지만 똑똑히는 아님' — 화면이 불꽃 대신 빛만, 그 방은 연기 덮개로 가린다


func _sim() -> SimWorld:
	return SimWorld.from_scenario(DEV_SCENARIO_PATH, false)


func _place(sim: SimWorld, crew_id: int, at: Vector2) -> void:
	var c := sim.units.get_crew(crew_id)
	for i in c.members().size():
		var ff := c.members()[i]
		ff.pos = at + Vector2(i * 0.6, 0)
		ff.prev_pos = ff.pos
		ff.level = 1
		ff.aboard = false
		ff.path.clear()


func test_glass_view_is_not_clear_until_someone_goes_in() -> void:
	var sim := _sim()
	sim.step_ticks(30)
	var p := sim.perception
	var room := sim.fire.compartment_at(1, 25, 17)
	assert_true(p.is_visible(1, 25, 17), "창으로 밖에서 들여다보임")
	assert_true(not p.is_clear(1, 25, 17), "닫힌 유리창 너머는 똑똑히 본 것이 아님")
	assert_true(not p.room_known(room), "유리 너머로만 본 방은 모르는 방 (연기 덮개)")
	assert_true(p.is_clear(1, 5, 23), "건물 밖은 늘 똑똑히")
	_place(sim, 2, Vector2(25.5, 17.5))
	sim.step_ticks(3)
	assert_true(p.is_clear(1, 25, 17), "대원이 들어가면 똑똑히")
	assert_true(p.room_known(room), "들어가 본 방")
	_place(sim, 2, Vector2(5.5, 23.5))
	sim.step_ticks(3)
	assert_true(p.room_known(room), "나와도 본 방으로 남음")
	assert_true(not p.is_clear(1, 25, 17), "지금은 다시 유리 너머")
	assert_eq(p.seen_clear[sim.fire.grid.index(1, 25, 17)], 0, "마지막 본 것은 유리 너머 (기억 속 불꽃도 빛만)")


func test_fog_off_everything_clear() -> void:
	var sim := _sim()
	sim.perception.enabled = false
	sim.step_ticks(3)
	var room := sim.fire.compartment_at(1, 25, 12)
	assert_true(sim.perception.is_clear(1, 25, 12) and sim.perception.room_known(room), "정보 안개를 끄면(F10) 모두 보임")
