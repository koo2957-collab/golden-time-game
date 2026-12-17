extends TestSuite
## M7c-1: 튜토리얼 시나리오·단계 안내판

const TUTORIAL := "res://data/scenarios/tutorial_basics.json"


func _ui(sim: SimWorld) -> TutorialUi:
	var sel := SelectionController.new()
	var ui := TutorialUi.new()
	ui.setup(sim, sel, str(sim.scenario.tutorial))
	return ui


func test_tutorial_scenario_valid_and_first() -> void:
	var errors := ScenarioLoader.validate(TUTORIAL)
	assert_true(errors.is_empty(), "튜토리얼 시나리오 오류 없음 (%s)" % [errors])
	var list := ScenarioLoader.list()
	assert_eq(str(list[0].path), TUTORIAL, "시작 화면 맨 위가 튜토리얼")
	var sim := SimWorld.from_scenario(TUTORIAL)
	assert_eq(sim.rescue.victims.size(), 1, "구조대상자는 아이 한 명")


func test_steps_advance_in_order() -> void:
	var sim := SimWorld.from_scenario(TUTORIAL)
	var ui := _ui(sim)
	assert_true(ui.steps.size() >= 10, "단계 %d개" % ui.steps.size())
	ui.check()
	assert_eq(ui.index, 0, "처음에는 출동 지령 단계")
	sim.step_ticks(40)
	ui.check()
	assert_eq(str(ui.current().check), "declared", "시간이 지나면 지휘권 선언 단계")
	# 뒤 단계(진입 명령)를 먼저 해도 앞 단계가 끝나기 전에는 넘어가지 않는다
	sim.events.add(sim.clock.tick, "entry_ordered", {})
	ui.check()
	assert_eq(str(ui.current().check), "declared", "앞 단계가 먼저")
	ui.selection.free()
	ui.free()


func test_completed_steps_skip_and_finish() -> void:
	var sim := SimWorld.from_scenario(TUTORIAL)
	var ui := _ui(sim)
	var data: Dictionary = JsonData.load_file(str(sim.scenario.tutorial))
	sim.step_ticks(40)
	# 시뮬레이션 진행 없이 기록만 더한다 (무전 보고로 읽히지 않게 마지막에)
	for s: Dictionary in data.steps:
		if s.check == "event":
			sim.events.add(sim.clock.tick, str(s.event), {})
	ui.check()
	assert_eq(str(ui.current().check), "declared", "선언 전에는 멈춤")
	assert_true(not ui.finished, "아직 끝나지 않음")
	ui.selection.free()
	ui.free()


## 2026-12-07 사용자 결정: 한 줄에 한 문장, 짧게 (할 일 4줄·참고 3줄까지, 한 줄 26자 이내)
func test_step_lines_short() -> void:
	var data: Dictionary = JsonData.load_file("res://data/tutorial/basics.json")
	const MAX_CHARS := 26
	for s: Dictionary in data.steps:
		var title := str(s.title)
		assert_true(not s.has("text"), "%s: 긴 문단(text) 대신 do 줄" % title)
		var todo: Array = s.get("do", [])
		var note: Array = s.get("note", [])
		assert_true(todo.size() >= 1 and todo.size() <= 4, "%s: 할 일 1~4줄 (%d)" % [title, todo.size()])
		assert_true(note.size() <= 3, "%s: 참고 3줄까지 (%d)" % [title, note.size()])
		for line: Variant in todo + note:
			assert_true(str(line).length() <= MAX_CHARS, "%s: '%s' %d자 > %d" % [title, line, str(line).length(), MAX_CHARS])
		if s.has("why"):
			assert_true(str(s.why).length() <= MAX_CHARS, "%s: 근거 '%s' 짧게" % [title, s.why])
	# 안내판 글: 할 일마다 한 줄, 여러 줄이면 ①② 번호
	var text := TutorialUi.step_text(data.steps[2], 3, data.steps.size())
	assert_true(text.contains("① ") and text.contains("③ "), "할 일 번호")
	assert_true(text.split("\n").size() >= 3 + (data.steps[2].do as Array).size(), "한 줄에 한 문장")


## 안내판 자리는 Hud 가 정한다 (왼쪽 열 맨 위) — place()로 옮기고 bottom()으로 아래 끝을 알린다
func test_place_and_bottom() -> void:
	var sim := SimWorld.from_scenario(TUTORIAL)
	var ui := _ui(sim)
	ui.place(Vector2(16.0, 40.0))
	assert_eq(ui._panel.position, Vector2(16.0, 40.0), "왼쪽 위")
	assert_eq(ui._panel.custom_minimum_size.x, TutorialUi.WIDTH, "폭")
	assert_true(ui.bottom() >= 40.0, "아래 끝은 위 끝보다 아래")
	ui.visible = false
	assert_eq(ui.bottom(), 0.0, "숨기면 자리를 차지하지 않음")
	ui.selection.free()
	ui.free()


## 2026-12-13 사용자 결정: focus·allow 는 있는 단추 id 만 (지휘관 명령 묶음·세부·확인 단추 · 지휘관 초상·상황판·무전)
func test_focus_ids_exist() -> void:
	var data: Dictionary = JsonData.load_file("res://data/tutorial/basics.json")
	var known := {"commander": true, "board": true, "radio": true}
	for g: Dictionary in CommandCard.load_board():
		known[str(g.id)] = true
		for it: Dictionary in g.get("items", []):
			known[str(it.id)] = true
	for it: Dictionary in CommandCard.load_tools():
		known[str(it.id)] = true
	var focused := 0
	for s: Dictionary in data.steps:
		for id: Variant in (s.get("focus", []) as Array) + (s.get("allow", []) as Array):
			assert_true(known.has(str(id)), "%s: 없는 단추 '%s'" % [s.title, id])
		if not (s.get("focus", []) as Array).is_empty():
			focused += 1
	assert_true(focused >= 5, "화살표가 가리키는 단계 %d개" % focused)


## 지휘관 명령 잠금: 지금 단계의 focus·allow(와 그 묶음)만 열고, 대원 명령·현장 정보는 잠그지 않는다. 끄면 모두 연다
func test_locks_follow_step() -> void:
	var sim := SimWorld.from_scenario(TUTORIAL)
	var ui := _ui(sim)
	sim.step_ticks(40)
	ui.check()
	assert_eq(str(ui.current().check), "declared", "지휘권 선언 단계")
	assert_true(not ui.locks("report") and not ui.locks("declare"), "보고 ▸ 지휘권 선언은 열림")
	assert_true(ui.locks("safety") and ui.locks("rit") and ui.locks("support_more"), "다른 지휘관 명령은 잠김")
	assert_true(not ui.locks("survey"), "360° 둘러보기는 선언 단계부터 열림 — 돌면서 보고한다 (2026-12-17)")
	assert_true(not ui.locks("info"), "현장 정보는 늘 열림")
	assert_true(not ui.locks("attack") and not ui.locks("move"), "대원 명령은 잠그지 않음")
	assert_true(ui.lock_notice().contains("지휘권 선언"), "잠긴 단추 알림에 지금 단계")
	ui.turn_off()
	assert_true(not ui.locks("safety") and not ui.active(), "끄면 잠금 없음")
	ui.selection.free()
	ui.free()


## 새 단계: 가운데 카드가 뜨면 현장 시계를 멈추고, 확인하면 다시 흐른다. 단계 넘기기는 다음 단계로
func test_center_card_pauses_and_skip() -> void:
	var sim := SimWorld.from_scenario(TUTORIAL)
	var ui := _ui(sim)
	var changed := {"n": 0}
	ui.step_changed.connect(func() -> void: changed.n += 1)
	sim.clock.paused = false
	ui._show_card()
	assert_true(ui.card_open and sim.clock.paused, "카드가 떠 있는 동안 멈춤")
	assert_true(ui._card_label.text.contains("왜?") or not ui.current().has("why"), "카드에 이유")
	ui.confirm()
	assert_true(not ui.card_open and not sim.clock.paused, "확인하면 다시 흐름")
	var before := ui.index
	ui.skip_step()
	assert_eq(ui.index, before + 1, "단계 넘기기")
	assert_eq(changed.n, 1, "단계가 바뀌었다고 알림")
	assert_eq(ui._card_for, ui.index, "다음 단계 카드를 띄울 차례")
	# 이미 멈춰 있던 시계는 확인 뒤에도 멈춘 채
	sim.clock.paused = true
	ui._show_card()
	ui.confirm()
	assert_true(sim.clock.paused, "멈춰 있던 시계는 그대로")
	ui.selection.free()
	ui.free()
