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
##   - 무전 목소리 (2026-12-07 사용자 결정 — 짧은 무전 약어만 목소리로, 나머지는 자막):
##     지휘관이 분대에 지시하면 "사칠"(알았다) — 밖의 조는 지시하는 순간, 건물 안 조는 복명복창 무전(Radio.Message.ack)이 나올 때.
##     철수 지시는 "철수!" → "사칠", 긴급탈출 지시는 "긴급탈출×3" → "사륙?"(알았나) → "사칠", 긴급탈출 상황이 되면 "긴급탈출×3".
##     무엇을 낼지는 sounds.json voice_lines. 앞뒤로 무전 시작·끝 소리 (이미 무전 중이면 그 소리)
##   - 공기호흡기 경보 호루라기 (2026-12-11 사용자 결정): 건물 안에서 55bar 아래인 대원이 숨 쉴 때마다(scba_whistle_breath_s) —
##     용기를 갈거나 밖으로 나올 때까지. 고른 조·보이는 층의 대원 먼저 scba_whistle_max 명까지
##   - 현장 효과음 (2026-12-18 사용자 결정 — 묶음 2, CC0 공개 소리): 창 깨짐·문 강제 개방·붕괴·폭발 같은 사건 소리(events 표).
##     건물 안에서만 들리는 사건(seen_only)은 지금 보이는 곳일 때만 — 모르는 일은 소리도 없다.
##     반복 현장음(loops): 물줄기(관창에서 물이 나가는 수관 수), 펌프(펌프차에서 송수 중), 지글(보이는 방에서 물이 불을 식히는 열량)
##   - 위치 소리 (2026-12-19 사용자 결정 — 묶음 6, 컴퍼니 오브 히어로즈·EMERGENCY 방식): 자리를 아는 소리(창·문 사건, 작업 타격음,
##     관창, 반복 현장음)는 화면 가운데에서 멀수록 작게, 화면 왼쪽·오른쪽으로 치우쳐 낸다(spatial_*). 내부 화면의 다른 층은 작게.
##     좌우는 소리마다 좌우 조절 갈래(AudioEffectPanner)를 하나씩 써서 정한다
##   - 대원 작업 소리 (2026-12-19 묶음 5): 잠긴 문 강제 개방·창 파괴가 실제로 진행되는 동안 공구 타격음(work_hit_s·window_hit_s 마다),
##     관창을 여는 순간 물이 터지는 소리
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
## 무전 목소리 차례 [{id, at}] (실제 시각 초, 시간 순)
var _say_queue: Array[Dictionary] = []
## 목소리 id → 차례에 넣은 시각 (쉬는 시간 cooldown_s 확인)
var _said_at: Dictionary = {}
var _issued_seen := 0
## 목소리를 낸 응답 무전 (Message → true)
var _voiced: Dictionary = {}
## 도착 무전: 무전기마다 들은 기록 수, 목소리를 낸 출동대
var _arrival_heard := {}
var _arrival_said := {}
## 이때까지는 "사칠"을 내지 않는다 (도착 목소리 뒤)
var _sachil_quiet_until := -1.0e9
## 무전망(인스턴스 id) → 응답을 찾아 읽은 송신 기록 수
var _ack_heard: Dictionary = {}
var _was_emergency := false
## 파일이 여러 개인 소리의 다음 순서
var _rr: Dictionary = {}
## 지금 화면이 보여 주는 것 (world 가 잇는다): {"level": 고른 층, "interior": 내부 화면인가}. 비어 있으면 불 소리 없음
var view_fn: Callable
## 불 소리 (2026-12-07): 목표 크기 0~1 (보이는 불 세기) · 지금 크기 · 다시 셀 때까지 남은 시간
var fire_target := 0.0
var fire_gain := 0.0
var _fire: AudioStreamPlayer
## 무전 잡음 (목소리 송신 동안 깐다, 2026-12-07)
var _static: AudioStreamPlayer
var static_on := false
var _fire_check := 0.0
## 고른 조 id 목록을 돌려주는 함수 (world 가 잇는다) — 호루라기를 먼저 낼 대원
var selected_fn: Callable
## 이번에 호루라기를 내는 대원 (테스트·점검용)
var whistling: Array[Firefighter] = []
## 대원(인스턴스 id) → 다음 숨 시각 (실제 시각 초)
var _breath_at: Dictionary = {}
## 반복 현장음 (2026-12-18): 소리 id → AudioStreamPlayer, 지금 크기(0~1), 목표 크기
var _loop_players: Dictionary = {}
var loop_gain: Dictionary = {}
var loop_target: Dictionary = {}
var _loop_check := 0.0
## 사건으로 화면을 흔든 횟수 (테스트·점검용)
var shakes := 0
## 위치 소리 (2026-12-19): (층, 칸) → {offset: 화면 가운데에서 떨어진 px(확대 반영), half: 반 화면 px} (world 가 잇는다). 없으면 모두 가운데·그대로
var where_fn: Callable
## 마지막 위치 소리의 (크기 배율, 좌우 -1~1) (테스트·점검용)
var last_place := Vector2(1.0, 0.0)
## 반복 현장음의 좌우 {소리 id: -1~1}
var loop_pan: Dictionary = {}
## 작업 타격음을 낸 횟수 (테스트·점검용)
var work_sounds := 0
var _pos_voices: Array[AudioStreamPlayer] = []
var _next_pos := 0
## 문·창 작업(인스턴스 id) → 이미 낸 타격 수
var _work_hits: Dictionary = {}
## 수관(인스턴스 id) → 지난번에 물이 나가고 있었나 (관창 여는 순간)
var _spraying: Dictionary = {}
const NO_PLACE := -99999


func setup(p_sim: SimWorld, p_dispatch: DispatchUi) -> void:
	sim = p_sim
	dispatch = p_dispatch
	AudioSettings.apply(AudioSettings.load_settings())
	_seen = sim.events.entries.size()
	_issued_seen = sim.issued.size()
	_was_emergency = sim.command.safety.emergency()
	for i in int(_mix("max_voices", 16)):
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_voices.append(p)
	_siren = AudioStreamPlayer.new()
	_siren.bus = _sound("siren").get("bus", "Ambience")
	add_child(_siren)
	_siren_db = float(_sound("siren").get("volume_db", 0.0))
	_static = AudioStreamPlayer.new()
	_static.bus = _sound("radio_static").get("bus", "Radio")
	add_child(_static)
	_fire = AudioStreamPlayer.new()
	_fire.bus = _sound("fire").get("bus", "Ambience")
	add_child(_fire)
	# 위치 소리 재생기: 저마다 좌우 조절 갈래 하나
	for i in int(_mix("spatial_voices", 8)):
		var p := AudioStreamPlayer.new()
		p.bus = pan_bus("SFX_Pos%d" % i, "SFX")
		add_child(p)
		_pos_voices.append(p)
	for h in sim.water.hoses:
		_spraying[h.get_instance_id()] = h.spraying
	music = MusicPlayer.instance()


## 좌우 조절 갈래 (AudioEffectPanner 하나) — 없으면 만들어 send 갈래로 보낸다. 갈래 이름을 돌려준다
static func pan_bus(bus: String, send: String) -> String:
	if AudioServer.get_bus_index(bus) < 0:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, bus)
		AudioServer.set_bus_send(i, send)
		AudioServer.add_bus_effect(i, AudioEffectPanner.new())
	return bus


static func set_pan(bus: String, pan: float) -> void:
	var i := AudioServer.get_bus_index(bus)
	if i >= 0 and AudioServer.get_bus_effect_count(i) > 0 and AudioServer.get_bus_effect(i, 0) is AudioEffectPanner:
		(AudioServer.get_bus_effect(i, 0) as AudioEffectPanner).pan = clampf(pan, -1.0, 1.0)


## 화면 가운데에서 offset(px) 떨어진 소리의 (크기 배율, 좌우). half = 반 화면 px, other_level = 내부 화면의 다른 층
## 반 화면 거리 d: spatial_inner 안은 1 → 가장자리(d = 1) spatial_edge_gain → 화면 밖은 e^(−falloff·(d−1)) 배, spatial_far_gain 아래로는 안 줄인다
func spatial(offset: Vector2, half: Vector2, other_level := false) -> Vector2:
	var nx := offset.x / maxf(1.0, half.x)
	var ny := offset.y / maxf(1.0, half.y)
	var d := sqrt(nx * nx + ny * ny)
	var inner := _mix("spatial_inner", 0.5)
	var edge := _mix("spatial_edge_gain", 0.6)
	var g := 1.0
	if d > 1.0:
		g = maxf(_mix("spatial_far_gain", 0.12), edge * exp(-_mix("spatial_falloff", 1.5) * (d - 1.0)))
	elif d > inner:
		g = lerpf(1.0, edge, (d - inner) / maxf(0.01, 1.0 - inner))
	if other_level:
		g *= _mix("other_level_gain", 0.35)
	return Vector2(g, clampf(nx, -1.0, 1.0) * _mix("spatial_pan", 0.7))


## 그 층 그 칸 소리의 (크기 배율, 좌우). 화면 정보가 없으면 (1, 0)
func place(level: int, cell: Vector2) -> Vector2:
	if not where_fn.is_valid():
		return Vector2(1.0, 0.0)
	var w: Dictionary = where_fn.call(level, cell)
	var view: Dictionary = view_fn.call() if view_fn.is_valid() else {}
	var other := bool(view.get("interior", false)) and int(view.get("level", level)) != level
	return spatial(w.get("offset", Vector2.ZERO), w.get("half", Vector2(960, 540)), other)


## 위치 소리 하나: 그 자리의 크기·좌우로. 거의 안 들리면 내지 않는다
func play_at(id: String, level: int, cell: Vector2, ignore_cool := false) -> bool:
	if _pos_voices.is_empty():
		return play(id, ignore_cool)
	var pl := place(level, cell)
	last_place = pl
	if pl.x <= 0.01:
		return false
	var spec := _sound(id)
	if spec.is_empty():
		return false
	var now := Time.get_ticks_msec() / 1000.0
	var cool := float(spec.get("cooldown_s", 0.0))
	if not ignore_cool and cool > 0.0 and now < float(_cool.get(id, -1.0e9)) + cool:
		return false
	var stream := _next_stream(id)
	if stream == null:
		return false
	_cool[id] = now
	var p := _pos_voices[_next_pos]
	_next_pos = (_next_pos + 1) % _pos_voices.size()
	p.stop()
	p.stream = stream
	p.volume_db = float(spec.get("volume_db", 0.0)) + linear_to_db(pl.x)
	set_pan(p.bus, pl.y)
	p.play()
	_log(id)
	return true


## 사건 자리 (x, y, 층): opening → 그 개구부 가운데, room → 그 방 가운데. 모르면 z = NO_PLACE
func event_where(e: Dictionary) -> Vector3:
	if e.has("opening"):
		var oi := int(e.opening)
		if oi >= 0 and oi < sim.fire.openings.size():
			var o: Opening = sim.fire.openings[oi]
			var c := _opening_center(o)
			return Vector3(c.x, c.y, o.level)
	if e.has("room"):
		for c in sim.fire.comps:
			if c.display_name() == str(e.room):
				var r := Vector2(c.rect.position) + Vector2(c.rect.size) * 0.5
				return Vector3(r.x, r.y, c.level)
	return Vector3(0, 0, NO_PLACE)


func _opening_center(o: Opening) -> Vector2:
	var c := Vector2.ZERO
	for cell in o.cells:
		c += Vector2(cell) + Vector2(0.5, 0.5)
	return c / maxf(1.0, o.cells.size())


## 대원 작업 소리 (묶음 5): 잠긴 문 강제 개방·창 파괴가 실제로 진행된 만큼(현장 시간) 공구 타격음 — 화면 가운데에 가까운 work_max 곳만
func _step_work() -> void:
	var cand: Array = []
	var alive := {}
	for t in sim.doors.tasks:
		var key := t.get_instance_id()
		alive[key] = true
		var window := t.opening.kind == Opening.Kind.WINDOW
		var forcing := t.open and t.opening.locked and t.opening.kind == Opening.Kind.DOOR
		if not (window or forcing):
			continue
		var hits := floori(t.progress / maxf(0.1, _mix("window_hit_s" if window else "work_hit_s", 1.2)))
		var last := int(_work_hits.get(key, 0))
		_work_hits[key] = hits
		if hits <= last:
			continue
		var at := _opening_center(t.opening)
		cand.append([place(t.opening.level, at).x, "tool_tap" if window else "tool_hit", t.opening.level, at])
	for key: int in _work_hits.keys():
		if not alive.has(key):
			_work_hits.erase(key)
	cand.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) > float(b[0]))
	for i in mini(cand.size(), int(_mix("work_max", 2))):
		if play_at(str(cand[i][1]), int(cand[i][2]), cand[i][3], true):
			work_sounds += 1


## 관창을 여는 순간 (묶음 5): 물이 나가지 않던 수관이 나가기 시작하면 그 관창 자리에서 물 터지는 소리
func _step_nozzles() -> void:
	var alive := {}
	for h in sim.water.hoses:
		var key := h.get_instance_id()
		alive[key] = true
		if h.spraying and not bool(_spraying.get(key, false)) and not h.points.is_empty():
			var nz: Vector3i = h.points.back()
			play_at("nozzle_open", nz.z, Vector2(nz.x, nz.y) + Vector2(0.5, 0.5))
		_spraying[key] = h.spraying
	if _spraying.size() > alive.size() * 2 + 8:
		for key: int in _spraying.keys():
			if not alive.has(key):
				_spraying.erase(key)


func _process(delta: float) -> void:
	if sim == null:
		return
	_step_siren(delta)
	_step_fire(delta)
	_step_loops(delta)
	_step_work()
	_step_nozzles()
	_step_radio()
	_step_voice(Time.get_ticks_msec() / 1000.0)
	_step_events()
	_step_whistle(Time.get_ticks_msec() / 1000.0)
	_step_music(Time.get_ticks_msec() / 1000.0)


## 소리 하나를 낸다. 없는 id 거나 아직 쉬는 중이면 false
func play(id: String, ignore_cool := false) -> bool:
	var spec := _sound(id)
	if spec.is_empty():
		return false
	var now := Time.get_ticks_msec() / 1000.0
	var cool := float(spec.get("cooldown_s", 0.0))
	if not ignore_cool and cool > 0.0 and now < float(_cool.get(id, -1.0e9)) + cool:
		return false
	var stream := _next_stream(id)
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


## 소리 id → 재생할 것 (file 이 있으면 읽고, 없으면 gen 으로 만든다). 한 번 만든 것은 둔다.
## files(여러 개)면 첫 파일 — 낼 때는 _next_stream 이 차례로 돌린다
func stream_of(id: String) -> AudioStream:
	if _streams.has(id):
		return _streams[id]
	var spec := _sound(id)
	var s: AudioStream = null
	var file := str(spec.get("file", ""))
	if spec.get("files", []) is Array and not (spec.get("files", []) as Array).is_empty():
		file = str(spec.files[0])
	if file != "" and ResourceLoader.exists(file):
		s = load(file)
		# 반복 현장음 파일 (ogg 는 가져오기 기본값이 한 번 재생)
		if bool(spec.get("loop", false)) and s is AudioStreamOggVorbis:
			(s as AudioStreamOggVorbis).loop = true
	elif spec.has("gen"):
		s = SoundSynth.make(str(spec.gen), spec.get("params", {}), int(_mix("sample_rate", 22050)))
	_streams[id] = s
	return s


## 파일이 여러 개면 차례로 (같은 말을 매번 똑같이 하지 않게)
func _next_stream(id: String) -> AudioStream:
	var files: Variant = _sound(id).get("files", [])
	if not (files is Array) or (files as Array).size() <= 1:
		return stream_of(id)
	var n := int(_rr.get(id, 0))
	_rr[id] = n + 1
	var f := str(files[n % files.size()])
	var key := "%s#%s" % [id, f]
	if not _streams.has(key):
		_streams[key] = load(f) if ResourceLoader.exists(f) else null
	return _streams[key]


## 무전 목소리: 지휘관 지시·응답 무전·긴급탈출 상황을 듣고 차례에 넣고, 때가 된 것을 낸다 (now = 실제 시각 초)
func _step_voice(now: float) -> void:
	_listen_orders(now)
	_listen_acks(now)
	_listen_arrivals(now)
	var em := sim.command.safety.emergency()
	if em and not _was_emergency:
		say(_lines().get("emergency_started", []), now)
	_was_emergency = em
	while not _say_queue.is_empty() and float(_say_queue[0].at) <= now:
		var id := str(_say_queue.pop_front().id)
		if id in ["radio_start", "radio_end"]:
			if not _on_air:
				play(id, true)
			_set_static(id == "radio_start")
		else:
			play(id, true)


## 무전 잡음 켜고 끄기 (목소리 송신 시작음 ~ 끝음)
func _set_static(on: bool) -> void:
	static_on = on
	if not on:
		_static.stop()
		return
	var s := stream_of("radio_static")
	if s == null:
		return
	_static.stream = s
	_static.volume_db = float(_sound("radio_static").get("volume_db", -16.0))
	_static.play()


## 목소리 여러 개를 이어서 낸다 (앞뒤로 무전 시작·끝 소리). 쉬는 중인 목소리는 뺀다. 넣었으면 true
func say(ids: Array, now: float) -> bool:
	var spec: Dictionary = _lines()
	var gap := float(spec.get("gap_s", 0.35))
	var lead := float(spec.get("lead_s", 0.12))
	var t := now
	if not _say_queue.is_empty():
		t = maxf(t, float(_say_queue.back().at) + gap)
	var picked: Array[String] = []
	for id: String in ids:
		var cool := float(_sound(id).get("cooldown_s", 0.0))
		if cool > 0.0 and now < float(_said_at.get(id, -1.0e9)) + cool:
			continue
		# 도착 목소리 바로 뒤의 "사칠"은 지휘관이 대답하는 것처럼 들린다 — 잠깐 내지 않는다 (2026-12-08 사용자)
		if id == "sachil" and t < _sachil_quiet_until:
			continue
		if stream_of(id) == null:
			continue
		picked.append(id)
	if picked.is_empty():
		return false
	_say_queue.append({"id": "radio_start", "at": t})
	t += lead
	for id in picked:
		_said_at[id] = now
		_say_queue.append({"id": id, "at": t})
		t += stream_of(id).get_length() + gap
	_say_queue.append({"id": "radio_end", "at": t - gap + 0.05})
	return true


## 지휘관 지시 → 낼 목소리 (빈 배열 = 없음)
func order_voice(cmd: RefCounted) -> Array:
	var lines := _lines()
	if cmd is CommandOrder:
		var a: String = (cmd as CommandOrder).action
		var by_order: Dictionary = lines.get("orders", {})
		if by_order.has(a):
			return by_order[a]
		return ["sachil"] if a in lines.get("ack_orders", []) else []
	var crews := InteriorOrders.crews_of(cmd)
	if crews.is_empty():
		return []
	var out: Array = []
	var action := str(cmd.get("action")) if cmd is TacticalCommand or cmd is EquipmentCommand else ""
	out.append_array(lines.get("actions", {}).get(action, []))
	# 건물 안 조는 무전으로 지시를 받고 복명복창할 때 "사칠" (_listen_acks)
	if not sim.command.interior.needs_radio(cmd):
		out.append("sachil")
	return out


func _listen_orders(now: float) -> void:
	if _issued_seen > sim.issued.size():
		_issued_seen = sim.issued.size()
	while _issued_seen < sim.issued.size():
		var cmd: RefCounted = sim.issued[_issued_seen].command
		_issued_seen += 1
		var ids := order_voice(cmd)
		if not ids.is_empty():
			say(ids, now)


## 응답 무전(복명복창): 송신이 시작될 때 "사칠" — 즉시 지시 방식이라 바로 기록된 것은 기록에서 찾는다. 놓친 무전은 빼고
func _listen_acks(now: float) -> void:
	var radios: Array[Radio] = [sim.command.radio]
	radios.append_array(sim.command.org.radios())
	for r in radios:
		var cur: Radio.Message = r.current
		if cur != null and cur.ack and not cur.missed and not _voiced.has(cur):
			_voiced[cur] = true
			if now + float(_lines().get("lead_s", 0.12)) >= _sachil_quiet_until:
				_say_queue.append({"id": "sachil", "at": now + float(_lines().get("lead_s", 0.12))})
			_say_queue.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.at) < float(b.at))
		var key := r.get_instance_id()
		for i in range(int(_ack_heard.get(key, 0)), r.history.size()):
			var m: Radio.Message = r.history[i]
			if m.ack and not m.missed and not _voiced.has(m):
				_voiced[m] = true
				say(["sachil"], now)
		_ack_heard[key] = r.history.size()


## 도착 무전 (2026-12-08 사용자 결정): 송신될 때 분류 목소리 "○○ 현장 도착" (진압대·구조대·구급대·지휘대, 차만 오는 굴절차·고가사다리차·물탱크차).
## 정확한 대 이름은 자막. 출동대마다 한 번 (펌프차·물탱크차가 같이 오면 한 번만). 모르는 종류는 목소리 없음. "사칠"은 복명복창에만
func _listen_arrivals(now: float) -> void:
	var radios: Array[Radio] = [sim.command.radio]
	radios.append_array(sim.command.org.radios())
	for r in radios:
		var msgs: Array = r.history.slice(int(_arrival_heard.get(r.get_instance_id(), 0)))
		_arrival_heard[r.get_instance_id()] = r.history.size()
		if r.current != null:
			msgs.append(r.current)
		for m: Radio.Message in msgs:
			if m.missed or m.data.is_empty() or _voiced.has(m):
				continue
			var key := str(m.data.get("squad", m.data.get("unit", "")))
			var id := arrival_voice(m.data)
			if id == "":
				continue
			_voiced[m] = true
			if _arrival_said.has(key):
				continue
			_arrival_said[key] = true
			if say([id], now):
				# 도착 목소리가 끝난 뒤 quiet_s 동안 "사칠" 없음, 이미 차례에 든 것도 뺀다
				var end := float(_say_queue.back().at)
				var qv: Variant = _lines().get("arrival", {}).get("quiet_s", 3.0)
				_sachil_quiet_until = end + float(qv.get("value", 3.0) if qv is Dictionary else qv)
				_say_queue = _say_queue.filter(func(q: Dictionary) -> bool: return str(q.id) != "sachil" or float(q.at) < now)


## 도착 사건(무전 data) → 목소리 id ("" = 없음). data/audio/sounds.json voice_lines.arrival
func arrival_voice(d: Dictionary) -> String:
	var arr: Dictionary = _lines().get("arrival", {})
	var t := str(d.get("type", ""))
	if t == "command_unit_arrived":
		return str(arr.get("command", ""))
	if not t in ["vehicle_arrived", "squad_staged"]:
		return ""
	var by_v: Dictionary = arr.get("vehicles", {})
	var vt := str(d.get("vehicle_type", ""))
	var kinds := str(d.get("vehicles", ""))
	# 굴절차·고가사다리차는 어느 대 소속이든 차 이름으로
	for k: String in arr.get("vehicle_first", []):
		if vt == k or kinds.contains(k):
			return str(by_v.get(k, ""))
	var st := str(d.get("squad_type", ""))
	var by_s: Dictionary = arr.get("squads", {})
	if by_s.has(st):
		return str(by_s[st])
	if by_v.has(vt):
		return str(by_v[vt])
	return ""


func _lines() -> Dictionary:
	var d: Variant = AudioSettings.data().get("voice_lines", {})
	return d if d is Dictionary else {}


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


## 불 소리: 화면에 보이는 불 세기를 따라 커지고 작아진다. 소리가 거의 없으면 멈춘다
func _step_fire(delta: float) -> void:
	_fire_check -= delta
	if _fire_check <= 0.0:
		_fire_check = _mix("fire_check_s", 0.25)
		fire_target = fire_loudness()
	var speed := 1.0 / maxf(0.05, _mix("fire_fade_s", 1.2))
	fire_gain = move_toward(fire_gain, fire_target, speed * delta)
	if fire_gain <= 0.01:
		if _fire.playing:
			_fire.stop()
		return
	if not _fire.playing:
		var s := stream_of("fire")
		if s == null:
			return
		_fire.stream = s
		_fire.play()
		_log("fire")
	_fire.volume_db = linear_to_db(fire_gain) + float(_sound("fire").get("volume_db", 0.0))


## 불 소리 크기 0~1: 내부 화면이면 고른 층에서 지금 보이는 타는 칸의 열방출률 합 (모르는 불은 소리도 없다 — 정보 안개),
## 그 층 건물 안 대원 곁의 불은 더 크게. 외부 화면이면 모든 층의 보이는 불을 작게. 끝났거나 화면 정보가 없으면 0
func fire_loudness() -> float:
	if sim == null or sim.ended() or not view_fn.is_valid():
		return 0.0
	var view: Dictionary = view_fn.call()
	var interior := bool(view.get("interior", false))
	var lv := int(view.get("level", 1))
	var grid := sim.fire.grid
	var p := sim.perception
	var kw := 0.0
	var spots: Array[Vector2] = []
	for i in grid.burning:
		var c3 := grid.cell_of(i)
		if interior and c3.z != lv:
			continue
		if not p.is_visible(c3.z, c3.x, c3.y):
			continue
		kw += grid.hrr[i]
		if interior:
			spots.append(Vector2(c3.x, c3.y) + Vector2(0.5, 0.5))
	var loud := 1.0 - exp(-kw / maxf(1.0, _mix("fire_ref_kw", 1500.0)))
	if not interior:
		return loud * _mix("fire_outside_factor", 0.3)
	# 건물 안 대원 곁의 불
	var near := _mix("fire_near_m", 4.0) / sim.building.cell_size_m
	var best := INF
	if not spots.is_empty():
		for c in sim.units.crews:
			for ff in c.members():
				if ff.level != lv or ff.aboard or ff.incapacitated:
					continue
				if sim.building.cell(lv, floori(ff.pos.x), floori(ff.pos.y)) in BuildingData.OUTDOOR:
					continue
				for sp in spots:
					best = minf(best, ff.pos.distance_to(sp))
	if best < near:
		loud += _mix("fire_near_boost", 0.5) * (1.0 - best / near)
	return clampf(loud, 0.0, 1.0)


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
		var e: Dictionary = entries[_seen]
		var t := str(e.get("type", ""))
		_seen += 1
		if t == "note" or not table.has(t):
			continue
		# 값이 {"sound", "seen_only"} 이면 건물 안에서만 들리는 사건 — 지금 보이는 곳일 때만 (2026-12-18)
		var v: Variant = table[t]
		# 자리를 아는 사건은 위치 소리 (2026-12-19 묶음 6) — spatial: false(붕괴·폭발)는 현장 전체가 같은 크기로 듣는다
		var at := event_where(e) if not (v is Dictionary and not bool(v.get("spatial", true))) else Vector3(0, 0, NO_PLACE)
		if v is Dictionary:
			if bool(v.get("seen_only", false)) and not event_seen(e):
				continue
			_play_event(str(v.get("sound", "")), at)
			# 큰 사건은 화면도 짧게 흔든다 (2026-12-18 묶음 3 — 화면 설정에서 끌 수 있다, RtsCamera.shake)
			if float(v.get("shake_px", 0.0)) > 0.0:
				EventBus.screen_shake_requested.emit(float(v.shake_px), float(v.get("shake_s", 0.4)))
				shakes += 1
		else:
			_play_event(str(v), at)


func _play_event(id: String, at: Vector3) -> void:
	if int(at.z) == NO_PLACE:
		play(id)
	else:
		play_at(id, int(at.z), Vector2(at.x, at.y))


## 사건 자리가 지금 보이는가 (opening → 그 개구부 칸, room → 그 방). 자리를 모르면 true
func event_seen(e: Dictionary) -> bool:
	var p := sim.perception
	if e.has("opening"):
		var oi := int(e.opening)
		if oi < 0 or oi >= sim.fire.openings.size():
			return true
		var o: Opening = sim.fire.openings[oi]
		for cell in o.cells:
			# 개구부 칸은 벽 줄이라 양옆 칸도 본다
			for d: Vector2i in [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]:
				var c := cell + d
				if sim.building.in_bounds(c.x, c.y) and p.is_visible(o.level, c.x, c.y):
					return true
		return false
	if e.has("room"):
		for c in sim.fire.comps:
			if c.display_name() == str(e.room):
				return p.room_visible(c)
	return true


## 반복 현장음: 목표 크기를 가끔 세고, 크기를 부드럽게 따라가며 켜고 끈다
func _step_loops(delta: float) -> void:
	_loop_check -= delta
	if _loop_check <= 0.0:
		_loop_check = _mix("fire_check_s", 0.25)
		loop_target = loop_loudness()
	var speed := 1.0 / maxf(0.05, _mix("loop_fade_s", 0.8))
	for id: String in loop_target:
		var g := move_toward(float(loop_gain.get(id, 0.0)), float(loop_target[id]), speed * delta)
		loop_gain[id] = g
		var p: AudioStreamPlayer = _loop_players.get(id)
		if g <= 0.01:
			if p != null and p.playing:
				p.stop()
			continue
		if p == null:
			var s := stream_of(id)
			if s == null:
				continue
			p = AudioStreamPlayer.new()
			p.bus = pan_bus("Loop_%s" % id, str(_sound(id).get("bus", "Ambience")))
			p.stream = s
			add_child(p)
			_loop_players[id] = p
		if not p.playing:
			p.play()
			_log(id)
		p.volume_db = linear_to_db(g) + float(_sound(id).get("volume_db", 0.0))
		set_pan(p.bus, float(loop_pan.get(id, 0.0)))


## 반복 현장음 목표 크기 0~1 {water_spray, pump, steam}. 끝났거나 화면 정보가 없으면 모두 0
## - 물줄기: 관창에서 지금 물이 나가는 수관 (내부 화면은 고른 층의 관창만, 외부 화면은 모두를 작게)
## - 펌프: 펌프차에서 송수 중인 수관 (외부 화면은 크게, 내부 화면은 작게)
## - 지글: 보이는 방에서 물이 불을 식히는 열량 (내부 화면은 고른 층, 외부 화면은 작게)
func loop_loudness() -> Dictionary:
	var out := {"water_spray": 0.0, "pump": 0.0, "steam": 0.0}
	if sim == null or sim.ended() or not view_fn.is_valid():
		return out
	var view: Dictionary = view_fn.call()
	var interior := bool(view.get("interior", false))
	var lv := int(view.get("level", 1))
	# 위치 소리 (2026-12-19): 소리 나는 곳마다 화면 자리 크기 배율을 곱해 더하고, 좌우는 크기로 가중 평균
	var pan_sum := {"water_spray": 0.0, "pump": 0.0, "steam": 0.0}
	var w_sum := {"water_spray": 0.0, "pump": 0.0, "steam": 0.0}
	var lines := 0.0
	var pumping := 0.0
	for h in sim.water.hoses:
		if not h.spraying:
			continue
		var f := maxf(h.flow_fraction, 0.3)
		if h.outlet < 0:
			var pl := place(h.points.front().z, Vector2(h.points.front().x, h.points.front().y)) if not h.points.is_empty() else Vector2(1.0, 0.0)
			pumping += f * pl.x
			pan_sum.pump += f * pl.x * pl.y
			w_sum.pump += f * pl.x
		var nz_level: int = h.points.back().z if not h.points.is_empty() else lv
		if interior and nz_level != lv and not h.exterior:
			continue
		var pn := place(nz_level, Vector2(h.points.back().x, h.points.back().y)) if not h.points.is_empty() else Vector2(1.0, 0.0)
		lines += f * pn.x
		pan_sum.water_spray += f * pn.x * pn.y
		w_sum.water_spray += f * pn.x
	var water := 1.0 - exp(-lines / maxf(0.1, _mix("water_ref_lines", 1.5)))
	out.water_spray = water if interior else water * _mix("water_outside_factor", 0.5)
	var pump := 1.0 - exp(-pumping / maxf(0.1, _mix("water_ref_lines", 1.5)))
	out.pump = pump * (_mix("pump_inside_factor", 0.25) if interior else 1.0)
	var kw := 0.0
	for c in sim.fire.comps:
		if c.cooling_kw <= 0.0 or (interior and c.level != lv) or not sim.perception.room_visible(c):
			continue
		var pc := place(c.level, Vector2(c.rect.position) + Vector2(c.rect.size) * 0.5)
		kw += c.cooling_kw * pc.x
		pan_sum.steam += c.cooling_kw * pc.x * pc.y
		w_sum.steam += c.cooling_kw * pc.x
	var steam := 1.0 - exp(-kw / maxf(1.0, _mix("steam_ref_kw", 800.0)))
	out.steam = steam if interior else steam * _mix("water_outside_factor", 0.5)
	for id: String in pan_sum:
		loop_pan[id] = float(pan_sum[id]) / float(w_sum[id]) if float(w_sum[id]) > 0.0 else 0.0
	return out


## 호루라기를 낼 대원: 건물 안에서 공기호흡기로 숨 쉬는 중이고 55bar 아래. 고른 조 → 보이는 층 → 공기 적은 순, scba_whistle_max 명까지
func whistlers() -> Array[Firefighter]:
	var picked: Array[Firefighter] = []
	var sel: Array = selected_fn.call() if selected_fn.is_valid() else []
	var view: Dictionary = view_fn.call() if view_fn.is_valid() else {}
	var lv := int(view.get("level", -9999))
	for ff in sim.units.firefighters:
		if ff.on_air and not ff.aboard and ff.air_alarmed():
			picked.append(ff)
	picked.sort_custom(func(a: Firefighter, b: Firefighter) -> bool:
		var ra := 0 if a.crew_id in sel else (1 if a.level == lv else 2)
		var rb := 0 if b.crew_id in sel else (1 if b.level == lv else 2)
		return ra < rb or (ra == rb and a.air_l < b.air_l))
	var n := int(_mix("scba_whistle_max", 2))
	return picked.slice(0, n) if picked.size() > n else picked


## 숨 쉴 때마다 호루라기 (now = 실제 시각 초). 현장 시계가 멈추면 쉰다. 대원마다 숨 박자가 다르다
func _step_whistle(now: float) -> void:
	if sim.clock.paused:
		return
	whistling = whistlers()
	var period := _mix("scba_whistle_breath_s", 3.5) / maxf(1.0, sim.clock.speed)
	var keep := {}
	for ff in whistling:
		var key := ff.get_instance_id()
		keep[key] = true
		if not _breath_at.has(key):
			# 처음 경보: 바로 한 번, 다음 숨은 대원마다 조금씩 어긋나게
			play("scba_whistle", true)
			_breath_at[key] = now + period * (1.0 + 0.13 * float(ff.crew_id % 5))
		elif now >= float(_breath_at[key]):
			play("scba_whistle", true)
			_breath_at[key] = now + period
	for key: int in _breath_at.keys():
		if not keep.has(key):
			_breath_at.erase(key)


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
