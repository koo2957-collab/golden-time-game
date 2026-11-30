extends TestSuite
## 위쪽 알림 칩 (2026-11-27 사용자 결정): 종류 아이콘·색, 그 자리를 알면 누르면 이동·지도 표시, 8초 뒤 사라짐


func _feed() -> Array:
	var sim := SimWorld.from_scenario(DEV_SCENARIO_PATH)
	var feed := NoticeFeed.new()
	feed.setup(sim)
	return [sim, feed]


func test_category_by_type() -> void:
	var r := _feed()
	var feed: NoticeFeed = r[1]
	assert_eq([feed.category_of("air_alarm"), feed.category_of("victim_found"), feed.category_of("hydrant_connected"),
		feed.category_of("statement"), feed.category_of("clue_found"), feed.category_of("door_opened")],
		["danger", "victim", "vehicle", "witness", "clue", "info"], "사건 종류마다 알림 종류")
	assert_eq([feed.category_of("radio", "대원 안전"), feed.category_of("radio", "구조대상자")], ["danger", "victim"], "무전은 우선순위로")
	assert_true(feed.color_of("danger") != feed.color_of("vehicle"), "종류마다 다른 색")
	feed.free()


func test_place_jump_and_expire() -> void:
	var r := _feed()
	var sim: SimWorld = r[0]
	var feed: NoticeFeed = r[1]
	var placed: Array = []
	var jumped: Array = []
	feed.placed.connect(func(pos: Vector2, lv: int, _c: Color, text: String, secs: float) -> void: placed.append([pos, lv, text, secs]))
	feed.jump.connect(func(pos: Vector2, lv: int) -> void: jumped.append([pos, lv]))
	# 관계인 진술: 그 관계인 자리 + 답을 말풍선으로 (더 오래)
	var w = sim.command.survey.witnesses[0]
	feed.push_event({"type": "statement", "time_s": 65, "witness": w.label(), "question": "안에 사람이 있습니까?", "text": "할머니가 안에 계세요"})
	assert_eq(placed.size(), 1, "자리를 아는 알림은 지도에 표시")
	assert_eq([placed[0][0], placed[0][2], placed[0][3]], [w.pos, "“할머니가 안에 계세요”", feed.bubble_s], "관계인 머리 위 말풍선에 답")
	feed.press(0)
	assert_eq(jumped, [[w.pos, sim.building.levels()[0]]], "칩을 누르면 그 자리로")
	# 자리를 모르는 알림: 지도 표시·이동 없음
	feed.push("둘러보기 끝", "clue")
	assert_eq([placed.size(), feed.items()[1].where.is_empty()], [1, true], "자리를 모르면 표시하지 않는다")
	feed.press(1)
	assert_eq(jumped.size(), 1, "자리를 모르면 눌러도 이동하지 않는다")
	# 차량
	var v = sim.units.vehicles[0]
	assert_eq(feed.where_of({"vehicle": v.display_name(sim.units.squads[v.squad_id].name)}).get("pos"), v.pos, "차량 이름 → 차 자리")
	# 대원 안전 무전: 보낸 조 자리
	var c0: Crew = sim.units.crews[0]
	assert_eq(feed.where_of({"type": "radio", "from": sim.units.crew_name(c0)}).get("pos"), c0.leader.pos, "무전은 보낸 조 자리")
	# 시간이 지나면 사라진다 (실제 시간 8초), 최대 개수
	for i in 6:
		feed.push("알림 %d" % i)
	assert_eq(feed.items().size(), feed.max_n, "한꺼번에 max 개까지")
	feed.step(feed.seconds - 0.5)
	assert_true(feed.items().size() == feed.max_n and feed.get_child(feed.get_child_count() - 1).modulate.a < 1.0, "사라지기 전 옅어진다")
	feed.step(1.0)
	assert_eq([feed.items().size(), feed.feed_text()], [0, ""], "8초 뒤 사라진다")
	feed.free()


## 일상 사건은 칩에 띄우지 않고 기록에만 (2026-11-30 사용자 결정) · 후착대 도착은 팀 초상 줄 깜빡임 + 대기 시간
func test_routine_log_only_and_arrival_strip() -> void:
	var r := _feed()
	var sim: SimWorld = r[0]
	var feed: NoticeFeed = r[1]
	assert_eq([feed.shows("door_opened"), feed.shows("hydrant_connected"), feed.shows("relay_connected"), feed.shows("aerial_deploying")],
		[false, false, false, false], "일상 사건은 칩에 띄우지 않는다")
	assert_eq([feed.shows("air_alarm"), feed.shows("victim_found"), feed.shows("statement"), feed.shows("clue_found"), feed.shows("tank_empty")],
		[true, true, true, true, true], "위험·구조대상자·관계인·단서·물 떨어짐은 칩으로")
	feed.free()
	# 후착대 도착: 팀 초상 줄
	var res := sim.command.resources
	res.clear_schedule()
	res.schedule("pump2", 0)
	var strip := TeamStrip.new()
	strip.setup(sim)
	var squad: Squad = null
	for i in roundi(60.0 / SimClock.TICK_DT):
		squad = sim.units.squad_by_key("pump2")
		if squad and res.is_staged(squad.id):
			break
		sim.step_ticks(1)
	assert_true(res.is_staged(squad.id), "준비: 후착대가 대기1단계에 선다")
	var crew_id := -1
	for c in sim.units.crews:
		if c.squad_id == squad.id:
			crew_id = c.id
	# 조장이 차에서 내리면 줄에 들어온다 (문으로 한 명씩 — 몇 초)
	for i in roundi(5.0 / SimClock.TICK_DT):
		if crew_id in strip.crews():
			break
		sim.step_ticks(1)
	assert_true(crew_id in strip.crews(), "후착대가 팀 초상 줄에 들어온다")
	assert_true(strip.just_arrived(crew_id), "막 도착하면 깜빡인다")
	sim.step_ticks(roundi((strip.arrival_flash_s + 40.0) / SimClock.TICK_DT))
	assert_true(not strip.just_arrived(crew_id), "arrival_flash_s 뒤에는 깜빡이지 않는다")
	assert_true(strip.staged_seconds(crew_id) >= strip.arrival_flash_s + 40.0, "대기1단계에서 기다린 시간 (결과: %.1f초)" % strip.staged_seconds(crew_id))
	assert_eq(TeamStrip.clock_text(45.0), "0:45", "대기 시간 글")
	res.commit(squad.id, sim.clock.tick)
	assert_eq(strip.staged_seconds(crew_id), -1.0, "투입하면 대기 시간을 지운다")
	strip.free()
