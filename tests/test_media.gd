extends TestSuite
## 언론 브리핑 (SOP 110, 2026-12-08 B10): 지휘대장이 지휘권을 받은 뒤 큰 화재 스테이지에서 상황실이 기자 브리핑을 묻는다(MEDIA-01).
## 정답은 확인된 사실만·원인 확정 금지(110-2.1), 사상자·대원 이름 금지, 지휘를 멈추지 않는다(110-1.3)


func _media(sim: SimWorld) -> CardSystem.Card:
	for c in sim.cards.queue:
		if c.id == "MEDIA-01":
			return c
	return null


func _after_transfer(path: String) -> SimWorld:
	var sim := SimWorld.from_scenario(path)
	sim.events.add(sim.clock.tick, "command_transferred", {"crew": "지휘대장", "accuracy": 100})
	sim.step_ticks(2)
	return sim


func test_big_fire_asks_media_after_transfer() -> void:
	var sim := _after_transfer("res://data/scenarios/stage3_1_market.json")
	var card := _media(sim)
	assert_true(card != null, "시장 화재: 이양 뒤 언론 브리핑 카드")
	if card == null:
		return
	var best := card.options.filter(func(o) -> bool: return o.grade == "최선")
	assert_eq(best.size(), 1, "최선 하나")
	assert_true(str(best[0].text).contains("사실"), "확인된 사실만 (%s)" % best[0].text)


func test_small_fire_no_media() -> void:
	var sim := _after_transfer("res://data/scenarios/sop213_3_15f_day_low.json")
	assert_true(_media(sim) == null, "아파트 한 세대 화재(2-1)는 묻지 않는다")
