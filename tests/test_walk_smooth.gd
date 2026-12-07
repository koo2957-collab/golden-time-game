extends TestSuite
## 대원 걸음 다듬기 (2026-12-08 자율 진행 — 사용자: 대원들의 움직임)
## - 꺾는 칸에서는 칸 중심을 조금 앞두고 다음 칸으로 튼다 (모서리 둥글게, firefighter.json corner_cut_m)
## - 마지막 칸·계단은 그대로 중심까지 간다
## - 조장이 돌아서 조원 쪽으로 오는 길이면 조원은 조장 자리까지 갔다 돌아 나오지 않고 곁의 길 칸에서 줄에 낀다


func test_corner_is_rounded_but_goal_exact() -> void:
	var ff := Firefighter.new()
	ff.pos = Vector2(0.5, 0.5)
	ff.level = 1
	# (0,0) → (3,0) → (3,3): (3,0) 에서 꺾는다
	var path: Array[Vector3i] = [Vector3i(1, 0, 1), Vector3i(2, 0, 1), Vector3i(3, 0, 1), Vector3i(3, 1, 1), Vector3i(3, 2, 1), Vector3i(3, 3, 1)]
	ff.set_path(path)
	var corner := Vector2(3.5, 0.5)
	var nearest := 99.0
	for i in 200:
		ff.step(0.05, 2.0, 0.3)
		nearest = minf(nearest, ff.pos.distance_to(corner))
		if not ff.is_moving():
			break
	assert_true(nearest > 0.05, "꺾는 칸의 중심을 밟지 않고 돈다 (가장 가까이 %.2f칸)" % nearest)
	assert_true(ff.pos.distance_to(Vector2(3.5, 3.5)) < 0.001, "마지막 칸은 중심까지 (%s)" % ff.pos)


func test_no_cut_keeps_old_walk() -> void:
	var ff := Firefighter.new()
	ff.pos = Vector2(0.5, 0.5)
	ff.level = 1
	ff.set_path([Vector3i(1, 0, 1), Vector3i(1, 1, 1)] as Array[Vector3i])
	var touched := false
	for i in 100:
		ff.step(0.02, 2.0)
		if ff.pos.distance_to(Vector2(1.5, 0.5)) < 0.001:
			touched = true
	assert_true(touched, "corner_cut 0 이면 칸 중심을 지난다 (예전 걸음)")


func test_member_joins_line_without_u_turn() -> void:
	var sim := SimWorld.from_scenario(DEV_SCENARIO_PATH)
	var crew: Crew = null
	for c in sim.units.crews:
		if c.list.size() >= 2:
			crew = c
			break
	assert_true(crew != null, "두 명 이상인 조")
	var lead: Firefighter = crew.leader
	var mate: Firefighter = crew.list[1]
	# 조장 동쪽 4칸에 조원이 서 있고, 조장은 동쪽으로 10칸 간다 → 조원은 조장 자리(서쪽)로 되돌아가지 않는다
	var y := floori(lead.pos.y)
	var x0 := floori(lead.pos.x)
	mate.pos = Vector2(x0 + 4.5, y + 0.5)
	mate.level = lead.level
	var lead_path: Array[Vector3i] = []
	for k in 11:
		lead_path.append(Vector3i(x0 + k, y, lead.level))
	sim.units.route_along(crew, lead_path, sim.pathfinder)
	assert_true(mate.is_moving(), "조원도 움직인다")
	var west_most := mate.pos.x
	for i in 400:
		mate.step(0.05, 2.0, 0.3)
		west_most = minf(west_most, mate.pos.x)
		if not mate.is_moving():
			break
	assert_true(west_most > x0 + 3.4, "조장 자리로 되돌아가지 않는다 (가장 서쪽 %.2f, 조장 %d)" % [west_most, x0])
