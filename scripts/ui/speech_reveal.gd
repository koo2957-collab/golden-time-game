class_name SpeechReveal
extends RefCounted
## 말하는 것처럼 한 문장씩 나타나기 (2026-12-08 사용자 결정). 글(TextLines.split 으로 문장마다 줄을 나눈 것)을
## 한 글자씩 말하는 빠르기로 보이고, 문장(줄)이 끝나면 잠깐 쉰다. Label.visible_characters 만 바꾸므로 글 배치는 처음부터 그대로다.
## 먹물 장면(CardUi·DispatchUi·관계인 진술)이 쓴다. 시간은 실제 시간(UI) — 현장 시간이 멈춰 있어도 나온다. 값은 data/ui/speech.json

const PATH := "res://data/ui/speech.json"

static var _cps := 24.0
static var _pause := 0.35
static var _loaded := false

var label: Label
var _t := 0.0
var _total := 0.0


## 이 글자 칸에 새 글이 들어갔다: 처음부터 나오게 한다
func start(p_label: Label) -> void:
	_load()
	label = p_label
	# 글 배치는 다 보일 때 기준으로 (글자가 나오는 동안 아래 단추가 움직이지 않게)
	label.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	_t = 0.0
	_total = duration(label.text)
	label.visible_characters = 0 if _total > 0.0 else -1


## 매 프레임 (실제 시간 delta)
func step(delta: float) -> void:
	if label == null or done():
		return
	_t += delta
	label.visible_characters = -1 if _t >= _total else chars_at(label.text, _t)


## 바로 다 보이게 (누르거나 키를 쳤을 때)
func finish() -> void:
	_t = _total
	if label:
		label.visible_characters = -1


func done() -> bool:
	return label == null or label.visible_characters < 0


## t 초 뒤에 보일 글자 수 (줄바꿈 글자 포함)
static func chars_at(text: String, t: float) -> int:
	_load()
	var shown := 0
	var left := t
	var lines := text.split("\n")
	for i in lines.size():
		var n := lines[i].length()
		var need := n / _cps
		if left < need:
			return shown + int(left * _cps)
		shown += n
		left -= need
		if i < lines.size() - 1:
			shown += 1
			left -= _pause
			if left < 0.0:
				return shown
	return text.length()


## 글 전체가 다 나오는 데 걸리는 시간 (초)
static func duration(text: String) -> float:
	_load()
	if text == "":
		return 0.0
	var lines := text.split("\n")
	return float(text.length() - (lines.size() - 1)) / _cps + _pause * (lines.size() - 1)


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	var f := FileAccess.open(PATH, FileAccess.READ)
	if f == null:
		return
	var data: Variant = JSON.parse_string(f.get_as_text())
	if data is Dictionary:
		_cps = maxf(1.0, float(((data as Dictionary).get("chars_per_s", {}) as Dictionary).get("value", _cps)))
		_pause = maxf(0.0, float(((data as Dictionary).get("sentence_pause_s", {}) as Dictionary).get("value", _pause)))
