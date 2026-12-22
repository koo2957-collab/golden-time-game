extends TestSuite
## 지휘관 명령 칸 (G3, 2026-11-14 결정): 보고·지원·안전·구역 네 묶음을 모두 펼쳐 한 번에 누른다.
## 데이터(data/commands.json commander_board)와 실행 코드(world.gd)가 맞는지 본다. 화면은 tests/ui_command_card.gd

const WORLD_SRC := "res://scripts/world.gd"


func test_board_has_four_groups() -> void:
	var groups := CommandCard.load_board()
	var labels: Array = groups.map(func(g: Dictionary) -> String: return str(g.label))
	assert_eq(labels, ["보고", "지원 요청", "안전·RIT", "현장 구역"], "네 묶음 순서")
	for g in groups:
		assert_true((g.get("items", []) as Array).size() >= 1, "%s 묶음에 명령이 있다" % g.label)
		for it: Dictionary in g.items:
			# 설명은 이름만으로 모를 때만, 짧게 개조식으로 (2026-12-20 사용자 결정 — 서술형 안내 줄이기)
			assert_true(str(it.get("label", "")) != "", "%s: 이름" % it.get("id", "?"))
			assert_true(str(it.get("hint", "")).length() <= 50, "%s: 설명은 50자 이하 (%d자)" % [it.get("id", "?"), str(it.get("hint", "")).length()])
			assert_true(not it.has("sub") and not it.has("key"), "%s: 2단 메뉴·단축키 없음" % it.id)


func test_board_ids_unique_and_complete() -> void:
	var ids := CommandCard.board_ids()
	var seen := {}
	for id in ids:
		assert_true(not seen.has(id), "명령 id 중복 없음: %s" % id)
		seen[id] = true
	# 예전 2단 메뉴에 있던 지휘관 명령이 모두 한 번에 누르는 단추로 있다 (선제지시만 뺐다)
	for id in ["declare", "update_report", "strategy", "all_clear", "transfer", "end",
			"support_more", "response_1", "org", "rit", "officer", "par", "withdraw_all", "evacuate",
			"zone_safe", "zone_casualty", "zone_line", "zone_post", "zone_forward"]:
		assert_true(seen.has(id), "명령 칸에 %s" % id)
	assert_true(not seen.has("preorder"), "선제지시는 명령 칸에 없다")


func test_every_board_command_is_handled() -> void:
	# 단추마다 world.gd 의 지휘관 명령 처리에 갈래가 있어야 한다 (눌러도 아무 일 없는 단추 방지)
	var src := FileAccess.get_file_as_string(WORLD_SRC)
	var from := src.find("func _commander_command")
	var body := src.substr(from, src.find("\nfunc ", from + 1) - from)
	assert_true(from >= 0 and body.length() > 0, "world.gd 에 지휘관 명령 처리")
	var ids := CommandCard.board_ids()
	for it in CommandCard.load_tools():
		ids.append(str(it.id))
	for id in ids:
		assert_true(body.contains("\"%s\":" % id), "world.gd 가 %s 를 처리한다" % id)


func test_empty_card_and_team_card() -> void:
	# 아무것도 안 고르면 빈 카드 (지휘관 판은 지휘관을 골랐을 때만 — test_commander_card_set)
	var card := CommandCard.new()
	assert_eq(card.set_name, "", "처음에는 세트 없음")
	assert_eq(card.slots().filter(func(s: Dictionary) -> bool: return not s.is_empty()).size(), 0, "빈 6칸")
	assert_eq(card.press("Q"), "", "세트 없이 Q → 실행할 것 없음")
	card.set_target("team")
	# 2026-11-26 사용자 결정: 분대 명령은 한 판 — 임무 Q W E R · 행동 A S D F · 편성 Z X C V (12칸)
	assert_eq(card.slots().filter(func(s: Dictionary) -> bool: return not s.is_empty()).size(), 12, "팀 12칸")
	var ids: Array[String] = []
	for s: Dictionary in card.slots():
		ids.append(str(s.id))
	# 2026-11-27: 나누기·합치기(Z), 한 명 보내기·복귀(C)는 한 칸을 같이 쓰고(지금 쓸 수 있는 쪽), X = 이동 · V = 대상 지시
	assert_eq(ids, ["search", "attack", "check_below", "watch", "exterior", "ppv", "standby", "withdraw", "split", "move", "detach", "target"] as Array[String], "칸 순서")
	card.enabled_fn = func(it: Dictionary) -> bool: return str(it.id) != "split" and str(it.id) != "detach"
	assert_eq([str(card.slots()[8].id), str(card.slots()[10].id)], ["merge", "recall"], "나누기·보내기를 못 쓰면 같은 칸에 합치기·복귀")
	assert_eq(card.press("Z"), "merge", "Z = 합치기 (나뉜 뒤)")
	card.enabled_fn = Callable()
	assert_eq(card.press("Q"), "search", "Q = 인명검색")
	assert_eq(card.press("D"), "", "D = 대기 — 실행 없이 하위 칸만 연다")
	assert_eq(card.parent, "standby", "대기 하위 칸이 열린다")
	card.back()
	assert_eq(card.press("Z"), "split", "Z = 나누기")


## 2026-12-12 사용자 결정: 지휘관을 고르면(` 키) 같은 4×3 칸에 지휘관 판. 윗줄 = 도착해서 하는 순서(SOP 101-2),
## F = 전원 철수(분대 판 F 철수와 같은 자리), 긴급 명령도 한 번에 (두 번 누르기 없음)
func test_commander_card_set() -> void:
	var card := CommandCard.new()
	card.set_target("commander")
	assert_eq(card.title(), "지휘관 명령", "판 이름")
	var ids: Array[String] = []
	for s: Dictionary in card.slots():
		ids.append(str(s.get("id", "")))
	assert_eq(ids, ["survey", "declare", "info", "strategy", "zone", "support_menu", "safety", "withdraw_all", "par", "evacuate", "wrapup", "to_post"] as Array[String], "칸 순서")
	assert_eq(card.press("F"), "withdraw_all", "F = 전원 철수 한 번에")
	assert_eq(card.press("X"), "evacuate", "X = 긴급탈출 한 번에")
	# 선언 뒤에는 W 칸이 상황 보완 보고
	card.enabled_fn = func(it: Dictionary) -> bool: return str(it.get("need", "")) != "undeclared"
	assert_eq(card.press("W"), "update_report", "선언 뒤 W = 상황 보완 보고")
	card.enabled_fn = Callable()
	assert_eq(card.press("A"), "", "A = 구역 묶음을 연다")
	assert_eq(card.press("Q"), "zone_post", "A ▸ Q = 지휘소")
	card.back()
	assert_eq(card.press("C"), "", "C = 마무리 묶음")
	assert_eq(card.press("E"), "end", "C ▸ E = 활동 종료")
	assert_eq(CommandCard.commander_key_of("rit"), "D ▸ Q", "아래 바 설명에 적는 글쇠")
	assert_eq(CommandCard.commander_key_of("par"), "Z", "한 칸 명령 글쇠")


func test_commander_card_covers_board() -> void:
	# 아래 바(마우스)의 지휘관 명령·확인 단추가 모두 지휘관 판에도 있다
	var on_card := {}
	for it: Dictionary in CommandCard.load_sets().get("commander", []):
		on_card[str(it.id)] = true
		for su: Dictionary in it.get("sub", []):
			on_card[str(su.id)] = true
	var ids := CommandCard.board_ids()
	for it in CommandCard.load_tools():
		ids.append(str(it.id))
	for id in ids:
		assert_true(on_card.has(id), "지휘관 판에 %s" % id)
	# 같은 줄의 같은 글쇠는 함께 쓸 수 없는 짝(declare·update_report)뿐
	var keys := {}
	for it: Dictionary in CommandCard.load_sets().get("commander", []):
		var k := str(it.key)
		if keys.has(k):
			assert_true([keys[k], str(it.id)] == ["declare", "update_report"], "글쇠 %s 겹침: %s·%s" % [k, keys[k], it.id])
		keys[k] = str(it.id)
	var src := FileAccess.get_file_as_string(WORLD_SRC)
	assert_true(src.contains("\"to_post\":"), "world.gd 가 지휘소로(to_post)를 처리한다")
	assert_true(src.contains("KEY_QUOTELEFT"), "` 키 = 지휘관 고르기")


## 명령 설명은 모두 짧게 (2026-12-20 사용자 결정: 서술형 안내를 개조식으로, 이름만 봐도 아는 것은 설명 없음)
func test_hints_short() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/commands.json"))
	var long: Array[String] = []
	var stack: Array = [data.sets, data.commander_board, data.commander_tools]
	while not stack.is_empty():
		var o: Variant = stack.pop_back()
		if o is Dictionary:
			if (o as Dictionary).has("hint") and str(o.hint).length() > 50:
				long.append(str(o.get("id", "?")))
			for v: Variant in (o as Dictionary).values():
				if v is Dictionary or v is Array:
					stack.append(v)
		elif o is Array:
			stack.append_array(o)
	assert_eq(long, [] as Array[String], "50자 넘는 명령 설명")
	for hint: String in SelectionController.MODE_HINTS.values():
		assert_true(hint.length() <= 60, "대상 고르기 안내 60자 이하: %s" % hint)

