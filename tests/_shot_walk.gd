extends SceneTree
## 대원 걸음 견본 (점검용, 테스트 목록에 넣지 않음, 2026-12-08 대원 움직임):
## godot --path . -s res://tests/_shot_walk.gd -- 저장폴더 [시나리오]
## 도착 뒤 분대를 마당 반대편으로 보냈다가 되돌려 보내며 걷는 중·선 뒤를 가까이서 찍는다


func _initialize() -> void:
	_run.call_deferred()


func _shot(name: String, out: String) -> void:
	for i in 6:
		await process_frame
	root.get_texture().get_image().save_png(out + name)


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
	var world = root.get_node("Main/World")
	world.confine_mouse(false)
	world.camera.edge_scroll = false
	world.hud.command_ui.close_all()
	world.hud.card_ui.pauses = Callable()
	var sim: SimWorld = world.sim
	sim.decision_pause = false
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
		sim.cards.queue.clear()
	for v in sim.units.vehicles:
		v.away = false
	for c in sim.units.crews:
		for ff in c.members():
			ff.aboard = false
	sim.step_ticks(60)
	sim.cards.queue.clear()
	var crew: Crew = sim.units.crews[0]
	var lv := crew.leader.level
	var start := Vector3i(floori(crew.leader.pos.x), floori(crew.leader.pos.y), lv)
	var far := Vector3i(start.x + 14, start.y + 6, lv)
	world.camera.zoom = world.camera.zoom * 2.0
	world._jump_to_crew(crew.id)
	sim.units.order_move([crew.id] as Array[int], far, sim.pathfinder)
	for k in 4:
		for i in 6:
			sim.step_ticks(1)
			await process_frame
		world._jump_to_crew(crew.id)
		await _shot("walk_a%d.png" % k, out)
	for i in 400:
		sim.step_ticks(1)
		sim.cards.queue.clear()
		if not crew.leader.is_moving():
			break
	world._jump_to_crew(crew.id)
	await _shot("walk_b_stand.png", out)
	# 되돌아 보내기 — 조원이 조장 자리까지 갔다가 돌아 나오지 않는지
	sim.units.order_move([crew.id] as Array[int], start, sim.pathfinder)
	for k in 3:
		for i in 6:
			sim.step_ticks(1)
			await process_frame
		world._jump_to_crew(crew.id)
		await _shot("walk_c%d.png" % k, out)
	quit()
