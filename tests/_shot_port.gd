extends SceneTree
## 펌프차 후면 방수구 연결 사진 (점검용, 2026-12-22 사용자: 호스가 차 바닥에만 있어 차에 연결된 느낌이 없다)
##   godot --path . -s res://tests/_shot_port.gd -- 저장폴더


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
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
	for i in 4000:
		if not sim.command.resources.arriving_now():
			break
		sim.step_ticks(5)
	var crew: Crew = null
	var pump: Vehicle = null
	for i in 1200:
		for cc in sim.units.crews:
			var vs := sim.units.vehicles_of_squad(cc.squad_id)
			if not cc.leader.aboard and not vs.is_empty() and vs[0].is_pump() and not vs[0].away and not vs[0].is_moving():
				crew = cc
				pump = vs[0]
				break
		if crew != null:
			break
		sim.step_ticks(5)
		sim.cards.queue.clear()
	sim.cards.queue.clear()
	print("조 ", sim.units.crew_name(crew), " 차 ", pump.pos)
	sim.water.lay_hose(crew.id, pump.id, sim.clock.tick)
	TestSuite.fetch_hose(sim, crew.id, false)
	# 조를 건물 쪽으로 걸려 호스가 펼쳐지게
	sim.issue(CommandOrder.make("move", [crew.id] as Array[int], 0, Vector3i(int(pump.pos.x) - 10, int(pump.pos.y) - 8, 1)))
	for i in 300:
		sim.step_ticks(1)
		sim.cards.queue.clear()
	var h := sim.water.hose_of_crew(crew.id)
	if h:
		h.charged = true
		h.water_head = 9999.0
	sim.clock.paused = true
	world.set_view_level(1, true)
	world.camera.zoom = Vector2(2.2, 2.2)
	world.camera.position = world.projections[world.ViewMode.ISO].to_screen(pump.rear_point(1.5), 0.8)
	for i in 30:
		await process_frame
	root.get_texture().get_image().save_png(args[0] + "/port.png")
	quit()
