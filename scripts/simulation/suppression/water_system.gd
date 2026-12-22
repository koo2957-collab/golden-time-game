class_name WaterSystem
extends RefCounted
## 물 공급과 방수.
## - 차량: 탱크 물, 소화전 점령(계속 공급), 물탱크차 → 펌프차 급수 (SOP 200-3.1)
## - 수관: 펌프차에서 관창 조까지 깔리고, 조가 움직이면 따라 늘어난다. 적재 길이를 넘으면 더 못 간다 (SOP 208)
## - 방수: 직사(멀리, 가연물 냉각) / 분무(가까이, 고온 가스 냉각). 벽에 막히면 그 앞까지만 닿는다 (SOP 206)
## - 불이 없는 곳에 뿌린 물은 수손으로 누적된다 (SOP 205-3.1)

const EMPTY_TANK_L := 0.5
## 방수포 (같은 차의 관창과 물을 나눈다 — SimWorld 가 넣는다)
var monitors: MonitorSystem
## 수관을 채우는 데 쓴 물 모두 (L) — 방수량에 넣지 않는다 (디브리핑 '수관 채움', 2026-12-22)
var hose_fill_total_l := 0.0
var _hose_l_per_m := 1.26
var _hose_fill_lpm := 200.0
var _weak_ratio := 0.3
## 관창수가 물줄기를 옮기는 속도 (셀/초)
const SWEEP_CELLS_PER_S := 6.0
## 다가가서 쏠 때 사거리의 이 비율 안까지 들어간다 (끝자락에서 쏘지 않도록)
const APPROACH_RANGE_RATIO := 0.8
## 방수구에 닿았다고 보는 거리 (칸) — 방수구함 앞에서 결합하는 범위, 게임 설정값
const OUTLET_REACH_CELLS := 3.0
## 보이는 화점이 없을 때 전진할 위치를 다시 찾는 간격 (틱)
const ADVANCE_EVERY_TICKS := 50
## 차량 이동 가능 여부를 볼 때 표본 간격과 최소 이동 거리 (셀)
const VEHICLE_SAMPLE_CELLS := 0.5
const VEHICLE_MIN_MOVE_CELLS := 0.5

var building: BuildingData
var units: UnitSystem
var pathfinder: Pathfinder
var fire: FireSim
var events: SimEventLog
var hoses: Array[HoseLine] = []
## 고장(사용 불가) 소화전 index (시나리오 water.hydrants_out)
var hydrants_out: Array[int] = []
## 송수구에 연결한 펌프차 id (-1: 없음). 연결되면 층별 방수구에서 수관을 연장할 수 있다 (SOP 200-3.3.1)
var fdc_vehicle := -1
## 옥내소화전 수조에 남은 물 (ℓ). 송수구가 연결되면 펌프차 물을 쓴다 (R10)
var indoor_tank_l := 0.0
## 옥내소화전 물을 쓰는 수관의 vehicle_id
const INDOOR := -2
var _indoor_empty_logged := false
## 소화전을 점령하면 이어서 중계 송수할 펌프차 (차량 id -> 받을 펌프차 id) — 후착대 운전원 (SOP 200-3.1.2.2, 2026-11-30)
var relay_after_hydrant: Dictionary = {}
## (level, cell) -> 들어가도 되는 칸인지. 방수 위치를 고를 때 열기가 심한 칸을 피한다.
var safe_cell := Callable()

var _cell_m: float
var _water_kj: float
var _hydrant_lpm: float
## 물탱크 소모·급수 압축 배율 (fire_params water_time_scale — 효과는 그대로, 탱크에서 빠지고 차는 양에만)
var water_scale := 1.0
var _req_per_mw: float
var _critical_per_m2: float
## 현장 작업 시간 (data fire_params task_times)
var _tt: Dictionary = {}
var _fog_mix: float
## 방수 밀림 (fire_params push_*)
var _push_fog := 0.0
var _push_straight := 0.0
var _push_vented_ratio := 0.3
var _push_min_t := 150.0
var _push_rate := 0.05
var _push_warned: Dictionary = {}
## 방수 중 전진 (fire_params advance_*)
var _advance_min_m := 1.0
var _advance_backoff_ticks := 400
## 수증기 열 균형 파괴를 알린 구획
var _steam_warned: Dictionary = {}
var _short_ticks: int
## 방수량이 모자라기 시작한 틱 (구획 index -> tick) / 보고한 구획
var _short_since: Dictionary = {}
var _short_reported: Dictionary = {}
## 잔량 25% 경고를 한 차량
var _low_warned: Dictionary = {}
const LOW_TANK_RATIO := 0.25
var _hydrant_range: float
## 송수구 연결 거리 (칸) — fire_params fdc_range_m
var _fdc_range := 25.0
var _supply_range: float
## 수관 시작점: 펌프차 후면에서 이만큼 뒤 (칸)
var _port_behind: float
var _drag_factor: float
## (crew_id) -> bool : 그 조가 놓인 관창을 잡으러(건물 안으로) 가도 되는가. SimWorld 가 CommandSystem.can_take_hose 로 잇는다
var take_allowed := Callable()
## 호스를 거두며 돌아가는 속도 비율 · 놓인 관창을 다시 잡는 거리 (칸)
var _recover_factor := 0.45
var _nozzle_reach := 1.5
## 관창으로 가기·거두기 시간 한도 (틱) · 거둔 것으로 보는 거리 · 다 거둔 것으로 보는 거리 (칸)
var _detach_limit := 1800
var _recover_reach := 1.5
var _recover_done := 2.0
var _damage_temp: float
var _range := {}  # Pattern -> 셀
var _swing_straight := 0.26
var _swing_fog := 0.0
var _turn_trigger := 0.2
var _turn_rate := 0.78
## 물줄기를 막는 가구 높이 {Vector3i(x, y, 층): m} · 관창 높이(선 자세·낮은 자세) · 차체가 막는가 (data/fire/fire_params.json)
var _furn_h: Dictionary = {}
var _nozzle_h := 1.0
var _nozzle_low_h := 0.7
var _vehicles_block := true
## 경계 관창이 위층을 겨눌 때 층마다 치는 높이 (m — fire_params exterior_floor_height_m)
var _ext_floor_m := 3.0
## 주수 형태별 물 사용 비율 (펜슬링은 끊어 쏜다)
var _flow := {HoseLine.Pattern.STRAIGHT: 1.0, HoseLine.Pattern.FOG: 1.0}
var _cover_cells := 5.0
## 호스에 물이 차오르는 속도 (칸/초)
var _charge_cells_per_s := 0.0
## 예비 송수 (2026-12-10 사용자 결정): 대원이 호스를 깔며 걷는 동안 물머리는 깔린 끝에서 이만큼(칸) 뒤에서 멈춘다
var _precharge_gap_cells := 0.0
var _radius := {}
var _fuel_eff := {}
var _gas_eff := {}
## 화점진압 진입 거리 (칸, Pattern -> 칸 — 없는 주수 형태는 물만 닿으면 된다) · 직사 거리 효과 (2026-11-30 사용자: 문 앞에서 바로 쏴 꺼졌다)
var _attack := {}
var _straight_full := 12.0
var _straight_far_eff := 1.0
## 화점을 못 볼 때 가연물에 닿는 물 비율 (SOP 202-1.5, 206-2.2)
var _blind_fuel := 1.0
## (level, x, y) -> 그 칸을 대원이 직접 보거나 열화상으로 보는가. SimWorld 가 Perception 으로 잇는다 (없으면 다 보인다)
var can_see := Callable()
## 3D 주수 (2026-11-30, 소방전술1 화재1 제11절 12): 펄싱 종류별 물 사용 비율·끊어 쏘는 [켬, 쉼] 초, 기법을 고르는 온도, 유지 시간, 70㎡ 한계
var _pulse_flow: Array[float] = [0.2, 0.4, 0.7]
var _burst := {}
var _3d_short_c := 150.0
var _3d_medium_c := 300.0
var _3d_long_c := 500.0
var _3d_paint_c := 100.0
var _3d_dwell := {}
var _3d_max_area := 70.0
var _paint_rate := 0.08
var _3d_radio_ticks := 300
var _pulse_reach := 5.0
var _t_amb := 20.0
## 3D 주수 70㎡ 넘는 방을 알린 (조, 방)
var _big_warned: Dictionary = {}


func _init(p_building: BuildingData, p_units: UnitSystem, p_pathfinder: Pathfinder, p_fire: FireSim, config: FireConfig, p_events: SimEventLog) -> void:
	building = p_building
	units = p_units
	pathfinder = p_pathfinder
	fire = p_fire
	events = p_events
	_cell_m = building.cell_size_m
	_water_kj = config.value("water_cooling_kj_per_l")
	_hydrant_lpm = config.value("hydrant_lpm")
	water_scale = maxf(0.01, float(config.value("water_time_scale"))) if config.params.has("water_time_scale") else 1.0
	_req_per_mw = config.value("required_flow_lps_per_mw") * 60.0
	_critical_per_m2 = config.value("critical_flow_lpm_per_m2")
	_tt = config.params.get("task_times", {})
	_fog_mix = config.value("fog_no_vent_mix_per_s")
	_push_fog = config.value("push_fog")
	_push_straight = config.value("push_straight")
	_push_vented_ratio = config.value("push_vented_ratio")
	_push_min_t = config.value("push_min_t_c")
	_push_rate = config.value("push_rate_per_s")
	_advance_min_m = config.value("advance_min_move_m")
	_advance_backoff_ticks = roundi(float(config.value("advance_backoff_max_s")) / SimClock.TICK_DT)
	_short_ticks = roundi(config.value("flow_short_report_s") / SimClock.TICK_DT)
	_hydrant_range = config.value("hydrant_range_m") / _cell_m
	_hydrant_max_lines = int(config.value("hydrant_max_lines"))
	_fdc_range = config.value("fdc_range_m") / _cell_m
	_supply_range = config.value("supply_range_m") / _cell_m
	_drag_factor = config.value("hose_drag_speed_factor")
	_recover_factor = config.value("hose_recover_speed_factor") if config.params.has("hose_recover_speed_factor") else 0.45
	_nozzle_reach = (config.value("nozzle_reach_m") if config.params.has("nozzle_reach_m") else 0.75) / _cell_m
	_detach_limit = roundi((config.value("hose_detach_limit_s") if config.params.has("hose_detach_limit_s") else 180.0) / SimClock.TICK_DT)
	_recover_reach = (config.value("hose_recover_reach_m") if config.params.has("hose_recover_reach_m") else 0.75) / _cell_m
	_recover_done = (config.value("hose_recover_done_m") if config.params.has("hose_recover_done_m") else 1.0) / _cell_m
	_port_behind = config.value("hose_port_behind_m") / _cell_m
	indoor_tank_l = p_building.indoor_tank_l
	_damage_temp = config.value("water_damage_temp_c")
	# 물줄기를 막는 가구 높이 (2026-11-24): 칸마다 그 칸 가구의 높이 {Vector3i(x, y, 층): m}
	_nozzle_h = config.value("nozzle_height_m") if config.params.has("nozzle_height_m") else 1.0
	_nozzle_low_h = config.value("nozzle_height_low_m") if config.params.has("nozzle_height_low_m") else 0.7
	_vehicles_block = config.params.has("vehicle_blocks_water") and config.value("vehicle_blocks_water") > 0.0
	_ext_floor_m = config.value("exterior_floor_height_m") if config.params.has("exterior_floor_height_m") else 3.0
	var heights: Dictionary = config.params.get("furniture_height_m", {}).get("value", {})
	for lv: int in building.levels():
		for item: Dictionary in building.furniture(lv):
			var fh := float(heights.get(str(item.get("name", "")), 0.0))
			if fh <= 0.0:
				continue
			var r: Rect2i = item.rect
			for y in range(r.position.y, r.end.y):
				for x in range(r.position.x, r.end.x):
					var key := Vector3i(x, y, lv)
					_furn_h[key] = maxf(fh, float(_furn_h.get(key, 0.0)))
	_range[HoseLine.Pattern.STRAIGHT] = config.value("straight_range_m") / _cell_m
	_range[HoseLine.Pattern.FOG] = config.value("fog_range_m") / _cell_m
	_radius[HoseLine.Pattern.STRAIGHT] = config.value("straight_radius_m") / _cell_m
	_radius[HoseLine.Pattern.FOG] = config.value("fog_radius_m") / _cell_m
	_fuel_eff[HoseLine.Pattern.STRAIGHT] = config.value("straight_fuel_eff")
	_fuel_eff[HoseLine.Pattern.FOG] = config.value("fog_fuel_eff")
	_gas_eff[HoseLine.Pattern.STRAIGHT] = config.value("straight_gas_eff")
	_gas_eff[HoseLine.Pattern.FOG] = config.value("fog_gas_eff")
	# 펜슬링·3D·엄호 (R11)
	for pair in [[HoseLine.Pattern.PENCIL, "pencil"], [HoseLine.Pattern.COVER, "cover"], [HoseLine.Pattern.PULSE, "pulse"], [HoseLine.Pattern.PAINT, "paint"]]:
		_range[pair[0]] = config.value(pair[1] + "_range_m") / _cell_m
		_radius[pair[0]] = config.value(pair[1] + "_radius_m") / _cell_m
		_fuel_eff[pair[0]] = config.value(pair[1] + "_fuel_eff")
		_gas_eff[pair[0]] = config.value(pair[1] + "_gas_eff")
		_flow[pair[0]] = config.value(pair[1] + "_flow_factor")
	_cover_cells = config.value("cover_protect_m") / _cell_m
	# 화점 접근 (2026-11-30): 직사·분무는 화점 가까이 진입, 직사는 멀수록 효과가 준다, 화점을 못 보면 가스층만 식힌다
	var opt := func(key: String, fallback: float) -> float: return config.value(key) if config.params.has(key) else fallback
	_attack[HoseLine.Pattern.STRAIGHT] = opt.call("straight_attack_m", 1000.0) / _cell_m
	_attack[HoseLine.Pattern.FOG] = opt.call("fog_attack_m", 1000.0) / _cell_m
	_straight_full = opt.call("straight_full_m", 1000.0) / _cell_m
	_straight_far_eff = opt.call("straight_far_eff", 1.0)
	_blind_fuel = opt.call("blind_fuel_ratio", 1.0)
	_attack[HoseLine.Pattern.PENCIL] = opt.call("pencil_attack_m", 1000.0) / _cell_m
	# 3D 주수 (2026-11-30)
	_pulse_flow = [opt.call("pulse_short_flow", 0.2), opt.call("pulse_medium_flow", 0.4), opt.call("pulse_long_flow", 0.7)]
	# 관창 방향 (2026-12-08): 직사 계열은 좁게 돌려 겨누고, 분무 계열은 앞으로만
	_swing_straight = deg_to_rad(opt.call("straight_swing_deg", 15.0))
	_swing_fog = deg_to_rad(opt.call("fog_swing_deg", 0.0))
	_turn_trigger = deg_to_rad(opt.call("spray_turn_deg", 12.0))
	_turn_rate = deg_to_rad(opt.call("spray_turn_dps", 45.0))
	for k: String in ["pulse_short", "pulse_medium", "pulse_long", "pencil"]:
		_burst[k] = [opt.call(k + "_on_s", 1.0), opt.call(k + "_off_s", 1.0)]
	_3d_short_c = opt.call("three_d_short_c", 150.0)
	_3d_medium_c = opt.call("three_d_medium_c", 300.0)
	_3d_long_c = opt.call("three_d_long_c", 500.0)
	_3d_paint_c = opt.call("three_d_paint_wall_c", 100.0)
	for k: String in ["pulse", "pencil", "paint"]:
		_3d_dwell[k] = roundi(opt.call("three_d_" + k + "_dwell_s", 4.0) / SimClock.TICK_DT)
	_3d_max_area = opt.call("three_d_max_area_m2", 70.0)
	_paint_rate = opt.call("paint_wall_cool_per_s", 0.08)
	_3d_radio_ticks = roundi(opt.call("three_d_radio_repeat_s", 30.0) / SimClock.TICK_DT)
	_pulse_reach = opt.call("pulse_reach_m", 2.5) / _cell_m
	_t_amb = config.value("ambient_temp_c")
	# 물머리 속도 (칸/초) = 송수량 ÷ 호스 1m의 부피 (D3). 40mm면 1m에 약 1.26L, 1본 15m에 약 19L
	var liters_per_m := PI * pow(config.value("hose_diameter_mm") / 2000.0, 2.0) * 1000.0
	_hose_l_per_m = liters_per_m
	_hose_fill_lpm = config.value("hose_charge_lpm")
	_weak_ratio = config.value("nozzle_weak_ratio") if config.params.has("nozzle_weak_ratio") else 0.3
	_charge_cells_per_s = config.value("hose_charge_lpm") / 60.0 / liters_per_m / _cell_m
	_precharge_gap_cells = config.value("precharge_gap_m") / _cell_m


# --- 조회 ---

func hose_of_crew(crew_id: int) -> HoseLine:
	for h in hoses:
		if h.crew_id == crew_id:
			return h
	return null


func hoses_of_vehicle(vehicle_id: int) -> Array[HoseLine]:
	var out: Array[HoseLine] = []
	for h in hoses:
		if h.vehicle_id == vehicle_id:
			out.append(h)
	return out


## p(셀 좌표) 근처의 소화전 index. 없으면 -1.
## 소화전 하나에 붙을 수 있는 수관 수 (2026-12-22 사용자 결정 2개 — fire_params hydrant_max_lines)
var _hydrant_max_lines := 2


## 소화전 hydrant 에 붙었거나 붙이는 중인 차 수 (except_id 차는 빼고)
func hydrant_lines(hydrant: int, except_id := -1) -> int:
	var n := 0
	for v in units.vehicles:
		if v.id == except_id or v.away:
			continue
		if v.hydrant == hydrant or (not v.work.is_empty() and str(v.work.kind) == "hydrant" and int(v.work.target) == hydrant):
			n += 1
	return n


## 소화전에 더 붙일 자리가 없는가
func hydrant_full(hydrant: int, except_id := -1) -> bool:
	return hydrant_lines(hydrant, except_id) >= _hydrant_max_lines


func hydrant_near(p: Vector2, radius := 1.2) -> int:
	for k in building.hydrants.size():
		if (Vector2(building.hydrants[k]) + Vector2(0.5, 0.5)).distance_to(p) <= radius:
			return k
	return -1


func vehicle_at(p: Vector2) -> int:
	for v in units.vehicles:
		if not v.away and v.contains(p):
			return v.id
	return -1


func range_cells(pattern: HoseLine.Pattern) -> float:
	return _range[pattern]


func radius_cells(pattern: HoseLine.Pattern) -> float:
	return _radius[pattern]


# --- 명령 ---

## 차량 이동: 목표 지점을 차체 축에 투영해 그만큼 전진(앞쪽) 또는 후진(뒤쪽)한다.
## 차체가 차도를 벗어나거나 다른 차량과 겹치기 직전에서 멈춘다. 수관이 연결된 펌프차는 움직일 수 없다.
func order_vehicle_move(vehicle_id: int, target: Vector2i, tick: int) -> bool:
	var v := units.get_vehicle(vehicle_id)
	if v == null:
		return false
	if not hoses_of_vehicle(vehicle_id).is_empty():
		events.add(tick, "vehicle_locked", {"vehicle": _name(v), "driver": v.driver_label()})
		return false
	var along := (Vector2(target) + Vector2(0.5, 0.5) - v.pos).dot(v.heading)
	var reach := _clear_distance(v, along)
	if absf(reach) < VEHICLE_MIN_MOVE_CELLS:
		if absf(along) >= VEHICLE_MIN_MOVE_CELLS:
			events.add(tick, "vehicle_blocked", {"vehicle": _name(v), "driver": v.driver_label()})
		return false
	var cut := links_broken_by_move(vehicle_id)
	v.drive(reach)
	v.pending_hydrant = -1
	v.pending_supply = -1
	# 지휘관이 차를 다른 곳으로 보내면 운전원의 자동 중계도 그만둔다 (지휘관 지시가 먼저)
	relay_after_hydrant.erase(v.id)
	_disconnect(v, tick)
	# 급수가 끊겼으면 운전원이 알린다 (2026-12-08 사용자: 차를 옮기면 급수가 끊긴다 — 판단 결과가 보이게)
	if not cut.is_empty():
		events.add(tick, "vehicle_moved_cut", {"vehicle": _name(v), "driver": v.driver_label(), "links": ", ".join(cut)})
	return true


## 중계 송수 (펌프차 → 펌프차, SOP 200-3.1.2.2 "선착대에 급수"·205 7.1.1 중계대형): 보내는 펌프차는 그 자리(소화전 옆)에 서서
## 받는 펌프차까지 수관을 깐다 — 물탱크차 급수와 같은 '급수 연결' 작업·그림. 수관 적재 길이보다 멀면 하지 않는다
func connect_relay(from_id: int, to_id: int, tick: int) -> bool:
	var v := units.get_vehicle(from_id)
	var p := units.get_vehicle(to_id)
	# 받는 차: 펌프차 또는 물탱크차 (2026-12-22 사용자: 후착 펌프차도 앞의 펌프차나 물탱크차에 급수 연결)
	if v == null or p == null or v == p or v.relay_lpm <= 0.0 or p.away or v.away or not (p.is_pump() or p.tank_capacity > 0.0):
		return false
	if v.supply_to == to_id:
		return false
	var d := v.pos.distance_to(p.pos)
	if d > _supply_range and d > v.hose_max_cells:
		_too_far(v, "supply_too_far", d, tick, p)
		return false
	_start_work(v, "supply", to_id, v.pos.distance_to(p.pos) * _cell_m, tick)
	return true


## 이 펌프차가 다른 차에게서 물을 받고 있는가 (물탱크차 급수·중계 송수)
func fed_by_vehicle(pump_id: int) -> bool:
	return units.vehicles.any(func(t: Vehicle) -> bool: return t.supply_to == pump_id)


## 차체 축 방향으로 along(셀)만큼 갈 때, 실제로 갈 수 있는 거리
func _clear_distance(v: Vehicle, along: float) -> float:
	var dir := signf(along)
	var best := 0.0
	var s := 0.0
	while absf(s) + VEHICLE_SAMPLE_CELLS <= absf(along):
		s += dir * VEHICLE_SAMPLE_CELLS
		if not _vehicle_can_be_at(v, v.pos + v.heading * s):
			return best
		best = s
	if _vehicle_can_be_at(v, v.pos + v.heading * along):
		best = along
	return best


## 차량이 center에 설 수 있는가 (차도 안, 다른 차량과 겹치지 않음)
func vehicle_can_be_at(v: Vehicle, center: Vector2) -> bool:
	return _vehicle_can_be_at(v, center)


func _vehicle_can_be_at(v: Vehicle, center: Vector2) -> bool:
	var body := v.footprint(center)
	if not pathfinder.vehicle_fits(body):
		return false
	for other in units.vehicles:
		if other != v and not Geometry2D.intersect_polygons(body, other.footprint()).is_empty():
			return false
	return true


## 소화전 점령: 차는 그 자리에 둔다 (2026-12-08 사용자 결정 — 한 번 세운 차는 후착대가 계속 오고 방수 중에는 옮길 수 없어,
## 실무에서는 차를 옮기기보다 수관을 깐다. SOP 200-3.1.2.2 "소화전 점령 및 수관을 전개하여"). 흡수관 거리(hydrant_range_m) 안이면
## 바로 결합, 그보다 멀면 운전원이 차에 실린 수관(hose_sections × hose_section_m) 안에서 깔아 연결한다 — 시간은 수관 본수만큼.
## 그보다 멀면 하지 않고 "수관이 모자란다"고 알린다 (차를 옮기는 것은 지휘관이 땅 우클릭으로 따로 정한다). 시작했으면 true
func connect_hydrant(vehicle_id: int, hydrant: int, tick: int) -> bool:
	var v := units.get_vehicle(vehicle_id)
	if v == null or hydrant < 0 or hydrant >= building.hydrants.size():
		return false
	if v.hydrant == hydrant:
		return false
	if hydrant_full(hydrant, v.id):
		events.add(tick, "hydrant_full", {"vehicle": _name(v), "driver": v.driver_label(), "max": _hydrant_max_lines})
		return false
	var d := _hydrant_distance(v, hydrant)
	if d > _hydrant_range and d > v.hose_max_cells:
		_too_far(v, "hydrant_too_far", d, tick)
		return false
	_start_work(v, "hydrant", hydrant, d * _cell_m, tick)
	return true


## 물탱크차 → 펌프차 급수: 차는 그 자리에 두고 물탱크차 수관(hose_sections × hose_section_m, 2026-12-08 사용자: 15m 10본) 안에서
## 깔아 연결한다. 그보다 멀면 하지 않고 알린다. 시작했으면 true
func connect_supply(tanker_id: int, pump_id: int, tick: int) -> bool:
	var t := units.get_vehicle(tanker_id)
	var p := units.get_vehicle(pump_id)
	# 받는 차: 펌프차 또는 물탱크차 (2026-12-22 사용자 결정 — 물은 고른 차 → 누른 차)
	if t == null or p == null or t == p or t.transfer_lpm <= 0.0 or not (p.is_pump() or p.tank_capacity > 0.0):
		return false
	var d := t.pos.distance_to(p.pos)
	if d > _supply_range and d > t.hose_max_cells:
		_too_far(t, "supply_too_far", d, tick, p)
		return false
	_start_work(t, "supply", pump_id, d * _cell_m, tick)
	return true


## 수관이 모자라 급수 연결을 하지 못함: 운전원이 몇 본 모자란지 알린다
func _too_far(v: Vehicle, kind: String, dist_cells: float, tick: int, to: Vehicle = null) -> void:
	var sec := float(_tt.get("hose_length_m", 15.0))
	var have := floori(v.hose_max_cells * _cell_m / sec)
	var need := ceili(dist_cells * _cell_m / sec)
	var ctx := {"vehicle": _name(v), "driver": v.driver_label(), "dist_m": roundi(dist_cells * _cell_m), "have": have, "short": maxi(1, need - have)}
	if to:
		ctx["to"] = _name(to)
	events.add(tick, kind, ctx)


## 급수 연결에 드는 수관 [본수, 거리 m] — 화면의 미리보기 글(우클릭 대상 안내)이 쓴다. 너무 멀면 본수가 음수(모자란 본수 × -1)
func supply_plan(v: Vehicle, dist_cells: float, hydrant := false) -> Array:
	var sec := float(_tt.get("hose_length_m", 15.0))
	var dist_m := dist_cells * _cell_m
	if hydrant and dist_cells <= _hydrant_range:
		return [0, roundi(dist_m)]
	var need := ceili(maxf(dist_m, 0.1) / sec)
	if dist_cells > v.hose_max_cells and not (not hydrant and dist_cells <= _supply_range):
		return [-maxi(1, need - floori(v.hose_max_cells * _cell_m / sec)), roundi(dist_m)]
	return [need, roundi(dist_m)]


## 급수 연결 예상 시간 (초) — 미리보기 글. _start_work 와 같은 계산 (차 옆에 도울 조가 있으면 둘이서)
func supply_seconds(v: Vehicle, dist_cells: float, hydrant := false) -> float:
	return _work_base_s(hydrant, dist_cells * _cell_m) * (1.0 if _helper_crew(v) >= 0 else 2.0)


## 급수 연결 작업에 쓰는 수관 본수 (차 쪽 결합 여유 1본 포함)
func _work_lengths(dist_m: float) -> int:
	return ceili(maxf(dist_m, 0.1) / float(_tt.get("hose_length_m", 15.0))) + 1


## 급수 연결 작업의 2인 기준 시간 (초): 수관 본수만큼 펴기 + 양쪽 결합 (+ 소화전 점령)
func _work_base_s(hydrant: bool, dist_m: float) -> float:
	var base := float(_tt.get("hose_length_s", 15.0)) * _work_lengths(dist_m) + float(_tt.get("coupling_s", 5.0)) * 2.0
	if hydrant:
		base += float(_tt.get("hydrant_occupy_s", 20.0))
	return base


## 소화전에서 차체까지의 거리 (칸) — 미리보기
func hydrant_distance(v: Vehicle, hydrant: int) -> float:
	return _hydrant_distance(v, hydrant)


## 이 차를 옮기면 끊기는 급수 연결 (소화전·물탱크차 급수·중계 송수 — 보내는 쪽과 받는 쪽 모두). 없으면 빈 목록
func links_broken_by_move(vehicle_id: int) -> PackedStringArray:
	var out := PackedStringArray()
	var v := units.get_vehicle(vehicle_id)
	if v == null:
		return out
	if v.hydrant >= 0:
		out.append("소화전")
	if v.supply_to >= 0:
		var p := units.get_vehicle(v.supply_to)
		if p:
			out.append("%s 급수" % _name(p))
	for t in units.vehicles:
		if t.supply_to == v.id:
			out.append("%s에서 받는 급수" % _name(t))
	if v.work.get("kind", "") in ["hydrant", "supply"]:
		out.append("하고 있던 %s" % str(v.work.get("label", "급수 연결")))
	return out


## 송수구 연결: 펌프차가 송수구 가까이(소화전 연결 거리의 1.5배, 수관 한 본 안) 있으면 연결한다
func connect_fdc(vehicle_id: int, tick: int) -> bool:
	var v := units.get_vehicle(vehicle_id)
	if v == null or not v.is_pump() or not building.has_standpipe():
		return false
	if v.distance_to_body(Vector2(building.fdc) + Vector2(0.5, 0.5)) > _fdc_range:
		events.add(tick, "fdc_too_far", {"vehicle": _name(v), "driver": v.driver_label()})
		return false
	fdc_vehicle = vehicle_id
	events.add(tick, "fdc_connected", {"vehicle": _name(v), "driver": v.driver_label()})
	return true


## 방수구에서 수관 연장: 송수구에 연결된 펌프차의 물을 쓴다. 수관 길이는 방수구 적재분(outlet_hose_m)
func lay_hose_outlet(crew_id: int, outlet: int, tick: int, report := true) -> bool:
	var c := units.get_crew(crew_id)
	if c == null or outlet < 0 or outlet >= building.outlets.size() or hose_of_crew(crew_id) != null:
		return false
	# 송수구가 연결되지 않았어도 옥내소화전 수조에 물이 있으면 쓴다 (SOP 235)
	var indoor := fdc_vehicle < 0 and building.indoor_lpm > 0.0 and indoor_tank_l > 0.0
	if fdc_vehicle < 0 and not indoor:
		if report:
			events.add(tick, "fdc_not_connected", {"crew": _crew_name(c)})
		return false
	var o := building.outlets[outlet]
	var start := pathfinder.nearest_walkable(o.z, Vector2i(o.x, o.y))
	var path := pathfinder.find_path(Vector3i(start.x, start.y, o.z), c.leader.cell3())
	if path.is_empty():
		return false
	var h := HoseLine.new()
	h.id = hoses.size()
	h.vehicle_id = INDOOR if indoor else fdc_vehicle
	h.crew_id = crew_id
	h.outlet = outlet
	h.max_cells = building.outlet_hose_m / _cell_m
	# 방수구에서 멀리 있으면 (다른 층·건물 밖) 호스 가방을 들고 방수구까지 올라가서 거기서 깐다.
	# 예전에는 방수구에서 대원 위치(건물 밖)까지 호스를 깔아, 계단을 오르기도 전에 호스 길이 한계에 묶였다 (P9 봇 점검)
	if not _at_outlet(c, h):
		h.to_outlet = true
		h.points = [Vector3i(start.x, start.y, o.z)] as Array[Vector3i]
		h.ready_tick = 1 << 40
		hoses.append(h)
		units.order_move([crew_id] as Array[int], Vector3i(start.x, start.y, o.z), pathfinder)
		events.add(tick, "hose_to_outlet", {"crew": _crew_name(c), "level": building.floor_name(o.z)})
		return true
	h.points = path
	_set_hose_timing(h, c, tick, true)
	if h.length_cells() > h.max_cells:
		if report:
			events.add(tick, "hose_too_short", {"crew": _crew_name(c)})
		return false
	hoses.append(h)
	for ff in c.members():
		ff.speed_factor = _drag_factor
	events.add(tick, "hose_outlet_laid", {"crew": _crew_name(c), "level": building.floor_name(o.z), "indoor": indoor})
	return true


## 조장이 수관을 시작할 곳 가까이(같은 층 OUTLET_REACH_CELLS 안)에 있는가 — 방수구 수관은 방수구, 펌프차 수관은 차 후면(첫 칸)
func _at_outlet(c: Crew, h: HoseLine) -> bool:
	var o := building.outlets[h.outlet] if h.outlet >= 0 else h.points[0]
	return c.leader.level == o.z and c.leader.pos.distance_to(Vector2(o.x, o.y) + Vector2(0.5, 0.5)) <= OUTLET_REACH_CELLS


## 수관을 시작할 곳에 닿았다: 거기서부터 수관을 깔고(결합·충수 시간 시작) 방수 위치로 간다.
## 방수구 = 호스 가방을 풀어 결합 / 펌프차 후면 = 호스를 꺼낸다 (그동안 서 있다 — _begin_fetch)
func _connect_at_outlet(h: HoseLine, c: Crew, tick: int) -> void:
	h.to_outlet = false
	var start := h.points[0]
	var path := pathfinder.find_path(start, c.leader.cell3())
	h.points = path if not path.is_empty() else [start] as Array[Vector3i]
	_set_hose_timing(h, c, tick, h.outlet >= 0)
	for ff in c.members():
		ff.speed_factor = _drag_factor
	if h.outlet >= 0:
		events.add(tick, "hose_outlet_laid", {"crew": _crew_name(c), "level": building.floor_name(start.z), "indoor": h.vehicle_id == INDOOR})
	else:
		_begin_fetch(h, c, tick)
		events.add(tick, "hose_laid", {"crew": _crew_name(c), "vehicle": _name(units.get_vehicle(h.vehicle_id))})
	# 방수 지시를 받고 꺼내 왔다: 방수 위치로 간다. 닿는 자리가 없으면(다른 층의 창 등) 방수를 접는다 —
	# 전에는 접지 않아 차 뒤에 선 채 '방수 중'으로 남아 탱크 물만 비웠다 (2026-11-24)
	if (h.flowing or h.standby) and not _approach(h, c, tick):
		stop_spray(c.id, tick)


## 펌프차 후면에서 호스를 꺼낸다 (docs/motions.md E1): 수관 준비 시간(crew_hose_prep_s, 혼자면 2배) 동안 분대가 서 있고,
## 끝나면 깔면서 간다 (_update_hoses). 결합 시간은 그 뒤 걸으면서 흐른다 (ready_tick = 준비 + 결합)
func _begin_fetch(h: HoseLine, c: Crew, tick: int) -> void:
	var prep := float(_tt.get("crew_hose_prep_s", 20.0)) * (2.0 if c.able_workers() <= 1 else 1.0)
	h.fetch_ticks = roundi(prep / SimClock.TICK_DT)
	h.fetch_until = tick + h.fetch_ticks
	for ff in c.members():
		ff.speed_factor = 0.0


## 수관이 시작하는 칸: 펌프차 후면 방수구 바로 뒤 (2026-11-21 — 예전에는 차 가운데)
func hose_start_cell(v: Vehicle) -> Vector2i:
	var rear: Vector2 = v.rear_point(_port_behind)
	var cell := pathfinder.nearest_walkable(v.level, Vector2i(floori(rear.x), floori(rear.y)))
	# 차 뒤가 지도 밖이면 차 자리에서
	return cell if cell != Pathfinder.NO_CELL else pathfinder.nearest_walkable(v.level, v.cell())


## 수관 연장: 분대가 펌프차 후면으로 가서 호스를 꺼내고(준비 시간 동안 서 있다), 거기서부터 깔면서 간다
## (2026-11-21, docs/motions.md E1·D6 — 예전에는 대원이 서 있는 자리까지 호스가 한 번에 생겼다).
## 이미 차 후면에 있으면 바로 꺼내기 시작한다
func lay_hose(crew_id: int, vehicle_id: int, tick: int) -> bool:
	var c := units.get_crew(crew_id)
	var v := units.get_vehicle(vehicle_id)
	if c == null or v == null or not v.is_pump() or hose_of_crew(crew_id) != null:
		return false
	var start := hose_start_cell(v)
	var start3 := Vector3i(start.x, start.y, v.level)
	if pathfinder.find_path(start3, c.leader.cell3()).is_empty():
		return false
	var h := HoseLine.new()
	h.id = hoses.size()
	h.vehicle_id = vehicle_id
	h.crew_id = crew_id
	h.max_cells = v.hose_max_cells
	h.points = [start3] as Array[Vector3i]
	hoses.append(h)
	if _at_outlet(c, h):
		_connect_at_outlet(h, c, tick)
		return true
	h.to_outlet = true
	h.ready_tick = 1 << 40
	units.order_move([crew_id] as Array[int], start3, pathfinder)
	events.add(tick, "hose_fetch", {"crew": _crew_name(c), "vehicle": _name(v)})
	return true


## 목표 층에서 쓸 수관이 옥내 방수구(연결송수관·옥내소화전)에서 나오는가 — 그러면 그 층에 올라가서 결합한다 (차에서 꺼내 가지 않는다)
func uses_outlet(target_level: int) -> bool:
	var standpipe_ok := fdc_vehicle >= 0 or (building.indoor_lpm > 0.0 and indoor_tank_l > 0.0)
	return standpipe_ok and target_level > 1 and building.outlet_on(target_level) >= 0


## 수관이 없으면 연장을 시작한다: 목표 층에 쓸 방수구가 있으면 방수구에서, 아니면 펌프차 후면에서 꺼낸다
## (자기 출동대의 펌프차 먼저, 없으면 가장 가까운 펌프차 — 2026-11-24 사용자·현직 소방관: 진압 지시를 받으면 본인 차량에서 호스를 챙겨 간다).
## 이미 수관이 있으면 그대로 true. 연장을 시작할 수 없으면 false
## take = 놓인 관창을 다시 잡거나 이어받아도 되는가 (건물 안이거나 진입 허가를 받았고 진입 금지 요소가 없을 때 — 부르는 쪽이 정한다).
## 경계 관창(외부 방수)은 false: 건물 안 관창을 쓰러 들어가지 않고 새 호스를 꺼낸다 (2026-11-24 검사: 긴급 탈출 뒤 외부 방수 지시에
## 대원이 건물 안으로 다시 들어갔다)
func ensure_hose(crew_id: int, target_level: int, tick: int, take := true) -> bool:
	var c := units.get_crew(crew_id)
	if c == null:
		return false
	# 건물 밖의 조는 진입 허가를 받았고 진입 금지 요소가 없을 때만 건물 안 관창을 잡으러 간다 (CommandSystem.can_take_hose)
	if take and take_allowed.is_valid() and not bool(take_allowed.call(crew_id)):
		take = false
	var mine := hose_of_crew(crew_id)
	if mine != null and mine.dropped and not mine.to_nozzle and not take:
		# 놓고 간 관창을 쓰지 않는다: 주인을 풀고 새 호스를 꺼낸다
		release_dropped(crew_id)
		mine = null
	if mine != null:
		# 놓고 간 관창이 있으면 호스를 따라 다시 잡으러 간다 / 거두는 중이었으면 거두기를 멈추고 관창 쪽으로 다시 간다
		if mine.dropped and not mine.to_nozzle:
			return_to_nozzle(crew_id, tick)
		elif mine.recovering:
			mine.recovering = false
			mine.detach_tick = -1
			for ff in c.members():
				ff.speed_factor = _drag_factor
		return true
	# 교대조 인수 (2026-11-24 사용자 결정): 다른 조가 놓고 간 관창이 있으면 새 호스를 꺼내지 않고 그 호스를 따라가 이어받는다
	if take and take_over(crew_id, target_level, tick):
		return true
	if uses_outlet(target_level) and lay_hose_outlet(crew_id, building.outlet_on(target_level), tick, false):
		return true
	var pump := _own_pump(c)
	if pump >= 0 and lay_hose(crew_id, pump, tick):
		return true
	var near := _nearest_pump(c.leader.pos)
	return near >= 0 and near != pump and lay_hose(crew_id, near, tick)


## 펌프차 후면에서 호스를 꺼내는 중인가 (후면으로 가는 중이거나 꺼내느라 서 있는 중) — 끝나야 현장으로 간다
func fetching(crew_id: int) -> bool:
	var h := hose_of_crew(crew_id)
	if h != null and h.to_nozzle:
		# 놓인 관창으로 호스를 따라 가는 중 (교체 뒤 재진입·교대조 인수) — 잡아야 현장으로 간다
		return true
	return h != null and h.outlet < 0 and (h.to_outlet or h.fetch_until >= 0)


## 아직 깔기 전의 수관을 거둔다 — 펌프차 후면으로 가는 중 · 차 뒤에서 꺼내는 중 · 방수구로 호스 가방을 들고 가는 중에
## 다른 지시(이동·검색·구조·대기 등 호스가 필요 없는 일)를 받았다. 호스는 차(가방)에 도로 넣은 것으로 친다.
## 2026-11-24 — 전에는 지울 길이 없어, 다른 곳으로 보내도 멈추면 1초마다 다시 펌프차로 끌려갔고(_update_hoses),
## 꺼내는 동안은 속도 0으로 묶여 아예 움직이지 않았다. 이미 깔기 시작한 수관은 그대로 둔다 (false)
func cancel_fetch(crew_id: int, tick: int) -> bool:
	var h := hose_of_crew(crew_id)
	if h != null and (h.to_nozzle or h.recovering):
		# 놓인 관창으로 가던 중·호스를 거두던 중에 다른 지시: 호스는 거기 놓아 둔다 (다시 잡으러 오거나 교대조가 이어받는다)
		h.to_nozzle = false
		h.recovering = false
		h.dropped = true
		h.approaching = false
		h.flowing = false
		h.standby = false
		# 제한 시간은 다시 잡으러 갈 때 새로 센다 (안 지우면 한참 뒤 다시 갈 때 가자마자 '못 감'으로 끝난다)
		h.detach_tick = -1
		var dc := units.get_crew(crew_id)
		if dc != null:
			for ff in dc.members():
				ff.speed_factor = 1.0
		return true
	if h == null or not (h.to_outlet or h.fetch_until >= 0):
		return false
	hoses.erase(h)
	var c := units.get_crew(crew_id)
	if c != null:
		for ff in c.members():
			ff.speed_factor = 1.0
		events.add(tick, "hose_fetch_cancel", {"crew": _crew_name(c), "crew_id": crew_id})
	return true


## 열기에 길이 막혔다 (2026-11-25, SimWorld._on_heat_stop): 호스를 거두던 조·놓인 관창으로 가던 조는 수관을 그 자리에 놓아 둔다
## (긴급 철수와 같은 처리 — 수관은 놓인 채 남아 다시 잡으러 오거나 다른 조가 이어받는다).
## 전에는 멈출 때마다 1초 뒤 다시 길을 잡아(_update_detached) 열기를 피해 물러나지 못했고, 불난 방 문턱에 선 채 열 스트레스로 쓰러졌다.
## 놓았으면 "recover"(거두던 중) · "nozzle"(관창으로 가던 중), 해당 없으면 ""
func leave_for_heat(crew_id: int, tick: int) -> String:
	var h := hose_of_crew(crew_id)
	if h == null or not (h.recovering or h.to_nozzle):
		return ""
	var kind := "recover" if h.recovering else "nozzle"
	h.to_nozzle = false
	h.recovering = false
	h.dropped = true
	h.approaching = false
	h.flowing = false
	h.standby = false
	h.detach_tick = -1
	var c := units.get_crew(crew_id)
	if c != null:
		for ff in c.members():
			ff.speed_factor = 1.0
		if kind == "recover":
			events.add(tick, "hose_left_heat", {"crew": _crew_name(c), "crew_id": crew_id})
	return kind


## 조가 손에 들고 있는 수관 (놓고 갔거나 관창으로 가는 중·거두는 중이면 null) — 그림·방수 배치는 이것을 본다
func held_hose(crew_id: int) -> HoseLine:
	var h := hose_of_crew(crew_id)
	return h if h != null and h.held() else null


## 그 조가 놓고 간 수관의 주인을 푼다 (다른 임무를 받았다 — 2026-11-24 검사): 그 조는 이제 '수관을 가진 조'가 아니라
## 구조·새 호스 등을 받을 수 있고, 놓인 수관은 다른 조가 이어받는다. 풀었으면 true
func release_dropped(crew_id: int) -> bool:
	var h := hose_of_crew(crew_id)
	if h == null or not h.dropped or h.to_nozzle:
		return false
	h.crew_id = -1
	return true


## 불이 아직 타고 있는가 (철수 기본값·디브리핑 기록에 쓴다 — 대원이 직접 보는 현장 판단)
func fire_burning() -> bool:
	return not fire.grid.burning.is_empty()


## 깔린 수관인가 (밖에서 부르는 이름)
func laid(h: HoseLine) -> bool:
	return _laid(h)


## 놓인 채 아무도 잡으러 가지 않는 수관들 (우클릭 이어받기·회수 대상)
func dropped_hoses() -> Array[HoseLine]:
	var out: Array[HoseLine] = []
	for h in hoses:
		if h.dropped and not h.to_nozzle and not h.recovering and h.points.size() >= 2:
			out.append(h)
	return out


## 관창 교대 (2026-12-11 사용자 결정): 쏘고 있는 관창을 곁에 온 교대조에게 그대로 넘긴다 — 관창을 잠그지 않아 물이 끊기지 않는다.
## 넘겨준 조는 호스에서 풀려 제 빠르기로 움직인다 (밖으로 나가는 것은 TacticalSystem 이 시킨다)
func hand_over(h: HoseLine, new_crew: int, tick: int) -> void:
	var old := units.get_crew(h.crew_id)
	var c := units.get_crew(new_crew)
	if old != null:
		for ff in old.members():
			ff.speed_factor = 1.0
	h.crew_id = new_crew
	h.dropped = false
	h.to_nozzle = false
	h.recovering = false
	h.detach_tick = -1
	for ff in c.members():
		ff.speed_factor = _drag_factor
	_end_gap(h, c, tick)
	# 방수 중이었으면 새 관창수 자리에서 계속 쏜다 (닿지 않으면 한 걸음 다가간다)
	if (h.flowing or h.standby) and not _approach(h, c, tick):
		stop_spray(c.id, tick)


## 놓였던 관창을 누가 다시 잡았다: 쏘던 관창을 놓은 때부터 지금까지를 방수 공백으로 적는다
func _end_gap(h: HoseLine, c: Crew, tick: int) -> void:
	if h.idle_from < 0:
		return
	events.add(tick, "hose_gap", {"crew": _crew_name(c), "crew_id": c.id, "gap_s": roundi((tick - h.idle_from) * SimClock.TICK_DT),
		"level": building.floor_name(h.points[-1].z)})
	h.idle_from = -1


## 깔린 수관인가 (꺼내러 가는 중·꺼내는 중이 아니다)
func _laid(h: HoseLine) -> bool:
	return h != null and not h.to_outlet and h.fetch_until < 0


## 관창을 그 자리에 놓고 떠난다 (2026-11-24 사용자 결정 — 긴급 철수·공기호흡기 교체): 관창을 잠그고, 호스는 깔린 그대로 둔다.
## 조는 호스에서 풀려 제 빠르기로 움직인다. 깔린 수관이 없으면 false
func drop_nozzle(crew_id: int, tick: int) -> bool:
	var h := hose_of_crew(crew_id)
	if not _laid(h) or not h.held():
		return false
	# 쏘던(쏘라고 지시받은) 관창을 놓았다 — 다시 잡아 쏠 때까지 '방수 공백'으로 센다 (디브리핑)
	# (철수 명령은 관창을 먼저 잠그므로 같은 틱에 잠근 것도 쏘던 것으로 본다)
	if (h.flowing or h.spraying or h.stopped_tick == tick) and fire_burning():
		h.idle_from = tick
	stop_spray(crew_id, tick)
	h.approaching = false
	h.dropped = true
	var c := units.get_crew(crew_id)
	for ff in c.members():
		ff.speed_factor = 1.0
	var end := h.points[-1]
	events.add(tick, "nozzle_dropped", {"crew": _crew_name(c), "crew_id": crew_id, "level": building.floor_name(end.z)})
	return true


## 철수하며 호스를 거둔다 (2026-11-24 사용자 결정 — 방수 뒤 철수 명령): 관창을 놓은 자리부터 호스를 접어 들며 펌프차(방수구)로
## 돌아간다 (hose_recover_speed_factor). 다 거두면 수관이 없어진다 (_update_hoses). 깔린 수관이 없으면 false
func recover_hose(crew_id: int, tick: int) -> bool:
	var h := hose_of_crew(crew_id)
	if not _laid(h) or h.recovering:
		return false
	stop_spray(crew_id, tick)
	h.dropped = false
	h.to_nozzle = false
	h.recovering = true
	h.approaching = false
	var c := units.get_crew(crew_id)
	for ff in c.members():
		ff.speed_factor = _recover_factor
	units.order_move([crew_id] as Array[int], h.points[0], pathfinder)
	events.add(tick, "hose_recover", {"crew": _crew_name(c), "crew_id": crew_id})
	# 불이 아직 타는데 수관을 거둔다 — 그 수관으로는 다시 쏠 수 없다 (디브리핑 기록, 2026-12-11)
	if fire_burning():
		events.add(tick, "hose_recover_burning", {"crew": _crew_name(c), "crew_id": crew_id, "level": building.floor_name(h.points[-1].z)})
	return true


## 놓인 관창으로 호스를 따라 간다 (교체 뒤 재진입). 닿으면 다시 잡는다 (_update_hoses → nozzle_picked_up)
func return_to_nozzle(crew_id: int, tick: int) -> bool:
	var h := hose_of_crew(crew_id)
	if h == null or not h.dropped:
		return false
	h.to_nozzle = true
	units.order_move([crew_id] as Array[int], h.points[-1], pathfinder)
	events.add(tick, "nozzle_return", {"crew": _crew_name(units.get_crew(crew_id)), "crew_id": crew_id})
	return true


## 놓인(아무도 다시 잡으러 가지 않는) 수관을 다른 조가 이어받는다 (교대조 인수, 2026-11-24 사용자 결정).
## 목표 층에 관창이 놓인 수관을 먼저, 없으면 가장 가까운 것. 이어받으면 그 조가 호스를 따라 관창으로 간다
## only = 이 수관만 (놓인 관창·호스를 우클릭해 고른 것, 2026-12-11). recover_after = 관창을 잡으면 그 자리부터 거두며 나온다 (수관 회수)
func take_over(crew_id: int, target_level: int, tick: int, only: HoseLine = null, recover_after := false) -> bool:
	var c := units.get_crew(crew_id)
	if c == null or hose_of_crew(crew_id) != null:
		return false
	var best: HoseLine = null
	var best_d := INF
	for h in hoses:
		if not h.dropped or h.to_nozzle or h.recovering or (only != null and h != only):
			continue
		var end := h.points[-1]
		var d := c.leader.pos.distance_to(Vector2(end.x, end.y)) + (0.0 if end.z == target_level else 1000.0)
		if d < best_d:
			best_d = d
			best = h
	if best == null:
		return false
	var from := units.get_crew(best.crew_id)
	best.crew_id = crew_id
	best.to_nozzle = true
	best.recover_after = recover_after
	units.order_move([crew_id] as Array[int], best.points[-1], pathfinder)
	events.add(tick, "hose_takeover", {"crew": _crew_name(c), "crew_id": crew_id, "from": _crew_name(from) if from != null else "",
		"level": building.floor_name(best.points[-1].z)})
	return true


## 놓인 관창 처리 (_update_hoses): 다시 잡으러 가는 조가 닿았으면 잡고, 거두는 조는 지나온 만큼 호스를 걷는다.
## 수관을 지웠으면 true (그 수관은 더 보지 않는다)
func _update_detached(h: HoseLine, c: Crew, tick: int) -> bool:
	var leader := c.leader
	if h.detach_tick < 0:
		h.detach_tick = tick
	# 조장이 쓰러졌거나 정한 시간 안에 못 했으면(길이 막힘) 그만두고 놓인 수관으로 되돌린다 — 다른 조가 이어받을 수 있게 (2026-11-24 검사)
	if leader.incapacitated or tick - h.detach_tick > _detach_limit:
		h.to_nozzle = false
		h.recovering = false
		h.dropped = true
		h.approaching = false
		h.flowing = false
		h.standby = false
		h.detach_tick = -1
		for ff in c.members():
			ff.speed_factor = 1.0
		h.crew_id = -1
		events.add(tick, "hose_abandoned", {"crew": _crew_name(c), "crew_id": c.id})
		return false
	if h.to_nozzle:
		var end := h.points[-1]
		if leader.level == end.z and leader.pos.distance_to(Vector2(end.x, end.y) + Vector2(0.5, 0.5)) <= _nozzle_reach + 0.5:
			h.detach_tick = -1
			h.to_nozzle = false
			h.dropped = false
			for ff in c.members():
				ff.speed_factor = _drag_factor
			events.add(tick, "nozzle_picked_up", {"crew": _crew_name(c), "crew_id": c.id})
			_end_gap(h, c, tick)
			if h.recover_after:
				# 수관 회수 지시로 잡으러 왔다: 그 자리부터 거두며 펌프차로 돌아간다
				h.recover_after = false
				recover_hose(c.id, tick)
				return false
			# 방수 지시를 받고 잡으러 왔다: 방수 위치로 간다 (닿는 자리가 없으면 방수를 접는다)
			if (h.flowing or h.standby) and not _approach(h, c, tick):
				stop_spray(c.id, tick)
		elif not leader.is_moving() and not leader.incapacitated and tick % roundi(1.0 / SimClock.TICK_DT) == 0:
			units.order_move([c.id] as Array[int], end, pathfinder)
		return false
	if h.recovering:
		# 조장 가까이(같은 층 1.5칸 안)의 가장 앞쪽(펌프차 쪽) 점까지만 남긴다 — 지나온 호스는 거둔 것
		var here := leader.cell3()
		for k in h.points.size():
			var p := h.points[k]
			if p.z == here.z and Vector2(p.x, p.y).distance_to(Vector2(here.x, here.y)) <= _recover_reach:
				if k + 1 < h.points.size():
					h.points.resize(k + 1)
				break
		if h.points.size() <= 1 or (not leader.is_moving() and leader.cell3().distance_to(h.points[0]) <= _recover_done):
			hoses.erase(h)
			for ff in c.members():
				ff.speed_factor = 1.0
			events.add(tick, "hose_recovered", {"crew": _crew_name(c), "crew_id": c.id})
			return true
		if not leader.is_moving() and not leader.incapacitated and tick % roundi(1.0 / SimClock.TICK_DT) == 0:
			units.order_move([c.id] as Array[int], h.points[0], pathfinder)
		return false
	return false


## 그 조의 출동대 펌프차 (여러 대면 가장 가까운 것). 없으면 -1
func _own_pump(c: Crew) -> int:
	var best := -1
	var best_d := INF
	for v in units.vehicles_of_squad(c.squad_id):
		if v.is_pump() and v.distance_to_body(c.leader.pos) < best_d:
			best_d = v.distance_to_body(c.leader.pos)
			best = v.id
	return best


## 방수 시작. 수관이 없으면 펌프차(자기 차 먼저)에서 자동으로 연장하고,
## 목표가 사거리 밖이거나 벽에 가려 있으면 물줄기가 닿는 위치까지 먼저 이동한다.
## exterior = 경계 관창: 바깥 지상에서 건물의 창·외벽(위층일 수 있다)으로 올려 쏜다 — 건물 안으로 들어가지 않는다.
## standby = 관창을 배치만 한다 (방수 위치로 가서 겨눈 채 잠가 둔다 — 불이 다가오면 TacticalSystem이 연다)
## take = 놓인 관창을 다시 잡거나 이어받아도 되는가 (외부 방수 임무는 false — 건물 안 관창을 쓰러 들어가지 않는다)
func start_spray(crew_id: int, target: Vector3i, pattern: HoseLine.Pattern, tick: int, exterior := false, standby := false, take := true) -> bool:
	var c := units.get_crew(crew_id)
	if c == null:
		return false
	# 경계 관창은 옥내 방수구가 아니라 차에서 끌어온다 (밖에 선다)
	if not ensure_hose(crew_id, c.leader.level if exterior else target.z, tick, take and not exterior):
		return false
	var h := hose_of_crew(crew_id)
	h.pattern = pattern
	h.three_d = false
	h.stage_key = ""
	h.stage_until = 0
	h.pulse = 0
	h.target = target
	h.aim = Vector2(target.x + 0.5, target.y + 0.5)
	h.approaching = false
	h.next_advance_tick = tick
	h.flame_tick = -1
	h.exterior = exterior
	h.standby = standby
	if h.to_outlet or h.to_nozzle:
		# 아직 방수구로 가는 중 / 놓인 관창으로 가는 중: 닿아서 연결(잡은) 뒤 방수 위치로 간다
		h.approaching = true
	elif not _approach(h, c, tick):
		h.exterior = false
		h.standby = false
		return false
	if standby:
		h.flowing = false
		h.flow_fraction = 0.0
		return true
	h.flowing = true
	events.add(tick, "spray_start", {"crew": _crew_name(c), "pattern": h.pattern_name()})
	return true


## 목표에 물이 닿지 않으면 닿는 위치로 이동시킨다. 그런 위치가 없으면 false
func _approach(h: HoseLine, c: Crew, tick: int) -> bool:
	var goal := Vector2(h.target.x + 0.5, h.target.y + 0.5)
	h.approaching = false
	if h.exterior:
		if exterior_reach(c.leader.pos, c.leader.level, h.target):
			return true
		var out := _exterior_cell(c, h.target)
		if out == Pathfinder.NO_CELL:
			events.add(tick, "spray_unreachable", {"crew": _crew_name(c)})
			return false
		units.order_move([c.id] as Array[int], Vector3i(out.x, out.y, c.leader.level), pathfinder)
		h.approaching = true
		return true
	# 물이 닿아도 화점진압 진입 거리 밖이면 더 들어간다 (2026-11-30 — 문을 열자마자 그 자리에서 쏘지 않게)
	# 건물 안을 겨누면 건물 안 칸에서만 쏜다 — 바깥에 선 채 닿는 것은 '외부 방수' 명령으로만 (2026-12-10 사용자 결정)
	var here_ok := _can_spray_to(c.leader.pos, c.leader.level, goal, h.target.z, h.pattern) \
		and (not _indoor_cell(h.target.z, Vector2i(h.target.x, h.target.y)) or _indoor_cell(c.leader.level, Vector2i(c.leader.pos.floor())))
	if here_ok and c.leader.pos.distance_to(goal) <= attack_cells(h.pattern):
		return true
	var spot := _approach_cell(c, goal, h.target.z, h.pattern)
	if spot == Pathfinder.NO_CELL:
		if here_ok:
			return true  # 더 다가갈 곳은 없지만 지금 자리에서 닿는다 (열기가 식으면 _advance 가 다시 전진)
		events.add(tick, "spray_unreachable", {"crew": _crew_name(c)})
		return false
	units.order_move([c.id] as Array[int], Vector3i(spot.x, spot.y, h.target.z), pathfinder)
	h.approaching = true
	return true


## 경계 관창이 겨눌 곳: 찍은 칸 가까이(2.5칸)에 바깥으로 난 창·문이 있으면 그 칸 (그 층), 없으면 찍은 칸 그대로
func exterior_target(target: Vector3i) -> Vector3i:
	var at := Vector2(target.x + 0.5, target.y + 0.5)
	var best := target
	var best_d := 2.5
	for o in fire.openings:
		if o.level != target.z or o.kind == Opening.Kind.STAIR or o.room_b != Opening.OUTSIDE:
			continue
		for cell in o.cells:
			var d := at.distance_to(Vector2(cell) + Vector2(0.5, 0.5))
			if d < best_d:
				best_d = d
				best = Vector3i(cell.x, cell.y, o.level)
	return best


## 바깥 지상의 pos(층 level)에서 건물의 target(창·외벽 — 위층일 수 있다)까지 직사가 닿는가:
## 수평 거리와 높이(층마다 exterior_floor_height_m)를 합친 거리가 사거리 안이고, 지상에서 그 벽면까지 가리는 것(다른 건물·차)이 없다
func exterior_reach(pos: Vector2, level: int, target: Vector3i) -> bool:
	if not building.cell(level, floori(pos.x), floori(pos.y)) in BuildingData.OUTDOOR:
		return false
	var goal := Vector2(target.x + 0.5, target.y + 0.5)
	var rise := absf(building.floor_number(target.z) - building.floor_number(level)) * _ext_floor_m / _cell_m
	var flat := pos.distance_to(goal)
	if Vector2(flat, rise).length() > _range[HoseLine.Pattern.STRAIGHT] * APPROACH_RANGE_RATIO:
		return false
	# 너무 바짝 붙으면 위로 쏠 수 없다 (높이의 절반은 물러선다)
	if flat < rise * 0.5:
		return false
	var tr := _trace(level, pos, goal, INF, _nozzle_h)
	return (tr.impact as Vector2).distance_to(goal) <= 1.5


## 경계 관창을 놓을 자리: 그 벽면에 직사가 닿는 바깥 칸 가운데 조에서 가장 가까운 곳 (길이 있는 곳)
func _exterior_cell(c: Crew, target: Vector3i) -> Vector2i:
	var level := c.leader.level
	var r := ceili(_range[HoseLine.Pattern.STRAIGHT] * APPROACH_RANGE_RATIO)
	var candidates: Array[Vector2i] = []
	for y in range(target.y - r, target.y + r + 1):
		for x in range(target.x - r, target.x + r + 1):
			if not pathfinder.passable(level, x, y) or not exterior_reach(Vector2(x + 0.5, y + 0.5), level, target):
				continue
			if safe_cell.is_valid() and not safe_cell.call(level, Vector2i(x, y)):
				continue
			candidates.append(Vector2i(x, y))
	var from := c.leader.pos
	candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return from.distance_squared_to(Vector2(a) + Vector2(0.5, 0.5)) < from.distance_squared_to(Vector2(b) + Vector2(0.5, 0.5)))
	for cell in candidates:
		if not pathfinder.find_path(c.leader.cell3(), Vector3i(cell.x, cell.y, level)).is_empty():
			return cell
	return Pathfinder.NO_CELL


## 겨눈 곳(target)에 불꽃이 있는가 (관창을 잠가 둔 채로도 본다): 경계 관창(exterior)은 열렸거나 깨진 창 안쪽,
## 그 밖에는 겨눈 곳 둘레(직사가 퍼지는 반경)의 타는 칸
func flames_at(target: Vector3i, exterior: bool) -> bool:
	var grid := fire.grid
	var goal := Vector2(target.x + 0.5, target.y + 0.5)
	var cell := Vector2i(target.x, target.y)
	if exterior:
		var o := fire.opening_at(target)
		if o == null or not (o.is_open or o.broken):
			return false
	for i in _reachable_cells(target.z, goal, cell, grid.cells_in_radius(target.z, goal, _radius[HoseLine.Pattern.STRAIGHT])):
		if grid.state[i] == FuelGrid.State.BURNING:
			return true
	return false


## 관창을 잠그고 그 자리에서 계속 지킨다 (경계 관창: 식었다 — 다시 달궈지면 TacticalSystem이 연다)
func hold_nozzle(crew_id: int, tick: int) -> void:
	var h := hose_of_crew(crew_id)
	if h == null:
		return
	if h.flowing:
		h.flowing = false
		h.flow_fraction = 0.0
		events.add(tick, "spray_stop", {"crew": _crew_name(units.get_crew(crew_id))})
	h.approaching = false
	h.spraying = false
	h.standby = true


## 호스 1본 길이 (칸) — 화면의 결합구 간격
func hose_length_cells() -> float:
	return float(_tt.get("hose_length_m", 15.0)) / _cell_m


## 호스가 다 차는 데 걸리는 시간 (초) = 호스 안 부피 ÷ 송수량. length_cells: 호스 길이 (칸)
func charge_seconds(length_cells: float) -> float:
	return length_cells / _charge_cells_per_s if _charge_cells_per_s > 0.0 else 0.0


## 예비 송수 (화재1 제4장 제9절 "호스 연장이 끝나기 직전부터 서서히 송수", docs/motions.md D3):
## 수관 준비·결합이 끝나면 운전원이 스스로 송수한다. 물머리가 펌프차 쪽부터 나아가 관창에 닿으면 충수 완료를 보고한다.
## 한 번 찬 호스는 끌고 가도 차 있다. 물을 줄 곳(탱크·옥내 수조)이 비었으면 차오르지 않는다.
## 호스를 채우는 물(40mm 1본 약 19L)은 탱크 잔량에서 빼지 않는다 (탱크 2,800L에 견주어 작다 — 단순화)
func _update_charge(dt: float, tick: int) -> void:
	for h in hoses:
		if h.to_outlet:
			continue
		var length := h.length_cells()
		if h.charged:
			h.water_head = length
			# 늘린 만큼·흘러 나간 만큼 다시 채운다 (예비 송수 빠르기로, 탱크에서)
			var cap_l := length * _cell_m * _hose_l_per_m
			if h.fill_l < cap_l - 0.01:
				var got := _take_source(h, minf(cap_l - h.fill_l, _hose_fill_lpm / 60.0 * dt))
				h.fill_l += got
				hose_fill_total_l += got
			continue
		h.water_head = minf(h.water_head, length)
		if tick < h.ready_tick or not _source_has_water(h):
			continue
		# 예비 송수: 깔며 걷는 동안은 대원이 보이는 데(깔린 끝에서 한 본 뒤)까지만 채우고, 멈추면(방수 위치·진입 대기·문 앞) 끝까지
		# (2026-12-10 사용자 — 예전: 다 깔기도 전에 물이 관창까지 차서 호스가 무거워진 뒤 대원 걸음이 달라졌다)
		var c0 := units.get_crew(h.crew_id)
		var laying := c0 != null and c0.leader.is_moving()
		var cap := length if not laying else maxf(0.0, length - _precharge_gap_cells)
		if h.water_head < cap:
			# 물머리가 나아간 만큼 호스 안 부피를 탱크에서 뺀다 (2026-12-22 사용자: 수관 안의 물은 늘 수관 안에 있다). 탱크가 모자라면 그만큼만
			var want := minf(cap, h.water_head + _charge_cells_per_s * dt) - h.water_head
			var got := _take_source(h, want * _cell_m * _hose_l_per_m)
			h.fill_l += got
			hose_fill_total_l += got
			h.water_head += got / maxf(0.0001, _cell_m * _hose_l_per_m)
		if not laying and h.water_head >= length - SimClock.EPSILON:
			h.charged = true
			# 조가 없는 수관(운전원이 깐 수관 등)은 물이 차도 '방수 준비' 보고를 하지 않는다 (2026-12-11 ui_smoke 오류)
			var c := units.get_crew(h.crew_id)
			if c != null:
				events.add(tick, "hose_charged", {"crew": _crew_name(c), "crew_id": c.id,
					"lengths": ceili(length / maxf(0.01, hose_length_cells()) - 0.01), "meters": roundi(length * _cell_m)})


## 수관을 채울 물을 그 수관의 물 주는 곳(펌프차 탱크·옥내소화전 수조)에서 liters 만큼 꺼낸다 (실제 부피 — 물탱크 소모 배율은 쓰지 않는다). 꺼낸 양
func _take_source(h: HoseLine, liters: float) -> float:
	if liters <= 0.0:
		return 0.0
	if h.vehicle_id == INDOOR:
		var got := minf(liters, maxf(0.0, indoor_tank_l))
		indoor_tank_l -= got
		return got
	var v := units.get_vehicle(h.vehicle_id)
	if v == null:
		return 0.0
	var take := minf(liters, maxf(0.0, v.tank_l))
	v.tank_l -= take
	return take


## 그 수관에 물을 줄 곳에 물이 있는가 (펌프차 탱크 또는 옥내소화전 수조)
func _source_has_water(h: HoseLine) -> bool:
	if h.vehicle_id == INDOOR:
		return indoor_tank_l > 0.0
	var v := units.get_vehicle(h.vehicle_id)
	return v != null and v.tank_l > EMPTY_TANK_L


func stop_spray(crew_id: int, tick: int) -> void:
	var h := hose_of_crew(crew_id)
	if h:
		# 경계 관창 배치도 푼다 (다른 지시를 받았다)
		h.standby = false
		h.exterior = false
		h.spraying = false
	if h and h.flowing:
		h.flowing = false
		h.stopped_tick = tick
		h.approaching = false
		h.flow_fraction = 0.0
		events.add(tick, "spray_stop", {"crew": _crew_name(units.get_crew(crew_id))})


func _nearest_pump(p: Vector2) -> int:
	var best := -1
	var best_d := INF
	for v in units.vehicles:
		if v.is_pump() and v.distance_to_body(p) < best_d:
			best_d = v.distance_to_body(p)
			best = v.id
	return best


## 같은 층 pos 에서 target 까지 그 주수 형태의 물줄기가 막히지 않고 닿는가 (NearbyFireSystem 이 쓴다)
func reaches(pos: Vector2, level: int, target: Vector2, pattern: HoseLine.Pattern) -> bool:
	return _can_spray_to(pos, level, target, level, pattern)


## 이 위치에서 target까지 물줄기가 막히지 않고 닿는지 (사거리의 APPROACH_RANGE_RATIO 안)
func _can_spray_to(pos: Vector2, level: int, target: Vector2, target_level: int, pattern: HoseLine.Pattern) -> bool:
	if level != target_level:
		return false
	if pos.distance_to(target) > _range[pattern] * APPROACH_RANGE_RATIO:
		return false
	return not _trace(level, pos, target, _range[pattern], _nozzle_h).blocked


## target에 물줄기가 닿고 열기가 견딜 만한 위치. 화점진압 진입 거리(attack_cells) 안의 자리 가운데 조장에게서 가장 가까운 셀,
## 그런 자리가 열기·길 때문에 없으면 물이 닿는 자리 가운데 target 에 가장 가까운 셀 (갈 수 있는 데까지 밀고 들어간다 — 2026-11-30). 없으면 NO_CELL.
## 건물 안을 겨누면 자리는 건물 안 칸만, 조가 건물 안에 있으면 가는 길도 밖으로 나가지 않는다 (2026-12-10 사용자 결정 —
## 전에는 안이 뜨거우면 들어온 뒷문으로 다시 나가 앞 거실 창 밖에서 방수했다. 창 밖 방수는 '외부 방수' 명령으로만)
func _approach_cell(c: Crew, target: Vector2, level: int, pattern: HoseLine.Pattern) -> Vector2i:
	var r := ceili(_range[pattern] * APPROACH_RANGE_RATIO)
	var center := Vector2i(target.floor())
	var near: Array[Vector2i] = []
	var far: Array[Vector2i] = []
	var attack := attack_cells(pattern)
	var indoor_only := _indoor_cell(level, center)
	var stay_in := indoor_only and _indoor_cell(c.leader.level, Vector2i(c.leader.pos.floor()))
	for y in range(center.y - r, center.y + r + 1):
		for x in range(center.x - r, center.x + r + 1):
			var p := Vector2(x + 0.5, y + 0.5)
			if not pathfinder.passable(level, x, y) or (indoor_only and not _indoor_cell(level, Vector2i(x, y))) \
					or not _can_spray_to(p, level, target, level, pattern):
				continue
			if safe_cell.is_valid() and not safe_cell.call(level, Vector2i(x, y)):
				continue
			if p.distance_to(target) <= attack:
				near.append(Vector2i(x, y))
			else:
				far.append(Vector2i(x, y))
	var from := c.leader.pos
	near.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return from.distance_squared_to(Vector2(a) + Vector2(0.5, 0.5)) < from.distance_squared_to(Vector2(b) + Vector2(0.5, 0.5)))
	far.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return target.distance_squared_to(Vector2(a) + Vector2(0.5, 0.5)) < target.distance_squared_to(Vector2(b) + Vector2(0.5, 0.5)))
	var start := c.leader.cell3()
	for cell in near:
		if _path_ok(start, Vector3i(cell.x, cell.y, level), stay_in):
			return cell
	# 진입 거리 안은 못 간다: 지금 자리보다 화점에 가까운 곳만 (가까운 것부터 몇 곳만 길을 본다 — 성능)
	var here := from.distance_to(target)
	var tries := 0
	for cell in far:
		if (Vector2(cell) + Vector2(0.5, 0.5)).distance_to(target) >= here - 0.25:
			break
		if _path_ok(start, Vector3i(cell.x, cell.y, level), stay_in):
			return cell
		tries += 1
		if tries >= 12:
			break
	return Pathfinder.NO_CELL


## 건물 안 칸인가 (바깥 땅·도로가 아니다)
func _indoor_cell(level: int, cell: Vector2i) -> bool:
	return not building.cell(level, cell.x, cell.y) in BuildingData.OUTDOOR


## start 에서 goal 까지 길이 있는가. stay_in 이면 그 길이 바깥 칸을 지나지 않아야 한다
func _path_ok(start: Vector3i, goal: Vector3i, stay_in: bool) -> bool:
	var path := pathfinder.find_path(start, goal)
	if path.is_empty():
		return false
	if stay_in:
		for p in path:
			if not _indoor_cell(p.z, Vector2i(p.x, p.y)):
				return false
	return true


## 화점진압 진입 거리 (칸): 그 주수 형태로 화점에서 이만큼 안까지 들어가 쏜다. 정해지지 않은 형태(엄호 등)는 물만 닿으면 된다
func attack_cells(pattern: HoseLine.Pattern) -> float:
	return float(_attack.get(pattern, INF))


## 직사 거리 효과 (0~1): straight_full_m 까지 1, 사거리 끝에서 straight_far_eff
func range_eff(pattern: HoseLine.Pattern, d_cells: float) -> float:
	if pattern != HoseLine.Pattern.STRAIGHT or d_cells <= _straight_full:
		return 1.0
	var span := maxf(0.01, float(_range[HoseLine.Pattern.STRAIGHT]) - _straight_full)
	return lerpf(1.0, _straight_far_eff, clampf((d_cells - _straight_full) / span, 0.0, 1.0))


## 3D 주수를 켠다·끈다 (TacticalSystem — 주수 방법 카드 '3D 주수')
func set_three_d(crew_id: int, on: bool) -> void:
	var h := hose_of_crew(crew_id)
	if h:
		h.three_d = on
		h.stage_until = 0


## 3D 주수 기법 고르기 (소방전술1 화재1 제11절 12, 202~207쪽). 돌려주는 값 [주수 형태, 펄싱 종류 0 숏·1 미디움·2 롱]
##   hot = 대원 머리 위(지금 방) 상부 온도, flame = 보이는 화점, prev = 직전 기법, burning = 목표 방에 불이 남음, wall_hot = 벽·천장이 뜨거움
##   · 아주 뜨거우면 롱 펄싱 — 상부 화염 소화·가스층 희석, 더 깊이 진입 (2~5초)
##   · 화점이 보이면 펜슬링 — 단, 방금 펜슬링했는데 가스층이 아직 뜨거우면 펄싱 (펜슬링 → 펄싱 → 펜슬링 반복)
##   · 뜨거우면 미디움 펄싱(1~2초, 앞쪽 상층부·간헐 화염), 머리 위가 뜨거우면 숏 펄싱(1초 이내)
##   · 화점이 안 보이면 숏 펄싱하며 찾는다 (SOP 202-1.5 사방 분무하며 발화부 확인)
##   · 불꽃이 없고 벽·천장이 뜨거우면 페인팅 — 열분해·복사열을 줄인다
func three_d_choice(hot: float, flame: bool, prev: String, burning: bool, _wall_hot: bool) -> Array:
	if hot >= _3d_long_c:
		return [HoseLine.Pattern.PULSE, 2]
	if flame and not (prev == "pencil" and hot >= _3d_short_c):
		return [HoseLine.Pattern.PENCIL, 0]
	if hot >= _3d_medium_c:
		return [HoseLine.Pattern.PULSE, 1]
	if hot >= _3d_short_c or burning:
		return [HoseLine.Pattern.PULSE, 0]
	if flame:
		return [HoseLine.Pattern.PENCIL, 0]
	return [HoseLine.Pattern.PAINT, 0]


## 3D 주수: 유지 시간이 지나면 다시 고른다. 바뀌면 무전 (관창수가 지금 무엇을 하는지)
func _three_d_stage(h: HoseLine, leader: Firefighter, flame: bool, tick: int) -> void:
	if tick < h.stage_until:
		return
	var here := fire.compartment_at(leader.level, floori(leader.pos.x), floori(leader.pos.y))
	var room := fire.compartment_at(h.target.z, h.target.x, h.target.y)
	var hot := here.t_upper if here else (room.t_upper if room else _t_amb)
	var burning := room != null and _room_burning(room)
	var wall_hot := room != null and fire.grid.wall_t[room.index] >= _3d_paint_c
	var pick := three_d_choice(hot, flame, h.stage_key, burning, wall_hot)
	h.pattern = pick[0]
	h.pulse = pick[1]
	var key := "pencil" if h.pattern == HoseLine.Pattern.PENCIL else ("paint" if h.pattern == HoseLine.Pattern.PAINT else "pulse")
	h.stage_until = tick + int(_3d_dwell.get(key, 40))
	var name := h.pattern_name()
	var why := ""
	match key:
		"pencil":
			why = "화점 확인 — 끊어 던지듯 화점에 직접"
		"paint":
			why = "벽·천장 냉각 (열분해·복사열 차단)"
		_:
			why = ["머리 위 가스층 냉각" if flame or hot >= _3d_short_c else "화점 탐색 — 낮은 자세로 상층부 끊어 주수", "앞쪽 연기층·간헐 화염 냉각", "상부 화염·가스층 냉각, 더 깊이 진입"][h.pulse]
	var text := "%s: %s" % [name.replace("3D 주수 — ", ""), why]
	# 같은 무전은 three_d_radio_repeat_s 안에 되풀이하지 않는다 (불씨가 남아 펜슬링 ↔ 페인팅을 오갈 때 무전이 쏟아졌다)
	var said: Dictionary = h.get_meta("said_3d", {})
	if text != str(h.get_meta("last_3d", "")) and tick - int(said.get(text, -1000000)) >= _3d_radio_ticks:
		said[text] = tick
		h.set_meta("said_3d", said)
		events.add(tick, "nozzle_3d", {"crew": _crew_name(units.get_crew(h.crew_id)), "crew_id": h.crew_id, "text": text})
	h.set_meta("last_3d", text)
	h.stage_key = key
	# 3D 주수는 70㎡ 이상 구획에 부적합 (교재 206쪽) — 한 번 알린다
	if room and room.area > _3d_max_area and not _big_warned.has(Vector2i(h.crew_id, room.index)):
		_big_warned[Vector2i(h.crew_id, room.index)] = true
		events.add(tick, "three_d_big_room", {"crew": _crew_name(units.get_crew(h.crew_id)), "room": room.display_name(), "area": roundi(room.area)})


func _room_burning(c: Compartment) -> bool:
	for i in fire.grid.room_and_door_cells[c.index]:
		if fire.grid.state[i] == FuelGrid.State.BURNING:
			return true
	return false


## 펄싱·페인팅이 겨누는 곳: 목표(화점) 쪽으로 pulse_reach 앞 (상층부 연기층·앞쪽 벽면)
func _upper_aim(h: HoseLine, leader: Firefighter) -> Vector2:
	var goal := Vector2(h.target.x + 0.5, h.target.y + 0.5)
	var d := goal - leader.pos
	if d.length() < 0.01:
		return goal
	return leader.pos + d.normalized() * minf(d.length(), _pulse_reach)


## 끊어 쏘는 주수(펄싱·펜슬링)의 쉬는 순간인가 — 화면 그림만 (물 계산은 평균 사용량 flow 로 한다)
func _burst_off(h: HoseLine, tick: int) -> bool:
	var key := ""
	if h.pattern == HoseLine.Pattern.PULSE:
		key = ["pulse_short", "pulse_medium", "pulse_long"][clampi(h.pulse, 0, 2)]
	elif h.pattern == HoseLine.Pattern.PENCIL:
		key = "pencil"
	if key == "" or not _burst.has(key):
		return false
	var on: float = _burst[key][0]
	var off: float = _burst[key][1]
	return fposmod(tick * SimClock.TICK_DT + h.crew_id * 0.37, on + off) > on


## 그 방 벽·천장이 아직 뜨거운가 (3D 주수는 불꽃이 꺼진 뒤에도 페인팅으로 식힌다 — TacticalSystem 이 방수를 끝낼지 볼 때)
func walls_hot(room_index: int) -> bool:
	return room_index >= 0 and fire.grid.wall_t[room_index] >= _3d_paint_c


## 페인팅: 벽·천장 온도를 낮춘다 (열분해·복사열 감소 — 교재 205쪽). 벽 너머 방으로 가는 전도열도 준다 (FuelGrid.wall_t)
func paint_walls(c: Compartment, dt: float, flow_fraction: float) -> void:
	var w := fire.grid.wall_t
	w[c.index] -= (w[c.index] - _t_amb) * minf(1.0, _paint_rate * dt * flow_fraction)


## 그 칸(의 불꽃)을 대원이 직접 보거나 열화상으로 보는가 (SOP 202-1.5) — 시야 계산이 없으면 늘 보인다
func sees(level: int, x: int, y: int) -> bool:
	return not can_see.is_valid() or bool(can_see.call(level, x, y))


## 지금 위치에서 보이는 화점이 없는데 목표 방에 불이 남아 있으면,
## 남은 화점 중 가장 가까운 곳이 보이는 (열기가 견딜 만한) 위치로 전진한다.
func _advance(h: HoseLine, c: Crew, tick: int) -> void:
	if tick < h.next_advance_tick:
		return
	# 지난번 전진이 헛걸음이었나 (지시한 그 칸에 그대로 서 있다 — 열기에 막혔거나 갈 길이 없었다): 다음 시도를 점점 늦춘다.
	# 2026-11-27 사용자: 방수 중 대원들이 왔다갔다 한다 — 5초마다 전진을 지시했다가 한 틱 만에 풀려 방수 대형이 무너졌다
	if h.advance_from.x >= 0:
		h.advance_fails = h.advance_fails + 1 if c.leader.cell3() == h.advance_from else 0
		h.advance_from = Vector3i(-1, -1, -1)
	h.next_advance_tick = tick + mini(ADVANCE_EVERY_TICKS * (1 + h.advance_fails * 2), _advance_backoff_ticks)
	var room := fire.compartment_at(h.target.z, h.target.x, h.target.y)
	if room == null:
		return
	var grid := fire.grid
	var from := c.leader.pos
	var nearest := Vector2.INF
	for i in grid.room_and_door_cells[room.index]:
		if grid.state[i] != FuelGrid.State.BURNING:
			continue
		var p := grid.cell_of(i)
		var q := Vector2(p.x + 0.5, p.y + 0.5)
		if from.distance_squared_to(q) < from.distance_squared_to(nearest):
			nearest = q
	if nearest == Vector2.INF:
		return
	var spot := _approach_cell(c, nearest, h.target.z, h.pattern)
	if spot == Pathfinder.NO_CELL or Vector3i(spot.x, spot.y, h.target.z) == c.leader.cell3():
		return
	# 같은 방 안에서 한두 걸음 옮기는 것뿐이면 그 자리에서 계속 쏜다 (대형을 풀지 않는다).
	# 밖에서 문턱을 넘는 걸음·다른 방으로 넘어가는 걸음은 짧아도 막지 않는다 (2026-11-27 — 현관 밖 진압 분대가 들어가지 못했다)
	var here := c.leader.cell3()
	var crossing := building.cell(here.z, here.x, here.y) in BuildingData.OUTDOOR \
		or fire.compartment_at(here.z, here.x, here.y) != fire.compartment_at(h.target.z, spot.x, spot.y)
	if not crossing and (Vector2(spot) + Vector2(0.5, 0.5)).distance_to(from) * fire.building.cell_size_m < _advance_min_m:
		return
	h.advance_from = c.leader.cell3()
	units.order_move([c.id] as Array[int], Vector3i(spot.x, spot.y, h.target.z), pathfinder)
	# 갈 길이 없으면 접근 상태로 바꾸지 않는다 (한 틱 풀렸다 돌아오는 깜빡임을 막는다)
	if c.leader.path.is_empty():
		return
	h.approaching = true


# --- 매 틱 ---

func step(dt: float, tick: int) -> void:
	_update_flow_ratio(tick)
	_step_work(dt, tick)
	for c in fire.comps:
		c.cooling_kw = 0.0
		c.applied_lpm = 0.0
	_update_pending(tick)
	_update_hoses(tick)
	_update_charge(dt, tick)
	_update_supply(dt, tick)
	_apply_sprays(dt, tick)


## 관창 방수량 (L/분): 건물 밖에서 쏘면 65mm, 안이면 40mm (기획안 5-4). 옥내소화전은 건물 설비 값
func hose_lpm(h: HoseLine, v: Vehicle) -> float:
	if v == null:
		return building.indoor_lpm
	var leader := units.get_crew(h.crew_id).leader
	if building.cell(leader.level, floori(leader.pos.x), floori(leader.pos.y)) in BuildingData.OUTDOOR:
		return v.nozzle_65_lpm
	return v.nozzle_lpm


## 방마다 필요 방수량과 실제 방수량 비율 (지난 틱에 닿은 물 기준). 모자란 상태가 이어지면 관창수 보고 (기획안 5-4)
## 필요 방수량 (2026-11-13 사용자 결정 P2): 그 방 열방출률 1MW당 0.38 L/s (Barnett TP 2004/1), 타는 면적당 2 L/min 아래로는 내려가지 않는다 (Grimwood)
func _update_flow_ratio(tick: int) -> void:
	for c in fire.comps:
		c.required_lpm = maxf(_req_per_mw * c.q / 1000.0, _critical_per_m2 * c.burning_area_m2) * c.load_factor if c.burning_area_m2 > 0.0 else 0.0
		c.flow_ratio = c.applied_lpm / c.required_lpm if c.required_lpm > 0.0 else (10.0 if c.applied_lpm > 0.0 else 0.0)
		if c.applied_lpm > 0.0 and c.required_lpm > 0.0 and c.flow_ratio < 1.0:
			if not _short_since.has(c.index):
				_short_since[c.index] = tick
			elif tick - int(_short_since[c.index]) >= _short_ticks and not _short_reported.has(c.index):
				_short_reported[c.index] = true
				events.add(tick, "flow_short", {"room": c.display_name(), "crew": _nozzle_crew(c), "required": roundi(c.required_lpm),
					"applied": roundi(c.applied_lpm), "ratio": snappedf(c.flow_ratio, 0.01)})
		else:
			_short_since.erase(c.index)
			if c.flow_ratio >= 1.0 or c.burning_area_m2 <= 0.0:
				_short_reported.erase(c.index)


## 바깥으로 열린(깨진) 창·문이 있는 방인가 (배기구)
## 방수 밀림 (2026-11-26 사용자: 방수하면 화염이 다른 문·문틈으로 다른 방·복도로 번져야 하는데 그런 경우가 없다 —
## SOP 206-2.5·2.6 "작은 개구부로 주수 시 화염·연기 분출", "한쪽 개구부에서 방수하면 다른 쪽으로 화염·연기 분출"):
## 고온층이 뜨거운 방(push_min_t 이상)에 쏘면, 쏘는 쪽 개구부(조장에 가장 가까운 개구부)를 뺀 다른 열린 개구부로
## 고온층의 연기·열 일부가 옆 방으로 밀려간다. 분무가 직사보다 크다. 바깥으로 열린 배기구가 있으면 대부분 밖으로 빠져
## 집 안쪽으로는 push_vented_ratio 만큼만. 밀린 쪽 문 너머 칸은 복사열이 (1 + k) 배 (FuelGrid.spray_push) — 착화가 빨라진다.
## 처음 밀릴 때 쏘는 조가 무전한다
func _push_gases(h: HoseLine, leader: Firefighter, comp: Compartment, dt: float, tick: int) -> void:
	if comp.t_upper < _push_min_t:
		return
	if h.pattern == HoseLine.Pattern.PAINT:
		return
	var k := _push_fog if h.pattern == HoseLine.Pattern.FOG else _push_straight
	if k <= 0.0:
		return
	# 쏘는 쪽 개구부: 조장에 가장 가까운 그 방의 개구부
	var from: Opening = null
	for oi in comp.openings:
		var o: Opening = fire.openings[oi]
		if from == null or _opening_center(o).distance_to(leader.pos) < _opening_center(from).distance_to(leader.pos):
			from = o
	var vented := false
	for oi in comp.openings:
		var o: Opening = fire.openings[oi]
		if o != from and (o.is_open or o.broken) and (o.room_a == Opening.OUTSIDE or o.room_b == Opening.OUTSIDE):
			vented = true
	if vented:
		k *= _push_vented_ratio
	fire.grid.spray_push[comp.index] = {"from": from.index if from != null else -1, "k": k}
	var pushed: PackedStringArray = []
	for oi in comp.openings:
		var o: Opening = fire.openings[oi]
		if o == from or not (o.is_open or o.broken):
			continue
		var other := o.room_b if o.room_a == comp.index else o.room_a
		if other < 0:
			continue
		var n: Compartment = fire.comps[other]
		# 고온층의 연기와 열 일부가 넘어간다 (초당 k × push_rate_per_s)
		var f := minf(0.5, k * _push_rate * dt)
		var soot := comp.soot * f
		comp.soot -= soot
		n.soot += soot
		n.t_upper += (comp.t_upper - n.t_upper) * f
		if n.t_upper > comp.t_upper:
			n.t_upper = comp.t_upper
		pushed.append(n.display_name())
	if not pushed.is_empty() and not _push_warned.has(comp.index):
		_push_warned[comp.index] = true
		events.add(tick, "spray_push", {"crew": _crew_name(units.get_crew(h.crew_id)), "crew_id": h.crew_id, "room": comp.display_name(),
			"to": ", ".join(pushed), "vented": vented})


func _opening_center(o: Opening) -> Vector2:
	var s := Vector2.ZERO
	for c in o.cells:
		s += Vector2(c) + Vector2(0.5, 0.5)
	return s / maxf(1.0, o.cells.size())


func _vented(c: Compartment) -> bool:
	for oi in c.openings:
		var o: Opening = fire.openings[oi]
		if (o.is_open or o.broken) and (o.room_a == Opening.OUTSIDE or o.room_b == Opening.OUTSIDE):
			return true
	return false


func _nozzle_crew(c: Compartment) -> String:
	for h in hoses:
		if h.flowing:
			var cc := units.get_crew(h.crew_id)
			var cell := Vector2i(h.impact.floor())
			if fire.compartment_at(cc.leader.level, cell.x, cell.y) == c:
				return _crew_name(cc)
	return "관창수"


# --- 현장 작업 시간 (기획안 6-1, P4-1) ---

## 운전원 작업 시작: 소화전 점령·물탱크차 급수·송수구 연결. 시간 = 점령 + 호스 본 수 × 1본 연장 + 결합 × 2 (2인 기준, 혼자면 2배)
func _start_work(v: Vehicle, kind: String, target: int, dist_m: float, tick: int) -> void:
	var lengths := _work_lengths(dist_m)
	var base := _work_base_s(kind == "hydrant", dist_m)
	var helper := _helper_crew(v)
	var people := 2 if helper >= 0 else 1
	var total := base * (2.0 if people == 1 else 1.0)
	var labels := {"hydrant": "소화전 점령", "supply": "급수 연결", "fdc": "송수구 연결"}
	v.work = {"kind": kind, "label": labels.get(kind, kind), "target": target, "remain": total, "total": total, "people": people, "lengths": lengths, "helper": helper, "dist_m": dist_m}
	events.add(tick, "work_start", {"vehicle": _name(v), "work": labels.get(kind, kind), "seconds": roundi(total), "people": people, "lengths": lengths, "driver": v.driver_label()})


## 차량 옆(helper_radius_m)에 쉬고 있는 조가 있으면 2인 작업
func _helper_near(v: Vehicle) -> bool:
	return _helper_crew(v) >= 0


## 2인 작업을 도울 조 (차량 옆에서 쉬고 있는 조, 없으면 -1). 화면은 그 조의 조장이 차 쪽 결합을 하는 모습으로 그린다
func _helper_crew(v: Vehicle) -> int:
	var r := float(_tt.get("helper_radius_m", 4.0)) / _cell_m
	for c in units.crews:
		if c.leader.incapacitated or c.leader.aboard or c.leader.is_moving() or held_hose(c.id) != null:
			continue
		if c.leader.level == v.level and v.distance_to_body(c.leader.pos) <= r:
			return c.id
	return -1


func _step_work(dt: float, tick: int) -> void:
	for v in units.vehicles:
		if v.work.is_empty():
			continue
		if v.is_moving():
			v.work = {}
			continue
		# 송풍기 운반은 VentSystem 이 시간을 센다 (2026-12-08)
		if str(v.work.kind) == "fan":
			continue
		# 혼자 하던 중에 도울 대원이 차 옆에 오면 그때부터 둘이서 — 남은 시간이 절반 (한 명 보내기 '급수 지원', 2026-11-16)
		if int(v.work.get("people", 1)) == 1 and int(v.work.get("helper", -1)) < 0:
			var helper := _helper_crew(v)
			if helper >= 0:
				v.work.people = 2
				v.work.helper = helper
				v.work.remain = float(v.work.remain) * 0.5
				v.work.total = float(v.work.total) * 0.5
				events.add(tick, "work_helped", {"vehicle": _name(v), "work": str(v.work.label), "crew": _crew_name(units.get_crew(helper)), "driver": v.driver_label()})
		v.work.remain = float(v.work.remain) - dt
		if float(v.work.remain) > SimClock.EPSILON:
			continue
		var w := v.work
		v.work = {}
		match str(w.kind):
			"hydrant":
				_connect_hydrant_now(v, int(w.target), tick)
				# 소화전을 연 뒤 운전원은 깔린 호스를 따라 조작반으로 걸어 돌아온다 (2026-12-10 사용자 결정 — 물은 이미 나간다).
				# 이어서 중계 송수 같은 다른 일이 생겼으면 그 일이 먼저
				if v.work.is_empty():
					var back := maxf(1.0, float(w.get("dist_m", 0.0)) / maxf(0.1, float(_tt.get("driver_walk_mps", 1.2))))
					v.work = {"kind": "hose_return", "label": "복귀", "remain": back, "total": back, "people": 1, "target": int(w.target), "helper": -1}
			"supply":
				var p := units.get_vehicle(int(w.target))
				if p:
					_connect_supply_now(v, p, tick)


## 수관 준비 + 결합, 방수 개시(운전원이 압력을 올림) 시각 (2인 기준 — 조는 2인)
func _set_hose_timing(h: HoseLine, c: Crew, tick: int, outlet: bool) -> void:
	var prep := float(_tt.get("coupling_s", 5.0)) * (2.0 if not outlet else 1.0)
	if not outlet:
		prep += float(_tt.get("crew_hose_prep_s", 20.0))
	else:
		prep += float(_tt.get("crew_hose_prep_s", 20.0)) * 0.5  # 방수구 함의 호스·관창은 가까이 있다
	# 혼자면 2배. 3명 이상이어도 더 빨라지지 않는다 (교재 수치 없음 — 2026-11-16 결정)
	if c.able_workers() <= 1:
		prep *= 2.0
	h.ready_tick = tick + roundi(prep / SimClock.TICK_DT)
	# 준비가 끝나면 운전원이 서서히 송수한다 — 물머리가 관창에 닿을 때까지는 방수가 안 된다 (_update_charge)
	h.water_head = 0.0
	h.charged = false
	h.carried_loads = 1


## 작업 진행률 (0~1, 화면 진행 막대). 없으면 -1
func work_progress(v: Vehicle) -> float:
	if v.work.is_empty():
		return -1.0
	return 1.0 - float(v.work.remain) / maxf(0.1, float(v.work.total))


func _update_pending(tick: int) -> void:
	for v in units.vehicles:
		if v.is_moving():
			continue
		if v.pending_hydrant >= 0:
			var hy := v.pending_hydrant
			v.pending_hydrant = -1
			if _hydrant_distance(v, hy) <= _hydrant_range:
				_start_work(v, "hydrant", hy, _hydrant_distance(v, hy) * _cell_m, tick)
		if v.pending_supply >= 0:
			var p := units.get_vehicle(v.pending_supply)
			v.pending_supply = -1
			if p and v.pos.distance_to(p.pos) <= _supply_range:
				_start_work(v, "supply", p.id, v.pos.distance_to(p.pos) * _cell_m, tick)


## 조가 움직인 만큼 호스를 늘리거나(되돌아오면 줄이고), 적재 길이를 넘으면 조를 멈춘다.
## 휴대 한도(1인 2본)를 넘으면 차량에서 더 가져올 동안 멈춘다 (기획안 6-1)
func _update_hoses(tick: int) -> void:
	for h: HoseLine in hoses.duplicate():
		# 관창을 놓고 간 수관은 그대로 둔다 (주인이 풀린 수관은 crew_id -1). 다시 잡으러 가는 중·거두는 중은 따로 (2026-11-24)
		if h.dropped and not h.to_nozzle:
			continue
		var c := units.get_crew(h.crew_id)
		if c == null:
			continue
		var leader := c.leader
		if h.to_nozzle or h.recovering:
			_update_detached(h, c, tick)
			continue
		if h.to_outlet:
			# 수관을 시작할 곳(방수구·펌프차 후면)으로 가는 중: 닿으면 연결, 멈췄는데 못 닿았으면 1초마다 다시 길을 찾는다 (입구 대기 뒤 등)
			if _at_outlet(c, h):
				_connect_at_outlet(h, c, tick)
			elif not leader.is_moving() and not leader.incapacitated and tick % roundi(1.0 / SimClock.TICK_DT) == 0:
				units.order_move([c.id] as Array[int], h.points[0], pathfinder)
			continue
		if h.fetch_until >= 0:
			# 펌프차 후면에서 호스를 꺼내는 중: 서 있다. 끝나면 깔면서 간다
			if tick < h.fetch_until:
				continue
			h.fetch_until = -1
			for ff in c.members():
				ff.speed_factor = _drag_factor
		if h.resupply_until >= 0 and tick >= h.resupply_until:
			h.resupply_until = -1
			for ff in c.members():
				ff.speed_factor = _drag_factor
		if h.outlet < 0 and h.resupply_until < 0:
			# 한 사람이 들 수 있는 본 수 × 일하는 조원 수 (분대 3명이면 그만큼 더 들고 간다)
			var people := maxi(1, c.able_workers())
			var load_cells := people * float(_tt.get("carry_lengths_per_person", 2.0)) * float(_tt.get("hose_length_m", 15.0)) / _cell_m
			if load_cells > 0.0 and h.length_cells() > load_cells * h.carried_loads:
				h.carried_loads += 1
				h.resupply_until = tick + roundi(float(_tt.get("resupply_s", 30.0)) / SimClock.TICK_DT)
				for ff in c.members():
					ff.speed_factor = 0.0
				events.add(tick, "hose_resupply", {"crew": _crew_name(c), "crew_id": c.id, "lengths": roundi(h.length_cells() * _cell_m / float(_tt.get("hose_length_m", 15.0)))})
		var cell := leader.cell3()
		var last := h.points[-1]
		if cell == last:
			continue
		if h.points.size() >= 2 and cell == h.points[-2]:
			h.points.pop_back()
		else:
			var seg := pathfinder.find_path(last, cell)
			for k in range(1, seg.size()):
				h.points.append(seg[k])
		if h.length_cells() <= h.max_cells:
			h.at_limit = false
			continue
		while h.points.size() > 1 and h.length_cells() > h.max_cells:
			h.points.pop_back()
		var end := h.points[-1]
		leader.pos = Vector2(end.x + 0.5, end.y + 0.5)
		leader.level = end.z
		for ff in c.list:
			ff.path.clear()
		if not h.at_limit:
			h.at_limit = true
			events.add(tick, "hose_limit", {"crew": _crew_name(c), "crew_id": c.id})


func _update_supply(dt: float, tick: int) -> void:
	var minutes := dt / 60.0
	# 탱크 쪽 시간은 water_scale 배로 빠르다 (2026-12-11 사용자 결정 — 불 끄는 물의 양은 그대로)
	var tank_minutes := minutes * water_scale
	# 물탱크차 → 펌프차
	for t in units.vehicles:
		if t.supply_to < 0:
			continue
		var p := units.get_vehicle(t.supply_to)
		var rate: float = t.transfer_lpm if t.transfer_lpm > 0.0 else t.relay_lpm
		var amount := minf(rate * tank_minutes, minf(t.tank_l, p.tank_capacity - p.tank_l))
		t.tank_l -= amount
		p.tank_l += amount
		t.supply_out_lpm = amount / maxf(0.000001, tank_minutes)
	# 소화전 → 차량 (탱크를 채운다)
	for v in units.vehicles:
		if v.supply_to < 0:
			v.supply_out_lpm = 0.0
		v.hydrant_in_lpm = 0.0
		if v.hydrant >= 0:
			var before := v.tank_l
			v.tank_l = minf(v.tank_capacity, v.tank_l + _hydrant_lpm * tank_minutes)
			v.hydrant_in_lpm = (v.tank_l - before) / maxf(0.000001, tank_minutes)
	# 펌프차 → 관창
	for v in units.vehicles:
		if not v.is_pump():
			continue
		var flowing: Array[HoseLine] = []
		for h in hoses_of_vehicle(v.id):
			# 관창수가 목표와 다른 층에 있으면 관창을 열지 않는다 — 물도 줄지 않는다 (2026-11-24: 닿지 않는데 탱크만 비었다)
			if h.flowing and not h.approaching and h.charged and tick >= h.resupply_until \
					and (h.exterior or units.get_crew(h.crew_id).leader.level == h.target.z):
				flowing.append(h)
		# 이 차에서 물을 받는 방수포 (굴절차 포함) — 관창과 쓰려는 양에 비례해 함께 나눈다 (2026-12-22)
		var mons: Array = []
		if monitors != null:
			for st in monitors.streams:
				if monitors.source_of(st, tick) == v:
					mons.append(st)
		if flowing.is_empty() and mons.is_empty():
			continue
		var demand := 0.0
		for h in flowing:
			demand += hose_lpm(h, v) * tank_minutes * float(_flow.get(h.pattern, 1.0))
		if not mons.is_empty():
			demand += monitors.lpm() * tank_minutes * mons.size()
		var used := minf(demand, v.tank_l)
		v.tank_l -= used
		var fraction := used / demand if demand > 0.0 else 0.0
		for st in mons:
			st.flow_fraction = fraction
			st.fed_tick = tick
			_warn_monitor(st, v, fraction, tick)
		for h in flowing:
			h.flow_fraction = fraction
			# 탱크가 모자라면 수관 안에 든 물이 먼저 나간다 (탱크가 빈 뒤 몇 초 더 나오다 끊긴다 — 실제 부피, 실제 시간)
			if fraction < 1.0 and h.fill_l > 0.0:
				var full := hose_lpm(h, v) * minutes * float(_flow.get(h.pattern, 1.0))
				var take := minf(full * (1.0 - fraction), h.fill_l)
				h.fill_l -= take
				h.flow_fraction = minf(1.0, fraction + take / maxf(0.0001, full))
			_warn_flow(h, tick)
		if v.tank_l <= v.tank_capacity * LOW_TANK_RATIO and not _low_warned.has(v.id):
			_low_warned[v.id] = true
			events.add(tick, "tank_low", {"vehicle": _name(v), "crew": "%s 운전원" % _name(v), "percent": roundi(v.tank_l / v.tank_capacity * 100.0)})
		elif v.tank_l > v.tank_capacity * 0.5:
			_low_warned.erase(v.id)
		if v.tank_l <= EMPTY_TANK_L and not v.tank_empty_logged:
			v.tank_empty_logged = true
			events.add(tick, "tank_empty", {"vehicle": _name(v)})
		elif v.tank_l > EMPTY_TANK_L * 100.0:
			v.tank_empty_logged = false
	_update_indoor(tank_minutes, tick)


## 관창 물이 약해지거나 끊기면 관창수가 한 번 무전 (2026-12-22 사용자: 물이 떨어지면 방수가 끊겨야 한다 — 지휘관이 듣고 급수를 늘린다)
func _warn_flow(h: HoseLine, tick: int) -> void:
	var c := units.get_crew(h.crew_id)
	if c == null:
		return
	if h.flow_fraction >= 0.9:
		h.flow_warned = 0
	elif h.flow_fraction <= 0.0 and h.flow_warned < 2:
		h.flow_warned = 2
		events.add(tick, "nozzle_dry", {"crew": _crew_name(c), "crew_id": c.id})
	elif h.flow_fraction < _weak_ratio and h.flow_warned < 1:
		h.flow_warned = 1
		events.add(tick, "nozzle_weak", {"crew": _crew_name(c), "crew_id": c.id, "percent": roundi(h.flow_fraction * 100.0)})


## 방수포 물이 끊기면 그 차 운전원이 한 번 무전
func _warn_monitor(st: MonitorSystem.Stream, v: Vehicle, fraction: float, tick: int) -> void:
	if fraction <= 0.0 and not st.dry_warned:
		st.dry_warned = true
		var m := units.get_vehicle(st.vehicle_id)
		events.add(tick, "monitor_dry", {"vehicle": _name(m if m != null else v), "crew": "%s 운전원" % _name(v)})
	elif fraction > 0.5:
		st.dry_warned = false


## 경계 관창의 방수 (2026-11-24): 바깥 지상에서 겨눈 창·외벽(위층일 수 있다)에 물이 맞는다.
## 열렸거나 깨진 창이면 물이 안으로 들어가 창 안쪽을 적시고 그 방을 식힌다. 닫힌 창·외벽이면 겉만 적신다 —
## 유리는 깨지 않는다. 겉을 적셔 달궈지는 것을 막는 효과는 ExposureSystem이 spraying 으로 본다
func _spray_exterior(h: HoseLine, leader: Firefighter, dt: float, tick: int) -> void:
	var grid := fire.grid
	var goal := Vector2(h.target.x + 0.5, h.target.y + 0.5)
	h.aim = goal
	h.impact = goal
	if (goal - leader.pos).length_squared() > 0.0001:
		h.facing = (goal - leader.pos).angle()
	if not exterior_reach(leader.pos, leader.level, h.target):
		h.blocked = true
		return
	h.blocked = false
	h.spraying = true
	var o := fire.opening_at(h.target)
	if o == null or not (o.is_open or o.broken):
		return
	var v := units.get_vehicle(h.vehicle_id)
	var liters := hose_lpm(h, v) / 60.0 * dt * h.flow_fraction * float(_flow.get(h.pattern, 1.0))
	var room: Compartment = fire.comps[o.room_a] if o.room_a >= 0 and o.room_a < fire.comps.size() else null
	if room:
		room.cooling_kw += liters / dt * _water_kj * _gas_eff[h.pattern]
		room.water_applied_l += liters
		room.applied_lpm += liters / dt * 60.0
	var cell := Vector2i(h.target.x, h.target.y)
	var cells := _reachable_cells(h.target.z, goal, cell, grid.cells_in_radius(h.target.z, goal, _radius[h.pattern]))
	var total_w := 0.0
	var weights := PackedFloat32Array()
	for i in cells:
		var w := 0.2 + (grid.hrr[i] if grid.state[i] == FuelGrid.State.BURNING else 0.0)
		weights.append(w)
		total_w += w
	for k in cells.size():
		var i := cells[k]
		var was_burning := grid.state[i] == FuelGrid.State.BURNING
		grid.apply_water(i, liters * weights[k] / total_w, _fuel_eff[h.pattern], fire.comps)
		if was_burning:
			h.flame_tick = tick


## 관창 방향 (2026-12-08 사용자 결정): 분무·펄싱·엄호는 관창 앞으로만, 직사·펜슬링·페인팅은 ±straight_swing_deg 안에서만 겨눈다.
## 겨눈 곳이 그보다(분무는 spray_turn_deg 보다) 더 벗어나면 조가 spray_turn_dps 빠르기로 몸을 돌린다 — 도는 동안 물은 돌고 있는 방향으로.
## 처음 쏠 때는 겨눈 쪽을 보고 선다. → 실제로 물이 향하는 지점
func _face(h: HoseLine, from: Vector2, shoot: Vector2, dt: float) -> Vector2:
	var to := shoot - from
	if to.length_squared() < 0.0001:
		return shoot
	var want := to.angle()
	if is_nan(h.facing):
		h.facing = want
		h.turning = false
		return shoot
	var swing := spray_swing(h.pattern)
	var dev := wrapf(want - h.facing, -PI, PI)
	if absf(dev) > maxf(swing, _turn_trigger):
		h.turning = true
	if h.turning:
		var step := _turn_rate * dt
		if absf(dev) <= step:
			h.facing = want
			h.turning = false
		else:
			h.facing = wrapf(h.facing + signf(dev) * step, -PI, PI)
		dev = wrapf(want - h.facing, -PI, PI)
	return from + Vector2.from_angle(h.facing + clampf(dev, -swing, swing)) * to.length()


## 몸을 돌리지 않고 관창만 돌려 겨눌 수 있는 각도 (라디안, 좌우 각각)
func spray_swing(pattern: int) -> float:
	match pattern:
		HoseLine.Pattern.STRAIGHT, HoseLine.Pattern.PENCIL, HoseLine.Pattern.PAINT:
			return _swing_straight
	return _swing_fog


func _apply_sprays(dt: float, tick: int) -> void:
	var grid := fire.grid
	grid.spray_push.clear()
	for h in hoses:
		# spraying = 이번 틱에 실제로 물이 나갔는가 — 아래 관문을 다 지나야 참 (그림·엄호·경계 판정이 본다)
		h.spraying = false
		if not h.flowing:
			h.facing = NAN
			h.turning = false
			continue
		var leader := units.get_crew(h.crew_id).leader
		if leader.incapacitated:
			continue
		# 방수 위치로 가는 중에는 쏘지 않는다. 도착하면(또는 수관 길이에 걸려 멈추면) 다음 틱부터 물이 나온다
		if h.approaching:
			h.facing = NAN
			h.turning = false
			if not leader.is_moving():
				h.approaching = false
			continue
		if h.flow_fraction <= 0.0 or not h.charged or tick < h.resupply_until:
			continue
		if h.exterior:
			_spray_exterior(h, leader, dt, tick)
			continue
		if leader.level != h.target.z:
			h.blocked = true
			continue
		var seen_flame := _sweep(h, leader, dt)
		if h.three_d:
			_three_d_stage(h, leader, seen_flame, tick)
		# 펄싱은 앞쪽 상층부 연기층, 페인팅은 가까운 벽·천장을 겨눈다 (화점은 _sweep 이 찾은 그대로 — 전진 판단에 쓴다)
		var shoot := h.aim
		if h.pattern == HoseLine.Pattern.PULSE or h.pattern == HoseLine.Pattern.PAINT:
			shoot = _upper_aim(h, leader)
		h.burst_off = _burst_off(h, tick)
		if seen_flame:
			h.flame_tick = tick
		# 화점이 안 보이거나(연기) 보여도 진입 거리 밖이면 더 다가간다 (2026-11-30 — 화점 부근으로 밀고 들어간다)
		if not seen_flame or leader.pos.distance_to(h.aim) > attack_cells(h.pattern) + 0.5:
			_advance(h, units.get_crew(h.crew_id), tick)
			# 더 다가가려고 걷기 시작했으면 이번 틱에는 쏘지 않는다
			if h.approaching:
				continue
		shoot = _face(h, leader.pos, shoot, dt)
		var trace := _trace(leader.level, leader.pos, shoot, _range[h.pattern], nozzle_height(leader))
		h.impact = trace.impact
		h.blocked = trace.blocked
		h.spraying = true
		var v := units.get_vehicle(h.vehicle_id)
		var lpm := hose_lpm(h, v)
		var flow_k: float = _pulse_flow[clampi(h.pulse, 0, 2)] if h.pattern == HoseLine.Pattern.PULSE else float(_flow.get(h.pattern, 1.0))
		var liters := lpm / 60.0 * dt * h.flow_fraction * flow_k
		var impact_cell := Vector2i(h.impact.floor())
		var comp := fire.compartment_at(leader.level, impact_cell.x, impact_cell.y)
		if comp:
			var gas_eff: float = _gas_eff[h.pattern]
			if (h.pattern == HoseLine.Pattern.PULSE or h.pattern == HoseLine.Pattern.PAINT) and comp.area > _3d_max_area:
				gas_eff *= _3d_max_area / comp.area  # 3D 주수는 70㎡ 이상 구획에 부적합 (교재 206쪽)
			comp.cooling_kw += liters / dt * _water_kj * gas_eff
			if h.pattern == HoseLine.Pattern.PAINT:
				paint_walls(comp, dt, h.flow_fraction)
			comp.water_applied_l += liters
			comp.applied_lpm += liters / dt * 60.0
			_push_gases(h, leader, comp, dt, tick)
			# 배기구 없는 방에 분무: 수증기가 고온층과 섞여 뜨거운 가스가 바닥까지 내려온다 (화재1 34쪽)
			var steamy := h.pattern == HoseLine.Pattern.FOG or (h.pattern == HoseLine.Pattern.PULSE and h.pulse >= 2)
			if steamy and comp.t_upper > 200.0 and not _vented(comp):
				comp.layer_depth += (comp.height * 0.9 - comp.layer_depth) * minf(1.0, _fog_mix * dt)
				if not _steam_warned.has(comp.index):
					_steam_warned[comp.index] = true
					events.add(tick, "steam_mix", {"room": comp.display_name(), "crew": _crew_name(units.get_crew(h.crew_id))})
		elif grid.door_rooms.has(grid.index(leader.level, impact_cell.x, impact_cell.y)):
			# 문 칸에 맞은 물은 그 문이 붙은 방에 닿은 것으로 센다. 문 칸은 어느 구획에도 들지 않아 예전에는 방수량이 0으로 잡혔고,
			# 그래서 타는 문은 아무리 쏴도 '방수량 부족'으로 꺼지지 않았다 (2026-11-13 고침: 현관문이 다 탈 때까지 진압조가 입구에 묶였다)
			for r: int in grid.door_rooms[grid.index(leader.level, impact_cell.x, impact_cell.y)]:
				if r >= 0:
					fire.comps[r].applied_lpm += liters / dt * 60.0
					fire.comps[r].water_applied_l += liters
		# 타는 셀에 물이 먼저 가도록 열방출률로 가중.
		# 퍼지는 물은 벽·닫힌 문·안 깨진 창을 넘지 않는다 (2026-11-24 — 전에는 맞은 곳 둘레의 칸을 가림 없이 적셔
		# 분무·엄호 주수가 벽 뒤를 적셨고, 벽·문·창 칸을 겨누면 그 뒤 불에 물이 닿았다)
		# 가연물 냉각 효율: 화점을 못 보고 쏘면(연기 속 천장·벽 주수) 가연물에 닿는 물이 적다 (SOP 202-1.5, 206-2.2),
		# 직사는 멀수록 흩어진다 (2026-11-30)
		var fuel_eff: float = _fuel_eff[h.pattern] * range_eff(h.pattern, leader.pos.distance_to(h.impact)) * (1.0 if seen_flame else _blind_fuel)
		var cells := _reachable_cells(leader.level, trace.origin, impact_cell, grid.cells_in_radius(leader.level, h.impact, _radius[h.pattern]))
		var weights := PackedFloat32Array()
		var total_w := 0.0
		for i in cells:
			var w := 0.2 + (grid.hrr[i] if grid.state[i] == FuelGrid.State.BURNING else 0.0)
			weights.append(w)
			total_w += w
		var wasted := liters
		for k in cells.size():
			var i := cells[k]
			var share := liters * weights[k] / total_w
			var was_burning := grid.state[i] == FuelGrid.State.BURNING
			grid.apply_water(i, share, fuel_eff, fire.comps)
			if was_burning:
				wasted -= share
				h.flame_tick = tick
		if comp and comp.t_upper < _damage_temp:
			comp.water_damage_l += maxf(0.0, wasted)


## 관창수가 물줄기를 훑는다: 목표 지점이 속한 방 안에서, 사거리 안이고 물줄기가 닿는 타는 셀 중
## 지금 겨눈 곳에서 가장 가까운 곳으로 겨냥을 옮긴다. 타는 곳이 없으면 목표 지점으로 돌아간다.
## 겨눌 화점을 찾았으면 true.
func _sweep(h: HoseLine, leader: Firefighter, dt: float) -> bool:
	var grid := fire.grid
	var target := Vector2(h.target.x + 0.5, h.target.y + 0.5)
	var goal := target
	var found := false
	var room := fire.compartment_at(h.target.z, h.target.x, h.target.y)
	if room:
		var best_d := INF
		for i in grid.room_and_door_cells[room.index]:
			if grid.state[i] != FuelGrid.State.BURNING:
				continue
			var c := grid.cell_of(i)
			var p := Vector2(c.x + 0.5, c.y + 0.5)
			if leader.pos.distance_to(p) > _range[h.pattern]:
				continue
			# 연기 속에서 보이지 않는 불꽃은 겨누지 못한다 (SOP 202-1.5 — 열화상카메라 또는 가까이 가서 찾는다, 2026-11-30)
			if not sees(c.z, c.x, c.y):
				continue
			var d := h.aim.distance_squared_to(p)
			if d < best_d and not _trace(leader.level, leader.pos, p, _range[h.pattern], nozzle_height(leader)).blocked:
				best_d = d
				goal = p
				found = true
	if not found and room:
		# 목표 방의 불이 보이지 않으면, 가는 길에 있는(목표보다 가까운) 보이는 불부터 끈다 — 진압하며 전진 (화재1 '연소 중인 곳을
		# 제압하며 화점으로'). 2026-11-24: 퍼지는 물이 벽을 넘지 않게 고치자, 복도에 번진 불 때문에 전진하지 못하고
		# 벽만 쏘고 서 있었다 (전에는 벽 너머로 복도 불을 식혀 나아갔다)
		var reach := leader.pos.distance_to(target)
		var best_d := INF
		for i in grid.burning:
			var c := grid.cell_of(i)
			if c.z != leader.level:
				continue
			var p := Vector2(c.x + 0.5, c.y + 0.5)
			var d := leader.pos.distance_to(p)
			if d > _range[h.pattern] or d >= reach or d >= best_d or not sees(c.z, c.x, c.y):
				continue
			if not _trace(leader.level, leader.pos, p, _range[h.pattern], nozzle_height(leader)).blocked:
				best_d = d
				goal = p
				found = true
	h.aim = h.aim.move_toward(goal, SWEEP_CELLS_PER_S * dt)
	return found


## from에서 to 방향으로 물줄기를 보낸다. 벽·닫힌 문·깨지지 않은 창에 막히면 그 앞에서 멈춘다.
## nozzle_h > 0 이면 그 높이 이상의 가구·바깥 차량 차체에도 막힌다 (2026-11-24) — 물은 그 가구·차 겉에 닿는다
## (타는 장롱이면 거기에 물이 간다). 관창보다 낮은 가구(침대·탁자)는 넘어간다. 0 이면 가구·차량은 보지 않는다 (퍼지는 물).
## origin = 물이 퍼지기 시작하는 곳: 표면(벽·문·창·가구)에 맞았으면 그 바로 앞(쏘는 쪽)의 점, 아니면 맞은 곳 —
## 퍼지는 물이 그 표면 뒤로 넘어가지 않게 하는 데 쓴다 (_reachable_cells)
func _trace(level: int, from: Vector2, to: Vector2, max_cells: float, nozzle_h := 0.0) -> Dictionary:
	var dir := to - from
	var dist := minf(dir.length(), max_cells)
	if dist < 0.01:
		return {"impact": from, "blocked": false, "origin": from}
	dir = dir.normalized()
	var last := from
	var goal_cell := Vector2i(to.floor())
	var start_cell := Vector2i(from.floor())
	var t := 0.25
	while t <= dist:
		var p := from + dir * t
		var c := Vector2i(p.floor())
		if not _water_passes(level, c):
			# 겨눈 곳이 바로 그 벽·문·창이면 표면에는 물이 닿는다 (그 뒤로는 가지 않는다)
			if c == goal_cell:
				return {"impact": p, "blocked": false, "origin": last}
			return {"impact": last, "blocked": true, "origin": last}
		if nozzle_h > 0.0 and c != start_cell and _stops_stream(level, c, p, nozzle_h):
			# 키 큰 가구·차체: 물은 그 겉(이 칸)에 닿는다. 겨눈 곳이 그것이면 막힌 것이 아니다
			return {"impact": p, "blocked": c != goal_cell, "origin": last}
		last = p
		t += 0.25
	var end := from + dir * dist
	return {"impact": end, "blocked": false, "origin": end}


## 이 칸(점 p)에서 관창 높이 nozzle_h 의 물줄기가 멈추는가: 그 높이 이상의 가구, 또는 바깥에 선 차량 차체
func _stops_stream(level: int, c: Vector2i, p: Vector2, nozzle_h: float) -> bool:
	if float(_furn_h.get(Vector3i(c.x, c.y, level), 0.0)) >= nozzle_h:
		return true
	if _vehicles_block and building.cell(level, c.x, c.y) in BuildingData.OUTDOOR:
		for v in units.vehicles:
			if v.level == level and not v.away and v.height_m >= nozzle_h and Geometry2D.is_point_in_polygon(p, v.footprint()):
				return true
	return false


## 관창 높이 (m): 낮은 자세면 낮다
func nozzle_height(ff: Firefighter) -> float:
	return _nozzle_low_h if ff != null and ff.crouched else _nozzle_h


## 맞은 곳 둘레의 칸들(cells — 연료 격자 번호) 가운데 물이 실제로 닿는 칸: origin(물이 퍼지기 시작하는 곳)에서 곧게 닿는 칸과
## 물이 직접 맞은 칸(impact_cell — 타는 문이면 그 문). 벽·닫힌 문·안 깨진 창 뒤의 칸은 뺀다
func _reachable_cells(level: int, origin: Vector2, impact_cell: Vector2i, cells: PackedInt32Array) -> PackedInt32Array:
	var grid := fire.grid
	var out := PackedInt32Array()
	var origin_cell := Vector2i(origin.floor())
	for i in cells:
		var c := grid.cell_of(i)
		var cell := Vector2i(c.x, c.y)
		if cell == impact_cell or cell == origin_cell:
			out.append(i)
			continue
		if not _trace(level, origin, Vector2(cell.x + 0.5, cell.y + 0.5), INF).blocked:
			out.append(i)
	return out


func _water_passes(level: int, c: Vector2i) -> bool:
	var t := building.cell(level, c.x, c.y)
	match t:
		BuildingData.Cell.WALL, BuildingData.Cell.VOID, BuildingData.Cell.SHAFT:
			return false
		BuildingData.Cell.DOOR, BuildingData.Cell.WINDOW:
			var o := fire.opening_at(Vector3i(c.x, c.y, level))
			return o != null and o.is_open
	return true


## 소화전에서 차체 옆면까지의 거리 (흡수관은 차체 옆에 연결한다)
func _hydrant_distance(v: Vehicle, hydrant: int) -> float:
	return v.distance_to_body(Vector2(building.hydrants[hydrant]) + Vector2(0.5, 0.5))


func _connect_hydrant_now(v: Vehicle, hydrant: int, tick: int) -> void:
	if hydrant in hydrants_out:
		events.add(tick, "hydrant_out", {"vehicle": _name(v), "driver": v.driver_label()})
		relay_after_hydrant.erase(v.id)
		return
	# 먼저 결합을 끝낸 차들로 자리가 찼으면 (붙이는 중인 차는 세지 않는다)
	if units.vehicles.filter(func(o: Vehicle) -> bool: return o.id != v.id and o.hydrant == hydrant).size() >= _hydrant_max_lines:
		events.add(tick, "hydrant_full", {"vehicle": _name(v), "driver": v.driver_label(), "max": _hydrant_max_lines})
		relay_after_hydrant.erase(v.id)
		return
	v.hydrant = hydrant
	events.add(tick, "hydrant_connected", {"vehicle": _name(v), "driver": v.driver_label()})
	# 후착대 운전원: 소화전을 점령했으면 이어서 선착 펌프차에 중계 송수 (받는 차가 소화전·다른 급수를 이미 받고 있으면 하지 않는다)
	if relay_after_hydrant.has(v.id):
		var to := units.get_vehicle(int(relay_after_hydrant[v.id]))
		relay_after_hydrant.erase(v.id)
		if to and to.hydrant < 0 and not fed_by_vehicle(to.id):
			connect_relay(v.id, to.id, tick)


func _connect_supply_now(t: Vehicle, p: Vehicle, tick: int) -> void:
	t.supply_to = p.id
	var relay := t.is_pump() and t.transfer_lpm <= 0.0
	events.add(tick, "relay_connected" if relay else "supply_connected", {"vehicle": _name(t), "to": _name(p), "driver": t.driver_label(),
		"lpm": roundi(t.relay_lpm) if relay else roundi(t.transfer_lpm)})


func _disconnect(v: Vehicle, tick: int) -> void:
	if v.hydrant >= 0:
		v.hydrant = -1
		events.add(tick, "hydrant_disconnected", {"vehicle": _name(v)})
	if v.supply_to >= 0:
		v.supply_to = -1
	for t in units.vehicles:
		if t.supply_to == v.id:
			t.supply_to = -1


func _name(v: Vehicle) -> String:
	return v.display_name(units.squads[v.squad_id].name)


func _crew_name(c: Crew) -> String:
	return units.crew_name(c)


## 옥내소화전 수관: 건물 수조에서 물을 쓴다. 송수구가 연결되면 그 펌프차로 옮겨 탄다 (SOP 235, R10)
func _update_indoor(minutes: float, tick: int) -> void:
	var flowing: Array[HoseLine] = []
	for h in hoses:
		if h.vehicle_id != INDOOR:
			continue
		if fdc_vehicle >= 0:
			h.vehicle_id = fdc_vehicle
			continue
		if h.flowing and not h.approaching:
			flowing.append(h)
	if flowing.is_empty():
		return
	var demand := building.indoor_lpm * minutes * flowing.size()
	var used := minf(demand, indoor_tank_l)
	indoor_tank_l -= used
	for h in flowing:
		h.flow_fraction = used / demand
	if indoor_tank_l <= EMPTY_TANK_L and not _indoor_empty_logged:
		_indoor_empty_logged = true
		events.add(tick, "indoor_hydrant_empty", {"crew": _crew_name(units.get_crew(flowing[0].crew_id))})


## 엄호 주수 안에 있는가: 같은 층에서 엄호 관창(방수 중)과 cover_protect_m 안 (SOP 203-2.1, R11)
func is_covered(level: int, pos: Vector2) -> bool:
	for h in hoses:
		if h.pattern != HoseLine.Pattern.COVER or not h.flowing or h.approaching or h.flow_fraction <= 0.0:
			continue
		var leader := units.get_crew(h.crew_id).leader
		if leader.level == level and leader.pos.distance_to(pos) <= _cover_cells:
			return true
	return false
