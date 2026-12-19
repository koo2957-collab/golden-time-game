class_name CommandCard
extends RefCounted
## 명령 카드 상태 (기획안 9-1 "명령 카드 하나로 통일", P10-2).
## data/commands.json 하나를 오른쪽 명령 칸·단축키(Q W E R A S)·팀장 둥근 버튼이 같이 쓴다.
##   - 세트: team(진압·구조) · ems(구급) · vehicle(차량). 아무것도 안 고르면 세트 없음("") — 카드는 숨는다
##   - 지휘관 명령은 카드가 아니라 항상 보이는 '지휘관 명령 칸'이다 (load_board, G3 2026-11-14 결정)
##   - act: false 항목은 누르면 하위 칸을 펼친다. 실행 항목에 sub가 있으면 실행(대상 클릭 대기) 중에 세부 동작을 펼친다
##   - Esc·뒤로 → 첫 칸. 화면은 만들지 않는다 (Hud·MissionUi가 그린다)

signal changed

const PATH := "res://data/commands.json"
## 칸 순서 = 키보드 배치 (2026-11-26 사용자 결정 — 분대 명령은 이 한 판에): 윗줄 Q W E R = 임무, 가운데 A S D F = 행동,
## 아랫줄 Z X C V = 편성. 하위 칸(대기 등)은 앞 여섯 칸만 쓴다
const KEYS: Array[String] = ["Q", "W", "E", "R", "A", "S", "D", "F", "Z", "X", "C", "V"]
## commander: 지휘관을 고르면 같은 칸에 지휘관 판 (2026-12-12 사용자 결정 — 아래 바 네 묶음은 마우스용으로 그대로)
const SET_TITLES := {"team": "팀 명령", "ems": "구급대 명령", "vehicle": "차량 명령", "commander": "지휘관 명령",
	"carry": "요구조자 운반", "care": "구조자 관찰"}

var sets: Dictionary = {}
var set_name := ""
## 펼친 상위 항목 id ("" = 첫 칸)
var parent := ""
## 항목을 쓸 수 있는지 (항목 Dictionary -> bool). 기본은 need가 later가 아니면 쓸 수 있다
var enabled_fn: Callable
## 쓸 수 없는 이유 (항목 Dictionary -> String, "" = 쓸 수 있음) — 회색 칸 툴팁 (2026-11-27)
var reason_fn: Callable
## 칸 상태 (항목 Dictionary -> int: CmdButton.STATE_NONE·STATE_TARGET 대상 고르는 중·STATE_ACTIVE 수행 중) — 2026-11-27
var state_fn: Callable
## 하위 칸이 있는 항목을 펼칠지 (항목 Dictionary -> bool, 2026-12-11). false 면 펼치지 않고 그 항목 id 를 바로 실행한다
## (철수: 깔린 수관을 든 조만 '관창 두고·수관 거두며'를 고르고, 아니면 바로 철수)
var expand_fn: Callable


func _init() -> void:
	sets = load_sets()


static func load_sets() -> Dictionary:
	var data: Variant = JsonData.load_file(PATH)
	if data is Dictionary and data.get("sets") is Dictionary:
		return data.sets
	push_error("명령 카드 파일을 읽지 못함: %s" % PATH)
	return {}


## 우클릭 기본 임무: 출동대 종류 → 임무 id ("attack"·"search"). 없는 종류는 들어있지 않다 (2026-11-16)
static func load_default_missions() -> Dictionary:
	var data: Variant = JsonData.load_file(PATH)
	if data is Dictionary and data.get("default_mission", {}).get("by_type") is Dictionary:
		return data.default_mission.by_type
	return {}


## 지휘관 명령 칸의 묶음들: [{id, label, items: [{id, label, hint}]}] (보고·지원·안전·구역)
static func load_board() -> Array[Dictionary]:
	return _load_list("commander_board")


## 지휘관 명령 칸 옆의 확인 단추 (명령이 아닌 것): [{id, label, hint}]
static func load_tools() -> Array[Dictionary]:
	return _load_list("commander_tools")


## 지휘관 판에서 그 명령의 글쇠 ("W", 묶음 안이면 "A ▸ Q", 없으면 "") — 아래 바 단추 설명에 적는다 (2026-12-12)
static func commander_key_of(id: String) -> String:
	for it: Dictionary in load_sets().get("commander", []):
		if str(it.id) == id:
			return str(it.get("key", ""))
		for su: Dictionary in it.get("sub", []):
			if str(su.id) == id:
				return "%s ▸ %s" % [str(it.get("key", "")), str(su.get("key", ""))]
	return ""


## 지휘관 명령 칸의 모든 명령 id (묶음 순서대로)
static func board_ids() -> PackedStringArray:
	var out: PackedStringArray = []
	for g in load_board():
		for it: Dictionary in g.get("items", []):
			out.append(str(it.id))
	return out


static func _load_list(key: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var data: Variant = JsonData.load_file(PATH)
	if data is Dictionary and data.get(key) is Array:
		out.assign(data[key])
	else:
		push_error("명령 카드 파일에 %s 가 없음: %s" % [key, PATH])
	return out


## 고른 대상이 바뀌면 세트를 바꾸고 첫 칸으로
func set_target(p_set: String) -> void:
	if p_set == set_name:
		return
	set_name = p_set
	parent = ""
	changed.emit()


## 지금 보이는 칸들 (첫 칸 또는 펼친 하위 칸)
func items() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var main: Array = sets.get(set_name, [])
	if parent != "":
		var p := _find(main, parent)
		if not p.is_empty():
			out.assign(p.get("sub", []))
			return out
	out.assign(main)
	return out


## 단축키 순서대로 6칸 (빈 칸은 빈 Dictionary)
func slots() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var list := items()
	for k in KEYS:
		out.append(_pick(list, k))
	return out


## 같은 단축키를 쓰는 항목들 (2026-11-27 — 나누기·합치기, 한 명 보내기·복귀는 한 번에 하나만 쓸 수 있어 한 칸을 같이 쓴다):
## 지금 쓸 수 있는 첫 항목, 없으면 첫 항목
func _pick(list: Array[Dictionary], key: String) -> Dictionary:
	var first: Dictionary = {}
	for it in list:
		if str(it.get("key", "")) != key:
			continue
		if first.is_empty():
			first = it
		if is_enabled(it):
			return it
	return first


func title() -> String:
	var base: String = SET_TITLES.get(set_name, "명령")
	if parent == "":
		return base
	var p := _find(sets.get(set_name, []), parent)
	return "%s ▸ %s" % [base, str(p.get("label", ""))]


func is_enabled(item: Dictionary) -> bool:
	if item.is_empty() or str(item.get("need", "")) == "later":
		return false
	return enabled_fn.call(item) if enabled_fn.is_valid() else true


## 쓸 수 없는 이유 ("" = 쓸 수 있거나 이유를 모름)
func reason(item: Dictionary) -> String:
	if item.is_empty():
		return ""
	if str(item.get("need", "")) == "later":
		return "다음 작업에서 쓸 수 있습니다"
	return str(reason_fn.call(item)) if reason_fn.is_valid() else ""


func state(item: Dictionary) -> int:
	if item.is_empty() or not state_fn.is_valid():
		return 0
	return int(state_fn.call(item))


## 단축키 → 항목
func item_for_key(key: String) -> Dictionary:
	return _pick(items(), key)


## 칸을 누른다 (단축키·버튼 공통). 실행할 명령 id를 돌려준다 ("" = 하위 칸만 펼침·못 씀)
func press(key: String) -> String:
	return press_item(item_for_key(key))


func press_item(item: Dictionary) -> String:
	if not is_enabled(item):
		return ""
	var id := str(item.id)
	if parent == "" and item.has("sub") and (not expand_fn.is_valid() or bool(expand_fn.call(item))):
		parent = id
		changed.emit()
		if item.get("act", true) == false:
			return ""
	return id


## 명령을 실행한 뒤·대상 고르기가 끝난 뒤: 고르는 중이 아니면 첫 칸으로 돌아간다
func settle(choosing: bool) -> void:
	if choosing or parent == "":
		return
	parent = ""
	changed.emit()


## Esc·뒤로. 돌아갔으면 true
func back() -> bool:
	if parent == "":
		return false
	parent = ""
	changed.emit()
	return true


## 모든 세트의 실행 id (도움말·테스트용)
func all_ids(p_set: String) -> PackedStringArray:
	var out: PackedStringArray = []
	for it: Dictionary in sets.get(p_set, []):
		out.append(str(it.id))
		for s: Dictionary in it.get("sub", []):
			out.append(str(s.id))
	return out


static func _find(list: Array, id: String) -> Dictionary:
	for it: Dictionary in list:
		if str(it.get("id", "")) == id:
			return it
	return {}
