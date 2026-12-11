class_name ScenarioGroups
extends RefCounted
## 훈련 고르기 화면의 건물 종류 탭과 카드 글 (data/ui/scenario_groups.json, 2026-12-11 첫 화면)

const PATH := "res://data/ui/scenario_groups.json"

static var _config: Dictionary = {}


static func config() -> Dictionary:
	if _config.is_empty():
		var d: Variant = JsonData.load_file(PATH)
		_config = d if d is Dictionary else {}
	return _config


## 탭 목록 [{id, name, items}] — items 는 ScenarioLoader.list() 의 항목. 빈 탭은 뺀다.
## 표에 없는 시나리오(직접 추가한 것)는 맨 끝 '추가' 탭, 개발용은 show_dev 일 때만 그 탭에
static func tabs(scenarios: Array[Dictionary], show_dev: bool) -> Array[Dictionary]:
	var c := config()
	var by_id := {}
	for s: Dictionary in scenarios:
		by_id[str(s.id)] = s
	var used := {}
	var out: Array[Dictionary] = []
	for t: Dictionary in c.get("tabs", []):
		var items: Array[Dictionary] = []
		for id: String in t.get("scenarios", []):
			if by_id.has(id) and not used.has(id):
				items.append(by_id[id])
				used[id] = true
		if not items.is_empty():
			out.append({"id": str(t.id), "name": str(t.name), "items": items})
	var dev: Array = c.get("dev", [])
	var extra: Array[Dictionary] = []
	for s: Dictionary in scenarios:
		var id := str(s.id)
		if used.has(id) or (id in dev and not show_dev):
			continue
		extra.append(s)
	if not extra.is_empty():
		out.append({"id": "extra", "name": str(c.get("extra_tab", "추가")), "items": extra})
	return out


## 난이도 점 (3개 중 채운 수, 모르는 난이도는 0)
static func dots(difficulty: String) -> int:
	return int(config().get("difficulty_dots", {}).get(difficulty, 0))


## "●●○" 처럼 그린 난이도 점
static func dots_text(difficulty: String) -> String:
	var n := clampi(dots(difficulty), 0, 3)
	return "●".repeat(n) + "○".repeat(3 - n)


## 요약을 첫 문장(한 줄 요약)과 나머지로 나눈다
static func split_summary(summary: String) -> PackedStringArray:
	var s := summary.strip_edges()
	var cut := s.find("다. ")
	if cut < 0:
		return PackedStringArray([s, ""])
	return PackedStringArray([s.substr(0, cut + 2), s.substr(cut + 3).strip_edges()])


## 카드 외관 사진 경로 (없으면 "") — tools/shoot_scenario_cards.gd 가 찍는다
static func image_path(id: String) -> String:
	var p := "%s/%s.jpg" % [str(config().get("card_image_dir", "res://art/ui/scenarios")), id]
	return p if ResourceLoader.exists(p) else ""
