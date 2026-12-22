extends SceneTree
## 호스 끼고 걷기 사진 (점검용, 2026-12-22 사용자: 확대하면 호스 전개할 때 호스가 끊겼다 이어진다): 세 명이 호스를 끼고 걸어가는 동안
## 0.5초마다 가까이 찍는다 — 묶음 사이 줄·바닥 호스가 끊기지 않는지 본다.  godot --path . -s res://tests/_shot_carry_walk.gd -- 저장폴더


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
	world.hud.card_ui.pauses = Callable()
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
			if cc.workers().size() >= 3 and not cc.leader.aboard and not vs.is_empty() and vs[0].is_pump() and not vs[0].away and not vs[0].is_moving():
				crew = cc
				pump = vs[0]
				break
		if crew != null:
			break
		sim.step_ticks(5)
		sim.cards.queue.clear()
	sim.cards.queue.clear()
	print("조 ", sim.units.crew_name(crew))
	sim.water.lay_hose(crew.id, pump.id, sim.clock.tick)
	TestSuite.fetch_hose(sim, crew.id, false)
	sim.units.order_move([crew.id] as Array[int], Vector3i(int(pump.pos.x) - 26, int(pump.pos.y) - 2, 1), sim.pathfinder)
	print("걷기 ", crew.leader.is_moving(), " 호스 ", sim.water.held_hose(crew.id) != null)
	world.set_view_level(1, true)
	world.camera.zoom = Vector2(1.8, 1.8)
	for i in 240:
		await process_frame
		sim.cards.queue.clear()
	for n in 8:
		for i in 30:
			await process_frame
			sim.cards.queue.clear()
			world.hud.card_ui.visible = false
			world.camera.position = world.projections[world.ViewMode.ISO].to_screen(crew.leader.pos + Vector2(3.5, 0.5), 0.6)
		root.get_texture().get_image().save_png(args[0] + "/carry_%d.png" % n)
	quit()
