extends TestSuite
## 구급 이송 (2026-12-10 사용자 결정): 구급차에서 주 들것을 가져와 환자를 옮겨 눕히고 구급차에 실어 길로 떠난다.
## 빈 구급차가 있으면 분류 순서(SOP 402-2.3.2 긴급 → 응급 → 비응급)대로 지시 없이 이송, 처치가 끝난 조는 다음 환자에게 간다.
## 구급차는 지도 밖으로 달려 나가고, 복귀하면 들어와 선 뒤 대원이 내린다


func _sim() -> SimWorld:
	var sim := make_sim()
	sim.units.add_squad({
		"id": "ems1", "name": "구급1", "type": "구급대",
		"vehicles": [{"type": "구급차", "spawn": [50, 36], "heading": [1, 0], "driver": {"name": "민서준", "rank": "소방교"}}],
		"crews": [{"spawn": [44, 26], "members": [
			{"name": "하은수", "rank": "소방장", "role": "구급대장"},
			{"name": "도윤아", "rank": "소방사", "role": "구급대원"}]}],
	})
	return sim


func _rescued(sim: SimWorld, state := Victim.State.UNCONSCIOUS, cell := [36, 24]) -> Victim:
	sim.rescue.add_victims([{"name": "환자", "age": 40, "level": 1, "cell": cell}], sim.rng)
	var v: Victim = sim.rescue.victims[-1]
	v.discovered = true
	v.state_at_rescue = state
	v.state = Victim.State.RESCUED
	v.rescued_tick = sim.clock.tick
	sim.step_ticks(1)
	return v


func _crew(sim: SimWorld) -> Crew:
	return sim.units.squads[-1].crews[0]


func _amb(sim: SimWorld) -> Vehicle:
	return sim.units.vehicles[-1]


## 조건이 될 때까지 (최대 s초) 돌린다. 된 시각(초)을 돌려준다 (안 되면 -1)
func _until(sim: SimWorld, s: float, cond: Callable) -> float:
	var t0 := sim.clock.tick
	for i in roundi(s / SimClock.TICK_DT):
		if bool(cond.call()):
			return (sim.clock.tick - t0) * SimClock.TICK_DT
		sim.step_ticks(1)
	return -1.0


func test_cot_fetch_steps() -> void:
	var sim := _sim()
	var v := _rescued(sim)
	var c := _crew(sim)
	var amb := _amb(sim)
	sim.ems.order_treat(c.id, v.id, sim.clock.tick)
	var p := sim.ems.patient_of(v.id)
	assert_true(_until(sim, 400.0, func() -> bool: return p.stage == EmsSystem.Stage.FETCHING) >= 0.0, "처치가 끝나면 들것을 가지러 간다")
	assert_eq(p.cot_phase, EmsSystem.COT_TO_AMB, "먼저 구급차 뒤로")
	assert_true(sim.events.of_type("ems_cot_fetch").size() == 1, "이송 준비 무전")
	var victim_pos := v.pos
	assert_true(_until(sim, 120.0, func() -> bool: return p.cot_phase == EmsSystem.COT_UNLOAD) >= 0.0, "구급차 뒤에 닿아 들것을 내린다")
	assert_true(c.leader.pos.distance_to(sim.ems.cot_spot(amb)) <= EmsSystem.REACH_CELLS, "들것을 내리는 곳 = 구급차 뒷문 뒤")
	var unload := _until(sim, 60.0, func() -> bool: return p.cot_phase == EmsSystem.COT_PUSH)
	assert_true(absf(unload - 15.0) < 0.2, "들것 내리기 15초 (%.1f)" % unload)
	assert_true(_until(sim, 120.0, func() -> bool: return p.cot_phase == EmsSystem.COT_TRANSFER) >= 0.0, "빈 들것을 밀고 환자에게 간다")
	assert_true(c.leader.pos.distance_to(victim_pos) <= EmsSystem.REACH_CELLS, "환자 곁")
	assert_eq(v.pos, victim_pos, "옮겨 눕히기 전에는 환자가 그 자리")
	var transfer := _until(sim, 60.0, func() -> bool: return p.stage == EmsSystem.Stage.CARRYING)
	assert_true(absf(transfer - 20.0) < 0.2, "옮겨 눕히기 20초 (%.1f)" % transfer)
	assert_true(_until(sim, 120.0, func() -> bool: return p.cot_phase == EmsSystem.COT_LOAD) >= 0.0, "들것을 밀고 구급차로")
	var load := _until(sim, 60.0, func() -> bool: return p.stage == EmsSystem.Stage.AWAY)
	assert_true(absf(load - 15.0) < 0.2, "싣기 15초 (%.1f)" % load)


func test_priority_order() -> void:
	# 처치가 끝난 비응급·긴급 환자가 함께 있으면 긴급을 먼저 싣는다 (SOP 402-2.3.2)
	var sim := _sim()
	var minor := _rescued(sim, Victim.State.CONSCIOUS, [38, 24])
	var urgent := _rescued(sim, Victim.State.UNCONSCIOUS, [36, 26])
	for v in [minor, urgent]:
		var p := sim.ems.patient_of(v.id)
		p.stage = EmsSystem.Stage.TREATED
		p.treated_tick = sim.clock.tick
	sim.step_ticks(2)
	var pu := sim.ems.patient_of(urgent.id)
	var pm := sim.ems.patient_of(minor.id)
	assert_eq(pu.stage, EmsSystem.Stage.FETCHING, "긴급 먼저 이송")
	assert_eq(pm.stage, EmsSystem.Stage.TREATED, "비응급은 구급차가 돌아올 때까지 기다림")


func test_treat_waiting_urgent_before_transporting_minor() -> void:
	# 처치를 기다리는 긴급 환자가 있으면 처치가 끝난 비응급 환자보다 처치를 먼저 (게임 설정값 — 한 조가 처치·이송을 다 맡는다)
	var sim := _sim()
	sim.rescue.dropoff_enabled = true  # 어디서나 자동 처치 (시험 판은 기본이 꺼져 집결지 곁에서만)
	var minor := _rescued(sim, Victim.State.CONSCIOUS, [38, 24])
	var urgent := _rescued(sim, Victim.State.UNCONSCIOUS, [36, 26])
	sim.ems.set_tag(urgent.id, EmsSystem.Triage.URGENT, sim.clock.tick)
	# 비응급은 처치가 끝난 것으로, 조는 쉬는 중으로 맞춘다 (등록되자마자 조가 비응급에게 걸어가기 시작했으므로)
	var pm := sim.ems.patient_of(minor.id)
	pm.stage = EmsSystem.Stage.TREATED
	pm.crew_id = -1
	sim.ems.patient_of(urgent.id).stage = EmsSystem.Stage.WAITING
	sim.ems.patient_of(urgent.id).crew_id = -1
	sim.ems.standby.clear()
	for ff in _crew(sim).members():
		ff.path.clear()
	sim.step_ticks(2)
	assert_eq(sim.ems.patient_of(urgent.id).stage, EmsSystem.Stage.TREATING, "긴급 처치 먼저")
	assert_eq(pm.stage, EmsSystem.Stage.TREATED, "비응급 이송은 뒤로")


func test_crew_moves_on_after_treating() -> void:
	# 전에는 처치를 마친 환자를 '맡은 환자'로 쳐서, 이송하지 않으면 그 조가 다음 환자에게 가지 않았다
	var sim := _sim()
	sim.ems._order_auto = false
	sim.rescue.dropoff_enabled = true
	sim.tactical.set_level("중급")
	var a := _rescued(sim, Victim.State.CONSCIOUS, [38, 24])
	var b := _rescued(sim, Victim.State.CONSCIOUS, [36, 26])
	var c := _crew(sim)
	sim.ems.order_treat(c.id, a.id, sim.clock.tick)
	assert_true(_until(sim, 300.0, func() -> bool: return sim.ems.patient_of(a.id).stage == EmsSystem.Stage.TREATED) >= 0.0, "a 처치 완료")
	assert_true(sim.ems.patient_of_crew(c.id) == null or sim.ems.patient_of_crew(c.id).victim_id != a.id, "처치가 끝난 환자는 조를 붙잡지 않는다")
	assert_true(_until(sim, 60.0, func() -> bool: return sim.ems.patient_of(b.id).stage == EmsSystem.Stage.TREATING) >= 0.0, "다음 환자 b를 처치하러 간다")


func test_ambulance_drives_off_and_back() -> void:
	var sim := _sim()
	var v := _rescued(sim)
	var c := _crew(sim)
	var amb := _amb(sim)
	var spot := amb.pos
	var heading := amb.heading
	sim.ems.order_treat(c.id, v.id, sim.clock.tick)
	var p := sim.ems.patient_of(v.id)
	assert_true(_until(sim, 700.0, func() -> bool: return p.stage == EmsSystem.Stage.AWAY) >= 0.0, "출발")
	assert_true(not amb.away and amb.moving, "출발 직후에는 길을 달리는 중 (사라지지 않음)")
	assert_true(sim.events.of_type("vehicle_leaving").size() == 1, "현장 출발 기록")
	var gone := _until(sim, 60.0, func() -> bool: return amb.away)
	assert_true(gone > 1.0, "지도 밖에 닿으면 떠난 것 (%.1f초)" % gone)
	var bounds := Rect2(0, 0, sim.building.width, sim.building.height)
	assert_true(not bounds.has_point(amb.pos), "지도 밖")
	var back := _until(sim, 1500.0, func() -> bool: return not amb.away)
	assert_true(back > 0.0, "복귀가 시작됨")
	assert_true(amb.moving and amb.pos.distance_to(spot) > 1.0, "길 끝에서 들어온다")
	assert_true(c.leader.aboard, "들어오는 동안은 타고 있다")
	assert_true(_until(sim, 60.0, func() -> bool: return not amb.moving) >= 0.0, "섰다")
	assert_true(amb.pos.distance_to(spot) < 0.6 and amb.heading.dot(heading) > 0.99, "떠날 때 섰던 자리·방향")
	assert_true(_until(sim, 20.0, func() -> bool: return not c.leader.aboard) >= 0.0, "대원이 내린다")
	assert_eq(sim.events.of_type("ems_returned").size(), 1, "복귀 무전")
