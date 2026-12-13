extends SceneTree
## 계단 오르기 캡처 (점검용, 테스트 목록에 넣지 않음): godot --path . -s res://tests/_shot_stairs.gd -- 저장폴더
## 2026-12-10: 1층 계단에서 3층으로 — 보이는 층(1개 층 보기 위아래 1층)에서 디딤판을 따라 오르는 모습


func _initialize() -> void:
	_run.call_deferred()


func _snap(out: String, name: String) -> void:
	for i in 4:
		await process_frame
	root.get_texture().get_image().save_png(out + name + ".png")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = (args[0] if not args.is_empty() else OS.get_user_data_dir()) + "/"
	var gm = root.get_node_or_null("GameManager")
	gm.scenario_path = "res://data/scenarios/sop213_1_apartment_3f.json"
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
	if world.hud.tutorial_ui:
		world.hud.tutorial_ui.visible = false
	var d = world.hud.command_ui.dispatch
	d.answer_rest()
	d.skip()
	for i in 900:
		if not d.active and not world.camera.locked:
			break
		await process_frame
	world.hud.command_ui.close_all()
	world.hud.card_ui.visible = false
	sim.cards.queue.clear()
	# 첫 분대를 1층 계단 칸에 세우고 3층까지
	var lv := sim.building.levels()[0]
	var cell := Vector2i(-1, -1)
	for y in sim.building.height:
		for x in sim.building.width:
			if cell.x < 0 and sim.building.cell(lv, x, y) == BuildingData.Cell.STAIRS and sim.building.cell(lv + 1, x, y) == BuildingData.Cell.STAIRS:
				cell = Vector2i(x, y)
	var crew: Crew = sim.units.crews[0]
	var ff: Firefighter = crew.leader
	var k := 0
	for m in crew.members():
		m.path.clear()
		m.aboard = false
		m.level = lv
		m.prev_level = lv
		m.pos = Vector2(cell) + Vector2(0.5 + 0.0 * k, 0.5 + k)
		m.prev_pos = m.pos
		k += 1
	sim.units.order_move([crew.id] as Array[int], Vector3i(cell.x, cell.y, 3), sim.pathfinder)
	world.set_view_level(2, false)
	world._jump_to_spot(Vector2(cell), 2)
	world.camera.zoom = Vector2(1.0, 1.0)
	sim.clock.paused = true
	var shots := 0
	var t := 0.0
	while ff.level != 3 and t < 80.0 and shots < 8:
		# 진입 허가 규칙 등 다른 시스템 없이 이동만 (사진용) — 아래층 그림이 틱으로 다시 그려지게 틱만 올린다
		sim.units.step(SimClock.TICK_DT)
		sim.clock.tick += 1
		t += SimClock.TICK_DT
		if fmod(t, 1.25) < SimClock.TICK_DT:
			await _snap(out, "climb_%02d" % shots)
			print("%.1f초 층 %d 오름 %.2f" % [t, ff.level, ff.climb_progress()])
			shots += 1
	quit()
