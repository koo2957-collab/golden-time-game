extends SceneTree
## 튜토리얼 가운데 카드·화살표 캡처 (점검용, 테스트 목록에 넣지 않음, 2026-12-13):
## godot --path . -s res://tests/_shot_tutorial.gd -- 저장폴더
## tut_1 = 지휘권 선언 단계 가운데 카드, tut_2 = 확인 뒤 '보고' 묶음 화살표, tut_3 = 묶음을 펴면 '지휘권 선언' 화살표


func _initialize() -> void:
	_run.call_deferred()


func _snap(out: String, name: String) -> void:
	for i in 6:
		await process_frame
	root.get_texture().get_image().save_png(out + name + ".png")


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
	var tut = world.hud.tutorial_ui
	# 첫 단계(출동 지령) 카드를 닫고 출동을 넘긴다
	for i in 30:
		await process_frame
	await _snap(out, "tut_0")
	tut.confirm()
	var d = world.hud.command_ui.dispatch
	d.answer_rest()
	d.skip()
	for i in 900:
		if not d.active and not world.camera.locked:
			break
		await process_frame
	for i in 200:
		tut.check()
		if tut.card_open:
			break
		await process_frame
	await _snap(out, "tut_1")
	tut.confirm()
	await _snap(out, "tut_2")
	world.hud.open_board_group("report")
	await _snap(out, "tut_3")
	quit()
