extends SceneTree
## 헤드랜턴이 헬멧에서 나오는지 8방향 × 선 자세·낮은 자세로 찍는다 (점검용, 테스트 목록에 넣지 않음, 2026-12-08):
## godot --path . -s res://tests/_shot_lantern_dirs.gd -- 저장폴더 [시나리오]
## 저장: lantern_dirs.png (위 줄 선 자세 0~7, 아래 줄 낮은 자세 0~7)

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
	var lv: int = sim.building.levels()[0]
	world._set_interior(true)
	world.set_view_level(lv)
	while sim.clock.tick < 1500:
		sim.step_ticks(10)
		sim.cards.queue.clear()
		world.hud.command_ui.close_all()
		await process_frame
	world.hud.card_ui.visible = false
	# 연기 찬 방 가운데에 한 사람만 세우고, 같은 조의 나머지는 멀리 (그림이 겹치지 않게)
	var room: Compartment = null
	for c in sim.fire.comps:
		if c.level == lv and c.cells.size() > 20 and c.layer_depth > 0.3 and sim.fire.grid.burning.is_empty() == false:
			room = c
			break
	if room == null:
		room = sim.fire.comps[0]
	var crew: Crew = sim.units.crews[0]
	var who: Firefighter = crew.leader
	var at := Vector2(room.rect.get_center())
	for ff in crew.members():
		ff.aboard = false
		ff.level = lv
		ff.path.clear()
		ff.pos = at if ff == who else Vector2(-50, -50)
		ff.prev_pos = ff.pos
	sim.step_ticks(1)
	# 시계를 멈춘다 — 돌면 대원 상태 계산이 자세(crouched)를 연기에 맞춰 다시 정한다
	sim.clock.paused = true
	world._jump_to_crew(crew.id)
	for i in 30:
		await process_frame
	world.camera.zoom *= 2.2
	var shots: Array[Image] = []
	for crouch: bool in [false, true]:
		who.crouched = crouch
		# 자세가 바뀌면 그림은 잠깐 기다렸다 바꾼다 (_hold_anim) — 넉넉히 기다린다
		for i in 90:
			await process_frame
		for k in 8:
			for l in world.iso_view.layers:
				l._facing[who.id] = k
			for i in 6:
				await process_frame
			var img := root.get_texture().get_image()
			var w := img.get_width()
			var h := img.get_height()
			shots.append(img.get_region(Rect2i(w / 2 - 130, h / 2 - 170, 260, 300)))
	var sheet := Image.create(260 * 8, 300 * 2, false, shots[0].get_format())
	for j in shots.size():
		sheet.blit_rect(shots[j], Rect2i(0, 0, 260, 300), Vector2i((j % 8) * 260, (j / 8) * 300))
	sheet.save_png(out + "lantern_dirs.png")
	quit()
