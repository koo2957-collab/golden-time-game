extends SceneTree
## 화면 글자 점검 사진 (점검용, 테스트 목록에 넣지 않음, 2026-12-07 글자 줄이기):
## godot --path . -s res://tests/_shot_ui_text.gd -- 저장폴더 [시나리오]
## ① 진압 분대 선택(정보 창·초상) ② 질문 카드 ③ 무전 자막·알림이 쌓인 화면


func _initialize() -> void:
	_run.call_deferred()


func _shot(name: String, out: String) -> void:
	for i in 8:
		await process_frame
	root.get_texture().get_image().save_png(out + name)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = (args[0] if not args.is_empty() else OS.get_user_data_dir()) + "/"
	var scen: String = args[1] if args.size() > 1 else "sop214_1_day_living"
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
		sim.cards.queue.clear()
	for v in sim.units.vehicles:
		v.away = false
	for c in sim.units.crews:
		for ff in c.members():
			ff.aboard = false
	# 진압 분대에 진압 지시 → 카드가 뜰 때까지
	var crew: Crew = sim.units.crews[0]
	var target := Vector3i(-1, -1, -1)
	for i in sim.fire.grid.burning:
		target = sim.fire.grid.cell_of(i)
		break
	if target.x >= 0:
		sim.tactical.order("attack", crew.id, target, sim.clock.tick)
	for i in 3000:
		sim.step_ticks(1)
		if not sim.cards.queue.is_empty():
			break
		await process_frame if i % 50 == 0 else null
	world.selection._set_selection([crew.id] as Array[int])
	await _shot("ui_1_card.png", out)
	# 카드에 답하고 조금 더 진행 → 무전·알림이 쌓인 화면
	for k in 6:
		for card in sim.cards.queue.duplicate():
			sim.cards.answer(card.uid, 0, sim.clock.tick)
		for i in 200:
			sim.step_ticks(1)
		await process_frame
	world.selection._set_selection([crew.id] as Array[int])
	await _shot("ui_2_selected.png", out)
	world.selection._set_selection([sim.units.crews[1].id] as Array[int])
	await _shot("ui_3_rescue.png", out)
	quit()
