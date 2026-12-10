extends TestSuite
## 운전원 급수 호스 동작 (2026-12-10 사용자 결정): 차에서 결합 → 한 번 굴려 빠르게 편다(1본 1.5초) → 깔린 호스를 따라 걷는다(1.2m/s)
## → 소화전 모래 빼기·결합·엶 → 호스를 따라 조작반으로 걸어 돌아온다 (물은 연 순간 나간다). 작업 총시간은 그대로.


func _house() -> SimWorld:
	var sim := SimWorld.from_scenario(DEV_SCENARIO_PATH, false)
	for c in sim.units.crews:
		c.leader.pos = Vector2(60, 2)
		c.leader.prev_pos = c.leader.pos
		if c.partner:
			c.partner.pos = Vector2(61, 2)
			c.partner.prev_pos = c.partner.pos
	return sim


func _layer(sim: SimWorld) -> Array:
	var sel := SelectionController.new()
	var layer := FloorLayer.new()
	layer.setup(sim, sel, IsoProjection.new())
	return [layer, sel]


func _free(nodes: Array) -> void:
	for n: Node in nodes:
		n.free()


## 소화전을 열면 바로 급수되고, 운전원은 거리 ÷ 1.2m/s 동안 호스를 따라 돌아온다 (그동안 '복귀')
func test_hydrant_then_walk_back() -> void:
	var sim := _house()
	var tanker := sim.units.vehicles[1]
	tanker.pos = Vector2(sim.building.hydrants[0]) + Vector2(0.5, 6.0)
	tanker.prev_pos = tanker.pos
	sim.water.connect_hydrant(tanker.id, 0, 0)
	var dist_m := float(tanker.work.dist_m)
	var total := float(tanker.work.total)
	sim.step_ticks(roundi((total + 0.5) / SimClock.TICK_DT))
	assert_eq(tanker.hydrant, 0, "소화전을 열면 바로 급수 (복귀 걸음을 기다리지 않는다)")
	assert_eq(str(tanker.work.get("kind", "")), "hose_return", "운전원은 호스를 따라 조작반으로 걸어 돌아온다")
	var back := float(tanker.work.total)
	assert_true(absf((back) - (maxf(1.0, dist_m / 1.2))) < 0.01, "돌아오는 시간 = 거리 ÷ 1.2m/s (%.1f초)" % back)
	assert_true(not tanker.on_job(), "복귀 걸음은 급수 '일'이 아니다 (도우러 온 조는 돌아간다)")
	sim.step_ticks(roundi((back + 0.5) / SimClock.TICK_DT))
	assert_true(tanker.work.is_empty(), "돌아오면 작업 끝")


## 작업 순서: 혼자면 차 결합 → 굴림 → 걸음 → 모래 빼기 → 결합 → 엶. 굴림 = 본 수 × 1.5초, 걸음 = 길이 ÷ 1.2, 끝 = 총시간
func test_plan_order_and_times() -> void:
	var sim := _house()
	var nodes := _layer(sim)
	var layer: FloorLayer = nodes[0]
	var plan := layer._driver_plan("hydrant", false, 120.0, 3, 24.0)
	var steps: Array = plan.driver
	var wheres: Array = steps.map(func(s: Array) -> String: return str(s[2]))
	assert_eq(wheres, ["at_a", "roll", "walk_fwd", "at_b", "at_b", "at_b"], "차 결합 → 굴림 → 걸음 → 소화전 (모래 빼기·결합·엶)")
	assert_eq(str(steps[steps.size() - 1][1]), "open", "마지막은 소화전 개방")
	assert_true(absf((float(steps[steps.size() - 1][0])) - (120.0)) < 0.01, "끝 = 작업 총시간 (그대로)")
	var roll: Vector2 = plan.roll
	assert_true(absf((roll.y - roll.x) - (4.5)) < 0.01, "3본 굴림 = 4.5초 (빠르게)")
	assert_true(absf((float(steps[2][0]) - float(steps[1][0])) - (20.0)) < 0.01, "24m 걷기 = 20초 (1.2m/s)")
	# 둘이면 운전원은 바로 굴리고, 차 옆 조장이 그동안 차 쪽 결합
	var pair := layer._driver_plan("hydrant", true, 60.0, 3, 24.0)
	assert_eq(str(pair.driver[0][2]), "roll", "둘이면 운전원은 바로 굴린다")
	assert_eq(str(pair.helper[0][1]), "cpl_mid", "차 옆 조장이 차 쪽 결합")
	# 물탱크차 → 펌프차: 결합 → 굴림 → 펌프차로 걸어가 결합 → 되돌아와 방수구를 연다
	var sup := layer._driver_plan("supply", false, 80.0, 2, 12.0)
	var sw: Array = sup.driver.map(func(s: Array) -> String: return str(s[2]))
	assert_eq(sw, ["at_a", "roll", "walk_fwd", "at_b", "walk_back", "at_a"], "물탱크차 급수 순서")
	# 짧은 작업이면 굴림·걸음을 줄여 결합할 틈을 남긴다
	var short := layer._driver_plan("hydrant", false, 10.0, 3, 60.0)
	assert_true(float(short.driver[2][0]) <= 10.0 * 0.85 + 0.01 + float(short.driver[0][0]), "굴림·걸음이 총시간을 넘지 않는다")
	_free(nodes)


## 굴리는 동안 호스 뭉치(원반)가 차에서 소화전 쪽으로 굴러가며 호스가 늘어난다. 다 편 뒤에는 원반이 없다
func test_roll_disc_moves_out() -> void:
	var sim := _house()
	var nodes := _layer(sim)
	var layer: FloorLayer = nodes[0]
	var tanker := sim.units.vehicles[1]
	tanker.pos = Vector2(sim.building.hydrants[0]) + Vector2(0.5, 6.0)
	tanker.prev_pos = tanker.pos
	sim.water.connect_hydrant(tanker.id, 0, 0)
	var total := float(tanker.work.total)
	# 굴림 시간대는 화면 계산(실제 호스 길)에서 받는다
	var roll: Vector2 = layer._driver_layout(tanker).roll
	var hy := Vector2(sim.building.hydrants[0]) + Vector2(0.5, 0.5)
	var at := func(t: float) -> Dictionary:
		tanker.work.remain = total - t
		return layer._driver_layout(tanker)
	var early: Dictionary = at.call(roll.x + (roll.y - roll.x) * 0.2)
	var late: Dictionary = at.call(roll.x + (roll.y - roll.x) * 0.8)
	assert_true(early.has("roll_disc") and late.has("roll_disc"), "굴리는 동안 호스 뭉치가 보인다")
	assert_true(Vector2(late.roll_disc.pos).distance_to(hy) < Vector2(early.roll_disc.pos).distance_to(hy), "뭉치가 소화전 쪽으로 굴러간다")
	assert_true(float(late.roll_disc.left) < float(early.roll_disc.left), "풀린 만큼 작아진다")
	var walking: Dictionary = at.call(roll.y + 0.5)
	assert_true(not walking.has("roll_disc") and walking.has("hose"), "다 편 뒤에는 호스만")
	assert_eq(str(walking.driver.anim), "walk", "편 뒤에는 호스를 따라 걷는다")
	_free(nodes)
