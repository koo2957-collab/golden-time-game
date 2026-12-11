extends TestSuite
## 가까운 불 스스로 대응 (잔불 1번, 2026-12-10 사용자 결정): 물 찬 호스를 든 조가 쉬거나 잔불정리 중이면
## 3m(게임 설정값) 안에 물줄기가 닿는 불에 스스로 분무 방수하고 무전, 꺼지면 멈춘다. 지휘관이 맡긴 일이 있으면 하지 않는다

const PUMP := 0
## 조장을 세울 복도 칸 (dev_house_fire 1층 복도 x 16~26, y 12~13)
const STAND := Vector2(17.5, 13.5)


## 처음 불을 끈 집에서 진압1 1조가 STAND 에 물 찬 호스를 들고 서 있다
func _sim() -> SimWorld:
	var sim := SimWorld.from_scenario(DEV_SCENARIO_PATH, false)
	# 현관을 열어 둔다 (test_suppression 과 같게 — 펌프차에서 복도까지 호스 길)
	sim.fire.opening_at(Vector3i(31, 12, 1)).is_open = true
	sim.doors.sync_blocking()
	# 시나리오 불은 첫 틱에 붙는다: 한 틱 돌린 뒤 끈다
	sim.step_ticks(1)
	var grid := sim.fire.grid
	for i in grid.burning.duplicate():
		grid.apply_water(i, 1.0e6, 1.0, sim.fire.comps)
	for ff in sim.units.firefighters:
		ff.air_factor = 0.0
	var crew := sim.units.get_crew(0)
	crew.leader.pos = STAND
	crew.leader.prev_pos = STAND
	crew.partner.pos = STAND + Vector2(0, -1)
	crew.partner.prev_pos = crew.partner.pos
	# 펌프차에서 호스를 꺼내 이 자리까지 깔아 온 상태 (test_suppression 과 같게 — 방수 지시가 호스를 만든다), 방수는 잠근다
	sim.water.start_spray(0, Vector3i(22, 12, 1), HoseLine.Pattern.FOG, sim.clock.tick)
	fetch_hose(sim, 0)
	sim.water.stop_spray(0, sim.clock.tick)
	var h := sim.water.hose_of_crew(0)
	for i in 3000:
		if h.charged and not crew.leader.is_moving():
			break
		sim.step_ticks(1)
	return sim


## 조장에서 거리 d_min~d_max m 안의 같은 층 칸 가운데 불이 붙는 칸 하나에 불을 붙인다. 붙인 칸 (없으면 x = -1)
func _ignite_near(sim: SimWorld, d_min: float, d_max: float, need_reach := true) -> Vector3i:
	var grid := sim.fire.grid
	var lead := sim.units.get_crew(0).leader
	var cell_m := sim.building.cell_size_m
	for i in grid.cells_in_radius(lead.level, lead.pos, d_max / cell_m):
		var p := grid.cell_of(i)
		var d := lead.pos.distance_to(Vector2(p.x + 0.5, p.y + 0.5)) * cell_m
		if d < d_min or d > d_max or need_reach and not sim.water.reaches(lead.pos, lead.level, Vector2(p.x + 0.5, p.y + 0.5), HoseLine.Pattern.FOG):
			continue
		if grid.state[i] == FuelGrid.State.UNBURNED and grid.ignite(i, 0.5):
			return p
	return Vector3i(-1, -1, -1)


func _run_until(sim: SimWorld, type: String, ticks: int) -> bool:
	for i in ticks:
		sim.step_ticks(1)
		if not sim.events.of_type(type).is_empty():
			return true
	return false


func test_idle_crew_sprays_nearby_fire_and_stops() -> void:
	var sim := _sim()
	var h := sim.water.hose_of_crew(0)
	assert_true(h != null and h.charged and not h.flowing, "물 찬 호스를 들고 쉬는 조")
	var at := _ignite_near(sim, 1.0, 2.5)
	assert_true(at.x >= 0, "2m 남짓 앞에 불")
	if at.x < 0:
		return
	assert_true(_run_until(sim, "self_spray", 40), "1초 안팎에 스스로 방수 시작 (무전 보고 self_spray)")
	assert_true(h.flowing and h.pattern == HoseLine.Pattern.FOG, "분무로 쏜다")
	assert_true(sim.nearby_fire.active.has(0), "스스로 방수 중으로 적힌다")
	var from := sim.units.get_crew(0).leader.pos
	assert_true(_run_until(sim, "self_spray_done", 1800), "불이 꺼지면 멈춘다")
	assert_true(not h.flowing and not sim.nearby_fire.active.has(0), "방수 중지·스스로 방수 풀림")
	assert_true(sim.fire.grid.state[sim.fire.grid.index(at.z, at.x, at.y)] != FuelGrid.State.BURNING, "그 불은 꺼졌다")
	assert_true(sim.units.get_crew(0).leader.pos.distance_to(from) < 2.0, "불을 찾아 밀고 들어가지 않고 그 자리 부근에서 쏜다")


func test_far_fire_is_left_alone() -> void:
	var sim := _sim()
	var at := _ignite_near(sim, 3.6, 6.0, false)
	assert_true(at.x >= 0, "3.6m 넘게 떨어진 불")
	assert_true(not _run_until(sim, "self_spray", 100), "3m 밖의 불은 스스로 쏘지 않는다 (지휘관 몫)")


func test_withdrawing_crew_does_not_spray() -> void:
	var sim := _sim()
	sim.command.safety.withdraw_crew(sim.units.get_crew(0), sim.clock.tick)
	assert_true(sim.command.safety.withdrawing.has(0), "철수 중")
	_ignite_near(sim, 1.0, 2.5)
	assert_true(not _run_until(sim, "self_spray", 60), "철수 중인 조는 멈춰 쏘지 않는다")


func test_player_order_takes_over() -> void:
	var sim := _sim()
	_ignite_near(sim, 1.0, 2.5)
	assert_true(_run_until(sim, "self_spray", 40), "스스로 방수 시작")
	# 지휘관이 다른 곳을 겨누라고 지시: 스스로 방수는 풀리고 그 지시를 따른다
	sim.issue(EquipmentCommand.make("spray", [0] as Array[int], -1, HoseLine.Pattern.STRAIGHT, Vector3i(22, 12, 1)))
	sim.step_ticks(2)
	assert_true(not sim.nearby_fire.active.has(0), "지휘관 지시가 오면 스스로 방수는 풀린다")
	assert_eq(sim.water.hose_of_crew(0).target, Vector3i(22, 12, 1), "지휘관이 겨눈 곳")


func test_overhaul_crew_sprays_then_resumes() -> void:
	var sim := _sim()
	var lead := sim.units.get_crew(0).leader
	assert_true(sim.rekindle.order_overhaul(0, lead.cell3(), sim.clock.tick), "지금 선 복도 잔불정리")
	for i in 200:
		sim.step_ticks(1)
		if not lead.is_moving():
			break
	var remain0 := sim.rekindle.task_of_crew(0).remain
	_ignite_near(sim, 1.0, 2.5)
	assert_true(_run_until(sim, "self_spray", 40), "잔불정리 중에도 가까운 불에는 스스로 방수")
	assert_true(_run_until(sim, "self_spray_done", 1800), "꺼지면 멈춘다")
	var t := sim.rekindle.task_of_crew(0)
	assert_true(t != null or not sim.events.of_type("overhaul_done").is_empty(), "잔불정리는 이어진다 (끊기지 않는다)")
	if t != null:
		assert_true(t.remain < remain0, "잔불정리 시간이 흘렀다")
