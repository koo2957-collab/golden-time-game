extends SceneTree
## 방향 바꾸기 장면 캡처 (점검용, 테스트 목록에 넣지 않음): godot --path . -s res://tests/_shot_turn_motion.gd -- 저장폴더
## 2026-12-20 사용자: ① 방수 중 동쪽 → 남쪽으로 돌릴 때 뒤 사람이 일어서서 걸어가 다시 방수 자세 (호스는 관창수 손까지)
## ② 들것을 동쪽으로 밀다 남쪽으로 꺾을 때 앞 대원이 돌아가며 따라옴. 시계를 멈추고 상태를 손으로 만든다


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	var out := "user://"
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		out = args[0] + "/"
	var gm = root.get_node_or_null("GameManager")
	gm.scenario_path = "res://data/scenarios/sop214_1_day_living.json"
	gm.skip_menu = true
	root.add_child(load("res://scenes/main/main.tscn").instantiate())
	await _frames(10)
	var world = root.get_node("Main/World")
	world.confine_mouse(false)
	world.hud.command_ui.close_all()
	world.hud.card_ui.pauses = Callable()
	world.hud.card_ui.visible = false
	var sim: SimWorld = world.sim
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
	world.hud.card_ui.visible = false
	sim.clock.paused = true
	# ① 방수
	var crew: Crew = sim.units.crews[0]
	var at := Vector2(46.5, 38.5)
	for ff in crew.members():
		ff.aboard = false
		ff.level = 1
		ff.pos = at
		ff.prev_pos = at
		ff.path.clear()
	var hose := HoseLine.new()
	hose.id = 900
	hose.vehicle_id = sim.units.vehicles[0].id
	hose.crew_id = crew.id
	hose.flowing = true
	hose.spraying = true
	hose.charged = true
	hose.flow_fraction = 1.0
	hose.water_head = 9999.0
	hose.pattern = HoseLine.Pattern.STRAIGHT
	hose.points = [Vector3i(40, 38, 1), Vector3i(44, 38, 1), Vector3i(46, 38, 1)] as Array[Vector3i]
	hose.aim = at + Vector2(8.0, 0.0)
	hose.impact = hose.aim
	sim.water.hoses.append(hose)
	world.camera.zoom = Vector2(2.4, 2.4)
	world.camera.position = world.projections[world.ViewMode.ISO].to_screen(at + Vector2(1.0, 1.5))
	var saved: Array = []
	var shots := [[0, "1_east"], [300, "2_turned_0.3s"], [1500, "3_walking_1.5s"], [6000, "4_settled"]]
	await _frames(4)
	var t0 := 0
	for s: Array in shots:
		if int(s[0]) > 0 and t0 == 0:
			hose.aim = at + Vector2(0.0, 8.0)
			hose.impact = hose.aim
			t0 = Time.get_ticks_msec()
		while t0 > 0 and Time.get_ticks_msec() - t0 < int(s[0]):
			for l in world.iso_view.layers:
				l._spray_cache.clear()
			await process_frame
		for l in world.iso_view.layers:
			l._spray_cache.clear()
		await _frames(2)
		saved.append([root.get_texture().get_image(), "turn_spray_%s.png" % str(s[1])])
		await _frames(3)
	sim.water.hoses.erase(hose)
	for ff in crew.members():
		ff.aboard = true
	# ② 들것: 3조를 구급대로 보고 동쪽으로 밀다 남쪽으로 꺾는다
	var c3: Crew = sim.units.crews[sim.units.crews.size() - 1]
	var sq: Squad = sim.units.squads[c3.squad_id]
	sq.type = "구급대"
	var vic: Victim = sim.rescue.victims[0]
	vic.state = Victim.State.RESCUED
	vic.discovered = true
	vic.level = 1
	vic.carried_by = c3.id
	var pt := EmsSystem.Patient.new()
	pt.victim_id = vic.id
	pt.crew_id = c3.id
	pt.stage = EmsSystem.Stage.CARRYING
	sim.ems.patients.append(pt)
	var p := Vector2(40.5, 40.5)
	for ff in c3.members():
		ff.aboard = false
		ff.level = 1
		ff.pos = p
		ff.prev_pos = p
		ff.path.clear()
	world.camera.position = world.projections[world.ViewMode.ISO].to_screen(Vector2(43.0, 42.5))
	var path: Array[Vector2] = []
	for i in 40:
		path.append(Vector2(0.06, 0.0))
	for i in 50:
		path.append(Vector2(0.0, 0.06))
	var n := 0
	for step: Vector2 in path:
		c3.leader.prev_pos = c3.leader.pos
		c3.leader.pos += step
		c3.leader.walked_cells += step.length()
		vic.pos = c3.leader.pos
		await process_frame
		n += 1
		if n in [38, 44, 48, 52, 60, 85]:
			saved.append([root.get_texture().get_image(), "turn_cot_%02d.png" % n])
	c3.leader.prev_pos = c3.leader.pos
	await _frames(20)
	saved.append([root.get_texture().get_image(), "turn_cot_stopped.png"])
	for it: Array in saved:
		(it[0] as Image).save_png(out + str(it[1]))
	quit()
