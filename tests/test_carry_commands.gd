extends TestSuite
## 요구조자를 업은 조·관찰하는 조의 명령 (2026-12-19 사용자 결정): 내려놓은 뒤 일어선다(화면), 구조자 관찰은 곁에 앉아 지켜보는
## 임무, 업고 있으면 그와 관련된 명령만 (명령판 carry·care 세트)


func _sim() -> SimWorld:
	var sim := make_sim()
	open_all_doors(sim)
	sim.rescue.dropoff_enabled = true
	return sim


## 현관 안쪽에 발견된 요구조자 하나와 그 옆 조 0
func _victim_by_door(sim: SimWorld) -> Victim:
	sim.rescue.add_victims([{"name": "환자", "age": 40, "level": 1, "cell": [13, 18]}], sim.rng)
	var v: Victim = sim.rescue.victims[-1]
	v.discovered = true
	var c := sim.units.get_crew(0)
	for i in c.members().size():
		c.members()[i].path.clear()
		c.members()[i].level = 1
		c.members()[i].pos = Vector2(13.5 + i, 17.5)
	return v


## 건물 남쪽 바깥의 걸을 수 있는 칸
func _outside_cell(sim: SimWorld) -> Vector2i:
	var b := sim.building
	var fp := b.footprint(1)
	for y in range(fp.end.y + 2, b.height):
		for x in range(fp.position.x + 2, fp.end.x):
			if b.cell(1, x, y) in BuildingData.OUTDOOR and sim.pathfinder.passable(1, x, y):
				return Vector2i(x, y)
	return Vector2i(-1, -1)


## 바깥 6×6 안전구역 + 가운데 임시의료소
func _zones(sim: SimWorld) -> Vector2i:
	var b := sim.building
	var fp := b.footprint(1)
	for y in range(fp.end.y + 2, b.height - 6):
		for x in range(fp.position.x, b.width - 6):
			var r := Rect2i(x, y, 6, 6)
			if sim.zones.safe_reject_reason(r) == "":
				sim.zones.apply_safe(r, 0)
				sim.zones.apply_casualty(r.get_center(), 0)
				return r.get_center()
	return Vector2i(-1, -1)


func _until(sim: SimWorld, cond: Callable, max_s: float) -> bool:
	for i in roundi(max_s / SimClock.TICK_DT):
		if cond.call():
			return true
		sim.step_ticks(1)
	return cond.call()


## 밖에 내려놓인(구조된) 요구조자 하나 — 조 0은 멀리
func _rescued_outside(sim: SimWorld) -> Victim:
	var spot := _outside_cell(sim)
	sim.rescue.add_victims([{"name": "환자", "age": 40, "level": 1, "cell": [spot.x, spot.y]}], sim.rng)
	var v: Victim = sim.rescue.victims[-1]
	v.discovered = true
	v.fed_toxic = 0.35
	v.state_at_rescue = Victim.State.CONSCIOUS
	v.state = Victim.State.RESCUED
	v.rescued_tick = 0
	sim.step_ticks(1)
	return v


## 내려놓기 시작 틱을 남긴다 (화면이 조장·짝만 잠깐 숙이게)
func test_lowering_records_start() -> void:
	var sim := _sim()
	var spot := _outside_cell(sim)
	var v := _victim_by_door(sim)
	sim.rescue.order_rescue(0, "victim", v.id, 0)
	assert_true(_until(sim, func() -> bool: return v.carried_by == 0, 60.0), "업음")
	sim.issue(EquipmentCommand.make("put_down", [0] as Array[int], -1, -1, Vector3i(spot.x, spot.y, 1)))
	assert_true(_until(sim, func() -> bool: return not sim.events.of_type("victim_lowering").is_empty(), 240.0), "내려놓기 시작")
	var t := sim.rescue.carry_of(0)
	assert_true(t != null and t.lower_start >= 0 and t.lower_start <= sim.clock.tick, "시작 틱 (%d)" % (t.lower_start if t else -9))
	assert_true(t.lower_until - t.lower_start >= roundi(4.0 / SimClock.TICK_DT), "인계 시간은 그대로")


## 내려놓고 관찰: 내려놓은 뒤 곁에서 관찰하고, 한가한 조로 치지 않는다. 관찰 끝 → 관찰을 그만둔다
func test_put_down_then_observe() -> void:
	var sim := _sim()
	var spot := _outside_cell(sim)
	var v := _victim_by_door(sim)
	sim.rescue.order_rescue(0, "victim", v.id, 0)
	assert_true(_until(sim, func() -> bool: return v.carried_by == 0, 60.0), "업음")
	sim.issue(EquipmentCommand.make("put_down", [0] as Array[int], -1, 1, Vector3i(spot.x, spot.y, 1)))
	assert_true(_until(sim, func() -> bool: return v.state == Victim.State.RESCUED, 240.0), "내려놓음")
	assert_true(_until(sim, func() -> bool: return sim.ems.observing(0, true) == v.id, 20.0), "곁에 앉아 관찰")
	assert_true(sim.ems.observed(v), "관찰 중")
	assert_eq(sim.crew_command(0), "observe", "지금 명령 = 관찰")
	assert_true(not sim.squad_idle(0), "관찰 중이면 한가한 조가 아니다 (다음 지시를 묻지 않는다)")
	sim.issue(EquipmentCommand.make("observe_stop", [0] as Array[int]))
	sim.step_ticks(1)
	assert_eq(sim.ems.observing(0), -1, "관찰 끝")
	assert_true(not sim.ems.observed(v), "아무도 관찰하지 않는다")
	assert_eq(sim.events.of_type("observe_end").size(), 1, "관찰 끝 기록")


## 관찰은 다른 지시(이동)를 받거나 구급대가 처치를 시작하면 끝난다
func test_observe_ends_on_move_or_ems() -> void:
	var sim := _sim()
	var v := _rescued_outside(sim)
	sim.issue(EquipmentCommand.make("observe", [0] as Array[int], -1, v.id))
	assert_true(_until(sim, func() -> bool: return sim.ems.observing(0, true) == v.id, 120.0), "가서 곁에 앉음")
	sim.issue(MoveCommand.new([0] as Array[int], Vector3i(13, 18, 1)))
	sim.step_ticks(2)
	assert_eq(sim.ems.observing(0), -1, "이동 지시 → 관찰 끝")
	sim.issue(EquipmentCommand.make("observe", [0] as Array[int], -1, v.id))
	assert_true(_until(sim, func() -> bool: return sim.ems.observing(0, true) == v.id, 120.0), "다시 관찰")
	var p := sim.ems.patient_of(v.id)
	p.stage = EmsSystem.Stage.TREATED
	sim.step_ticks(1)
	assert_eq(sim.ems.observing(0), -1, "구급대가 처치 시작 → 관찰 끝")


## 관찰을 마치면 하던 임무로 돌아간다 (구조 전 임무를 기억해 둔 경우)
func test_observe_stop_resumes_mission() -> void:
	var sim := _sim()
	sim.tactical.set_level("입문")
	var v := _rescued_outside(sim)
	sim.issue(EquipmentCommand.make("observe", [0] as Array[int], -1, v.id))
	assert_true(_until(sim, func() -> bool: return sim.ems.observing(0, true) == v.id, 120.0), "관찰")
	sim.ems.resume[0] = {"action": "search", "target": Vector3i(13, 17, 1), "victim": v.id}
	sim.issue(EquipmentCommand.make("observe_stop", [0] as Array[int]))
	assert_true(_until(sim, func() -> bool: return sim.tactical.task_of_crew(0) != null, 5.0), "원래 검색 임무로 복귀")


## 임시의료소로: 지정했던 내려놓을 곳을 지우고 임시의료소에 인계
func test_to_medical_overrides_put_cell() -> void:
	var sim := _sim()
	_zones(sim)
	var spot := _outside_cell(sim)
	var v := _victim_by_door(sim)
	sim.rescue.order_rescue(0, "victim", v.id, 0)
	assert_true(_until(sim, func() -> bool: return v.carried_by == 0, 60.0), "업음")
	sim.issue(EquipmentCommand.make("put_down", [0] as Array[int], -1, -1, Vector3i(spot.x, spot.y, 1)))
	sim.step_ticks(1)
	sim.issue(EquipmentCommand.make("to_medical", [0] as Array[int]))
	sim.step_ticks(1)
	assert_eq(sim.rescue.carry_of(0).put_cell, Vector2i(-1, -1), "지정한 곳 지움")
	assert_true(_until(sim, func() -> bool: return v.state == Victim.State.RESCUED, 240.0), "인계")
	assert_eq(v.dropoff, "임시의료소", "임시의료소에 인계")


## 명령판 세트: 업고 있을 때(carry)·관찰 중(care)
func test_card_sets() -> void:
	var sets := CommandCard.load_sets()
	var ids := func(name: String) -> Array: return (sets.get(name, []) as Array).map(func(it: Dictionary) -> String: return str(it.id))
	assert_eq(ids.call("carry"), ["put_down", "put_observe", "to_medical", "cpr"], "업고 있을 때 칸")
	assert_eq(ids.call("care"), ["observe_stop", "move", "cpr"], "관찰 중 칸")
	var card := CommandCard.new()
	card.set_target("carry")
	assert_eq(card.title(), "요구조자 운반", "제목")
	assert_true(not card.is_enabled(card.item_for_key("R")), "심폐소생술은 다음 작업 (회색)")
