extends SceneTree
## 지휘 순서 목록 사진 (점검용, 2026-12-22): godot --path . -s res://tests/_shot_flow.gd -- 저장폴더
## flow_0 = 도착 직후 아무것도 고르지 않음, flow_1 = 선언·RIT 뒤


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = (args[0] if not args.is_empty() else OS.get_user_data_dir()) + "/"
	var gm = root.get_node_or_null("GameManager")
	gm.scenario_path = "res://data/scenarios/sop214_1_day_living.json"
	gm.skip_menu = true
	root.add_child(load("res://scenes/main/main.tscn").instantiate())
	for i in 10:
		await process_frame
	var world = root.get_node("Main/World")
	world.confine_mouse(false)
	world.hud.command_ui.close_all()
	var sim: SimWorld = world.sim
	var d = world.hud.command_ui.dispatch
	d.answer_rest()
	d.skip()
	for i in 900:
		if not d.active and not world.camera.locked:
			break
		await process_frame
	sim.cards.queue.clear()
	world.selection._set_selection([] as Array[int])
	for i in 30:
		await process_frame
	root.get_texture().get_image().save_png(out + "flow_0.png")
	sim.events.add(sim.clock.tick, "command_declared", {})
	sim.events.add(sim.clock.tick, "role_assigned", {"role": "신속동료구조팀(RIT)"})
	sim.phases.phase = PhaseSystem.Phase.OPERATIONS
	sim.cards.queue.clear()
	for i in 30:
		await process_frame
	root.get_texture().get_image().save_png(out + "flow_1.png")
	quit()
