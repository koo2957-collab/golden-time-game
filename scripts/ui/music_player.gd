class_name MusicPlayer
extends Node
## 배경음악 (2026-12-07 사용자 결정 — 소리 3단계). 게임에 하나만 있고 GameManager 아래에 붙어
## 시작 화면 ↔ 게임 화면을 오가도(다시 하기 포함) 끊기지 않는다.
## 곡 목록·반복 지점·겹침 시간은 data/audio/sounds.json music·mix:
##   - request(곡): music_xfade_s 동안 앞 곡을 줄이며 새 곡을 키운다 (컴퍼니 오브 히어로즈처럼 겹쳐 넘김)
##   - 곡의 loop_at_s(끝 페이드가 시작하는 곳)에 닿으면 다른 재생기로 loop_from_s 부터 다시 틀고 music_loop_xfade_s 동안 겹친다
##   - set_duck(true): 무전이 나오는 동안 radio_duck_db 만큼 줄인다
## 무엇을 언제 틀지는 부르는 쪽이 정한다 (시작 화면 = main.gd, 게임 중 = SoundDirector).

static var _inst: MusicPlayer

## 지금 틀려는 곡 (빈 문자열 = 끔)
var current := ""
## 무전 때 줄이는 중인가
var duck_on := false
## 바꾼 곡 기록 (테스트·점검용, 최근 것만)
var history: Array[String] = []

var _players: Array[AudioStreamPlayer] = []
var _gain: Array[float] = [0.0, 0.0]
var _target: Array[float] = [0.0, 0.0]
var _fade_s: Array[float] = [1.0, 1.0]
var _track_of: Array[String] = ["", ""]
## 재생기마다 곡 안의 위치(초) — 재생기에 묻지 않고 실제 시간으로 센다 (반복 지점이 곡 길이보다 앞이라 곡이 먼저 끝나지 않는다)
var _pos: Array[float] = [0.0, 0.0]
var _active := 0
var _duck_db := 0.0
var _streams: Dictionary = {}


## 게임에 하나뿐인 배경음악 재생기 (없으면 GameManager 아래에 만든다)
static func instance() -> MusicPlayer:
	if _inst == null or not is_instance_valid(_inst):
		_inst = MusicPlayer.new()
		_inst.name = "Music"
		var tree := Engine.get_main_loop() as SceneTree
		if tree != null:
			# GameManager(오토로드) 아래 — 장면을 다시 불러와도 남는다. 없으면(자동 테스트) 맨 위에
			var parent: Node = tree.root.get_node_or_null("GameManager")
			(parent if parent != null else tree.root).add_child(_inst)
	return _inst


func _init() -> void:
	# 게임 메뉴로 멈춰도(get_tree().paused) 음악은 이어진다
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.bus = "Music"
		p.volume_db = -80.0
		add_child(p)
		_players.append(p)


func _process(delta: float) -> void:
	step(delta)


## 곡을 바꾼다. 같은 곡이면 그대로, 파일이 없으면 지금 곡을 줄여 끈다
func request(track: String) -> void:
	if track == current:
		return
	current = track
	history.append(track)
	if history.size() > 32:
		history.remove_at(0)
	var xfade := _mix("music_xfade_s", 2.0)
	for i in 2:
		_target[i] = 0.0
		_fade_s[i] = xfade
	var s := stream_of(track)
	if s == null:
		return
	# 더 작게 나오는 재생기로 새 곡을 시작한다 (앞 곡은 다른 재생기에서 줄어든다)
	var n := 0 if _gain[0] <= _gain[1] else 1
	_start(n, track, float(_spec(track).get("loop_from_s", 0.0)), xfade)


## 무전이 나오는 동안 음악을 줄인다
func set_duck(on: bool) -> void:
	duck_on = on


## 실제 시간 delta 만큼 소리 크기를 옮기고 반복 지점을 확인한다
func step(delta: float) -> void:
	var duck := _mix("radio_duck_db", -9.0)
	var speed := absf(duck) / maxf(0.05, _mix("duck_fade_s", 0.35))
	_duck_db = move_toward(_duck_db, duck if duck_on else 0.0, speed * delta)
	for i in 2:
		_gain[i] = move_toward(_gain[i], _target[i], delta / maxf(0.05, _fade_s[i]))
		var p := _players[i]
		if _gain[i] <= 0.0 and _target[i] <= 0.0:
			if p.playing:
				p.stop()
			p.volume_db = -80.0
			continue
		var vol := float(_spec(_track_of[i]).get("volume_db", 0.0))
		p.volume_db = linear_to_db(maxf(_gain[i], 0.0001)) + _duck_db + vol
	for i in 2:
		_pos[i] += delta
	if current != "" and _track_of[_active] == current and _target[_active] > 0.0:
		check_loop(_pos[_active])


## 지금 곡이 반복 지점(loop_at_s)에 닿았으면 다른 재생기로 겹쳐 다시 튼다. 다시 틀었으면 true
func check_loop(pos_s: float) -> bool:
	var spec := _spec(current)
	var at := float(spec.get("loop_at_s", 0.0))
	if at <= 0.0 or pos_s < at:
		return false
	var xfade := _mix("music_loop_xfade_s", 4.0)
	_target[_active] = 0.0
	_fade_s[_active] = xfade
	_start(1 - _active, current, float(spec.get("loop_from_s", 0.0)), xfade)
	return true


## 곡 id → 소리 (한 번 읽어 둔다). 파일이 없으면 null
func stream_of(track: String) -> AudioStream:
	if track == "":
		return null
	if _streams.has(track):
		return _streams[track]
	var file := str(_spec(track).get("file", ""))
	var s: AudioStream = null
	if file != "" and ResourceLoader.exists(file):
		s = load(file)
		# 반복은 check_loop 가 겹쳐서 한다 (파일 자체 반복은 끈다)
		if s is AudioStreamMP3:
			(s as AudioStreamMP3).loop = false
		elif s is AudioStreamOggVorbis:
			(s as AudioStreamOggVorbis).loop = false
	_streams[track] = s
	return s


## 재생기 i 가 지금 무엇을 얼마나 크게 (테스트·점검용): {track, gain, target}
func voice(i: int) -> Dictionary:
	return {"track": _track_of[i], "gain": _gain[i], "target": _target[i]}


## 지금 곡을 내는 재생기 번호
func active_index() -> int:
	return _active


func _start(i: int, track: String, from_s: float, fade_s: float) -> void:
	var p := _players[i]
	p.stop()
	p.stream = stream_of(track)
	_track_of[i] = track
	_gain[i] = 0.0
	_target[i] = 1.0
	_fade_s[i] = fade_s
	_pos[i] = from_s
	_active = i
	p.volume_db = -80.0
	if p.stream != null:
		p.play(from_s)


func _spec(track: String) -> Dictionary:
	if track == "":
		return {}
	var d: Variant = AudioSettings.data().get("music", {}).get(track, {})
	return d if d is Dictionary else {}


func _mix(key: String, fallback: float) -> float:
	return float(AudioSettings.data().get("mix", {}).get(key, {}).get("value", fallback))
