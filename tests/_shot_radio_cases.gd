extends SceneTree
## 무전한 분대 보여 주기 — 어려운 경우 점검 (점검용, 2026-12-22 사용자: 무전할 때 대원 자리가 정확히 맞지 않고 깜빡임이 없다)
##   ① 차에 탄 조(도착 전) ② 밖을 보고 있는데 2층 안에서 무전한 조 ③ 1층 안에서 무전한 조. 장면이 뜬 뒤 1.5초에 분대 화면 자리와 목표 자리를 견준다
##   godot --path . -s res://tests/_shot_radio_cases.gd -- 저장폴더


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var gm = root.get_node_or_null("GameManager")
	gm.scenario_path = "res://data/scenarios/sop214_1_day_living.json"
	gm.skip_menu = true
	root.add_child(load("res://scenes/main/main.tscn").instantiate())
	for i in 10:
		await process_frame
	var world = root.get_node("Main/World")
	world.confine_mouse(false)
	world.hud.command_ui.close_all()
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
	for i in 600:
		if sim.units.crews.any(func(cc: Crew) -> bool: return not cc.leader.aboard):
			break
		sim.step_ticks(5)
	sim.cards.queue.clear()
	var card = world.hud.card_ui
	var b := sim.building
	for case_name: String in ["aboard", "floor2", "floor1"]:
		var crew: Crew = null
		for cc in sim.units.crews:
			if (case_name == "aboard") == cc.leader.aboard:
				crew = cc
				break
		if crew == null:
			print(case_name, ": 맞는 조 없음")
			continue
		if case_name != "aboard":
			var lv := 2 if case_name == "floor2" else 1
			var spot := Vector2i(-1, -1)
			for y in range(b.height - 1, -1, -1):
				for x in b.width:
					if spot.x < 0 and b.is_walkable(lv, x, y) and not b.cell(lv, x, y) in BuildingData.OUTDOOR:
						spot = Vector2i(x, y)
			for k in crew.members().size():
				var ff: Firefighter = crew.members()[k]
				ff.level = lv
				ff.prev_level = lv
				ff.pos = Vector2(spot) + Vector2(0.5 + k * 0.6, 0.5)
				ff.prev_pos = ff.pos
				ff.path.clear()
		# 실제 게임처럼 조를 골라 오른쪽 명령 칸을 띄운 채
		var ids: Array[int] = [crew.id]
		world.selection._set_selection(ids)
		# 밖을 보고 있다가
		world.set_view_level(1, true)
		for i in 20:
			await process_frame
		sim.cards._raise_trigger("mission_done", {"type": "mission_done", "crew": sim.units.crew_name(crew), "crew_id": crew.id, "done": "점검", "air": "90%", "next": "다음"}, sim.clock.tick)
		for i in 150:
			await process_frame
		var p: Vector2 = world._crew_screen_point(crew.id)
		var vv = load("res://scripts/ui/building/floor_layer.gd").vehicle_of_crew(sim, crew)
		if vv:
			print("   차 ", vv.display_name(sim.units.squads[vv.squad_id].name), " away ", vv.away, " pos ", vv.pos, " 조장 pos ", crew.leader.pos, " 탄 ", crew.leader.aboard)
		print("%s: 조 %d 층 %d 밖 %s · 분대 %s 목표 %s 차 %.0fpx · 배율 %.2f" % [case_name, crew.id, world.view_level, world.exterior_view, p, card.focus_spot(),
			p.distance_to(card.focus_spot()) if p.is_finite() else -1.0, world.camera.zoom.x])
		root.get_texture().get_image().save_png(args[0] + "/case_%s.png" % case_name)
		card.choose(0)
		for i in 40:
			await process_frame
		sim.cards.queue.clear()
	quit()
