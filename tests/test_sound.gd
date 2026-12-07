extends TestSuite
## 소리 1단계 (2026-12-07 사용자 결정): data/audio/sounds.json · SoundSynth(파일 없는 임시 소리) · AudioSettings(음량) · SoundDirector(사건·무전·출동 → 소리)

const TUTORIAL := "res://data/scenarios/tutorial_basics.json"


func test_data_valid() -> void:
	var d := AudioSettings.data()
	assert_true(not d.is_empty(), "sounds.json 읽음")
	var buses: Dictionary = d.buses
	assert_true(buses.has("Master"), "전체 음량 갈래")
	for k: String in buses:
		assert_true(str(buses[k].default.get("source", "")) != "", "%s 기본 음량 출처" % k)
	for k: String in d.mix:
		assert_true(str(d.mix[k].get("source", "")) != "", "mix.%s 출처" % k)
	for id: String in d.sounds:
		var s: Dictionary = d.sounds[id]
		assert_true(str(s.get("source", "")) != "", "%s 출처(사용 허락) 적음" % id)
		assert_true(buses.has(str(s.get("bus", ""))), "%s 갈래 %s 있음" % [id, s.get("bus", "")])
		var file := str(s.get("file", ""))
		assert_true((file != "" and ResourceLoader.exists(file)) or str(s.get("gen", "")) in SoundSynth.KINDS, "%s 파일이 있거나 만들 수 있다" % id)
	for t: String in d.events:
		if t != "note":
			assert_true(d.sounds.has(str(d.events[t])), "사건 %s → 있는 소리 %s" % [t, d.events[t]])
	for m: String in d.music:
		if m != "note":
			var f := str(d.music[m].get("file", ""))
			assert_true(f == "" or ResourceLoader.exists(f), "배경음악 %s 파일 %s" % [m, f])


func test_synth_lengths_and_loop() -> void:
	var rate := 22050
	var siren := SoundSynth.make("siren", {"low_hz": 650, "high_hz": 1500, "period_s": 3.0, "cycles": 2}, rate)
	assert_eq(siren.data.size(), 3 * 2 * rate * 2, "사이렌 6초 × 16비트")
	assert_eq(siren.loop_mode, AudioStreamWAV.LOOP_FORWARD, "사이렌은 반복")
	assert_eq(siren.loop_end, 3 * 2 * rate, "반복 끝 = 마지막 표본")
	var beeps := SoundSynth.make("beeps", {"hz": 1000, "on_s": 0.1, "off_s": 0.1, "count": 3}, rate)
	assert_eq(beeps.data.size(), int(0.1 * rate) * 2 * 3 * 2, "삑 3번 = (켬+끔) × 3")
	assert_eq(beeps.loop_mode, AudioStreamWAV.LOOP_DISABLED, "효과음은 한 번")
	# 소리가 실제로 난다 (0이 아닌 표본)
	var loud := 0
	for i in range(0, beeps.data.size(), 2):
		if absi(beeps.data.decode_s16(i)) > 1000:
			loud += 1
	assert_true(loud > 100, "들리는 크기 (%d)" % loud)


func test_volume_settings() -> void:
	assert_eq(AudioSettings.percent_db(100.0), 0.0, "100% = 0dB")
	assert_true(AudioSettings.percent_db(50.0) < -5.0 and AudioSettings.percent_db(50.0) > -7.0, "50% ≈ -6dB")
	assert_eq(AudioSettings.percent_db(0.0), -80.0, "0 = 끔")
	AudioSettings.ensure_buses()
	for k: String in AudioSettings.bus_names():
		assert_true(AudioServer.get_bus_index(k) >= 0, "갈래 %s 만듦" % k)
	var d := AudioSettings.defaults()
	assert_true(int(d.Music) < int(d.Radio), "무전이 음악보다 크게 (기본값)")


func test_director_events_radio_siren() -> void:
	var sim := SimWorld.from_scenario(TUTORIAL)
	var dispatch := DispatchUi.new()
	var sd := SoundDirector.new()
	sd.setup(sim, dispatch)
	# 사건 → 소리, 쉬는 시간 안에는 다시 내지 않는다
	sim.events.add(sim.clock.tick, "air_alarm", {"crew": "진압1 대원1", "crew_id": 0})
	sd._step_events()
	assert_true("air_alarm" in sd.played, "잔압 경보 사건 → 경보음 (%s)" % [sd.played])
	sim.events.add(sim.clock.tick, "air_alarm", {"crew": "진압1 대원1", "crew_id": 0})
	sd._step_events()
	assert_eq(sd.played.count("air_alarm"), 1, "8초 안에는 한 번만")
	sim.events.add(sim.clock.tick, "door_opened", {"opening": 0, "kind": "문", "room": "거실"})
	var n := sd.played.size()
	sd._step_events()
	assert_eq(sd.played.size(), n, "표에 없는 사건은 소리 없음")
	# 가짜 사건을 시뮬레이션이 다시 읽지 않게 지운다 (소리 쪽은 이미 읽었다)
	sim.events.entries.resize(sim.events.entries.size() - 3)
	sd._seen = sim.events.entries.size()
	# 무전 송신 시작·끝
	sim.command.radio.send(Radio.Priority.TACTICS, "진압1", "현장지휘관", "시험 송신", sim.clock.tick)
	for i in 200:
		sim.step_ticks(1)
		sd._step_radio()
		if "radio_end" in sd.played:
			break
	assert_true("radio_start" in sd.played, "송신 시작음")
	assert_true("radio_end" in sd.played, "송신 끝음")
	# 출동 중이면 사이렌
	dispatch.active = true
	sd._step_siren(0.1)
	assert_true(sd.siren_on, "출동 중 사이렌")
	dispatch.active = false
	for i in 60:
		sd._step_siren(0.1)
	assert_true(not sd.siren_on or sim.command.resources.arriving_now(), "도착하면 사이렌을 줄여 끈다")
	sd.free()
	dispatch.free()


## 화면·소리 설정 창: 음량 갈래마다 밀대, 기본값으로 되돌리기
func test_settings_screen_has_volume() -> void:
	var ui := DisplayUi.new()
	ui._ready()
	var vol := ui.collect_audio()
	assert_eq(vol.size(), AudioSettings.bus_names().size(), "갈래마다 밀대 (%s)" % [vol])
	(ui._volumes["Music"] as HSlider).value = 0
	assert_eq(int(ui.collect_audio().Music), 0, "배경음악 끔")
	ui._reset()
	assert_eq(int(ui.collect_audio().Music), int(AudioSettings.defaults().Music), "기본값으로")
	ui.free()
