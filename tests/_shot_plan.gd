extends SceneTree
## 점검용 (테스트 목록에 넣지 않음): 한 층 평면을 화면 글·창 없이 찍는다
## godot --path . -s res://tests/_shot_plan.gd -- 저장폴더 시나리오 층 확대 [칸x 칸y]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var gm = root.get_node_or_null("GameManager")
	gm.scenario_path = "res://data/scenarios/%s.json" % args[1]
	gm.skip_menu = true
	root.add_child(load("res://scenes/main/main.tscn").instantiate())
	for i in 10:
		await process_frame
	var world = root.get_node("Main/World")
	world.confine_mouse(false)
	world.camera.edge_scroll = false
	world.hud.command_ui.close_all()
	var sim: SimWorld = world.sim
	var d = world.hud.command_ui.dispatch
	d.answer_rest()
	d.skip()
	for i in 600:
		if not d.active and not world.camera.locked:
			break
		await process_frame
	sim.perception.enabled = false
	var lv := int(args[2])
	world.set_view_level(lv, false)
	world.hud.visible = false
	for n in world.hud.get_children():
		if n is CanvasItem:
			n.visible = false
	var fp := sim.building.footprint(lv)
	var at := Vector2(float(args[4]), float(args[5])) if args.size() > 5 else Vector2(fp.get_center())
	for i in 40:
		sim.cards.queue.clear()
		await process_frame
	var zoom := float(args[3])
	world.camera.zoom = Vector2(zoom, zoom)
	world.camera.position = world.projection().to_screen(at)
	for i in 8:
		await process_frame
	root.get_texture().get_image().save_png("%s/plan_%d_%s.png" % [args[0], lv, args[3]])
	quit()
