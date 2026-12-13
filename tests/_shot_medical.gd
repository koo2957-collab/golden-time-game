extends SceneTree
## 임시의료소·의료소장 캡처 (점검용, 테스트 목록에 넣지 않음): godot --path . -s res://tests/_shot_medical.gd -- 저장폴더
## 2026-12-13: 선착 구급대 도착 → 의료소장 카드, 지정 뒤 의료소 설치·구역 메뉴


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
	# 다른 카드는 치우고 의료소장 카드가 나올 때까지
	var card = null
	for i in 2500:
		for c in sim.cards.queue.duplicate():
			if c.id == "EMS-CHIEF-01":
				card = c
			else:
				sim.cards.queue.erase(c)
		if card != null:
			break
		sim.step_ticks(5)
	print("의료소장 카드: ", card != null, " tick ", sim.clock.tick)
	var amb: Vehicle = null
	for v: Vehicle in sim.units.vehicles:
		if v.type == "구급차" and not v.away:
			amb = v
	for i in 30:
		await process_frame
	await _snap(out, "medical_1_card")
	# 지정하고, 구급차 곁 바깥에 안전구역·임시의료소
	if card:
		for i in card.options.size():
			if str(card.options[i].effect) == "medical_chief":
				sim.issue(CommandOrder.make("card_answer", [], i, Vector3i.ZERO, {"uid": card.uid}))
	sim.step_ticks(2)
	var b := sim.building
	var near := Vector2i(amb.pos.floor()) if amb else Vector2i(b.width / 2, b.height - 8)
	for dy in range(-12, 13):
		var r := Rect2i(near + Vector2i(-3, dy - 3), Vector2i(6, 6))
		if sim.zones.safe_reject_reason(r) == "":
			sim.zones.apply_safe(r, sim.clock.tick)
			sim.zones.apply_casualty(r.get_center(), sim.clock.tick)
			break
	for i in 2000:
		if sim.zones.triage.x >= 0:
			break
		sim.step_ticks(5)
	print("의료소 운영: ", sim.zones.triage, " ", sim.zones.post_name())
	sim.cards.queue.clear()
	var zb = world.hud.tutorial_target("zone")
	if zb:
		zb.emit_signal("pressed")
	for i in 20:
		await process_frame
	await _snap(out, "medical_2_post")
	for e in sim.events.entries:
		if str(e.type) in ["ems_on_scene", "ems_ready", "medical_chief_set", "triage_post_order", "triage_post_set", "medical_status"]:
			print(e)
	quit()
