extends SceneTree
## 소화전 그림 캡처 (점검용, 테스트 목록에 넣지 않음): godot --path . -s res://tests/_shot_hydrant.gd -- 저장폴더
## 2026-12-10: 빨간 상자 대신 구운 지상식 소화전 (tools/blender/build_hydrant.py)


func _initialize() -> void:
	_run.call_deferred()


func _snap(out: String, name: String) -> void:
	for i in 5:
		await process_frame
	root.get_texture().get_image().save_png(out + name + ".png")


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
	for i in 3000:
		if not sim.command.resources.arriving_now():
			break
		sim.step_ticks(5)
	cu.close_all()
	sim.cards.queue.clear()
	world.hud.card_ui.visible = false
	print("소화전: ", sim.building.hydrants)
	for n in sim.building.hydrants.size():
		var h := Vector2(sim.building.hydrants[n]) + Vector2(0.5, 0.5)
		world._jump_to_spot(h, sim.building.levels()[0])
		for i in 30:
			await process_frame
		await _snap(out, "hydrant_%d" % n)
	# 차에 가리지 않은 모습 (사진용으로만 차를 치움)
	for v: Vehicle in sim.units.vehicles:
		v.pos += Vector2(40, 0)
	for n in sim.building.hydrants.size():
		world._jump_to_spot(Vector2(sim.building.hydrants[n]) + Vector2(0.5, 0.5), sim.building.levels()[0])
		for i in 30:
			await process_frame
		await _snap(out, "hydrant_%d_clear" % n)
		world.camera.zoom *= 2.0
		for i in 10:
			await process_frame
		await _snap(out, "hydrant_%d_zoom" % n)
	quit()
