class_name WaterStream
extends RefCounted
## 물줄기 그리기 (2026-12-22 사용자 결정 — 관창 물줄기가 마음대로 꺾이고 떨려 보였고, 차량 방수포는 파란 선 하나였다).
## 길은 물리로 정한다: 관창 높이에서 맞는 곳까지, 가운데가 거리² 에 비례해 솟는 포물선(중력으로 떨어지는 물). 칸 좌표 + 높이를
## 화면에 옮겨 점들을 만든다 (path). 그리는 쪽(draw)은 그 점들을 따라 흐르는 물 무늬 띠(직사·방수포) 또는 벌어지는 원뿔(분무 등)을
## 그리고, 물방울·물안개를 점으로 뿌리고, 맞은 곳에 물보라를 그린다. 위아래로 뒤집지 않아 떨리지 않는다. 수치는 data/ui/water_stream.json

const PATH := "res://data/ui/water_stream.json"
static var _cfg: Dictionary = {}
static var _streak: ImageTexture


static func cfg() -> Dictionary:
	if _cfg.is_empty():
		var d: Variant = JsonData.load_file(PATH)
		_cfg = d if d is Dictionary else {"patterns": {}}
	return _cfg


static func pattern(kind: String) -> Dictionary:
	var p: Dictionary = cfg().get("patterns", {})
	return p.get(kind, p.get("straight", {}))


static func num(key: String, fallback: float) -> float:
	var e: Variant = cfg().get(key)
	return float(e.get("value", fallback)) if e is Dictionary else fallback


## 방수 방법 → 그림 종류
static func kind_of(p: HoseLine.Pattern) -> String:
	match p:
		HoseLine.Pattern.STRAIGHT:
			return "straight"
		HoseLine.Pattern.PENCIL:
			return "pencil"
		HoseLine.Pattern.FOG:
			return "fog"
		HoseLine.Pattern.COVER:
			return "cover"
		HoseLine.Pattern.PULSE:
			return "pulse"
		HoseLine.Pattern.PAINT:
			return "paint"
	return "straight"


## 물줄기 길 (화면 점들): a·b = 칸 좌표, ha·hb = 높이(m), extra_arc_m = 더 솟는 높이(올려 쏘기), from = 화면에서 실제 관창 입 자리
## (그림의 관창 — 계산 자리와 다르면 시작 쪽만 그 차이만큼 옮긴다, 끝은 그대로), cell_m = 칸 크기
## to = 화면에서 맞는 자리를 따로 정할 때 (외관 창 — 끝 쪽만 옮긴다)
static func path(proj: IsoProjection, a: Vector2, ha: float, b: Vector2, hb: float, kind: String, cell_m: float, from := Vector2.INF, extra_arc_m := 0.0, steps := 16, to := Vector2.INF) -> PackedVector2Array:
	var p := pattern(kind)
	var dist_m := a.distance_to(b) * cell_m
	var arc := minf(float(p.get("arc_per_m2", 0.0)) * dist_m * dist_m, float(p.get("arc_max_m", 0.0))) + extra_arc_m
	var out := PackedVector2Array()
	var p0 := proj.to_screen(a, ha)
	var shift := (from - p0) if from.is_finite() else Vector2.ZERO
	var shift_end := (to - proj.to_screen(b, hb)) if to.is_finite() else Vector2.ZERO
	for i in steps + 1:
		var f := float(i) / steps
		var h := lerpf(ha, hb, f) + arc * 4.0 * f * (1.0 - f)
		out.append(proj.to_screen(a.lerp(b, f), h) + shift * (1.0 - f) * (1.0 - f) + shift_end * f * f)
	return out


## 그린다. pts = path 결과, kind = 그림 종류, px_per_m = 화면 1m, spread_px = 분무가 맞는 곳에서 퍼진 반지름(원뿔 각도보다 우선, 0이면 각도로),
## seed = 조마다 박자, on_wall = 맞은 곳이 벽면(물보라를 납작하게 누르지 않는다), splash·mist = 물보라·물안개 그림 (없으면 점)
static func draw(ci: CanvasItem, pts: PackedVector2Array, kind: String, px_per_m: float, spread_px: float, seed: int, modulate: Color,
		on_wall: bool, splash: Texture2D, mist: Texture2D) -> void:
	if pts.size() < 2:
		return
	var p := pattern(kind)
	var t := Time.get_ticks_msec() / 1000.0 + seed * 0.37
	var lens := _lengths(pts)
	var total: float = lens[lens.size() - 1]
	if total < 4.0:
		return
	# 끊어 쏘기 (펄싱·펜슬링): 물머리가 관창에서 나가 맞는 곳까지 가고, 꼬리가 뒤따른다
	var f0 := 0.0
	var f1 := 1.0
	var on_s := float(p.get("pulse_on_s", 0.0))
	if on_s > 0.0:
		var off_s := float(p.get("pulse_off_s", 1.0))
		var travel := maxf(0.15, total / px_per_m / maxf(1.0, float(p.get("flow_mps", 6.0))))
		var ph := fposmod(t, on_s + off_s + travel)
		f1 = clampf(ph / travel, 0.0, 1.0)
		f0 = clampf((ph - on_s) / travel, 0.0, 1.0)
		if f1 <= f0 + 0.01:
			return
	var alpha := float(p.get("alpha", 0.9))
	var col := Color(modulate, modulate.a * alpha)
	if bool(p.get("cone", false)):
		_cone(ci, pts, lens, total, p, px_per_m, spread_px, t, col, f0, f1, mist)
	else:
		_ribbon(ci, pts, lens, total, p, px_per_m, t, col, f0, f1)
		_droplets(ci, pts, lens, total, p, px_per_m, t, seed, col, f0, f1)
	if f1 >= 0.999:
		_splash(ci, pts[pts.size() - 1], p, px_per_m, spread_px, t, col, on_wall, splash)


## 흐르는 물 무늬 띠 (속 + 겉): 굵기는 관창 입(core_m)에서 맞는 곳(end_m)으로 조금씩, 끝 breakup 구간에서 흩어지며 옅어진다
static func _ribbon(ci: CanvasItem, pts: PackedVector2Array, lens: PackedFloat32Array, total: float, p: Dictionary, ppm: float, t: float,
		col: Color, f0: float, f1: float) -> void:
	var tex := streak()
	var tex_len := maxf(8.0, num("texture_len_m", 1.2) * ppm)
	var flow := float(p.get("flow_mps", 8.0)) * ppm
	var breakup := float(p.get("breakup", 0.25))
	for layer in 2:
		var w0 := float(p.get("core_m", 0.07) if layer == 0 else p.get("outer_m", 0.16)) * ppm * 0.5
		var w1 := float(p.get("end_m", 0.3)) * ppm * (0.5 if layer == 0 else 0.8)
		var speed := flow * (1.0 if layer == 0 else 0.7)
		var a := col.a * (1.0 if layer == 0 else 0.45)
		var top := PackedVector2Array()
		var bot := PackedVector2Array()
		var ut := PackedVector2Array()
		var ub := PackedVector2Array()
		var ct := PackedColorArray()
		var cb := PackedColorArray()
		for i in pts.size():
			var f := lens[i] / total
			if f < f0 - 0.0001 or f > f1 + 0.0001:
				continue
			var dir := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
			var side := dir.orthogonal()
			var half := lerpf(w0, w1, pow(f, 0.8))
			var u := lens[i] / tex_len - t * speed / tex_len
			var fade := 1.0 - clampf((f - (1.0 - breakup)) / maxf(0.01, breakup), 0.0, 1.0) * 0.75
			top.append(pts[i] - side * half)
			bot.append(pts[i] + side * half)
			ut.append(Vector2(u, 0.0))
			ub.append(Vector2(u, 1.0))
			var c := Color(col, a * fade)
			ct.append(c)
			cb.append(c)
		if top.size() < 2:
			continue
		# 띠를 마디마다 사각형 두 개로 (긴 다각형 하나는 굽으면 삼각형 나누기가 틀어진다)
		for i in top.size() - 1:
			ci.draw_primitive(PackedVector2Array([top[i], top[i + 1], bot[i + 1], bot[i]]),
				PackedColorArray([ct[i], ct[i + 1], cb[i + 1], cb[i]]),
				PackedVector2Array([ut[i], ut[i + 1], ub[i + 1], ub[i]]), tex)


## 물방울: 줄기를 따라 날아가고, 끝 흩어지는 구간에서는 옆으로 퍼지며 떨어진다
static func _droplets(ci: CanvasItem, pts: PackedVector2Array, lens: PackedFloat32Array, total: float, p: Dictionary, ppm: float, t: float,
		seed: int, col: Color, f0: float, f1: float) -> void:
	var n := int(p.get("droplets", 10))
	var breakup := float(p.get("breakup", 0.25))
	var speed := float(p.get("flow_mps", 8.0)) * ppm / total
	var r := maxf(1.2, float(p.get("core_m", 0.07)) * ppm * 0.35)
	for k in n:
		var h := _rand(seed * 131 + k * 17)
		var f := fposmod(t * speed * (0.85 + 0.3 * h) + float(k) / n, 1.0)
		if f < f0 or f > f1:
			continue
		var at := _at(pts, lens, total, f)
		var dir := (_at(pts, lens, total, minf(1.0, f + 0.02)) - at).normalized()
		var spread := clampf((f - (1.0 - breakup)) / maxf(0.01, breakup), 0.0, 1.0)
		var off := dir.orthogonal() * (h - 0.5) * 2.0 * (2.0 + spread * float(p.get("end_m", 0.3)) * ppm) + Vector2(0, spread * spread * 6.0)
		ci.draw_circle(at + off, r * (1.0 - 0.3 * spread), Color(col, col.a * (0.9 - 0.5 * spread)))


## 원뿔 (분무·엄호·펄싱·페인팅): 관창 입에서 맞는 곳의 퍼짐 반지름까지 벌어지고, 흐르는 무늬가 입혀지며 끝으로 옅어진다 + 물안개
static func _cone(ci: CanvasItem, pts: PackedVector2Array, lens: PackedFloat32Array, total: float, p: Dictionary, ppm: float, spread_px: float,
		t: float, col: Color, f0: float, f1: float, mist: Texture2D) -> void:
	var tex := streak()
	var end_half := spread_px if spread_px > 1.0 else total * tan(deg_to_rad(float(p.get("cone_deg", 60.0)) * 0.5))
	var mouth := 0.06 * ppm
	var tex_len := maxf(8.0, num("texture_len_m", 1.2) * ppm)
	var flow := float(p.get("flow_mps", 4.0)) * ppm
	for layer in 2:
		var top := PackedVector2Array()
		var bot := PackedVector2Array()
		var uvt := PackedVector2Array()
		var uvb := PackedVector2Array()
		var cs := PackedColorArray()
		var widen := 1.0 if layer == 0 else 0.6
		for i in pts.size():
			var f := lens[i] / total
			if f < f0 - 0.0001 or f > f1 + 0.0001:
				continue
			var dir := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
			var half := lerpf(mouth, end_half * widen, sqrt(f))
			var u := lens[i] / tex_len - t * flow * (1.0 if layer == 0 else 1.4) / tex_len
			top.append(pts[i] - dir.orthogonal() * half)
			bot.append(pts[i] + dir.orthogonal() * half)
			uvt.append(Vector2(u, 0.0))
			uvb.append(Vector2(u, 1.0))
			cs.append(Color(col, col.a * (1.0 - f * 0.8) * (0.55 if layer == 0 else 0.35)))
		for i in top.size() - 1:
			ci.draw_primitive(PackedVector2Array([top[i], top[i + 1], bot[i + 1], bot[i]]),
				PackedColorArray([cs[i], cs[i + 1], cs[i + 1], cs[i]]),
				PackedVector2Array([uvt[i], uvt[i + 1], uvb[i + 1], uvb[i]]), tex)
	# 물안개: 원뿔 안에서 앞으로 흘러가며 커지고 옅어지는 덩어리
	var n := int(p.get("mist", 10))
	var speed := float(p.get("flow_mps", 4.0)) * ppm / total
	for k in n:
		var h := _rand(k * 37 + 5)
		var f := fposmod(t * speed * (0.7 + 0.5 * h) + float(k) / n, 1.0)
		if f < f0 or f > f1:
			continue
		var at := _at(pts, lens, total, f)
		var dir := (_at(pts, lens, total, minf(1.0, f + 0.02)) - at).normalized()
		var off := dir.orthogonal() * (h - 0.5) * 1.6 * lerpf(mouth, end_half, sqrt(f))
		var size := lerpf(0.15, 0.9, f) * end_half + 4.0
		var a := col.a * 0.4 * sin(f * PI)
		if mist != null:
			ci.draw_texture_rect(mist, Rect2(at + off - Vector2(size, size) * 0.5, Vector2(size, size)), false, Color(col, a))
		else:
			ci.draw_circle(at + off, size * 0.3, Color(col, a * 0.6))


## 맞은 곳 물보라: 크기만 출렁인다 (뒤집지 않는다)
static func _splash(ci: CanvasItem, at: Vector2, p: Dictionary, ppm: float, spread_px: float, t: float, col: Color, on_wall: bool, tex: Texture2D) -> void:
	var cone := bool(p.get("cone", false))
	var size := (maxf(spread_px * 2.2, 40.0) if cone else clampf(float(p.get("end_m", 0.3)) * ppm * 3.0, 28.0, 110.0))
	size *= 1.0 + num("splash_pulse", 0.12) * sin(t * 11.0)
	if tex == null:
		ci.draw_colored_polygon(_ellipse(at, size * 0.25, size * 0.12), Color(col, col.a * 0.5))
		return
	ci.draw_set_transform(at, 0.04 * sin(t * 3.0), Vector2(1.0, 1.0 if on_wall else 0.62))
	ci.draw_texture_rect(tex, Rect2(-size * 0.5, -size * 0.5, size, size), false, Color(col, col.a * (0.7 if cone else 0.9)))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 흐르는 물 무늬 (가로로 이어지는 결 — 코드로 한 번 만든다): 밝은 결·어두운 결이 섞인 흰 띠, 가장자리는 투명
static func streak() -> ImageTexture:
	if _streak != null:
		return _streak
	var w := 128
	var hgt := 32
	var img := Image.create(w, hgt, false, Image.FORMAT_RGBA8)
	for y in hgt:
		var v := (float(y) + 0.5) / hgt
		var edge := clampf(1.0 - absf(v - 0.5) * 2.0, 0.0, 1.0)
		edge = edge * edge * (3.0 - 2.0 * edge)
		var phase := _rand(y * 7 + 3) * TAU
		for x in w:
			var u := float(x) / w * TAU
			# 정수 배 주파수만 써서 가로로 끊김 없이 이어진다
			var s := 0.55 + 0.25 * sin(u * 3.0 + phase) + 0.15 * sin(u * 7.0 + phase * 1.7) + 0.05 * sin(u * 13.0 + y)
			var c := clampf(s, 0.0, 1.0)
			img.set_pixel(x, y, Color(0.85 + 0.15 * c, 0.93 + 0.07 * c, 1.0, edge * (0.55 + 0.45 * c)))
	_streak = ImageTexture.create_from_image(img)
	return _streak


static func _lengths(pts: PackedVector2Array) -> PackedFloat32Array:
	var out := PackedFloat32Array([0.0])
	for i in range(1, pts.size()):
		out.append(out[i - 1] + pts[i].distance_to(pts[i - 1]))
	return out


static func _at(pts: PackedVector2Array, lens: PackedFloat32Array, total: float, f: float) -> Vector2:
	var d := f * total
	for i in range(1, pts.size()):
		if lens[i] >= d:
			var seg := maxf(0.0001, lens[i] - lens[i - 1])
			return pts[i - 1].lerp(pts[i], (d - lens[i - 1]) / seg)
	return pts[pts.size() - 1]


static func _rand(k: int) -> float:
	return float(absi(hash(k)) % 10007) / 10007.0


static func _ellipse(c: Vector2, rx: float, ry: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 16:
		var a := TAU * i / 16.0
		out.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return out
