extends SceneTree
## 관계인 우클릭 캡처 (점검용, 테스트 목록에 넣지 않음): godot --path . -s res://tests/_shot_ask.gd -- 저장폴더
## 2026-12-09 사용자: 지휘관을 고르고 관계인에 마우스를 대면 누를 수 있다는 표시, 누르면 그 사람을 눌렀다는 표시


func _initialize() -> void:
	_run.call_deferred()


func _snap(out: String, name: String, frames := 5) -> void:
	for i in frames:
		await process_frame
	root.get_texture().get_image().save_png(out + name + ".png")


func _run() -> void:
	var out := "user://"
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		out = args[0] + "/"
	var gm = root.get_node_or_null("GameManager")
	gm.scenario_path = "res://data/scenarios/sop214_1_day_living.json"
	gm.skip_menu = true
	root.add_child(load("res://scenes/main/main.tscn").instantiate())
	for i in 10:
		await process_frame
	var world = root.get_node("Main/World")
	world.confine_mouse(false)
	var cu = world.hud.command_ui
	var d = cu.dispatch
	d.answer_rest()
	d.skip()
	for i in 900:
		if not d.active and not world.camera.locked:
			break
		await process_frame
	var sim: SimWorld = world.sim
	for i in 3000:
		if not sim.command.resources.arriving_now():
			break
		sim.step_ticks(5)
	cu.close_all()
	sim.cards.queue.clear()
	world.hud.card_ui.visible = false
	var sel = world.selection
	sel._set_selection([] as Array[int], [] as Array[int], true)
	var w = sim.command.survey.witnesses[0]
	var proj = world.projections[world.ViewMode.ISO]
	world.camera.zoom = Vector2(1.4, 1.4)
	world.camera.position = proj.to_screen(w.pos)
	for i in 5:
		await process_frame
	var at: Vector2 = proj.to_screen(w.pos, proj.pick_height_m) + sel._floor_off(sim.building.levels()[0])
	root.warp_mouse(sel.get_canvas_transform() * at)
	await _snap(out, "ask_1_hover", 8)
	var mark: Dictionary = sel._click_begin()
	sel._issue_right_click(at)
	sel._click_end(mark, at, true)
	await _snap(out, "ask_2_click", 12)
	root.warp_mouse(Vector2(100, 100))
	for i in 40:
		sim.step_ticks(1)
		await process_frame
	await _snap(out, "ask_3_walking")
	print("저장 ", out)
	quit()
