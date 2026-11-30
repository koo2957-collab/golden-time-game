extends SceneTree
## 후착대 도착 표시·중계 송수 캡처 (점검용, 테스트 목록에 넣지 않음): godot --path . -s res://tests/_shot_relay.gd -- 저장폴더
## 2026-11-30: 팀 초상 줄의 도착 깜빡임·대기 시간, 후착 펌프차 → 선착 펌프차 중계 호스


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
	# 다음 후착대를 바로 부른다
	var res := sim.command.resources
	# 대기1단계를 거치는 후착대로 부른다 (2착 표시를 지워 대기 시간이 보이게)
	var key := "pump2"
	res.clear_schedule()
	res.schedule(key, sim.clock.tick)
	var squad: Squad = null
	for i in 3000:
		squad = sim.units.squad_by_key(key)
		if squad and res.on_scene(squad.id) and world.hud.team_strip.crews().any(func(c: int) -> bool: return sim.units.get_crew(c).squad_id == squad.id):
			break
		sim.step_ticks(2)
		if i % 20 == 0:
			await process_frame
	sim.cards.queue.clear()
	world.hud.card_ui.visible = false
	await _snap(out, "arrival_flash")
	sim.step_ticks(roundi(45.0 / SimClock.TICK_DT))
	sim.cards.queue.clear()
	await _snap(out, "arrival_wait")
	# 중계 송수가 이어질 때까지
	var v: Vehicle = null
	for x in sim.units.vehicles_of_squad(squad.id):
		if x.is_pump():
			v = x
	for i in 4000:
		if v == null or v.supply_to >= 0:
			break
		sim.step_ticks(2)
		sim.cards.queue.clear()
		if i % 20 == 0:
			await process_frame
	print("중계: ", v.supply_to if v else -2, " 소화전 ", v.hydrant if v else -2)
	if v:
		var first := res.first_pump()
		world._jump_to_spot((v.pos + first.pos) * 0.5, sim.building.levels()[0])
	world.hud.card_ui.visible = false
	for i in 30:
		await process_frame
	await _snap(out, "relay_hose")
	print("알림 열: ", world.hud.notice_feed.position, " ", world.hud.notice_feed.size, " 긴급: ", world.hud._urgent.position, " ", world.hud._urgent.size, " 보임 ", world.hud._urgent.visible)
	quit()
