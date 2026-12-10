class_name Pathfinder
extends RefCounted
## 셀 격자 길찾기. 층마다 AStarGrid2D를 두고, 다른 층으로 갈 때는 계단을 거친다.
## 경로는 Vector3i(x, y, 층) 목록이다.

const NO_CELL := Vector2i(-1, -1)
## 대형 슬롯 탐색 시 살펴볼 최대 셀 수
const FORMATION_SEARCH_LIMIT := 400

var _building: BuildingData
var _grids: Dictionary = {}  # level -> AStarGrid2D
## 닫힌 문 등으로 일시적으로 막힌 셀 (Vector3i -> true)
var _blocked: Dictionary = {}
var _outdoor: Dictionary = {}  # level -> AStarGrid2D (건물 밖 칸만, find_path_outdoors)
## 멈춰 선 차량 몸통 칸 (2026-12-10 사용자 결정 — 사람은 차를 지나가거나 차와 겹쳐 서지 못한다).
## 차 id -> [층, 칸 목록, 자리 열쇠] · 칸마다 몇 대가 막는지 (Vector3i -> 수)
var _veh: Dictionary = {}
var _veh_count: Dictionary = {}
## 차체 바닥이 차도 위에 있는지 볼 때 표본을 찍는 간격 (셀)
const VEHICLE_SAMPLE_CELLS := 0.5


func _init(building: BuildingData) -> void:
	_building = building
	for level in building.levels():
		var grid := AStarGrid2D.new()
		grid.region = Rect2i(0, 0, building.width, building.height)
		grid.cell_size = Vector2.ONE
		grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		# 대각 거리(옥타일)로 재면 같은 길이의 길 가운데 대각·직선이 번갈아 나오는 지그재그가 줄어든다
		# (2026-12-07 사용자: 대원 움직임 — 주택 견본 5길에서 방향 바뀜 36 → 16번, 길 길이는 같다)
		grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
		grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
		grid.update()
		for y in building.height:
			for x in building.width:
				if not building.is_walkable(level, x, y):
					grid.set_point_solid(Vector2i(x, y))
		# 가구: 느림·막힘은 지나가기 어렵게 (세대 집기 세트, P2-2). 완전히 막지는 않아 길이 끊기지 않는다
		for item in building.furniture(level):
			var wgt := float(item.get("weight", 1.0))
			if wgt <= 1.0:
				continue
			var r: Rect2i = item.rect
			for y in range(r.position.y, r.end.y):
				for x in range(r.position.x, r.end.x):
					if building.is_walkable(level, x, y):
						grid.set_point_weight_scale(Vector2i(x, y), wgt)
		_grids[level] = grid


## 지나가기 어렵게 (입구에 내려놓은 구조자 등): 길찾기가 돌아가는 비용 배율. 1이면 원래대로
func set_weight(level: int, cell: Vector2i, w: float) -> void:
	if _grids.has(level) and _building.is_walkable(level, cell.x, cell.y):
		_grids[level].set_point_weight_scale(cell, w)


## 셀을 막거나 연다 (닫힌 문). 원래 걸을 수 없는 셀은 무시한다.
func set_blocked(level: int, cell: Vector2i, blocked: bool) -> void:
	if not _building.is_walkable(level, cell.x, cell.y) or not _grids.has(level):
		return
	var key := Vector3i(cell.x, cell.y, level)
	if blocked:
		_blocked[key] = true
	else:
		_blocked.erase(key)
	_grids[level].set_point_solid(cell, blocked or _veh_count.has(key))


## 지금 지나갈 수 있는 셀인지 (도면상 걸을 수 있고, 닫힌 문·멈춘 차로 막히지 않음)
func passable(level: int, x: int, y: int) -> bool:
	var key := Vector3i(x, y, level)
	return _building.is_walkable(level, x, y) and not _blocked.has(key) and not _veh_count.has(key)


## 멈춘 차의 몸통 칸을 사람 길에서 막는다 (corners = 차체 바닥 네 모서리, 셀 좌표). 빈 corners 면 연다.
## 칸 가운데가 몸통 안이면 막는다. 같은 자리면 다시 계산하지 않는다
func set_vehicle(id: int, level: int, corners: PackedVector2Array) -> void:
	var key := str(level) + ":" + str(corners)
	if _veh.has(id) and str(_veh[id][2]) == key:
		return
	if _veh.has(id):
		for c: Vector2i in _veh[id][1]:
			_veh_add(int(_veh[id][0]), c, -1)
		_veh.erase(id)
	if corners.size() < 4 or not _grids.has(level):
		return
	var cells: Array[Vector2i] = []
	var lo := corners[0]
	var hi := corners[0]
	for p in corners:
		lo = lo.min(p)
		hi = hi.max(p)
	for y in range(floori(lo.y), ceili(hi.y)):
		for x in range(floori(lo.x), ceili(hi.x)):
			if Geometry2D.is_point_in_polygon(Vector2(x + 0.5, y + 0.5), corners) and _building.is_walkable(level, x, y):
				cells.append(Vector2i(x, y))
	for c in cells:
		_veh_add(level, c, 1)
	_veh[id] = [level, cells, key]


## 이 칸을 차가 막고 있는가
func vehicle_blocked(level: int, cell: Vector2i) -> bool:
	return _veh_count.has(Vector3i(cell.x, cell.y, level))


func _veh_add(level: int, c: Vector2i, n: int) -> void:
	var key := Vector3i(c.x, c.y, level)
	var left := int(_veh_count.get(key, 0)) + n
	if left > 0:
		_veh_count[key] = left
	else:
		_veh_count.erase(key)
	var solid := not _building.is_walkable(level, c.x, c.y) or _blocked.has(key) or left > 0
	_grids[level].set_point_solid(c, solid)
	if _outdoor.has(level):
		_outdoor[level].set_point_solid(c, solid or not (_building.cell(level, c.x, c.y) in BuildingData.OUTDOOR))


## 차체 바닥(네 모서리, 셀 좌표)이 전부 가장 아래층 차도 위에 있는지
func vehicle_fits(corners: PackedVector2Array) -> bool:
	var ground := _building.levels()[0]
	var along := corners[1] - corners[0]
	var across := corners[3] - corners[0]
	var n_along := maxi(1, ceili(along.length() / VEHICLE_SAMPLE_CELLS))
	var n_across := maxi(1, ceili(across.length() / VEHICLE_SAMPLE_CELLS))
	for i in n_along + 1:
		for j in n_across + 1:
			var p := corners[0] + along * (float(i) / n_along) + across * (float(j) / n_across)
			# 모서리가 셀 경계에 걸친 경우 안쪽 셀로 판정
			p = p.lerp(corners[0] + along * 0.5 + across * 0.5, 0.001)
			if _building.cell(ground, floori(p.x), floori(p.y)) != BuildingData.Cell.ROAD:
				return false
	return true


## 건물 밖으로만 가는 경로 (P4-5: 고른 진입구까지 건물을 가로지르지 않고 둘러 간다). 같은 층만. 못 가면 빈 배열
func find_path_outdoors(start: Vector3i, goal: Vector3i) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	if start.z != goal.z or not _grids.has(start.z):
		return out
	if not _outdoor.has(start.z):
		var g := AStarGrid2D.new()
		g.region = Rect2i(0, 0, _building.width, _building.height)
		g.cell_size = Vector2.ONE
		g.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		g.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
		g.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
		g.update()
		for y in _building.height:
			for x in _building.width:
				if not (_building.is_walkable(start.z, x, y) and _building.cell(start.z, x, y) in BuildingData.OUTDOOR) 						or _veh_count.has(Vector3i(x, y, start.z)):
					g.set_point_solid(Vector2i(x, y))
		_outdoor[start.z] = g
	var grid: AStarGrid2D = _outdoor[start.z]
	var a := Vector2i(start.x, start.y)
	var b := Vector2i(goal.x, goal.y)
	if not grid.is_in_boundsv(a) or not grid.is_in_boundsv(b):
		return find_path(start, goal)
	# 차 몸통 칸에서 나가거나 차 몸통 칸으로 가는 길은 그 끝 칸만 잠시 연다 (하차 직후·차에 붙는 일)
	var opened := _open_vehicle_ends(grid, start.z, [a, b])
	if grid.is_point_solid(a) or grid.is_point_solid(b):
		_close_vehicle_ends(grid, opened)
		return find_path(start, goal)
	for p in grid.get_id_path(a, b):
		out.append(Vector3i(p.x, p.y, start.z))
	_close_vehicle_ends(grid, opened)
	return out


func find_path(start: Vector3i, goal: Vector3i) -> Array[Vector3i]:
	var result: Array[Vector3i] = []
	var cur := start
	while cur.z != goal.z:
		var next_level := cur.z + signi(goal.z - cur.z)
		var best: Array[Vector3i] = []
		var best_cost := INF
		for stair in _building.stair_links(mini(cur.z, next_level)):
			var seg := _floor_path(cur.z, Vector2i(cur.x, cur.y), stair)
			if seg.is_empty():
				continue
			var cost := seg.size() + Vector2(stair).distance_to(Vector2(goal.x, goal.y))
			if cost < best_cost:
				best_cost = cost
				best = seg
		if best.is_empty():
			return []
		_append(result, best)
		cur = Vector3i(best[-1].x, best[-1].y, next_level)
		result.append(cur)
	var last := _floor_path(cur.z, Vector2i(cur.x, cur.y), Vector2i(goal.x, goal.y))
	if last.is_empty():
		return []
	_append(result, last)
	return result


## cell이 걸을 수 없는 곳이면 가장 가까운 걸을 수 있는 셀을 찾는다. 없으면 NO_CELL.
func nearest_walkable(level: int, cell: Vector2i, max_radius := 6) -> Vector2i:
	if passable(level, cell.x, cell.y):
		return cell
	for r in range(1, max_radius + 1):
		var best := NO_CELL
		var best_d := INF
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var c := cell + Vector2i(dx, dy)
				var d := Vector2(dx, dy).length_squared()
				if d < best_d and passable(level, c.x, c.y):
					best = c
					best_d = d
		if best != NO_CELL:
			return best
	return NO_CELL


## target 주변에서 서로 spacing 셀 이상 떨어진 도착 지점 count개를 찾는다.
## 벽을 넘지 않도록 걸을 수 있는 셀만 따라 너비 우선으로 탐색한다.
## occupied: 다른 조가 멈춰 서 있는 칸 {Vector2i: true} — 그 칸은 비워 두고 다음으로 가까운 칸을 쓴다 (2026-11-24: 다른 분대 대원이
## 같은 칸에 서서 한 사람이 다른 사람 그림에 가려 사라져 보였다). 비울 칸이 없으면(좁은 곳) 그래도 쓴다
func formation_slots(level: int, target: Vector2i, count: int, spacing := 2, occupied: Dictionary = {}) -> Array[Vector2i]:
	var slots: Array[Vector2i] = []
	if not passable(level, target.x, target.y):
		return slots
	var queue: Array[Vector2i] = [target]
	var visited := {target: true}
	var head := 0
	var fallback: Array[Vector2i] = []
	while head < queue.size() and slots.size() < count and head < FORMATION_SEARCH_LIMIT:
		var c := queue[head]
		head += 1
		if occupied.has(c):
			fallback.append(c)
			for d: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]:
				var n := c + d
				if not visited.has(n) and passable(level, n.x, n.y):
					visited[n] = true
					queue.append(n)
			continue
		var free := true
		for s in slots:
			if maxi(absi(s.x - c.x), absi(s.y - c.y)) < spacing:
				free = false
				break
		if free:
			slots.append(c)
		for d: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]:
			var n := c + d
			if not visited.has(n) and passable(level, n.x, n.y):
				visited[n] = true
				queue.append(n)
	# 비어 있는 칸이 모자라면 다른 조가 선 칸이라도 (좁은 복도·계단참)
	for c in fallback:
		if slots.size() >= count:
			break
		slots.append(c)
	return slots


func _floor_path(level: int, from: Vector2i, to: Vector2i) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	var grid: AStarGrid2D = _grids.get(level)
	if grid == null or not grid.is_in_boundsv(from) or not grid.is_in_boundsv(to):
		return out
	var opened := _open_vehicle_ends(grid, level, [from, to])
	if grid.is_point_solid(from) or grid.is_point_solid(to):
		_close_vehicle_ends(grid, opened)
		return out
	for p in grid.get_id_path(from, to):
		out.append(Vector3i(p.x, p.y, level))
	_close_vehicle_ends(grid, opened)
	return out


## 길의 출발·도착 칸이 차 몸통 칸이면 그 칸만 잠시 연다 (차에서 내린 자리·차 옆 일감이 몸통 안에 걸쳐도 길이 끊기지 않게) → 연 칸
## 끝 칸이 차 몸통 안이면 그 차의 몸통 칸을 모두 잠시 연다 — 끝 칸만 열면 몸통 깊숙한 자리(후면 셔터 안 방수구 등)에서
## 바깥으로 나갈 길이 없어 길찾기가 실패했다 (2026-12-10 — 송풍기 운전원 복귀 길이 건물을 가로질렀다)
func _open_vehicle_ends(grid: AStarGrid2D, level: int, ends: Array) -> Array[Vector2i]:
	var opened: Array[Vector2i] = []
	for c: Vector2i in ends:
		if not _veh_count.has(Vector3i(c.x, c.y, level)):
			continue
		for id: int in _veh:
			var e: Array = _veh[id]
			if int(e[0]) != level or not c in e[1]:
				continue
			for cell: Vector2i in e[1]:
				var key := Vector3i(cell.x, cell.y, level)
				if not _blocked.has(key) and grid.is_point_solid(cell) and not cell in opened:
					grid.set_point_solid(cell, false)
					opened.append(cell)
	return opened


func _close_vehicle_ends(grid: AStarGrid2D, opened: Array[Vector2i]) -> void:
	for c in opened:
		grid.set_point_solid(c, true)


static func _append(result: Array[Vector3i], seg: Array[Vector3i]) -> void:
	var start := 1 if not result.is_empty() and result[-1] == seg[0] else 0
	for i in range(start, seg.size()):
		result.append(seg[i])
