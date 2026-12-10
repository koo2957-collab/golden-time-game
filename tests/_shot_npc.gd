extends SceneTree
## NPC 화면 캡처 (점검용, 테스트 목록에 넣지 않음): godot --path . -s res://tests/_shot_npc.gd -- 저장폴더 [wave|ask]
## 2026-12-10: 창가 요구조자 손 흔들기(건물 안·외관), 관계인 답 말풍선·마우스 올림 외곽선


func _initialize() -> void:
	_run.call_deferred()


func _snap(out: String, name: String) -> void:
	for i in 6:
		await process_frame
	root.get_texture().get_image().save_png(out + name + ".png")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = (args[0] if not args.is_empty() else OS.get_user_data_dir()) + "/"
	var mode: String = args[1] if args.size() > 1 else "wave"
	var gm = root.get_node_or_null("GameManager")
	gm.scenario_path = "res://data/scenarios/sop213_2_apartment_night.json" if mode == "wave" else "res://data/scenarios/sop214_1_day_living.json"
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
	sim.clock.paused = true
	if mode == "wave":
		for v in sim.rescue.victims:
			if not v.jumper:
				continue
			v.discovered = true
			world.set_view_level(v.level, false)
			for i in 10:
				await process_frame
			world._jump_to_spot(v.pos, v.level)
			world.camera.zoom = Vector2(2.0, 2.0)
			for i in 10:
				await process_frame
			await _snap(out, "wave_inside")
			world._jump_to_spot(v.pos, sim.building.levels()[0])
			world.set_view_level(sim.building.levels()[0], true)
			for i in 10:
				await process_frame
			world.camera.zoom = Vector2(1.4, 1.4)
			world.camera.position = world.projection().to_screen(v.pos + Vector2(0, 6), 9.0)
			for i in 10:
				await process_frame
			await _snap(out, "wave_outside")
			print("창가 요구조자 ", v.label(), " 층 ", v.level)
			break
	else:
		var sel = world.selection
		var w = sim.command.survey.witnesses[0]
		var lv: int = sim.building.levels()[0]
		world._jump_to_spot(w.pos, lv)
		world.camera.zoom = Vector2(2.2, 2.2)
		for i in 10:
			await process_frame
		sel.notice_ping(w.pos, lv, Color("facc15"), "“할머니랑 손자가 같이 살아요.”", 30.0)
		sel.notice_ping(w.pos, lv, Color("facc15"), "“1층 거실 쪽 창문에서 검은 연기가 먼저 났어요.”", 30.0)
		await _snap(out, "ask_bubble")
		# 마우스를 관계인에게 (외곽선)
		var at: Vector2 = sel._witness_screen(0).pos - Vector2(0, 40)
		var vp := root.get_viewport()
		var screen: Vector2 = vp.get_canvas_transform() * at
		vp.warp_mouse(screen)
		sel._g_obj = {"kind": "witness", "witness": 0, "off": Vector2.ZERO, "text": "우클릭: 지휘관이 가서 묻기"}
		await _snap(out, "ask_hover")
	quit()
