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
