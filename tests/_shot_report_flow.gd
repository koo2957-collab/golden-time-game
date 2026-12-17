extends SceneTree
## 실제 화면으로 확인 (점검용, 테스트 목록에 넣지 않음): godot --path . -s res://tests/_shot_report_flow.gd -- 저장폴더
## 2026-12-17: 지휘권 선언 양식을 연 채로 지휘관이 건물을 도는 동안 시계가 한 번도 멈추지 않는가


func _initialize() -> void:
	_run.call_deferred()


func _snap(out: String, name: String) -> void:
	await process_frame
	root.get_texture().get_image().save_png(out + name + ".png")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] + "/" if not args.is_empty() else "user://"
	var gm = root.get_node_or_null("GameManager")
	gm.scenario_path = "res://data/scenarios/sop214_1_day_living.json"
	gm.skip_menu = true
	gm.mode = "교육"
	root.add_child(load("res://scenes/main/main.tscn").instantiate())
	for i in 10:
		await process_frame
	var world = root.get_node("Main/World")
	world.confine_mouse(false)
	var cu = world.hud.command_ui
	var d = cu.dispatch
	d.answer_rest()
	d.skip()
	for i in 3000:
		if not d.active and not world.camera.locked:
			break
		await process_frame
	var sim: SimWorld = world.sim
	var sel = world.selection
	var boss = sim.command.commander
	print("도착: 멈춤 ", sim.clock.paused, " / 틱 ", sim.clock.tick)
	while boss.aboard:
		await process_frame
	print("지휘관 내림: ", sim.clock.tick * 0.1, "초")
	sel._set_selection([] as Array[int], [] as Array[int], true)
	world._press_board("survey")
	world._press_board("declare")
	for c in [["fire", 1], ["victims", 2], ["use", 0]]:
		(cu._options[c[0]]).select_index(c[1])
	var t0 := sim.clock.tick
	var ms0 := Time.get_ticks_msec()
	var paused_frames := 0
	var scenes := {}
	var from: Vector2 = boss.pos
	var far := 0.0
	var shot := 0
	var worst := 0.0
	while Time.get_ticks_msec() - ms0 < 75000 and not sim.command.declared():
		await process_frame
		if sim.clock.paused and not sim.command.declared():
			paused_frames += 1
		far = maxf(far, boss.pos.distance_to(from))
		# 지휘관이 화면 가운데(보고 창을 뺀)에서 벗어난 거리 (화면 픽셀)
		if world._following and sim.command.survey.touring and Time.get_ticks_msec() - ms0 > 4000:
			var sc: Vector2 = (world.projection().to_screen(boss.pos) - world.camera.position) * world.camera.zoom.x
			worst = maxf(worst, (sc - Vector2(cu.side_panel_right() * 0.5, 0)).length())
		var c = world.hud.card_ui.current()
		if c != null:
			scenes[c.id] = true
		var el := (Time.get_ticks_msec() - ms0) / 1000.0
		if shot == 0 and el > 12.0:
			shot = 1
			await _snap(out, "report_walk_1")
		if shot == 1 and el > 35.0:
			shot = 2
			await _snap(out, "report_walk_2")
			for key in cu._options:
				if not cu._options[key].has_choice():
					cu._options[key].select_index(0)
			cu._update_submit()
			cu.submit_report()
	print("양식 동안 실제 %.0f초 / 현장 %.0f초 / 멈춘 프레임 %d / 지휘관이 간 거리 %.0f칸 / 아는 면 %s" % [(Time.get_ticks_msec() - ms0) / 1000.0, (sim.clock.tick - t0) * 0.1, paused_frames, far, sim.command.survey.faces_seen.keys()])
	print("본 무전 장면: ", scenes.keys(), " / 대기 ", sim.cards.queue.map(func(q): return q.id), " / 선언됨 ", sim.command.declared(), " / 힌트 ", world.hud.hint_ui.shown.keys())
	print("따라가는 동안 지휘관이 화면 가운데에서 가장 멀어진 거리 %.0fpx / 도착 출동대 %s / 지휘소 %s" % [worst, sim.command.arrived_text(), sim.command.report.get("post_cell")])
	await _snap(out, "report_after")
	for i in 20:
		await process_frame
	print("선언 뒤 장면 떠 있음 ", world.hud.card_ui.scene_open(), " → 멈춤 ", sim.clock.paused)
	if world.hud.card_ui.scene_open():
		world.hud.card_ui.choose(0)
		sim.cards.queue.clear()
		for i in 20:
			await process_frame
		print("답한 뒤 멈춤 ", sim.clock.paused, " 힌트 멈춤 ", world.hud.hint_ui.visible_hint() and world.hud.hint_ui.holds)
	if world.hud.hint_ui.visible_hint():
		world.hud.hint_ui.close_hint()
	cu.open_info_dialog()
	print("현장 정보 창 → 멈춤 ", sim.clock.paused)
	cu.close_all()
	print("닫으면 → 멈춤 ", sim.clock.paused)
	cu.open_update_dialog()
	print("보완 보고 창 → 멈춤 ", sim.clock.paused)
	cu.close_all()
	# 다시 둘러보기 → 따라감 → 직접 화면을 움직이면 풀림 → 다시 누르면 따라감
	for k in 2:
		world._press_board("survey")
		for i in 60:
			await process_frame
		print("둘러보기 누름 → 따라감 ", world._following)
		Input.action_press("camera_left")
		for i in 60:
			await process_frame
		Input.action_release("camera_left")
		print("방향키로 움직임 → 따라감 ", world._following)
	quit()
