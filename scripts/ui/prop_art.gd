class_name PropArt
extends RefCounted
## 바깥 소품 그림 (2026-12-12 사용자: Kenney 로 나무·가로등부터). Blender 로 구운 묶음(art/sprites/props_*, tools/blender/bake.py props)을
## 한 장의 텍스처로 모으고, 맨 위 왼쪽에 흰 칸을 둔다. 그래서 색만 칠하는 상자(도시 배경·둘레 집)와 소품 그림을
## 같은 삼각형 묶음 하나로, 뒤에서 앞 순서 그대로 그릴 수 있다 (그리기 호출이 늘지 않는다 — 사무용 PC).
## 무엇을 어디에 얼마나 두는지는 data/ui/props.json. 그림이 없거나 그림 사용을 끄면 ready() 가 false — 부르는 쪽은 예전 도형으로.

const PATH := "res://data/ui/props.json"
## 흰 칸 크기(px) — 밉맵을 몇 단계 줄여도 흰색이 남게 넉넉히
const WHITE_PX := 32

static var _data: Dictionary = {}
static var _built := false
static var _tex: Texture2D = null
static var _white_uv := Vector2.ZERO
## 이름 → {dirs, cells: [[Rect2 텍스처 안 px, Vector2 기준점에서 왼쪽 위까지(게임 확대 1 px)], …]}
static var _props: Dictionary = {}


static func cfg() -> Dictionary:
	if _data.is_empty():
		var d: Variant = JsonData.load_file(PATH)
		_data = d if d is Dictionary else {"_": 0}
	return _data


static func num(key: String, fallback := 0.0) -> float:
	var v: Variant = cfg().get(key, fallback)
	if v is Dictionary:
		v = (v as Dictionary).get("value", fallback)
	return float(v)


static func color(key: String, fallback := Color.WHITE) -> Color:
	var c: Dictionary = cfg().get("colors", {})
	return Color(str(c[key])) if c.has(key) else fallback


## 소품 그림을 쓸 수 있나
static func ready() -> bool:
	_build()
	return _tex != null


static func texture() -> Texture2D:
	_build()
	return _tex


## 색만 칠하는 삼각형에 줄 텍스처 좌표 (흰 칸 가운데)
static func white_uv() -> Vector2:
	_build()
	return _white_uv


static func has(name: String) -> bool:
	_build()
	return _props.has(name)


## 시험·다시 읽기용
static func reset() -> void:
	_data = {}
	_built = false
	_tex = null
	_props = {}


static func _build() -> void:
	if _built:
		return
	_built = true
	var list: Dictionary = cfg().get("sprites", {})
	var parts: Array = []  # [이름, 방향 수, [[Image 조각, 기준점 오프셋], …]]
	for name: String in list:
		var s := SpriteArt.get_set(str(list[name]))
		if s == null or not s.has("idle"):
			continue
		var cells: Array = []
		var k := 1.0 / s.scale
		for d in s.directions:
			var cell: Array = (s.anims.idle.cells as Dictionary).get("%d_0" % d, [])
			if cell.is_empty():
				continue
			var page: Image = s.pages[int(cell[0])].get_image()
			if page == null:
				continue
			if page.is_compressed():
				page.decompress()
			page.convert(Image.FORMAT_RGBA8)
			var piece := page.get_region(Rect2i(int(cell[1]), int(cell[2]), int(cell[3]), int(cell[4])))
			if k != 1.0:
				piece.resize(maxi(1, roundi(piece.get_width() * k)), maxi(1, roundi(piece.get_height() * k)), Image.INTERPOLATE_LANCZOS)
			cells.append([piece, Vector2(float(cell[5]), float(cell[6])) * k])
		if cells.size() == s.directions:
			parts.append([name, s.directions, cells])
	if parts.is_empty():
		return
	# 한 줄로 늘어놓는다 (흰 칸 다음부터). 조각 사이 2px 틈
	var w := WHITE_PX + 2
	var h := WHITE_PX
	for p: Array in parts:
		for c: Array in p[2]:
			w += (c[0] as Image).get_width() + 2
			h = maxi(h, (c[0] as Image).get_height())
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	img.fill_rect(Rect2i(0, 0, WHITE_PX, WHITE_PX), Color.WHITE)
	var x := WHITE_PX + 2
	for p: Array in parts:
		var out: Array = []
		for c: Array in p[2]:
			var piece: Image = c[0]
			img.blit_rect(piece, Rect2i(Vector2i.ZERO, piece.get_size()), Vector2i(x, 0))
			out.append([Rect2(x, 0, piece.get_width(), piece.get_height()), c[1]])
			x += piece.get_width() + 2
		_props[p[0]] = {"dirs": int(p[1]), "cells": out}
	img.generate_mipmaps()
	_tex = ImageTexture.create_from_image(img)
	_white_uv = Vector2(WHITE_PX * 0.5 / w, WHITE_PX * 0.5 / h)


## 소품 하나를 삼각형 묶음에 더한다. feet = 기준점(발밑)이 올 화면 좌표, dir = 칸 좌표 방향(4방향: 0 팔이 −y, 1 −x, 2 +y, 3 +x),
## turn = 외부 화면을 돌린 만큼, size = 추가 배율. pts·uvs·cols·idx 는 부르는 쪽 배열 (텍스처는 texture())
static func add(pts: PackedVector2Array, uvs: PackedVector2Array, cols: PackedColorArray, idx: PackedInt32Array,
		name: String, dir: int, turn: int, feet: Vector2, size := 1.0, modulate := Color.WHITE) -> bool:
	_build()
	if not _props.has(name):
		return false
	var p: Dictionary = _props[name]
	var n: int = p.dirs
	var cell: Array = p.cells[posmod(dir + turn * n / 4, n) if n > 1 else 0]
	var src: Rect2 = cell[0]
	var tl: Vector2 = feet + (cell[1] as Vector2) * size
	var sz := src.size * size
	var ts := Vector2(_tex.get_width(), _tex.get_height())
	var at := pts.size()
	pts.append_array(PackedVector2Array([tl, tl + Vector2(sz.x, 0), tl + sz, tl + Vector2(0, sz.y)]))
	uvs.append_array(PackedVector2Array([src.position / ts, Vector2(src.end.x, src.position.y) / ts, src.end / ts, Vector2(src.position.x, src.end.y) / ts]))
	cols.append_array(PackedColorArray([modulate, modulate, modulate, modulate]))
	idx.append_array(PackedInt32Array([at, at + 1, at + 2, at, at + 2, at + 3]))
	return true


## add 가 그릴 화면 사각형 (그림이 없으면 빈 사각형) — 다른 그림과 겹치는지 볼 때
static func screen_rect(name: String, dir: int, turn: int, feet: Vector2, size := 1.0) -> Rect2:
	_build()
	if not _props.has(name):
		return Rect2()
	var p: Dictionary = _props[name]
	var n: int = p.dirs
	var cell: Array = p.cells[posmod(dir + turn * n / 4, n) if n > 1 else 0]
	return Rect2(feet + (cell[1] as Vector2) * size, (cell[0] as Rect2).size * size)


## 색만 칠한 사각형 (흰 칸 텍스처 좌표) — 소품과 같은 묶음에 빛 번짐·등 머리를 넣을 때
static func add_color(pts: PackedVector2Array, uvs: PackedVector2Array, cols: PackedColorArray, idx: PackedInt32Array,
		a: Vector2, b: Vector2, c: Vector2, d: Vector2, color: Color) -> void:
	var w := white_uv()
	var at := pts.size()
	pts.append_array(PackedVector2Array([a, b, c, d]))
	uvs.append_array(PackedVector2Array([w, w, w, w]))
	cols.append_array(PackedColorArray([color, color, color, color]))
	idx.append_array(PackedInt32Array([at, at + 1, at + 2, at, at + 2, at + 3]))


## 소품 이름에 맞는 곱할 색
static func tint_of(name: String) -> Color:
	if name == "street_lamp":
		return color("lamp_tint")
	if name.begins_with("tree"):
		return color("tree_tint")
	return Color.WHITE


## 가로등 팔 방향 (칸 좌표, dir 0 −y, 1 −x, 2 +y, 3 +x)
static func arm_dir(dir: int) -> Vector2:
	return [Vector2(0, -1), Vector2(-1, 0), Vector2(0, 1), Vector2(1, 0)][posmod(dir, 4)]


## 잔디밭(park) 띠의 벤치·화단 자리 (2026-12-18 묶음 4): 긴 방향으로 [끝, 나무들…, 끝] 사이 빈 곳 가운데에
## park_extras 순서대로 번갈아. 빈 곳이 소품 길이 + 여유 × 2 보다 짧으면 건너뛴다. 늘 같은 자리 (지도 자료만 본다)
## 돌려주는 것: [{name, at (칸 좌표, 기준점), dir (0 = 칸 x 방향으로 길게, 1 = 칸 y 방향)}]
static func park_extras(item: Dictionary) -> Array:
	var out: Array = []
	var v: Variant = cfg().get("park_extras", {})
	var names: Array = (v as Dictionary).get("value", []) if v is Dictionary else []
	if names.is_empty():
		return out
	var lens: Variant = cfg().get("park_extra_len_cells", {})
	var len_of: Dictionary = (lens as Dictionary).get("value", {}) if lens is Dictionary else {}
	var margin := num("park_extra_margin_cells", 1.5)
	var rv: Variant = item.rect
	var r: Array = [rv.position.x, rv.position.y, rv.size.x, rv.size.y] if rv is Rect2i else rv
	var horizontal := int(r[2]) >= int(r[3])
	var start := float(r[0]) if horizontal else float(r[1])
	var end := start + (float(r[2]) if horizontal else float(r[3]))
	var mid := (float(r[1]) + float(r[3]) / 2.0) if horizontal else (float(r[0]) + float(r[2]) / 2.0)
	var stops: Array[float] = [start]
	for t: Array in item.get("trees", []):
		stops.append(float(t[0] if horizontal else t[1]) + 0.5)
	stops.append(end)
	stops.sort()
	var k := 0
	for i in stops.size() - 1:
		var name := str(names[k % names.size()])
		var need := float(len_of.get(name, 4)) + margin * 2.0
		if stops[i + 1] - stops[i] < need:
			continue
		var c := (stops[i] + stops[i + 1]) / 2.0
		out.append({"name": name, "at": Vector2(c, mid) if horizontal else Vector2(mid, c), "dir": 0 if horizontal else 1})
		k += 1
	return out


## 나무 종류 고르기: 자리마다 늘 같은 종류 (큰 나무·작은 나무 섞기)
static func tree_at(cell: Vector2) -> String:
	var small := num("small_tree_ratio", 0.35)
	return "tree_small" if absf(float(hash(Vector2i(cell)) % 1000)) / 1000.0 < small else "tree_large"
