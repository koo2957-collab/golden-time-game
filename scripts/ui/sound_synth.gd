class_name SoundSynth
extends RefCounted
## 파일 없이 만드는 임시 소리 (2026-12-07 소리 1단계). data/audio/sounds.json 의 gen·params 로 AudioStreamWAV(16비트 모노)를 만든다.
## 실제 녹음(사이렌·무전기)·공개 소리 파일이 생기면 sounds.json 에서 file 로 바꾸고 이것은 쓰지 않는다.
##   siren       웨일 사이렌: low_hz ↔ high_hz 를 period_s 마다 오르내림, cycles 번 (반복 재생용 — 끝과 처음이 이어진다)
##   radio_chirp 송신 시작: 잡음 noise_s + 삑 beep_hz·beep_s
##   radio_tail  송신 끝: 줄어드는 잡음 noise_s
##   beeps       삑 반복: hz, on_s, off_s, count
##   pass_alarm  오르는 고음 반복: low_hz → high_hz 를 sweep_s 동안, count 번
##   radio_static 무전 잡음 (반복 재생용, 2026-12-07 사용자: 무전 목소리에 잡음이 있어야 실제 무전 같다): 쉬— 하는 거른 잡음이
##               천천히 출렁이고(hiss_amp) 가끔 지직(crackle_rate·crackle_amp). 목소리 송신 동안 깐다
##   fire        불타는 소리 (반복 재생용, 2026-12-07): 낮게 우르릉거리는 바람 소리(거른 잡음이 천천히 출렁임) +
##               타닥타닥 튀는 소리(짧게 줄어드는 딸깍, 초당 crackle_rate 번). 끝과 처음을 겹쳐 이음매가 없다

const KINDS: Array[String] = ["siren", "radio_chirp", "radio_tail", "beeps", "pass_alarm", "fire", "radio_static", "whistle"]


static func make(kind: String, p: Dictionary, rate: int) -> AudioStreamWAV:
	var s := PackedFloat32Array()
	var loop := false
	match kind:
		"siren":
			s = _siren(p, rate)
			loop = true
		"radio_chirp":
			s = _noise(float(p.get("noise_s", 0.05)), rate, 0.6, false)
			s.append_array(_tone(float(p.get("beep_hz", 1250)), float(p.get("beep_s", 0.07)), rate, 0.5))
		"radio_tail":
			s = _noise(float(p.get("noise_s", 0.16)), rate, 0.5, true)
		"beeps":
			for i in int(p.get("count", 3)):
				s.append_array(_tone(float(p.get("hz", 1000)), float(p.get("on_s", 0.1)), rate, 0.55))
				s.append_array(_silence(float(p.get("off_s", 0.1)), rate))
		"pass_alarm":
			for i in int(p.get("count", 3)):
				s.append_array(_sweep(float(p.get("low_hz", 2000)), float(p.get("high_hz", 3200)), float(p.get("sweep_s", 0.35)), rate, 0.5))
				s.append_array(_silence(0.06, rate))
		"fire":
			s = _fire(p, rate)
			loop = true
		"whistle":
			s = _whistle(p, rate)
		"radio_static":
			s = _radio_static(p, rate)
			loop = true
		_:
			push_error("SoundSynth: 모르는 소리 종류 %s" % kind)
			return null
	return to_wav(s, rate, loop)


## 공기호흡기 경보 호루라기 (2026-12-11): 들숨 한 번 동안 높은 휘파람 — 숨이 세지며 커졌다 잦아들고,
## 떨림(warble)과 바람 소리(잡음)를 조금 섞는다
static func _whistle(p: Dictionary, rate: int) -> PackedFloat32Array:
	var dur := float(p.get("dur_s", 0.6))
	var hz := float(p.get("hz", 3300))
	var wob_hz := float(p.get("warble_hz", 22))
	var wob := float(p.get("warble_depth_hz", 90))
	var breath := float(p.get("breath_noise", 0.12))
	var n := int(dur * rate)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	var seed_noise := RandomNumberGenerator.new()
	seed_noise.seed = 7
	var prev := 0.0
	for i in n:
		var t := float(i) / rate
		var env := sin(PI * clampf(t / dur, 0.0, 1.0))
		env = env * env * (0.85 + 0.15 * sin(TAU * 3.0 * t))
		var f := hz + wob * sin(TAU * wob_hz * t) + 120.0 * (t / dur)
		phase = fmod(phase + TAU * f / rate, TAU)
		var tone := 0.55 * sin(phase) + 0.12 * sin(2.0 * phase)
		var noise := seed_noise.randf_range(-1.0, 1.0)
		prev = prev * 0.6 + noise * 0.4
		out[i] = (tone + breath * prev) * env * 0.8
	return out


## 실수 표본(-1..1) → 16비트 모노 AudioStreamWAV
static func to_wav(samples: PackedFloat32Array, rate: int, loop: bool) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = samples.size()
	return w


## 웨일 사이렌: 주파수가 사인 곡선으로 오르내린다. 소리는 사인 + 약한 3배음(뿔 같은 소리), 위상을 이어 붙여 끊김이 없다
static func _siren(p: Dictionary, rate: int) -> PackedFloat32Array:
	var lo := float(p.get("low_hz", 650))
	var hi := float(p.get("high_hz", 1500))
	var period := float(p.get("period_s", 3.0))
	var n := int(period * float(p.get("cycles", 2)) * rate)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / rate
		var f := lo + (hi - lo) * (0.5 - 0.5 * cos(TAU * t / period))
		phase = fmod(phase + TAU * f / rate, TAU)
		out[i] = 0.55 * sin(phase) + 0.15 * sin(3.0 * phase)
	return out


static func _tone(hz: float, dur: float, rate: int, amp: float) -> PackedFloat32Array:
	var n := int(dur * rate)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		out[i] = amp * sin(TAU * hz * i / rate) * _edge(i, n, rate)
	return out


static func _sweep(lo: float, hi: float, dur: float, rate: int, amp: float) -> PackedFloat32Array:
	var n := int(dur * rate)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in n:
		var f := lerpf(lo, hi, float(i) / maxf(1.0, n - 1))
		phase = fmod(phase + TAU * f / rate, TAU)
		out[i] = amp * sin(phase) * _edge(i, n, rate)
	return out


## 무전 잡음: 흰 잡음을 한 번 걸러 거칠게 (decay 면 점점 작게). 같은 소리가 나도록 씨앗을 고정한다
static func _noise(dur: float, rate: int, amp: float, decay: bool) -> PackedFloat32Array:
	var n := int(dur * rate)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 119
	var prev := 0.0
	for i in n:
		var x := rng.randf_range(-1.0, 1.0)
		prev = prev * 0.35 + x * 0.65
		var env := 1.0 - float(i) / n if decay else 1.0
		out[i] = amp * prev * env * _edge(i, n, rate)
	return out


## 불타는 소리: 우르릉(두 번 거른 갈색 잡음 × 느린 출렁임) + 타닥(무작위 자리의 짧은 딸깍 — 크기·길이·밝기가 제각각).
## 반복 이음매: fade_s 만큼 더 만들어 끝을 처음에 겹친다
static func _fire(p: Dictionary, rate: int) -> PackedFloat32Array:
	var n := int(float(p.get("dur_s", 4.0)) * rate)
	var f := int(float(p.get("fade_s", 0.3)) * rate)
	var total := n + f
	var raw := PackedFloat32Array()
	raw.resize(total)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(p.get("seed", 911))
	var roar := float(p.get("roar_amp", 0.45))
	var lp := clampf(float(p.get("roar_lowpass", 0.04)), 0.001, 1.0)
	var swell_hz := float(p.get("swell_hz", 0.7))
	var a1 := 0.0
	var a2 := 0.0
	for i in total:
		a1 += lp * (rng.randf_range(-1.0, 1.0) - a1)
		a2 += lp * (a1 - a2)
		var t := float(i) / rate
		var swell := 0.7 + 0.2 * sin(TAU * swell_hz * t) + 0.1 * sin(TAU * swell_hz * 2.3 * t + 1.7)
		raw[i] = a2 * roar * 6.0 * swell
	# 타닥: 짧은 잡음 터짐
	var count := int(float(p.get("crackle_rate", 12.0)) * total / rate)
	var camp := float(p.get("crackle_amp", 0.6))
	for k in count:
		var at := rng.randi_range(0, total - 1)
		var len := int(rng.randf_range(0.003, 0.025) * rate)
		var amp := camp * pow(rng.randf(), 2.0)
		var bright := rng.randf_range(0.3, 0.9)
		var prev := 0.0
		for j in len:
			if at + j >= total:
				break
			prev = prev * (1.0 - bright) + rng.randf_range(-1.0, 1.0) * bright
			raw[at + j] += prev * amp * exp(-5.0 * float(j) / len)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var v := raw[i]
		if i < f:
			var w := float(i) / f
			v = raw[i] * w + raw[n + i] * (1.0 - w)
		out[i] = clampf(v, -1.0, 1.0)
	return out


## 무전 잡음: 흰 잡음을 띠로 거르고(낮은 웅웅·높은 쉿을 덜어 무전기 쉬— 소리) 천천히 출렁이게, 가끔 지직.
## 반복 이음매는 불 소리처럼 끝을 처음에 겹친다
static func _radio_static(p: Dictionary, rate: int) -> PackedFloat32Array:
	var n := int(float(p.get("dur_s", 2.0)) * rate)
	var f := int(float(p.get("fade_s", 0.2)) * rate)
	var total := n + f
	var raw := PackedFloat32Array()
	raw.resize(total)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(p.get("seed", 47))
	var hiss := float(p.get("hiss_amp", 0.35))
	var lo := 0.0
	var hi := 0.0
	for i in total:
		var x := rng.randf_range(-1.0, 1.0)
		hi += 0.55 * (x - hi)
		lo += 0.06 * (hi - lo)
		var t := float(i) / rate
		var flutter := 0.75 + 0.25 * sin(TAU * 3.1 * t) * sin(TAU * 0.7 * t + 0.4)
		raw[i] = (hi - lo) * hiss * flutter
	var count := int(float(p.get("crackle_rate", 6.0)) * total / rate)
	var camp := float(p.get("crackle_amp", 0.5))
	for k in count:
		var at := rng.randi_range(0, total - 1)
		var len := int(rng.randf_range(0.004, 0.04) * rate)
		var amp := camp * rng.randf_range(0.3, 1.0)
		for j in len:
			if at + j >= total:
				break
			raw[at + j] += rng.randf_range(-1.0, 1.0) * amp * (1.0 - float(j) / len)
	return _loop_join(raw, n, f)


## 반복 이음매: total(= n + f) 표본에서 끝 f 를 처음 f 에 겹쳐 n 표본으로
static func _loop_join(raw: PackedFloat32Array, n: int, f: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var v := raw[i]
		if i < f:
			var w := float(i) / f
			v = raw[i] * w + raw[n + i] * (1.0 - w)
		out[i] = clampf(v, -1.0, 1.0)
	return out


static func _silence(dur: float, rate: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(dur * rate))
	return out


## 딸깍 소리가 나지 않게 처음과 끝 5ms 를 부드럽게
static func _edge(i: int, n: int, rate: int) -> float:
	var ramp := maxi(1, int(0.005 * rate))
	return minf(1.0, minf(float(i) / ramp, float(n - 1 - i) / ramp))
