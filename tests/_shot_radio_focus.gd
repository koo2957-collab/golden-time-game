extends SceneTree
## 무전한 분대 보여 주기 사진 (점검용, 2026-12-22 사용자 결정 ②): 무전 장면이 뜨면 분대가 먹물 오른쪽 빈 곳에 확대돼 오고,
## 고르면 원래 화면으로 돌아오는지 — godot --path . -s res://tests/_shot_radio_focus.gd -- 저장폴더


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
	sim.cards.queue.clear()
	for i in 20:
		await process_frame
	var before: Vector2 = world.camera.position
	var zb: Vector2 = world.camera.zoom
	# 분대가 묻는 카드 하나를 띄운다 (임무 완료 카드)
	for i in 600:
		if sim.units.crews.any(func(cc: Crew) -> bool: return not cc.leader.aboard):
			break
		sim.step_ticks(5)
		sim.cards.queue.clear()
	for i in 20:
		await process_frame
	before = world.camera.position
	zb = world.camera.zoom
	var crew := sim.units.crews[0]
	for cc in sim.units.crews:
		if not cc.leader.aboard:
			crew = cc
			break
	print("조 ", crew.id, " 차에 탐 ", crew.leader.aboard, " 보기 ", world.view_mode)
	sim.cards._raise_trigger("mission_done", {"type": "mission_done", "crew": sim.units.crew_name(crew), "crew_id": crew.id, "done": "점검", "air": "90%", "next": "다음"}, sim.clock.tick)
	for i in 8:
		await process_frame
	root.get_texture().get_image().save_png(args[0] + "/radio_start.png")
	for i in 110:
		await process_frame
	print("비켜 서기 ", world.hud.card_ui.dock_amount())
	var card = world.hud.card_ui
	print("장면 열림 ", card.scene_open(), " 카드 조 ", card.current().crew_id if card.current() else -1, " 배율 ", zb, " → ", world.camera.zoom)
	var p: Vector2 = world._crew_screen_point(card._focus_crew) if card._focus_crew >= 0 else Vector2.INF
	var FL: Script = load("res://scripts/ui/building/floor_layer.gd")
	var l0 = world.iso_view.layers[0]
	print("radio_crew ", FL.radio_crew, " 바탕 skip ", l0.skip_live, " ghost ", l0.ghost, " 배지 보임 ", l0._badge_layer.is_visible_in_tree(), " 층 ", l0.level, " live 보임 ", world.iso_view.current_live.visible)
	print("분대 화면 자리 ", p, " 목표 ", card.focus_spot())
	root.get_texture().get_image().save_png(args[0] + "/radio_open.png")
	var img := root.get_texture().get_image()
	var k: float = img.get_width() / world.get_viewport_rect().size.x
	if p.is_finite():
		var c := Vector2i(p * k)
		var crop := img.get_region(Rect2i(c - Vector2i(160, 200), Vector2i(320, 320)))
		crop.resize(640, 640)
		crop.save_png(args[0] + "/radio_crop.png")
	card.choose(0)
	for i in 60:
		await process_frame
	print("닫힘 뒤 위치 차 ", world.camera.position.distance_to(before), " 배율 ", world.camera.zoom)
	root.get_texture().get_image().save_png(args[0] + "/radio_closed.png")
	quit()
