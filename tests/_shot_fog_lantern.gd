extends SceneTree
## 안 본 방 연기 덮개·유리 너머 불빛·랜턴 견본 (점검용, 테스트 목록에 넣지 않음, 2026-12-07):
## godot --path . -s res://tests/_shot_fog_lantern.gd -- 저장폴더 [시나리오]

var world
var sim: SimWorld


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = (args[0] if not args.is_empty() else OS.get_user_data_dir()) + "/"
	var scen: String = args[1] if args.size() > 1 else "tutorial_basics"
	var gm = root.get_node_or_null("GameManager")
	gm.scenario_path = "res://data/scenarios/%s.json" % scen
	gm.skip_menu = true
	root.add_child(load("res://scenes/main/main.tscn").instantiate())
	for i in 10:
		await process_frame
	world = root.get_node("Main/World")
	world.confine_mouse(false)
	world.camera.edge_scroll = false
	world.hud.command_ui.close_all()
	sim = world.sim
	sim.decision_pause = false
	world.hud.card_ui.pauses = Callable()
	world.hud.command_ui.dispatch.skip()
	for i in 600:
		if not world.camera.locked:
			break
		await process_frame
	var lv: int = sim.building.levels()[0]
	world._set_interior(true)
	world.set_view_level(lv)
	while sim.clock.tick < 1500:
		sim.step_ticks(10)
		sim.cards.queue.clear()
		world.hud.command_ui.close_all()
		await process_frame
	world.hud.card_ui.visible = false
	await _snap(out, "fog_1_outside_only")
	# 불난 방 문 앞으로 한 조를 들여보낸다 (그 방을 똑똑히 본다)
	var room: Compartment = null
	for i in sim.fire.grid.burning:
		var c3 := sim.fire.grid.cell_of(i)
		room = sim.fire.compartment_at(c3.z, c3.x, c3.y)
		if room:
			break
	var crew: Crew = sim.units.crews[0]
	if room:
		var spot := Vector2(room.rect.position) + Vector2(1.5, room.rect.size.y - 1.5)
		var k := 0
		for ff in crew.members():
			ff.aboard = false
			ff.level = room.level
			ff.path.clear()
			ff.pos = spot + Vector2(k * 0.7, 0)
			ff.prev_pos = ff.pos
			k += 1
	# 다른 조는 불 없는 연기 찬 방으로 (랜턴 빛 보기)
	if sim.units.crews.size() > 1:
		var other: Compartment = null
		for c in sim.fire.comps:
			if c.level == sim.building.levels()[0] and c != room and c.cells.size() > 20 and c.layer_depth > 0.5:
				other = c
				break
		if other:
			var at := Vector2(other.rect.get_center())
			var k2 := 0
			for ff in sim.units.crews[1].members():
				ff.aboard = false
				ff.level = other.level
				ff.path.clear()
				ff.pos = at + Vector2(k2 * 0.8, k2 * 0.5)
				ff.prev_pos = ff.pos
				k2 += 1
	for i in 20:
		sim.step_ticks(1)
		await process_frame
	await _snap(out, "fog_2_crew_inside")
	# 랜턴 확대 (2026-12-08): 연기 찬 방의 둘째 조 → 불난 방의 첫째 조
	var zoom_cam: Camera2D = world.camera
	var keep_zoom := zoom_cam.zoom
	var keep_pos := zoom_cam.position
	for pair: Array in [[1, "lantern_zoom_smoke"], [0, "lantern_zoom_fire"]]:
		if sim.units.crews.size() > int(pair[0]):
			world._jump_to_crew(sim.units.crews[int(pair[0])].id)
			for i in 30:
				await process_frame
			zoom_cam.zoom = keep_zoom * 2.2
			await _snap(out, str(pair[1]))
	zoom_cam.zoom = keep_zoom
	zoom_cam.position = keep_pos
	sim.perception.enabled = false
	sim.step_ticks(1)
	await _snap(out, "fog_3_fog_off")
	sim.perception.enabled = true
	# 급수 호스 굽이: 펌프차가 가까운 소화전을 점령하고 외부 화면으로
	for v in sim.units.vehicles:
		if v.is_pump() and not v.away and v.hydrant < 0:
			var best := -1
			var bd := INF
			for k in sim.building.hydrants.size():
				var d := v.pos.distance_to(Vector2(sim.building.hydrants[k]))
				if d < bd:
					bd = d
					best = k
			if best >= 0:
				sim.water.connect_hydrant(v.id, best, sim.clock.tick)
			break
	for i in 120:
		sim.step_ticks(10)
		await process_frame
	world._set_interior(false)
	await _snap(out, "fog_4_supply_hose")
	quit()


func _snap(out: String, name: String) -> void:
	for i in 8:
		await process_frame
	root.get_texture().get_image().save_png(out + name + ".png")
