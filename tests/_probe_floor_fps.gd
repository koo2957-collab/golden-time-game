extends SceneTree
## 내부 화면 층별 프레임 시간 점검 (점검용, 테스트 목록에 넣지 않음, 2026-12-22 사용자: "내부 2층을 고르면 뚝뚝 끊겨 보인다").
##   godot --path . -s res://tests/_probe_floor_fps.gd -- [시나리오 경로]
## 단독주택에서 도착 뒤 내부 1층·2층·외부를 각각 몇 초씩 보며, 프레임마다 걸린 시간을 시뮬레이션 틱이 든 프레임/안 든 프레임으로 나누고
## 그리기 호출 수·처리 시간을 적는다. 시계를 멈춘 채로도 한 번 잰다 (틱 계산을 빼고 화면만).


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var gm = root.get_node_or_null("GameManager")
	gm.scenario_path = args[0] if not args.is_empty() else "res://data/scenarios/sop214_1_day_living.json"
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
	for i in 4000:
		if not sim.command.resources.arriving_now():
			break
		sim.step_ticks(5)
	sim.cards.queue.clear()
	# 불·연기가 자란 뒤 (분) — 사용자가 본 장면에 가깝게
	var grow := float(args[1]) if args.size() > 1 else 0.0
	for i in int(grow * 600.0 / 20.0):
		sim.step_ticks(20)
		sim.cards.queue.clear()
	print("현장 시간 ", sim.clock.tick / 10, "초")
	# 두 개 층 보기 + 대원 몇 명을 2층에 (4번째 인자 = 층 수)
	if args.size() > 3:
		world.set_interior_span(int(args[3]))
		var moved := 0
		for ff in sim.units.firefighters:
			if moved < 3 and not ff.aboard:
				var spot := Vector2i(-1, -1)
				for y in sim.building.height:
					for x in sim.building.width:
						if spot.x < 0 and sim.building.is_walkable(2, x, y) and not sim.building.cell(2, x, y) in BuildingData.OUTDOOR:
							spot = Vector2i(x, y)
				ff.level = 2
				ff.pos = Vector2(spot) + Vector2(0.5 + moved, 0.5)
				ff.prev_pos = ff.pos
				ff.path.clear()
				moved += 1
	# 틱 하나 계산 시간 (화면 없이 sim 만)
	var tk: Array[float] = []
	for i in 30:
		var a := Time.get_ticks_usec()
		sim.step_ticks(1)
		tk.append((Time.get_ticks_usec() - a) / 1000.0)
	print("시뮬레이션 틱 하나: ", _s(tk))
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var FL: Script = load("res://scripts/ui/building/floor_layer.gd")
	FL.prof_on = true
	# 사진 (3번째 인자 = 저장 폴더)
	if args.size() > 2:
		for lv: int in [1, 2]:
			world.set_view_level(lv, false)
			for i in 40:
				await process_frame
			root.get_texture().get_image().save_png(args[2] + "/floor%d.png" % lv)
	for view: Array in [[1, false, "내부 1층", false], [2, false, "내부 2층", false], [1, true, "외부", false], [1, false, "내부 1층 멈춤", true], [2, false, "내부 2층 멈춤", true]]:
		world.set_view_level(int(view[0]), bool(view[1]))
		sim.clock.paused = bool(view[3])
		for i in 30:
			await process_frame
		FL.prof.clear()
		var tick_f: Array[float] = []
		var idle_f: Array[float] = []
		var calls := 0.0
		var objs := 0.0
		var proc := 0.0
		var rcpu := 0.0
		var rgpu := 0.0
		var last := Time.get_ticks_usec()
		var t0 := sim.clock.tick
		for i in 180:
			var before := sim.clock.tick
			await process_frame
			var now := Time.get_ticks_usec()
			var ms := (now - last) / 1000.0
			last = now
			(tick_f if sim.clock.tick != before else idle_f).append(ms)
			calls += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
			objs += Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
			proc += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
			rcpu += RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu()
			rgpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		var parts: Array = []
		var counts := PackedStringArray()
		for k: String in FL.prof:
			if k.begins_with("회:"):
				counts.append("%s %d" % [k.substr(2), FL.prof[k]])
				continue
			parts.append([int(FL.prof[k]) / 180.0 / 1000.0, k])
		parts.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
		var top := PackedStringArray()
		var tot := 0.0
		for p: Array in parts:
			tot += float(p[0])
		for p: Array in parts.slice(0, 12):
			top.append("%s %.1f" % [p[1], p[0]])
		print("   층 그림 스크립트 합 %.1fms: %s" % [tot, ", ".join(top)])
		print("   다시 그린 횟수 (180프레임): ", ", ".join(counts))
		print("%s: 틱 든 프레임 %s · 틱 없는 프레임 %s · 그리기 호출 %d · 물체 %d · 처리 %.1fms · 렌더 CPU %.1fms GPU %.1fms · 틱 %d개" % [view[2], _s(tick_f), _s(idle_f),
			calls / 180.0, objs / 180.0, proc / 180.0, rcpu / 180.0, rgpu / 180.0, sim.clock.tick - t0])
	quit()


func _s(a: Array[float]) -> String:
	if a.is_empty():
		return "없음"
	a.sort()
	var sum := 0.0
	for t in a:
		sum += t
	return "%d번 평균 %.1f · 최대 %.1fms" % [a.size(), sum / a.size(), a[a.size() - 1]]
