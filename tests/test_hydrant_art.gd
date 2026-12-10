extends TestSuite
## 지상식 소화전 그림 (2026-12-10 사용자: 빨간 상자 대신 블렌더로 만든 소화전 — tools/blender/build_hydrant.py)


## 구운 소화전 묶음이 있고 8방향 모두 그림이 있다
func test_hydrant_set_has_all_directions() -> void:
	var cfg: Dictionary = SpriteArt.config().get("hydrant_art", {})
	assert_true(str(cfg.get("set", "")) != "", "art.json hydrant_art.set 이 있다")
	var art := SpriteArt.get_set(str(cfg.get("set", "")))
	assert_true(art != null, "소화전 그림 묶음을 읽는다")
	if art == null:
		return
	assert_eq(art.frames("placed"), 1, "놓인 소화전은 1장")
	for k in 8:
		var cell: Array = art.anims["placed"].cells.get("%d_0" % k, [])
		assert_true(not cell.is_empty(), "방향 %d 그림이 있다" % k)


## 명판(앞)이 카메라 쪽을 본다 — 방수구 2개가 좌우로 보인다
func test_hydrant_faces_camera() -> void:
	var cfg: Dictionary = SpriteArt.config().get("hydrant_art", {})
	var f: Array = cfg.get("face", [])
	assert_eq(f.size(), 2, "face = 칸 방향 [x, y]")
	assert_eq(SpriteArt.dir8(Vector2(float(f[0]), float(f[1]))), 1, "카메라 쪽(+x, +y) = 방향 1")

