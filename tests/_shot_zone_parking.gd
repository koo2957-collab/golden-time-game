extends SceneTree
## 구급차·지휘차가 바닥 표시 자리에 선 모습 사진 (점검용, 테스트 목록에 넣지 않음, 2026-12-13):
## godot --path . -s res://tests/_shot_zone_parking.gd -- 저장폴더 [시나리오]


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = (args[0] if not args.is_empty() else OS.get_user_data_dir()) + "/"
	var scen: String = args[1] if args.size() > 1 else "sop222_1_highrise_25f"
	var gm = root.get_node_or_null("GameManager")
	gm.scenario_path = "res://data/scenarios/%s.json" % scen
	gm.skip_menu = true
	root.add_child(load("res://scenes/main/main.tscn").instantiate())
	await _frames(10)
	var world = root.get_node("Main/World")
	world.confine_mouse(false)
	world.camera.edge_scroll = false
	var sim = world.sim
	sim.decision_pause = false
	world.hud.card_ui.pauses = Callable()
	var d = world.hud.command_ui.dispatch
	d.answer_rest()
	d.skip()
	for i in 900:
		if not d.active and not world.camera.locked:
			break
		await process_frame
	world.hud.command_ui.close_all()
	world.hud.card_ui.visible = false
	var res = sim.command.resources
	res.clear_schedule()
	res.schedule("ems1", sim.clock.tick)
	res.schedule("ems2", sim.clock.tick + 100)
	sim.transfer.arrive_tick = sim.clock.tick + 200
	# 차가 들어오는 중간 한 장, 다 선 뒤 한 장
	var zone := Rect2(sim.building.zone_rect("ems")).merge(Rect2(sim.building.zone_rect("command_post")))
	world.camera.zoom = Vector2(1.1, 1.1)
	world.camera.position = world.projection().to_screen(zone.get_center() + Vector2(0, -6), 0.0)
	for k in 2:
		for i in (260 if k == 0 else 900):
			sim.step_ticks(1)
			sim.cards.queue.clear()
			if i % 10 == 0:
				await process_frame
		sim.clock.paused = true
		world.hud.command_ui.close_all()
		for f in 30:
			world.camera.zoom = Vector2(0.9, 0.9)
			world.camera.position = world.projection().to_screen(zone.get_center() + Vector2(0, -4), 0.0)
			await process_frame
		root.get_texture().get_image().save_png(out + "zone_%d.png" % k)
		sim.clock.paused = false
	quit()
