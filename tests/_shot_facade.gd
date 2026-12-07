extends SceneTree
## 건물 외관 견본 (점검용, 테스트 목록에 넣지 않음, 2026-11-30): godot --path . -s res://tests/_shot_facade.gd -- 저장폴더 이름 시나리오
## 시나리오를 열어 외부 보기에서 화재 건물 전체가 들어오게 찍는다

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = (args[0] if not args.is_empty() else OS.get_user_data_dir()) + "/"
	var tag: String = args[1] if args.size() > 1 else "ext"
	var gm = root.get_node_or_null("GameManager")
	gm.scenario_path = "res://data/scenarios/%s.json" % (args[2] if args.size() > 2 else "tutorial_basics")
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
	world._set_interior(false)
	world._stop_arrival_zoom()
	sim.clock.paused = true
	var layer = world.iso_view.layers[0]
	var r: Rect2i = layer.shell_rect()
	var top: float = layer.shell_top_m()
	var c := Vector2(r.get_center())
	var proj = world.projection()
	var a: Vector2 = proj.to_screen(Vector2(r.position.x, r.end.y), 0.0)
	var bb: Vector2 = proj.to_screen(Vector2(r.end.x, r.position.y), top)
	var size := Vector2(absf(bb.x - a.x), absf(a.y - bb.y)) * 1.25
	var vp: Vector2 = root.get_visible_rect().size
	var z := clampf(minf(vp.x / maxf(size.x, 1.0), vp.y / maxf(size.y, 1.0)), 0.15, 2.0)
	if args.size() > 3:
		z = float(args[3])
	# 간판 상태 견본 (2026-12-08): 5번째 인자 warn = 낙하 경고(처짐), fall = 떨어짐
	if args.size() > 4 and args[4] == "warn":
		sim.falls.sign_due[0] = sim.clock.tick + 99999
	elif args.size() > 4 and args[4] == "fall":
		sim.falls.sign_fallen[0] = sim.clock.tick
	layer.queue_redraw()
	print("rect=", r, " top=", top, " size=", size, " zoom=", z)
	for i in 15:
		world.camera.zoom = Vector2(z, z)
		world.camera.position = proj.to_screen(c, top * 0.5)
		await process_frame
	print("cam zoom=", world.camera.zoom, " pos=", world.camera.position, " current=", world.camera.is_current(), " vp cam=", root.get_viewport().get_camera_2d())
	root.get_texture().get_image().save_png(out + "%s.png" % tag)
	quit()
