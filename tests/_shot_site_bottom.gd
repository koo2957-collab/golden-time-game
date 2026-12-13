extends SceneTree
## 길 건너 띠(현장지휘소·구급 자리)와 지도 아래 끝 넓게 사진 (점검용, 2026-12-13 — 나무 잘림 확인):
## godot --path . -s res://tests/_shot_site_bottom.gd -- 저장폴더 시나리오 [확대]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = (args[0] if not args.is_empty() else OS.get_user_data_dir()) + "/"
	var scen: String = args[1] if args.size() > 1 else "sop213_1_apartment_3f"
	var zoom := float(args[2]) if args.size() > 2 else 0.6
	var gm = root.get_node_or_null("GameManager")
	gm.scenario_path = "res://data/scenarios/%s.json" % scen
	gm.skip_menu = true
	root.add_child(load("res://scenes/main/main.tscn").instantiate())
	for i in 10:
		await process_frame
	var world = root.get_node("Main/World")
	world.confine_mouse(false)
	world.camera.edge_scroll = false
	var sim = world.sim
	sim.decision_pause = false
	world.hud.card_ui.pauses = Callable()
	var d = world.hud.command_ui.dispatch
	d.answer_rest()
	d.skip()
	for i in 900:
		if not d.active and not world.camera.locked:
			break
		await process_frame
	world.camera.locked = false
	world.hud.command_ui.close_all()
	world.hud.card_ui.visible = false
	sim.clock.paused = true
	var b = sim.building
	var zone := Rect2(b.zone_rect("ems")).merge(Rect2(b.zone_rect("command_post")))
	for f in 40:
		world.camera.zoom = Vector2(zoom, zoom)
		world.camera.position = world.projection().to_screen(zone.get_center() + Vector2(float(OS.get_environment("SHOT_DX")) if OS.get_environment("SHOT_DX") != "" else -6.0, float(OS.get_environment("SHOT_DY")) if OS.get_environment("SHOT_DY") != "" else 6.0), 0.0)
		await process_frame
	root.get_texture().get_image().save_png(out + "bottom_%s.png" % scen)
	quit()
