class_name Onlookers
extends RefCounted
## 구경꾼 (2026-12-18 사용자 결정 — 묶음 4, 그림만): 통제선 밖 보도에 몰려 서서 불난 건물을 바라보는 시민.
## 시뮬레이션에는 없다 — 막지도, 다치지도, 평가에 들어가지도 않는다 (규칙은 나중에 따로 정한다).
## 자리: 1층 보도 칸 가운데 건물 바닥 둘레에서 min_dist_m ~ max_dist_m 사이(통제선 밖), 현장지휘소·구급 같은 구역·
## 가로등·소화전 곁이 아닌 곳, 건물과의 사이에 차도가 있는 길 건너 보도. 건물에 가장 가까운 그런 곳에 groups 무리로 모여 spacing_m 씩 띄워 count 명 — 통제선 바로 밖에 몰려 선 모습.
## 같은 지도면 늘 같은 자리·같은 사람 (지도 자료만 본다). 수치는 data/ui/onlookers.json

const PATH := "res://data/ui/onlookers.json"

static var _data: Dictionary = {}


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


## 구경꾼 목록 [{pos: 칸 좌표(칸 가운데), kind: 시민 종류, dir: 8방향(건물 쪽), phase: 숨쉬기 어긋남}]
## footprint = 1층 건물 바닥 사각형 (칸)
static func place(b: BuildingData, footprint: Rect2i) -> Array:
	var out: Array = []
	var count := int(num("count", 0))
	if count <= 0 or footprint.size == Vector2i.ZERO:
		return out
	var cell_m := b.cell_size_m
	var lo := num("min_dist_m", 15.0) / cell_m
	var hi := num("max_dist_m", 40.0) / cell_m
	var keep := num("keep_clear_m", 1.5) / cell_m
	var spacing := num("spacing_m", 1.0) / cell_m
	var lv: int = b.levels()[0]
	var avoid: Array[Rect2] = []
	for it: Dictionary in b.surroundings:
		var r: Rect2i = it.rect
		if it.kind == "zone":
			avoid.append(Rect2(r).grow(keep))
		elif it.kind == "lamp":
			avoid.append(Rect2(r).grow(1.0))
	for h in b.hydrants:
		avoid.append(Rect2(Vector2(h), Vector2.ONE).grow(keep))
	var fp := Rect2(footprint)
	var center := fp.get_center()
	var cands: Array = []
	for y in b.height:
		for x in b.width:
			if b.cell(lv, x, y) != BuildingData.Cell.SIDEWALK:
				continue
			var p := Vector2(x + 0.5, y + 0.5)
			var d := _rect_dist(fp, p)
			if d < lo or d > hi:
				continue
			# 길 건너에서만 본다 — 건물과의 사이에 차도가 없으면 소방차가 서는 앞마당·옆 보도이므로 뺀다
			var blocked := not _road_between(b, lv, p, fp)
			for a in avoid:
				if a.has_point(p):
					blocked = true
					break
			if blocked:
				continue
			cands.append([d, p])
	cands.sort_custom(func(a: Array, c: Array) -> bool: return a[0] < c[0])
	if cands.is_empty():
		return out
	# 무리 자리: 건물에 가장 가까운 보도 칸, 다음 무리는 앞 무리들에서 group_gap_m 넘게 떨어진 가장 가까운 칸
	var groups := maxi(1, int(num("groups", 1)))
	var gap := num("group_gap_m", 12.0) / cell_m
	var anchors: Array[Vector2] = []
	for c: Array in cands:
		if anchors.size() >= groups:
			break
		var far := true
		for a in anchors:
			if a.distance_to(c[1]) < gap:
				far = false
				break
		if far:
			anchors.append(c[1])
	var jit := num("jitter_m", 0.6) / cell_m
	var kinds: Array = cfg().get("kinds", ["man", "woman"])
	var placed := 0
	for gi in anchors.size():
		var want := count / anchors.size() + (1 if gi < count % anchors.size() else 0)
		# 무리 가운데에서 가까운 순 (자리마다 늘 같은 만큼 섞어 줄지어 서지 않게)
		var near_a: Array = []
		for c: Array in cands:
			var q: Vector2 = c[1]
			var j := float(absi(hash(Vector2i(q))) % 1000) / 1000.0 * jit
			near_a.append([q.distance_to(anchors[gi]) + j, q])
		near_a.sort_custom(func(a: Array, c: Array) -> bool: return a[0] < c[0])
		var got := 0
		for c: Array in near_a:
			if got >= want:
				break
			var q: Vector2 = c[1]
			var clash := false
			for o: Dictionary in out:
				if (o.pos as Vector2).distance_to(q) < spacing:
					clash = true
					break
			if clash:
				continue
			var hk := absi(hash(Vector2i(q)))
			out.append({"pos": q, "kind": str(kinds[placed % kinds.size()]), "dir": SpriteArt.dir8(center - q), "phase": float(hk % 97) / 97.0 * 6.0})
			got += 1
			placed += 1
	return out


## p 에서 건물 바닥의 가장 가까운 점까지 곧게 가는 길에 차도 칸이 있는가
static func _road_between(b: BuildingData, lv: int, p: Vector2, fp: Rect2) -> bool:
	var q := Vector2(clampf(p.x, fp.position.x, fp.end.x), clampf(p.y, fp.position.y, fp.end.y))
	var n := maxi(1, ceili(p.distance_to(q)))
	for i in n:
		var c := p.lerp(q, float(i) / float(n))
		if b.cell(lv, floori(c.x), floori(c.y)) == BuildingData.Cell.ROAD:
			return true
	return false


## 점에서 사각형까지 거리 (안이면 0)
static func _rect_dist(r: Rect2, p: Vector2) -> float:
	var dx := maxf(maxf(r.position.x - p.x, 0.0), p.x - r.end.x)
	var dy := maxf(maxf(r.position.y - p.y, 0.0), p.y - r.end.y)
	return Vector2(dx, dy).length()
