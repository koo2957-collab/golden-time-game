class_name SoundDirector
extends Node
## 게임 소리 (2026-12-07 사용자 결정 — 소리 1단계 뼈대). 화면 쪽 노드: 시뮬레이션을 읽기만 하고, 시뮬레이션은 소리를 모른다.
## 무엇을 언제 낼지는 data/audio/sounds.json (AudioSettings.data()):
##   - 사이렌: 출동 중 장면(DispatchUi.active)과 선착대 도착 연출 동안 반복, 끝나면 siren_fade_s 동안 줄여 끈다
##   - 무전: 송신이 시작되면 radio_start, 끝나면 radio_end (Radio.current 를 따라간다 — 무전 자막과 같은 기준)
##   - 사건: sim.events 에 새로 생긴 사건 종류가 events 표에 있으면 그 소리 (같은 소리는 cooldown_s 안에 다시 내지 않음)
##   - 배경음악 (3단계, MusicPlayer): 출동 장면·첫 도착 연출 = dispatch, 현장 시계가 돌면 scene, 초진 보고를 들으면 knockdown,
##     위기 보고(music_triggers.crisis_reports)를 들었거나 긴급탈출 중이면 crisis(crisis_hold_s 동안), 끝나면 debrief.
##     보고는 지휘관이 들은 무전(송신이 끝나고 놓치지 않은 것)만 본다 — 지휘관이 모르는 위험을 음악이 먼저 알리지 않게.
##     무전이 나오는 동안 radio_duck_db 만큼 줄인다
## 같은 소리는 한 번 만들어(또는 읽어) 둔다. 한꺼번에 내는 효과음은 max_voices 까지.

var sim: SimWorld
var dispatch: DispatchUi
## 낸 소리 id 기록 (테스트·점검용, 최근 것만)
var played: Array[String] = []
var siren_on := false

var _streams: Dictionary = {}
var _voices: Array[AudioStreamPlayer] = []
var _next_voice := 0
var _siren: AudioStreamPlayer
## 배경음악 재생기 (게임에 하나 — MusicPlayer.instance())
var music: MusicPlayer
## 지금 고른 상황 곡 (menu·dispatch·scene·crisis·knockdown·debrief)
var music_state := ""
var _seen := 0
var _last_seq := -1
var _on_air := false
var _cool: Dictionary = {}
var _siren_db := 0.0
## 현장 시계가 돌기 시작했는가 (그 뒤로는 늦게 오는 차가 도착해도 출동 곡으로 돌아가지 않는다)
var _arrived := false
var _knockdown := false
## 위기 곡을 이 실제 시각(초)까지 유지
var _crisis_until := -1.0
## 무전망(인스턴스 id) → 이미 읽은 송신 기록 수
var _heard: Dictionary = {}


func setup(p_sim: SimWorld, p_dispatch: DispatchUi) -> void:
	sim = p_sim
	dispatch = p_dispatch
	AudioSettings.apply(AudioSettings.load_settings())
	_seen = sim.events.entries.size()
	for i in int(_mix("max_voices", 16)):
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_voices.append(p)
	_siren = AudioStreamPlayer.new()
	_siren.bus = _sound("siren").get("bus", "Ambience")
	add_child(_siren)
	_siren_db = float(_sound("siren").get("volume_db", 0.0))
	music = MusicPlayer.instance()


func _process(delta: float) -> void:
	if sim == null:
		return
	_step_siren(delta)
	_step_radio()
	_step_events()
	_step_music(Time.get_ticks_msec() / 1000.0)


## 소리 하나를 낸다. 없는 id 거나 아직 쉬는 중이면 false
func play(id: String) -> bool:
	var spec := _sound(id)
	if spec.is_empty():
		return false
	var now := Time.get_ticks_msec() / 1000.0
	var cool := float(spec.get("cooldown_s", 0.0))
	if cool > 0.0 and now < float(_cool.get(id, -1.0e9)) + cool:
		return false
	var stream := stream_of(id)
	if stream == null:
		return false
	_cool[id] = now
	var p := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % _voices.size()
	p.stop()
	p.stream = stream
	p.bus = str(spec.get("bus", "SFX"))
	p.volume_db = float(spec.get("volume_db", 0.0))
	p.play()
	_log(id)
	return true


## 소리 id → 재생할 것 (file 이 있으면 읽고, 없으면 gen 으로 만든다). 한 번 만든 것은 둔다
func stream_of(id: String) -> AudioStream:
	if _streams.has(id):
		return _streams[id]
	var spec := _sound(id)
	var s: AudioStream = null
	var file := str(spec.get("file", ""))
	if file != "" and ResourceLoader.exists(file):
		s = load(file)
	elif spec.has("gen"):
		s = SoundSynth.make(str(spec.gen), spec.get("params", {}), int(_mix("sample_rate", 22050)))
	_streams[id] = s
	return s


## 사이렌: 출동 중 장면 또는 선착대 도착 연출 중이면 켠다
func _step_siren(delta: float) -> void:
	var want := (dispatch != null and dispatch.active) or sim.command.resources.arriving_now()
	if want and not siren_on:
		var s := stream_of("siren")
		if s:
			siren_on = true
			_siren.stream = s
			_siren.volume_db = _siren_db
			_siren.play()
			_log("siren")
	elif siren_on and not want:
		# 도착하면 서서히 줄여 끈다
		var fade := maxf(0.05, _mix("siren_fade_s", 1.5))
		_siren.volume_db -= 60.0 * delta / fade
		if _siren.volume_db <= -60.0:
			_siren.stop()
			siren_on = false


## 무전: 새 송신이 시작되면 시작음, 송신이 끝나면(다음 송신으로 바뀌어도) 끝음
func _step_radio() -> void:
	var cur: Radio.Message = sim.command.radio.current
	if cur != null and cur.seq != _last_seq:
		if _on_air:
			play("radio_end")
		_last_seq = cur.seq
		_on_air = true
		play("radio_start")
	elif cur == null and _on_air:
		_on_air = false
		play("radio_end")


## 새 사건 → 소리
func _step_events() -> void:
	var entries := sim.events.entries
	if _seen > entries.size():
		_seen = entries.size()
	var table: Dictionary = AudioSettings.data().get("events", {})
	while _seen < entries.size():
		var t := str(entries[_seen].get("type", ""))
		_seen += 1
		if t != "note" and table.has(t):
			play(str(table[t]))


## 상황에 맞는 배경음악을 고르고, 무전이 나오면 줄인다 (now = 실제 시각 초)
func _step_music(now: float) -> void:
	if music == null:
		return
	music.set_duck(_on_air)
	_listen_reports(now)
	var want := music_want(now)
	if want != "" and want != music_state:
		music_state = want
		music.request(want)


## 지금 틀 곡
func music_want(now: float) -> String:
	if sim.ended():
		return "debrief"
	var dispatching := dispatch != null and dispatch.active
	if not _arrived:
		if dispatching or sim.command.resources.arriving_now():
			return "dispatch"
		if sim.clock.tick <= 0:
			return "menu"  # 준비판: 시작 화면 곡을 잇는다 (다시 하기로 바로 들어와도 같다)
		_arrived = true
	if sim.command.safety.emergency() or now < _crisis_until:
		return "crisis"
	return "knockdown" if _knockdown else "scene"


## 지휘관이 들은 무전 보고 중 음악을 바꾸는 것 (송신이 끝난 것, 놓친 보고는 빼고)
func _listen_reports(now: float) -> void:
	var trig: Dictionary = AudioSettings.data().get("music_triggers", {})
	var crisis: Array = trig.get("crisis_reports", [])
	var calm: Array = trig.get("knockdown_reports", [])
	var radios: Array[Radio] = [sim.command.radio]
	radios.append_array(sim.command.org.radios())
	for r in radios:
		var key := r.get_instance_id()
		var from := int(_heard.get(key, 0))
		for i in range(from, r.history.size()):
			var m: Radio.Message = r.history[i]
			if m.missed or m.data.is_empty():
				continue
			var t := str(m.data.get("type", ""))
			if t in crisis:
				_crisis_until = now + _mix("crisis_hold_s", 45.0)
			elif t in calm:
				_knockdown = true
		_heard[key] = r.history.size()


func _sound(id: String) -> Dictionary:
	var d: Variant = AudioSettings.data().get("sounds", {}).get(id, {})
	return d if d is Dictionary else {}


func _mix(key: String, fallback: float) -> float:
	return float(AudioSettings.data().get("mix", {}).get(key, {}).get("value", fallback))


func _log(id: String) -> void:
	played.append(id)
	if played.size() > 64:
		played.remove_at(0)
