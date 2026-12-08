extends SceneTree
## 강조 모양 사진 (점검용, 테스트 목록에 넣지 않음, 2026-12-08): 창·진입구 문 강조와 소화전 급수 안내 글
## godot --path . -s res://tests/_shot_highlight.gd -- 저장폴더

var out := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	out = (args[0] if not args.is_empty() else OS.get_user_data_dir()) + "/"
	_run.call_deferred()


func _run() -> void:
	var gm = root.get_node_or_null("GameManager")
	gm.scenario_path = "res://data/scenarios/sop213_1_apartment_3f.json"
	gm.skip_menu = true
	root.add_child(load("res://scenes/main/main.tscn").instantiate())
	for i in 10:
		await process_frame
	var world = root.get_node("Main/World")
	world.confine_mouse(false)
	world.camera.edge_scroll = false
	world.hud.command_ui.close_all()
	var sel = world.selection
	var sim: SimWorld = world.sim
	sim.perception.enabled = false
	sim.decision_pause = false
	sim.command.resources.clear_schedule()
	# 출동 장면을 넘기고 현장에 바로 세운다 (이 점검은 클릭만 본다)
	var d = world.hud.command_ui.dispatch
	for n in 60:
		d._gap = 0.0
		for i in 2:
			await process_frame
		var s: Dictionary = d.current()
		if s.is_empty():
			break
		if str(s.mode) == "multi":
			d.confirm()
		elif str(s.mode) == "select":
			d.choose(0)
			d.confirm()
		elif str(s.kind) == "preassign":
			d.confirm()
		else:
			d.choose(0)
	d.skip()
	for i in 600:
		if not d.active:
			break
		await process_frame
	var res := sim.command.resources
	res.arrival_drive = false
	res.arriving.clear()
	res.alighting.clear()
	res._riders.clear()
	for v in sim.units.vehicles:
		v.away = false
	for ff in sim.units.firefighters:
		ff.aboard = false
		ff.path.clear()
	sim.command.commander.aboard = false
	sim.preassign.clear()
	sim.tactical.tasks.clear()
	sim.rescue.searches.clear()
	for i in 600:
		if not world.camera.locked:
			break
		await process_frame
	sim.clock.paused = true
	world.hud.card_ui.visible = false
	world.hud.command_ui.close_all()
	var ground: int = sim.building.levels()[0]
	world._set_interior(false)
	world.set_view_level(ground)
	var crew: Crew = sim.units.crews[0]
	sel._set_selection([crew.id] as Array[int], [] as Array[int])
	var proj: IsoProjection = sel.projection
	# 1) 창: 앞(남·동)으로 난 닫힌 1층 바깥 창
	var win: Opening = null
	for o: Opening in sim.fire.openings:
		if o.level == ground and o.kind == Opening.Kind.WINDOW and o.room_b == Opening.OUTSIDE and not o.broken and not o.is_open:
			if win == null or o.cells[0].x + o.cells[0].y > win.cells[0].x + win.cells[0].y:
				win = o
	if win:
		await _hover(world, sel, proj.to_screen(Vector2(win.cells[0]) + Vector2(0.5, 0.5), 1.5), "hl_window")
	# 2) 진입구 문
	var e: EntryPoints.Entry = sim.entries.list[0]
	await _hover(world, sel, proj.to_screen(Vector2(e.door) + Vector2(0.5, 0.5), 0.8), "hl_entry")
	# 3) 차를 고르고 소화전에
	var v: Vehicle = null
	for vv in sim.units.vehicles:
		if vv.is_pump():
			v = vv
			break
	sel._set_selection([] as Array[int], [v.id] as Array[int])
	var hy := Vector2(sim.building.hydrants[0]) + Vector2(0.5, 0.5)
	await _hover(world, sel, proj.to_screen(hy, 0.3), "hl_hydrant")
	quit()


func _hover(world, sel, at: Vector2, name: String) -> void:
	world.camera.position = at
	world.camera.zoom = Vector2(1.6, 1.6)
	for i in 6:
		await process_frame
	var screen: Vector2 = sel.get_global_transform_with_canvas() * at
	root.warp_mouse(screen)
	for i in 12:
		await process_frame
	print(name, " 목표 ", at, " 화면 ", screen, " 마우스→세계 ", sel._to_world(root.get_mouse_position()), " 강조 ", sel._g_obj.get("kind", ""), " ", sel._g_obj.get("text", ""))
	var img := root.get_texture().get_image()
	var c := Vector2i(screen * Vector2(img.get_size()) / root.get_visible_rect().size)
	img.get_region(Rect2i(clampi(c.x - 330, 0, img.get_width() - 660), clampi(c.y - 220, 0, img.get_height() - 400), 660, 400)).save_png(out + name + ".png")
