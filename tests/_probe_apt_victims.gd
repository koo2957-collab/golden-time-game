extends SceneTree
## 아파트 봇 진단 (점검용, 2026-12-01): sop213_4 최선 봇을 돌리며 요구조자 숨음·발견·검색 경로와의 거리

func _initialize() -> void:
	var T = load("res://tests/test_apt_bots.gd").new()
	var sim := SimWorld.from_scenario("res://data/scenarios/sop213_4_15f_night_mid.json", true)
	sim.tactical.set_level("입문")
	var fire_lv := sim.fire_floor_reported()
	sim.issue(CommandOrder.make("strategy", [], CommandSystem.Strategy.OFFENSIVE))
	T._zones(sim)
	for v in sim.rescue.victims:
		var room := sim.fire.compartment_at(v.level, floori(v.pos.x), floori(v.pos.y))
		var route := sim.rescue._search_route(room, v.pos)
		var dmin := INF
		for c in route:
			dmin = minf(dmin, (Vector2(c) + Vector2(0.5, 0.5)).distance_to(v.pos))
		print("%s %d층 %s 숨음=%s(%s) 상태=%s 검색 지점까지 최소 %.1fm" % [v.label(), v.level, room.display_name(), v.hidden, v.hide_place, Victim.STATE_NAMES[v.state], dmin * sim.building.cell_size_m])
	var next := 0
	while sim.clock.tick < 6000:
		if sim.clock.tick >= next:
			next = sim.clock.tick + 200
			T._orders(sim, fire_lv)
		sim.step_ticks(10)
		for c in sim.cards.queue.duplicate():
			sim.issue(CommandOrder.make("card_answer", [], T._best(c), Vector3i.ZERO, {"uid": c.uid}))
	for e in sim.events.of_type("victim_found"):
		print("발견 %.0f초 %s %s %s" % [e.tick * SimClock.TICK_DT, e.who, e.how, e.room])
	for e in sim.events.of_type("victim_heard"):
		print("소리 %.0f초 %s %s" % [e.tick * SimClock.TICK_DT, e.crew, e.room])
	for e in sim.events.of_type("search_done"):
		print("검색 완료 %.0f초 %s %s" % [e.tick * SimClock.TICK_DT, e.get("crew", ""), e.get("room", "")])
	for v in sim.rescue.victims:
		print("끝: %s %s 발견=%s" % [v.label(), Victim.STATE_NAMES[v.state], v.discovered])
	quit()
