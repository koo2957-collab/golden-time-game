extends TestSuite
## M5b: 후착대 도착·대기1단계·투입 (SOP 103-2.1), 지원 요청 (103-1.2), 통솔범위·단위대 (105), 작전망 (107-3.2)


## 후착대를 바로(0초) 도착하게 바꾼 시나리오
func _org_sim(keys: Array[String] = ["pump2"]) -> SimWorld:
	var sim := SimWorld.from_scenario(DEV_SCENARIO_PATH)
	var res := sim.command.resources
	res.clear_schedule()
	for k in keys:
		res.schedule(k, 0)
	return sim


func _squad(sim: SimWorld, key: String) -> Squad:
	return sim.units.squad_by_key(key)


## 조건이 맞을 때까지 진행 (최대 max_s초). 맞으면 true
func _until(sim: SimWorld, cond: Callable, max_s := 60.0) -> bool:
	for i in roundi(max_s / SimClock.TICK_DT):
		if cond.call():
			return true
		sim.step_ticks(1)
	return cond.call()


## keys 출동대가 모두 대기1단계에 설 때까지 진행. 선 출동대 id (시간 안에 못 서면 빈 배열)
func _until_staged(sim: SimWorld, keys: Array[String], max_s := 60.0) -> Array[int]:
	for i in roundi(max_s / SimClock.TICK_DT):
		var ids: Array[int] = []
		for k in keys:
			var s := _squad(sim, k)
			if s and sim.command.resources.is_staged(s.id):
				ids.append(s.id)
		if ids.size() == keys.size():
			return ids
		sim.step_ticks(1)
	return []


func _radio_texts(sim: SimWorld, radio: Radio) -> Array[String]:
	var out: Array[String] = []
	for m in radio.history:
		out.append(m.text())
	return out


func _any_begins(texts: Array[String], prefix: String) -> bool:
	for t in texts:
		if t.begins_with(prefix):
			return true
	return false


func test_scenario_arrivals_are_scheduled() -> void:
	var sim := SimWorld.from_scenario(DEV_SCENARIO_PATH)
	var names: Array[String] = []
	for u in sim.command.resources.upcoming(0):
		names.append("%s@%d" % [u.name, roundi(u.eta_s)])
	assert_eq(names, ["진압2@180", "진압3@300"] as Array[String], "시나리오 도착표")
	assert_eq(sim.units.squads.size(), 2, "처음에는 선착대만 현장에")
	var off := SimWorld.from_scenario(DEV_SCENARIO_PATH, false)
	assert_true(off.command.resources.upcoming(0).is_empty(), "지휘 규칙을 끄면 후착대도 오지 않는다")


func test_reinforcement_drives_in_and_stages() -> void:
	var sim := _org_sim()
	var res := sim.command.resources
	sim.step_ticks(1)
	var squad := _squad(sim, "pump2")
	assert_true(squad != null, "도착 시각이 되면 출동대가 생긴다")
	assert_true(res.is_en_route(squad.id), "처음에는 접근 중")
	var v := sim.units.vehicles_of_squad(squad.id)[0]
	assert_true(v.pos.x > sim.building.width, "차량은 지도 동쪽 밖에서 들어온다")
	assert_true(squad.crews.is_empty(), "차량이 서기 전에는 조가 내리지 않는다")
	assert_true(_until(sim, func() -> bool: return res.is_staged(squad.id), 30.0), "대기1단계 장소에 선다")
	# 대기1단계 = 동쪽 길 건너 공터 첫 줄 (2026-12-09, 시나리오 staging.lanes[0])
	var lane: Dictionary = sim.scenario.staging.lanes[0]
	assert_true(absf(v.pos.x - v.length_cells * 0.5 - float(lane.x_min)) < 0.01 and absf(v.pos.y - (float(lane.y) + 0.5)) < 0.01,
		"첫 차량은 첫 줄 맨 앞에 선다 (결과: %s)" % v.pos)
	assert_eq(squad.crews.size(), 2, "조 2개가 내린다")
	for c in squad.crews:
		for ff in c.members():
			assert_true(sim.building.cell(1, floori(ff.pos.x), floori(ff.pos.y)) in BuildingData.OUTDOOR, "대원은 차량 옆 바깥에")
			assert_true(not v.contains(ff.pos), "차체 안에 서지 않는다")
			assert_true(ff.air_l > 0.0, "공기호흡기 충전")
	assert_eq(sim.events.of_type("squad_staged").size(), 1, "도착 보고 사건")
	_until(sim, func() -> bool: return not sim.command.radio.busy(), 30.0)
	var texts := _radio_texts(sim, sim.command.radio)
	assert_true(_any_begins(texts, "현장지휘관, 진압2. 대기1단계 장소 도착"), "출동대명·인원·위치 무전 보고 (%s)" % [texts])


func test_staged_squad_needs_commit_radio() -> void:
	var sim := _org_sim()
	var res := sim.command.resources
	var squad := sim.units.squads[_until_staged(sim, ["pump2"] as Array[String])[0]]
	_until(sim, func() -> bool: return not sim.command.radio.busy(), 30.0)
	var crew := squad.crews[0]
	var start := crew.leader.pos
	sim.issue(MoveCommand.new([crew.id], Vector3i(40, 26, 1)))
	sim.step_ticks(5)
	assert_true(sim.command.commit_pending(squad.id), "투입 무전 송신 중")
	assert_true(crew.leader.pos.distance_to(start) < 0.01, "투입 무전이 전달되기 전에는 움직이지 않는다")
	assert_true(_until(sim, func() -> bool: return not res.is_staged(squad.id), 30.0), "투입 무전 후 대기 해제")
	sim.step_ticks(30)
	assert_true(crew.leader.pos.distance_to(start) > 1.0, "미뤄 둔 이동 명령 실행")
	assert_eq(sim.events.of_type("squad_committed").size(), 1, "투입 기록")
	var texts := _radio_texts(sim, sim.command.radio)
	assert_true(_any_begins(texts, "진압2, 현장지휘관. 대기 해제, 현장 투입하라."), "투입 무전 (%s)" % [texts])


func test_order_to_en_route_squad_is_dropped() -> void:
	var sim := _org_sim()
	sim.step_ticks(1)
	var squad := _squad(sim, "pump2")
	var v := sim.units.vehicles_of_squad(squad.id)[0]
	sim.issue(EquipmentCommand.make("vehicle_move", [], v.id, -1, Vector3i(20, 36, 1)))
	sim.step_ticks(1)
	assert_eq(sim.events.of_type("order_en_route").size(), 1, "도착 전 명령은 받지 않는다")
	assert_true(not sim.command.commit_pending(squad.id), "투입 무전도 없음")


func test_staging_full_waits() -> void:
	# 차로 두 개에 펌프차 5대(각 14칸)·물탱크차 1대를 다 세울 수 없다
	var sim := _org_sim(["pump2", "pump3", "pump4", "rescue2", "pump5"] as Array[String])
	var res := sim.command.resources
	sim.step_ticks(300)
	assert_true(sim.events.of_type("staging_full").size() >= 1, "자리가 없으면 진입로에서 대기")
	assert_true(not res.upcoming(sim.clock.tick).is_empty(), "들어오지 못한 출동대는 도착 예정에 남는다")
	for a in sim.units.vehicles:
		for b in sim.units.vehicles:
			if a != b:
				assert_true(Geometry2D.intersect_polygons(a.footprint(), b.footprint()).is_empty(), "차량끼리 겹치지 않는다")


func test_support_request() -> void:
	var sim := _org_sim([] as Array[String])
	var res := sim.command.resources
	sim.issue(CommandOrder.make("support", [], 0, Vector3i.ZERO, {"level": "추가 출동대 요청"}))
	sim.step_ticks(1)
	assert_true(res.upcoming(sim.clock.tick).is_empty(), "무전이 전달되기 전에는 출동하지 않는다")
	_until(sim, func() -> bool: return not sim.command.radio.busy(), 30.0)
	var names: Array[String] = []
	for u in res.upcoming(sim.clock.tick):
		names.append(u.name)
	assert_eq(names, ["진압4", "구조2"] as Array[String], "지원 출동대")
	assert_eq(res.support_level, "추가 출동대 요청", "요청 수준 기록")
	# 대응 1단계로 올리면 아직 부르지 않은 출동대만 더 온다
	sim.issue(CommandOrder.make("support", [], 0, Vector3i.ZERO, {"level": "대응 1단계 발령"}))
	sim.step_ticks(1)
	_until(sim, func() -> bool: return not sim.command.radio.busy(), 30.0)
	assert_eq(res.upcoming(sim.clock.tick).size(), 3, "진압5 추가")
	assert_eq(sim.events.of_type("squad_dispatched").size(), 2, "출동 기록")


func test_support_from_initial_report() -> void:
	var sim := _org_sim([] as Array[String])
	var answers := {
		"fire": "연기만 확인", "victims": "있음", "use": "단독주택", "floors": "2층",
		"structure": "벽돌조", "hazards": [], "activities": ["인명검색"],
		"strategy": CommandSystem.Strategy.OFFENSIVE, "support": "추가 출동대 요청", "access": "진입 가능, 회차 불가",
	}
	sim.issue(CommandOrder.make("declare", [], 0, Vector3i.ZERO, answers))
	_until(sim, func() -> bool: return sim.command.declared(), 60.0)
	assert_eq(sim.command.resources.upcoming(sim.clock.tick).size(), 2, "최초 상황보고 ⑧ 지원 요청으로 출동")
	assert_eq(sim.command.arrived_text(), "진압1·구조1", "① 도착 출동대는 현장에 있는 출동대만")


func test_span_of_control_delay_and_division() -> void:
	var sim := _org_sim(["pump2", "pump3"] as Array[String])
	var cmd := sim.command
	cmd.org.span_ideal = 3  # 출동대 4개로 초과 상황을 만든다
	var ids := _until_staged(sim, ["pump2", "pump3"] as Array[String])
	assert_eq(ids.size(), 2, "두 출동대 모두 대기")
	var p2 := ids[0]
	var p3 := ids[1]
	assert_eq(cmd.direct_count(), 4, "직접 지휘 = 선착 2 + 대기 2")
	assert_eq(sim.events.of_type("span_warning").size(), 1, "통솔범위 경고")
	_until(sim, func() -> bool: return not cmd.radio.busy(), 60.0)
	var crew := sim.units.get_crew(0)
	sim.issue(MoveCommand.new([crew.id], Vector3i(4, 24, 1)))
	sim.step_ticks(2)
	assert_eq(cmd.held_count(), 1, "통솔범위를 넘으면 명령이 늦게 실행된다")
	sim.step_ticks(roundi(cmd.org.delay_per_excess_s / SimClock.TICK_DT))
	assert_eq(cmd.held_count(), 0, "지연 (%.0f초) 뒤 실행" % cmd.org.delay_per_excess_s)
	assert_true(not crew.leader.path.is_empty() or crew.leader.pos.distance_to(Vector2(10.5, 23.5)) > 0.5, "이동 시작")
	# 진압2 대장을 A면 지휘관으로, 진압3을 소속으로
	sim.issue(CommandOrder.make("division", [p3], p2, Vector3i.ZERO, {"name": "A면"}))
	_until(sim, func() -> bool: return cmd.org.division_named("A면") != null, 60.0)
	assert_eq(cmd.direct_count(), 3, "단위대는 하나로 센다")
	assert_eq(sim.events.of_type("division_set").size(), 1, "단위대 지정 기록")
	_until(sim, func() -> bool: return not cmd.radio.busy(), 60.0)
	sim.issue(MoveCommand.new([crew.id], Vector3i(6, 24, 1)))
	sim.step_ticks(2)
	assert_eq(cmd.held_count(), 0, "적정 이하로 줄면 지연 없음")
	assert_true(cmd.org.delayed_orders == 1, "지연된 명령 수 기록")


func test_division_radio_channel() -> void:
	var sim := _org_sim(["pump2"] as Array[String])
	var cmd := sim.command
	var p2 := _until_staged(sim, ["pump2"] as Array[String])[0]
	sim.issue(CommandOrder.make("division", [0], p2, Vector3i.ZERO, {"name": "D면"}))
	_until(sim, func() -> bool: return cmd.org.division_named("D면") != null, 60.0)
	_until(sim, func() -> bool: return not cmd.radio.busy(), 60.0)
	var d := cmd.org.division_named("D면")
	assert_eq(d.squads, [p2, 0] as Array[int], "단위지휘관 출동대 + 소속 출동대")
	var before := cmd.radio.history.size()
	sim.events.add(sim.clock.tick, "door_forced", {"room": "현관", "crew": "진압1 1조"})
	sim.events.add(sim.clock.tick, "air_alarm", {"crew": "진압1 2조"})
	sim.step_ticks(1)
	_until(sim, func() -> bool: return not cmd.radio.busy() and not d.radio.busy(), 60.0)
	var op := _radio_texts(sim, d.radio)
	assert_true(_any_begins(op, "D면 지휘관, 진압1 1조. 잠긴 문 파괴"), "일반 보고는 작전망으로 단위지휘관에게 (%s)" % [op])
	var main := _radio_texts(sim, cmd.radio).slice(before)
	assert_true(_any_begins(main, "현장지휘관, 진압1 2조. 공기호흡기 경보"), "대원 안전 보고는 지휘망으로 (%s)" % [main])
	assert_true(not _any_begins(main, "현장지휘관, 진압1 1조. 잠긴 문"), "지휘망에는 일반 보고가 없다")
	# 전략 전파: 단위대는 단위지휘관이 한 번만 응답한다
	before = cmd.radio.history.size()
	sim.issue(CommandOrder.make("strategy", [], CommandSystem.Strategy.COMBINED))
	sim.step_ticks(1)
	_until(sim, func() -> bool: return not cmd.radio.busy(), 60.0)
	var acks := _radio_texts(sim, cmd.radio).slice(before + 1)
	assert_eq(acks.size(), 2, "응답 2건: D면 지휘관 + 구조1 (%s)" % [acks])
	assert_true(_any_begins(acks, "현장지휘관, D면 지휘관."), "단위지휘관 응답")
	# 해제
	sim.issue(CommandOrder.make("division_clear", [], 0, Vector3i.ZERO, {"name": "D면"}))
	_until(sim, func() -> bool: return cmd.org.division_named("D면") == null, 60.0)
	assert_eq(cmd.direct_count(), 3, "해제하면 다시 직접 지휘")


## 2착 안전센터는 대기1단계에 들지 않는다 (SOP 103-2.1 — 선착대 = 선착·2착 안전센터 + 1착 구조대, 2026-11-27)
func test_second_due_skips_staging() -> void:
	var data: Dictionary = JsonData.load_file(DEV_SCENARIO_PATH)
	assert_true(bool((data.arrivals as Array)[0].get("second_due", false)), "시나리오 도착표 첫 줄(진압2) = 2착 안전센터")
	var sim := SimWorld.from_scenario(DEV_SCENARIO_PATH)
	var res := sim.command.resources
	res.clear_schedule()
	res.schedule("pump2", 0, "후착", true)
	res.schedule("pump3", 0)
	assert_true(_until(sim, func() -> bool: return sim.events.of_type("squad_staged").size() >= 2, 60.0), "두 출동대 도착")
	var p2 := _squad(sim, "pump2")
	var p3 := _squad(sim, "pump3")
	assert_eq([res.is_staged(p2.id), res.on_scene(p2.id), res.is_staged(p3.id)], [false, true, true], "2착은 바로 현장 활동, 3착부터 대기1단계")
	_until(sim, func() -> bool: return not sim.command.radio.busy(), 60.0)
	var texts := _radio_texts(sim, sim.command.radio)
	assert_true(_any_begins(texts, "현장지휘관, 진압2. 현장 도착, 2착"), "2착 도착 보고 (%s)" % [texts])
	assert_true(_any_begins(texts, "현장지휘관, 진압3. 대기1단계 장소 도착"), "3착은 대기1단계 보고")
	# 2착은 투입 무전 없이 바로 명령을 받는다
	var crew := p2.crews[0]
	var start := crew.leader.pos
	sim.issue(MoveCommand.new([crew.id], Vector3i(40, 26, 1)))
	sim.step_ticks(20)
	assert_true(crew.leader.pos.distance_to(start) > 0.2 or crew.leader.is_moving(), "2착은 명령하면 바로 움직인다")
	assert_eq(sim.events.of_type("squad_committed").filter(func(e: Dictionary) -> bool: return e.squad == p2.name).size(), 0, "투입 무전(대기 해제)이 필요 없다")


## 후착대 운전원은 도착 즉시 소화전을 점령한다 (SOP 200-3.1.2.2, 2026-11-27)
func test_late_driver_takes_hydrant() -> void:
	var sim := _org_sim(["pump2"] as Array[String])
	var squad := sim.units.squads[_until_staged(sim, ["pump2"] as Array[String])[0]]
	var v := sim.units.vehicles_of_squad(squad.id)[0]
	assert_eq(sim.events.of_type("driver_hydrant").size(), 1, "도착하면 운전원이 소화전 점령에 나선다")
	assert_true(_until(sim, func() -> bool: return v.hydrant >= 0, 240.0), "지시 없이 소화전에 연결된다 (결과: %d)" % v.hydrant)


## 후착 펌프차 운전원은 소화전을 점령한 뒤 선착 펌프차에 중계 송수한다 (SOP 200-3.1.2.2 "선착대에 급수", 2026-11-30).
## 송수량은 펌프차 relay_lpm(게임 설정값 600L/분), 물탱크차 급수와 같은 '급수 연결' 작업
func test_late_driver_relays_to_first_pump() -> void:
	var sim := _org_sim(["pump2"] as Array[String])
	var first := sim.command.resources.first_pump()
	assert_true(first.hydrant < 0, "준비: 선착 펌프차는 소화전에 물려 있지 않다")
	var squad := sim.units.squads[_until_staged(sim, ["pump2"] as Array[String])[0]]
	var v := sim.units.vehicles_of_squad(squad.id)[0]
	assert_eq(v.relay_lpm, 600.0, "펌프차 중계 송수량 (vehicles.json)")
	assert_true(_until(sim, func() -> bool: return v.supply_to == first.id, 400.0),
		"소화전 점령 뒤 지시 없이 선착 펌프차에 급수 (소화전 %d, 급수 %d, 작업 %s)" % [v.hydrant, v.supply_to, v.work])
	assert_true(v.hydrant >= 0, "소화전은 그대로 물고 있다")
	assert_eq(sim.events.of_type("relay_connected").size(), 1, "중계 송수 사건")
	# 물이 넘어간다: 선착 탱크를 비우고 30초 — 분당 600L 면 약 300L (보내는 차 탱크가 찼으니 송수량만큼)
	first.tank_l = 0.0
	var sent_before := v.tank_l
	sim.step_ticks(roundi(30.0 / SimClock.TICK_DT))
	assert_true(first.tank_l > 250.0, "선착 펌프차 탱크가 찬다 (결과: %.0fL)" % first.tank_l)
	assert_true(v.tank_l < sent_before + 30.0 / 60.0 * 180.0, "보내는 차는 소화전 물보다 많이 보낸다")


## 선착 펌프차가 이미 소화전에 물려 있으면 중계하지 않는다
func test_no_relay_when_first_pump_has_hydrant() -> void:
	var sim := _org_sim(["pump2"] as Array[String])
	var first := sim.command.resources.first_pump()
	first.hydrant = 0
	var squad := sim.units.squads[_until_staged(sim, ["pump2"] as Array[String])[0]]
	var v := sim.units.vehicles_of_squad(squad.id)[0]
	assert_true(_until(sim, func() -> bool: return v.hydrant >= 0, 240.0), "후착 운전원 소화전 점령")
	sim.step_ticks(roundi(60.0 / SimClock.TICK_DT))
	assert_eq([v.supply_to, sim.events.of_type("relay_connected").size()], [-1, 0], "선착대가 물을 받고 있으면 중계하지 않는다")


## 지휘권 선언 전에 대기1단계에 닿으면 도착 보고에 선언을 재촉한다 (2025 차이 A10). 선언한 뒤면 붙이지 않는다
func test_staged_before_declare_asks_declaration() -> void:
	var sim := _org_sim()
	assert_true(not sim.command.declared(), "준비: 아직 선언 전")
	_until_staged(sim, ["pump2"] as Array[String])
	var e: Dictionary = sim.events.of_type("squad_staged")[0]
	assert_true(bool(e.get("undeclared", false)), "선언 전 도착 표시")
	assert_true(SimEventLog.describe_text(e).contains("지휘권 선언 바랍니다"), "도착 보고에 선언 재촉 (%s)" % SimEventLog.describe_text(e))
	var sim2 := _org_sim()
	sim2.command.command_tick = 0
	_until_staged(sim2, ["pump2"] as Array[String])
	assert_true(not SimEventLog.describe_text(sim2.events.of_type("squad_staged")[0]).contains("지휘권 선언"), "선언 뒤에는 붙이지 않는다")
