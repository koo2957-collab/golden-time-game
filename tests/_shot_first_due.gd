extends SceneTree
## 1착 구조대 도착 견본 (점검용, 테스트 목록에 넣지 않음, 2026-11-30): godot --path . -s res://tests/_shot_first_due.gd -- 저장폴더
## 튜토리얼: 선착 차량이 선 뒤(구조1 없음) → 1분 뒤 구조공작차가 들어와 구조1이 내린다

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = (args[0] if not args.is_empty() else OS.get_user_data_dir()) + "/"
	var gm = root.get_node_or_null("GameManager")
	gm.scenario_path = "res://data/scenarios/tutorial_basics.json"
	gm.skip_menu = true
	root.add_child(load("res://scenes/main/main.tscn").instantiate())
	for i in 10:
		await process_frame
	var world = root.get_node("Main/World")
	world.confine_mouse(false)
	world.camera.edge_scroll = false
	var sim: SimWorld = world.sim
	sim.decision_pause = false
	world.hud.card_ui.pauses = Callable()
	world.hud.card_ui.visible = false
	var d = world.hud.command_ui.dispatch
	# 출동 지령 결정을 모두 마친다 (도착 연출이 시작되게 — _shot_arrival.gd 와 같은 방법)
	for n in 60:
		d._gap = 0.0
		for i in 2:
			await process_frame
		var s: Dictionary = d.current()
		if s.is_empty():
			break
		if str(s.mode) == "multi":
			d.confirm()
		elif str(s.mode) == "select":
			d.choose(1)
			d.confirm()
		else:
			d.choose((s.options as Array).size() - 1 if str(s.kind) == "preassign" else 0)
	d.skip()
	for i in 600:
		if not d.active:
			break
		await process_frame
	for i in 900:
		if not world.camera.locked:
			break
		await process_frame
	world.hud.command_ui.close_all()
	var rescue := sim.units.squad_by_key("rescue1")
	var truck: Vehicle = sim.units.vehicles_of_squad(rescue.id)[0]
	sim.clock.speed = 8.0
	for i in 900:
		await process_frame
		if sim.clock.tick > 20 and not sim.command.resources.arriving_now():
			break
	print("선착 도착 %.0f초: 구조1 탐=%s 구조공작차 현장=%s 자리 %s" % [sim.clock.tick * SimClock.TICK_DT, rescue.crews[0].leader.aboard, not truck.away, truck.pos])
	await _shot(world, sim, out + "first_due_1.png")
	for i in 3000:
		await process_frame
		if not truck.away and truck.moving:
			break
	for i in 12:
		await process_frame
	print("구조공작차 들어오는 중 %.0f초 위치 %s" % [sim.clock.tick * SimClock.TICK_DT, truck.pos])
	await _shot(world, sim, out + "first_due_2.png")
	for i in 3000:
		await process_frame
		if not rescue.crews[0].leader.aboard:
			break
	for i in 30:
		await process_frame
	print("구조1 내림 %.0f초" % (sim.clock.tick * SimClock.TICK_DT))
	await _shot(world, sim, out + "first_due_3.png")
	for e in sim.events.of_type("vehicle_arrived"):
		print("  도착: ", e.vehicle, " (", e.squad, ") ", e.get("tick", ""))
	quit()


func _shot(world, sim: SimWorld, path: String) -> void:
	world._stop_arrival_zoom()
	world.camera.zoom = Vector2(0.8, 0.8)
	world.camera.position = world.projection().to_screen(Vector2(28, 30), 0.0)
	sim.clock.paused = true
	for i in 8:
		await process_frame
	root.get_texture().get_image().save_png(path)
	sim.clock.paused = false
