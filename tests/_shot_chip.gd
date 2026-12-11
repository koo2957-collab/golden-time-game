extends SceneTree
## 머리 위 무전 칩 캡처 (점검용, 테스트 목록에 넣지 않음): godot --path . -s res://tests/_shot_chip.gd -- 저장폴더
## 튜토리얼에서 도착 뒤 진압1 1조가 '요구조자 발견'(보통)·'공기 경보'(안전) 무전을 송신하는 순간을 찍는다


func _initialize() -> void:
	_run.call_deferred()


func _shot(path: String) -> void:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
	print("저장 ", path)


func _say(world, sim: SimWorld, body: String, type: String, pr: Radio.Priority) -> void:
	var c: Crew = sim.units.crews[0]
	var m := sim.command.radio.send(pr, sim.units.crew_name(c), CommandSystem.COMMANDER, body, sim.clock.tick)
	m.data = {"type": type}
	for i in 200:
		sim.step_ticks(1)
		if sim.command.radio.current == m:
			break
	sim.clock.paused = true
	for i in 12:
		await process_frame
	print("칩: ", world.selection.radio_chip_text())


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = (args[0] if not args.is_empty() else OS.get_user_data_dir()) + "/"
	var gm = root.get_node_or_null("GameManager")
	gm.scenario_path = "res://data/scenarios/tutorial_basics.json"
	gm.realism = "훈련"
	gm.skip_menu = true
	root.add_child(load("res://scenes/main/main.tscn").instantiate())
	for i in 10:
		await process_frame
	var world = root.get_node("Main/World")
	world.confine_mouse(false)
	world.camera.edge_scroll = false
	world.hud.command_ui.close_all()
	var sim: SimWorld = world.sim
	sim.clock.paused = false
	sim.issue(CommandOrder.make("arrive", [], 0, Vector3i.ZERO, {"gap_s": 1.0}))
	for i in 30:
		sim.step_ticks(10)
		sim.cards.queue.clear()
		await process_frame
	world.hud.command_ui.close_all()
	sim.command.radio.queue.clear()
	while sim.command.radio.current != null:
		sim.step_ticks(5)
	world._jump_to_crew(0)
	await _say(world, sim, "거실에서 요구조자 1명 발견. 의식 없음.", "victim_found", Radio.Priority.VICTIM)
	await _shot(out + "chip_1_victim.png")
	sim.clock.paused = false
	while sim.command.radio.current != null:
		sim.step_ticks(5)
	await _say(world, sim, "공기 경보, 탈출합니다.", "air_alarm", Radio.Priority.SAFETY)
	await _shot(out + "chip_2_safety.png")
	quit()
