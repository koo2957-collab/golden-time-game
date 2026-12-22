class_name HoseLine
extends RefCounted
## 수관 한 줄: 펌프차에서 관창을 든 조(조장 = 관창수)까지 깔린 호스와 관창 상태.

## 주수 형태 (2026-11-30 — 소방전술1 화재1 제11절 12. 3D 주수 기법): PENCIL = 펜슬링(직사 형태로 끊어 던지듯 화점에 직접 — 실제 진압),
## PULSE = 펄싱(분무를 끊어 상층부 가스층 냉각 — 숏·미디움·롱), PAINT = 페인팅(벽·천장에 살짝 — 열분해·복사열 감소)
enum Pattern { STRAIGHT, FOG, PENCIL, COVER, PULSE, PAINT }

const PATTERN_NAMES := {Pattern.STRAIGHT: "직사", Pattern.FOG: "분무", Pattern.PENCIL: "펜슬링", Pattern.COVER: "엄호", Pattern.PULSE: "펄싱", Pattern.PAINT: "페인팅"}
## 펄싱 종류 (pulse): 숏 1초 이내 · 미디움 1~2초 · 롱 2~5초 끊어서 (교재 203~205쪽)
const PULSE_NAMES: Array[String] = ["숏 펄싱", "미디움 펄싱", "롱 펄싱"]
## 주수 방법 카드의 "3D 주수" (지휘 임무의 nozzle 값 — 관창수가 펄싱·펜슬링·페인팅을 스스로 고른다)
const THREE_D := 99

var id := 0
var vehicle_id := 0
## 연결송수관 방수구에서 연장한 수관이면 방수구 index (-1: 펌프차에서)
var outlet := -1
var crew_id := 0
## 호스가 깔린 셀 (차량 쪽 → 관창 쪽)
var points: Array[Vector3i] = []
var max_cells := 0.0
var at_limit := false

var flowing := false
## 이번 틱에 관창에서 실제로 물이 나갔는가 (WaterSystem._apply_sprays). flowing 은 '방수하라는 지시'라서 방수 위치로 가는 중·
## 충수 전·다른 층·물 끊김에도 참이다 — 물줄기 그림·엄호·경계 판정은 이 값을 본다 (2026-11-24: 걸어가는 조에서 예전 자리로
## 물줄기가 계속 그려져 '사람은 앞을 보는데 물은 옆으로' 나갔다)
var spraying := false
## 경계 관창 (2026-11-24): 바깥 지상에 서서 건물의 창·외벽(target — 위층일 수 있다)으로 올려 쏜다. 건물 안으로 들어가지 않는다.
## 유리는 깨지 않는다 — 열려 있거나 깨진 창이면 물이 안으로 들어가고, 아니면 겉만 적셔 식힌다 (연소확대 방지)
var exterior := false
## 관창을 배치만 해 두었다 — 방수 위치에서 겨눈 채 잠가 두고, 겨눈 곳이 달궈지거나 불꽃이 나오면 연다 (TacticalSystem._step_exterior)
var standby := false
## 방수 위치로 이동 중 (도착하면 물을 쏘기 시작)
var approaching := false
## 보이는 화점이 없을 때 다음으로 전진 위치를 찾을 틱
var next_advance_tick := 0
## 지난 전진 시도를 시작한 칸과 잇따른 헛걸음 수 (2026-11-27): 전진을 지시했는데 제자리면(열기에 막힘·갈 길 없음) 다음 시도를 늦춘다 —
## 5초마다 방수 대형이 풀렸다 다시 서는 것을 막는다
var advance_from := Vector3i(-1, -1, -1)
var advance_fails := 0
var pattern := Pattern.STRAIGHT
## 3D 주수 (2026-11-30): 관창수가 상황에 따라 펄싱·펜슬링·페인팅을 바꿔 쓴다 (WaterSystem._three_d_stage)
var three_d := false
## 펄싱 종류 0 숏 · 1 미디움 · 2 롱
var pulse := 0
## 지금 기법을 이 틱까지는 유지 (자주 바뀌지 않게)
var stage_until := 0
## 지금 3D 기법 이름 (보고용, 바뀔 때만 무전)
var stage_key := ""
## 끊어 쏘는 주수의 쉬는 순간 (화면만 — 물 계산은 평균 사용량)
var burst_off := false
var target := Vector3i.ZERO
## 이번 틱에 실제로 공급된 물의 비율 (0~1, 탱크가 비면 줄어듦)
var flow_fraction := 0.0
## 수관 안에 든 물 (L, 2026-12-22 사용자 결정): 채울 때 탱크에서 빠지고 방수량에는 넣지 않는다. 탱크가 비면 이 물이 먼저 나가고 끊긴다
var fill_l := 0.0
## 물이 약해짐·끊김 무전 (한 번씩): 0 보통, 1 수압 약함 보고함, 2 물 안 나옴 보고함
var flow_warned := 0
## 관창이 향한 방향 (라디안, 셀 좌표계 — NAN = 아직 안 정함). 물줄기는 이 방향 ± 허용각 안으로만 나간다 (2026-12-08).
## 그림도 이 방향으로 서고 관창 앞에서 물이 나온다. 방수 위치로 걸어가면 지워지고, 서면 겨눈 쪽을 보고 선다
var facing := NAN
## 겨눈 곳 쪽으로 몸을 돌리는 중
var turning := false
## 관창수가 겨누고 있는 지점 (셀 좌표). 목표 방 안의 화점을 따라 훑으며 움직인다.
var aim := Vector2.ZERO
## 물이 닿는 지점 (셀 좌표)과 벽 등에 막혔는지
var impact := Vector2.ZERO
var blocked := false
## 물줄기가 닿는 곳(훑을 화점 또는 물이 퍼지는 자리)에 불꽃이 있던 마지막 틱 (-1 = 이번 방수에서는 아직 없음).
## 외부 방수 완료 판정에 쓴다 (TacticalSystem, 2026-11-18)
var flame_tick := -1
## 수관 준비·결합이 끝나는 틱 (기획안 6-1). 그때부터 운전원이 서서히 송수한다 (예비 송수)
var ready_tick := 0
## 물머리 위치 (펌프차 쪽 끝부터 잰 거리, 칸): 거기까지 물이 찼다. 펌프차 쪽부터 차오르며,
## 걸리는 시간 = 호스 안 부피 ÷ 송수량 (docs/motions.md D3, 2026-11-18 — 예전에는 길이와 상관없이 고정 10초)
var water_head := 0.0
## 물머리가 관창에 닿았는가 — 닿아야 방수가 된다. 한 번 찬 호스는 끌고 가도 차 있다
var charged := false
## 휴대 호스 한도를 넘어 차량에서 더 가져오는 중이면 끝나는 틱
var resupply_until := -1
var carried_loads := 1
## 수관을 시작할 곳으로 가는 중 (닿으면 거기서부터 깐다):
##   방수구 수관 = 호스 가방을 들고 방수구까지 (P9) / 펌프차 수관 = 호스를 꺼내러 펌프차 후면까지 (2026-11-21, docs/motions.md E1·D6)
var to_outlet := false
## 펌프차 후면에서 호스를 꺼내는 중이면 끝나는 틱 (-1 = 아님). 그동안 분대는 서 있다 (기획안 6-1 수관 준비 시간)
var fetch_until := -1
## 꺼내는 데 걸리는 전체 틱 (화면 진행 막대)
var fetch_ticks := 0
## 관창을 그 자리에 놓고 떠났다 (2026-11-24 사용자 결정 — 긴급 철수·공기호흡기 교체): 호스는 깔린 그대로, 관창은 points 끝에.
## crew_id 는 놓고 간 조 (교대조가 이어받으면 그 조로 바뀐다)
var dropped := false
## 놓인 관창으로 호스를 따라 가는 중 (닿으면 다시 잡는다 — 교체 뒤 재진입 · 교대조 인수)
var to_nozzle := false
## 철수하며 호스를 거두는 중 (관창 쪽부터 걷으며 펌프차로 돌아간다. 다 거두면 수관이 없어진다)
var recovering := false
## 관창으로 가기·거두기를 시작한 틱 (정한 시간 안에 못 하면 놓인 수관으로 되돌린다)
var detach_tick := -1
## 관창을 잡으면 바로 거두며 나온다 (놓인 수관 '수관 회수' 지시, 2026-12-11)
var recover_after := false
## 쏘던 관창을 놓은 틱 (-1 = 아님). 다시 잡으면 그 사이를 '방수 공백'으로 적는다 (디브리핑)
var idle_from := -1
## 방수 지시를 마지막으로 접은 틱 (stop_spray) — 같은 틱에 관창을 놓으면 쏘던 관창을 놓은 것으로 본다
var stopped_tick := -1


## 조가 손에 들고 있는 수관인가 (놓고 갔거나 관창으로 가는 중·거두는 중이면 아니다)
func held() -> bool:
	return not dropped and not to_nozzle and not recovering


func pattern_name() -> String:
	var n: String = PULSE_NAMES[clampi(pulse, 0, 2)] if pattern == Pattern.PULSE else PATTERN_NAMES[pattern]
	return "3D 주수 — %s" % n if three_d else n


func length_cells() -> float:
	var total := 0.0
	for k in range(1, points.size()):
		var a := points[k - 1]
		var b := points[k]
		if a.z == b.z:
			total += Vector2(a.x, a.y).distance_to(Vector2(b.x, b.y))
		else:
			total += 6.0  # 계단 한 층 (약 3m)
	return total
