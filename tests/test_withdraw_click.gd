extends TestSuite
## 건물 안 조를 고른 채 바깥 땅 우클릭 = 철수 (2026-12-09 사용자 결정): 저마다 가까운 출구로 나와 누른 자리로 모인다.
## F 철수와 같은 철수 명령·기록. 밖에 있는 조는 그 자리로 이동.

const SCENARIO := "res://data/scenarios/sop214_1_day_living.json"


## 건물 안 바닥 칸 (출구에서 조금 떨어진 곳)
func _inside_cell(sim: SimWorld) -> Vector2i:
	var lv: int = sim.building.levels()[0]
	for room: Dictionary in sim.building.rooms(lv):
		var c: Vector2i = (room.rect as Rect2i).get_center()
		if sim.pathfinder.passable(lv, c.x, c.y) and sim.command.interior.indoor(lv, Vector2(c) + Vector2(0.5, 0.5)):
			return c
	return Vector2i(-1, -1)


## 바깥 길 칸 하나 (차도·인도)
func _outside_cell(sim: SimWorld, near: Vector2i) -> Vector2i:
	var lv: int = sim.building.levels()[0]
	var best := Vector2i(-1, -1)
	var best_d := INF
	for y in range(0, 70):
		for x in range(0, 100):
			if sim.building.cell(lv, x, y) in BuildingData.OUTDOOR and sim.pathfinder.passable(lv, x, y):
				var d := Vector2(x, y).distance_to(Vector2(near))
				if d > 12.0 and d < best_d:
					best_d = d
					best = Vector2i(x, y)
	return best


func _place(c: Crew, level: int, cell: Vector2i) -> void:
	for ff in c.members():
		ff.aboard = false
		ff.path.clear()
		ff.level = level
		ff.prev_level = level
		ff.pos = Vector2(cell) + Vector2(0.5, 0.5)
		ff.prev_pos = ff.pos


func _setup() -> Array:
	var sim := SimWorld.from_scenario(SCENARIO, false)
	sim.step_ticks(5)
	for v in sim.units.vehicles:
		v.away = false
	# 들어올 때 연 문 — 모든 문을 열어 둔다 (닫히고 잠긴 채면 나갈 길이 없어 '퇴로 차단')
	for o in sim.fire.openings:
		if o.kind == Opening.Kind.DOOR:
			o.locked = false
			o.is_open = true
	sim.doors.sync_blocking()
	var lv: int = sim.building.levels()[0]
	var inside := _inside_cell(sim)
	var crew: Crew = sim.units.crews[0]
	_place(crew, lv, inside)
	var sel := SelectionController.new()
	sel.sim = sim
	sel.projection = IsoProjection.new()
	sel.level = lv
	return [sim, crew, sel, inside]


func test_right_click_outside_withdraws_then_rallies() -> void:
	var s := _setup()
	var sim: SimWorld = s[0]
	var crew: Crew = s[1]
	var sel: SelectionController = s[2]
	var inside: Vector2i = s[3]
	assert_true(inside.x >= 0 and sim.command.interior.crew_inside(crew.id), "조가 건물 안에 있다")
	var spot := _outside_cell(sim, inside)
	assert_true(spot.x >= 0, "바깥 길 칸이 있다")
	sel._set_selection([crew.id] as Array[int], [] as Array[int])
	var done := sel._issue_crew_right_click(sel.projection.to_screen(Vector2(spot) + Vector2(0.5, 0.5)))
	assert_true(done, "바깥 땅 우클릭이 지시로 처리된다 (전에는 '시킬 일이 없습니다')")
	sim.step_ticks(1)
	assert_true(sim.command.safety.withdrawing.has(crew.id), "철수를 시작했다")
	assert_true(sim.command.safety.rally.has(crew.id), "나온 뒤 모일 자리가 적혀 있다")
	assert_true(not sim.events.of_type("withdraw").is_empty(), "F 철수와 같은 철수 기록")
	var lv: int = sim.building.levels()[0]
	var arrived := false
	for i in roundi(180.0 / SimClock.TICK_DT):
		sim.step_ticks(1)
		if not sim.command.interior.crew_inside(crew.id) and not crew.leader.is_moving() \
				and crew.leader.pos.distance_to(Vector2(spot) + Vector2(0.5, 0.5)) <= 3.0:
			arrived = true
			break
	assert_true(arrived, "가까운 출구로 나와 누른 자리로 모였다 (%s, 층 %d)" % [crew.leader.pos, lv])
	sel.free()


## F 철수(대상 없음)는 모일 자리를 적지 않는다 — 출구 앞에서 멈춘다 (예전 그대로)
func test_f_withdraw_has_no_rally() -> void:
	var s := _setup()
	var sim: SimWorld = s[0]
	var crew: Crew = s[1]
	var sel: SelectionController = s[2]
	sim.issue(TacticalCommand.make("withdraw", [crew.id] as Array[int]))
	sim.step_ticks(1)
	assert_true(sim.command.safety.withdrawing.has(crew.id), "철수를 시작했다")
	assert_true(not sim.command.safety.rally.has(crew.id), "모일 자리는 없다")
	sel.free()


## 새 지시를 받으면 모일 자리는 잊는다
func test_new_order_forgets_rally() -> void:
	var s := _setup()
	var sim: SimWorld = s[0]
	var crew: Crew = s[1]
	var sel: SelectionController = s[2]
	var inside: Vector2i = s[3]
	var spot := _outside_cell(sim, inside)
	sim.issue(TacticalCommand.make("withdraw", [crew.id] as Array[int], Vector3i(spot.x, spot.y, sim.building.levels()[0])))
	sim.step_ticks(1)
	assert_true(sim.command.safety.rally.has(crew.id), "모일 자리를 적었다")
	sim.issue(TacticalCommand.make("hold", [crew.id] as Array[int]))
	sim.step_ticks(1)
	assert_true(not sim.command.safety.rally.has(crew.id), "대기 지시를 받으면 잊는다")
	sel.free()
