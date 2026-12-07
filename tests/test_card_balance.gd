extends TestSuite
## 질문 카드 선택지 균형 (2026-12-08): 정답(최선)이 늘 가장 길고 자세해서 글 길이만 보고 맞히던 문제를 막는다.
## 선택지 글자 수는 {이름} 자리를 뺀 길이로 센다. {next}처럼 자리만 있는 선택지(사건에서 채우는 글)는 빼고 본다.

const FILES := ["res://data/cards/cards.json", "res://data/cards/draft_sop201_209.json"]
## 한 카드 안에서 가장 긴 선택지 ÷ 가장 짧은 선택지의 한계
const MAX_RATIO := 1.6
## 최선 선택지가 혼자 가장 긴 카드의 비율 한계
const MAX_BEST_LONGEST := 0.4


static func _len(text: String) -> int:
	var re := RegEx.new()
	re.compile("\\{[^}]*\\}")
	return re.sub(text, "", true).length()


## 카드 기본 선택지와 변형(variants)마다의 선택지 묶음
static func _option_sets(card: Dictionary) -> Array:
	var sets: Array = []
	if card.has("options"):
		sets.append(card.options)
	for v: Variant in card.get("variants", []):
		if v is Dictionary and (v as Dictionary).has("options"):
			sets.append(v.options)
	return sets


static func _cards() -> Array:
	var out: Array = []
	for path: String in FILES:
		var data: Dictionary = JsonData.load_file(path)
		out.append_array(data.get("cards", []))
	return out


func test_option_lengths_similar() -> void:
	var cards := _cards()
	assert_true(cards.size() >= 60, "카드 두 파일 %d장" % cards.size())
	for card: Dictionary in cards:
		for opts: Array in _option_sets(card):
			var lens: Array[int] = []
			for o: Dictionary in opts:
				var n := _len(str(o.text))
				if n > 0:
					lens.append(n)
			if lens.size() < 2:
				continue
			var lo: int = lens.min()
			var hi: int = lens.max()
			assert_true(float(hi) <= MAX_RATIO * float(lo), "%s: 가장 긴 선택지 %d자 ≤ 가장 짧은 %d자 × %.1f" % [card.id, hi, lo, MAX_RATIO])


func test_best_not_usually_longest() -> void:
	var counted := 0
	var longest := 0
	var names: Array[String] = []
	for card: Dictionary in _cards():
		var opts: Array = card.get("options", [])
		var best := -1
		var other := -1
		for o: Dictionary in opts:
			var n := _len(str(o.text))
			if str(o.grade) == "최선":
				best = maxi(best, n)
			elif n > 0:
				other = maxi(other, n)
		if best <= 0 or other < 0:
			continue
		counted += 1
		if best > other:
			longest += 1
			names.append(str(card.id))
	assert_true(counted >= 50, "비교한 카드 %d장" % counted)
	assert_true(float(longest) <= MAX_BEST_LONGEST * float(counted), "최선이 가장 긴 카드 %d/%d장 (%s)" % [longest, counted, ", ".join(names)])
