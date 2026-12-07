extends SceneTree
## 디브리핑 글 점검 사진 (점검용, 테스트 목록에 넣지 않음, 2026-12-08 글자 줄이기):
## godot --path . -s res://tests/_shot_debrief.gd -- 저장폴더 [시나리오] [진행 초]
## 도착 뒤 정해진 시간 동안 봇 없이 돌린 다음 활동 종료 → 디브리핑 탭 4개를 차례로 찍는다


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = (args[0] if not args.is_empty() else OS.get_user_data_dir()) + "/"
	var scen: String = args[1] if args.size() > 1 else "tutorial_basics"
	var secs := int(args[2]) if args.size() > 2 else 240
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
	for i in secs * 2:
		sim.step_ticks(5)
		for card in sim.cards.queue.duplicate():
			sim.cards.answer(card.uid, 0, sim.clock.tick)
	var cui = world.hud.command_ui
	cui.open_end_confirm()
	cui.set_end_watch(1)
	cui.confirm_end()
	sim.clock.paused = false
	sim.step_ticks(1)
	for i in 8:
		await process_frame
	var db = world.hud.debrief
	for t in db.tab_count():
		db._tabs.current_tab = t
		for i in 6:
			await process_frame
		root.get_texture().get_image().save_png(out + "debrief_%d.png" % t)
	quit()
