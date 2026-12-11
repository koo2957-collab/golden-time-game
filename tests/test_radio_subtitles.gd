extends TestSuite
## 무전 자막 줄 (2026-11-27 사용자 결정): 무전은 위쪽 알림 칩이 아니라 아래 자막 줄 한 곳에 — 말한 쪽 배지·이름,
## 대원이 말하면 머리 위 무전 칩(송신하는 동안만, 핵심어), 대원 안전 무전이면 긴급 띠


func _sim() -> SimWorld:
	var sim := SimWorld.from_scenario(DEV_SCENARIO_PATH)
	sim.command.resources.clear_schedule()
	return sim


func test_speaker_color_and_signals() -> void:
	var sim := _sim()
	var sub := RadioSubtitles.new()
	sub.setup(sim)
	var c: Crew = sim.units.crews[0]
	var name := sim.units.crew_name(c)
	var sp := sub.speaker_of(name)
	assert_eq([sp.color, sp.crew], [sim.units.squads[c.squad_id].color, c], "조 이름 → 분대 색·그 조")
	var sq: String = sim.units.squads[c.squad_id].name
	assert_eq(sub.speaker_of(sq + " 펌프차").color, sim.units.squads[c.squad_id].color, "출동대 이름으로 시작하면 그 출동대 색 (차량 운전원)")
	assert_eq(sub.speaker_of(CommandSystem.COMMANDER).label, "지휘", "현장지휘관 배지")
	var chips: Array = []
	var urgents: Array = []
	sub.chip.connect(func(id: int, t: String, _c: Color, safety: bool) -> void:
		if id >= 0:
			chips.append([t, safety]))
	sub.urgent.connect(func(who: String, body: String, _c: Color, _lab: String, _p: Vector2, _l: int) -> void: urgents.append([who, body]))
	sim.command.radio.send(Radio.Priority.TACTICS, name, CommandSystem.COMMANDER, "진입 준비 완료.", sim.clock.tick)
	sim.command.radio.send(Radio.Priority.SAFETY, name, CommandSystem.COMMANDER, "공기 경보, 탈출합니다.", sim.clock.tick)
	for i in 600:
		sim.step_ticks(1)
		sub.refresh()
		if chips.size() >= 2:
			break
	assert_eq(chips, [["공기 경보", true], ["진입 준비 완료", false]], "대원이 무전을 시작할 때마다 머리 위 무전 칩 — 본문 첫 구절, 안전 무전은 빨간 칩 (대원 안전이 먼저 송신)")
	assert_eq(urgents, [[name, "공기 경보, 탈출합니다."]], "대원 안전 무전만 긴급 띠")
	assert_true(sub.lines_text().contains("공기 경보") and sub.lines_text().contains("진입 준비") and sub.lines_text().contains(name), "자막 줄에 말한 쪽 이름과 본문")
	sub.free()


## 무전 칩 (2026-12-10 사용자 결정): 송신하는 동안만 떠 있고 끝나면 내린다. 보고 종류가 있으면 그 핵심어 (data/ui/radio_chips.json)
func test_chip_only_while_transmitting() -> void:
	var sim := _sim()
	var sub := RadioSubtitles.new()
	sub.setup(sim)
	var c: Crew = sim.units.crews[0]
	var name := sim.units.crew_name(c)
	var chip_log: Array = []
	var rings: Array = []
	sub.chip.connect(func(id: int, t: String, _c: Color, _s: bool) -> void: chip_log.append([id, t]))
	sub.bark.connect(func(_p: Vector2, _l: int, _c: Color, t: String, _s: float, r: bool) -> void: rings.append([t, r]))
	var m := sim.command.radio.send(Radio.Priority.VICTIM, name, CommandSystem.COMMANDER, "거실에서 요구조자 1명 발견. 의식 없음.", sim.clock.tick)
	m.data = {"type": "victim_found"}
	var partial := false
	var during := false
	for i in 800:
		sim.step_ticks(1)
		sub.refresh()
		if sub._live_body != null and sub._live_body.visible_characters > 0:
			partial = true
		if sim.command.radio.current != null and chip_log.size() == 1:
			during = true
		if sim.command.radio.current == null and not sim.command.radio.history.is_empty():
			sub.refresh()
			break
	assert_true(partial, "송신 중에는 아래 자막 본문이 일부만 보인다")
	assert_true(during, "송신하는 동안 칩이 떠 있다")
	assert_eq(chip_log, [[c.id, "요구조자 발견"], [-1, ""]], "보고 종류의 핵심어로 띄우고, 송신이 끝나면 내린다")
	assert_eq(rings, [["", true]], "자리 고리는 시작할 때 한 번 (글 없이)")
	sub.free()


func test_keyword_rules() -> void:
	var m := Radio.Message.new()
	m.body = "현관 문이 잠겨 있습니다. 파괴 개방 허가 요청."
	assert_eq(RadioSubtitles.keyword(m), "파괴 허가 요청", "본문에 든 말로")
	m.body = "주방 쪽 천장에서 검은 연기가 내려옵니다"
	assert_eq(RadioSubtitles.keyword(m), "주방 쪽 천장…", "표에 없으면 첫 구절을 8자로 자른다")
	m.data = {"type": "air_alarm"}
	assert_eq(RadioSubtitles.keyword(m), "공기 경보", "보고 종류가 먼저")
	var all: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RadioSubtitles.CHIPS_PATH))
	for k: String in all.by_type:
		var t := str(all.by_type[k])
		assert_true(t.length() >= 2 and t.length() <= 8, "핵심어 2~8자: %s → %s" % [k, t])
	for k: String in CommandSystem.REPORT_PRIORITY:
		assert_true((all.by_type as Dictionary).has(k), "무전 보고 종류마다 핵심어가 있다: %s" % k)
