extends SceneTree
## 지도 가장자리 점검 사진 (점검용, 테스트 목록에 넣지 않음):
## godot --path . -s res://tests/_shot_site_corners.gd -- 저장폴더 시나리오
## 도착 뒤 가장 멀리(0.5) — 가운데·네 귀퉁이


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] + "/"
	var scen: String = args[1]
	var gm = root.get_node_or_null("GameManager")
	gm.scenario_path = "res://data/scenarios/%s.json" % scen
	gm.skip_menu = true
	root.add_child(load("res://scenes/main/main.tscn").instantiate())
	for i in 10:
		await process_frame
	var world = root.get_node("Main/World")
	world.confine_mouse(false)
	world.camera.edge_scroll = false
	world.hud.command_ui.close_all()
	world.hud.card_ui.pauses = Callable()
	var sim: SimWorld = world.sim
	sim.decision_pause = false
	var d = world.hud.command_ui.dispatch
	d.answer_rest()
	d.skip()
	for i in 900:
		if not d.active and not world.camera.locked:
			break
		await process_frame
	for i in 4000:
		if not sim.command.resources.arriving_now():
			break
		sim.step_ticks(5)
		sim.cards.queue.clear()
	sim.cards.queue.clear()
	var cam: RtsCamera = world.camera
	# 세 번째 인자: 확대 (기본 0.5 — 가장 멀리). 확대하면 가운데만 찍는다
	var zoom := float(args[2]) if args.size() > 2 else 0.5
	cam.zoom = Vector2(zoom, zoom)
	var b: Rect2 = cam.bounds
	var spots := {"c": b.get_center(), "l": Vector2(b.position.x, b.get_center().y), "r": Vector2(b.end.x, b.get_center().y), "t": Vector2(b.get_center().x, b.position.y), "b": Vector2(b.get_center().x, b.end.y)}
	# 둘레 집마다 (Kenney 건물 그림 점검, 2026-12-12)
	var hi := 0
	for it: Dictionary in sim.building.surroundings:
		if it.kind == "house":
			spots["h%d" % hi] = (world.projections[0] as IsoProjection).to_screen(Rect2(it.rect).get_center(), 6.0)
			hi += 1
	if zoom > 0.5:
		spots = {"z%d" % roundi(zoom * 10): spots.c}
	for k: String in spots:
		cam.position = spots[k]
		for i in 6:
			await process_frame
		root.get_texture().get_image().save_png(out + "corner_%s_%s.png" % [scen, k])
	quit()
