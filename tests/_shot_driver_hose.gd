extends SceneTree
## 운전원 급수 호스 동작 캡처 (점검용, 테스트 목록에 넣지 않음): godot --path . -s res://tests/_shot_driver_hose.gd -- 저장폴더
## 2026-12-10: 차 결합 → 호스 뭉치 굴림 → 호스 따라 걷기 → 소화전 모래 빼기·결합·엶 → 호스 따라 복귀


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
	# 물탱크차 하나로 소화전 점령을 처음부터 (이미 연결돼 있으면 끊고)
	var tanker: Vehicle = null
	for v in sim.units.vehicles:
		if v.type == "물탱크차" and not v.away:
			tanker = v
			break
	tanker.hydrant = -1
	tanker.work = {}
	var hy := 0
	var best := INF
	for i in sim.building.hydrants.size():
		var dd := tanker.pos.distance_to(Vector2(sim.building.hydrants[i]))
		if dd < best:
			best = dd
			hy = i
	sim.water._start_work(tanker, "hydrant", hy, sim.water._hydrant_distance(tanker, hy) * sim.building.cell_size_m, sim.clock.tick)
	print("작업: ", tanker.work)
	var spot := (tanker.pos + Vector2(sim.building.hydrants[hy])) * 0.5
	world._jump_to_spot(spot, sim.building.levels()[0])
	world.camera.zoom = Vector2(1.3, 1.3)
	world.camera.position = world.projections[world.ViewMode.ISO].to_screen(spot)
	var total := float(tanker.work.total)
	var layer = null
	for n in world.find_children("*", "FloorLayer", true, false):
		layer = n
		break
	var dl: Dictionary = layer._driver_layout(tanker)
	var roll: Vector2 = dl.roll
	var steps: Array = layer._driver_plan("hydrant", int(tanker.work.helper) >= 0, total, int(tanker.work.lengths), 1.0).driver
	print("굴림 ", roll, " 단계 ", layer._driver_plan("hydrant", int(tanker.work.helper) >= 0, total, int(tanker.work.lengths), best * sim.building.cell_size_m).driver)
	var shots := {"1_couple": roll.x * 0.5, "2_roll_a": roll.x + (roll.y - roll.x) * 0.3, "3_roll_b": roll.x + (roll.y - roll.x) * 0.75,
		"4_walk": roll.y + 2.5, "5_flush": total * 0.8, "6_open": total * 0.99}
	for name: String in shots:
		tanker.work.remain = total - float(shots[name])
		await _snap(out, "driver_" + name)
	# 복귀
	tanker.work.remain = 0.0
	sim.step_ticks(2)
	print("복귀: ", tanker.work)
	if not tanker.work.is_empty():
		tanker.work.remain = float(tanker.work.total) * 0.5
		await _snap(out, "driver_7_return")
	# 급수 물결 (2026-12-22): 소화전에 붙은 차 탱크를 비워 물이 흐르게
	tanker.work.remain = 0.0
	sim.step_ticks(30)
	tanker.tank_l = tanker.tank_capacity * 0.3
	sim.step_ticks(2)
	print("급수 ", tanker.hydrant, " ", tanker.hydrant_in_lpm)
	var hp := Vector2(sim.building.hydrants[tanker.hydrant]) + Vector2(0.5, 0.5)
	world.camera.position = world.iso_view.layers[0].proj.to_screen(hp.lerp(tanker.pos, 0.5), 0.0) if world.iso_view.layers.size() > 0 else world.camera.position
	world.camera.zoom = Vector2(1.4, 1.4)
	await _snap(out, "driver_8_flow")
	quit()
