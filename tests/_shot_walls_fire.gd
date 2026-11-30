extends SceneTree
## 불난 집 실내 벽 견본 (점검용, 테스트 목록에 넣지 않음, 2026-11-30): godot --path . -s res://tests/_shot_walls_fire.gd -- 저장폴더 [이름]
## 튜토리얼 주택에서 불을 키운 뒤 불난 건물 1층 내부를 찍어, 불난 방 앞 실내 벽이 선만 남지 않는지 본다

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = (args[0] if not args.is_empty() else OS.get_user_data_dir()) + "/"
	var tag: String = args[1] if args.size() > 1 else "fire"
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
	# 불을 키운다
	sim.step_ticks(1200)
	world.hud.visible = false
	var lv: int = sim.building.levels()[0]
	world._set_interior(true)
	world.set_view_level(lv)
	sim.clock.paused = true
	var b := sim.building
	var focus := Vector2(b.width * 0.5, b.height * 0.5)
	if not sim.fire.grid.burning.is_empty():
		var c3: Vector3i = sim.fire.grid.cell_of(sim.fire.grid.burning[0])
		focus = Vector2(c3.x, c3.y)
	for z: Array in [[1.0, "z1"], [1.8, "z2"]]:
		world.camera.zoom = Vector2(z[0], z[0])
		world.camera.position = world.projection().to_screen(focus, 1.0)
		for i in 12:
			await process_frame
		root.get_texture().get_image().save_png(out + "%s_%s.png" % [tag, z[1]])
	quit()
