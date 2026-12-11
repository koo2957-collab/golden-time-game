extends TestSuite
## 외부 화면 90° 돌리기 (2026-12-11 사용자 결정): 투영 회전·되돌리기, 보이는 면, 지휘관이 모퉁이를 돌면 자동으로 맞추기


func test_projection_round_trip() -> void:
	var p := IsoProjection.new()
	p.pivot = Vector2(20, 15)
	for t in 4:
		p.turn = t
		for c: Vector2 in [Vector2(3.5, 7.25), Vector2(20, 15), Vector2(41.0, 2.5)]:
			var back := p.to_cell(p.to_screen(c))
			assert_true(back.distance_to(c) < 0.001, "방향 %d: 화면 ↔ 칸 (%s → %s)" % [t, c, back])
	p.turn = 0
	assert_eq(p.to_screen(Vector2(3, 4)), Vector2((3 - 4) * IsoProjection.HALF_W, 7 * IsoProjection.HALF_H), "기본 방향은 예전과 같다")


func test_front_faces_per_turn() -> void:
	var want := [["south", "east"], ["east", "north"], ["north", "west"], ["west", "south"]]
	for t in 4:
		for side: String in ViewTurn.SIDE_NORMAL:
			assert_eq(ViewTurn.is_front(t, ViewTurn.SIDE_NORMAL[side]), side in want[t], "방향 %d 에서 %s 면" % [t, side])
	assert_eq(ViewTurn.visible_faces({"A": "south", "B": "east", "C": "north", "D": "west"}, 0), "A·B면", "기본은 A·B면")
	assert_eq(ViewTurn.visible_faces({"A": "south", "B": "east", "C": "north", "D": "west"}, 2), "C·D면", "뒤로 돌리면 C·D면")


func test_side_and_snap() -> void:
	var rect := Rect2(10, 10, 20, 10)
	assert_eq(ViewTurn.side_of(rect, Vector2(20, 25), 2.0), "south", "남쪽")
	assert_eq(ViewTurn.side_of(rect, Vector2(20, 21), 2.0), "", "모서리 가까이는 아직 아님")
	assert_eq(ViewTurn.side_of(rect, Vector2(5, 15), 2.0), "west", "서쪽")
	assert_eq(ViewTurn.snap(0, "south"), 0, "보이는 쪽이면 그대로")
	assert_eq(ViewTurn.snap(0, "north"), 1, "북쪽으로 가면 한 번 돌린다")
	assert_eq(ViewTurn.snap(0, "west"), 3, "서쪽으로 가면 반대로 한 번")
	assert_eq(ViewTurn.snap(1, "west"), 2, "동·북이 보일 때 서쪽 → 북·서")


func test_north_needle() -> void:
	var n0 := ViewTurn.north_screen(0)
	assert_true(n0.x > 0.0 and n0.y < 0.0, "기본 방향에서 북쪽은 화면 오른쪽 위 (%s)" % n0)
	var n2 := ViewTurn.north_screen(2)
	assert_true(n2.distance_to(-n0) < 0.001, "뒤로 돌리면 반대")
