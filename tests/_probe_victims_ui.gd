extends SceneTree
## 요구조자 화면 점검 (점검용, 테스트 목록에 넣지 않음, 2026-11-30): godot --path . -s res://tests/_probe_victims_ui.gd -- 저장폴더 [시나리오]
## 게임 화면 흐름(출동 → 도착 → 내부 보기)에서 요구조자 발견 상태와 그 방 화면을 찍는다

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = (args[0] if not args.is_empty() else OS.get_user_data_dir()) + "/"
	var gm = root.get_node_or_null("GameManager")
	gm.scenario_path = "res://data/scenarios/%s.json" % (args[1] if args.size() > 1 else "tutorial_basics")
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
	world.hud.command_ui.dispatch.skip()
	for i in 600:
		if not world.camera.locked:
			break
		await process_frame
	world.hud.command_ui.close_all()
	var report := func(tag: String) -> void:
		for v in sim.rescue.victims:
			print("[%s] %.1f초 %s 발견=%s 안개=%s 보임=%s 대원눈=%s" % [tag, sim.clock.tick * SimClock.TICK_DT, v.label(), v.discovered, sim.perception.enabled,
				sim.perception.is_visible(v.level, floori(v.pos.x), floori(v.pos.y)), sim.perception.is_crew_visible(v.level, floori(v.pos.x), floori(v.pos.y))])
		for e in sim.events.of_type("victim_found"):
			print("   발견 기록: ", e)
	report.call("도착")
	world._set_interior(true)
	for i in 30:
		await process_frame
	report.call("내부 보기")
	# 대원이 내려 움직이는 동안 (지시 없이) 2분
	for k in 24:
		sim.step_ticks(roundi(5.0 / SimClock.TICK_DT))
		if sim.rescue.victims[0].discovered:
			break
	report.call("2분 뒤")
	for c in sim.units.crews:
		print("   조 %d %s 내림=%s 위치 (%.1f, %.1f)" % [c.id, sim.units.squads[c.squad_id].name, not c.leader.aboard, c.leader.pos.x, c.leader.pos.y])
	var v: Victim = sim.rescue.victims[0]
	world.hud.visible = false
	world.camera.zoom = Vector2(1.6, 1.6)
	world.camera.position = world.projection().to_screen(v.pos, 1.0)
	for i in 10:
		await process_frame
	root.get_texture().get_image().save_png(out + "victim_view.png")
	quit()
