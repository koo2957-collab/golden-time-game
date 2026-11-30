extends TestSuite
## 요구조자 발견 (2026-11-30 사용자: 검색하다가 대원 앞 몇 m 시야가 확보될 때만 — 처음부터 위치를 알면 안 된다)
## - 육안은 victim_sight_m(4m) 안, 숨은 아이(침대 옆·밑)는 victim_touch_m(1.5m) 안까지 와야
## - 벽 너머 소리는 '그 방 쪽에서 소리'(heard_rooms)만 — 위치·모습은 모른다

const TUTORIAL := "res://data/scenarios/tutorial_basics.json"


func _put(sim: SimWorld, crew_id: int, at: Vector2) -> void:
	var c := sim.units.get_crew(crew_id)
	for i in c.members().size():
		var ff := c.members()[i]
		ff.aboard = false
		ff.level = 1
		ff.prev_level = 1
		ff.pos = at + Vector2(i * 0.3, 0)
		ff.prev_pos = ff.pos
		ff.path.clear()


func test_tutorial_child_hidden_by_bed() -> void:
	var sim := SimWorld.from_scenario(TUTORIAL)
	var v: Victim = sim.rescue.victims[0]
	assert_true(v.hidden, "튜토리얼 아이는 침대 곁에 숨어 있다 (%s)" % v.hide_place)
	assert_true(v.hide_place.begins_with("침대"), "숨은 곳 이름 (%s)" % v.hide_place)


func test_doorway_does_not_find_hidden_child() -> void:
	var sim := SimWorld.from_scenario(TUTORIAL)
	var v: Victim = sim.rescue.victims[0]
	# 방1 문 앞(아이에서 3m 남짓)에 서 있으면 연기가 없어도 찾지 못한다
	_put(sim, 1, v.pos + Vector2(-5.0, -3.5))
	for i in 30:
		sim.step_ticks(1)
	assert_true(not v.discovered, "문 앞에서 방을 훑어서는 숨은 아이를 못 찾는다")
	# 아이 곁(1m)까지 오면 찾는다
	_put(sim, 1, v.pos + Vector2(-1.5, 0.0))
	for i in 10:
		sim.step_ticks(1)
	assert_true(v.discovered, "곁까지 와서 더듬어 찾는다")
	var found: Array = sim.events.of_type("victim_found")
	assert_true(not found.is_empty() and str(found[-1].how).begins_with("검색"), "발견 방식 = 검색 (%s)" % (found[-1].how if not found.is_empty() else ""))


func test_lying_victim_needs_close_sight() -> void:
	var sim := SimWorld.from_scenario(TUTORIAL)
	var v: Victim = sim.rescue.victims[0]
	v.hidden = false
	# 6m 떨어진 같은 방: 보여도 너무 멀다
	_put(sim, 1, v.pos + Vector2(-12.0, 0.0))
	for i in 10:
		sim.step_ticks(1)
	assert_true(not v.discovered or sim.rescue._sight_cells * sim.building.cell_size_m > 6.0, "멀리서는 쓰러진 사람을 못 본다")


func test_voice_through_wall_gives_room_only() -> void:
	var sim := SimWorld.from_scenario(TUTORIAL)
	var v: Victim = sim.rescue.victims[0]
	v.hidden = false
	# 벽 너머(북쪽 복도) 2m — 소리는 들리지만 위치는 모른다
	var room := sim.fire.compartment_at(1, floori(v.pos.x), floori(v.pos.y))
	var spot := Vector2(v.pos.x, float(room.rect.position.y) - 1.5)
	_put(sim, 1, spot)
	for i in 10:
		sim.step_ticks(1)
	if sim.fire.compartment_at(1, floori(spot.x), floori(spot.y)) == room:
		return  # 도면이 바뀌어 그 자리가 같은 방이면 건너뛴다
	assert_true(not v.discovered, "벽 너머 소리로는 위치를 모른다")
	assert_true(sim.rescue.heard_rooms.has(room.id), "그 방 쪽에서 소리 (방 표시)")
	assert_eq(sim.events.of_type("victim_heard").size(), 1, "소리 무전 한 번")
