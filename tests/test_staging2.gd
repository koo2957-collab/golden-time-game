extends TestSuite
## 자원대기소 = 대기2단계 (SOP 103-2.2·103-3, 2026-12-08 B1): 대기1단계에 출동대가 쌓여 오래 기다리면 상황실이 묻고(STAGING2-01),
## 지정하면 뒤에 오는 출동대는 시나리오의 넓은 곳(staging2)에 선다. 자원대기소장 = 먼저 도착해 기다리던 출동대장

const SCENARIO := "res://data/scenarios/stage3_1_market.json"


func _card(sim: SimWorld) -> CardSystem.Card:
	for c in sim.cards.queue:
		if c.id == "STAGING2-01":
			return c
	return null


func test_long_staging_asks_and_moves_later_squads() -> void:
	var sim := SimWorld.from_scenario(SCENARIO)
	var res := sim.command.resources
	assert_true(not res.staging2.is_empty(), "시장 스테이지에 자원대기소 자리")
	var card: CardSystem.Card = null
	for i in 6000:
		sim.step_ticks(1)
		card = _card(sim)
		if card:
			break
		# 다른 카드는 치운다
		for c in sim.cards.queue.duplicate():
			sim.cards.answer(c.uid, 0, sim.clock.tick)
	assert_true(card != null, "대기1단계가 길어지면 묻는다 (%.0f초)" % sim.clock.elapsed_seconds())
	assert_true(res.staged_squads().size() >= res.staging_long_squads, "대기 중 %d개" % res.staged_squads().size())
	for i in card.options.size():
		if card.options[i].effect == "staging2":
			sim.cards.answer(card.uid, i, sim.clock.tick)
	assert_true(res.staging2_tick >= 0, "지정")
	var ev := sim.events.of_type("staging2_set")
	assert_true(not ev.is_empty() and str(ev[0].lead) != "", "자원대기소장 (%s)" % (ev[0].lead if not ev.is_empty() else ""))
	# 지정 뒤 부른 출동대는 자원대기소에서 기다린다
	var called := res.request_support("추가 출동대 요청", sim.clock.tick)
	assert_true(not called.is_empty(), "지원 요청 (%s)" % ", ".join(called))
	for i in 6000:
		sim.step_ticks(1)
		for c in sim.cards.queue.duplicate():
			sim.cards.answer(c.uid, 0, sim.clock.tick)
		if not res.reserve.is_empty():
			break
	assert_true(not res.reserve.is_empty(), "자원대기소에서 대기")
	assert_true(not sim.events.of_type("squad_to_staging2").is_empty(), "자원대기소 도착 무전")
	assert_true(res.upcoming(sim.clock.tick).any(func(u: Dictionary) -> bool: return str(u.reason).contains("대기")), "상황판 도착 예정에 자원대기소 대기")
	# 대기1단계 출동대를 투입하면 자리가 나 자원대기소에서 한 대씩 온다
	for id in res.staged_squads():
		res.commit(id, sim.clock.tick)
	for i in 3000:
		sim.step_ticks(1)
		for c in sim.cards.queue.duplicate():
			sim.cards.answer(c.uid, 0, sim.clock.tick)
		if not sim.events.of_type("staging2_release").is_empty():
			break
	assert_true(not sim.events.of_type("staging2_release").is_empty(), "대기1단계가 비면 자원대기소에서 출발")
	assert_true(res.reserve.is_empty(), "자원대기소가 빈다")

func test_no_staging2_no_card() -> void:
	var sim := SimWorld.from_scenario(DEV_SCENARIO_PATH)
	assert_true(sim.command.resources.staging2.is_empty(), "자리 없는 시나리오")
	assert_true(not sim.command.resources.set_staging2(0), "지정할 수 없다")
