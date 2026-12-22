extends TestSuite
## 무전 장면 왼쪽으로 비켜 서기 (2026-12-22 사용자 결정 ③): 분대가 무전하면 장면이 가운데에서 뜨고, 잠깐 뒤 왼쪽 끝으로 미끄러지며
## 큰 초상을 접는다. 무전한 분대는 화면 가운데에 세운다. 분대가 아닌 무전(관계인·상황실)은 가운데 그대로

const HOUSE := "res://data/scenarios/sop214_1_day_living.json"
const SCREEN := Vector2(1920, 1080)


func _cards(sim: SimWorld) -> CardUi:
	var cards := CardUi.new()
	cards.setup(sim)
	cards.size = SCREEN
	return cards


func _card(uid: int, crew_id: int) -> CardSystem.Card:
	var c := CardSystem.Card.new()
	c.uid = uid
	c.crew_id = crew_id
	c.text = "임무 완료."
	c.options = [{"text": "다음", "grade": "최선"}]
	return c


## 내린 조 하나 (차에 탄 채 현장 밖이면 비켜 서지 않는다)
func _crew_on_foot(sim: SimWorld) -> Crew:
	var crew: Crew = sim.units.crews[0]
	crew.leader.aboard = false
	return crew


func _run(cards: CardUi, seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		cards._process(1.0 / 60.0)
		t += 1.0 / 60.0


func test_crew_radio_docks_left() -> void:
	var sim := SimWorld.from_scenario(HOUSE)
	var cards := _cards(sim)
	var crew := _crew_on_foot(sim)
	sim.cards.queue.assign([_card(901, crew.id)])
	cards._process(1.0 / 60.0)
	assert_true(cards.scene_open(), "장면이 뜬다")
	assert_true(cards.dock_amount() < 0.01, "처음에는 가운데")
	assert_true(absf(cards.dock_wait() - cards.dock_delay_s) < 0.05, "카메라는 비켜 설 때까지 기다린다")
	assert_true(absf(cards.focus_spot().x - SCREEN.x * 0.5) < 1.0, "분대는 화면 가운데에 세운다")
	_run(cards, cards.dock_delay_s + cards.dock_s + 0.1)
	assert_true(cards.dock_amount() > 0.99, "왼쪽으로 비켜 섰다")
	assert_true(cards._portrait.modulate.a < 0.01, "큰 초상은 접힌다")
	var box := cards._box.get_global_rect()
	assert_true(box.position.x < 120.0, "질문 칸이 왼쪽 끝 (x %.0f)" % box.position.x)
	assert_true(box.end.x < SCREEN.x * 0.5 - 95.0, "질문 칸이 가운데 분대(스포트라이트)를 가리지 않는다 (끝 %.0f)" % box.end.x)
	assert_true(absf(cards._panel.scale.x - 1.0) < 0.001, "글씨 크기는 그대로")
	# 다음 카드도 분대면 비켜 선 채로 바로 (기다리지 않는다)
	sim.cards.queue.assign([_card(902, crew.id)])
	cards._process(1.0 / 60.0)
	assert_true(cards.dock_amount() > 0.99 and cards.dock_wait() == 0.0, "이어지는 분대 무전은 비켜 선 채")
	cards.free()


func test_non_crew_radio_stays_center() -> void:
	var sim := SimWorld.from_scenario(HOUSE)
	var cards := _cards(sim)
	sim.cards.queue.assign([_card(903, -1)])
	_run(cards, 2.0)
	assert_true(cards.scene_open() and cards.dock_amount() < 0.01, "분대가 아닌 무전은 가운데 그대로")
	assert_true(cards._portrait.modulate.a > 0.99 or not cards._portrait.visible, "초상도 그대로")
	sim.cards.queue.clear()
	cards._process(1.0 / 60.0)
	assert_true(not cards.scene_open() and cards.dock_amount() == 0.0, "닫히면 처음으로")
	cards.free()
