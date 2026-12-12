class_name SurfaceArt
extends RefCounted
## 외장재 사진 텍스처 (2026-12-12 사용자 결정: 실사 느낌, ambientCG CC0). tools/prep_surfaces.py 가 만든
## art/textures/surfaces.png 한 장(맨 앞 흰 칸 + 재질 칸)을 쓴다. 텍스처 반복(repeat) 없이 면을 그림 한 장 크기(tile_m)로
## 잘라 칸마다 붙이므로, 다른 그림과 같은 캔버스에서 그리기 순서 그대로 그릴 수 있다. 칸 이름은 "wall:<재질>"·"roof:<재질>".
## 그림이 없으면 ready() 가 false — 부르는 쪽은 예전 색·무늬 선으로.

const PNG := "res://art/textures/surfaces.png"
const META := "res://art/textures/surfaces.json"

static var _built := false
static var _tex: Texture2D = null
static var _white_uv := Vector2.ZERO
## 이름 → {uv: Rect2 (0~1), tile_m: float}
static var _entries: Dictionary = {}


static func ready() -> bool:
	_build()
	return _tex != null


static func texture() -> Texture2D:
	_build()
	return _tex


static func white_uv() -> Vector2:
	_build()
	return _white_uv


static func has(name: String) -> bool:
	_build()
	return _entries.has(name)


static func tile_m(name: String) -> float:
	_build()
	return float(_entries[name].tile_m) if _entries.has(name) else 0.0


static func reset() -> void:
	_built = false
	_tex = null
	_entries = {}


static func _build() -> void:
	if _built:
		return
	_built = true
	if not ResourceLoader.exists(PNG):
		return
	var meta: Variant = JsonData.load_file(META)
	if not meta is Dictionary:
		return
	var src: Texture2D = load(PNG)
	var img := src.get_image() if src else null
	if img == null:
		return
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	img.generate_mipmaps()
	_tex = ImageTexture.create_from_image(img)
	var ts := Vector2(img.get_width(), img.get_height())
	var w: Array = meta.get("white", [0, 0, 1, 1])
	_white_uv = (Vector2(float(w[0]), float(w[1])) + Vector2(float(w[2]), float(w[3])) * 0.5) / ts
	var entries: Dictionary = meta.get("entries", {})
	for name: String in entries:
		var r: Array = entries[name].rect
		_entries[name] = {"uv": Rect2(Vector2(float(r[0]), float(r[1])) / ts, Vector2(float(r[2]), float(r[3])) / ts),
			"tile_m": float(entries[name].tile_m)}


## 평평한 면 하나를 그림 칸 크기로 잘라 삼각형 묶음에 더한다.
## 면 위의 점 (s, t) (m) 의 화면 위치 = origin + ds * s + dt * t (등각 투영에서 평면은 이렇게 1차식).
## 그림의 가로 = s, 세로 = t (벽이면 t = -높이: 그림 위쪽이 위로). s0~s1 × t0~t1 을 그린다. tint = 곱할 색 (면 음영)
static func add_plane(pts: PackedVector2Array, uvs: PackedVector2Array, cols: PackedColorArray, idx: PackedInt32Array,
		name: String, origin: Vector2, ds: Vector2, dt: Vector2, s0: float, s1: float, t0: float, t1: float, tint: Color) -> bool:
	_build()
	if not _entries.has(name) or s1 <= s0 or t1 <= t0:
		return false
	var e: Dictionary = _entries[name]
	var tm: float = e.tile_m
	var uv: Rect2 = e.uv
	var s := s0
	while s < s1 - 0.0001:
		var ks := floorf(s / tm + 0.0001)
		var s_end := minf(s1, (ks + 1.0) * tm)
		var u0 := s / tm - ks
		var u1 := s_end / tm - ks
		var t := t0
		while t < t1 - 0.0001:
			var kt := floorf(t / tm + 0.0001)
			var t_end := minf(t1, (kt + 1.0) * tm)
			var v0 := t / tm - kt
			var v1 := t_end / tm - kt
			var at := pts.size()
			pts.append_array(PackedVector2Array([origin + ds * s + dt * t, origin + ds * s_end + dt * t,
				origin + ds * s_end + dt * t_end, origin + ds * s + dt * t_end]))
			uvs.append_array(PackedVector2Array([uv.position + uv.size * Vector2(u0, v0), uv.position + uv.size * Vector2(u1, v0),
				uv.position + uv.size * Vector2(u1, v1), uv.position + uv.size * Vector2(u0, v1)]))
			cols.append_array(PackedColorArray([tint, tint, tint, tint]))
			idx.append_array(PackedInt32Array([at, at + 1, at + 2, at, at + 2, at + 3]))
			t = t_end
		s = s_end
	return true


## 벽 한 면: 칸 좌표의 바닥 선분 p0 → p1 위에 높이 h0~h1. along0 = p0 의 면 따라가는 값(칸) — 이웃 칸과 무늬가 이어지게 절대 좌표로
static func add_wall(pts: PackedVector2Array, uvs: PackedVector2Array, cols: PackedColorArray, idx: PackedInt32Array,
		name: String, proj: IsoProjection, p0: Vector2, p1: Vector2, along0: float, cell_m: float, h0: float, h1: float, tint: Color) -> bool:
	var len_cells := p0.distance_to(p1)
	if len_cells <= 0.0:
		return false
	var a := proj.to_screen(p0, 0.0)
	var b := proj.to_screen(p1, 0.0)
	var ds := (b - a) / (len_cells * cell_m)
	var dt := Vector2(0.0, IsoProjection.PX_PER_M)
	var s0 := along0 * cell_m
	return add_plane(pts, uvs, cols, idx, name, a - ds * s0, ds, dt, s0, s0 + len_cells * cell_m, -h1, -h0, tint)


## 바닥·지붕 (칸 좌표 사각형 r, 높이 h). 무늬는 세계 좌표에 붙는다
static func add_floor(pts: PackedVector2Array, uvs: PackedVector2Array, cols: PackedColorArray, idx: PackedInt32Array,
		name: String, proj: IsoProjection, r: Rect2, cell_m: float, h: float, tint: Color) -> bool:
	var o := proj.to_screen(Vector2.ZERO, h)
	var ds := (proj.to_screen(Vector2(1, 0), h) - o) / cell_m
	var dt := (proj.to_screen(Vector2(0, 1), h) - o) / cell_m
	return add_plane(pts, uvs, cols, idx, name, o, ds, dt, r.position.x * cell_m, r.end.x * cell_m, r.position.y * cell_m, r.end.y * cell_m, tint)
