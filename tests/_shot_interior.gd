extends SceneTree
## 내부 화면 견본 (점검용, 테스트 목록에 넣지 않음, 2026-11-30): godot --path . -s res://tests/_shot_interior.gd -- 저장폴더 [시나리오]
## 튜토리얼 주택에서 불을 키우며 내부 화면(벽 두께·연기 시인성)과 튜토리얼 안내판을 찍는다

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
	world.hud.command_ui.close_all()
	await _snap(out, "tut_box")
	var lv: int = sim.building.levels()[0]
	world._set_interior(true)
	world.set_view_level(lv)
	for st: Array in [["in_1_early", 900], ["in_2_mid", 1800], ["in_3_late", 2700]]:
		while sim.clock.tick < int(st[1]):
			sim.step_ticks(10)
			sim.cards.queue.clear()
			world.hud.command_ui.close_all()
			await process_frame
		world.hud.card_ui.visible = false
		await _snap(out, str(st[0]))
	quit()


func _snap(out: String, name: String) -> void:
	for i in 8:
		await process_frame
	root.get_texture().get_image().save_png(out + name + ".png")
