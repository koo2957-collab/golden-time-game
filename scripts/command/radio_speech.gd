class_name RadioSpeech
extends RefCounted
## 무전은 말이다 (2026-12-08 사용자: 마침표 뒤에 글이 이어 나와 말이 아니라 글처럼 느껴진다).
## 보고 무전은 사건 기록 문장(SimEventLog.describe_text — "제목 — 내용 (덧붙임)")을 그대로 쓰므로,
## 무전으로 보낼 때 글에만 쓰는 기호를 말로 바꾼다. 짧은 무전체("진입 허가 요청.")는 그대로 둔다.
##   " — " → 문장 끊기(". ") · " (덧붙임)" → ", 덧붙임" · 낱말 사이 "·" · " → " → ", " · "이름: 내용" → "이름, 내용"
## 숫자 사이 점(101-1.2, 2.5m)·시각(14:20)·붙여 쓴 괄호("위험물(가스 등)")는 건드리지 않는다. 기록 화면의 글은 바꾸지 않는다.

static var _paren: RegEx
static var _dot: RegEx
static var _colon: RegEx


static func spoken(text: String) -> String:
	if _paren == null:
		_paren = RegEx.new()
		# 앞에 빈칸이 있는 괄호 (덧붙임)
		_paren.compile(" \\(([^()]*)\\)")
		_dot = RegEx.new()
		# 글자 사이 가운뎃점 (빈칸 없이 붙은 것)
		_dot.compile("(?<=\\S)·(?=\\S)")
		_colon = RegEx.new()
		# 이름표 쌍점 (뒤에 빈칸, 앞이 숫자가 아님 — 14:20 은 그대로)
		_colon.compile("(?<=[^0-9\\s]): ")
	var t := text.strip_edges()
	t = _paren.sub(t, ", $1", true)
	t = t.replace(" — ", ". ").replace(" – ", ". ").replace(" → ", ", ").replace(" · ", ", ")
	t = _dot.sub(t, ", ", true)
	t = _colon.sub(t, ", ", true)
	# 끊은 자리 정리: ", ." → "." · ". ," → "," · 마침표 겹침
	while t.contains(", .") or t.contains(". ,") or t.contains(".."):
		t = t.replace(", .", ".").replace(". ,", ",").replace("..", ".")
	t = t.replace(" .", ".").replace(",.", ".").strip_edges()
	if t.ends_with(","):
		t = t.trim_suffix(",") + "."
	return t
