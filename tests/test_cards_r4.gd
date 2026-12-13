extends TestSuite
## R4: 질문 카드 확장 — 기존 위험 사건을 카드로, 카드 28장, 정보 확인, 대피 방송

const NIGHT := "res://data/scenarios/sop213_2_apartment_night.json"
const APT := "res://data/scenarios/sop213_1_apartment_3f.json"
const LPG := "res://data/scenarios/sop214_3_kitchen_lpg.json"
const SHOP := "res://data/scenarios/sop212_1_commercial_kitchen.json"


func _sim(path: String) -> SimWorld:
	var sim := SimWorld.from_scenario(path)
	sim.command.resources.clear_schedule()
	return sim


func _card(sim: SimWorld, id: String) -> CardSystem.Card:
	for c in sim.cards.queue:
		if c.id == id:
			return c
	return null


func _answer(sim: SimWorld, c: CardSystem.Card, grade: String) -> void:
	for i in c.options.size():
		if c.options[i].grade == grade:
			sim.cards.answer(c.uid, i, sim.clock.tick)
			return


func test_card_set() -> void:
	var data: Dictionary = JsonData.load_file("res://data/cards/cards.json")
	assert_true(data.cards.size() >= 28, "카드 %d장 (기획안 7-3 아파트 약 30장)" % data.cards.size())
	assert_true(not data.has("preorders"), "선제지시는 없앴다 (2026-11-17)")
	var sim := _sim(APT)
	var known := ["halt_locked", "halt_closed", "halt_backdraft", "halt_victim", "fire_found", "air_alarm", "knockdown", "arrival", "rollover_sign",
		"jump_risk", "exposure_heating", "shaft", "sign_warning", "debris_zone", "hydrant_out", "tank_empty", "mayday", "gas_found", "power_found", "flameover_sign", "evac_range", "basement_hard", "staging_long", "media", "hospital_split",
		"victim_trapped", "triage_urgent", "stair_smoke", "stair_ask", "attack_upper", "victims_many", "first_search", "search_mark", "end_suggested", "entry_request", "force_request", "rescue_no_point", "triage_needed", "nozzle_choice", "equipment_missing",
		"tanker_arrived", "evac_order", "fire_not_found", "rit_help", "ppv_no_exhaust", "monitor_crew_check", "post_danger", "mission_done", "halt_no_fire", "ems_chief"]
	for spec: Dictionary in data.cards:
		assert_true(str(spec.trigger) in known, "%s 트리거 '%s' 처리됨" % [spec.id, spec.trigger])
	sim.step_ticks(3)
	assert_true(_card(sim, "ARRIVAL-WATER-01") != null, "도착하면 예비 소방용수 카드")
	_answer(sim, _card(sim, "ARRIVAL-WATER-01"), "최선")
	sim.events.add(sim.clock.tick, "phase", {"phase": "지휘권 확립", "index": 1})
	sim.step_ticks(1)
	assert_true(_card(sim, "ARRIVAL-WATER-01") == null, "once 카드는 한 번만")


func test_jump_card_orders_air_mat() -> void:
	var sim := _sim(NIGHT)
	var v := sim.rescue.victims[0]
	sim.events.add(1, "jump_risk", {"who": v.label(), "room": "4층 402호 거실", "crew": "현장 대원"})
	sim.cards.step(0.1, 1)
	var c := _card(sim, "JUMP-01")
	assert_true(c != null and c.text.contains(v.label()), "추락 위험 카드")
	_answer(sim, c, "최선")
	assert_eq(sim.falls.setups.size(), 1, "구조대가 창 아래로 매트 설치하러 감")


func test_hydrant_card_info_check_then_shuttle() -> void:
	var sim := _sim(LPG)
	sim.events.add(1, "hydrant_out", {"vehicle": "진압1 물탱크차", "driver": "x"})
	sim.cards.step(0.1, 1)
	var c := _card(sim, "HYDRANT-OUT-01")
	assert_true(c != null, "소화전 고장 카드")
	_answer(sim, c, "허용")
	assert_true(sim.shuttle.tankers.is_empty(), "정보 확인 중에는 아직")
	assert_eq(sim.events.of_type("card_info_check").size(), 1, "정보 확인 기록")
	sim.step_ticks(roundi(31.0 / SimClock.TICK_DT))
	assert_true(not sim.shuttle.tankers.is_empty(), "30초 뒤 순환보수 지정")


func test_stair_smoke_shelter() -> void:
	var sim := _sim(SHOP)
	# 아무도 보지 못한 계단실 연기로는 묻지 않는다 (정보 누출 수정)
	sim.events.add(1, "smoke", {"room": "2층 계단실"})
	sim.cards.step(0.1, 1)
	assert_true(_card(sim, "STAIR-SMOKE-01") == null, "아무도 못 본 계단실 연기는 카드 없음")
	# 누가 그 계단실을 보게 되면 (여기서는 정보 안개를 꺼서 모두 보이게) 그때 묻는다
	sim.perception.enabled = false
	sim.cards.step(0.1, 10)
	sim.cards.step(0.1, 11)
	var c := _card(sim, "STAIR-SMOKE-01")
	assert_true(c != null, "계단실을 본 뒤 주민 안내 카드")
	_answer(sim, c, "최선")
	assert_eq(sim.evac.instruction, "shelter", "세대 안 대기 방송")
	sim.step_ticks(roundi(200.0 / SimClock.TICK_DT))
	assert_eq(sim.evac.escaped.size(), 0, "대기 안내를 받으면 연기 찬 계단으로 나서지 않음")
	var house := _sim("res://data/scenarios/sop214_1_day_living.json")
	house.events.add(1, "smoke", {"room": "1층 계단실"})
	house.cards.step(0.1, 1)
	assert_true(_card(house, "STAIR-SMOKE-01") == null, "2층 주택은 주민 방송 카드 없음")


func test_upper_attack_cards_and_rollover() -> void:
	var sim := _sim(APT)
	sim.events.add(1, "tactical_start", {"crew": "진압1 1조", "action": "진압", "room": "3층 301호 거실"})
	sim.cards.step(0.1, 1)
	assert_true(_card(sim, "STANDPIPE-01") != null and _card(sim, "STAGING-FLOOR-01") != null, "상층 진압 → 연결송수관·장비 집결 카드")
	_answer(sim, _card(sim, "STANDPIPE-01"), "최선")
	assert_true(not sim.events.of_type("fdc_connected").is_empty() or not sim.events.of_type("fdc_too_far").is_empty(), "송수구 연결 시도")
	var h := _sim("res://data/scenarios/sop214_1_day_living.json")
	h.events.add(1, "rollover_sign", {"room": "1층 거실"})
	h.cards.step(0.1, 1)
	var c := _card(h, "ROLLOVER-01")
	assert_true(c != null and c.urgency == "긴급", "롤오버 카드 (긴급)")
	assert_true(c.crew_id >= 0, "가까운 조가 묻는다")


## 밖에서 현관을 열고 있는 분대에게 롤오버 카드 '화점실 문을 닫고 냉각'을 답해도 현관 개방이 끊기지 않는다 (수관을 들었어도 밖에서는 분무하러 떠나지 않는다)
## (2026-11-17 — 집 안쪽 문을 닫으러 가다 닿지 못하고 현관 작업까지 끊겨 '문을 열지 못함'으로 멈췄다)
func test_rollover_close_door_keeps_outside_entry() -> void:
	var sim := SimWorld.from_scenario(DEV_SCENARIO_PATH, false)
	sim.command.resources.clear_schedule()
	var c := sim.units.get_crew(0)
	sim.issue(TacticalCommand.make("attack", [0] as Array[int], Vector3i(12, 17, 1)))
	var door_task := false
	for i in 6000:
		sim.step_ticks(1)
		# 실제로 문을 부수기 시작한 뒤 (문 앞에 서서 작업 중 — 수관을 든 채)
		if sim.doors.task_of_crew(0) != null and sim.doors.task_of_crew(0).progress > 5.0 and not sim.command.interior.crew_inside(0):
			door_task = true
			break
	assert_true(door_task, "밖에서 현관 개방 작업 중")
	if not door_task:
		return
	sim.events.add(sim.clock.tick, "rollover_sign", {"room": sim.fire.compartment_at(1, 12, 17).display_name(), "crew": sim.units.crew_name(c), "crew_id": 0})
	sim.step_ticks(2)
	var card := _card(sim, "ROLLOVER-01")
	if card:
		for i in card.options.size():
			if str(card.options[i].get("effect", "")) in ["close_room_door", "cool_and_close"]:
				sim.cards.answer(card.uid, i, sim.clock.tick)
				break
	var dt0 := sim.doors.task_of_crew(0)
	var before := dt0.progress if dt0 else 0.0
	sim.step_ticks(20)
	var failed := sim.events.of_type("tactical_halt").any(func(e: Dictionary) -> bool: return str(e.get("kind", "")) == "door_failed")
	assert_true(not failed, "현관을 열지 못함으로 멈추지 않는다")
	# 작업이 남아 있기만 한 것이 아니라 실제로 나아가야 한다 (수관을 든 조가 분무하러 문을 떠나 멈추던 것, 2026-12-08)
	sim.step_ticks(roundi(10.0 / SimClock.TICK_DT))
	var dt1 := sim.doors.task_of_crew(0)
	assert_true(sim.fire.opening_at(Vector3i(13, 20, 1)).is_open or (dt1 != null and dt1.progress > before), "현관 개방을 이어 간다 (진행 %.1f → %.1f)" % [before, dt1.progress if dt1 else -1.0])
	assert_true(sim.command.interior.crew_inside(0) or c.leader.pos.distance_to(Vector2(13.5, 20.5)) < 4.0, "조가 현관 앞을 떠나지 않는다")


## 수관을 든 분대가 밖에서 잠긴 현관을 부수는 중에 롤오버 카드 최선 답(천장 냉각 후 문 닫기)을 받아도
## 분무하러 문을 떠나지 않고 현관 개방을 이어 간다 (2026-12-08 — 거실 쪽 분무 자리로 옮기며 문 작업이 멈추고
## 진압 임무가 문 단계에 서 버려 진입 허가 요청이 오지 않았다. ui_radio 훈련 판에서 찾음)
func test_rollover_cooling_keeps_forcing_entry() -> void:
	var sim := SimWorld.from_scenario("res://data/scenarios/tutorial_basics.json", false)
	sim.issue(CommandOrder.make("arrive", [], 0, Vector3i.ZERO, {"gap_s": 1.0}))
	for i in 30:
		sim.step_ticks(10)
		sim.cards.queue.clear()
	sim.issue(TacticalCommand.make("attack", [0] as Array[int], Vector3i(20, 30, 1)))
	var working := false
	for i in 4000:
		sim.step_ticks(2)
		sim.cards.queue.clear()
		var dt := sim.doors.task_of_crew(0)
		if dt != null and dt.progress > 20.0 and sim.water.held_hose(0) != null:
			working = true
			break
	assert_true(working, "수관을 든 채 밖에서 현관을 부수는 중")
	if not working:
		return
	var c := sim.units.get_crew(0)
	sim.events.add(sim.clock.tick, "rollover_sign", {"room": sim.fire.compartment_at(1, 17, 29).display_name(), "crew": sim.units.crew_name(c), "crew_id": 0})
	sim.step_ticks(2)
	var card := _card(sim, "ROLLOVER-01")
	assert_true(card != null, "롤오버 카드")
	if card == null:
		return
	for i in card.options.size():
		if str(card.options[i].get("effect", "")) == "cool_and_close":
			sim.cards.answer(card.uid, i, sim.clock.tick)
			break
	var before := sim.doors.task_of_crew(0).progress
	# 밖에 있는 조에게는 냉각 분무 목표를 주지 않는다 (분무 자리가 잡히면 그리로 옮기며 문을 떠났다)
	var hose := sim.water.held_hose(0)
	assert_true(hose == null or hose.target != Vector3i(17, 29, 1), "밖에서는 거실 냉각 분무를 시작하지 않는다")
	sim.step_ticks(roundi(5.0 / SimClock.TICK_DT))
	var dt1 := sim.doors.task_of_crew(0)
	assert_true(sim.fire.opening_at(Vector3i(21, 33, 1)).is_open or (dt1 != null and dt1.progress > before), "현관 부수기를 이어 간다")
	assert_true(c.leader.pos.distance_to(Vector2(21.5, 34.5)) < 2.5 or sim.command.interior.crew_inside(0), "현관 앞을 떠나지 않는다")
