extends TestSuite
## 말처럼 (2026-12-08 사용자 결정): 무전·상황실 지령은 말투로, 먹물 장면 글은 말하듯 한 문장씩, 조장의 속말은 작은따옴표


func test_radio_marks_become_speech() -> void:
	assert_eq(RadioSpeech.spoken("열기로 후퇴 — 진압1 1조"), "열기로 후퇴. 진압1 1조", "줄표는 문장 끊기")
	assert_eq(RadioSpeech.spoken("공기호흡기 경보 (잔량 부족)."), "공기호흡기 경보, 잔량 부족.", "덧붙임 괄호는 쉼표로")
	assert_eq(RadioSpeech.spoken("350℃ 이상 — 즉시 대피 (1층 거실)."), "350℃ 이상. 즉시 대피, 1층 거실.", "줄표와 괄호")
	assert_eq(RadioSpeech.spoken("백드래프트 징후 (문틈 검은 연기·휘파람 소리)."), "백드래프트 징후, 문틈 검은 연기, 휘파람 소리.", "가운뎃점은 쉼표로")
	assert_eq(RadioSpeech.spoken("요구조자 상태 악화 — 할머니: 의식 저하."), "요구조자 상태 악화. 할머니, 의식 저하.", "이름표 쌍점")


func test_radio_short_style_kept() -> void:
	assert_eq(RadioSpeech.spoken("진입 허가 요청."), "진입 허가 요청.", "짧은 무전체는 그대로")
	assert_eq(RadioSpeech.spoken("14:20 도착. SOP 101-1.2, 2.5m."), "14:20 도착. SOP 101-1.2, 2.5m.", "시각·숫자 점은 그대로")
	assert_eq(RadioSpeech.spoken("위험 요소 위험물(가스 등)."), "위험 요소 위험물(가스 등).", "붙여 쓴 괄호는 그대로")


func test_radio_send_uses_speech() -> void:
	var sim := SimWorld.from_scenario(DEV_SCENARIO_PATH)
	var m := sim.command.radio.send(Radio.Priority.TACTICS, "진압1 1조", CommandSystem.COMMANDER, "열기로 후퇴 — 진압1 1조.", sim.clock.tick)
	assert_eq(m.body, "열기로 후퇴. 진압1 1조.", "무전 본문은 말로 바뀌어 나간다")


func test_reveal_speaks_line_by_line() -> void:
	var text := "문이 닫혀 있다.\n열어도 될까."
	assert_eq(SpeechReveal.chars_at(text, 0.0), 0, "처음엔 안 보인다")
	var first := "문이 닫혀 있다.".length()
	var t_first := SpeechReveal.duration("문이 닫혀 있다.")
	assert_eq(SpeechReveal.chars_at(text, t_first + 0.01), first + 1, "첫 문장 뒤에는 잠깐 쉰다 (다음 문장 첫 글자가 아직)")
	assert_eq(SpeechReveal.chars_at(text, SpeechReveal.duration(text) + 0.1), text.length(), "끝나면 다 보인다")
	var l := Label.new()
	l.text = text
	var r := SpeechReveal.new()
	r.start(l)
	assert_eq(l.visible_characters, 0, "시작하면 0글자")
	r.step(0.2)
	assert_true(l.visible_characters > 0 and not r.done(), "조금 지나면 일부")
	r.finish()
	assert_true(r.done() and l.visible_characters == -1, "누르면 바로 다")
	l.free()


func test_monologue_in_single_quotes() -> void:
	assert_eq(CardUi.monologue_text("문이 닫혀 있다. 그냥 열고 들어가도 될까."), "‘문이 닫혀 있다.\n그냥 열고 들어가도 될까.’", "속말은 작은따옴표, 문장마다 줄")
	assert_eq(CardUi.monologue_text("‘이미 감싼 말.’"), "‘이미 감싼 말.’", "이미 감쌌으면 그대로")


func test_dispatch_lines_are_spoken() -> void:
	for path in DirAccess.get_files_at("res://data/scenarios"):
		if not path.ends_with(".json"):
			continue
		var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/scenarios/" + path))
		for l: Variant in d.get("dispatch", {}).get("lines", []):
			var s := str(l)
			assert_true(not s.contains(": ") and not s.contains(" · ") and not s.contains(" — ") and not s.contains("(") and not s.contains("\""),
				"%s 지령은 서류 양식이 아니라 말 (%s)" % [path, s])
			assert_true(s.ends_with("."), "%s 지령 줄은 문장으로 끝난다 (%s)" % [path, s])
