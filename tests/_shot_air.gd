extends SceneTree
## 공기 경보 막대 캡처 (점검용, 테스트 목록에 넣지 않음): godot --path . -s res://tests/_shot_air.gd -- 저장폴더
## 2026-12-11: 공기 경보(48bar) 막대 · 쓰는 중(▼·파랑) · 채우는 중(▲·주황) · 바닥 직전(빨강 깜빡임) · 멀리서(막대만)


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _snap(out: String, name: String) -> void:
	await _frames(6)
	root.get_texture().get_image().save_png(out + name + ".png")


## 탱크 양을 조금씩 바꾸며 현장 시간을 흘려 ▼·▲ 방향이 잡히게
func _drift(world, sim, v, start: float, per_step: float) -> void:
	v.tank_l = start
	for i in 4:
		v.tank_l = clampf(v.tank_l + per_step, 0.0, v.tank_capacity)
		sim.clock.tick += 12
		await _frames(2)
	world.camera.position = world.projection().to_screen(v.pos, 3.0)
	print(v.short_name, " ", v.tank_l)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = (args[0] if not args.is_empty() else OS.get_user_data_dir()) + "/"
	var gm = root.get_node_or_null("GameManager")
	gm.scenario_path = "res://data/scenarios/sop214_1_day_living.json"
	gm.skip_menu = true
	root.add_child(load("res://scenes/main/main.tscn").instantiate())
	await _frames(10)
	var world = root.get_node("Main/World")
	world.confine_mouse(false)
	world.camera.edge_scroll = false
	var sim = world.sim
	sim.decision_pause = false
	world.hud.card_ui.pauses = Callable()
	var d = world.hud.command_ui.dispatch
	d.answer_rest()
	d.skip()
	for i in 900:
		if not d.active and not world.camera.locked:
			break
		await process_frame
	world.hud.command_ui.close_all()
	world.hud.card_ui.visible = false
	sim.cards.queue.clear()
	sim.clock.paused = true
	var pump = null
	for v in sim.units.vehicles:
		if v.is_pump() and not v.away:
			pump = v
			break
	# 진압1 1조를 1층 거실에 두고 공기를 48bar 로 (경보)
	var c = sim.units.crews[0]
	var lv: int = sim.building.levels()[0]
	for ff in c.members():
		ff.aboard = false
		ff.level = lv
		ff.pos = Vector2(14.5, 15.5) + Vector2(ff.get_instance_id() % 2, 0)
		ff.prev_pos = ff.pos
		ff.air_l = ff.air_capacity * 0.16
		ff.on_air = true
	world.set_view_level(lv, false)
	await _frames(5)
	world.selection._set_selection([c.id] as Array[int], [] as Array[int])
	world.camera.zoom = Vector2(2.2, 2.2)
	world.camera.position = world.projection().to_screen(c.leader.pos, 1.0)
	await _snap(out, "air_alarm")
	print(c.leader.air_bar(), "bar")
	quit()
