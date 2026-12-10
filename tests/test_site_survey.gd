extends TestSuite
## M5c: 360° 둘러보기 (SOP 101-2.2, 102-2.2), 관계인 진술 (202-1.2, 2.1), 물증 (202-2.3), 현장지휘소 (104-1.3), 보완 보고

const NEIGHBOR := 0
const RELATIVE := 1


func _sim() -> SimWorld:
	var sim := SimWorld.from_scenario(DEV_SCENARIO_PATH)
	sim.command.resources.clear_schedule()
	return sim


func _put_commander(sim: SimWorld, at: Vector2) -> void:
	var c := sim.command.commander
	c.path.clear()
	c.pos = at
	c.prev_pos = at


func _texts(sim: SimWorld, type: String) -> Array[String]:
	var out: Array[String] = []
	for e in sim.events.of_type(type):
		out.append(SimEventLog.describe_text(e))
	return out


func test_walk_around_reveals_faces() -> void:
	var sim := _sim()
	var survey := sim.command.survey
	sim.step_ticks(1)
	assert_eq(survey.faces_seen.keys(), ["A"], "도착 위치(A면 앞)에서는 A면만 보인다")
	assert_true(not "위험물(가스 등)" in sim.command.observed_truth().hazards, "C면을 보기 전에는 LPG를 모른다")
	sim.issue(CommandOrder.make("survey"))
	sim.step_ticks(1)
	assert_true(not sim.command.commander.path.is_empty(), "둘러보기 경로")
	for i in 1200:
		if sim.command.commander.path.is_empty():
			break
		sim.step_ticks(1)
	var walk_s := sim.clock.tick * SimClock.TICK_DT
	assert_eq(survey.faces_seen.size(), 4, "한 바퀴 돌면 네 면 모두 확인")
	assert_true(walk_s > 30.0 and walk_s < 90.0, "둘러보기에는 시간이 든다 (%.0f초)" % walk_s)
	assert_true(sim.building.cell(1, floori(sim.command.commander.pos.x), floori(sim.command.commander.pos.y)) in BuildingData.OUTDOOR, "건물 밖으로만 돈다")
	assert_eq(sim.events.of_type("site_info_found").size(), 1, "C면 정보 발견")
	assert_true("위험물(가스 등)" in sim.command.observed_truth().hazards, "확인한 위험 요소는 상황보고 ④ 정답에 들어간다")


func test_lit_window_clue() -> void:
	var sim := _sim()
	sim.step_ticks(1)
	var clues := _texts(sim, "clue_found")
	assert_true(clues.size() == 1 and clues[0].contains("2층 방3"), "A면 창으로 2층 방3 실내등이 보인다 (%s)" % [clues])
	assert_true(not sim.command.survey.lit_windows().is_empty(), "불빛 나는 창")
	for o in sim.command.survey.lit_windows():
		assert_eq(sim.command.survey.face_of_opening(o), "A", "확인한 면의 창만")


func test_witness_questions() -> void:
	var sim := _sim()
	var survey := sim.command.survey
	_put_commander(sim, Vector2(12.5, 26.5))
	sim.issue(CommandOrder.make("ask", [], NEIGHBOR, Vector3i.ZERO, {"questions": ["victims"]}))
	sim.step_ticks(1)
	assert_eq(sim.events.of_type("ask_too_far").size(), 1, "멀리서는 질문할 수 없다")
	_put_commander(sim, Vector2(3.5, 37.5))
	sim.issue(CommandOrder.make("ask", [], NEIGHBOR, Vector3i.ZERO, {"questions": ["victims", "origin"]}))
	sim.step_ticks(1)
	# 바로 답한다 (2026-11-26 사용자 — ask_s 0)
	assert_eq(sim.events.of_type("statement").size(), 2, "두 질문에 바로 답한다")
	assert_true(survey.asking().is_empty(), "질문 끝")
	# 가족은 나중에 온다
	_put_commander(sim, Vector2(34.5, 37.5))
	assert_true(survey.witness_at(Vector2(35.5, 37.5), sim.clock.tick) < 0, "아직 도착 전")
	sim.step_ticks(1500)
	assert_eq(sim.events.of_type("witness_arrived").size(), 1, "가족 도착")
	_put_commander(sim, Vector2(34.5, 37.5))
	sim.issue(CommandOrder.make("ask", [], RELATIVE, Vector3i.ZERO, {"questions": ["victims", "hazards"]}))
	sim.step_ticks(1 + roundi(16.5 / SimClock.TICK_DT))
	assert_eq(survey.reported_rooms.keys(), ["1F_room1"], "진술에 나온 방 표시")
	assert_true("위험물(가스 등)" in survey.known_hazards(), "믿을 만한 진술의 위험 요소")
	assert_true(not survey.face_seen("C"), "C면을 보지 않아도 진술로 안다")
	var log_kinds: Array[String] = []
	for entry in survey.log:
		if not entry.kind in log_kinds:
			log_kinds.append(entry.kind)
	assert_true("진술" in log_kinds and "물증" in log_kinds, "현장 정보 기록 (%s)" % [log_kinds])


func test_front_door_shoes() -> void:
	var sim := _sim()
	sim.step_ticks(10)
	assert_true(_texts(sim, "clue_found").size() == 1, "잠긴 현관은 신발이 보이지 않는다")
	open_all_doors(sim)
	_put_commander(sim, Vector2(13.5, 21.5))
	sim.step_ticks(10)
	var clues := _texts(sim, "clue_found")
	assert_true(clues.size() == 2 and clues[1].contains("신발 2켤레"), "현관이 열리면 신발 수 확인 (%s)" % [clues])


func test_command_post_evaluation() -> void:
	var sim := _sim()
	var survey := sim.command.survey
	sim.step_ticks(roundi(31.0 / SimClock.TICK_DT))
	var posts := sim.events.of_type("command_post")
	assert_eq(posts.size(), 1, "30초 머문 곳을 현장지휘소로 판정")
	var p := posts[0]
	assert_eq([p.observe, p.safety, p.route], ["보통", "안전", "양호"], "A면만 보임 · 보도 (지도 A안: 앞마당 6m 뒤라 건물 높이 밖) (%s)" % [p])
	var corner := survey.evaluate_post(Vector2(36.5, 25.5), 1)
	assert_eq(corner.observe, "좋음", "모서리에서는 두 면 (%s)" % [corner])
	assert_eq(corner.faces, "A·D", "A·D면")
	assert_eq(survey.evaluate_post(Vector2(6.5, 43.5), 1).route, "방해 (차도 위)", "차도 위는 차량 동선 방해")
	assert_eq(survey.evaluate_post(Vector2(70.5, 56.5), 1).route, "방해 (대기 장소)", "대기 장소 (동쪽 길 건너 공터, 2026-12-09)")
	assert_eq(survey.evaluate_post(Vector2(13.5, 21.5), 1).safety, "위험", "건물 바로 앞은 위험반경")
	assert_eq(survey.evaluate_post(Vector2(13.5, 34.5), 1).safety, "안전", "건물 높이(6m) 밖")
	assert_true(survey.fixed_s >= 30.0, "고정 지휘 시간 기록")


func test_update_report() -> void:
	var sim := _sim()
	var answers := {
		"fire": "연기만 확인", "victims": "있음", "use": "단독주택", "floors": "2층",
		"structure": "벽돌조", "hazards": [], "activities": ["인명검색"],
		"strategy": CommandSystem.Strategy.OFFENSIVE, "support": "불필요", "access": "진입 가능, 회차 불가",
	}
	sim.issue(CommandOrder.make("update_report", [], 0, Vector3i.ZERO, {"victims": "있음", "hazards": []}))
	sim.step_ticks(1)
	assert_true(not sim.command.radio.busy(), "선언 전에는 보완 보고 없음")
	sim.issue(CommandOrder.make("declare", [], 0, Vector3i.ZERO, answers))
	for i in 600:
		if sim.command.declared():
			break
		sim.step_ticks(1)
	sim.command.survey.faces_seen["C"] = 0
	sim.command.survey._see_face("C", sim.clock.tick)
	sim.issue(CommandOrder.make("update_report", [], 0, Vector3i.ZERO, {"victims": "있음", "hazards": ["위험물(가스 등)"]}))
	for i in 600:
		if not sim.command.report_updates.is_empty():
			break
		sim.step_ticks(1)
	var u := sim.command.report_updates
	assert_eq(u.size(), 1, "보완 보고 송신")
	assert_eq([u[0].correct, u[0].scored], [2, 2], "새로 확인한 위험 요소까지 맞게 보고")
	var last := sim.command.radio.history.filter(func(m: Radio.Message) -> bool: return m.body.begins_with("상황 보완"))
	assert_true(not last.is_empty() and last[0].body.contains("위험물(가스 등)"), "무전 본문")


## 지휘관을 고른 채 관계인 우클릭 (2026-11-26 사용자 결정): 걸어가서 질문 거리에 들어서면 멈추고 질문 창을 연다
func test_right_click_witness_walks_then_asks() -> void:
	var sim := _sim()
	_put_commander(sim, Vector2(12.5, 26.5))
	var sel := SelectionController.new()
	sel.sim = sim
	var opened: Array[int] = []
	sel.witness_clicked.connect(func(i: int) -> void: opened.append(i))
	assert_true(not sim.command.survey.in_ask_range(NEIGHBOR), "처음에는 멀다")
	sel.walk_to_ask(NEIGHBOR)
	sim.step_ticks(1)
	assert_true(not sim.command.commander.path.is_empty(), "관계인 쪽으로 걷기 시작")
	for i in roundi(30.0 / SimClock.TICK_DT):
		sim.step_ticks(1)
		sel._step_ask_walk()
		if not opened.is_empty():
			break
	assert_eq(opened, [NEIGHBOR] as Array[int], "닿으면 질문 창")
	assert_true(sim.command.survey.in_ask_range(NEIGHBOR), "질문 거리 안에서 멈췄다")
	assert_true(sim.command.commander.path.is_empty(), "더 걷지 않는다")
	# 가까이 있으면 바로 연다
	sel.walk_to_ask(NEIGHBOR)
	assert_eq(opened.size(), 2, "질문 거리 안이면 바로 질문 창")
	sel.free()


## 2026-12-09 사용자: 관계인은 우클릭으로 (아무것도 안 골랐어도 지휘관이 간다) — 누르면 땅 핑이 아니라 그 사람 둘레 표시,
## 왼쪽 클릭으로는 질문 창이 바로 뜨지 않는다
func test_right_click_witness_marks_person_and_left_click_does_not_ask() -> void:
	var sim := _sim()
	_put_commander(sim, Vector2(12.5, 26.5))
	var sel := SelectionController.new()
	sel.sim = sim
	sel.projection = IsoProjection.new()
	sel.level = sim.building.levels()[0]
	var opened: Array[int] = []
	var notes: Array[String] = []
	sel.witness_clicked.connect(func(i: int) -> void: opened.append(i))
	sel.notice.connect(func(t: String) -> void: notes.append(t))
	var w = sim.command.survey.witnesses[NEIGHBOR]
	var at: Vector2 = sel.projection.to_screen(w.pos, sel.projection.pick_height_m)
	assert_eq(sel._witness_at(at), NEIGHBOR, "그 자리에 관계인")
	# 왼쪽 클릭: 묻지 않고 방법만 알린다
	sel._click_select(at, false)
	assert_true(opened.is_empty(), "왼쪽 클릭으로는 질문 창이 뜨지 않는다")
	assert_true(not notes.is_empty() and notes[-1].contains("우클릭"), "우클릭으로 묻는다고 알림 (%s)" % [notes])
	# 아무것도 안 고른 채 우클릭: 지휘관이 걸어간다 + 그 사람 둘레 표시
	var mark := sel._click_begin()
	sel._issue_right_click(at)
	sel._click_end(mark, at, true)
	assert_eq(sel._ask_walk, NEIGHBOR, "지휘관이 묻으러 간다")
	assert_eq(str(sel._pings[-1].kind), "ask", "땅 핑이 아니라 관계인 표시")
	var feet: Vector2 = sel.projection.to_screen(w.pos)
	assert_true((sel._pings[-1].pos as Vector2).distance_to(feet) < 0.5, "표시는 관계인 발밑")
	for i in roundi(30.0 / SimClock.TICK_DT):
		sim.step_ticks(1)
		sel._step_ask_walk()
		if not opened.is_empty():
			break
	assert_eq(opened, [NEIGHBOR] as Array[int], "닿으면 질문 창")
	sel.free()


## 2026-12-10 사용자: 관계인에게 물으면 머리 위 글자가 겹친다 — 답 말풍선은 한 사람에 하나(새 답으로 바꿔 끼움),
## 꼬리는 이름표 위를 가리키고, '질문' 글자도 이름표보다 위
func test_witness_bubbles_do_not_stack() -> void:
	var sim := _sim()
	var sel := SelectionController.new()
	sel.sim = sim
	sel.projection = IsoProjection.new()
	sel.level = sim.building.levels()[0]
	var w = sim.command.survey.witnesses[NEIGHBOR]
	var lv: int = sim.building.levels()[0]
	sel.notice_ping(w.pos, lv, Color.WHITE, "“첫 답”", 6.0)
	sel.notice_ping(w.pos, lv, Color.WHITE, "“둘째 답”", 6.0)
	var notes := sel._pings.filter(func(p: Dictionary) -> bool: return str(p.kind) == "notice")
	assert_eq(notes.size(), 1, "같은 사람 말풍선은 하나")
	assert_eq(str(notes[0].text), "“둘째 답”", "새 답으로 바꿔 끼운다")
	var at: Dictionary = sel._witness_screen(NEIGHBOR)
	assert_true(float(notes[0].lift) >= float(at.label), "말풍선이 이름표 위 (lift %.0f ≥ 이름표 %.0f)" % [notes[0].lift, at.label])
	assert_true(float(at.label) > float(at.h), "이름표는 머리 위")
	# 다른 자리(사람 아님) 알림은 예전처럼 띄우지 않는다
	sel.notice_ping(w.pos + Vector2(10, 0), lv, Color.WHITE, "다른 곳", 6.0)
	var other: Array = sel._pings.filter(func(p: Dictionary) -> bool: return str(p.text) == "다른 곳")
	assert_eq(float(other[0].lift), 0.0, "사람이 아닌 자리는 그대로")
	sel.free()


## 마우스 올림: 노란 원통 대신 층 그림이 사람 외곽선을 그린다 — 선택 쪽은 마우스 아래 관계인 번호를 알려 준다
func test_hovered_witness_reported() -> void:
	var sim := _sim()
	var sel := SelectionController.new()
	sel.sim = sim
	assert_eq(sel.hovered_witness(), -1, "처음엔 없음")
	sel._g_obj = {"kind": "witness", "witness": NEIGHBOR}
	assert_eq(sel.hovered_witness(), NEIGHBOR, "마우스 아래 관계인")
	sel._g_obj = {"kind": "door"}
	assert_eq(sel.hovered_witness(), -1, "다른 대상이면 없음")
	sel.free()
