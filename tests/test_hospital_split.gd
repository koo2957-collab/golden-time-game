extends TestSuite
## 임시의료소 (SOP 402-2.3, 2026-12-08 B9): 다수 사상자면 첫 이송 뒤 병원을 나눌지 묻고(HOSPITAL-SPLIT-01),
## 한 병원에 몰리면 응급실이 넘쳐 인계가 늦다. 이송은 긴급 → 응급 → 비응급 순 (402-2.3.2)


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


func _rescued(sim: SimWorld, state := Victim.State.UNCONSCIOUS) -> Victim:
	sim.rescue.add_victims([{"name": "환자", "age": 40, "level": 1, "cell": [36, 24]}], sim.rng)
	var v: Victim = sim.rescue.victims[-1]
	v.discovered = true
	v.state_at_rescue = state
	v.state = Victim.State.RESCUED
	v.rescued_tick = sim.clock.tick
	sim.step_ticks(1)
	return v


## 환자를 곧바로 구급차로 떠나보낸다 (처치·들것 과정은 test_ems 에서 본다)
func _send(sim: SimWorld, v: Victim) -> EmsSystem.Patient:
	var p := sim.ems.patient_of(v.id)
	var crew := sim.units.squads[-1].crews[0]
	var amb := sim.units.vehicles[-1]
	sim.ems._depart(p, v, crew, amb, sim.clock.tick)
	return p


func test_one_hospital_overflows() -> void:
	var sim := _sim()
	var vs: Array[Victim] = [_rescued(sim), _rescued(sim), _rescued(sim)]
	var ps: Array = []
	for v in vs:
		ps.append(_send(sim, v))
	assert_eq(str(ps[2].hospital_name), sim.ems.hospital, "나누지 않으면 모두 첫 병원")
	assert_eq(sim.events.of_type("ems_crowded").size(), 1, "세 번째 환자부터 응급실이 넘침")
	assert_true(ps[2].handover_s > ps[0].handover_s, "넘치면 인계가 늦다")
	var ev := Evaluator.new()
	ev.sim = sim
	ev._params = {"good_s": 600.0, "bad_s": 1200.0}
	assert_true(str(ev._check_ems_transport().detail).contains("402-2.3.3"), "디브리핑에 몰림 지적")


func test_split_card_and_effect() -> void:
	var sim := _sim()
	var vs: Array[Victim] = [_rescued(sim), _rescued(sim), _rescued(sim)]
	_send(sim, vs[0])
	sim.step_ticks(2)
	var card: CardSystem.Card = null
	for c in sim.cards.queue:
		if c.id == "HOSPITAL-SPLIT-01":
			card = c
	assert_true(card != null, "환자 3명 이상이면 첫 이송 뒤 병원 나누기를 묻는다")
	if card == null:
		return
	for i in card.options.size():
		if card.options[i].effect == "hospital_split":
			sim.cards.answer(card.uid, i, sim.clock.tick)
	assert_true(sim.ems.split, "나눠 보낸다")
	var p2 := _send(sim, vs[1])
	var p3 := _send(sim, vs[2])
	assert_true(p2.hospital_name != sim.ems.hospital, "둘째는 다른 병원 (%s)" % p2.hospital_name)
	assert_true(sim.events.of_type("ems_crowded").is_empty(), "나누면 넘치지 않음")
	assert_true(p3.hospital_name != "", "셋째도 병원 배정")


func test_transport_order_breach() -> void:
	var sim := _sim()
	var urgent := _rescued(sim, Victim.State.UNCONSCIOUS)
	var minor := _rescued(sim, Victim.State.CONSCIOUS)
	_send(sim, minor)
	var ev := Evaluator.new()
	ev.sim = sim
	var text := ev._transport_order_breach()
	assert_true(text.contains("402-2.3.2"), "긴급 환자를 두고 비응급을 먼저 보냄 (%s)" % text)
	assert_eq(urgent.state, Victim.State.RESCUED, "긴급 환자는 아직 현장")
