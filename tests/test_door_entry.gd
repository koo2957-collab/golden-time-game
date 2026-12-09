extends TestSuite
## 바깥 출입문 → 진입 (2026-12-09 사용자 결정, SOP 202-3.1·202-3.3·SSG 4-1.1.5):
## 문으로 가서 → 잠겼으면 파괴 개방 허가를 묻고(ENTRY-FORCE-01) → 연 뒤 → 진입 허가(ENTRY-01) → 진입.
## 대상 지시로 문만 열면(open_only) 열고 입구에서 대기한다.

## 개발용 주택 현관 (잠김)
const FRONT := Vector2i(13, 20)


func _sim() -> SimWorld:
	var sim := SimWorld.from_scenario(DEV_SCENARIO_PATH)
	sim.command.resources.clear_schedule()
	return sim


func _entry(sim: SimWorld, cell: Vector2i) -> EntryPoints.Entry:
	var o := sim.fire.opening_at(Vector3i(cell.x, cell.y, 1))
	for e: EntryPoints.Entry in sim.entries.list:
		if e.opening == o:
			return e
	return null


func _card(sim: SimWorld, id: String) -> CardSystem.Card:
	for c in sim.cards.queue:
		if c.id == id:
			return c
	return null


func _answer(sim: SimWorld, c: CardSystem.Card, effect: String) -> void:
	for i in c.options.size():
		if str(c.options[i].effect) == effect:
			sim.cards.answer(c.uid, i, sim.clock.tick)
			return


## 다른 카드는 치우면서 조건이 될 때까지 (최대 seconds)
func _until(sim: SimWorld, cond: Callable, seconds: float, keep: Array[String] = []) -> bool:
	for i in roundi(seconds / SimClock.TICK_DT):
		if cond.call():
			return true
		sim.step_ticks(1)
		for c in sim.cards.queue.duplicate():
			if not c.id in keep:
				sim.cards.queue.erase(c)
	return cond.call()


func test_locked_front_asks_force_then_entry() -> void:
	var sim := _sim()
	var e := _entry(sim, FRONT)
	assert_true(e != null and e.opening.locked and not e.opening.is_open, "현관은 잠김")
	var crew := sim.units.crews[0]
	sim.issue(CommandOrder.make("approach", [crew.id], e.index))
	var keep: Array[String] = ["ENTRY-FORCE-01", "ENTRY-01"]
	assert_true(_until(sim, func() -> bool: return _card(sim, "ENTRY-FORCE-01") != null, 60.0, keep), "잠긴 문 앞: 파괴 개방 허가 카드")
	assert_true(_card(sim, "ENTRY-01") == null, "진입 허가는 아직 묻지 않는다 (문 먼저)")
	assert_true(not e.opening.is_open, "허가 전에는 부수지 않는다")
	_answer(sim, _card(sim, "ENTRY-FORCE-01"), "force_entry")
	assert_true(sim.command.force_allowed.has(e.opening.index), "파괴 허가")
	assert_true(_until(sim, func() -> bool: return e.opening.is_open, 120.0, keep), "파괴해 열었다")
	assert_true(e.opening.forced, "파괴 개방")
	assert_true(_until(sim, func() -> bool: return _card(sim, "ENTRY-01") != null, 30.0, keep), "연 뒤 진입 허가 카드")
	assert_true(not sim.command.interior.crew_inside(crew.id), "허가 전에는 들어가지 않는다")
	_answer(sim, _card(sim, "ENTRY-01"), "entry_grant")
	assert_true(_until(sim, func() -> bool: return sim.command.interior.crew_inside(crew.id), 60.0, keep), "허가 뒤 진입")


func test_force_hold_waits_at_door() -> void:
	var sim := _sim()
	var e := _entry(sim, FRONT)
	var crew := sim.units.crews[0]
	sim.issue(CommandOrder.make("approach", [crew.id], e.index))
	var keep: Array[String] = ["ENTRY-FORCE-01"]
	assert_true(_until(sim, func() -> bool: return _card(sim, "ENTRY-FORCE-01") != null, 60.0, keep), "파괴 허가 카드")
	_answer(sim, _card(sim, "ENTRY-FORCE-01"), "force_hold")
	assert_true(not sim.command.approach.has(crew.id), "진입을 그만두고 문 앞 대기")
	sim.step_ticks(roundi(20.0 / SimClock.TICK_DT))
	assert_true(not e.opening.is_open, "부수지 않는다")


func test_open_only_opens_and_holds() -> void:
	var sim := _sim()
	var e := _entry(sim, FRONT)
	e.opening.locked = false
	var crew := sim.units.crews[0]
	sim.issue(CommandOrder.make("approach", [crew.id], e.index, Vector3i.ZERO, {"open_only": true}))
	var keep: Array[String] = []
	assert_true(_until(sim, func() -> bool: return not sim.events.of_type("door_opened_hold").is_empty(), 90.0, keep), "문을 열고 대기 보고")
	assert_true(e.opening.is_open, "열렸다")
	assert_true(sim.events.of_type("force_request").is_empty(), "잠기지 않은 문은 파괴 허가를 묻지 않는다")
	assert_true(sim.events.of_type("entry_request").is_empty(), "문만 열면 진입 허가를 묻지 않는다")
	sim.step_ticks(roundi(10.0 / SimClock.TICK_DT))
	assert_true(not sim.command.interior.crew_inside(crew.id), "들어가지 않는다")
