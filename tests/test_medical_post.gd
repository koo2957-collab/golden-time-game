extends TestSuite
## 임시의료소·의료소장·구급대 도착·구조 뒤 임무 복귀 (2026-12-13 사용자 결정 ③~⑥, SOP 400-3.1·402-3)


func _sim() -> SimWorld:
	var sim := make_sim()
	open_all_doors(sim)
	sim.rescue.dropoff_enabled = true
	return sim


func _with_ems(sim: SimWorld, sid := "ems1", name := "구급1") -> int:
	sim.units.add_squad({
		"id": sid, "name": name, "type": "구급대",
		"vehicles": [{"type": "구급차", "spawn": [50, 36], "heading": [1, 0], "driver": {"name": "민서준", "rank": "소방교"}}],
		"crews": [{"spawn": [44, 26], "members": [
			{"name": "하은수", "rank": "소방장", "role": "구급대장"},
			{"name": "도윤아", "rank": "소방사", "role": "구급대원"}]}],
	})
	return sim.units.squads[-1].crews[0].id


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


func _answer(sim: SimWorld, card_id: String, effect: String) -> bool:
	for c in sim.cards.queue:
		if c.id != card_id:
			continue
		for i in c.options.size():
			if str(c.options[i].effect) == effect:
				sim.issue(CommandOrder.make("card_answer", [], i, Vector3i.ZERO, {"uid": c.uid}))
				sim.step_ticks(1)
				return true
	return false


func _card(sim: SimWorld, card_id: String) -> CardSystem.Card:
	for c in sim.cards.queue:
		if c.id == card_id:
			return c
	return null


## 도착한 구급대는 장비를 꺼내는 동안 처치하지 않고, 다 갖추면 임시의료소로 간다 (SOP 400-3.1.4)
func test_ems_unloads_then_goes_to_post() -> void:
	var sim := _sim()
	var post := _zones(sim)
	assert_true(post.x >= 0, "임시의료소 자리")
	var ems := _with_ems(sim)
	var c := sim.units.get_crew(ems)
	# 차에 타고 와서 내린 것처럼 (처음부터 땅에 놓인 조는 장비를 갖춘 것으로 본다)
	for ff in c.members():
		ff.aboard = true
	sim.step_ticks(1)
	for ff in c.members():
		ff.aboard = false
	sim.step_ticks(1)
	assert_true(sim.ems.is_unloading(ems), "내리자마자 장비를 꺼낸다")
	assert_eq(sim.events.of_type("ems_on_scene").size(), 1, "도착 보고")
	assert_true(bool(sim.events.of_type("ems_on_scene")[0].first), "선착 구급대")
	assert_true(_until(sim, func() -> bool: return not sim.ems.is_unloading(ems), 60.0), "장비를 다 꺼낸다")
	var ready := sim.events.of_type("ems_ready")
	assert_eq(ready.size(), 1, "장비 갖춤 보고")
	assert_eq(str(ready[0].where), "임시의료소", "의료소로 간다")
	assert_true(_until(sim, func() -> bool: return not c.leader.is_moving(), 60.0), "멈춘다")
	assert_true(c.leader.pos.distance_to(Vector2(post) + Vector2(0.5, 0.5)) <= 4.0, "의료소 곁 (%s)" % c.leader.pos)


## 선착 구급대 도착 카드 → 의료소장 지정 → 의료소장이 임시의료소 자리에 차리고, 환자가 있으면 사상자 현황을 보고한다
func test_chief_card_sets_up_post_and_reports() -> void:
	var sim := _sim()
	sim.command.declare({}, 0)
	var post := _zones(sim)
	sim.rescue.add_victims([{"name": "환자1", "age": 40, "level": 1, "cell": [13, 18]}, {"name": "환자2", "age": 30, "level": 1, "cell": [14, 18]}], sim.rng)
	var ems := _with_ems(sim)
	assert_true(_until(sim, func() -> bool: return _card(sim, "EMS-CHIEF-01") != null, 10.0), "의료소장 카드")
	var card := _card(sim, "EMS-CHIEF-01")
	assert_eq(card.crew_id, ems, "선착 구급대가 묻는다")
	assert_true(bool(card.ctx.get("mci", false)), "환자 2명 이상")
	assert_true(_answer(sim, "EMS-CHIEF-01", "medical_chief"), "지정")
	assert_eq(sim.zones.medical_chief, ems, "의료소장")
	assert_true(_until(sim, func() -> bool: return sim.zones.triage == post, 180.0), "의료소장이 임시의료소 자리에 차린다")
	assert_eq(sim.zones.post_name(), "임시의료소", "이름은 임시의료소")
	assert_eq(str(sim.events.of_type("triage_post_set")[-1].get("name", "")), "임시의료소", "설치 보고 이름")
	# 구조된 환자가 생기면 의료소장이 현황을 보고한다 (무전으로 받으면 상황판에 오른다)
	for v in sim.rescue.victims:
		v.state = Victim.State.RESCUED
		v.rescued_tick = sim.clock.tick
		v.pos = Vector2(post) + Vector2(0.5, 1.5)
	assert_true(_until(sim, func() -> bool: return not sim.events.of_type("medical_status").is_empty(), 10.0), "사상자 현황 보고")
	assert_true(str(sim.events.of_type("medical_status")[0].text).begins_with("환자 2명"), "환자 수 (%s)" % sim.events.of_type("medical_status")[0].text)
	assert_true(_until(sim, func() -> bool: return not sim.knowledge.medical.is_empty(), 60.0), "상황판에 사상자 현황")
	# 평가: 환자 2명 이상 판 — 첫 이송 전에 정했으므로 만점
	var ev := Evaluator.new()
	ev.sim = sim
	var r: Dictionary = ev._check_medical_chief()
	assert_eq(float(r.score), 1.0, "의료소장 평가 (%s)" % r.get("detail", ""))


## 환자가 1명인 판은 '나중에'도 허용이고 의료소장 평가를 하지 않는다
func test_single_patient_no_grade() -> void:
	var sim := _sim()
	sim.rescue.add_victims([{"name": "환자", "age": 40, "level": 1, "cell": [13, 18]}], sim.rng)
	_with_ems(sim)
	assert_true(_until(sim, func() -> bool: return _card(sim, "EMS-CHIEF-01") != null, 10.0), "카드")
	var card := _card(sim, "EMS-CHIEF-01")
	for o: Dictionary in card.options:
		if str(o.effect) == "note":
			assert_eq(str(o.grade), "허용", "환자 1명이면 나중에 정해도 됨")
	var ev := Evaluator.new()
	ev.sim = sim
	assert_true(ev._check_medical_chief().is_empty(), "평가하지 않음")


## 지휘관 명령 '의료소장 지정'(구역 메뉴)도 같은 일을 한다
func test_zone_menu_appoints_senior() -> void:
	var sim := _sim()
	var ems := _with_ems(sim)
	sim.step_ticks(1)
	assert_eq(sim.ems.senior_crew(), ems, "먼저 온 구급대")
	sim.issue(CommandOrder.make("medical_chief", [], ems))
	sim.step_ticks(1)
	assert_eq(sim.zones.medical_chief, ems, "의료소장")
	assert_eq(sim.events.of_type("medical_chief_set").size(), 1, "지정 기록")


## 하던 방 검색 중에 구조를 받은 조는 의료소에 인계한 뒤 그 검색으로 돌아간다 (⑤)
func test_resume_after_handover() -> void:
	var sim := _sim()
	_zones(sim)
	sim.rescue.add_victims([{"name": "환자", "age": 40, "level": 1, "cell": [13, 18]}], sim.rng)
	var v: Victim = sim.rescue.victims[-1]
	v.discovered = true
	var c := sim.units.get_crew(0)
	for i in c.members().size():
		c.members()[i].path.clear()
		c.members()[i].level = 1
		c.members()[i].pos = Vector2(13.5 + i, 17.5)
	var target := Vector3i(16, 14, 1)
	assert_true(sim.tactical.order("search", 0, target, 0), "방 검색 지시")
	sim.issue(EquipmentCommand.make("rescue", [0] as Array[int], -1, v.id))
	sim.step_ticks(1)
	assert_true(sim.tactical.after_carry.has(0), "하던 검색을 기억")
	assert_true(_until(sim, func() -> bool: return v.state == Victim.State.RESCUED, 240.0), "의료소에 인계")
	assert_eq(v.dropoff, "임시의료소", "임시의료소에 인계")
	sim.step_ticks(2)
	var t := sim.tactical.task_of_crew(0)
	assert_true(t != null and t.action == "search" and t.target == target, "원래 검색으로 복귀")
	assert_true(not sim.tactical.after_carry.has(0), "기억 지움")
