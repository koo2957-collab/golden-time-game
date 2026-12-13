class_name SpriteArt
extends RefCounted
## 구운 그림(P15) 불러오기·그리기. 연결은 data/art.json, 아틀라스는 res://art/sprites (tools/import_sprites.gd).
## 그림이 없으면 null을 돌려주고, 부르는 쪽은 지금처럼 도형으로 그린다.
## 방향: 칸 좌표 각도 45° 단위 (0 = +x 화면 오른쪽 아래, 2 = +y 왼쪽 아래 …). 가구는 4방향(앞이 0 +y, 1 -x, 2 -y, 3 +x)

const ART_PATH := "res://data/art.json"

static var _config: Dictionary = {}
static var _loaded := false
static var _sets: Dictionary = {}  # id -> SpriteSet (없으면 null)
## 열화상 모드 (2026-12-09): 0 이상이면 그림을 그 열(0~1)의 표식 색으로 그린다 — 층 그림의 thermal_people 셰이더가 열화상 색으로 바꾼다.
## 층 그림이 _draw 동안만 켠다. 헬멧 띠는 그리지 않는다 (열화상에는 색 구분이 없다)
static var thermal_heat := -1.0
## 외부 화면을 돌린 만큼 (IsoProjection.turn, 2026-12-11): 그림 방향을 90°마다 8방향은 2칸, 4방향(가구)은 1칸 민다
static var view_turn := 0


class SpriteSet:
	extends RefCounted
	var id := ""
	var scale := 1.0
	var directions := 8
	var pages: Array[Texture2D] = []
	var anims: Dictionary = {}
	var meta: Dictionary = {}

	## 화면 방향을 돌린 만큼 그림 방향 번호를 민다
	func turned(dir: int) -> int:
		return posmod(dir + SpriteArt.view_turn * directions / 4, directions)

	func has(anim: String) -> bool:
		return anims.has(anim)

	## 관창 끝 위치: 그림 기준점(발밑)에서의 화면 px (게임 확대 1 기준). 구울 때 기록한 값(meta nozzle) — 없으면 fallback
	func nozzle_offset(anim: String, dir: int, frame: int, fallback: Vector2) -> Vector2:
		var table: Dictionary = meta.get("nozzle", {}).get(anim, {})
		var cell: Variant = table.get("%d_%d" % [turned(dir), posmod(frame, maxi(1, frames(anim)))])
		if cell is Array and cell.size() >= 2:
			return Vector2(float(cell[0]), float(cell[1])) / scale
		return fallback

	func frames(anim: String) -> int:
		return int(anims[anim].frames) if anims.has(anim) else 0

	## 헬멧 자리: 그림 기준점(발밑)에서의 화면 px 사각형 (게임 확대 1 기준). 헬멧만 따로 구운 층(stripe 칸)의 자리 —
	## 동작·방향·장마다 머리 위치가 다르다(낮은 자세·검색·방수). 없으면 빈 사각형
	func helmet_rect(anim: String, dir: int, frame: int) -> Rect2:
		var a: Dictionary = anims.get(anim, {})
		if a.is_empty():
			return Rect2()
		var key := "%d_%d" % [turned(dir), posmod(frame, maxi(1, int(a.frames)))]
		var sc: Array = a.get("stripe", {}).get(key, [])
		if sc.size() < 7:
			return Rect2()
		var k := 1.0 / scale
		return Rect2(Vector2(float(sc[5]), float(sc[6])) * k, Vector2(float(sc[3]), float(sc[4])) * k)

	## 여러 사람이 한 장면으로 구운 동작(문 개방 등)에서 이 사람이 서는 자리: 기준점(문틈)에서 보는 방향으로 fwd_m, 오른쪽으로 right_m.
	## 구울 때 적은 값(meta stand) — 없으면 빈 것
	func stand(anim: String) -> Dictionary:
		return meta.get("stand", {}).get(anim, {})

	## feet: 그림 기준점(발밑·차체 가운데)이 올 화면 좌표. size: 추가 배율(가구 늘리기 등).
	## helmet: 대원 헬멧 색 — 흰 헬멧만 따로 구운 층(묶음의 stripe 칸)에 곱해 덧그린다. 알파 0이면 몸 그림의 회색 헬멧 그대로
	func draw(ci: CanvasItem, anim: String, dir: int, frame: int, feet: Vector2, modulate := Color.WHITE,
			helmet := Color(0, 0, 0, 0), size := 1.0) -> bool:
		var a: Dictionary = anims.get(anim, {})
		if a.is_empty():
			return false
		var n := maxi(1, int(a.frames))
		var key := "%d_%d" % [turned(dir), posmod(frame, n)]
		var cell: Array = a.cells.get(key, [])
		if cell.is_empty():
			return false
		var k := size / scale
		if SpriteArt.thermal_heat >= 0.0:
			_blit(ci, cell, feet, k, Color(1.0, clampf(SpriteArt.thermal_heat, 0.0, 0.98) * 0.5, 1.0, modulate.a))
			return true
		_blit(ci, cell, feet, k, modulate)
		if helmet.a > 0.0:
			var sc: Array = a.stripe.get(key, [])
			if not sc.is_empty():
				_blit(ci, sc, feet, k, Color(helmet, helmet.a * modulate.a))
		return true

	## 헬멧 띠만 (2026-12-13 — 연기 속 대원을 테두리 셰이더 층에 그린 뒤 분대 헬멧 색을 그 위에 덧그린다)
	func draw_stripe(ci: CanvasItem, anim: String, dir: int, frame: int, feet: Vector2, helmet: Color, size := 1.0) -> bool:
		var a: Dictionary = anims.get(anim, {})
		if a.is_empty():
			return false
		var key := "%d_%d" % [turned(dir), posmod(frame, maxi(1, int(a.frames)))]
		var sc: Array = a.stripe.get(key, [])
		if sc.is_empty():
			return false
		_blit(ci, sc, feet, size / scale, helmet)
		return true

	## draw 와 같고, 화면 y 가 cut_y 보다 아래인 부분은 그리지 않는다 (창턱 아래 벽에 가린 다리 — 외관의 창가 사람)
	func draw_above(ci: CanvasItem, anim: String, dir: int, frame: int, feet: Vector2, cut_y: float, modulate := Color.WHITE,
			size := 1.0) -> bool:
		var a: Dictionary = anims.get(anim, {})
		if a.is_empty():
			return false
		var key := "%d_%d" % [turned(dir), posmod(frame, maxi(1, int(a.frames)))]
		var cell: Array = a.cells.get(key, [])
		if cell.is_empty():
			return false
		var k := size / scale
		var src := Rect2(float(cell[1]), float(cell[2]), float(cell[3]), float(cell[4]))
		var dst := Rect2(feet + Vector2(float(cell[5]), float(cell[6])) * k, src.size * k)
		if dst.position.y >= cut_y:
			return true
		if dst.end.y > cut_y:
			var keep := (cut_y - dst.position.y) / dst.size.y
			dst.size.y *= keep
			src.size.y *= keep
		ci.draw_texture_rect_region(pages[int(cell[0])], dst, src, modulate)
		return true

	func _blit(ci: CanvasItem, cell: Array, feet: Vector2, k: float, modulate: Color) -> void:
		var tex := pages[int(cell[0])]
		var src := Rect2(float(cell[1]), float(cell[2]), float(cell[3]), float(cell[4]))
		var dst := Rect2(feet + Vector2(float(cell[5]), float(cell[6])) * k, src.size * k)
		ci.draw_texture_rect_region(tex, dst, src, modulate)


static func config() -> Dictionary:
	if not _loaded:
		_loaded = true
		var d: Variant = JsonData.load_file(ART_PATH)
		_config = d if d is Dictionary else {}
	return _config


static func enabled() -> bool:
	return bool(config().get("enabled", false))


## 묶음 (없으면 null)
static func get_set(id: String) -> SpriteSet:
	if id == "" or not enabled():
		return null
	if _sets.has(id):
		return _sets[id]
	var s := _load(id)
	_sets[id] = s
	return s


static func _load(id: String) -> SpriteSet:
	var dir := str(config().get("dir", "res://art/sprites"))
	var path := "%s/%s.json" % [dir, id]
	if not FileAccess.file_exists(path):
		return null
	var meta: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not meta is Dictionary:
		return null
	var s := SpriteSet.new()
	s.id = id
	s.meta = meta
	s.scale = float(meta.get("scale", 1.0))
	s.directions = int(meta.get("directions", 8))
	s.anims = meta.get("anims", {})
	for p: String in meta.get("pages", []):
		var tex: Texture2D = null
		if ResourceLoader.exists(p):
			tex = load(p)
		else:
			# 아직 Godot이 가져오지 않은 그림 (새로 구운 직후 등)
			var img := Image.load_from_file(ProjectSettings.globalize_path(p))
			if img:
				tex = ImageTexture.create_from_image(img)
		if tex == null:
			return null
		s.pages.append(tex)
	return s


## 칸 좌표 방향 → 8방향 번호
static func dir8(v: Vector2) -> int:
	return posmod(roundi(atan2(v.y, v.x) / (PI / 4.0)), 8)


## 걷는 동작의 프레임을 걸은 거리로 (2026-11-30 사용자: 낮은 자세로 걷는 게 미끄러지듯 보였다 — 장이 시간으로만 넘어가
## 걸음 속도가 바뀌어도 발이 그대로 움직였다). art.json anim_speed_mps = 그 동작 그림이 fps 로 돌 때 맞는 걷는 속도(m/s).
## 그 속도로 걸으면 지금과 같은 빠르기, 느리게 걸으면 발도 느리게. 정해지지 않은 동작은 -1 (시간 기준 frame_at 을 쓴다)
static func frame_by_distance(anim: String, frames: int, dist_m: float, phase := 0.0) -> int:
	var speeds: Dictionary = config().get("anim_speed_mps", {})
	if frames <= 1 or not speeds.has(anim):
		return -1
	var fps := float(config().get("fps", {}).get(anim, 6.0))
	var mps := maxf(0.05, float(speeds[anim]))
	return int(floor(dist_m * fps / mps + phase)) % frames


## 동작 프레임 (화면 시간 기준, 동작마다 fps)
static func frame_at(anim: String, frames: int, phase := 0.0) -> int:
	if frames <= 1:
		return 0
	var fps := float(config().get("fps", {}).get(anim, 6.0))
	return int(floor(Time.get_ticks_msec() / 1000.0 * fps + phase)) % frames


static func vehicle_set(type: String) -> SpriteSet:
	return get_set(str(config().get("vehicles", {}).get(type, "")))


static func furniture_set(name: String) -> SpriteSet:
	var f: Dictionary = config().get("furniture", {})
	var names: Dictionary = f.get("names", {})
	if names.has(name):
		return get_set(str(names[name]))
	for kw: Array in f.get("keywords", []):
		if name.contains(str(kw[0])):
			return get_set(str(kw[1]))
	return null


## 대원 그림 묶음: 출동대 종류별 그림(data/art.json crew_by_type — 구급대 = 구급대원 그림)이 있으면 그것, 없으면 crew
static func crew_set(squad_type: String) -> SpriteSet:
	var by: Dictionary = config().get("crew_by_type", {})
	return get_set(str(by.get(squad_type, config().get("crew", ""))))


## 시민 그림 종류 (man·woman·grandma·child — data/art.json victims): 이름에 rules 의 낱말이 든 첫 종류, 없으면 default
static func victim_kind(label: String) -> String:
	var v: Dictionary = config().get("victims", {})
	for r: Array in v.get("rules", []):
		if label.contains(str(r[0])):
			return str(r[1])
	return str(v.get("default", "man"))


## 요구조자·주민 그림 묶음 (이름으로 종류를 고른다)
static func victim_set(label: String) -> SpriteSet:
	return citizen_set(victim_kind(label))


## 관계인 그림 묶음: 진술 장면 초상 키(grandma·man·woman·girl)가 있으면 그 종류, 없으면 이름으로
static func witness_set(portrait: String, name: String) -> SpriteSet:
	var by: Dictionary = config().get("victims", {}).get("portrait_kind", {})
	return citizen_set(str(by[portrait]) if by.has(portrait) else victim_kind(name))


## 그 종류의 시민 그림 묶음. 묶음에 없는 동작(아이의 업기·들것 등 — 2026-12-11 가안)은 borrow 종류의 묶음에서 빌려 한 묶음으로 합친다
static func citizen_set(kind: String) -> SpriteSet:
	var key := "citizen:" + kind
	if _sets.has(key):
		return _sets[key]
	var v: Dictionary = config().get("victims", {})
	var sets: Dictionary = v.get("sets", {})
	var base := get_set(str(sets.get(kind, "")))
	var lend := str(v.get("borrow", {}).get(kind, ""))
	var other := get_set(str(sets.get(lend, ""))) if lend != "" else null
	var out := base
	if base == null:
		out = other if other != null else get_set(str(sets.get(str(v.get("default", "man")), "")))
	elif other != null:
		out = _borrow(base, other)
	_sets[key] = out
	return out


## base 에 없는 동작을 other 에서 가져온 새 묶음 (쪽 그림은 이어 붙이고 칸의 쪽 번호를 민다). 그림 배율이 다르면 합치지 않는다
static func _borrow(base: SpriteSet, other: SpriteSet) -> SpriteSet:
	if not is_equal_approx(base.scale, other.scale) or base.directions != other.directions:
		return base
	var s := SpriteSet.new()
	s.id = base.id
	s.scale = base.scale
	s.directions = base.directions
	s.pages = base.pages.duplicate()
	s.pages.append_array(other.pages)
	s.anims = base.anims.duplicate()
	s.meta = base.meta.duplicate()
	var stand: Dictionary = (base.meta.get("stand", {}) as Dictionary).duplicate()
	var their_stand: Dictionary = other.meta.get("stand", {})
	var shift := base.pages.size()
	for anim: String in other.anims:
		if s.anims.has(anim):
			continue
		var a: Dictionary = (other.anims[anim] as Dictionary).duplicate(true)
		for table: String in ["cells", "stripe"]:
			var t: Dictionary = a.get(table, {})
			for k: String in t:
				var c: Array = t[k]
				c[0] = int(c[0]) + shift
		s.anims[anim] = a
		if their_stand.has(anim):
			stand[anim] = their_stand[anim]
	s.meta["stand"] = stand
	return s


## 헬멧 색: 출동대 종류(진압대·구조대·구급대 …)로만 정한다 (data/art.json helmet_color, 없으면 default)
static func helmet_color(squad_type: String) -> Color:
	var c: Dictionary = config().get("helmet_color", {})
	return Color(str(c.get(squad_type, c.get("default", "#3A3A3E"))))
