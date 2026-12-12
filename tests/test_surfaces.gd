extends TestSuite
## 외장재 사진 텍스처 (2026-12-12 사용자 결정: 실사 느낌, ambientCG CC0) — SurfaceArt 가 tools/prep_surfaces.py 의
## 한 장(흰 칸 + 재질 칸)을 쓰고, 면을 그림 한 장 크기로 잘라 붙인다. 화재 건물 벽·지붕(FloorLayer)과 둘레 집 벽(SurroundDraw).


func test_atlas_has_material_tiles() -> void:
	SurfaceArt.reset()
	assert_true(SurfaceArt.ready(), "텍스처를 읽었다")
	var facades: Dictionary = JsonData.load_file(FacadeSkin.PATH)
	assert_true((facades.get("textures", {}) as Dictionary).has("source"), "텍스처 출처")
	for mat: String in facades.materials:
		var m: Dictionary = facades.materials[mat]
		if m.has("texture"):
			assert_true(SurfaceArt.has("wall:" + mat), "%s 벽 칸" % mat)
			assert_eq(SurfaceArt.tile_m("wall:" + mat), float(m.texture.tile_m), "%s 벽 한 장 길이" % mat)
		if m.has("roof_texture"):
			assert_true(SurfaceArt.has("roof:" + mat), "%s 지붕 칸" % mat)
	assert_true(SurfaceArt.has("surround:0"), "둘레 집 칸")
	var img := SurfaceArt.texture().get_image()
	var w := SurfaceArt.white_uv()
	assert_true(img.get_pixel(int(w.x * img.get_width()), int(w.y * img.get_height())).is_equal_approx(Color.WHITE), "흰 칸")


## 면을 그림 한 장(tile_m) 경계에서 자른다: 2.5장 × 1m 벽 → 0~1·1~2·2~2.5장 세 조각, 텍스처 좌표는 그 칸 안
func test_plane_is_cut_at_tile_edges() -> void:
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var name := "wall:brick"
	var tm := SurfaceArt.tile_m(name)
	assert_true(SurfaceArt.add_plane(pts, uvs, cols, idx, name, Vector2.ZERO, Vector2(10, 0), Vector2(0, 10), 0.0, tm * 2.5, -1.0, 0.0, Color.WHITE), "그렸다")
	assert_eq(idx.size() / 6, 3, "가로 3조각 × 세로 1조각 (높이 -1~0 은 한 장 안)")
	var xs: Array[float] = []
	for p: Vector2 in pts:
		if not xs.has(p.x):
			xs.append(p.x)
	for x: float in [0.0, tm * 10.0, tm * 20.0, tm * 25.0]:
		assert_true(xs.has(x), "자른 자리 %s (%s)" % [x, xs])
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for uv: Vector2 in uvs:
		lo = lo.min(uv)
		hi = hi.max(uv)
	assert_true(lo.x > SurfaceArt.white_uv().x and hi.x < 1.0 and hi.y < 1.0, "텍스처 좌표는 벽돌 칸 안 %s~%s" % [lo, hi])
	assert_true(not SurfaceArt.add_plane(pts, uvs, cols, idx, "없는 칸", Vector2.ZERO, Vector2.ONE, Vector2.ONE, 0, 1, 0, 1, Color.WHITE), "없는 이름")


## 둘레 집은 벽만 사진 텍스처, 모든 꼭짓점에 텍스처 좌표 (색만 칠한 창·지붕은 흰 칸)
func test_surround_walls_are_textured() -> void:
	var b := BuildingData.from_file("res://data/buildings/house_2f.json")
	var houses := 0
	for ch: Dictionary in SurroundDraw.chunks(b, IsoProjection.new(), true):
		var m: SurroundDraw.Tris = ch.mesh
		assert_eq(m.uvs.size(), m.pts.size(), "꼭짓점마다 텍스처 좌표")
		if ch.item.kind == "house":
			houses += 1
			assert_true(m.textured, "집 벽은 사진 텍스처")
		elif ch.item.kind == "fence":
			assert_true(not m.textured, "담장은 색 그대로")
	assert_true(houses > 0, "둘레 집 조각 %d" % houses)


## 땅 (2단계): 현장 지도 차도·마당·보도는 사진 밝기 무늬(GroundTexture — 색은 땅 색), 되풀이 길이는 photo.repeat_m.
## 잔디밭·주차장은 SurfaceArt 칸, 도시 배경 땅도 같은 무늬로 먼저 깐다 (지도 경계에서 이어지게)
func test_ground_photos() -> void:
	var gp: Dictionary = JsonData.load_file(GroundTexture.PATH)
	assert_true((gp.get("photo_note", {}) as Dictionary).has("source"), "땅 사진 출처")
	for kind: String in ["road", "ground", "sidewalk"]:
		var photo: Dictionary = gp[kind].value.photo
		assert_true(ResourceLoader.exists(GroundTexture.photo_path(kind)), "%s 사진 무늬 파일" % kind)
		var tex := GroundTexture.texture(kind)
		assert_true(tex != null and tex.get_width() > 64, "%s 는 사진 무늬 (%s)" % [kind, tex.get_width() if tex else 0])
		assert_eq(GroundTexture.repeat_cells(kind), float(photo.repeat_m) / 0.5, "%s 되풀이 칸" % kind)
	for name: String in ["ground:lawn", "ground:parking"]:
		assert_true(SurfaceArt.has(name), name)
	var sim := SimWorld.from_scenario("res://data/scenarios/sop214_1_day_living.json")
	var city := CityMassView.new()
	city.setup(sim.building, IsoProjection.new(), 3, sim)
	var kinds: Array = city._ground.map(func(g: Dictionary) -> String: return g.kind)
	assert_eq(kinds.slice(0, 2), ["road", "sidewalk"], "도시 땅: 길 → 블록 바닥 순서 (%s)" % [kinds])
	assert_true(kinds.size() <= 8, "땅 그리기 몇 번 (%d)" % kinds.size())
	for g: Dictionary in city._ground:
		assert_eq((g.uvs as PackedVector2Array).size(), (g.points as PackedVector2Array).size(), "무늬 좌표")
	city.free()
