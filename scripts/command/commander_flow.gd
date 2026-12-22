class_name CommanderFlow
extends RefCounted
## 지휘 순서 (2026-12-22 사용자 결정 — 지휘관 명령이 두 번씩 들어가야 하고 'RIT 지정'이 '안전' 안에 있어 찾기 어렵다).
## 지휘관만 할 수 있는 명령을 시간 순서 묶음(도착·전개·구조·구급·마무리)으로 늘어놓고, 그 명령을 한 시각을 기록(SimEventLog)에서 찾는다.
## 순서·이름·한 것으로 보는 기록은 data/command/commander_flow.json. 화면은 CommanderFlowPanel. 시뮬레이션은 읽기만 한다

const PATH := "res://data/command/commander_flow.json"
static var _cfg: Dictionary = {}

var sim: SimWorld
## 그 시나리오의 순서 묶음 [{id, label, phases, items}]
var groups: Array = []
## 명령 id → 한 틱 (안 했으면 없음). 기록이 늘 때만 다시 센다
var _ticks: Dictionary = {}
var _seen := -1


static func cfg() -> Dictionary:
	if _cfg.is_empty():
		var d: Variant = JsonData.load_file(PATH)
		_cfg = d if d is Dictionary else {"flows": {"default": []}}
	return _cfg


## 화면 이름 (없으면 id)
static func label(id: String) -> String:
	return str(cfg().get("labels", {}).get(id, id))


static func repeat_ids() -> Array:
	return cfg().get("repeat", [])


static func emergency_ids() -> Array:
	return cfg().get("emergency", [])


## 시나리오의 commander_flow 키로 고른 순서 묶음 (없거나 모르는 이름이면 default)
static func flow_for(scenario: Dictionary) -> Array:
	var flows: Dictionary = cfg().get("flows", {})
	var key := str(scenario.get("commander_flow", "default"))
	return flows.get(key, flows.get("default", []))


func _init(p_sim: SimWorld) -> void:
	sim = p_sim
	groups = flow_for(sim.scenario)


## 그 명령을 한 틱 (되풀이 명령은 마지막). 안 했으면 -1
func done_tick(id: String) -> int:
	_update()
	return int(_ticks.get(id, -1))


func is_done(id: String) -> bool:
	return done_tick(id) >= 0


## 순서대로 아직 안 한 첫 명령 (모두 했으면 "")
func next_id() -> String:
	for g: Dictionary in groups:
		for id: Variant in g.get("items", []):
			if not is_done(str(id)):
				return str(id)
	return ""


## 그 묶음에서 한 것 / 모두
func group_count(g: Dictionary) -> Vector2i:
	var items: Array = g.get("items", [])
	var n := 0
	for id: Variant in items:
		if is_done(str(id)):
			n += 1
	return Vector2i(n, items.size())


## 지금 활동 단계에 저절로 펼쳐질 묶음인가
func group_current(g: Dictionary) -> bool:
	var name: String = PhaseSystem.Phase.keys()[sim.phases.phase] if sim.phases != null else "DISPATCH"
	return name in (g.get("phases", []) as Array)


## 그 틱이 신고 뒤 몇 초인가 (위 가운데 시계와 같은 기준)
func since_call_at(tick: int) -> float:
	return sim.since_call_s() - (sim.clock.tick - tick) * SimClock.TICK_DT


func _update() -> void:
	var entries := sim.events.entries
	if entries.size() == _seen:
		return
	_seen = entries.size()
	_ticks.clear()
	var rules: Dictionary = cfg().get("done", {})
	# 기록 종류 → 그 기록을 보는 명령들
	var by_type := {}
	for id: String in rules:
		var t := str(rules[id].get("event", ""))
		if not by_type.has(t):
			by_type[t] = []
		by_type[t].append(id)
	for e: Dictionary in entries:
		var ids: Variant = by_type.get(str(e.type))
		if ids == null:
			continue
		for id: String in ids:
			var rule: Dictionary = rules[id]
			if rule.has("field") and str(e.get(str(rule.field), "")) != str(rule.get("equals", "")):
				continue
			if _ticks.has(id) and not bool(rule.get("last", false)) and not bool(rule.get("all_faces", false)):
				continue
			_ticks[id] = int(e.tick)
	# 360° 둘러보기: 모든 면을 다 봤을 때만 한 것으로
	for id: String in rules:
		if bool(rules[id].get("all_faces", false)) and _ticks.has(id):
			var sv := sim.command.survey
			if sv == null or sv.face_keys().is_empty() or sv.faces_seen.size() < sv.face_keys().size():
				_ticks.erase(id)
