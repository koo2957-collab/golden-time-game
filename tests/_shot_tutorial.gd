extends SceneTree
## 튜토리얼 안내판 자리 점검 사진 (점검용, 테스트 목록에 넣지 않음, 2026-12-07): godot --path . -s res://tests/_shot_tutorial.gd -- 저장폴더
## ① 출동 중(왼쪽 출동 준비판은 안내판 아래) ② 현장 도착 뒤 ③ 지휘권 선언 창(왼쪽 옆 패널)이 열렸을 때 — 안내판은 창 오른쪽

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
	# 출동 중 장면 두어 개를 넘긴 뒤 찍는다 (준비판에 고른 것이 쌓이게)
	for n in 3:
		d._gap = 0.0
		for i in 2:
			await process_frame
		var s: Dictionary = d.current()
		if s.is_empty():
			break
		if str(s.mode) == "multi":
			d.confirm()
		else:
			d.choose(0)
			d.confirm()
	for i in 20:
		await process_frame
	await _shot(world, out + "tut_1_dispatch.png")
	var tut = world.hud.tutorial_ui
	print("출동 중: 안내판 %s~%.0f, 준비판 %s" % [tut._panel.position, tut.bottom(), d._prep.position])
	# 나머지 결정을 마치고 도착 (_shot_first_due.gd 와 같은 방법)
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
	for i in 20:
		await process_frame
	await _shot(world, out + "tut_2_arrived.png")
	print("도착: 안내판 %s~%.0f, 층 막대 %s" % [tut._panel.position, tut.bottom(), world.hud.floor_tabs.position])
	world.hud.command_ui.open_command_dialog()
	for i in 20:
		await process_frame
	await _shot(world, out + "tut_3_declare.png")
	print("선언 창: 옆 패널 오른쪽 %.0f, 안내판 %s~%.0f, 층 막대 %s" % [world.hud.command_ui.side_panel_right(), tut._panel.position, tut.bottom(), world.hud.floor_tabs.position])
	quit()


func _shot(world: Node, path: String) -> void:
	for i in 4:
		await process_frame
	root.get_texture().get_image().save_png(path)
