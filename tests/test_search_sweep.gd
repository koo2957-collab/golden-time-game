extends TestSuite
## 층 인명검색이 방을 놓치지 않게 (2026-12-19 사용자 결정 — 검색 묶음 1~4)
## ① 교차탐색 (SOP 202-5.2): 초진 전 발화층·직상층은 다른 출동대가 본 방도 다시 본다
## ② 같은 층의 조들은 다른 조가 맡은 방을 빼고 나눠 맡는다 (소방전술2 구조 5편 1장 2절, 소방전술1 고층 '층을 나눠 할당')
## ③ 길이 막혀 둘레 일부를 못 본 방은 검색 완료로 치지 않고 '일부 미검색'을 알린 뒤 다시 간다 (교재 ⑦)
## ④ 가는 길의 방이 화염으로 막히면 층 검색 전체를 멈추지 않고 그 너머만 건너뛴다

const HALL := "1F_hall"
const ROOM1 := "1F_room1"


func _room(sim: SimWorld, id: String) -> Compartment:
	for c in sim.fire.comps:
		if c.id == id:
			return c
	return null


func _sim() -> SimWorld:
	var sim := SimWorld.from_scenario(DEV_SCENARIO_PATH, false)
	open_all_doors(sim)
	return sim


func test_cross_search_on_danger_floors() -> void:
	var sim := _sim()
	var tac := sim.tactical
	var c0: Crew = sim.units.crews[0]  # 진압1 (출동대 0)
	var c2: Crew = sim.units.crews[2]  # 구조1 (출동대 1)
	assert_true(c0.squad_id != c2.squad_id, "다른 출동대 두 조")
	var room1 := _room(sim, ROOM1)
	for r in sim.fire.comps:
		if r.level == 1 and not r.cells.is_empty() and not sim.fire.is_exposure_comp(r):
			sim.rescue.mark_searched(r, c0, 10)
	assert_true(tac.room_searched(room1, -1, c0.squad_id), "같은 출동대에게는 이미 본 방")
	assert_true(not tac.room_searched(room1, -1, c2.squad_id), "다른 출동대에게는 발화층 방을 교차탐색으로 다시 본다")
	assert_true(tac.room_searched(room1, -1), "출동대를 모르면(다음 임무 권하기) 본 방")
	# 후착 출동대에게 발화층 검색을 시키면 바로 '완료'로 끝나지 않고 방으로 간다
	tac.order("search_floor", c2.id, Vector3i(13, 17, 1), 20)
	var t := tac.task_of_crew(c2.id)
	assert_true(t != null and t.room >= 0, "후착대가 발화층을 다시 검색하러 간다")
	assert_eq(sim.events.of_type("tactical_done").size(), 0, "바로 '검색 완료'를 보고하지 않는다")
	# 두 출동대가 보면 끝 — 이번 검색은 교차탐색으로 기록
	sim.rescue.mark_searched(room1, c2, 30)
	assert_true(tac.room_searched(room1, -1, c2.squad_id), "두 출동대가 본 방은 끝")
	var done: Array = sim.events.of_type("search_done")
	assert_true(bool(done[-1].get("cross", false)), "교차탐색으로 기록")
	# 위험지역(발화층·직상층)이 아니면 다시 보지 않는다
	tac.fire_level = func() -> int: return 5
	var kitchen := _room(sim, "1F_kitchen")
	assert_true(tac.room_searched(kitchen, -1, c2.squad_id), "위험지역이 아닌 층은 다른 출동대가 본 방을 건너뛴다")


func test_two_crews_split_the_floor() -> void:
	var sim := _sim()
	var tac := sim.tactical
	var a: Crew = sim.units.crews[2]
	var b: Crew = sim.units.crews[3]
	tac.order("search_floor", a.id, Vector3i(13, 17, 1), 0)
	tac.order("search_floor", b.id, Vector3i(13, 17, 1), 0)
	var ta := tac.task_of_crew(a.id)
	var tb := tac.task_of_crew(b.id)
	assert_true(ta != null and tb != null, "두 조 모두 층 검색")
	if ta != null and tb != null:
		assert_true(ta.room != tb.room, "다른 조가 맡은 방은 빼고 고른다 (%s / %s)" % [sim.fire.comps[ta.room].id, sim.fire.comps[tb.room].id])


func test_partial_room_is_not_done() -> void:
	var sim := _sim()
	var tac := sim.tactical
	var c: Crew = sim.units.crews[2]
	var room1 := _room(sim, ROOM1)
	var cell: Vector3i = Vector3i(room1.cells[0].x, room1.cells[0].y, 1)
	for attempt in 2:
		assert_true(sim.rescue.order_search(c.id, cell, sim.clock.tick), "방1 검색 시작")
		sim.rescue.searches[0].missed = 1  # 둘레 한 곳에 길이 없었다
		for i in roundi(180.0 / SimClock.TICK_DT):
			sim.step_ticks(1)
			if sim.rescue.task_of_crew(c.id) == null:
				break
		if attempt == 0:
			assert_eq(sim.events.of_type("search_partial").size(), 1, "일부 미검색을 알린다")
			assert_true(room1.searched_tick < 0, "검색 완료로 치지 않는다")
			assert_true(tac.partial_skipping(room1.index, sim.clock.tick), "층 검색은 잠시 다른 실 먼저")
		else:
			var done: Array = sim.events.of_type("search_done")
			assert_true(not done.is_empty() and bool(done[-1].get("partial", false)), "다시 가도 막히면 '일부 미검색'인 채 마친다")
			assert_true(room1.searched_tick >= 0, "정한 횟수 뒤에는 마친다")


func test_blocked_on_the_way_skips_only_beyond() -> void:
	var sim := _sim()
	var tac := sim.tactical
	var c: Crew = sim.units.crews[2]
	var hall := _room(sim, HALL)
	tac.order("search_floor", c.id, Vector3i(13, 17, 1), 0)
	var t := tac.task_of_crew(c.id)
	assert_true(t != null, "층 검색")
	if t == null:
		return
	if t.room == hall.index:
		# 복도가 첫 방이면 다른 방을 목표로 바꿔 둔다 (가는 길에 복도가 막힌 경우를 만든다)
		t.room = _room(sim, ROOM1).index
	var target := t.room
	var at := Vector3i(hall.cells[0].x, hall.cells[0].y, 1)
	tac.halt_for_heat(c.id, 0, "x", at)
	assert_eq(sim.events.of_type("tactical_halt").size(), 0, "층 검색 전체를 멈추고 지시를 기다리지 않는다")
	var sk: Array = sim.events.of_type("search_skipped")
	assert_true(not sk.is_empty() and str(sk[-1].text).contains("지나갈 수 없어"), "막힌 방 너머를 건너뛴다고 알린다")
	assert_true(tac.heat_skipped.has(hall.index), "막힌 방(복도)을 기억")
	assert_true(tac.beyond_skipped.has(target), "너머의 방은 '너머 미검색'")
	# 다음: 복도를 지나지 않고 갈 수 있는 방을 검색하거나, 없으면 남은 방을 알리며 마친다
	var next_room := -1
	for i in roundi(90.0 / SimClock.TICK_DT):
		sim.step_ticks(1)
		var nt := tac.task_of_crew(c.id)
		if nt != null and nt.room != target:
			next_room = nt.room
			break
	var texts: Array = sim.events.of_type("tactical_done").map(func(e: Dictionary) -> String: return str(e.text))
	print("    다음 방 %s · 완료 보고 %s" % [sim.fire.comps[next_room].id if next_room >= 0 else "-", str(texts)])
	if next_room >= 0:
		assert_true(next_room != hall.index, "막힌 복도로 가지 않는다")
	else:
		assert_true(texts.any(func(s: String) -> bool: return s.contains("너머 미검색")), "남은 방을 '화염 너머 미검색'으로 알린다")


## ⑤ 초진 전에는 불타는 방을 지나야만 닿는 방을 검색하지 않는다 (2026-12-20 사용자 결정 A — 게임 설정값).
## 불타는 방 자체는 검색한다 (SOP 202-3.1.2 화점실 먼저). 완료 보고에 '화점 너머, 진압 뒤 검색'
func test_no_search_past_burning_room_before_knockdown() -> void:
	var sim := _sim()
	var tac := sim.tactical
	var c: Crew = sim.units.crews[2]
	# 복도(방마다 이어진 가운데 방)를 타는 방으로 표시한다 — 복도에는 탈 것이 없어 타는 칸 목록에 직접 넣는다
	var hot := _room(sim, HALL)
	var cell: Vector2i = hot.cells[0]
	sim.fire.grid.burning.append(sim.fire.grid.index(1, cell.x, cell.y))
	assert_true(tac._burning_rooms().has(hot.index), "복도가 탄다")
	# 조를 1층 방마다 세워 보고, 복도를 지나야만 닿는 방이 생기는 자리를 찾는다 (밖에서는 출입문이 여럿이라 돌아간다)
	var loose := {}
	var strict := {}
	var beyond: Array = []
	for r in sim.fire.comps:
		if r.level != 1 or r.cells.is_empty() or r.index == hot.index:
			continue
		c.leader.level = 1
		c.leader.pos = Vector2(r.cells[0]) + Vector2(0.5, 0.5)
		loose = tac._reachable_rooms(c, 0, true)
		strict = tac._reachable_rooms(c, 0)
		beyond.clear()
		for k: int in loose:
			if k >= 0 and not strict.has(k):
				beyond.append(sim.fire.comps[k].id)
		if not beyond.is_empty():
			break
	assert_true(strict.has(hot.index), "불타는 방 자체는 닿는다 (화점실 검색)")
	print("    복도 너머라 초진 전 검색 안 함: %s" % [beyond])
	assert_true(not beyond.is_empty(), "복도를 지나야만 닿는 방은 빠진다")
	var left := tac._floor_left_text(c, 1, 0)
	assert_true(left.contains("화점 너머, 진압 뒤 검색"), "완료 보고에 남긴다 (%s)" % left)
	# 초진 뒤에는 다시 닿는다
	tac.knockdown_tick = func() -> int: return 0
	assert_eq(tac._reachable_rooms(c, 0).size(), loose.size(), "초진 뒤에는 불난 방을 지나 검색")


## 구조대상자·쓰러진 대원에게 가다 열기로 막히면 층 검색 방을 건너뛰지 않고 멈춰 지시를 기다린다 (2026-12-20)
func test_rescue_blocked_does_not_skip_search_room() -> void:
	var sim := _sim()
	var tac := sim.tactical
	var c: Crew = sim.units.crews[2]
	var hall := _room(sim, HALL)
	tac.order("search_floor", c.id, Vector3i(13, 17, 1), 0)
	assert_true(tac.task_of_crew(c.id) != null, "층 검색")
	tac.halt_for_heat(c.id, 0, "구조대상자 쪽", Vector3i(hall.cells[0].x, hall.cells[0].y, 1), true)
	assert_eq(sim.events.of_type("search_skipped").size(), 0, "검색할 방을 건너뛰었다고 알리지 않는다")
	assert_eq(sim.events.of_type("tactical_halt").size(), 1, "멈추고 지시를 기다린다")
	assert_true(tac.beyond_skipped.is_empty() and tac.heat_skipped.is_empty(), "건너뛴 방 기록 없음")
