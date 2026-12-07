class_name TextLines
extends RefCounted
## 한 문장은 한 줄, 다음 문장은 아랫줄 (2026-12-07 사용자 결정 — 글이 이어 붙어 길고 읽기 어렵다).
## 문장 끝(. ? !) 뒤 빈칸을 줄바꿈으로 바꾼다. 숫자 사이 점(101-1.2, 2.5m)과 줄임표 안은 건드리지 않는다.
## 화면 글을 넣는 곳(카드·무전 자막·교육 힌트·디브리핑·출동 지령 등)에서 부른다.

static var _re: RegEx


## 문장마다 줄을 바꾼 글
static func split(text: String) -> String:
	if text.find(". ") < 0 and text.find("? ") < 0 and text.find("! ") < 0:
		return text
	if _re == null:
		_re = RegEx.new()
		# 앞이 점이 아닌 문장 끝 부호 + 빈칸 (… 와 "...": 점 여러 개는 그대로)
		_re.compile("(?<![.])([.?!])[ \\t]+(?=\\S)")
	return _re.sub(text, "$1\n", true)


## 줄마다 문장을 나누되, 나뉜 뒤 줄은 그 줄의 들여쓰기(와 "→ "·"• " 머리표 너비)만큼 들여 쓴다 (디브리핑 목록, 2026-12-08)
static func split_indented(text: String) -> String:
	var out: PackedStringArray = []
	for line in text.split("\n"):
		var s := split(line)
		if s == line:
			out.append(line)
			continue
		var ws := line.length() - line.lstrip(" ").length()
		var body := line.lstrip(" ")
		# 앞쪽 bbcode 꼬리표([color=..] 등)를 걷어 내고 머리표를 본다
		while body.begins_with("[") and body.find("]") > 0:
			body = body.substr(body.find("]") + 1)
		var extra := "  " if body.begins_with("→") or body.begins_with("•") else ""
		var parts := s.split("\n")
		out.append(parts[0])
		for k in range(1, parts.size()):
			out.append(" ".repeat(ws) + extra + parts[k])
	return "\n".join(out)
