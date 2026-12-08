extends SceneTree
## 먹물 장면(무전·조장의 판단) 글자 견본 (점검용, 테스트 목록에 넣지 않음, 2026-12-08):
## godot --path . -s res://tests/_shot_card_text.gd -- 저장폴더
## 긴 글 카드 2장(무전 ENTRY-01·판단 DOOR-BACKDRAFT-01)을 바로 띄워 찍는다.

var world
var sim: SimWorld


func _initialize() -> void:
	_run.call_deferred()


func _snap(out: String, name: String) -> void:
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + name + ".png")
	print("저장 ", out + name + ".png")


func _spec(id: String) -> Dictionary:
	for s: Dictionary in sim.cards.specs if "specs" in sim.cards else []:
		if str(s.get("id", "")) == id:
			return s
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/cards/cards.json"))
	for s: Dictionary in d.cards:
		if str(s.get("id", "")) == id:
			return s
	return {}


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = (args[0] if not args.is_empty() else OS.get_user_data_dir()) + "/"
	var gm = root.get_node_or_null("GameManager")
	gm.scenario_path = "res://data/scenarios/tutorial_basics.json"
	gm.skip_menu = true
	root.add_child(load("res://scenes/main/main.tscn").instantiate())
	for i in 10:
		await process_frame
	world = root.get_node("Main/World")
	world.confine_mouse(false)
	world.camera.edge_scroll = false
	world.hud.command_ui.close_all()
	sim = world.sim
	world.hud.command_ui.dispatch.skip()
	for i in 600:
		if not world.camera.locked:
			break
		await process_frame
	world.hud.command_ui.close_all()
	sim.cards.queue.clear()
	var crew: Crew = sim.units.crews[0]
	var ctx := {"crew_id": crew.id, "crew": sim.units.crew_name(crew), "door_name": "현관문", "air": "공기 85%",
		"hose": "호스 충수 완료", "risk": "연기 짙음, 바닥 열기"}
	for pair: Array in [["ENTRY-01", "card_radio"], ["DOOR-BACKDRAFT-01", "card_judgment"]]:
		sim.cards.queue.clear()
		sim.cards._raise(_spec(str(pair[0])), ctx, sim.clock.tick)
		await _snap(out, str(pair[1]) + "_a")
		# 다 나온 뒤
		await create_timer(5.0).timeout
		await _snap(out, str(pair[1]) + "_b")
	quit()
