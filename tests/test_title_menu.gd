extends TestSuite
## 첫 화면 (2026-12-11 사용자 결정): 제목 화면 → 훈련 고르기(건물 종류 탭·카드) → 시작,
## 개발용 시나리오 숨김, 이름 한 방식, 세부 설정 접힘, Esc 뒤로, 캠페인에서 고르면 그 카드

const TITLE_RE := "^(기본|주택|아파트|고층 아파트|다세대|상가|대형) [①-⑨] "


func _builtin() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s: Dictionary in ScenarioLoader.list():
		if str(s.source) == "기본":
			out.append(s)
	return out


func test_tabs_cover_every_scenario_once() -> void:
	var list := _builtin()
	var dev: Array = ScenarioGroups.config().dev
	var tabs := ScenarioGroups.tabs(list, false)
	assert_eq(tabs.map(func(t: Dictionary) -> String: return str(t.name)), ["기본", "주택", "아파트", "상가·시장", "대형 건물"], "건물 종류 탭 5개 (개발용을 숨기면 '추가' 탭 없음)")
	var seen := {}
	for t: Dictionary in tabs:
		for s: Dictionary in t.items:
			assert_true(not seen.has(s.id), "%s 는 한 탭에만" % s.id)
			seen[s.id] = true
	for s: Dictionary in list:
		assert_eq(seen.has(s.id), not (str(s.id) in dev), "%s %s" % [s.id, "숨김" if str(s.id) in dev else "보임"])
	var with_dev := ScenarioGroups.tabs(list, true)
	assert_eq(str(with_dev[-1].name), "추가", "교관 설정에서 켜면 개발용은 '추가' 탭에")
	assert_eq((with_dev[-1].items as Array).size(), dev.size(), "개발용 시나리오 모두")


func test_titles_one_style() -> void:
	var re := RegEx.create_from_string(TITLE_RE)
	var dev: Array = ScenarioGroups.config().dev
	for s: Dictionary in _builtin():
		if str(s.id) in dev:
			continue
		assert_true(re.search(str(s.title)) != null, "이름은 '종류 번호 …' 한 방식: %s" % s.title)
		assert_true(not str(s.title).contains("스테이지"), "개발 단계 이름(스테이지) 없음: %s" % s.title)


func test_card_text_helpers() -> void:
	assert_eq([ScenarioGroups.dots_text("입문"), ScenarioGroups.dots_text("중급"), ScenarioGroups.dots_text("상급")], ["●○○", "●●○", "●●●"], "난이도 점")
	assert_eq(ScenarioGroups.split_summary("평일 낮 불이 났습니다. 할머니가 안에 있습니다."), PackedStringArray(["평일 낮 불이 났습니다.", "할머니가 안에 있습니다."]), "요약 첫 문장 = 한 줄 요약")
	assert_eq(ScenarioGroups.split_summary("한 문장뿐"), PackedStringArray(["한 문장뿐", ""]), "문장이 하나면 나머지 없음")
	var missing := 0
	for s: Dictionary in _builtin():
		if not str(s.id) in ScenarioGroups.config().dev and ScenarioGroups.image_path(str(s.id)) == "":
			missing += 1
	assert_eq(missing, 0, "카드마다 외관 사진 (tools/shoot_scenario_cards.sh)")


func test_title_to_picker_to_start() -> void:
	var saved := [GameManager.mode, GameManager.difficulty, GameManager.realism, GameManager.crew_judgment]
	var root := (Engine.get_main_loop() as SceneTree).root
	var menu: ScenarioMenu = load("res://scenes/main/menu.tscn").instantiate()
	root.add_child(menu)
	menu.build()
	assert_eq([menu.page, menu.picker.visible], [ScenarioMenu.Page.TITLE, false], "처음은 제목 화면")
	menu.open_picker()
	assert_eq(menu.picker.visible, true, "훈련 시작 → 훈련 고르기")
	assert_eq(menu.picker._more.visible, false, "세부 설정은 접혀 있음")
	assert_true(menu.picker.select_id("sop214_2_night_upstairs"), "id 로 고르기")
	assert_eq(str(menu.picker.tabs[menu.picker.current_tab].name), "주택", "그 카드의 탭이 열림")
	var started: Array = []
	menu.start_requested.connect(func(p: String) -> void: started.append(p))
	menu.picker._mode_eval.button_pressed = true
	menu.picker.start()
	assert_eq(started.size(), 1, "시작 신호 한 번")
	assert_true(started.size() == 1 and str(started[0]).ends_with("sop214_2_night_upstairs.json"), "고른 시나리오 경로로 시작")
	assert_eq(GameManager.mode, "평가", "평가 스위치")
	# Esc → 제목 화면
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	menu.picker._unhandled_key_input(esc)
	assert_eq(menu.page, ScenarioMenu.Page.TITLE, "Esc 로 제목 화면")
	# 캠페인에서 고르면 그 카드가 있는 탭을 열고 고른다
	menu.select_id("stage3_1_market")
	assert_eq([menu.page, str(menu.picker.chosen.get("id", ""))], [ScenarioMenu.Page.PICKER, "stage3_1_market"], "캠페인 → 훈련 고르기의 그 카드")
	assert_eq(str(menu.picker.tabs[menu.picker.current_tab].name), "상가·시장", "상가·시장 탭")
	# 설정 화면 → Esc 뒤로
	menu.open_settings()
	assert_eq(menu.page, ScenarioMenu.Page.SETTINGS, "설정 화면")
	menu._unhandled_key_input(esc)
	assert_eq(menu.page, ScenarioMenu.Page.TITLE, "설정에서 Esc 로 제목 화면")
	root.remove_child(menu)
	menu.free()
	GameManager.mode = saved[0]
	GameManager.difficulty = saved[1]
	GameManager.realism = saved[2]
	GameManager.crew_judgment = saved[3]
