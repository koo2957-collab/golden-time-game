extends SceneTree
## 고른 대원 발밑 노란 원 캡처 (점검용, 테스트 목록에 넣지 않음, 2026-12-13):
## godot --path . -s res://tests/_shot_select_ring.gd -- 저장폴더 [시나리오] [틱]
## 차에서 내린 첫 분대를 골라 가까이 찍는다 — 보이는 대원은 발밑 원, 차·건물에 가려진 대원만 외곽선


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = (args[0] if not args.is_empty() else OS.get_user_data_dir()) + "/"
	var scen: String = args[1] if args.size() > 1 else "sop214_1_day_living"
	var ticks := int(args[2]) if args.size() > 2 else 300
	var gm = root.get_node_or_null("GameManager")
	gm.scenario_path = "res://data/scenarios/%s.json" % scen
	gm.skip_menu = true
	root.add_child(load("res://scenes/main/main.tscn").instantiate())
	for i in 10:
		await process_frame
	var world = root.get_node("Main/World")
	world.confine_mouse(false)
	world.camera.edge_scroll = false
	var cu = world.hud.command_ui
	var d = cu.dispatch
	d.answer_rest()
	d.skip()
	for i in 900:
		if not d.active and not world.camera.locked:
			break
		await process_frame
	world.camera.locked = false
	var sim: SimWorld = world.sim
	for i in 3000:
		if not sim.command.resources.arriving_now():
			break
		sim.step_ticks(5)
	sim.step_ticks(ticks)
	cu.close_all()
	sim.cards.queue.clear()
	world.hud.card_ui.visible = false
	sim.clock.paused = true
	# 대원이 둘 이상 내린 분대
	var ids: Array[int] = []
	var at := Vector2.ZERO
	for sq: Squad in sim.units.squads:
		var on: Array[int] = []
		for c: Crew in sq.crews:
			for ff: Firefighter in c.members():
				if not ff.aboard and not ff.incapacitated:
					on.append(ff.id)
					at = ff.pos
		if on.size() >= 2:
			ids = on
			break
	print("고른 대원: ", ids)
	var proj = world.projections[world.ViewMode.ISO]
	# smoke: 연기가 가장 두꺼운 방에 고른 대원을 두고 내부 화면으로 (헬멧 띠가 분대 색인지 보기)
	if OS.get_environment("SHOT_SMOKE") != "":
		var best: Compartment = null
		for c: Compartment in sim.fire.comps:
			if best == null or c.layer_depth > best.layer_depth:
				best = c
		print("연기 방: ", best.rect, " 층 ", best.level, " 깊이 ", best.layer_depth)
		var k := 0
		for ff: Firefighter in sim.units.firefighters:
			if not ff.id in ids:
				continue
			ff.level = best.level
			ff.path.clear()
			ff.pos = Vector2(best.rect.get_center()) + Vector2(0.5 + k * 1.2, 0.5)
			k += 1
		at = Vector2(best.rect.get_center())
		world.set_view_level(best.level, false)
	for f in 30:
		world.camera.zoom = Vector2(1.8, 1.8)
		world.camera.position = proj.to_screen(at, 0.0)
		await process_frame
	# SHOT_ALL: 내린 대원이 있는 모든 조 + 모든 차 (구조·구급·운전원 고리 보기) — 화면은 구급차 쪽
	var vids: Array[int] = []
	if OS.get_environment("SHOT_ALL") != "":
		ids = []
		for c: Crew in sim.units.crews:
			for ff: Firefighter in c.members():
				if not ff.aboard and not c.id in ids:
					ids.append(c.id)
		for v: Vehicle in sim.units.vehicles:
			if not v.away:
				vids.append(v.id)
				if v.type == OS.get_environment("SHOT_ALL"):
					at = v.pos
		print("조 ", ids, " 차 ", vids)
		for f in 10:
			world.camera.position = proj.to_screen(at, 0.0)
			await process_frame
	world.selection._set_selection(ids, vids)
	for i in 8:
		await process_frame
	root.get_texture().get_image().save_png(out + "ring_%s.png" % scen)
	quit()
