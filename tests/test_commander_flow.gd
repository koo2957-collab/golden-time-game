extends TestSuite
## 지휘 순서 목록 (2026-12-22 사용자 결정): 지휘관만 할 수 있는 명령을 시간 순서로, 한 줄 한 번 누르면 바로 지시.
## 한 것은 기록(SimEventLog)으로 찾고, 교육·훈련은 '다음', 실전은 표시 없음

const HOUSE := "res://data/scenarios/sop214_1_day_living.json"
const TALL := "res://data/scenarios/sop213_3_15f_day_low.json"


func test_flow_ids_are_commander_commands() -> void:
	var known := {}
	for g: Dictionary in CommandCard.load_board():
		for it: Dictionary in g.get("items", []):
			known[str(it.id)] = true
	for it: Dictionary in CommandCard.load_tools():
		known[str(it.id)] = true
	var cfg := CommanderFlow.cfg()
	assert_true(cfg.has("source") and cfg.has("note"), "근거·설명")
	var all: Array = CommanderFlow.repeat_ids() + CommanderFlow.emergency_ids()
	for key: String in cfg.flows:
		for g: Dictionary in cfg.flows[key]:
			all.append_array(g.items)
	for id: Variant in all:
		assert_true(known.has(str(id)), "지휘관 명령에 있는 id: %s" % id)
		assert_true(CommanderFlow.label(str(id)) != str(id), "화면 이름: %s" % id)
	assert_true(not "to_post" in all and not "info" in all, "대원·지휘관이 움직이는 일·확인 단추는 넣지 않는다")


func test_high_rise_flow_has_staging() -> void:
	var house := SimWorld.from_scenario(HOUSE)
	var tall := SimWorld.from_scenario(TALL)
	var ids := func(sim: SimWorld) -> Array:
		var out: Array = []
		for g: Dictionary in CommanderFlow.new(sim).groups:
			out.append_array(g.items)
		return out
	assert_true(not "zone_staging" in ids.call(house), "주택은 자원대기소 없음")
	assert_true("zone_staging" in ids.call(tall), "고층은 자원대기소")
	assert_true(ScenarioLoader.validate(TALL).is_empty(), "commander_flow 키가 있어도 시나리오 오류 없음")


func test_done_from_events_and_next() -> void:
	var sim := SimWorld.from_scenario(HOUSE)
	var flow := CommanderFlow.new(sim)
	assert_eq(flow.next_id(), "declare", "처음은 지휘권 선언")
	sim.events.add(30, "command_declared", {})
	assert_eq(flow.done_tick("declare"), 30, "선언 기록")
	assert_eq(flow.next_id(), "survey", "다음은 360° 둘러보기")
	sim.events.add(40, "role_assigned", {"role": "현장안전담당"})
	assert_true(not flow.is_done("rit") and flow.is_done("officer"), "역할 이름으로 RIT·안전담당을 가른다")
	sim.events.add(50, "zone_set", {"kind": "진입통제선"})
	assert_true(flow.is_done("zone_line") and not flow.is_done("zone_safe"), "구역 종류로 가른다")
	sim.events.add(60, "par_done", {})
	sim.events.add(90, "par_done", {})
	assert_eq(flow.done_tick("par"), 90, "되풀이 명령은 마지막 시각")
	sim.events.add(70, "face_seen", {})
	assert_true(not flow.is_done("survey"), "면을 다 보기 전에는 둘러보기를 한 것이 아니다")


func test_panel_marks_next_only_when_teaching() -> void:
	var sim := SimWorld.from_scenario(HOUSE)
	var panel := CommanderFlowPanel.new()
	panel.setup(sim)
	var teach := {"on": true}
	panel.teaches_fn = func() -> bool: return teach.on
	panel.refresh()
	var row: Button = panel._rows["declare"]
	assert_true(row.text.contains("●") and (panel._times["declare"] as Label).text == "다음", "교육·훈련: 다음 표시")
	teach.on = false
	panel.refresh()
	assert_true(row.text.contains("○") and (panel._times["declare"] as Label).text == "", "실전: 다음 표시 없음")
	var got := {"id": ""}
	panel.pressed.connect(func(id: String) -> void: got.id = id)
	(panel._rows["rit"] as Button).pressed.emit()
	assert_eq(got.id, "rit", "RIT 지정을 한 번에 누른다")
	sim.events.add(sim.clock.tick, "command_declared", {})
	panel.refresh()
	assert_true(row.disabled and row.text.contains("✓"), "한 명령은 ✓ 흐리게")
	assert_true((panel._times["declare"] as Label).text.contains(":"), "한 시각")
	assert_true(panel._heads.size() == 4 and panel._danger.size() == 2 and panel._chips.size() == 3, "묶음 4·긴급 2·칩 3")
	panel.free()
