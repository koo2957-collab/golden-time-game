extends SceneTree
## 구급 이송 캡처 (점검용, 테스트 목록에 넣지 않음): godot --path . -s res://tests/_shot_ems.gd -- 저장폴더
## 2026-12-10: 구급차에서 빈 주 들것을 내려 밀고 와 옮겨 눕히고, 싣고 길로 떠난다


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
	# 구급대가 올 때까지
	var amb: Vehicle = null
	for i in 4000:
		for v: Vehicle in sim.units.vehicles:
			if v.type == "구급차" and not v.away and not v.moving:
				amb = v
		if amb != null and not sim.units.squads[amb.squad_id].crews[0].leader.aboard:
			break
		sim.step_ticks(5)
	sim.cards.queue.clear()
	var c: Crew = sim.units.squads[amb.squad_id].crews[0]
	# 구조된 환자 하나를 구급차 곁 바깥에 (처치 끝난 것으로)
	var spot := amb.rear_point(10.0)
	sim.rescue.add_victims([{"name": "환자", "age": 40, "level": 1, "cell": [floori(spot.x), floori(spot.y)]}], sim.rng)
	var v: Victim = sim.rescue.victims[-1]
	v.discovered = true
	v.state_at_rescue = Victim.State.CONSCIOUS
	v.state = Victim.State.RESCUED
	sim.step_ticks(1)
	var p := sim.ems.patient_of(v.id)
	p.stage = EmsSystem.Stage.TREATED
	p.crew_id = -1
	p.tag = EmsSystem.Triage.EMERGENT
	world._jump_to_spot(amb.pos.lerp(v.pos, 0.5), 1)
	world.camera.zoom *= 1.6
	var shots := {"to_amb": false, "unload": false, "push": false, "transfer": false, "carry": false, "load": false, "away": false}
	for i in 6000:
		sim.step_ticks(1)
		await process_frame
		var key := ""
		if p.stage == EmsSystem.Stage.FETCHING:
			key = p.cot_phase
			if key == EmsSystem.COT_UNLOAD and p.phase_left > p.phase_total * 0.4:
				key = ""
		elif p.stage == EmsSystem.Stage.CARRYING:
			key = "load" if p.cot_phase == EmsSystem.COT_LOAD else "carry"
		elif p.stage == EmsSystem.Stage.AWAY and amb.moving:
			key = "away"
		if key != "" and shots.has(key) and not shots[key]:
			for j in 6:
				sim.step_ticks(1)
				await process_frame
			shots[key] = true
			await _snap(out, "ems_" + key)
		if p.stage == EmsSystem.Stage.AWAY and amb.away:
			break
	print(shots)
	quit()
