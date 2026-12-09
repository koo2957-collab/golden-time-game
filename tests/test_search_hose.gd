extends TestSuite
## 호스를 든 조의 인명검색 (2026-12-09 사용자 결정 — 소방전술1 화재 1차·2차 검색, SOP 202-5.3 정밀탐색):
##   불이 남아 있으면 호스를 든 채 1차 검색, 불이 꺼졌으면 관창을 그 자리에 두고 맨몸으로 정밀검색.
##   (호스를 든 채 하는 검색은 잔불정리 임무가 맡는다)

const SCENARIO := "res://data/scenarios/dev_squad_house_fire.json"


func _indoor(sim: SimWorld, c: Crew) -> bool:
	return not sim.building.cell(c.leader.level, floori(c.leader.pos.x), floori(c.leader.pos.y)) in BuildingData.OUTDOOR


func _answer(sim: SimWorld) -> void:
	for card in sim.cards.queue.duplicate():
		var pick := -1
		for i in card.options.size():
			if str(card.options[i].get("effect", "")) in ["entry_grant", "force_entry", "force_door", "open_door", "vent_then_open"]:
				pick = i
				break
		for i in card.options.size():
			if pick < 0 and str(card.options[i].get("grade", "")) == "최선":
				pick = i
		sim.cards.answer(card.uid, maxi(pick, 0), sim.clock.tick)


## 진압 분대(조 0)가 건물 안에서 방수할 때까지 → [sim, 조, 목표] (test_hose_leave 와 같은 준비)
func _spraying() -> Array:
	var sim := SimWorld.from_scenario(SCENARIO, false)
	sim.tactical.set_level("입문")
	sim.command.strategy = CommandSystem.Strategy.OFFENSIVE
	var crew := sim.units.get_crew(0)
	var target := Vector3i(-1, -1, -1)
	for k in 6000:
		for i in sim.fire.grid.burning:
			target = sim.fire.grid.cell_of(i)
			break
		if target.x >= 0:
			break
		sim.step_ticks(1)
		sim.cards.queue.clear()
	var door := sim.fire.opening_at(Vector3i(13, 20, 1))
	if door != null:
		door.locked = false
		door.is_open = true
		sim.doors.sync_blocking()
	for d in [Vector2i(-2, -4), Vector2i(0, -5), Vector2i(-3, -2)]:
		sim.fire.ignite(Vector3i(target.x + d.x, target.y + d.y, target.z), sim.clock.tick)
	sim.tactical.order("attack", crew.id, target, sim.clock.tick)
	for i in 12000:
		sim.step_ticks(1)
		_answer(sim)
		var h := sim.water.hose_of_crew(crew.id)
		if h != null and h.spraying and _indoor(sim, crew):
			break
	return [sim, crew, target]


func test_search_keeps_hose_with_fire_and_leaves_it_after() -> void:
	var s := _spraying()
	var sim: SimWorld = s[0]
	var crew: Crew = s[1]
	var target: Vector3i = s[2]
	assert_true(sim.water.held_hose(crew.id) != null and _indoor(sim, crew), "건물 안에서 호스를 들고 있다")
	if sim.water.held_hose(crew.id) == null:
		return
	# 불이 남아 있을 때 검색 → 호스를 든 채 1차 검색
	assert_true(not sim.fire.grid.burning.is_empty(), "아직 타는 칸이 있다")
	sim.issue(CommandOrder.make("floor_mission", [crew.id], target.z, Vector3i.ZERO, {"kind": "search", "entry": -1}))
	sim.step_ticks(1)
	assert_true(sim.water.held_hose(crew.id) != null, "불이 있으면 호스를 든 채 검색")
	assert_eq(sim.events.of_type("search_with_hose").size(), 1, "호스 든 1차 검색 기록")
	# 불이 꺼진 뒤 검색 → 관창을 두고 맨몸으로 정밀검색
	for i in sim.fire.grid.burning:
		sim.fire.grid.state[i] = FuelGrid.State.UNBURNED
	sim.fire.grid.burning.clear()
	sim.issue(CommandOrder.make("floor_mission", [crew.id], target.z, Vector3i.ZERO, {"kind": "search", "entry": -1}))
	sim.step_ticks(1)
	assert_true(sim.water.held_hose(crew.id) == null, "불이 꺼졌으면 호스를 들지 않는다")
	assert_eq(sim.events.of_type("search_hose_left").size(), 1, "관창 두고 정밀검색 기록")
	var left := false
	for h: HoseLine in sim.water.hoses:
		if h.dropped:
			left = true
	assert_true(left, "관창과 호스는 그 자리에 놓여 있다 (다른 조가 이어받을 수 있다)")
	for ff in crew.members():
		assert_true(ff.speed_factor >= 1.0, "호스를 놓아 제 빠르기로 움직인다")
