class_name LanternLayer
extends Node2D
## 헤드랜턴 빛 (2026-12-08 사용자: 빛이 평평한 회색 삼각형 같다 → 입체적으로). FloorLayer 의 자식.
## 덧칠(가산)로 그려 겹치면 밝아지고 연기·벽을 밝힌다 — 회색 막이 아니라 빛으로 보인다. 불빛 번짐(FireGlowLayer)과 같은 방식.
## FloorLayer 가 대원마다 다각형 [점들, 색들]을 모아 polys 에 넣고 다시 그리게 한다. 실시간 광원(Light2D)은 쓰지 않는다 (가벼움).

## [PackedVector2Array 점들, PackedColorArray 색들]
var polys: Array = []


func _ready() -> void:
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	m.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = m


func _draw() -> void:
	for l: Array in polys:
		var pts: PackedVector2Array = l[0]
		# 빛줄기 조각(세모·네모)은 삼각형 나누기 없이 바로 — 대원이 화면 안쪽을 보면 헬멧과 바닥 끝이 한 줄에 가까워져
		# 조각이 납작해지고, draw_polygon 은 그때 "triangulation failed" 를 내며 그 조각을 빼먹는다
		if pts.size() <= 4:
			draw_primitive(pts, l[1], PackedVector2Array())
		else:
			draw_polygon(pts, l[1])
