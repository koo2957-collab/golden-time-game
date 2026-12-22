extends SceneTree
## 운전원 호스 작업이 튀는 곳 찾기 (점검용, 2026-12-22 사용자: 운전원이 호스를 깔 때 모습이 어색하고 움직임이 튄다)
## 소화전 점령·급수 연결 작업을 처음부터 끝까지 0.05초씩 넘기며 운전원 자리·동작·방향·호스 뭉치를 적고, 한 걸음에 크게 바뀌는 곳을 알린다
##   godot --path . -s res://tests/_probe_driver_jumps.gd -- [hydrant|supply]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var kind := args[0] if not args.is_empty() else "hydrant"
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
	sim.clock.paused = true
	var tanker: Vehicle = null
	var pump: Vehicle = null
	for v in sim.units.vehicles:
		if v.type == "물탱크차" and not v.away and tanker == null:
			tanker = v
		elif v.is_pump() and not v.away and pump == null:
			pump = v
	tanker.hydrant = -1
	tanker.supply_to = -1
	tanker.work = {}
	var layer = world.iso_view.layers[0]
	if kind == "supply":
		sim.water._start_work(tanker, "supply", pump.id, tanker.pos.distance_to(pump.pos) * sim.building.cell_size_m, sim.clock.tick)
	else:
		var hy := 0
		var best := INF
		for i in sim.building.hydrants.size():
			var dd := tanker.pos.distance_to(Vector2(sim.building.hydrants[i]))
			if dd < best:
				best = dd
				hy = i
		sim.water._start_work(tanker, "hydrant", hy, sim.water._hydrant_distance(tanker, hy) * sim.building.cell_size_m, sim.clock.tick)
	var total := float(tanker.work.total)
	print("작업 %s 총 %.1f초 사람 %d" % [kind, total, int(tanker.work.people)])
	var last := {}
	var t := 0.0
	var jumps := 0
	while t <= total + 0.001:
		tanker.work.remain = total - t
		var dl: Dictionary = layer._driver_layout(tanker)
		for who: String in ["driver", "helper", "other"]:
			if not dl.has(who):
				if last.has(who):
					print("%6.2f초 %s 사라짐 (마지막 %s %s)" % [t, who, last[who].anim, last[who].pos])
					last.erase(who)
				continue
			var p: Dictionary = dl[who]
			if last.has(who):
				var q: Dictionary = last[who]
				var dist: float = (p.pos as Vector2).distance_to(q.pos)
				if dist > 0.35 or p.anim != q.anim or absi(int(p.k) - int(q.k)) % 8 > 1:
					print("%6.2f초 %s %s→%s 자리 %.2f칸 방향 %d→%d" % [t, who, q.anim, p.anim, dist, int(q.k), int(p.k)])
					if dist > 0.35:
						jumps += 1
			else:
				print("%6.2f초 %s 나타남 %s %s" % [t, who, p.anim, p.pos])
			last[who] = p
		t += 0.05
	print("튐(한 걸음 0.35칸 넘게): ", jumps)
	quit()
