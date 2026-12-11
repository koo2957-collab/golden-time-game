class_name TankGauge
extends RefCounted
## 차량 위 물탱크 칩 (2026-12-11 사용자 결정 — 머리 위 무전 칩과 같은 둥근 알약):
##   💧 물방울 · 4칸 눈금 막대 · 남은 리터 · ▼ 쓰는 중(막대 안 물결이 흘러 나감) / ▲ 채우는 중
##   색: 절반 넘게 파랑 · 20~50% 주황 · 20% 아래 빨강(테두리 깜빡임). 확대를 많이 줄이면 막대만.
## 크기는 화면 픽셀 고정 — 그리는 쪽의 화면 배율 z 로 나눠 그린다. 수치는 data/ui/tank_gauge.json

const PATH := "res://data/ui/tank_gauge.json"
const TICK_DT := 0.1

static var _style: Dictionary = {}
## 차량별 탱크 양 표본 {인스턴스 id: [tick, 양, 방향]} — 방향 -1 쓰는 중, 1 채우는 중, 0 그대로
static var _samples: Dictionary = {}


static func style() -> Dictionary:
	if _style.is_empty():
		var d: Variant = JsonData.load_file(PATH)
		_style = d if d is Dictionary else {}
	return _style


static func _f(key: String, fallback: float) -> float:
	return float(style().get(key, fallback))


## 남은 비율에 맞는 색
static func color_of(ratio: float) -> Color:
	if ratio < _f("low_ratio", 0.2):
		return Color(str(style().get("color_low", "#ef4444")))
	if ratio < _f("ok_ratio", 0.5):
		return Color(str(style().get("color_mid", "#f59e0b")))
	return Color(str(style().get("color_ok", "#38bdf8")))


## 리터 글자 (천 단위 쉼표)
static func liters_text(liters: float) -> String:
	var n := maxi(0, roundi(liters))
	var s := str(n)
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return s + out + "L"


## 탱크 양이 늘고 있나(1)·줄고 있나(-1)·그대로(0) — 현장 시간 trend_window_s 마다 표본을 비교한다
static func trend(v: Vehicle, tick: int) -> int:
	var key := v.get_instance_id()
	var s: Array = _samples.get(key, [])
	if s.is_empty() or tick < int(s[0]):
		_samples[key] = [tick, v.tank_l, 0]
		return 0
	var window := maxi(1, roundi(_f("trend_window_s", 1.0) / TICK_DT))
	if tick - int(s[0]) >= window:
		var lpm := (v.tank_l - float(s[1])) / ((tick - int(s[0])) * TICK_DT) * 60.0
		var dir := 0
		var min_lpm := _f("trend_min_lpm", 5.0)
		if lpm <= -min_lpm:
			dir = -1
		elif lpm >= min_lpm:
			dir = 1
		_samples[key] = [tick, v.tank_l, dir]
		return dir
	return int(s[2])


## at = 칩 아래 가운데(차 위). z = 화면 배율(화면 px / 그림 단위). now_ms = 움직임용 실제 시간
static func draw(ci: CanvasItem, at: Vector2, v: Vehicle, z: float, dir: int, now_ms: int) -> void:
	if v.tank_capacity <= 0.0:
		return
	var k := 1.0 / maxf(0.05, z)
	var compact := z < _f("compact_below_zoom", 0.45)
	var ratio := clampf(v.tank_l / v.tank_capacity, 0.0, 1.0)
	var col := color_of(ratio)
	var font := PlanStyle.font()
	var fs := maxi(6, roundi(_f("font_px", 13.0) * k))
	var h := _f("height_px", 20.0) * k
	var r := h * 0.5
	var bar_w := _f("bar_w_px", 54.0) * k
	var bar_h := _f("bar_h_px", 8.0) * k
	var text := liters_text(v.tank_l)
	var tw := 0.0 if compact else font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var arrow_w := (10.0 * k) if dir != 0 else 0.0
	var icon_w := h
	var w := icon_w + bar_w + (6.0 * k + tw if not compact else 0.0) + arrow_w + 10.0 * k
	var box := Rect2(at + Vector2(-w * 0.5, -h), Vector2(w, h))
	var low := ratio < _f("low_ratio", 0.2)
	var blink := 0.5 + 0.5 * sin(float(now_ms) / 160.0)
	var bg := Color(0.04, 0.06, 0.09, 0.9)
	var edge := Color(col, 0.55 + 0.45 * blink) if low else Color(1, 1, 1, 0.18)
	# 알약 바탕·테두리
	var mid := Rect2(box.position + Vector2(r, 0), Vector2(maxf(0.0, w - h), h))
	ci.draw_rect(mid, bg)
	ci.draw_circle(box.position + Vector2(r, r), r, bg)
	ci.draw_circle(box.position + Vector2(w - r, r), r, bg)
	var lw := (2.0 if low else 1.2) * k
	ci.draw_line(mid.position, mid.position + Vector2(mid.size.x, 0), edge, lw, true)
	ci.draw_line(mid.end, mid.end - Vector2(mid.size.x, 0), edge, lw, true)
	ci.draw_arc(box.position + Vector2(r, r), r, PI * 0.5, PI * 1.5, 16, edge, lw, true)
	ci.draw_arc(box.position + Vector2(w - r, r), r, -PI * 0.5, PI * 0.5, 16, edge, lw, true)
	# 물방울: 아래는 원, 위는 뾰족
	var dc := box.position + Vector2(r + 1.0 * k, r + 1.5 * k)
	var dr := h * 0.22
	ci.draw_circle(dc, dr, col)
	ci.draw_colored_polygon(PackedVector2Array([dc + Vector2(-dr * 0.92, -dr * 0.35), dc + Vector2(0, -dr * 2.3), dc + Vector2(dr * 0.92, -dr * 0.35)]), col)
	ci.draw_circle(dc + Vector2(-dr * 0.35, -dr * 0.1), dr * 0.28, Color(1, 1, 1, 0.55))
	# 막대: 어두운 홈 → 채움 → 눈금 3개(25·50·75%)
	var bar := Rect2(Vector2(box.position.x + icon_w, box.position.y + (h - bar_h) * 0.5), Vector2(bar_w, bar_h))
	ci.draw_rect(bar, Color(1, 1, 1, 0.1))
	var fill := Rect2(bar.position, Vector2(bar_w * ratio, bar_h))
	ci.draw_rect(fill, col)
	# 쓰는 중: 채움 안에서 밝은 물결이 오른쪽 끝(줄어드는 쪽)으로 흘러 나간다 / 채우는 중: 반대로
	if dir != 0 and fill.size.x > 2.0 * k:
		var period := 12.0 * k
		var shift := fmod(float(now_ms) / 40.0 * k, period)
		var x := fill.position.x + (shift if dir < 0 else period - shift) - period
		while x < fill.end.x:
			var x0 := maxf(x, fill.position.x)
			var x1 := minf(x + period * 0.4, fill.end.x)
			if x1 > x0:
				ci.draw_rect(Rect2(Vector2(x0, fill.position.y), Vector2(x1 - x0, bar_h)), Color(1, 1, 1, 0.22))
			x += period
	for q in [0.25, 0.5, 0.75]:
		var tx: float = bar.position.x + bar_w * q
		ci.draw_line(Vector2(tx, bar.position.y), Vector2(tx, bar.end.y), Color(0.04, 0.06, 0.09, 0.85), 1.0 * k)
	var x_after := bar.end.x + 6.0 * k
	if not compact:
		var tp := Vector2(x_after, box.position.y + (h + font.get_ascent(fs) - font.get_descent(fs)) * 0.5)
		ci.draw_string(font, tp, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col.lightened(0.35) if low else Color(0.95, 0.97, 1.0))
		x_after += tw + 3.0 * k
	# ▼ 쓰는 중 / ▲ 채우는 중
	if dir != 0:
		var ac := Vector2(x_after + 4.0 * k, box.position.y + r)
		var s := 4.0 * k
		var ac_col := col if dir < 0 else Color(str(style().get("color_fill_arrow", "#5eead4")))
		var pts := PackedVector2Array([ac + Vector2(-s, -s * 0.6), ac + Vector2(s, -s * 0.6), ac + Vector2(0, s * 0.8)]) if dir < 0 \
			else PackedVector2Array([ac + Vector2(-s, s * 0.6), ac + Vector2(s, s * 0.6), ac + Vector2(0, -s * 0.8)])
		ci.draw_colored_polygon(pts, ac_col)
