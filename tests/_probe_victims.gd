extends SceneTree
## 요구조자 발견 점검 (점검용, 테스트 목록에 넣지 않음, 2026-11-30): godot --headless --path . -s res://tests/_probe_victims.gd -- [시나리오]
## 시나리오를 열고 시간이 지나며 요구조자가 언제·어떻게(육안·열화상·창가·소리) 발견되는지, 그때 대원·지휘관이 어디 있었는지 출력

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var path := "res://data/scenarios/%s.json" % (args[0] if not args.is_empty() else "tutorial_basics")
	var sim := SimWorld.from_scenario(path)
	print("요구조자 %d명" % sim.rescue.victims.size())
	for v in sim.rescue.victims:
		var room := sim.fire.compartment_at(v.level, floori(v.pos.x), floori(v.pos.y))
		print("  - %s %d층 %s (%.1f, %.1f) 상태 %s 처음부터 발견=%s" % [v.label(), v.level, room.display_name() if room else "?", v.pos.x, v.pos.y, Victim.STATE_NAMES[v.state], v.discovered])
	var seen := 0
	# 화점진압 지시 (튜토리얼 흐름처럼): 불난 칸으로 1·2조
	sim.command.entry_order_required = false
	sim.tactical.set_level("입문")
	for o in sim.fire.openings:
		if o.kind == Opening.Kind.DOOR:
			o.locked = false
	sim.doors.sync_blocking()
	var c3: Vector3i = sim.fire.grid.cell_of(sim.fire.grid.burning[0]) if not sim.fire.grid.burning.is_empty() else Vector3i(13, 15, 1)
	var issued := false
	for i in 6000:
		if not issued and sim.units.crews.size() > 0 and not sim.units.crews[0].leader.aboard:
			issued = true
			sim.issue(TacticalCommand.make("attack", [sim.units.crews[0].id] as Array[int], c3))
			print("%.1f초 진압 지시 → %s" % [sim.clock.tick * SimClock.TICK_DT, c3])
			if sim.units.crews.size() > 1:
				var v0: Victim = sim.rescue.victims[0]
				# 튜토리얼 안내: 구조1 1조 — 제보된 층 인명검색 (방이 아니라 층 칸을 찍는다: 복도 칸)
				sim.issue(TacticalCommand.make("search", [sim.units.crews[1].id] as Array[int], Vector3i(25, 17, v0.level)))
				print("   구조 지시 → 인명검색 1층")
		sim.step_ticks(1)
		var found := sim.events.of_type("victim_found")
		while seen < found.size():
			var e: Dictionary = found[seen]
			seen += 1
			var who := []
			var vv: Victim = sim.rescue.victims[0]
			for c in sim.units.crews:
				if not c.leader.aboard:
					var near := 999.0
					for ff in c.members():
						near = minf(near, ff.pos.distance_to(vv.pos) * sim.building.cell_size_m)
					var rm := sim.fire.compartment_at(c.leader.level, floori(c.leader.pos.x), floori(c.leader.pos.y))
					who.append("%s(%.1f,%.1f %s, 가장 가까운 대원 %.1fm)" % [c.id, c.leader.pos.x, c.leader.pos.y, rm.display_name() if rm else "밖", near])
			var cmd := sim.command.commander
			print("%5.1f초 발견: %s · %s · %s · %s | 지휘관 %s | 대원 %s" % [sim.clock.tick * SimClock.TICK_DT, e.who, e.how, e.room, e.state,
				"(%.1f,%.1f)" % [cmd.pos.x, cmd.pos.y] if cmd else "-", ", ".join(who)])
	print("끝: %.0f초" % (sim.clock.tick * SimClock.TICK_DT))
	quit()
