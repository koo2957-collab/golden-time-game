extends SceneTree
## 팀 초상 헬멧 카드 사진 (점검용, 테스트 목록에 넣지 않음, 2026-12-08): godot --path . -s res://tests/_shot_team.gd -- 저장폴더


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := "user://"
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		out = args[0] + "/"
	var gm = root.get_node_or_null("GameManager")
	gm.scenario_path = "res://data/scenarios/sop214_1_day_living.json"
	gm.skip_menu = true
	root.add_child(load("res://scenes/main/main.tscn").instantiate())
	for i in 10:
		await process_frame
	var world = root.get_node("Main/World")
	world.confine_mouse(false)
	var cu = world.hud.command_ui
	var d = cu.dispatch
	d.answer_rest()
	d.skip()
	for i in 900:
		if not d.active and not world.camera.locked:
			break
		await process_frame
	var sim: SimWorld = world.sim
	for i in 4000:
		sim.step_ticks(5)
		if world.hud.team_strip.crews().size() >= 4 and not sim.command.resources.arriving_now():
			break
	cu.close_all()
	sim.cards.queue.clear()
	world.hud.card_ui.visible = false
	var strip = world.hud.team_strip
	var list: Array[int] = strip.crews()
	strip.selected = [list[0]] as Array[int]
	# 둘째 조 공기를 줄여 3칸 막대 보기
	if list.size() > 2:
		for ff in sim.units.get_crew(list[2]).members():
			ff.air_l = ff.air_capacity * 0.3
	for i in 20:
		await process_frame
	var img: Image = root.get_texture().get_image()
	img.save_png(out + "team_full.png")
	var r := Rect2i(Vector2i(strip.global_position) - Vector2i(20, 20), Vector2i(strip.size) + Vector2i(40, 40))
	var crop := img.get_region(r)
	crop.resize(crop.get_width() * 3, crop.get_height() * 3, Image.INTERPOLATE_NEAREST)
	crop.save_png(out + "team_zoom.png")
	quit()
