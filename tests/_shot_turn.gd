extends SceneTree
## 외부 화면 돌리기 사진 (점검용, 테스트 목록에 넣지 않음): godot --path . -s res://tests/_shot_turn.gd -- 저장폴더 [시나리오] [배율]
## 2026-12-11: 방향 0~3을 차례로 찍는다 (건물 가운데 고정)


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = (args[0] if not args.is_empty() else OS.get_user_data_dir()) + "/"
	var scen: String = args[1] if args.size() > 1 else "sop214_1_day_living"
	var zoom := float(args[2]) if args.size() > 2 else 0.9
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
	sim.step_ticks(600)
	sim.cards.queue.clear()
	sim.clock.paused = true
	world.set_view_level(sim.building.levels()[0], true)
	await _frames(5)
	var b = sim.building
	var center := Vector2(b.footprint(b.levels()[0]).get_center())
	for t in 4:
		world.set_turn(t)
		world.camera.zoom = Vector2(zoom, zoom)
		world.camera.position = world.projection().to_screen(center, 3.0)
		await _frames(8)
		root.get_texture().get_image().save_png(out + "turn_%d.png" % t)
	# 자동 돌리기: 지휘관을 건물 북쪽(뒤)으로 옮기면 북쪽 면이 보이게 돌아간다
	world.set_turn(0)
	var c = sim.command.commander
	var fp: Rect2i = b.footprint(b.levels()[0])
	c.pos = Vector2(fp.get_center().x, fp.position.y - 4.0)
	c.prev_pos = c.pos
	await _frames(4)
	print("자동 돌리기 뒤 방향: ", world.view_turn)
	world.camera.position = world.projection().to_screen(c.pos, 1.0)
	await _frames(6)
	root.get_texture().get_image().save_png(out + "turn_auto.png")
	# 내부 화면은 기본 방향, 외부로 나오면 고른 방향으로
	var iso = world.projections[0]
	world.set_view_level(b.levels()[0], false)
	await _frames(3)
	print("내부: 그리기 방향 ", iso.turn, " / 고른 방향 ", world.view_turn, " / 나침반 ", world.hud.floor_bar.rotatable)
	world.set_view_level(b.levels()[0], true)
	await _frames(3)
	print("외부: 그리기 방향 ", iso.turn, " / 나침반 ", world.hud.floor_bar.rotatable)
	quit()
