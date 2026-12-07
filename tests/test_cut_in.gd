extends TestSuite
## 긴급탈출 컷인 (2026-12-07 사용자 결정): 먹물 + 말한 사람 그림 + 빨간 "긴급탈출" + 화면 흔들림(끌 수 있음)

const TUTORIAL := "res://data/scenarios/tutorial_basics.json"


func test_config_paths() -> void:
	var cfg: Dictionary = SpriteArt.config().get("emergency_cut_in", {})
	assert_true(not cfg.is_empty(), "art.json emergency_cut_in")
	for k in ["commander_portrait", "ink"]:
		assert_true(ResourceLoader.exists(str(cfg.get(k, ""))), "%s 그림 %s" % [k, cfg.get(k, "")])
	assert_true(str(cfg.get("_source", "")) != "", "출처")


func test_evacuate_and_mayday_show_cut_in() -> void:
	var sim := SimWorld.from_scenario(TUTORIAL)
	var cut := EmergencyCutIn.new()
	cut._ready()
	cut.setup(sim)
	var n := sim.events.entries.size()
	# 지휘관 긴급탈출 지시 → 현장지휘관 그림
	sim.events.add(sim.clock.tick, "evacuation_ordered", {})
	cut.watch()
	assert_eq(cut.shown, ["evacuation_ordered"] as Array[String], "지시 → 컷인")
	assert_true(cut.visible, "보임")
	assert_eq(cut._portrait.texture.resource_path, str(SpriteArt.config().emergency_cut_in.commander_portrait), "현장지휘관 그림")
	assert_eq(cut._title.text, "긴급탈출", "빨간 글자")
	assert_eq(cut.mouse_filter, Control.MOUSE_FILTER_IGNORE, "마우스는 통과 (지시를 막지 않음)")
	# 대원 선언 → 그 출동대 종류 그림 + 누가·어디서
	var crew: Crew = sim.units.crews[0]
	var squad := sim.units.squad_of_crew(crew.id)
	sim.events.add(sim.clock.tick, "mayday", {"crew": sim.units.crew_name(crew), "crew_id": crew.id, "who": "홍길동", "where": "2층 거실", "silent": true})
	cut.watch()
	assert_eq(cut.shown.size(), 2, "대원 선언 → 컷인")
	var portraits: Dictionary = SpriteArt.config().portraits
	assert_eq(cut._portrait.texture.resource_path, str(portraits.get(squad.type, portraits.default)), "출동대 종류 그림 (%s)" % squad.type)
	assert_true(cut.subtitle.contains("홍길동") and cut.subtitle.contains("2층 거실") and cut.subtitle.contains("무전 응답 없음"), "누가·어디서 (%s)" % cut.subtitle)
	# 다른 사건은 컷인 없음
	sim.events.add(sim.clock.tick, "door_opened", {})
	cut.watch()
	assert_eq(cut.shown.size(), 2, "다른 사건은 그대로")
	sim.events.entries.resize(n)
	cut.free()


func test_shake_setting() -> void:
	var keep := DisplaySettings.screen_shake
	var cam := RtsCamera.new()
	DisplaySettings.screen_shake = false
	cam.shake(10.0, 0.5)
	cam._process(0.1)
	assert_eq(cam.offset, Vector2.ZERO, "흔들림을 끄면 안 흔든다")
	DisplaySettings.screen_shake = true
	cam.shake(10.0, 0.5)
	cam._process(0.1)
	assert_true(cam.offset != Vector2.ZERO, "켜면 흔든다")
	cam._process(1.0)
	assert_eq(cam.offset, Vector2.ZERO, "시간이 지나면 제자리")
	DisplaySettings.screen_shake = keep
	cam.free()
	assert_true(bool(DisplaySettings.DEFAULTS.screen_shake), "기본은 켬")
	var ui := DisplayUi.new()
	ui._ready()
	assert_true(ui.collect().has("screen_shake"), "화면·소리 설정에 화면 흔들림")
	ui.free()
