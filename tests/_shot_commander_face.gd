extends SceneTree
## 멈춘 지휘관이 건물을 바라보는지 사진 (점검용, 테스트 목록에 넣지 않음, 2026-12-12):
## godot --path . -s res://tests/_shot_commander_face.gd -- 저장폴더 [시나리오]


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = (args[0] if not args.is_empty() else OS.get_user_data_dir()) + "/"
	var scen: String = args[1] if args.size() > 1 else "sop214_1_day_living"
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
	var c = sim.command.commander
	var b = sim.building
	var fp: Rect2i = b.footprint(b.levels()[0])
	# 건물 네 둘레에 세워 본다 (걸어온 방향은 일부러 건물 반대쪽)
	var spots := [Vector2(c.pos), Vector2(fp.position.x - 6.0, fp.get_center().y), Vector2(fp.end.x + 6.0, fp.end.y + 6.0)]
	for k in spots.size():
		var p: Vector2 = spots[k]
		c.prev_pos = p - (Vector2(fp.get_center()) - p).normalized() * 0.3
		c.pos = p
		await _frames(2)
		c.prev_pos = p
		world.camera.zoom = Vector2(1.8, 1.8)
		world.camera.position = world.projection().to_screen(p, 1.0)
		await _frames(60)
		root.get_texture().get_image().save_png(out + "face_%d.png" % k)
	# ` 키로 지휘관 고르기 → 오른쪽 위 지휘관 판
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_QUOTELEFT
	ev.pressed = true
	Input.parse_input_event(ev)
	await _frames(20)
	root.get_texture().get_image().save_png(out + "face_card.png")
	quit()
