extends TestSuite
## 전기 차단 (SOP 200-3.2.1 선착대장 전기·가스·위험물 차단, 206-2.7 전원 차단 확인 전 전기설비 주수 금지 — 2026-12-08 B4)
## 창고 스테이지(3-3): 서쪽 외벽 수배전반(주 차단기), 랙 3 옆 동력 분전반

const SCENARIO := "res://data/scenarios/stage3_3_warehouse.json"


func _sim() -> SimWorld:
	var sim := SimWorld.from_scenario(SCENARIO, false)
	sim.command.resources.clear_schedule()
	return sim


func test_scenario_has_power() -> void:
	var sim := _sim()
	assert_true(sim.power.has_power() and sim.power.live, "창고는 전기가 통하는 채로 시작")
	assert_true(not sim.power.known(sim.command.survey), "둘러보기 전에는 모른다")
	var other := SimWorld.from_scenario(DEV_SCENARIO_PATH)
	assert_true(not other.power.has_power(), "전기설비가 없는 시나리오는 해당 없음")


func test_face_info_asks_power_card() -> void:
	var sim := _sim()
	sim.command.survey._see_face("B", sim.clock.tick)
	assert_true(sim.power.known(sim.command.survey), "B면 정보로 전기 위험을 안다")
	sim.step_ticks(5)
	var ids: Array[String] = []
	for c in sim.cards.queue:
		ids.append(c.id)
	assert_true("POWER-01" in ids, "전기설비 질문 카드가 뜬다 (%s)" % ", ".join(ids))


func test_crew_cuts_power_at_panel() -> void:
	var sim := _sim()
	var crew: Crew = sim.units.crews[0]
	for ff in crew.members():
		ff.aboard = false
	assert_true(sim.power.order_off(crew.id, sim.clock.tick), "분전반으로 보낸다")
	for i in 3000:
		sim.step_ticks(1)
		sim.cards.queue.clear()
		if not sim.power.live:
			break
	assert_true(not sim.power.live, "가서 차단기를 내린다")
	assert_true(not sim.events.of_type("power_shutoff").is_empty(), "차단 무전")
	var ev := Evaluator.new()
	ev.sim = sim
	ev._params = {"good_s": 300, "bad_s": 900}
	var row: Dictionary = ev._check_power()
	assert_true(not row.is_empty() and float(row.score) > 0.5, "차단하면 평가 점수 (%s)" % row.get("detail", ""))


func test_spray_near_live_facility_is_shock_risk() -> void:
	var sim := _sim()
	var crew: Crew = sim.units.crews[0]
	var h := HoseLine.new()
	h.crew_id = crew.id
	h.spraying = true
	h.impact = Vector2(sim.power.facility.x + 0.5, sim.power.facility.y + 1.5)
	h.aim = h.impact
	crew.leader.level = sim.power.facility.z
	sim.power.step(0.1, sim.clock.tick, [h])
	assert_eq(sim.events.of_type("shock_risk").size(), 1, "통전 중 설비 곁에 주수 → 감전 위험")
	sim.power.step(0.1, sim.clock.tick, [h])
	assert_eq(sim.events.of_type("shock_risk").size(), 1, "같은 조는 한 번만 알린다")
	var ev := Evaluator.new()
	ev.sim = sim
	ev._params = {"good_s": 300, "bad_s": 900}
	assert_eq(float(ev._check_power().score), 0.0, "통전 설비 주수는 0점")
	# 차단 뒤에는 위험 없음
	var sim2 := _sim()
	sim2.power.cut_by_relay(sim2.clock.tick)
	var h2 := HoseLine.new()
	h2.crew_id = sim2.units.crews[0].id
	h2.spraying = true
	h2.impact = h.impact
	h2.aim = h.impact
	sim2.power.step(0.1, sim2.clock.tick, [h2])
	assert_true(sim2.events.of_type("shock_risk").is_empty(), "차단 뒤 주수는 괜찮다")


func test_relay_request_cuts_power() -> void:
	var sim := _sim()
	sim.relay_request(true, sim.clock.tick)
	assert_true(not sim.power.live, "관계자 조치 요청(한전·관계인)으로 차단")
