extends TestSuite
## P9: 기획안 7-3 아파트 카드 중 없던 5장 — 물탱크차 첫 조치·대피 세대 순서·화점 못 찾음·RIT 다른 임무·송풍기 배기구

const APT15 := "res://data/scenarios/sop213_3_15f_day_low.json"
const APT3 := "res://data/scenarios/sop213_1_apartment_3f.json"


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


func _tanker(sim: SimWorld) -> Vehicle:
	for v in sim.units.vehicles:
		if v.transfer_lpm > 0.0:
			return v
	return null


func test_tanker_first_action() -> void:
	var sim := _sim(APT15)
	var tk := _tanker(sim)
	assert_true(tk != null, "선착 물탱크차가 있다")
	var name := tk.display_name(sim.units.squads[tk.squad_id].name)
	sim.events.add(1, "vehicle_arrived", {"vehicle": name, "driver": tk.driver_label(), "squad": sim.units.squads[tk.squad_id].name})
	sim.cards.step(0.1, 1)
	var c := _card(sim, "TANKER-FIRST-01")
	assert_true(c != null and c.text.contains("물탱크차"), "물탱크차가 서면 운전원이 첫 조치를 묻는다")
	_answer(sim, c, "최선")
	sim.step_ticks(roundi(120.0 / SimClock.TICK_DT))
	assert_true(tk.supply_to >= 0 or tk.pending_supply >= 0 or not tk.work.is_empty(), "펌프차 급수 연결 (supply_to %d)" % tk.supply_to)
	# 오답: 연결 없이 대기
	var sim2 := _sim(APT15)
	var tk2 := _tanker(sim2)
	sim2.events.add(1, "vehicle_arrived", {"vehicle": tk2.display_name(sim2.units.squads[tk2.squad_id].name), "driver": "", "squad": ""})
	sim2.cards.step(0.1, 1)
	_answer(sim2, _card(sim2, "TANKER-FIRST-01"), "오답")
	sim2.step_ticks(roundi(120.0 / SimClock.TICK_DT))
	assert_eq(tk2.supply_to, -1, "오답이면 급수 연결 없음")
	assert_eq(sim2.events.of_type("tanker_idle").size(), 1, "대기 기록")

	# 답하지 않으면 30초(card_params auto_after_s) 뒤 운전원이 SOP대로 스스로 급수 (2025 차이 A3)
	var sim3 := _sim(APT15)
	var tk3 := _tanker(sim3)
	sim3.events.add(1, "vehicle_arrived", {"vehicle": tk3.display_name(sim3.units.squads[tk3.squad_id].name), "driver": "", "squad": ""})
	sim3.cards.step(0.1, 1)
	assert_true(_card(sim3, "TANKER-FIRST-01") != null, "준비: 카드가 떴다")
	sim3.step_ticks(roundi(25.0 / SimClock.TICK_DT))
	assert_true(_card(sim3, "TANKER-FIRST-01") != null, "30초 전에는 답을 기다린다")
	sim3.step_ticks(roundi(100.0 / SimClock.TICK_DT))
	assert_true(_card(sim3, "TANKER-FIRST-01") == null, "답이 없으면 카드가 닫힌다")
	assert_true(sim3.events.of_type("crew_decided").any(func(e: Dictionary) -> bool: return bool(e.get("late", false))), "스스로 판단 기록")
	assert_true(tk3.supply_to >= 0 or tk3.pending_supply >= 0 or not tk3.work.is_empty(), "운전원이 스스로 급수 연결")


func test_evac_order_card_and_effect() -> void:
	var sim := _sim(APT15)
	sim.events.add(1, "strategy_set", {"strategy": "공격"})
	sim.cards.step(0.1, 1)
	var c := _card(sim, "EVAC-ORDER-01")
	assert_true(c != null and c.text.contains("%d층" % sim.fire_floor_reported()), "5층 이상 공동주택: 전략 뒤 대피 순서 카드 (%s)" % (c.text if c else "없음"))
	_answer(sim, c, "최선")
	assert_eq(sim.evac.priority, "fire_first", "발화층·직상층 먼저")
	# 안내 시각: 발화층·직상층 주민은 곧바로, 1층부터면 위층일수록 늦다
	var v := Victim.new()
	v.self_evac = true
	v.alert_s = 300.0
	v.level = sim.fire_floor_reported() + 1
	assert_true(sim.evac._alert_tick(v) <= 1, "직상층 주민은 안내 즉시 나선다")
	sim.evac.set_priority("bottom_up", sim.fire_floor_reported(), 0)
	v.level = 10
	assert_true(sim.evac._alert_tick(v) > roundi(300.0 / SimClock.TICK_DT), "1층부터면 10층 주민은 스스로 알아챘어도 안내를 늦게 받는다")
	# 저층(3층) 아파트에서는 묻지 않는다
	var low := _sim(APT3)
	low.events.add(1, "strategy_set", {"strategy": "공격"})
	low.cards.step(0.1, 1)
	assert_true(_card(low, "EVAC-ORDER-01") == null, "5층 미만이면 묻지 않음")


func test_fire_not_found_report() -> void:
	var sim := _sim(APT15)
	sim.tactical._fire_lost_ticks = 50
	sim.tactical._fire_lost_vis_m = 1000.0  # 시계 조건을 늘 참으로
	var c0 := sim.units.crews[0]
	# 조를 발화층 세대 안에 두고 화점진압 임무 (물을 대지 못한 채)
	var lv := sim.fire_floor_reported()
	var room: Compartment = null
	for comp in sim.fire.comps:
		if comp.level == lv and comp.display_name().contains("방"):
			room = comp
			break
	var cell: Vector2i = room.cells[0]
	for ff in c0.members():
		ff.level = lv
		ff.pos = Vector2(cell) + Vector2(0.5, 0.5)
		ff.path.clear()
	sim.tactical._attack_since[c0.id] = 0
	var t := TacticalSystem.Task.new()
	t.crew_id = c0.id
	t.action = "attack"
	t.room = room.index
	t.phase = TacticalSystem.Phase.WORKING
	sim.tactical.tasks.append(t)
	sim.tactical._check_fire_lost(100)
	var e := sim.events.of_type("fire_not_found")
	assert_eq(e.size(), 1, "화점 못 찾음 보고")
	sim.cards.step(0.1, 100)
	var c := _card(sim, "FIRE-LOST-01")
	assert_true(c != null and c.urgency == "긴급", "긴급 카드")
	_answer(sim, c, "최선")
	assert_true(sim.tactical.task_of_crew(c0.id) == null or sim.tactical.task_of_crew(c0.id).action != "attack", "철수 지시")
	sim.tactical._check_fire_lost(200)
	assert_eq(sim.events.of_type("fire_not_found").size(), 1, "한 번만 보고")


func test_rit_help_card() -> void:
	var sim := _sim(APT15)
	var rit := sim.units.crews[sim.units.crews.size() - 1].id
	sim.command.safety.roles[rit] = SafetySystem.Role.RIT
	var hose_crew := sim.units.crews[0]
	sim.events.add(1, "hose_resupply", {"crew": "진압1 1조", "crew_id": hose_crew.id, "lengths": 4})
	sim.cards.step(0.1, 1)
	var c := _card(sim, "RIT-HELP-01")
	assert_true(c != null and c.text.contains("RIT"), "대기 RIT가 있으면 묻는다")
	_answer(sim, c, "오답")
	assert_true(sim.command.safety.crews_with(SafetySystem.Role.RIT).is_empty(), "돕게 하면 RIT가 없어진다")
	assert_eq(sim.events.of_type("rit_misused").size(), 1, "위반 기록")
	# RIT가 없으면 묻지 않는다
	var sim2 := _sim(APT15)
	sim2.events.add(1, "hose_limit", {"crew": "진압1 1조", "crew_id": 0})
	sim2.cards.step(0.1, 1)
	assert_true(_card(sim2, "RIT-HELP-01") == null, "RIT 없으면 카드 없음")


func test_ppv_exhaust_card() -> void:
	var sim := _sim(APT3)
	# 1층 바깥 출입문에 송풍기
	var door: Opening = null
	for o in sim.fire.openings:
		if o.kind == Opening.Kind.DOOR and o.room_b == Opening.OUTSIDE and o.level == 1:
			door = o
			break
	assert_true(door != null, "바깥 출입문")
	var c0 := sim.units.crews[0]
	sim.vent.order(c0.id, Vector3i(door.cells[0].x, door.cells[0].y, 1), sim.pathfinder, 0)
	sim.events.add(1, "ppv_no_exhaust", {"crew": "진압1 1조", "crew_id": c0.id})
	sim.cards.step(0.1, 1)
	var c := _card(sim, "PPV-EXHAUST-01")
	assert_true(c != null, "배기구 없으면 송풍기 카드")
	_answer(sim, c, "오답")
	assert_true(sim.vent.forced, "그대로 가동 → 연기는 안 빠지고 불만 커지는 상태")
	var sim2 := _sim(APT3)
	sim2.vent.order(c0.id, Vector3i(door.cells[0].x, door.cells[0].y, 1), sim2.pathfinder, 0)
	sim2.events.add(1, "ppv_no_exhaust", {"crew": "진압1 1조", "crew_id": c0.id})
	sim2.cards.step(0.1, 1)
	_answer(sim2, _card(sim2, "PPV-EXHAUST-01"), "최선")
	var w := sim2.vent.exhaust_window()
	assert_true(sim2.events.of_type("ppv_exhaust_order").size() + sim2.events.of_type("ppv_exhaust_none").size() == 1, "배기구 확보 지시 (창 %s)" % (w != null))


func test_safe_zone_guide_distance() -> void:
	# SOP 213-2.7.1: 건물에서 발화층 높이의 1/2 이상, 바람이 세면 건물 높이
	var sim := _sim(APT15)
	var lv := sim.fire_floor_reported()
	assert_eq(roundi(sim.zones.guide_m * 10.0), roundi(lv * 3.0 * 0.5 * 10.0), "안내 거리 = %d층 × 3m × 1/2" % lv)
	var fp := sim.building.footprint(1)
	var near := Rect2i(fp.position.x, fp.end.y + 1, 4, 4)
	assert_true(sim.zones.safe_warning(near).contains("1/2"), "건물에 붙인 안전구역은 경고: %s" % sim.zones.safe_warning(near))
	var gap := ceili(sim.zones.guide_m / sim.building.cell_size_m) + 1
	var far := Rect2i(fp.position.x, fp.end.y + gap, 4, 4)
	assert_true(not sim.zones.safe_warning(far).contains("SOP 213"), "안내선 밖이면 거리 경고 없음")
	var windy := _sim("res://data/scenarios/sop213_5_15f_winter_high.json")
	assert_true(windy.zones.guide_reason.contains("건물 높이"), "강풍(7m/s)이면 건물 높이 기준: %s" % windy.zones.guide_reason)


## 고층 대피 범위 (SOP 222-2.2, 2026-12-08 B7): 대피 순서를 정하면 고층은 대피 범위를 묻고,
## '화재층 위아래 3개 층만'을 고르면 그 범위 주민만 나서고 먼 층 주민은 세대 안에서 기다린다
func test_high_rise_evac_range() -> void:
	var sim := _sim(APT15)
	var lv := sim.fire_floor_reported()
	sim.evac.set_priority("fire_first", lv, 1)
	sim.cards.step(0.1, 2)
	var c := _card(sim, "EVAC-RANGE-01")
	assert_true(c != null, "15층: 대피 순서 뒤 대피 범위 카드")
	_answer(sim, c, "최선")
	assert_eq(sim.evac.instruction, "zone", "범위 대피 안내")
	assert_true(not sim.events.of_type("evac_zone").is_empty(), "범위 무전")
	var near := Victim.new()
	near.self_evac = true
	near.alert_s = 9999.0
	near.level = lv + 2
	near.state = Victim.State.CONSCIOUS
	var far := Victim.new()
	far.self_evac = true
	far.alert_s = 0.0
	far.level = lv + 8
	far.state = Victim.State.CONSCIOUS
	var b := sim.building.footprint(lv + 2)
	near.pos = Vector2(b.get_center())
	far.pos = Vector2(b.get_center())
	near.id = 9001
	far.id = 9002
	sim.rescue.victims.append(near)
	sim.rescue.victims.append(far)
	sim.evac.step(0.1, 10)
	assert_true(not sim.evac.paths.has(far.id) and not sim.evac.trapped.has(far.id), "먼 층 주민은 세대 안에서 기다린다")
	assert_true(sim.evac.paths.has(near.id) or sim.evac.trapped.has(near.id), "가까운 층 주민은 바로 나선다")
	# 저층(3층) 아파트는 묻지 않는다
	var low := _sim(APT3)
	low.evac.set_priority("fire_first", 1, 1)
	low.cards.step(0.1, 2)
	assert_true(_card(low, "EVAC-RANGE-01") == null, "고층이 아니면 묻지 않음")
