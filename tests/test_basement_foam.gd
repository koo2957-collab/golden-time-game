extends TestSuite
## 지하층 진입 곤란 (SOP 217-2.6·2.7, 2026-12-08 B8): 지하에서 열기에 막히면 끄는 방법을 묻는다.
## 검색이 남았으면 분무·살수설비가 정답(고발포는 치명), 검색이 끝났으면 급기구로 고발포 주입이 정답.
## 고발포를 넣으면 정해진 시간 뒤 그 층의 불이 질식으로 꺼지고, 그때 남은 사람은 무전·평가에 남는다

const SCENARIO := "res://data/scenarios/stage3_2_basement.json"


func _sim() -> SimWorld:
	var sim := SimWorld.from_scenario(SCENARIO, false)
	sim.command.resources.clear_schedule()
	return sim


func _card(sim: SimWorld) -> CardSystem.Card:
	for c in sim.cards.queue:
		if c.id == "BASEMENT-FOAM-01":
			return c
	return null


func _blocked(sim: SimWorld) -> CardSystem.Card:
	var crew: Crew = sim.units.crews[0]
	sim.events.add(sim.clock.tick, "heat_blocked", {"crew": sim.units.crew_name(crew)})
	sim.cards.step(0.1, sim.clock.tick)
	return _card(sim)


func _grade_of(c: CardSystem.Card, effect: String) -> String:
	for o in c.options:
		if o.effect == effect:
			return o.grade
	return ""


func test_unsearched_foam_is_fatal() -> void:
	var sim := _sim()
	var c := _blocked(sim)
	assert_true(c != null, "지하에서 열기에 막히면 묻는다")
	assert_eq(_grade_of(c, "foam_inject"), "치명", "검색 전 고발포는 치명")
	# 다른 스테이지는 묻지 않는다
	var house := SimWorld.from_scenario(DEV_SCENARIO_PATH)
	house.events.add(0, "heat_blocked", {"crew": "1조"})
	house.cards.step(0.1, 0)
	assert_true(house.cards.queue.all(func(x: CardSystem.Card) -> bool: return x.id != "BASEMENT-FOAM-01"), "지하 스테이지가 아니면 없음")


func test_searched_foam_puts_fire_out() -> void:
	var sim := _sim()
	var low := sim.building.basement_level()
	assert_eq(sim.building.floor_name(low), "지하1층", "지하층 찾기")
	for r in sim.phases.search_targets():
		if r.level == low:
			r.searched_tick = 0
	var c := _blocked(sim)
	assert_true(c != null and c.text.contains("검색은 끝"), "검색이 끝났으면 다른 물음 (%s)" % (c.text if c else "없음"))
	assert_eq(_grade_of(c, "foam_inject"), "최선", "검색 뒤 고발포가 최선")
	for i in c.options.size():
		if c.options[i].effect == "foam_inject":
			sim.cards.answer(c.uid, i, sim.clock.tick)
	assert_true(sim.foam.active(), "고발포 주입 시작")
	assert_true(not sim.events.of_type("foam_start").is_empty(), "주입 무전")
	# 불을 붙여 두고 채워질 때까지
	var hall: Compartment = null
	for r in sim.fire.comps:
		if r.level == low:
			hall = r
			break
	var cell := sim.fire.grid.index(low, hall.cells[0].x, hall.cells[0].y)
	sim.fire.grid.ignite(cell, 0.5)
	if not cell in sim.fire.grid.burning:
		sim.fire.grid.burning.append(cell)
	sim.foam.step(sim.foam.start_tick + 10)
	assert_true(sim.foam.active(), "채워지기 전")
	sim.foam.step(sim.foam.start_tick + 100000)
	assert_true(sim.foam.done, "채워짐")
	assert_true(sim.fire.grid.state[cell] != FuelGrid.State.BURNING, "그 층 불이 꺼진다")
	assert_true(not sim.events.of_type("foam_done").is_empty(), "충만 무전")
	assert_true(not sim.events.of_type("foam_victim").is_empty(), "남은 손님이 있으면 무전 (구조 전 주입)")
