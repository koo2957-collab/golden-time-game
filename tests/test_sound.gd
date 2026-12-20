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
		if s.has("files"):
			for f: String in s.files:
				assert_true(ResourceLoader.exists(f), "%s 파일 %s" % [id, f])
		else:
			assert_true((file != "" and ResourceLoader.exists(file)) or str(s.get("gen", "")) in SoundSynth.KINDS, "%s 파일이 있거나 만들 수 있다" % id)
	for t: String in d.events:
		if t != "note":
			var v: Variant = d.events[t]
			var sid := str(v.get("sound", "")) if v is Dictionary else str(v)
			assert_true(d.sounds.has(sid), "사건 %s → 있는 소리 %s" % [t, sid])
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


## 배경음악 (소리 3단계): 곡 파일이 있고 반복 지점이 곡 안에 있으며 출처를 적었다
func test_music_tracks_valid() -> void:
	var d := AudioSettings.data()
	for k in ["menu", "dispatch", "scene", "crisis", "knockdown", "debrief"]:
		var m: Dictionary = d.music.get(k, {})
		var f := str(m.get("file", ""))
		assert_true(f != "" and ResourceLoader.exists(f), "%s 곡 파일 %s" % [k, f])
		assert_true(str(m.get("source", "")).contains("Suno"), "%s 출처(만든 곳·날짜·요금제)" % k)
		var s: AudioStream = load(f)
		var at := float(m.get("loop_at_s", 0.0))
		assert_true(at > 30.0 and at < s.get_length(), "%s 반복 지점 %.1f초 < 곡 길이 %.1f초" % [k, at, s.get_length()])
	for t: String in d.music_triggers.crisis_reports:
		assert_true(CommandSystem.REPORT_PRIORITY.has(t), "위기 곡 사건 %s 은 무전으로 보고되는 사건" % t)


## MusicPlayer: 곡을 겹쳐 넘기고, 반복 지점에서 다른 재생기로 다시 틀고, 무전 때 줄인다
func test_music_player_crossfade_loop_duck() -> void:
	var mp := MusicPlayer.instance()
	mp.request("scene")
	var a := mp.active_index()
	assert_eq(str(mp.voice(a).track), "scene", "현장 곡 시작")
	mp.step(5.0)
	assert_eq(float(mp.voice(a).gain), 1.0, "겹침 시간이 지나면 다 켜짐")
	mp.request("crisis")
	var b := mp.active_index()
	assert_true(b != a, "새 곡은 다른 재생기")
	assert_eq(str(mp.voice(b).track), "crisis", "위기 곡")
	assert_eq(float(mp.voice(a).target), 0.0, "앞 곡은 줄인다")
	mp.step(1.0)
	assert_true(float(mp.voice(a).gain) > 0.0 and float(mp.voice(b).gain) > 0.0, "넘기는 동안 두 곡이 겹친다")
	mp.step(5.0)
	assert_eq(float(mp.voice(a).gain), 0.0, "앞 곡은 꺼짐")
	# 같은 곡을 다시 요청하면 그대로
	mp.request("crisis")
	assert_eq(mp.active_index(), b, "같은 곡은 다시 시작하지 않음")
	# 반복 지점 전에는 그대로, 닿으면 다른 재생기로 같은 곡을 다시
	assert_true(not mp.check_loop(10.0), "반복 지점 전")
	assert_true(mp.check_loop(1000.0), "반복 지점에 닿음")
	assert_true(mp.active_index() != b, "다른 재생기로")
	assert_eq(str(mp.voice(mp.active_index()).track), "crisis", "같은 곡을 처음부터")
	# 무전 때 줄임
	mp.step(5.0)
	var p: AudioStreamPlayer = mp._players[mp.active_index()]
	var loud := p.volume_db
	mp.set_duck(true)
	mp.step(2.0)
	assert_true(p.volume_db < loud - 5.0, "무전 중 줄임 (%.1f → %.1f dB)" % [loud, p.volume_db])
	mp.set_duck(false)
	mp.step(2.0)
	assert_true(absf(p.volume_db - loud) < 0.1, "무전 끝나면 되돌림")
	mp.request("")
	mp.step(5.0)
	assert_eq(float(mp.voice(0).gain) + float(mp.voice(1).gain), 0.0, "빈 곡 = 끔")


## SoundDirector: 준비판=시작 곡, 출동=출동 곡, 현장 시계가 돌면 현장 곡, 들은 초진 보고=초진 곡, 들은 위기 보고=위기 곡(유지 시간 뒤 돌아감)
func test_director_music_states() -> void:
	var sim := SimWorld.from_scenario(TUTORIAL)
	var dispatch := DispatchUi.new()
	var sd := SoundDirector.new()
	sd.setup(sim, dispatch)
	assert_eq(sd.music_want(0.0), "menu", "준비판 동안은 시작 화면 곡")
	dispatch.active = true
	assert_eq(sd.music_want(0.0), "dispatch", "출동 중")
	dispatch.active = false
	for i in 400:
		sim.step_ticks(1)
		if not sim.command.resources.arriving_now():
			break
	assert_eq(sd.music_want(0.0), "scene", "현장 시계가 돌면 현장 곡")
	dispatch.active = true
	assert_eq(sd.music_want(0.0), "scene", "도착한 뒤에는 출동 곡으로 돌아가지 않는다")
	dispatch.active = false
	# 보고를 들어야(송신이 끝나야) 바뀐다
	var m := sim.command.radio.send(Radio.Priority.KEY_FACTOR, "진압1", "현장지휘관", "초진.", sim.clock.tick)
	m.data = {"type": "knockdown_reported"}
	sd._step_music(0.0)
	assert_eq(sd.music_state, "scene", "송신 중에는 아직 현장 곡")
	for i in 400:
		sim.step_ticks(1)
		if m.end_tick >= 0:
			break
	sd._step_music(0.0)
	assert_eq(sd.music_state, "knockdown", "초진 보고를 들으면 초진 곡")
	var c := sim.command.radio.send(Radio.Priority.SAFETY, "진압1", "현장지휘관", "붕괴.", sim.clock.tick)
	c.data = {"type": "collapse"}
	for i in 400:
		sim.step_ticks(1)
		if c.end_tick >= 0:
			break
	sd._step_music(100.0)
	assert_eq(sd.music_state, "crisis", "위기 보고를 들으면 위기 곡")
	sd._step_music(100.0 + float(AudioSettings.data().mix.crisis_hold_s.value) + 1.0)
	assert_eq(sd.music_state, "knockdown", "유지 시간이 지나면 앞 곡으로")
	# 놓친 보고는 바꾸지 않는다
	var x := sim.command.radio.send(Radio.Priority.SAFETY, "진압1", "현장지휘관", "붕괴.", sim.clock.tick)
	x.data = {"type": "collapse"}
	x.missed = true
	for i in 400:
		sim.step_ticks(1)
		if x.end_tick >= 0:
			break
	sd._step_music(500.0)
	assert_eq(sd.music_state, "knockdown", "지휘관이 놓친 보고로는 바뀌지 않는다")
	sd.free()
	dispatch.free()


## 무전 목소리 (2026-12-07): 목소리 규칙의 소리가 있고, 무전 갈래에 무전기 효과
func test_voice_data_and_radio_effects() -> void:
	var d := AudioSettings.data()
	var lines: Dictionary = d.voice_lines
	var ids: Array = ["sachil"]
	for k: String in lines.orders:
		ids.append_array(lines.orders[k])
	for k: String in lines.actions:
		ids.append_array(lines.actions[k])
	ids.append_array(lines.emergency_started)
	for id: String in ids:
		assert_true(d.sounds.has(id), "목소리 %s 있음" % id)
		assert_eq(str(d.sounds[id].get("bus", "")), "Radio", "%s 는 무전 갈래" % id)
	for a: String in lines.ack_orders:
		assert_true(CommandOrder.make(a) != null, "지시 %s" % a)
	AudioSettings.ensure_buses()
	var i := AudioServer.get_bus_index("Radio")
	assert_eq(AudioServer.get_bus_effect_count(i), (d.bus_effects.Radio as Array).size(), "무전기 효과 %d개" % AudioServer.get_bus_effect_count(i))
	AudioSettings.ensure_buses()
	assert_eq(AudioServer.get_bus_effect_count(i), (d.bus_effects.Radio as Array).size(), "다시 불러도 겹쳐 걸지 않는다")


## 지휘관 지시 → "사칠", 철수 → "철수"+"사칠", 긴급탈출 → "긴급탈출"+"사륙"+"사칠", 복명복창 무전 → "사칠"
func test_voice_lines_follow_orders() -> void:
	var sim := SimWorld.from_scenario(TUTORIAL)
	var sd := SoundDirector.new()
	sd.setup(sim, null)
	var crew: int = sim.units.crews[0].id
	assert_eq(sd.order_voice(TacticalCommand.make("attack", [crew] as Array[int])), ["sachil"], "밖의 조에 지시 → 사칠")
	assert_eq(sd.order_voice(TacticalCommand.make("withdraw", [crew] as Array[int])), ["cheolsu", "sachil"], "철수 지시 → 철수! 사칠")
	assert_eq(sd.order_voice(CommandOrder.make("evacuate")), ["emergency_exit", "saryuk", "sachil"], "긴급탈출 지시")
	assert_eq(sd.order_voice(CommandOrder.make("par")), [], "인원점검은 목소리 없음")
	assert_eq(sd.order_voice(CommandOrder.make("recall", [0] as Array[int])), ["sachil"], "복귀 지시 → 사칠")
	# 지시를 내리면 차례에 넣고, 때가 되면 무전 시작음 → 목소리 → 끝음
	sim.issue(TacticalCommand.make("withdraw", [crew] as Array[int]))
	sd._step_voice(10.0)
	sd._step_voice(20.0)
	var i := sd.played.find("cheolsu")
	assert_true(i > 0 and sd.played[i - 1] == "radio_start", "철수 앞에 무전 시작음 (%s)" % [sd.played])
	assert_true(sd.played.find("sachil") > i, "철수 다음 사칠")
	assert_true(sd.played.rfind("radio_end") > sd.played.find("sachil"), "끝에 무전 끝음")
	# 바로 이어 지시해도 사칠을 겹쳐 내지 않는다 (쉬는 시간)
	sd.played.clear()
	sim.issue(TacticalCommand.make("attack", [crew] as Array[int]))
	sim.issue(TacticalCommand.make("attack", [crew] as Array[int]))
	sd._step_voice(30.0)
	sd._step_voice(40.0)
	assert_eq(sd.played.count("sachil"), 1, "한꺼번에 내린 지시는 사칠 한 번")
	# 복명복창 무전 → 사칠 (놓친 무전은 빼고)
	sd.played.clear()
	var m := sim.command.radio.send_ack(Radio.Priority.TACTICS, "진압1", "현장지휘관", "내부 진입 명령 수신, 진입하겠음.", sim.clock.tick)
	assert_true(m.ack, "send_ack 무전은 응답 표시")
	for k in 400:
		sim.step_ticks(1)
		sd._step_voice(50.0 + k)
		if m.end_tick >= 0:
			break
	sd._step_voice(500.0)
	assert_eq(sd.played.count("sachil"), 1, "복명복창 무전에 사칠 한 번 (%s)" % [sd.played])
	sd.free()


## 불 소리 (2026-12-07): 코드로 만든 반복 소리, 크기는 화면에 보이는 층의 보이는 불 세기 · 대원 곁은 크게 · 밖은 작게
func test_fire_sound_follows_visible_fire() -> void:
	var rate := 22050
	var w := SoundSynth.make("fire", {"dur_s": 2.0, "fade_s": 0.2}, rate)
	assert_eq(w.loop_mode, AudioStreamWAV.LOOP_FORWARD, "불 소리는 반복")
	assert_eq(w.data.size(), 2 * rate * 2, "2초 × 16비트")
	# 이음매: 끝 표본과 첫 표본이 가깝다 (딸깍 소리 없음)
	var last := w.data.decode_s16(w.data.size() - 2)
	var first := w.data.decode_s16(0)
	assert_true(absi(last - first) < 6000, "반복 이음매 (%d → %d)" % [last, first])
	var sim := SimWorld.from_scenario(TUTORIAL)
	var sd := SoundDirector.new()
	sd.setup(sim, null)
	assert_eq(sd.fire_loudness(), 0.0, "화면 정보가 없으면 소리 없음")
	var lv := 1
	sd.view_fn = func() -> Dictionary: return {"level": lv, "interior": true}
	sim.perception.enabled = false
	for i in 40:
		sim.step_ticks(30)
		if sim.fire.grid.burning.size() > 6:
			break
	assert_true(not sim.fire.grid.burning.is_empty(), "불이 났다")
	lv = sim.fire.grid.cell_of(sim.fire.grid.burning[0]).z
	var inside := sd.fire_loudness()
	assert_true(inside > 0.0, "보이는 불이 있으면 소리 (%.2f)" % inside)
	sd.view_fn = func() -> Dictionary: return {"level": lv, "interior": false}
	assert_true(sd.fire_loudness() < inside, "외부 화면은 작게")
	sd.view_fn = func() -> Dictionary: return {"level": lv + 100, "interior": true}
	assert_eq(sd.fire_loudness(), 0.0, "불 없는 층은 조용")
	# 대원을 불 곁에 세우면 커진다
	sd.view_fn = func() -> Dictionary: return {"level": lv, "interior": true}
	var c3 := sim.fire.grid.cell_of(sim.fire.grid.burning[0])
	for ff in sim.units.crews[0].members():
		ff.aboard = false
		ff.level = lv
		ff.pos = Vector2(c3.x, c3.y) + Vector2(0.5, 1.5)
	if inside < 0.99:
		assert_true(sd.fire_loudness() > inside, "대원 곁의 불은 크게")
	# 정보 안개: 아무도 못 본 불은 소리도 없다
	sim.perception.enabled = true
	for ff in sim.units.crews[0].members():
		ff.aboard = true
	sim.perception.visible_now.fill(0)
	assert_eq(sd.fire_loudness(), 0.0, "보이지 않는 불은 소리 없음")
	sd.free()


## 무전 잡음 (2026-12-07): 목소리 송신 동안(시작음~끝음) 쉬— 잡음을 깔고, 끝나면 끈다
func test_radio_static_under_voice() -> void:
	var w := SoundSynth.make("radio_static", {"dur_s": 1.0, "fade_s": 0.1}, 22050)
	assert_eq(w.loop_mode, AudioStreamWAV.LOOP_FORWARD, "잡음은 반복")
	var sim := SimWorld.from_scenario(TUTORIAL)
	var sd := SoundDirector.new()
	sd.setup(sim, null)
	assert_true(sd.say(["sachil"], 0.0), "사칠 차례에 넣음")
	sd._step_voice(0.01)
	assert_true(sd.static_on, "송신 시작 → 잡음")
	sd._step_voice(30.0)
	assert_true(not sd.static_on, "송신 끝 → 잡음 끔")
	sd.free()


## 도착 무전 목소리 (2026-12-08 사용자 결정): 분류 이름 + 현장 도착, 출동대마다 한 번. 47(사칠)은 복명복창에만
func test_arrival_voice_by_kind() -> void:
	var sim := SimWorld.from_scenario(TUTORIAL)
	var sd := SoundDirector.new()
	sd.setup(sim, null)
	assert_eq(sd.arrival_voice({"type": "squad_staged", "squad_type": "진압대", "vehicles": "펌프차·물탱크차"}), "arr_jinap", "진압대")
	assert_eq(sd.arrival_voice({"type": "squad_staged", "squad_type": "구조대", "vehicles": "구조공작차"}), "arr_gujo", "구조대")
	assert_eq(sd.arrival_voice({"type": "vehicle_arrived", "squad_type": "구급대", "vehicle_type": "구급차"}), "arr_gugeup", "구급대")
	assert_eq(sd.arrival_voice({"type": "command_unit_arrived", "unit": "지휘대"}), "arr_jihwi", "지휘대")
	assert_eq(sd.arrival_voice({"type": "squad_staged", "squad_type": "진압대", "vehicles": "굴절차"}), "arr_gulj", "굴절차는 소속과 상관없이 차 이름")
	assert_eq(sd.arrival_voice({"type": "vehicle_arrived", "squad_type": "특수대", "vehicle_type": "물탱크차"}), "arr_tanker", "물탱크차만 오면 물탱크차")
	assert_eq(sd.arrival_voice({"type": "vehicle_arrived", "squad_type": "특수대", "vehicle_type": "배연차"}), "", "모르는 종류는 목소리 없음")
	assert_eq(sd.arrival_voice({"type": "hose_laid"}), "", "도착이 아니면 없음")
	sd.free()


## 도착 목소리 파일이 다 있다 (2026-12-08)
func test_arrival_voice_files() -> void:
	var d := AudioSettings.data()
	var arr: Dictionary = d.voice_lines.arrival
	var ids: Array = arr.squads.values() + arr.vehicles.values() + [arr.command]
	for id: String in ids:
		assert_true(d.sounds.has(id), "목소리 %s 있음" % id)
		assert_eq(str(d.sounds[id].get("bus", "")), "Radio", "%s 는 무전 갈래" % id)
		assert_true(ResourceLoader.exists(str(d.sounds[id].file)), "%s 파일" % id)


## 도착 무전이 들리면 분류 목소리를 한 번만 (같은 대의 물탱크차 도착 무전은 다시 내지 않는다)
func test_arrival_voice_queued_once() -> void:
	var sim := SimWorld.from_scenario(TUTORIAL)
	var sd := SoundDirector.new()
	sd.setup(sim, null)
	var r := sim.command.radio
	for d: Dictionary in [{"type": "vehicle_arrived", "squad": "진압1", "squad_type": "진압대", "vehicle_type": "펌프차"},
			{"type": "vehicle_arrived", "squad": "진압1", "squad_type": "진압대", "vehicle_type": "물탱크차"}]:
		var m := Radio.Message.new()
		m.data = d
		r.history.append(m)
	sd._listen_arrivals(5.0)
	var ids: Array = sd._say_queue.map(func(q: Dictionary) -> String: return str(q.id))
	assert_eq(ids.count("arr_jinap"), 1, "진압대 현장 도착 한 번: %s" % [ids])
	assert_true(not "arr_tanker" in ids and not "sachil" in ids, "같은 대 물탱크차·사칠은 없음")
	sd.free()


## 도착 목소리 바로 뒤에는 "사칠"을 내지 않는다 (지휘관이 대답하는 것처럼 들림, 2026-12-08 사용자)
func test_no_sachil_right_after_arrival() -> void:
	var sim := SimWorld.from_scenario(TUTORIAL)
	var sd := SoundDirector.new()
	sd.setup(sim, null)
	sd.say(["sachil"], 4.9)
	var m := Radio.Message.new()
	m.data = {"type": "squad_staged", "squad": "진압2", "squad_type": "진압대", "vehicles": "펌프차"}
	sim.command.radio.history.append(m)
	sd._listen_arrivals(5.0)
	var ids: Array = sd._say_queue.map(func(q: Dictionary) -> String: return str(q.id))
	assert_true("arr_jinap" in ids and not "sachil" in ids, "도착 목소리만, 뒤따르던 사칠은 뺌: %s" % [ids])
	assert_true(not sd.say(["sachil"], 6.0), "도착 직후 사칠 없음")
	sd._say_queue.clear()
	assert_true(sd.say(["sachil"], 30.0), "시간이 지나면 다시 사칠")
	sd.free()


## 공기호흡기 경보 호루라기 (2026-12-11 사용자 결정): 건물 안에서 55bar 아래인 대원이 숨 쉴 때마다,
## 고른 조 먼저 두 명까지, 밖으로 나오면(공기호흡기를 쓰지 않으면) 멈춘다
func test_scba_whistle_each_breath() -> void:
	var w := SoundSynth.make("whistle", {"dur_s": 0.6}, 22050)
	assert_eq(w.data.size(), int(0.6 * 22050) * 2, "호루라기 한 번 0.6초")
	assert_eq(w.loop_mode, AudioStreamWAV.LOOP_DISABLED, "숨마다 한 번씩 (반복 재생 아님)")
	var sim := SimWorld.from_scenario(TUTORIAL)
	assert_eq([Firefighter.bar_text(1.0), Firefighter.bar_text(Firefighter.alarm_ratio)], ["300bar", "55bar"], "잔량은 bar — 충전 300bar, 탈출 경보 55bar")
	var sd := SoundDirector.new()
	sd.setup(sim, null)
	sim.clock.paused = false
	var ffs := sim.units.firefighters
	for i in 3:
		ffs[i].aboard = false
		ffs[i].on_air = true
		ffs[i].air_l = ffs[i].air_capacity * (0.15 - 0.03 * i)
	ffs[3].aboard = false
	ffs[3].on_air = true
	ffs[3].air_l = ffs[3].air_capacity * 0.5
	assert_true(not ffs[3].air_alarmed(), "150bar 는 경보 아님")
	var sel_crew := ffs[0].crew_id
	sd.selected_fn = func() -> Array: return [sel_crew]
	var list := sd.whistlers()
	assert_eq(list.size(), 2, "한꺼번에 두 명까지")
	assert_eq(list[0].crew_id, sel_crew, "고른 조 먼저")
	sd._step_whistle(100.0)
	assert_eq(sd.played.count("scba_whistle"), 2, "경보가 시작되면 바로 한 번씩")
	sd._step_whistle(101.0)
	assert_eq(sd.played.count("scba_whistle"), 2, "숨 사이에는 조용")
	sd._step_whistle(100.0 + 3.5 * 1.6)
	assert_eq(sd.played.count("scba_whistle"), 4, "다음 숨에 다시 (3.5초 간격)")
	sim.clock.paused = true
	sd._step_whistle(120.0)
	assert_eq(sd.played.count("scba_whistle"), 4, "현장 시계가 멈추면 쉼")
	sim.clock.paused = false
	for ff in ffs:
		ff.on_air = false
	sd._step_whistle(130.0)
	assert_eq([sd.played.count("scba_whistle"), sd.whistling.size()], [4, 0], "밖으로 나오면 멈춤")
	sd.free()


## 현장 효과음 (2026-12-18 묶음 2): 창 깨짐·문 강제 개방·붕괴·폭발은 늘, 건물 안 사건(문이 타서 뚫림·플래시오버)은 보이는 곳일 때만
func test_scene_event_sounds() -> void:
	var sim := SimWorld.from_scenario(TUTORIAL)
	var sd := SoundDirector.new()
	sd.setup(sim, null)
	var start := sim.events.entries.size()
	sim.events.add(sim.clock.tick, "window_broken", {"room": "거실", "opening": 0})
	sim.events.add(sim.clock.tick, "door_forced", {"opening": 0})
	sim.events.add(sim.clock.tick, "collapse", {})
	sim.events.add(sim.clock.tick, "backdraft", {"room": "거실"})
	sd._step_events()
	for id in ["glass_break", "door_force", "collapse", "blast"]:
		assert_true(id in sd.played, "%s 소리 (%s)" % [id, sd.played])
	assert_eq(sd.shakes, 2, "붕괴·백드래프트는 화면도 흔든다 (묶음 3)")
	# 아무도 못 보는 곳의 플래시오버·문 소손은 소리 없음 (정보 안개)
	sim.perception.enabled = true
	sim.perception.visible_now.fill(0)
	sim.perception.room_visible_now.fill(0)
	var door := -1
	for o in sim.fire.openings:
		# 안쪽 문 (바깥 출입문은 밖에서 보여 소리가 난다)
		if o.kind == Opening.Kind.DOOR and o.room_b != Opening.OUTSIDE:
			door = o.index
			break
	var room := sim.fire.comps[0].display_name()
	sim.events.add(sim.clock.tick, "door_burnt_through", {"opening": door, "level": 1})
	sim.events.add(sim.clock.tick, "flashover", {"room": room})
	sd._step_events()
	assert_true(not "wood_crack" in sd.played and not "flashover_roar" in sd.played, "보이지 않는 곳의 소리는 없음 (%s)" % [sd.played])
	assert_true(not sd.event_seen({"opening": door}), "개구부가 보이지 않음")
	assert_true(sd.event_seen({}), "자리를 모르면 낸다")
	sim.events.entries.resize(start)
	sd._seen = start
	# 파일 소리는 실제로 읽힌다, 반복 현장음은 반복
	assert_true(sd.stream_of("glass_break") != null, "유리 깨짐 파일 읽음")
	var w := sd.stream_of("water_spray")
	assert_true(w is AudioStreamOggVorbis and (w as AudioStreamOggVorbis).loop, "물줄기는 반복")
	sd.free()


## 반복 현장음 (2026-12-18): 물이 나가는 수관이 있으면 물줄기·펌프, 화면 정보가 없으면 조용
func test_water_and_pump_loops() -> void:
	var sim := SimWorld.from_scenario(TUTORIAL)
	var sd := SoundDirector.new()
	sd.setup(sim, null)
	var quiet := sd.loop_loudness()
	assert_eq(float(quiet.water_spray) + float(quiet.pump) + float(quiet.steam), 0.0, "화면 정보가 없으면 조용")
	sd.view_fn = func() -> Dictionary: return {"level": 1, "interior": false}
	assert_eq(float(sd.loop_loudness().water_spray), 0.0, "물이 안 나가면 물줄기 없음")
	var h := HoseLine.new()
	h.points.append(Vector3i(5, 5, 1))
	h.spraying = true
	h.flow_fraction = 1.0
	sim.water.hoses.append(h)
	var outside := sd.loop_loudness()
	assert_true(float(outside.water_spray) > 0.0 and float(outside.pump) > 0.0, "물이 나가면 물줄기·펌프 (%s)" % outside)
	sd.view_fn = func() -> Dictionary: return {"level": 1, "interior": true}
	var inside := sd.loop_loudness()
	assert_true(float(inside.water_spray) > float(outside.water_spray), "내부 화면은 물줄기가 크게")
	assert_true(float(inside.pump) < float(outside.pump), "내부 화면은 펌프가 작게")
	sd.view_fn = func() -> Dictionary: return {"level": 9, "interior": true}
	assert_eq(float(sd.loop_loudness().water_spray), 0.0, "다른 층 관창은 안 들림")
	sim.water.hoses.erase(h)
	sd.free()


## 위치 소리 (2026-12-19 묶음 6): 화면 가운데는 그대로, 가장자리는 작게·한쪽으로, 화면 밖은 더 작게, 내부 화면의 다른 층은 작게
func test_spatial_gain_and_pan() -> void:
	var sim := SimWorld.from_scenario(TUTORIAL)
	var sd := SoundDirector.new()
	sd.setup(sim, null)
	var half := Vector2(960, 540)
	var mid := sd.spatial(Vector2.ZERO, half)
	assert_true(is_equal_approx(mid.x, 1.0) and is_equal_approx(mid.y, 0.0), "가운데는 그대로 (%s)" % mid)
	var edge := sd.spatial(Vector2(960, 0), half)
	assert_true(edge.x < 0.9 and edge.x > 0.3 and edge.y > 0.5, "오른쪽 가장자리는 작게·오른쪽으로 (%s)" % edge)
	var left := sd.spatial(Vector2(-960, 0), half)
	assert_true(left.y < -0.5, "왼쪽은 왼쪽으로 (%s)" % left)
	var far := sd.spatial(Vector2(960 * 4, 0), half)
	assert_true(far.x < edge.x and far.x >= 0.1, "화면 밖은 더 작지만 아주 끄지는 않는다 (%s)" % far)
	var below := sd.spatial(Vector2.ZERO, half, true)
	assert_true(below.x < 0.5, "다른 층은 작게 (%s)" % below)
	# 사건 자리: 화면 오른쪽 밖의 창 깨짐은 작게·오른쪽으로
	sd.where_fn = func(_level: int, _cell: Vector2) -> Dictionary: return {"offset": Vector2(960 * 2, 0), "half": half}
	var win := -1
	for o in sim.fire.openings:
		if o.kind == Opening.Kind.WINDOW:
			win = o.index
			break
	sim.events.add(sim.clock.tick, "window_broken", {"room": "거실", "opening": win})
	sd._step_events()
	assert_true("glass_break" in sd.played, "창 깨짐 소리")
	assert_true(sd.last_place.x < 0.5 and sd.last_place.y > 0.5, "멀리 오른쪽에서 (%s)" % sd.last_place)
	# 붕괴는 자리와 상관없이 같은 크기
	sd.last_place = Vector2(-1, -1)
	sim.events.add(sim.clock.tick, "collapse", {"room": "거실"})
	sd._step_events()
	assert_eq(sd.last_place, Vector2(-1, -1), "붕괴는 위치 소리가 아니다")
	# 반복 현장음도 오른쪽으로
	sd.view_fn = func() -> Dictionary: return {"level": 1, "interior": false}
	var h := HoseLine.new()
	h.points.append(Vector3i(5, 5, 1))
	h.spraying = true
	h.flow_fraction = 1.0
	sim.water.hoses.append(h)
	var loud := sd.loop_loudness()
	assert_true(float(loud.water_spray) > 0.0 and float(sd.loop_pan.water_spray) > 0.5, "물줄기도 오른쪽에서 (%s, %s)" % [loud, sd.loop_pan])
	sim.water.hoses.erase(h)
	sd.free()


## 대원 작업 소리 (2026-12-19 묶음 5): 잠긴 문 강제 개방·창 파괴가 진행되는 동안 공구 타격음, 관창을 여는 순간 물 터지는 소리
func test_work_and_nozzle_sounds() -> void:
	var sim := SimWorld.from_scenario(TUTORIAL)
	var sd := SoundDirector.new()
	sd.setup(sim, null)
	var door: Opening = null
	var win: Opening = null
	for o in sim.fire.openings:
		if door == null and o.kind == Opening.Kind.DOOR:
			door = o
		if win == null and o.kind == Opening.Kind.WINDOW:
			win = o
	door.locked = true
	var t := DoorSystem.Task.new()
	t.opening = door
	t.open = true
	sim.doors.tasks.append(t)
	sd._step_work()
	assert_eq(sd.work_sounds, 0, "작업이 진행되지 않으면 조용")
	t.progress = 1.3
	sd._step_work()
	assert_eq(sd.work_sounds, 1, "강제 개방이 진행되면 타격음")
	assert_true("tool_hit" in sd.played, "공구 타격음 (%s)" % [sd.played])
	sd._step_work()
	assert_eq(sd.work_sounds, 1, "진행이 멈추면 더 내지 않는다")
	var tw := DoorSystem.Task.new()
	tw.opening = win
	tw.open = true
	tw.progress = 1.6
	sim.doors.tasks.append(tw)
	sd._step_work()
	assert_true("tool_tap" in sd.played, "창 파괴 작업 중 치는 소리 (%s)" % [sd.played])
	sim.doors.tasks.erase(t)
	sim.doors.tasks.erase(tw)
	door.locked = false
	# 관창을 여는 순간
	var h := HoseLine.new()
	h.points.append(Vector3i(5, 5, 1))
	sim.water.hoses.append(h)
	sd._step_nozzles()
	assert_true(not "nozzle_open" in sd.played, "물이 안 나가면 없음")
	h.spraying = true
	sd._step_nozzles()
	assert_true("nozzle_open" in sd.played, "관창을 열면 물 터지는 소리")
	sim.water.hoses.erase(h)
	sd.free()
