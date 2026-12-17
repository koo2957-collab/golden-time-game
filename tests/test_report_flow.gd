extends TestSuite
## 지휘권 선언·상황보고는 현장을 멈추지 않는다 (2026-12-17 사용자 결정: 360° 둘러보는 동안 시간도 같이 흐르고 멈추는 것이 없어야 한다)
## + 차량 들어오는 속도 2배 (지도가 동쪽으로 넓어져 너무 오래 걸렸다)

const HOUSE := "res://data/scenarios/sop214_1_day_living.json"


func _cui(sim: SimWorld) -> CommandUi:
	var ui := CommandUi.new()
	ui.setup(sim)
	return ui


func test_report_dialogs_do_not_hold_clock() -> void:
	var sim := SimWorld.from_scenario(HOUSE)
	var ui := _cui(sim)
	ui.open_command_dialog()
	assert_true(ui.report_visible() and ui.any_dialog_open(), "선언 양식이 열림")
	assert_true(ui.reporting() and not ui.holds_clock(), "선언 양식은 시계를 멈추지 않는다")
	ui.close_all()
	ui.open_update_dialog()
	assert_true(ui.reporting() and not ui.holds_clock(), "상황 보완 보고 창도 멈추지 않는다")
	ui.close_all()
	ui.open_info_dialog()
	assert_true(not ui.reporting() and ui.holds_clock(), "다른 창은 그대로 멈춘다")
	ui.close_all()
	assert_true(not ui.holds_clock(), "모두 닫으면 흐른다")
	ui.free()


## 보고 창을 쓰는 동안 긴급이 아닌 무전은 창을 닫은 뒤에 뜬다. 대기 수를 창에 보여 준다
func test_radio_waits_while_reporting() -> void:
	var sim := SimWorld.from_scenario(HOUSE)
	var ui := _cui(sim)
	var cards := CardUi.new()
	cards.setup(sim)
	cards.defers = ui.reporting
	var c := CardSystem.Card.new()
	c.uid = 900
	c.urgency = "중요"
	sim.cards.queue.assign([c])
	assert_true(cards.current() == c, "보고 창이 없으면 바로")
	ui.open_command_dialog()
	assert_true(cards.current() == null, "보고 창을 쓰는 동안 미룬다")
	assert_true(ui._waiting_labels.any(func(l: Label) -> bool: return l.visible and l.text.contains("1건")), "창에 대기 수")
	c.urgency = "긴급"
	assert_true(cards.current() == c, "긴급 무전은 바로")
	c.urgency = "중요"
	ui.close_all()
	assert_true(cards.current() == c, "창을 닫으면 나온다")
	cards.free()
	ui.free()


## 관계인에게 묻기: 보고 창을 접고 진술 창을 연다. 고른 칩은 남는다
func test_witness_folds_report() -> void:
	var sim := SimWorld.from_scenario(HOUSE)
	var ui := _cui(sim)
	ui.open_command_dialog()
	ui.set_report_choice("victims", "있음")
	ui.open_witness(0)
	assert_true(ui.witness_visible() and not ui.report_visible(), "진술 창으로 바뀜")
	assert_true(ui.holds_clock(), "진술 창은 멈춘다")
	ui.close_all()
	ui.open_command_dialog()
	assert_eq(ui.report_answers().victims, "있음", "고른 것이 남아 있다")
	ui.free()


## 선언 전 힌트는 멈추지 않고, 보고 창을 쓰면 뜨지 않으며 떠 있던 것은 닫힌다
func test_declare_hint_does_not_hold() -> void:
	var sim := SimWorld.from_scenario(HOUSE)
	var hint := HintUi.new()
	hint.setup(sim, true)
	var state := {"reporting": true}
	hint.reporting = func() -> bool: return state.reporting
	sim.step_ticks(650)
	hint._check()
	assert_true(not hint.shown.has("declare_delay"), "보고 창을 쓰는 중에는 재촉하지 않는다")
	state.reporting = false
	hint._check()
	assert_true(hint.visible_hint() and not hint.holds, "힌트는 뜨지만 멈추지 않는다")
	state.reporting = true
	hint._check()
	assert_true(not (hint.visible_hint() and hint._shown_id == "declare_delay"), "보고 창을 열면 닫힌다")
	hint.free()


## 차 속도: 들어올 때 5.0m/s, 후진은 예전 빠르기(1.5m/s). 선착 펌프차가 12초 안에 선다
func test_vehicles_enter_twice_as_fast() -> void:
	var sim := SimWorld.from_scenario(HOUSE)
	var pump := sim.command.resources.first_pump()
	assert_true(is_equal_approx(pump.speed_cells * sim.building.cell_size_m, 5.0), "전진 5.0m/s")
	assert_true(is_equal_approx(pump.reverse_cells * sim.building.cell_size_m, 1.5), "후진 1.5m/s")
	var res := sim.command.resources
	res.arrival_drive = true
	res.prepare_arrival()
	sim.issue(CommandOrder.make("arrive", [], 0, Vector3i.ZERO, {"gap_s": 5.0}))
	sim.step_ticks(120)
	assert_true(sim.events.of_type("vehicle_arrived").size() >= 1, "12초 안에 선착 펌프차가 선다 (전에는 20초)")


## ① 도착 출동대: 차가 실제로 선 출동대만 (구조1은 2분 뒤 구조공작차로 온다)
func test_arrived_text_only_parked_squads() -> void:
	var sim := SimWorld.from_scenario(HOUSE)
	assert_eq(sim.command.arrived_text(), "진압1·구조1", "들어오는 연출이 없으면 편성 그대로")
	var res := sim.command.resources
	res.arrival_drive = true
	res.prepare_arrival()
	assert_eq(sim.command.arrived_text(), "진압1", "출동 중: 지휘관이 탄 출동대")
	sim.issue(CommandOrder.make("arrive", [], 0, Vector3i.ZERO, {"gap_s": 5.0}))
	sim.step_ticks(300)
	assert_eq(sim.command.arrived_text(), "진압1", "30초: 구조1은 아직 오는 중")
	sim.step_ticks(1000)
	assert_true(sim.command.arrived_text().contains("구조1"), "구조공작차가 서면 들어간다 (%s)" % sim.command.arrived_text())


## 지휘소 자리: 걷는 중이면 기본이 A면 앞 자리, 직접 고른 것은 바꾸지 않는다
func test_post_default_while_walking() -> void:
	var sim := SimWorld.from_scenario(HOUSE)
	var ui := _cui(sim)
	ui.open_command_dialog()
	assert_eq(ui.post_key(), "here", "서 있으면 지금 선 자리")
	sim.issue(CommandOrder.make("survey"))
	sim.step_ticks(30)
	assert_true(sim.command.survey.touring and sim.command.commander.is_moving(), "둘러보는 중")
	ui._refresh_reporting()
	assert_eq(ui.post_key(), "front", "걷는 중이면 A면 앞 자리")
	var sent: Array = []
	ui.order_issued.connect(func(o: CommandOrder) -> void: sent.append(o))
	for key: String in ui._options:
		if not (ui._options[key] as ChipGroup).has_choice():
			(ui._options[key] as ChipGroup).select_index(0)
	ui.submit_report()
	assert_eq(sent.size(), 1, "송신")
	sim.issue(sent[0])
	sim.step_ticks(600)
	assert_true(sim.command.declared(), "선언됨")
	var want := sim.command.survey.front_post(true)
	assert_eq(sim.command.report.post_cell, Vector2i(want.floor()), "지휘소 = A면 앞 자리")
	ui.free()
	# 직접 고른 자리는 걷기 시작해도 그대로
	var sim2 := SimWorld.from_scenario(HOUSE)
	var ui2 := _cui(sim2)
	ui2.open_command_dialog()
	ui2.set_post_choice("here")
	sim2.issue(CommandOrder.make("survey"))
	sim2.step_ticks(30)
	ui2._refresh_reporting()
	assert_eq(ui2.post_key(), "here", "직접 고른 것은 그대로")
	# 다른 곳으로 보내면 둘러보기가 아니다 (화면도 따라가지 않는다)
	sim2.issue(CommandOrder.make("commander_move", [], 0, Vector3i(8, 26, 1)))
	sim2.step_ticks(2)
	assert_true(not sim2.command.survey.touring, "다른 곳으로 보내면 둘러보기 끝")
	ui2.free()
