extends TestSuite
## M7c-3: 캠페인 뼈대 (대원 개성은 2026-12-11 없앰)


func _e(id: String, grade: String) -> Dictionary:
	return {"scenario_id": id, "grade": grade}


func test_campaign_progress() -> void:
	var p := Campaign.progress([] as Array[Dictionary])
	assert_true(p.size() >= 4, "장 %d개" % p.size())
	assert_eq(p[0].status, Campaign.Status.OPEN, "처음에는 1장만 도전 가능")
	assert_eq(p[1].status, Campaign.Status.LOCKED, "2장 잠김")
	p = Campaign.progress([_e("tutorial_basics", "D"), _e("sop214_1_day_living", "D")] as Array[Dictionary])
	assert_eq(p[0].status, Campaign.Status.DONE, "튜토리얼은 끝내면 완료")
	assert_eq(p[1].status, Campaign.Status.OPEN, "2장은 C 미만이면 아직 도전 중")
	p = Campaign.progress([_e("tutorial_basics", "D"), _e("sop214_1_day_living", "D"), _e("sop214_1_day_living", "B")] as Array[Dictionary])
	assert_eq(p[1].grades.sop214_1_day_living, "B", "최고 등급")
	assert_eq(p[1].status, Campaign.Status.DONE, "B면 2장 완료")
	assert_eq(p[2].status, Campaign.Status.OPEN, "3장 열림")
	for ch: Dictionary in p:
		if ch.chapter.scenarios.is_empty():
			assert_eq(ch.status, Campaign.Status.SOON, "시나리오 없는 장은 준비 중")
	assert_eq(p.size(), 14, "14장 (기획안 스테이지 0~4-1 포함)")
	var ids := {}
	for s in ScenarioLoader.list():
		ids[str(s.id)] = true
	for ch: Dictionary in Campaign.chapters():
		for id in ch.scenarios:
			assert_true(ids.has(str(id)), "캠페인 시나리오 %s 존재" % id)
