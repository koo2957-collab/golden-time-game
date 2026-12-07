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
