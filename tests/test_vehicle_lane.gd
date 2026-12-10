extends TestSuite
## 차선 (2026-12-10 사용자 결정): 현장으로 들어오는 차는 진행 방향 오른쪽 차로를 달리고(역주행 금지),
## 설 자리 바로 앞에서만 차로를 건너 선다. 이미 오른쪽 차로에 서는 차는 곧장 들어온다


func _sim() -> SimWorld:
	var sim := SimWorld.from_scenario(DEV_SCENARIO_PATH, false)
	sim.command.resources.clear_schedule()
	sim.step_ticks(1)
	return sim


## 차도 위에 멈춘 차 하나와 그 자리를 지나는 차도 단면 {v, center(차도 가운데 점), w(폭, 칸), right}
func _road_car(sim: SimWorld) -> Dictionary:
	var b := sim.building
	var lv := b.levels()[0]
	for v in sim.units.vehicles:
		if v.away or v.is_moving() or b.cell(lv, floori(v.pos.x), floori(v.pos.y)) != BuildingData.Cell.ROAD:
			continue
		var right := Vector2(-v.heading.y, v.heading.x)
		var lo := 0.0
		while b.cell(lv, floori((v.pos + right * (lo - 0.5)).x), floori((v.pos + right * (lo - 0.5)).y)) == BuildingData.Cell.ROAD:
			lo -= 0.5
		var hi := 0.0
		while b.cell(lv, floori((v.pos + right * (hi + 0.5)).x), floori((v.pos + right * (hi + 0.5)).y)) == BuildingData.Cell.ROAD:
			hi += 0.5
		var w := hi - lo + 0.5
		if w >= v.width_cells * 2.0:
			return {"v": v, "center": v.pos + right * ((lo + hi) * 0.5), "w": w, "right": right}
	return {}


func test_left_lane_spot_comes_in_right_lane() -> void:
	var sim := _sim()
	var r := _road_car(sim)
	assert_true(not r.is_empty(), "두 차로 차도 위에 선 차가 있다")
	if r.is_empty():
		return
	var v: Vehicle = r.v
	var right: Vector2 = r.right
	var heading := v.heading
	# 진행 방향 왼쪽 차로 가운데에 세운다 (예전에는 그 줄 그대로 지도 끝에서 곧장 = 역주행)
	var spot: Vector2 = r.center - right * (float(r.w) * 0.25)
	var res := sim.command.resources
	assert_true(res._lane_shift(spot, heading, v.width_cells) > 0.0, "왼쪽 차로 자리는 오른쪽 차로로 옮겨 들어온다")
	v.away = true
	assert_true(res.drive_back(v, spot, heading, sim.clock.tick), "들어온다")
	var center: Vector2 = r.center
	# 건너기 시작하는 점: 설 자리에서 차 길이(또는 꺾는 각도로 건너는 거리)만큼 앞
	var along_turn := (spot - v.goal).dot(heading)
	assert_true(not v.waypoints.is_empty() and along_turn >= v.length_cells - 0.01, "건너는 점을 거쳐 온다 (%.1f칸 앞에서 건넘)" % along_turn)
	var wrong := 0
	var right_side := 0
	for i in 2000:
		if not v.is_moving():
			break
		var ahead := (spot - v.pos).dot(heading)
		var side := (v.pos - center).dot(right)
		# 건너기 시작하기 전에는 오른쪽 차로
		if ahead > along_turn + 0.01:
			if side < 0.0:
				wrong += 1
			else:
				right_side += 1
		sim.step_ticks(1)
	assert_eq(wrong, 0, "건너기 전에 왼쪽 차로(역주행)를 달리지 않는다")
	assert_true(right_side > 0, "오른쪽 차로를 달려 왔다 (%d틱)" % right_side)
	assert_true(v.pos.distance_to(spot) < 0.05, "설 자리에 섰다")
	assert_true(v.heading.distance_to(heading) < 0.001, "선 뒤에는 원래 방향을 본다")


func test_right_lane_spot_drives_straight() -> void:
	var sim := _sim()
	var r := _road_car(sim)
	if r.is_empty():
		assert_true(false, "두 차로 차도 위에 선 차가 있다")
		return
	var v: Vehicle = r.v
	var spot: Vector2 = r.center + r.right * (float(r.w) * 0.25)
	assert_eq(sim.command.resources._lane_shift(spot, v.heading, v.width_cells), 0.0, "이미 오른쪽 차로면 옮기지 않는다")


func test_route_ends_with_heading() -> void:
	# 경유점 주행: 구간마다 그 쪽을 보고, 다 오면 정한 방향
	var v := Vehicle.new()
	v.pos = Vector2(0, 0)
	v.heading = Vector2.RIGHT
	v.speed_cells = 10.0
	v.drive_route([Vector2(10, 0), Vector2(20, 5)] as Array[Vector2], Vector2.RIGHT)
	v.step(0.5)
	assert_true(v.heading.distance_to(Vector2.RIGHT) < 0.001 and v.is_moving(), "첫 구간")
	v.step(0.7)
	assert_true(v.heading.y > 0.1, "둘째 구간은 비스듬히 (%s)" % v.heading)
	for i in 20:
		v.step(0.1)
	assert_true(not v.is_moving() and v.pos.distance_to(Vector2(20, 5)) < 0.001, "끝점에 선다")
	assert_true(v.heading.distance_to(Vector2.RIGHT) < 0.001, "끝나면 정한 방향")
