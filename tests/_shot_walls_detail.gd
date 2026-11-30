extends SceneTree
## 실내 벽 끝 확대 견본 (점검용, 테스트 목록에 넣지 않음, 2026-11-30): godot --path . -s res://tests/_shot_walls_detail.gd -- 저장폴더 [이름]
## 튜토리얼 주택 1층에서 ① 계단실 둘레 ② 앞 바깥벽과 만나는 실내 벽 끝을 크게 찍는다

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = (args[0] if not args.is_empty() else OS.get_user_data_dir()) + "/"
	var tag: String = args[1] if args.size() > 1 else "detail"
	var gm = root.get_node_or_null("GameManager")
	gm.scenario_path = "res://data/scenarios/%s.json" % (args[2] if args.size() > 2 else "tutorial_basics")
	gm.skip_menu = true
	root.add_child(load("res://scenes/main/main.tscn").instantiate())
	for i in 10:
		await process_frame
	var world = root.get_node("Main/World")
	world.confine_mouse(false)
	world.camera.edge_scroll = false
	var sim: SimWorld = world.sim
	sim.decision_pause = false
	world.hud.card_ui.pauses = Callable()
	world.hud.command_ui.dispatch.skip()
	for i in 600:
		if not world.camera.locked:
			break
		await process_frame
	world.hud.command_ui.close_all()
	world.hud.visible = false
	var lv: int = sim.building.levels()[0]
	world._set_interior(true)
	world.set_view_level(lv)
	sim.clock.paused = true
	var b := sim.building
	var stack = world.iso_view.stack
	# 계단 칸 가운데
	var stairs := Vector2.ZERO
	var ns := 0
	# 앞 바깥벽(남·동이 바깥)과 맞닿은 실내 벽(HALF) 칸
	var junction := Vector2(-1, -1)
	for y in b.height:
		for x in b.width:
			if b.cell(lv, x, y) == BuildingData.Cell.STAIRS:
				stairs += Vector2(x, y)
				ns += 1
			if junction.x < 0 and stack.wall_kind(lv, x, y, false) == FloorStack.Wall.HALF and b.cell(lv, x, y) == BuildingData.Cell.WALL:
				for d: Vector2i in [Vector2i(0, 1), Vector2i(1, 0)]:
					if b.in_bounds(x + d.x, y + d.y) and stack.wall_kind(lv, x + d.x, y + d.y, false) in [FloorStack.Wall.GLASS, FloorStack.Wall.OPEN]:
						junction = Vector2(x, y)
	if ns > 0:
		stairs /= ns
	print("stairs=", stairs, " junction=", junction)
	var spots: Array = [[stairs, "stairs"], [junction, "front"], [Vector2(b.width * 0.35, b.height * 0.45), "rooms"]]
	for state: String in ["closed", "open"]:
		if state == "open":
			# 그림 점검용: 이 층 문을 모두 연 모습 (시뮬레이션 진행 없음)
			for o: Opening in sim.fire.openings:
				if o.kind == Opening.Kind.DOOR and o.level == lv:
					o.locked = false
					o.is_open = true
		for spot: Array in spots:
			world.camera.zoom = Vector2(2.2, 2.2)
			world.camera.position = world.projection().to_screen(spot[0] + Vector2(0.5, 0.5), 1.2)
			for i in 12:
				await process_frame
			root.get_texture().get_image().save_png(out + "%s_%s_%s.png" % [tag, spot[1], state])
	quit()
