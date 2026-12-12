class_name GroundTexture
extends RefCounted
## 바깥 땅 무늬 (2026-12-12 사용자 결정 — 단색 땅이 휑했다). 그림 파일 없이 64px 반복 무늬를 코드로 한 번 만든다.
## 땅 색에 곱하므로 평균 밝기(base)가 1보다 조금 낮다. 수치는 data/ui/ground_pattern.json.
##   - noise: 이음매 없는 잡음(FastNoiseLite.get_seamless_image) + 밝은 잔점 (차도·마당)
##   - paving: 보도블록 줄눈 + 블록마다 조금 다른 밝기 (보도)
## 사진 무늬 (2026-12-12 사용자 결정: 실사 느낌): 종류에 photo 가 있고 tools/prep_surfaces.py 가 만든
## art/textures/ground_<종류>.png 가 있으면 그것을 쓴다 (사진의 밝기만 — 색은 땅 색이 정한다)

const PATH := "res://data/ui/ground_pattern.json"

static var _cfg: Dictionary = {}
static var _tex: Dictionary = {}  # 종류 -> ImageTexture


static func cfg() -> Dictionary:
	if _cfg.is_empty():
		var data: Variant = JsonData.load_file(PATH)
		_cfg = data if data is Dictionary else {}
	return _cfg


static func _value(key: String, fallback: Variant) -> Variant:
	var e: Variant = cfg().get(key, null)
	return e.value if e is Dictionary and (e as Dictionary).has("value") else fallback


## 땅 종류("road"·"ground"·"sidewalk")의 무늬가 몇 칸마다 되풀이되는가 (칸 0.5m)
static func repeat_cells(kind: String) -> float:
	var spec: Dictionary = _value(kind, {})
	var m := float(spec.get("repeat_m", 4.0))
	if spec.has("photo") and ResourceLoader.exists(photo_path(kind)):
		m = float(spec.photo.get("repeat_m", m))
	return maxf(0.5, m) / 0.5


static func photo_path(kind: String) -> String:
	return "res://art/textures/ground_%s.png" % kind


## 땅 종류의 무늬 (없는 종류면 null)
static func texture(kind: String) -> Texture2D:
	if _tex.has(kind):
		return _tex[kind]
	var spec: Variant = _value(kind, null)
	if not spec is Dictionary:
		return null
	if (spec as Dictionary).has("photo") and ResourceLoader.exists(photo_path(kind)):
		var src: Texture2D = load(photo_path(kind))
		var pimg := src.get_image() if src else null
		if pimg:
			if pimg.is_compressed():
				pimg.decompress()
			pimg.generate_mipmaps()
			var ptex := ImageTexture.create_from_image(pimg)
			_tex[kind] = ptex
			return ptex
	var size := int(_value("size_px", 64))
	var base := float(_value("base", 0.94))
	var img: Image
	if str(spec.get("kind", "noise")) == "paving":
		img = _paving(size, base, spec)
	else:
		img = _noise(size, base, spec, kind.hash())
	var tex := ImageTexture.create_from_image(img)
	_tex[kind] = tex
	return tex


static func _noise(size: int, base: float, spec: Dictionary, seed: int) -> Image:
	var n := FastNoiseLite.new()
	n.seed = seed
	n.frequency = float(spec.get("freq", 0.1))
	n.fractal_octaves = 2
	var src := n.get_seamless_image(size, size, false, false, 0.1, true)
	var amp := float(spec.get("amp", 0.06))
	var speck := float(spec.get("speck", 0.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	for y in size:
		for x in size:
			var v := base + (src.get_pixel(x, y).r - 0.5) * 2.0 * amp
			if speck > 0.0 and rng.randf() < speck:
				v += amp * 1.5
			v = clampf(v, 0.0, 1.0)
			img.set_pixel(x, y, Color(v, v, v))
	return img


static func _paving(size: int, base: float, spec: Dictionary) -> Image:
	var blocks := maxi(1, int(spec.get("blocks", 2)))
	var joint_px := int(spec.get("joint_px", 2))
	var joint := float(spec.get("joint", 0.8))
	var amp := float(spec.get("amp", 0.05))
	@warning_ignore("integer_division")
	var cell := size / blocks
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var shades: Array[float] = []
	for k in blocks * blocks:
		shades.append(base + rng.randf_range(-amp, amp))
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	for y in size:
		for x in size:
			var v: float
			if x % cell < joint_px or y % cell < joint_px:
				v = base * joint
			else:
				@warning_ignore("integer_division")
				v = shades[(y / cell) * blocks + x / cell]
			img.set_pixel(x, y, Color(v, v, v))
	return img
