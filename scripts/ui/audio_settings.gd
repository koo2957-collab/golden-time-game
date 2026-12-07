class_name AudioSettings
extends RefCounted
## 소리 음량 (user://audio.json, 2026-12-07 소리 1단계). 시작 화면의 '화면·소리 설정'에서 바꾼다.
## 음량 갈래(버스)는 data/audio/sounds.json buses — 전체(Master)·배경음악·효과음·무전·현장음. 값은 0~100(%), 0 이면 끔.
## 갈래는 실행할 때 AudioServer 에 만든다 (default_bus_layout 파일 없이).

const PATH := "user://audio.json"
const DATA := "res://data/audio/sounds.json"

static var _data: Dictionary = {}


## sounds.json 전체 (한 번 읽어 둔다)
static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = JsonData.load_file(DATA)
		_data = d if d is Dictionary else {}
	return _data


## 갈래 이름 목록 (Master 가 처음)
static func bus_names() -> Array[String]:
	var out: Array[String] = []
	for k: String in data().get("buses", {}):
		out.append(k)
	return out


## 갈래의 화면 이름 (예: Music → 배경음악)
static func bus_label(bus: String) -> String:
	return str(data().get("buses", {}).get(bus, {}).get("name", bus))


static func defaults() -> Dictionary:
	var out := {}
	for k: String in bus_names():
		out[k] = int(data().buses[k].default.value)
	return out


## 저장된 음량 (없거나 잘못된 값은 기본값)
static func load_settings() -> Dictionary:
	var out := defaults()
	if FileAccess.file_exists(PATH):
		var d: Variant = JsonData.load_file(PATH)
		if d is Dictionary:
			for k: String in out:
				if d.has(k):
					out[k] = clampi(int(d[k]), 0, 100)
	return out


static func save_settings(s: Dictionary) -> bool:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(s, "  "))
	return true


## 갈래가 없으면 만든다 (Master 아래에 붙인다)
static func ensure_buses() -> void:
	for k: String in bus_names():
		var i := AudioServer.get_bus_index(k)
		if i < 0:
			AudioServer.add_bus()
			i = AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, k)
			AudioServer.set_bus_send(i, "Master")
		_add_effects(i, k)


## 갈래 효과 (sounds.json bus_effects — 무전 갈래는 좁은 음역 + 약한 찌그러짐으로 무전기 소리). 이미 있으면 그대로
static func _add_effects(i: int, bus: String) -> void:
	var list: Variant = data().get("bus_effects", {}).get(bus, [])
	if not (list is Array) or AudioServer.get_bus_effect_count(i) > 0:
		return
	for e: Dictionary in list:
		var fx: AudioEffect = null
		match str(e.get("type", "")):
			"highpass":
				var h := AudioEffectHighPassFilter.new()
				h.cutoff_hz = float(e.get("cutoff_hz", 300.0))
				fx = h
			"lowpass":
				var l := AudioEffectLowPassFilter.new()
				l.cutoff_hz = float(e.get("cutoff_hz", 3400.0))
				fx = l
			"distortion":
				var d := AudioEffectDistortion.new()
				# lofi = 비트를 깎아 디지털 무전기처럼 거칠게 (2026-12-07)
				d.mode = AudioEffectDistortion.MODE_LOFI if str(e.get("mode", "")) == "lofi" else AudioEffectDistortion.MODE_OVERDRIVE
				d.drive = float(e.get("drive", 0.2))
				d.post_gain = float(e.get("post_gain_db", 0.0))
				fx = d
		if fx != null:
			AudioServer.add_bus_effect(i, fx)


## 0~100(%) → dB. 0 이면 끈다
static func percent_db(p: float) -> float:
	return linear_to_db(clampf(p, 0.0, 100.0) / 100.0) if p > 0.0 else -80.0


static func apply(s: Dictionary) -> void:
	ensure_buses()
	for k: String in s:
		var i := AudioServer.get_bus_index(k)
		if i < 0:
			continue
		AudioServer.set_bus_volume_db(i, percent_db(float(s[k])))
		AudioServer.set_bus_mute(i, float(s[k]) <= 0.0)
