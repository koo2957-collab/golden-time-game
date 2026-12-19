extends SceneTree
## 구조대 내려놓기 캡처 (점검용, 테스트 목록에 넣지 않음): godot --path . -s res://tests/_shot_putdown.gd -- 저장폴더
## 2026-12-19: 업은 채 밖에서 '여기 내려놓기' → 내려놓는 중 · 끝난 직후 · 다른 곳으로 걸어갈 때의 자세


func _initialize() -> void:
	_run.call_deferred()


func _snap(out: String, name: String) -> void:
	for i in 6:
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
	var crew: Crew = null
	for c in sim.units.crews:
		if crew == null and sim.units.crew_name(c).begins_with("구조"):
			crew = c
	var at := Vector2(46.5, 33.5)
	for k in crew.members().size():
		var ff: Firefighter = crew.members()[k]
		ff.aboard = false
		ff.level = 1
		ff.path.clear()
		ff.pos = at + Vector2(-1.0, 0.0) * k
		ff.prev_pos = ff.pos
	var v: Victim = sim.rescue.victims[0]
	v.level = 1
	v.pos = crew.leader.pos
	v.discovered = true
	var t := RescueSystem.CarryTask.new()
	t.crew_id = crew.id
	t.target_id = v.id
	t.carrying = true
	v.carried_by = crew.id
	sim.rescue.carries.append(t)
	sim.rescue.order_put_down(crew.id, Vector3i(50, 33, 1), sim.clock.tick, true)
	world.camera.zoom = Vector2(2.2, 2.2)
	world.camera.position = world.projections[world.ViewMode.ISO].to_screen(Vector2(49.0, 33.5))
	var shots := {"lowering": false, "after": false}
	for i in 2000:
		sim.step_ticks(1)
		await process_frame
		var ct := sim.rescue.carry_of(crew.id)
		if ct != null and ct.lower_until >= 0 and not shots.lowering:
			sim.step_ticks(10)
			await _snap(out, "putdown_1_lowering")
			sim.step_ticks(roundi(3.0 / SimClock.TICK_DT))
			await _snap(out, "putdown_1b_lowering_3s")
			shots.lowering = true
		if ct == null and shots.lowering and not shots.after:
			await _snap(out, "putdown_2_after")
			shots.after = true
			print("내려놓기 끝 tick ", sim.clock.tick, " 조장 자세 crouched=", crew.leader.crouched, " 움직임=", crew.leader.is_moving())
			break
	sim.step_ticks(30)
	for i in 10:
		sim.step_ticks(1)
		await process_frame
	await _snap(out, "putdown_3_observe")
	print("3초 뒤 관찰=", sim.ems.observing(crew.id, true), " 조장 움직임=", crew.leader.is_moving())
	sim.issue(MoveCommand.new([crew.id] as Array[int], Vector3i(42, 33, 1)))
	for i in 12:
		sim.step_ticks(2)
		await process_frame
	await _snap(out, "putdown_4_walk")
	quit()
