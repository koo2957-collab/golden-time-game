extends SceneTree
## 내부 화면에서 어느 그림 노드가 프레임 시간을 먹는지 (점검용, 2026-12-22): 멈춘 상태에서 노드를 하나씩 숨기고 프레임 시간을 잰다.
##   godot --path . -s res://tests/_probe_nodes.gd -- 시나리오 분 층


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var gm = root.get_node_or_null("GameManager")
	gm.scenario_path = args[0]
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
	for i in int(float(args[1]) * 600.0 / 20.0):
		sim.step_ticks(20)
		sim.cards.queue.clear()
	world.set_view_level(int(args[2]), false)
	sim.clock.paused = true
	for i in 30:
		await process_frame
	var base := await _measure()
	print("전부 보임: %.1fms" % base)
	# 숨겨 볼 노드: 화면 아래 노드들 (보이는 것, 깊이 4까지)
	var cands: Array[CanvasItem] = []
	_collect(world, 0, cands)
	var rows: Array = []
	for n in cands:
		n.visible = false
		await process_frame
		await process_frame
		var t := await _measure(40)
		n.visible = true
		rows.append([base - t, "%s (%s) %s" % [n.name, n.get_class(), (n.get_script() as Script).resource_path.get_file() if n.get_script() else ""], n.get_child_count()])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for r: Array in rows.slice(0, 15):
		print("  숨기면 %.1fms 빨라짐 · %s · 자식 %d" % r)
	quit()


func _collect(n: Node, depth: int, out: Array[CanvasItem]) -> void:
	for c in n.get_children():
		if c is CanvasItem and (c as CanvasItem).is_visible_in_tree():
			out.append(c)
			if depth < 3:
				_collect(c, depth + 1, out)


func _measure(frames := 90) -> float:
	var last := Time.get_ticks_usec()
	var sum := 0.0
	for i in frames:
		await process_frame
		var now := Time.get_ticks_usec()
		sum += (now - last) / 1000.0
		last = now
	return sum / frames
