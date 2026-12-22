extends SceneTree
## 진입구 노란 문틀 사진 (점검용, 2026-12-22 사용자 결정): 밖의 분대를 고르면 진입구마다 입체 문틀 외곽선(칠하지 않음)
##   godot --path . -s res://tests/_shot_entry_frame.gd -- 저장폴더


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
	sim.clock.paused = true
	var crew: Crew = null
	for cc in sim.units.crews:
		if not cc.leader.aboard:
			crew = cc
			break
	var ids: Array[int] = [crew.id]
	world.selection._set_selection(ids)
	world.set_view_level(1, true)
	var e: EntryPoints.Entry = sim.entries.list[0]
	for en: EntryPoints.Entry in sim.entries.list:
		if en.level == 1 and en.door.x + en.door.y > e.door.x + e.door.y:
			e = en
	world.camera.zoom = Vector2(1.6, 1.6)
	world.camera.position = world.projections[world.ViewMode.ISO].to_screen(Vector2(e.door) + Vector2(0.5, 0.5), 1.0)
	for i in 30:
		await process_frame
	root.get_texture().get_image().save_png(args[0] + "/entry_frames.png")
	quit()
