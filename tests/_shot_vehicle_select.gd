extends SceneTree
## 차량 선택 외곽선·운전원 외곽선 캡처 (점검용, 테스트 목록에 넣지 않음): godot --path . -s res://tests/_shot_vehicle_select.gd -- 저장폴더
## 2026-12-10: 고른 차 = 차 그림 전체 노란 외곽선, 운전원 마우스 올림 = 노란 외곽선·누르면 그 차, 차에 가려진 운전원 = 출동대 색 외곽선


func _initialize() -> void:
	_run.call_deferred()


func _snap(out: String, name: String) -> void:
	for i in 5:
		await process_frame
	root.get_texture().get_image().save_png(out + name + ".png")


var FL: GDScript


func _run() -> void:
	FL = load("res://scripts/ui/building/floor_layer.gd")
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
	sim.step_ticks(300)
	cu.close_all()
	sim.cards.queue.clear()
	world.hud.card_ui.visible = false
	var sel = world.selection
	# 운전원이 밖에 나와 있는 차 (없으면 첫 펌프차)
	var pick: Vehicle = null
	for i in 10:
		await process_frame
		for v in sim.units.vehicles:
			if not v.away and FL.driver_spot(v.id) != null:
				pick = v
				break
		if pick != null:
			break
	if pick == null:
		for v in sim.units.vehicles:
			if not v.away and v.is_pump():
				pick = v
				break
	print("차: ", pick.short_name, " 운전원 자리: ", FL.driver_spot(pick.id))
	world._jump_to_spot(pick.pos, sim.building.levels()[0])
	world.camera.zoom = Vector2(1.4, 1.4)
	world.camera.position = world.projections[world.ViewMode.ISO].to_screen(pick.pos)
	sel._set_selection([] as Array[int], [pick.id] as Array[int])
	await _snap(out, "vsel_1_selected")
	sel._set_selection([] as Array[int], [] as Array[int])
	var spot: Variant = FL.driver_spot(pick.id)
	if spot != null:
		var off: Vector2 = sel._floor_off(sim.building.levels()[0])
		var proj = world.projections[world.ViewMode.ISO]
		var at: Vector2 = (spot as Vector2) + off + proj.to_screen(Vector2.ZERO, proj.pick_height_m) - proj.to_screen(Vector2.ZERO, 0.0)
		print("운전원 판정: ", sel._driver_at(at), " (기대 ", pick.id, ")")
		root.warp_mouse(sel.get_canvas_transform() * at)
		for i in 5:
			await process_frame
		print("올림: ", sel._g_obj, " → ", sel.hovered_driver())
	await _snap(out, "vsel_2_hover")
	root.warp_mouse(Vector2(20, 300))
	await _snap(out, "vsel_3_none")
	quit()
