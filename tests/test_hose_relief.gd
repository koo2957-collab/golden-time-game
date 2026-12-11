extends TestSuite
## 관창 교대·수관 두고 철수·놓인 수관 이어받기·회수 (2026-12-11 사용자 결정):
##   철수 ▸ 관창 두고 = 놓고 호스를 따라 밖으로 (불이 타는 동안의 기본) / 수관 거두며 = 거두며 펌프차로 (진화 뒤 기본)
##   관창 교대 = 새 조가 호스를 따라 관창 곁으로 가서 쏘는 채로 넘겨받고, 넘겨준 조는 그때 밖으로 (물이 끊기지 않는다)
##   놓인 수관 우클릭 = 이어받아 진압(불이 타면) · 회수(꺼졌으면), 진압 지시 창에서 '새 수관 전개'를 고르면 놓인 관창을 쓰지 않는다
##   디브리핑 기록: 방수 공백(놓인 관창을 다시 잡기까지) · 화재 진행 중 수관 회수 · 관창 교대

const SCENARIO := "res://data/scenarios/dev_squad_house_fire.json"
const NO_VIA := Vector3i(-1, -1, -1)


func _indoor(sim: SimWorld, c: Crew) -> bool:
	return not sim.building.cell(c.leader.level, floori(c.leader.pos.x), floori(c.leader.pos.y)) in BuildingData.OUTDOOR


## 떠 있는 질문 카드에 답한다 (진입 허가·문 개방은 진행, 아니면 최선)
func _answer(sim: SimWorld) -> void:
	for card in sim.cards.queue.duplicate():
		var pick := -1
		for i in card.options.size():
			if str(card.options[i].get("effect", "")) in ["entry_grant", "force_door", "open_door", "vent_then_open"]:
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
	# 방 안쪽에도 불을 붙여 오래 타게 (교대하는 동안 꺼지지 않게)
	for d in [Vector2i(-2, -4), Vector2i(0, -5), Vector2i(-3, -2), Vector2i(-1, -3)]:
		sim.fire.ignite(Vector3i(target.x + d.x, target.y + d.y, target.z), sim.clock.tick)
	sim.tactical.order("attack", crew.id, target, sim.clock.tick)
	for i in 12000:
		sim.step_ticks(1)
		_answer(sim)
		var h := sim.water.hose_of_crew(crew.id)
		if h != null and h.spraying and _indoor(sim, crew):
			break
	var h := sim.water.hose_of_crew(crew.id)
	assert_true(h != null and h.spraying and _indoor(sim, crew), "건물 안에서 방수 중")
	return [sim, crew, target]


func _run(sim: SimWorld, ticks: int, until: Callable) -> bool:
	for i in ticks:
		sim.step_ticks(1)
		_answer(sim)
		if until.call():
			return true
	return false


## 철수 명령판: 깔린 수관을 든 조만 '관창 두고·수관 거두며'를 펼치고, 아니면 F 한 번에 바로 철수
func test_withdraw_card_expands_only_with_hose() -> void:
	var card := CommandCard.new()
	card.set_target("team")
	var with_hose := [true]  # 람다는 지역 값을 복사해 잡으므로 배열에 담아 바꾼다
	card.expand_fn = func(_it: Dictionary) -> bool: return with_hose[0]
	assert_eq(card.press("F"), "", "수관을 든 조: F 는 하위 칸을 펼친다")
	assert_eq(card.parent, "withdraw", "철수 ▸ 하위 칸")
	assert_eq([str(card.slots()[0].get("id", "")), str(card.slots()[1].get("id", ""))], ["withdraw_leave", "withdraw_recover"], "Q 관창 두고 · W 수관 거두며")
	assert_eq(card.press("Q"), "withdraw_leave", "Q = 관창 두고 철수")
	card.back()
	with_hose[0] = false
	assert_eq(card.press("F"), "withdraw", "수관이 없는 조: F 한 번에 바로 철수")
	assert_eq(card.parent, "", "펼치지 않는다")


## 불이 타는 동안 그냥 철수(우클릭 철수·카드 답) = 관창을 두고 호스를 따라 나온다. 놓인 관창은 다른 조가 이어받을 수 있다
func test_auto_withdraw_leaves_nozzle_while_burning() -> void:
	var s := _spraying()
	var sim: SimWorld = s[0]
	var crew: Crew = s[1]
	var h := sim.water.hose_of_crew(crew.id)
	if h == null:
		return
	assert_true(sim.water.fire_burning(), "아직 탄다")
	sim.tactical.order("withdraw", crew.id, Vector3i.ZERO, sim.clock.tick)
	assert_true(h.dropped and not h.recovering, "관창을 놓고 거두지 않는다")
	assert_eq(h.idle_from, sim.clock.tick, "쏘던 관창을 놓은 때를 적는다 (방수 공백)")
	var e: Array = sim.events.of_type("withdraw")
	assert_true(not e.is_empty() and str(e[-1].get("hose", "")) == "leave", "철수 기록: 관창 두고")
	var out := _run(sim, 6000, func() -> bool: return not _indoor(sim, crew) and not crew.leader.is_moving())
	assert_true(out, "호스를 따라 밖으로 나왔다")
	assert_true(h in sim.water.dropped_hoses(), "수관은 깔린 채 남는다")


## 수관 거두며 철수를 불이 타는 중에 고르면 디브리핑에 남는다
func test_recover_while_burning_is_recorded() -> void:
	var s := _spraying()
	var sim: SimWorld = s[0]
	var crew: Crew = s[1]
	var h := sim.water.hose_of_crew(crew.id)
	if h == null:
		return
	sim.issue(TacticalCommand.make("withdraw", [crew.id] as Array[int], Vector3i.ZERO, NO_VIA, {"hose": "recover"}))
	_run(sim, 300, func() -> bool: return h.recovering)
	assert_true(h.recovering, "거두며 철수")
	assert_eq(sim.events.of_type("hose_recover_burning").size(), 1, "화재 진행 중 수관 회수 기록")
	assert_true("hose_recover_burning" in Evaluator.TIMELINE_TYPES, "디브리핑 타임라인에 오른다")


## 관창 교대: 새 조가 관창 곁에 닿으면 쏘는 채로 넘겨받고(방수 공백 없음), 넘겨준 조는 밖으로, 진압 임무도 새 조로
func test_relief_hands_over_while_spraying() -> void:
	var s := _spraying()
	var sim: SimWorld = s[0]
	var crew: Crew = s[1]
	var h := sim.water.hose_of_crew(crew.id)
	if h == null:
		return
	var relief := sim.units.get_crew(1)
	var hoses0 := sim.water.hoses.size()
	assert_true(sim.tactical.order("relieve", relief.id, Vector3i.ZERO, sim.clock.tick, NO_VIA, {"from": crew.id}), "교대 지시를 받는다")
	assert_true(sim.tactical.reliefs.has(relief.id), "교대 중")
	assert_eq(sim.events.of_type("relief_start").size(), 1, "교대하러 간다는 기록")
	var done := _run(sim, 15000, func() -> bool: return not sim.events.of_type("nozzle_relieved").is_empty())
	assert_true(done, "관창을 넘겨받았다")
	assert_eq(h.crew_id, relief.id, "수관 주인이 교대조로")
	assert_true(h.held() and h.flowing, "넘겨받은 관창은 계속 방수 중 (잠그지 않았다)")
	assert_eq(sim.water.hoses.size(), hoses0, "새 호스를 깔지 않았다")
	assert_true(bool(sim.events.of_type("nozzle_relieved")[0].get("flowing", false)), "방수 끊김 없이 넘김")
	assert_true(sim.events.of_type("hose_gap").is_empty(), "방수 공백 기록이 없다")
	var t := sim.tactical.task_of_crew(relief.id)
	assert_true(t != null and t.action == "attack", "진압 임무가 교대조로 넘어갔다")
	assert_true(sim.tactical.task_of_crew(crew.id) == null, "넘겨준 조는 임무가 없다")
	assert_true(sim.water.hose_of_crew(crew.id) == null, "넘겨준 조는 호스가 없다")
	var out := _run(sim, 6000, func() -> bool: return not _indoor(sim, crew))
	assert_true(out, "넘겨준 조는 밖으로 나온다")


## 넘겨줄 관창이 없는 조에게는 교대를 시킬 수 없다
func test_relief_needs_a_nozzle() -> void:
	var sim := SimWorld.from_scenario(SCENARIO, false)
	assert_true(not sim.tactical.order("relieve", 1, Vector3i.ZERO, sim.clock.tick, NO_VIA, {"from": 0}), "관창이 없으면 거절")
	assert_eq(sim.events.of_type("relief_failed").size(), 1, "못 한 까닭을 알린다")


## 놓인 수관 이어받기 (우클릭): 호스를 따라 가서 잡고 그 층 화점 진압을 잇는다. 놓였던 동안은 방수 공백으로 적는다
func test_take_dropped_hose_records_gap() -> void:
	var s := _spraying()
	var sim: SimWorld = s[0]
	var crew: Crew = s[1]
	var h := sim.water.hose_of_crew(crew.id)
	if h == null:
		return
	sim.tactical.order("withdraw", crew.id, Vector3i.ZERO, sim.clock.tick, NO_VIA, {"hose": "leave"})
	_run(sim, 6000, func() -> bool: return not _indoor(sim, crew) and not crew.leader.is_moving())
	var relief := sim.units.get_crew(1)
	sim.issue(TacticalCommand.make("take_hose", [relief.id] as Array[int], Vector3i.ZERO, NO_VIA, {"hose_id": h.id}))
	sim.step_ticks(3)
	assert_true(sim.water.hose_of_crew(relief.id) == h and h.to_nozzle, "그 수관을 따라 관창으로 간다")
	var t := sim.tactical.task_of_crew(relief.id)
	assert_true(t != null and t.action == "attack", "잡은 뒤 이 층 화점 진압")
	var got := _run(sim, 15000, func() -> bool: return h.held())
	assert_true(got, "관창을 잡았다")
	var gap: Array = sim.events.of_type("hose_gap")
	assert_eq(gap.size(), 1, "방수 공백 기록")
	assert_true(not gap.is_empty() and int(gap[0].gap_s) > 0, "공백 시간 (초)")


## 놓인 수관 회수: 관창까지 가서 잡은 자리부터 거두며 펌프차로, 다 거두면 수관이 없어진다
func test_recover_dropped_hose() -> void:
	var s := _spraying()
	var sim: SimWorld = s[0]
	var crew: Crew = s[1]
	var h := sim.water.hose_of_crew(crew.id)
	if h == null:
		return
	sim.tactical.order("withdraw", crew.id, Vector3i.ZERO, sim.clock.tick, NO_VIA, {"hose": "leave"})
	_run(sim, 6000, func() -> bool: return not _indoor(sim, crew) and not crew.leader.is_moving())
	var relief := sim.units.get_crew(1)
	sim.issue(TacticalCommand.make("take_hose", [relief.id] as Array[int], Vector3i.ZERO, NO_VIA, {"hose_id": h.id, "recover": true}))
	sim.step_ticks(3)
	assert_true(h.recover_after, "잡으면 거둔다")
	assert_true(sim.tactical.task_of_crew(relief.id) == null, "회수는 진압 임무가 아니다")
	var started := _run(sim, 15000, func() -> bool: return h.recovering)
	assert_true(started, "관창을 잡고 거두기 시작")
	var gone := _run(sim, 12000, func() -> bool: return not h in sim.water.hoses)
	assert_true(gone, "다 거두면 수관이 없어진다")


## 진압 지시 창 '새 수관 전개': 놓인 관창이 있어도 이어받지 않고 자기 차에서 새로 깐다
func test_new_hose_ignores_dropped() -> void:
	var s := _spraying()
	var sim: SimWorld = s[0]
	var crew: Crew = s[1]
	var target: Vector3i = s[2]
	var h := sim.water.hose_of_crew(crew.id)
	if h == null:
		return
	sim.tactical.order("withdraw", crew.id, Vector3i.ZERO, sim.clock.tick, NO_VIA, {"hose": "leave"})
	_run(sim, 6000, func() -> bool: return not _indoor(sim, crew) and not crew.leader.is_moving())
	var relief := sim.units.get_crew(1)
	sim.issue(TacticalCommand.make("attack", [relief.id] as Array[int], target, NO_VIA, {"new_hose": true}))
	sim.step_ticks(3)
	var mine := sim.water.hose_of_crew(relief.id)
	assert_true(mine != null and mine != h, "새 수관을 꺼낸다")
	assert_true(h.dropped and h.crew_id != relief.id, "놓인 수관은 그대로")
