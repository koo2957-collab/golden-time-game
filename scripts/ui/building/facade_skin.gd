class_name FacadeSkin
extends RefCounted
## 건물 외장재 그림 (2026-11-30 사용자 결정): data/ui/facades.json 의 재질별 색·무늬.
## 건물 JSON facade_style.material 이 있으면 그것, 없으면 structure 글자로 rules 를 위에서부터 찾는다

const PATH := "res://data/ui/facades.json"

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var f := FileAccess.open(PATH, FileAccess.READ)
		if f:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			if parsed is Dictionary:
				_data = parsed
		if _data.is_empty():
			push_error("외장재 표를 읽지 못했습니다: %s" % PATH)
			_data = {"materials": {}, "rules": [], "default": "concrete"}
	return _data


## 건물의 재질 이름 (brick·concrete·dryvit·panel·curtain)
static func material_of(b: BuildingData) -> String:
	var d := data()
	var mats: Dictionary = d.get("materials", {})
	var given := str(b.facade_style.get("material", ""))
	if given != "" and mats.has(given):
		return given
	for r: Dictionary in d.get("rules", []):
		if b.structure.contains(str(r.get("match", "?"))):
			return str(r.material)
	return str(d.get("default", "concrete"))


## 건물의 외장 그림 값 — {material, label, wall, band, roof, line(Color, 진하기 포함), pattern, roof_pattern, 무늬 수치...}
static func for_building(b: BuildingData) -> Dictionary:
	var d := data()
	var key := material_of(b)
	var m: Dictionary = d.get("materials", {}).get(key, {})
	var out := m.duplicate()
	out["material"] = key
	out["label"] = str(m.get("label", key))
	out["wall"] = Color(str(m.get("wall", "#8f959d")))
	out["band"] = Color(str(m.get("band", "#b8bcc2")))
	out["roof"] = Color(str(m.get("roof", "#80868e")))
	out["line"] = Color(Color(str(m.get("line", "#404040"))), float(m.get("line_alpha", 0.5)))
	out["pattern"] = str(m.get("pattern", ""))
	out["roof_pattern"] = str(m.get("roof_pattern", ""))
	var cap: Variant = d.get("roof_cap", {})
	out["roof_cap"] = Color(str(cap.get("value", "#e4e0d6")) if cap is Dictionary else "#e4e0d6")
	# 간판 (2026-12-08 — 건물 JSON signs, 낙하 위험)
	var sg: Dictionary = d.get("shop_sign", {})
	out["sign_board"] = Color(str(sg.get("board", "#f8fafc")))
	out["sign_edge"] = Color(str(sg.get("edge", "#1e3a8a")))
	out["sign_text"] = Color(str(sg.get("text", "#1d4ed8")))
	out["sign_bottom"] = float(sg.get("bottom", 0.22))
	out["sign_top"] = float(sg.get("top", 0.62))
	out["sign_drop_m"] = float(sg.get("warn_drop_m", 0.6))
	out["sign_fallen_depth"] = float(sg.get("fallen_depth_cells", 0.8))
	var mm: Variant = d.get("min_mark_px", {})
	out["min_mark_px"] = float(mm.get("value", 4.0)) if mm is Dictionary else 4.0
	return out
