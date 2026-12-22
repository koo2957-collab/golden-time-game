extends SceneTree
## 내부 화면 소화전 둘레 나무 사진 (점검용, 2026-12-22 사용자: 내부 보기에서 소화전 옆 나무가 동그란 도형으로 나온다)
##   godot --path . -s res://tests/_shot_hydrant_tree.gd -- 저장폴더 [시나리오]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var gm = root.get_node_or_null("GameManager")
	gm.scenario_path = args[1] if args.size() > 1 else "res://data/scenarios/tutorial_basics.json"
	gm.skip_menu = true
	root.add_child(load("res://scenes/main/main.tscn").instantiate())
	for i in 10:
		await process_frame
	var world = root.get_node("Main/World")
	world.confine_mouse(false)
	world.hud.command_ui.close_all()
	world.hud.card_ui.pauses = Callable()
	var sim: SimWorld = world.sim
	var d = world.hud.command_ui.dispatch
	d.answer_rest()
	d.skip()
	for i in 900:
		if not d.active and not world.camera.locked:
			break
		await process_frame
	sim.clock.paused = true
	var h: Vector2i = sim.building.hydrants[0]
	for ext: bool in [false, true]:
		world.set_view_level(1, ext)
		for i in 20:
			await process_frame
		world.camera.zoom = Vector2(1.6, 1.6)
		world.camera.position = world.projections[world.ViewMode.ISO].to_screen(Vector2(h) + Vector2(0.5, 0.5))
		for i in 20:
			await process_frame
		root.get_texture().get_image().save_png(args[0] + "/hydrant_%s.png" % ("outside" if ext else "inside"))
	quit()
