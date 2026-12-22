extends SceneTree
## 도착 2단계 배율 점검 (점검용, 2026-12-22 사용자 결정): 원경 → 현장 넓게(0.5) → 선착대가 내리면 기본 배율(0.75)
##   godot --path . -s res://tests/_shot_arrival_zoom.gd -- 저장폴더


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
	var sim: SimWorld = world.sim
	var d = world.hud.command_ui.dispatch
	print("출동 중 배율 %.3f" % world.camera.zoom.x)
	d.answer_rest()
	d.skip()
	var shot := 0
	var t0 := Time.get_ticks_msec()
	var last := ""
	for i in 3600:
		await process_frame
		sim.cards.queue.clear()
		var first := sim.command.resources.first_pump()
		var state := "%.2f · 선착 %s · 단계 %d" % [world.camera.zoom.x, "도착 전" if first.away else ("이동" if first.is_moving() else "섬"), world._arrival_settle]
		if state != last:
			print("%5.1f초 배율 %s" % [(Time.get_ticks_msec() - t0) / 1000.0, state])
			last = state
		if (i == 240 or i == 1500) and shot < 2:
			root.get_texture().get_image().save_png(args[0] + "/arrival_%d.png" % shot)
			shot += 1
		if world._arrival_settle == 2 and not world._arrival_tween.is_running():
			root.get_texture().get_image().save_png(args[0] + "/arrival_settled.png")
			break
	quit()
