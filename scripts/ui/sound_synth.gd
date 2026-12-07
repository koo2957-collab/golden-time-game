class_name SoundSynth
extends RefCounted
## 파일 없이 만드는 임시 소리 (2026-12-07 소리 1단계). data/audio/sounds.json 의 gen·params 로 AudioStreamWAV(16비트 모노)를 만든다.
## 실제 녹음(사이렌·무전기)·공개 소리 파일이 생기면 sounds.json 에서 file 로 바꾸고 이것은 쓰지 않는다.
##   siren       웨일 사이렌: low_hz ↔ high_hz 를 period_s 마다 오르내림, cycles 번 (반복 재생용 — 끝과 처음이 이어진다)
##   radio_chirp 송신 시작: 잡음 noise_s + 삑 beep_hz·beep_s
##   radio_tail  송신 끝: 줄어드는 잡음 noise_s
##   beeps       삑 반복: hz, on_s, off_s, count
##   pass_alarm  오르는 고음 반복: low_hz → high_hz 를 sweep_s 동안, count 번

const KINDS: Array[String] = ["siren", "radio_chirp", "radio_tail", "beeps", "pass_alarm"]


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
		_:
			push_error("SoundSynth: 모르는 소리 종류 %s" % kind)
			return null
	return to_wav(s, rate, loop)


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


static func _silence(dur: float, rate: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(dur * rate))
	return out


## 딸깍 소리가 나지 않게 처음과 끝 5ms 를 부드럽게
static func _edge(i: int, n: int, rate: int) -> float:
	var ramp := maxi(1, int(0.005 * rate))
	return minf(1.0, minf(float(i) / ramp, float(n - 1 - i) / ramp))
