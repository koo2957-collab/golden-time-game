extends TestSuite
## R12: 디브리핑 확장 — 인쇄용 보고서·CSV(기획안 8-1 ⑤), 리플레이 보기(명령 없이 기록대로)
## 2026-12-11: 부분별 카드 화면, 나가기 단추(메인 메뉴로·게임 종료), 대원 성장 없앰

const TMP := "user://test_r12"


func _finished_sim() -> SimWorld:
	var sim := SimWorld.from_scenario(DEV_SCENARIO_PATH)
	sim.step_ticks(50)
	sim.end_activity("test")
	return sim


func test_html_and_csv() -> void:
	var sim := _finished_sim()
	var report := Evaluator.evaluate(sim)
	var html := ReportExport.html(report)
	assert_true(html.contains("<html") and html.contains("5축 점수") and html.contains("판정 항목"), "인쇄용 HTML")
	assert_true(html.contains("window.print()"), "인쇄·PDF 버튼")
	var line := ReportExport.csv_line(report)
	assert_true(line.contains(str(report.grade)) and line.split(",").size() >= 11, "CSV 한 줄 (%s)" % line)
	DirAccess.make_dir_recursive_absolute(TMP)
	var path := ReportExport.save(report, TMP)
	assert_true(FileAccess.file_exists(path), "HTML 저장")
	ReportExport.save(report, TMP)
	var csv := FileAccess.get_file_as_string(TMP + "/" + ReportExport.CSV_NAME)
	assert_eq(csv.split("\n", false).size(), 3, "머리줄 + 두 판")
	for f in DirAccess.get_files_at(TMP):
		DirAccess.remove_absolute(TMP + "/" + f)


func test_view_only_replay_ignores_commands() -> void:
	var sim := SimWorld.from_scenario(DEV_SCENARIO_PATH)
	sim.view_only = true
	sim.issue(MoveCommand.new([0] as Array[int], Vector3i(20, 23, 1)))
	sim.step_ticks(2)
	assert_eq(sim.command_log.entries.size(), 0, "리플레이 보기는 플레이어 명령을 받지 않는다")
	sim.issue_replay(MoveCommand.new([0] as Array[int], Vector3i(20, 23, 1)))
	sim.step_ticks(2)
	assert_eq(sim.command_log.entries.size(), 1, "기록된 명령은 넣는다")


func _debrief() -> DebriefUi:
	var sim := _finished_sim()
	var report := Evaluator.evaluate(sim)
	var ui := DebriefUi.new()
	ui.show_report(report, "user://x.json")
	return ui


func test_debrief_sections() -> void:
	var ui := _debrief()
	assert_eq(ui.section_count(), 5, "요약 + 4단계")
	assert_eq(ui.section, 0, "처음에는 요약")
	assert_true(ui.section_text().contains("잘한 점") and ui.section_text().contains("고칠 점"), "요약: 잘한 점·고칠 점 카드")
	ui.show_section(3)
	assert_true(ui.section_text().contains("SOP"), "③ 원인: SOP 근거")
	for a: Dictionary in ui.report.axes:
		assert_true(ui.section_text().contains(str(a.name)), "③ 축 카드 %s" % a.name)
	ui.show_section(1)
	assert_true(ui.section_text().contains("학습 목표"), "① 계획")
	ui.show_section(2)
	assert_true(ui.section_text().contains("타임라인"), "② 실제")
	ui.show_section(4)
	assert_true(not ui.section_text().contains("대원 성장"), "대원 성장 줄 없음")
	ui.free()


func test_exit_buttons_fit_and_fire() -> void:
	var ui := _debrief()
	for id in ["replay", "view", "export", "restart", "menu", "quit"]:
		assert_true(ui.buttons.has(id), "단추 %s" % id)
	var w := float(ProjectSettings.get_setting("display/window/size/viewport_width")) - 2.0 * DebriefUi.num("margin")
	assert_true(ui.bar_min_width() <= w, "아래 단추 줄이 화면 안에 들어간다 (%.0f / %.0f)" % [ui.bar_min_width(), w])
	var got := {"menu": 0, "quit": 0}
	ui.menu_requested.connect(func() -> void: got.menu += 1)
	ui.quit_requested.connect(func() -> void: got.quit += 1)
	(ui.buttons.menu as Button).pressed.emit()
	assert_eq(got.menu, 1, "메인 메뉴로")
	(ui.buttons.quit as Button).pressed.emit()
	assert_true(ui.quit_confirm_visible(), "게임 종료는 확인 창부터")
	assert_eq(got.quit, 0, "확인 전에는 끝나지 않는다")
	ui.confirm_quit()
	assert_eq(got.quit, 1, "확인하면 종료")
	assert_true(not ui.quit_confirm_visible(), "확인 창 닫힘")
	ui.free()


func test_no_growth_in_report() -> void:
	var report := Evaluator.evaluate(_finished_sim())
	assert_true(not report.has("growth_lines"), "성장 기록 없음")
	assert_true(not ReportExport.html(report).contains("대원 성장"), "보고서에도 없음")
