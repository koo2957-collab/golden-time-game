extends TestSuite
## 한 문장은 한 줄 (2026-12-07 사용자 결정) — TextLines.split


func test_sentences_break_lines() -> void:
	assert_eq(TextLines.split("문을 엽니다. 안을 봅니다."), "문을 엽니다.\n안을 봅니다.", "문장마다 줄바꿈")
	assert_eq(TextLines.split("들어갈까요? 네! 갑니다"), "들어갈까요?\n네!\n갑니다", "물음표·느낌표")


func test_numbers_and_ellipsis_stay() -> void:
	assert_eq(TextLines.split("SOP 101-1.2 후착대 2.5m"), "SOP 101-1.2 후착대 2.5m", "숫자 사이 점은 그대로")
	assert_eq(TextLines.split("잠깐... 연기가"), "잠깐... 연기가", "줄임표는 그대로")
	assert_eq(TextLines.split("끝."), "끝.", "끝 문장은 그대로")


func test_split_indented_keeps_bullet_indent() -> void:
	var t := TextLines.split_indented("    → 화점실을 먼저 검색하세요. 단, 위치가 확실하면 예외입니다.\n짧은 줄")
	assert_eq(t, "    → 화점실을 먼저 검색하세요.\n      단, 위치가 확실하면 예외입니다.\n짧은 줄", "나뉜 줄은 머리표 너비만큼 들여 쓴다")
