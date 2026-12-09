extends SceneTree
## 송풍기 사진 (점검용, 테스트 목록에 넣지 않음, 2026-12-08): 놓을 곳 미리보기(바깥·안쪽 문), 운전원 운반, 가동·바람·연기 걷힘
## godot --path . -s res://tests/_shot_ppv.gd -- 저장폴더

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
	# 1) 바깥 출입문 미리보기
	var out_door: Opening = null
	var in_door: Opening = null
	for o: Opening in sim.fire.openings:
		if o.level != ground or o.kind != Opening.Kind.DOOR:
			continue
		if o.room_b == Opening.OUTSIDE:
			if out_door == null or o.cells[0].x + o.cells[0].y > out_door.cells[0].x + out_door.cells[0].y:
				out_door = o
		elif in_door == null:
			in_door = o
	print("바깥 문 ", out_door.cells, " 안쪽 문 ", in_door.cells if in_door else [])
	sel.begin_mode(sel.Mode.PPV)
	await _hover(world, sel, proj.to_screen(Vector2(out_door.cells[0]) + Vector2(0.5, 0.5), 0.8), "ppv_ghost_out")
	# 2) 안쪽 문 미리보기 (내부 화면)
	world._set_interior(true)
	world.set_view_level(ground)
	sel.begin_mode(sel.Mode.PPV)
	if in_door:
		await _hover(world, sel, proj.to_screen(Vector2(in_door.cells[0]) + Vector2(0.5, 0.5), 0.8), "ppv_ghost_in")
	sel.cancel_mode()
	# 3) 운전원 운반 (바깥 화면)
	world._set_interior(false)
	world.set_view_level(ground)
	out_door.is_open = true
	out_door.locked = false
	sim.doors.sync_blocking()
	sim.vent.order(-1, Vector3i(out_door.cells[0].x, out_door.cells[0].y, ground), sim.pathfinder, sim.clock.tick)
	var fan := sim.vent.latest()
	print("송풍기 ", fan.state, " 운반 ", fan.carriers, " ", fan.total, "초")
	sim.step_ticks(ceili(fan.total * float(fan.plan.p[0]) / SimClock.TICK_DT) + ceili(fan.total * (float(fan.plan.p[1]) - float(fan.plan.p[0])) * 0.5 / SimClock.TICK_DT))
	var mid := sim.vent.carried_pos(fan)
	await _hover(world, sel, proj.to_screen(mid, 0.5), "ppv_carry")
	# 4) 가동 + 배출구 + 연기 걷힘 (내부 화면)
	fan.remain = 0.01
	sim.step_ticks(2)
	# 바람길을 넓힌다: 이어진 구획의 문을 다 열어 세대 안까지 (배출구 = 세대 창)
	for k in 3:
		for r in sim.vent._connected(fan):
			for oi in sim.fire.comps[r].openings:
				var od: Opening = sim.fire.openings[oi]
				if od.kind == Opening.Kind.DOOR and od.room_b != Opening.OUTSIDE:
					od.is_open = true
					od.locked = false
	sim.doors.sync_blocking()
	for r in sim.vent._connected(fan):
		var comp: Compartment = sim.fire.comps[r]
		comp.soot = maxf(comp.soot, 1.5)
		comp.layer_depth = maxf(comp.layer_depth, 1.6)
		comp.smoke_reach_m = 1000.0
		for oi in comp.openings:
			var op: Opening = sim.fire.openings[oi]
			if op.kind == Opening.Kind.WINDOW and op.room_b == Opening.OUTSIDE:
				op.broken = true
	sim.step_ticks(150)
	print("가동 ", fan.active(), " 배출구 ", fan.exhaust, " 선두 ", fan.front)
	world._set_interior(true)
	world.set_view_level(ground)
	await _hover(world, sel, proj.to_screen(fan.center() + fan.dir * 4.0, 0.5), "ppv_on")
	# 5) 안쪽 문: 조장이 송풍기를 끌고 간다 (2026-12-09)
	if in_door:
		sim.vent.order(crew.id, Vector3i(in_door.cells[0].x, in_door.cells[0].y, ground), sim.pathfinder, sim.clock.tick)
		var fi := sim.vent.latest()
		sim.clock.paused = false
		for i in 4000:
			sim.step_ticks(1)
			if fi.state == "carry":
				break
		sim.step_ticks(roundi(12.0 / SimClock.TICK_DT))
		sim.clock.paused = true
		sel._set_selection([] as Array[int], [] as Array[int])
		print("안쪽 송풍기 ", fi.state, " 조장 ", crew.leader.pos)
		world._set_interior(not _outdoor(sim, crew.leader.pos))
		world.set_view_level(ground)
		await _hover(world, sel, proj.to_screen(crew.leader.pos, 0.5), "ppv_crew_carry")
	quit()


func _outdoor(sim: SimWorld, p: Vector2) -> bool:
	return not sim.building.footprint(sim.building.levels()[0]).has_point(Vector2i(floori(p.x), floori(p.y)))


func _hover(world, sel, at: Vector2, name: String) -> void:
	world.camera.position = at
	world.camera.zoom = Vector2(1.6, 1.6)
	for i in 6:
		await process_frame
	var screen: Vector2 = sel.get_global_transform_with_canvas() * at
	root.warp_mouse(screen)
	for i in 12:
		await process_frame
	var img := root.get_texture().get_image()
	var c := Vector2i(screen * Vector2(img.get_size()) / root.get_visible_rect().size)
	img.get_region(Rect2i(clampi(c.x - 400, 0, img.get_width() - 800), clampi(c.y - 260, 0, img.get_height() - 520), 800, 520)).save_png(out + name + ".png")
