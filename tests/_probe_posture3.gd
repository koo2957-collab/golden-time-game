extends SceneTree
## 진압대 3번 자세 점검 (점검용, 테스트 목록에 넣지 않음, 2026-12-07 사용자: 진압대원 3번이 화재현장에서 서서 다니는 것 같다)
## godot --path . -s res://tests/_probe_posture3.gd -- [시나리오 경로] [현장 초=240]
## _probe_motion.gd 와 같은 방법으로 진압대에 화재진압을 맡기고, 건물 안에 있는 동안 화면에 그려진 동작을 대원별로 센다

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var path := str(args[0]) if args.size() > 0 else "res://data/scenarios/sop214_1_day_living.json"
	var seconds := float(args[1]) if args.size() > 1 else 240.0
	var gm = root.get_node_or_null("GameManager")
	gm.scenario_path = path
	gm.skip_menu = true
	root.add_child(load("res://scenes/main/main.tscn").instantiate())
	for i in 10:
		await process_frame
	var world = root.get_node("Main/World")
	world.confine_mouse(false)
	world.hud.command_ui.close_all()
	world.hud.card_ui.pauses = Callable()
	var sim: SimWorld = world.sim
	var d = world.hud.command_ui.dispatch
	d.answer_rest()
	d.skip()
	for i in 900:
		if not d.active and not world.camera.locked:
			break
		await process_frame
	sim.decision_pause = false
	world.set_speed(4.0)
	if sim.units.crews[0].leader.aboard and not sim.command.resources.arriving_now():
		sim.issue(CommandOrder.make("arrive", [], 0, Vector3i.ZERO, {"gap_s": 1.0}))
	for i in 6000:
		if i > 30 and not sim.command.resources.arriving_now() and not sim.units.crews[0].leader.aboard:
			break
		_answer(sim)
		await process_frame
	sim.command.strategy = CommandSystem.Strategy.OFFENSIVE
	world.set_speed(2.0)
	var att: Crew = null
	for c in sim.units.crews:
		if sim.units.squads[c.squad_id].type == "진압대":
			att = c
			break
	var fire_level := 1
	world.mission_ui.issue_floor_mission("attack", [att.id] as Array[int], fire_level)
	var art := SpriteArt.get_set(str(SpriteArt.config().get("crew", "")))
	# 대원 id → {동작: 프레임 수}, 서 있는 동작이면 그때 상황도 남긴다
	var tally := {}
	var why := {}
	var t_end := sim.clock.tick + roundi(seconds / SimClock.TICK_DT)
	while sim.clock.tick < t_end and not sim.ended():
		_answer(sim)
		await process_frame
		for ff in att.members():
			if ff.aboard:
				continue
			var cell := Vector2i(ff.pos.floor())
			if sim.building.cell(ff.level, cell.x, cell.y) in BuildingData.OUTDOOR:
				continue
			var layer = null
			for l in world.iso_view.layers:
				if l.level == ff.level:
					layer = l
			if layer == null:
				continue
			var anim := str((layer._unit_pose(ff, att, art) as Array)[0])
			var tl: Dictionary = tally.get(ff.id, {})
			tl[anim] = int(tl.get(anim, 0)) + 1
			tally[ff.id] = tl
			var low := anim.begins_with("crouch") or anim.begins_with("spray_l") or anim.begins_with("search") or anim in ["radio_low", "drag", "door_feel", "door_open", "scba_swap", "gas_off"]
			if not low:
				var h := sim.water.hose_of_crew(att.id)
				var hs := "-" if h == null else ("방수" if h.flowing else ("충수" if h.charged else "연장"))
				var key := "%s · 호스 %s · 자세값 %s · 조장 %s" % [anim, hs, "낮춤" if ff.crouched else "섬", "낮춤" if att.leader.crouched else "섬"]
				var w: Dictionary = why.get(ff.id, {})
				w[key] = int(w.get(key, 0)) + 1
				why[ff.id] = w
	print("=== 건물 안에서 그려진 동작 (프레임 수) — ", path)
	var n := 0
	for ff in att.members():
		n += 1
		print("%d번 %s(%s): %s" % [n, ff.name, ff.role, tally.get(ff.id, {})])
		var w: Dictionary = why.get(ff.id, {})
		for k: String in w:
			print("     서 있음: %s — %d" % [k, w[k]])
	quit()


## 질문 카드는 '최선' 답으로 (점검이 멈추지 않게 — _probe_motion.gd 와 같다)
func _answer(sim: SimWorld) -> void:
	for card in sim.cards.queue.duplicate():
		var pick := 0
		for k in card.options.size():
			if str(card.options[k].get("grade", "")) == "최선":
				pick = k
		sim.cards.answer(card.uid, pick, sim.clock.tick)
