extends SceneTree
## 분대원이 겹쳐 보이는지 (점검용, 2026-12-22 사용자: 4명이 내리면 3명으로 보이고 나누기를 하면 4명이 나온다)
## 도착 뒤 조마다 조원 실제 자리·그리는 자리 사이 가장 가까운 거리를 적는다 (내릴 때, 걸어갈 때)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var gm = root.get_node_or_null("GameManager")
	gm.scenario_path = "res://data/scenarios/sop214_1_day_living.json"
	gm.skip_menu = true
	root.add_child(load("res://scenes/main/main.tscn").instantiate())
	for i in 10:
		await process_frame
	var world = root.get_node("Main/World")
	world.confine_mouse(false)
	var sim: SimWorld = world.sim
	var d = world.hud.command_ui.dispatch
	d.answer_rest()
	d.skip()
	var layer = world.iso_view.layers[0]
	var moved := false
	for f in 7200:
		await process_frame
		sim.cards.queue.clear()
		if f % 60 != 0:
			continue
		for c in sim.units.crews:
			var ms: Array = c.members().filter(func(ff: Firefighter) -> bool: return not ff.aboard)
			if ms.size() < 2:
				continue
			var near_sim := INF
			var near_draw := INF
			var pair := ""
			for a in ms.size():
				for b in range(a + 1, ms.size()):
					near_sim = minf(near_sim, (ms[a] as Firefighter).pos.distance_to((ms[b] as Firefighter).pos))
					var da: float = layer._shown_pos(ms[a], 0.0).distance_to(layer._shown_pos(ms[b], 0.0))
					if da < near_draw:
						near_draw = da
						pair = "%d-%d" % [a, b]
			if near_draw < 0.6:
				print("%5.1f초 %s 조원 %d명 내림 · 가장 가까운 두 명 %s: 실제 %.2f칸, 그린 자리 %.2f칸 · 걷는 중 %s" % [f / 60.0, sim.units.crew_name(c), ms.size(), pair, near_sim, near_draw, c.leader.is_moving()])
				for ff2: Firefighter in ms:
					print("     판단 %d hold=%s heading=%s crew=%d squad=%d" % [ff2.id, sim.units._holds_for_gap(ff2), sim.units._heading(ff2), ff2.crew_id, sim.units.get_crew(ff2.crew_id).squad_id])
				var art = SpriteArt.crew_set(sim.units.squads[c.squad_id].type)
				for ff: Firefighter in ms:
					var pose: Array = layer._unit_pose(ff, c, art)
					print("     %s 순서 %d pos %s 그림 %s 자세 %s 팀장 %s 걷기 %s 길 %d 임무 %s" % [ff.id, c.list.find(ff), ff.pos, layer._shown_pos(ff, 0.0), pose[0], ff == c.leader, ff.is_moving(), ff.path.size(), sim.tactical.task_of(c.id) if sim.tactical.has_method("task_of") else "?"])
		# 도착 뒤 한 조를 멀리 걸어가게
		if not moved and f > 900:
			for c in sim.units.crews:
				if c.members().size() >= 4 and not c.leader.aboard:
					sim.issue(CommandOrder.make("move", [c.id] as Array[int], 0, Vector3i(int(c.leader.pos.x) - 12, int(c.leader.pos.y), 1)))
					print("이동 지시: ", sim.units.crew_name(c))
					moved = true
					break
	quit()
