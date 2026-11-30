extends SceneTree
## 3D 주수 견본 (점검용, 테스트 목록에 넣지 않음, 2026-11-30): godot --path . -s res://tests/_shot_three_d.gd -- 저장폴더
## 개발용 주택에서 진압1이 거실 화점을 3D 주수로 진압 — 기법이 바뀔 때마다 무전과 화면을 남긴다

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = (args[0] if not args.is_empty() else OS.get_user_data_dir()) + "/"
	var gm = root.get_node_or_null("GameManager")
	gm.scenario_path = "res://data/scenarios/dev_house_fire.json"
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
	world.hud.card_ui.visible = false
	sim.command.resources.clear_schedule()
	sim.command.entry_order_required = false
	for c in [Vector3i(13, 20, 1), Vector3i(14, 20, 1)]:
		var o := sim.fire.opening_at(c)
		if o:
			o.locked = false
			o.is_open = true
	sim.doors.sync_blocking()
	sim.step_ticks(roundi(120.0 / SimClock.TICK_DT))  # 불이 자라게
	var crew := sim.units.get_crew(0)
	for i in crew.members().size():
		var ff := crew.members()[i]
		ff.aboard = false
		ff.pos = Vector2(13.5 + i * 0.6, 18.5)
		ff.prev_pos = ff.pos
		ff.level = 1
	sim.water.lay_hose(0, 0, sim.clock.tick)
	TestSuite.fetch_hose(sim, 0)
	var h := sim.water.hose_of_crew(0)
	for i in 3000:
		if h.charged:
			break
		sim.step_ticks(1)
	sim.water.start_spray(0, Vector3i(13, 15, 1), HoseLine.Pattern.PULSE, sim.clock.tick)
	sim.water.set_three_d(0, true)
	world._set_interior(true)
	world.hud.visible = false
	var shots := 0
	var last := ""
	for i in 2400:
		sim.step_ticks(1)
		if h.stage_key != last and h.spraying:
			last = h.stage_key
			print("%.1f초 %s · %s · 관창 (%.1f, %.1f) 방 상부 %.0f℃" % [sim.clock.tick * SimClock.TICK_DT, h.pattern_name(), h.stage_key, crew.leader.pos.x, crew.leader.pos.y,
				sim.fire.compartment_at(1, 13, 15).t_upper])
			if shots < 4:
				world.camera.zoom = Vector2(1.8, 1.8)
				world.camera.position = world.projection().to_screen(crew.leader.pos + Vector2(-1, -2), 1.0)
				sim.clock.paused = true
				# 끊어 쏘는 '켬' 순간에 찍는다
				for k in 60:
					await process_frame
					if not h.burst_off:
						break
				root.get_texture().get_image().save_png(out + "three_d_%d_%s.png" % [shots, h.stage_key])
				sim.clock.paused = false
				shots += 1
	for e in sim.events.of_type("nozzle_3d"):
		print("무전: ", e.text)
	quit()
