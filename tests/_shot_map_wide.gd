extends SceneTree
## 넓힌 지도(지도 A안, 2026-12-07) 견본 (점검용, 테스트 목록에 넣지 않음):
## godot --path . -s res://tests/_shot_map_wide.gd -- 저장폴더 [시나리오]
## 도착 직후 외부 화면 — 기본 카메라 / 조금 멀리 / 차량 배치 뒤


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
	sim.step_ticks(300)
	sim.cards.queue.clear()
	for i in 10:
		await process_frame
	root.get_texture().get_image().save_png(out + "%s_1_default.png" % scen)
	world.camera.zoom = world.camera.zoom * 0.7
	for i in 6:
		await process_frame
	root.get_texture().get_image().save_png(out + "%s_2_far.png" % scen)
	sim.step_ticks(900)
	sim.cards.queue.clear()
	for i in 6:
		await process_frame
	root.get_texture().get_image().save_png(out + "%s_3_later.png" % scen)
	quit()
