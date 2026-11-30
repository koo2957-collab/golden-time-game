extends SceneTree
## 실내 벽 확대 견본 (점검용, 테스트 목록에 넣지 않음, 2026-11-30): godot --path . -s res://tests/_shot_walls.gd -- 저장폴더 [이름]
## 튜토리얼 주택 1층 내부 화면을 불이 커지기 전에 크게 찍어 벽 두께가 보이는지 본다

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = (args[0] if not args.is_empty() else OS.get_user_data_dir()) + "/"
	var tag: String = args[1] if args.size() > 1 else "walls"
	var gm = root.get_node_or_null("GameManager")
	gm.scenario_path = "res://data/scenarios/tutorial_basics.json"
	gm.skip_menu = true
	root.add_child(load("res://scenes/main/main.tscn").instantiate())
	for i in 10:
		await process_frame
	var world = root.get_node("Main/World")
	world.confine_mouse(false)
	world.camera.edge_scroll = false
	var sim: SimWorld = world.sim
	sim.decision_pause = false
	world.hud.card_ui.pauses = Callable()
	world.hud.command_ui.dispatch.skip()
	for i in 600:
		if not world.camera.locked:
			break
		await process_frame
	world.hud.command_ui.close_all()
	world.hud.visible = false
	var lv: int = sim.building.levels()[0]
	world._set_interior(true)
	world.set_view_level(lv)
	sim.clock.paused = true
	var b := sim.building
	for z: Array in [[1.0, "z1"], [2.2, "z2"]]:
		world.camera.zoom = Vector2(z[0], z[0])
		world.camera.position = world.projection().to_screen(Vector2(b.width * 0.6, b.height * 0.45), 1.0)
		for i in 10:
			await process_frame
		root.get_texture().get_image().save_png(out + "%s_%s.png" % [tag, z[1]])
	quit()
