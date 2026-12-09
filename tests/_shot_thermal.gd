extends SceneTree
## 열화상 화면 캡처 (점검용, 테스트 목록에 넣지 않음): godot --path . -s res://tests/_shot_thermal.gd -- 저장폴더
## 2026-12-09 사용자: 열화상 모드의 사람도 지금 그림(도형이 아니라)으로 — 같은 자리를 보통·열화상으로 한 장씩


func _initialize() -> void:
	_run.call_deferred()


func _snap(out: String, name: String, frames := 6) -> void:
	for i in frames:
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
	sim.clock.paused = true
	# 분대 하나를 건물 안 거실 쪽에, 요구조자도 보이게
	var crew: Crew = sim.units.crews[0]
	var fp: Rect2i = sim.building.footprint(1)
	var at := Vector2(fp.get_center()) + Vector2(-2.0, 1.0)
	var k := 0
	for ff in crew.members():
		ff.aboard = false
		ff.level = 1
		ff.pos = at + Vector2(1.0, 0.4) * k
		ff.prev_pos = ff.pos
		ff.path.clear()
		k += 1
	for v in sim.rescue.victims:
		if v.level == 1:
			v.discovered = true
	world.set_view_level(1, false)
	world.camera.zoom = Vector2(1.1, 1.1)
	world.camera.position = world.projection().to_screen(at, 1.0)
	await _snap(out, "thermal_0_normal", 10)
	world.set_thermal(true)
	await _snap(out, "thermal_1_on", 10)
	# 바깥 (차·지휘관·관계인)
	world.set_thermal(false)
	world.set_view_level(1, false)
	var w = sim.command.survey.witnesses[0]
	world.camera.position = world.projection().to_screen(w.pos, 1.0)
	world.set_thermal(true)
	await _snap(out, "thermal_2_outside", 10)
	print("저장 ", out)
	quit()
