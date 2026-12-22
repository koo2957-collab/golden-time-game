class_name FloorLayer
extends Node2D
## 입체(아이소메트릭) 화면의 층 하나 (R17: IsoView가 층마다 하나씩 둔다). 시뮬레이션 상태를 읽어 매 프레임 그린다.
## 그리는 순서 (뒤 → 앞):
##   1) 바닥 타일, 방 이름, 선택한 조의 경로
##   2) 대각선(x + y) 순서로 벽·문·창·가구·화염·대원 (앞에 있는 것이 나중에 그려져 뒤를 가린다)
##   3) 연기층: 천장에서 계산된 깊이만큼 내려온 반투명 덩어리
## 뒤쪽 외벽(북·서)은 천장 높이로, 나머지 벽은 낮게 잘라 실내가 보이게 한다.

## 위층 노드의 depth 시작값 (IsoView.ABOVE_DEPTH와 같음)
## 연기 읽기 계산 (색·빠르기·뻗는 길이, 2026-11-24)
const SmokeLook := preload("res://scripts/ui/smoke_look.gd")
const ABOVE_DEPTH := 100
const CEILING_M := 2.4
const WINDOW_SILL_M := 0.9
## 화면 연출: 이 세기(최대 열방출 대비) 넘게 타는 칸은 불꽃 뒤에 불덩이 그림을 깐다
const WINDOW_TOP_M := 2.1
const DOOR_TOP_M := 2.0
## 사람 비율 (방화복·공기호흡기 착용): 어깨 높이, 머리 중심, 이름표 높이 (m)
const UNIT_BODY_M := 1.38
const UNIT_HIP_M := 0.85
const UNIT_HEAD_M := 1.6
const UNIT_LABEL_M := 2.35
## 장비 착용 대원 폭 약 0.5m
## 어깨 절반 폭(px, 약 0.45m), 발 절반 폭, 머리(안전모) 반지름
const UNIT_HALF_W := 17.0
const UNIT_FOOT_HALF_W := 11.0
const UNIT_HEAD_R := 9.0
const REFLECTIVE := Color(0.95, 0.95, 0.7)
## 바닥 위 타원(그림자·선택 고리 등)의 세로 비율 보정 (바닥 비율 / 2:1)
const GROUND_RATIO := IsoProjection.HALF_H / IsoProjection.HALF_W / 0.5
const LABEL_FONT_SIZE := 13
const FACE_FONT_SIZE := 18
const SOUTH_SHADE := 0.22
const EAST_SHADE := 0.4
const GLASS_COLOR := Color(0.42, 0.66, 0.88, 0.55)
const THERMAL_STRUCTURE := Color(0.05, 0.05, 0.08)
const THERMAL_FURNITURE := Color(0.14, 0.12, 0.2)
const SMOKE_MIN_ALPHA := 0.12
## 송풍기 연기 걷힘 (2026-12-08): 선두 가장자리를 흐리게 하는 폭, 판을 나눠 그리는 조각 크기 (칸)
const CLEAR_EDGE_CELLS := 3.0
const CLEAR_PIECE_CELLS := 2.0
const SMOKE_DENSITY_ALPHA := 0.5
## 가구 이름별 높이 (m). 없으면 DEFAULT_FURNITURE_M
const FURNITURE_HEIGHTS := {
	"소파": 0.8, "침대": 0.55, "탁자": 0.45, "식탁": 0.75, "책상": 0.75,
	"조리대": 0.9, "거실장": 1.0, "장롱": 1.9, "책장": 1.8, "변기": 0.45, "세면대": 0.85, "냉장고": 1.8,
}
const DEFAULT_FURNITURE_M := 0.8
const HYDRANT_M := 0.8
## 차량을 그리는 최대 높이. 약 50° 부감이라 실제 높이로 그려도 건물을 거의 가리지 않는다
const VEHICLE_CUT_M := 3.0
const VEHICLE_ALPHA := 0.9
const NOZZLE_M := 1.1
const IMPACT_M := 0.4
## 정보 안개: 모르는 곳 / 본 적 있지만 지금은 안 보이는 곳
const FOG_COLOR := Color(0.04, 0.05, 0.07)
## 본 적 있지만 지금 안 보이는 칸: 채도를 빼고 조금 어둡게 (2026-11-11)
const MEMORY_DESATURATE := 0.55
const MEMORY_DARKEN := 0.12
## 본 적 없는 칸 바닥: 색을 더 빼고 어둡게 (까맣게 칠하지 않는다)
const UNKNOWN_DESATURATE := 0.8
const UNKNOWN_DARKEN := 0.3
const FOG_UNKNOWN_ALPHA := 0.82
const FOG_SEEN_ALPHA := 0.4
## 도면도 없고 본 적도 없는 실내: 구조가 거의 보이지 않게 (기획안 9-1 "구조는 직접 밝힌다", R8)
const FOG_NO_PLAN_ALPHA := 0.95
const THERMAL_UNKNOWN := Color(0.03, 0.03, 0.05)
## 낮은 자세 대원의 키 비율
const CROUCH_SCALE := 0.62
## 할 일 없이 서 있는 분대의 '대기' 글자 (팀 줄 TeamStrip.IDLE_COLOR와 같은 색)
const IDLE_TAG := TeamStrip.IDLE_COLOR

## 외부 보기 (R16): 1층 바깥 + 건물 외관. 1층 외벽은 천장 높이까지 세우고, 위층은 층마다 쌓은 외관(창 상태)으로 그린다.
## 층이 많으면 위층 높이를 줄여(최소 SHELL_MIN_FLOOR_M) 전체가 SHELL_CAP_M 안에 들어오게 한다 — 교육용 표시.
const FLOOR_M := 2.8
## 창가에서 손 흔드는 요구조자: 이만큼(칸) 안의 바깥 창을 본다 · 그림 자리는 창 가운데에서 안쪽으로 이만큼(칸)
const WAVE_WINDOW_CELLS := 3.0
const WAVE_SILL_IN_CELLS := 0.6
const SHELL_CAP_M := 30.0
const SHELL_MIN_FLOOR_M := 1.0
const PARAPET_M := 0.4
const SHELL_WALL := Color(0.56, 0.59, 0.64)
const SHELL_ALPHA := 1.0
const SHELL_LINE := Color(0.2, 0.22, 0.26, 0.8)
const FIRE_GLASS := Color(1.0, 0.45, 0.12, 0.95)
const SMOKE_GLASS := Color(0.42, 0.42, 0.45, 0.95)
const DARK_GLASS := Color(0.16, 0.22, 0.3, 0.95)
## 외관 꾸밈 (R17): 창틀·층 띠·발코니 난간·옥상·창 상태 표시
const FLOOR_BAND := Color(0.72, 0.74, 0.77)
const RAILING := Color(0.8, 0.82, 0.85, 0.9)
const ROOF_TOP := Color(0.5, 0.53, 0.57)
const PENTHOUSE := Color(0.64, 0.67, 0.71)
const PERSON_BODY := Color("fbbf24")
const PERSON_MARK := Color("4ade80")

var sim: SimWorld
var selection: SelectionController
var proj: IsoProjection
var level := 1
var thermal := false
## 열화상에서 사람의 기준 열 (팔레트 위치 0~1, 화면 설정): 대원(방화복)·요구조자(맨살)
const THERMAL_PERSON_HEAT := 0.42
const THERMAL_VICTIM_HEAT := 0.6
var exterior := false
## R17 층 쌓기 (IsoView가 정한다): 지금 층에서 몇 층 아래인가(0 = 지금 층), 바로 위·아래에 함께 보이는 층(-1 = 없음)
var depth := 0
var upper_level := -1
var lower_level := -1
var stack: FloorStack
var skin: TileSkin
var _ramps: Dictionary = {}  # "아래:위" -> Array[Vector2i] (위층과 이어지는 계단 칸)
var _ramp_rects: Dictionary = {}  # "아래:위" -> Rect2i
var _slab_edges: Dictionary = {}  # level -> Array[Vector3i] (x, y, 방향 비트: 남 1, 동 2)
var _masks: Dictionary = {}  # 그릴 칸 표 (가려지는 칸 빼기, _draw_mask)
var _mask_now := PackedByteArray()  # 이번 그리기에 쓰는 표 (비어 있으면 모두 그린다)
var _drawn_tick := -1  # 아래층이 마지막으로 그린 틱
var _drawn_ms := 0
## 외관 묶어 그리기 (그리기 호출 수를 줄인다): 사각형은 삼각형 배열 하나, 선은 선 묶음 하나로
var _batching := false
## 건물 둘레 상자 조각 (SurroundDraw.chunks) — 화면 방향·외부 여부가 바뀔 때만 다시 만든다
var _sur_chunks: Array = []
var _sur_key := ""
var _bq_pts := PackedVector2Array()
## 외장재 사진 텍스처 묶음 (SurfaceArt, 2026-12-12): 외벽 면을 먼저(맨 밑에) 한 번에
var _tx_pts := PackedVector2Array()
var _tx_uvs := PackedVector2Array()
var _tx_cols := PackedColorArray()
var _tx_idx := PackedInt32Array()
## 1층 칸마다 그리는 바깥벽 텍스처를 대각선 하나씩 모았다가 한 번에 (칸마다 텍스처가 바뀌면 그리기가 끊겨 약 5ms 느렸다)
var _defer_tex := false
var _bq_cols := PackedColorArray()
var _bq_idx := PackedInt32Array()
var _bl_pts := PackedVector2Array()
var _bl_cols := PackedColorArray()
## 외관 고정 그림 저장 (2026-12-20 성능 — 15층 외부 화면에서 매 프레임 벽·띠·창틀을 새로 만드는 데 약 9ms):
## 벽·층 띠·외장 무늬·창틀·난간·층 이름은 화면 방향·확대·창 열림/깨짐이 바뀔 때만 다시 만들고,
## 매 프레임에는 유리 색(불빛 깜빡임·연기·시야)과 창 안 불꽃만 칠한다. 겹치는 순서는 예전 그대로 (벽 → 유리 → 난간 → 선)
var _shell_static := false  # 고정 그림을 만드는 중 — 창의 바뀌는 부분은 _shell_dyn 에 자리만 적는다
var _shell_dyn: Array = []  # 창마다 {o, face, a, b, g0, g1, glass(4점), dark(4점), shine(2점)}
var _shell_cache: Dictionary = {}  # 만든 고정 그림 배열 (tx·under·over·lines·texts)
var _shell_key: Array = []
var _shell_ver := 0  # _build_shell 이 외관 층 목록을 다시 만들 때마다 +1
## 다른 층 (F01, 2026-11-11 사용자 결정): 고른 층 외의 위·아래 층은 벽 선(외곽·방 벽)만 얇은 반투명으로,
## 불을 아는 방의 벽만 주황, 대원은 몸 테두리만 노랑, 발견한 요구조자는 빨강. 가구·바닥·불·연기는 그리지 않는다
var ghost := false:
	set(v):
		if v != ghost:
			ghost = v
			if _ghost_units:
				_ghost_units.visible = v or people_outline
			queue_redraw()
## 더 있는 층을 알리는 잘린 벽 (2026-11-12 사용자 결정): 이 층이 보이는 맨 위층이고 그 위로 층이 더 있으면 stub_above —
## 한 층 위에 뒷벽·왼쪽 벽을 반쯤 세워 위로 갈수록 투명하게. 보이는 맨 아래층이고 아래로 더 있으면 stub_below —
## 바닥 아래로 앞·오른쪽 바깥벽을 반쯤 내려 아래로 갈수록 투명하게. 잘린 변은 불규칙
var stub_above := false:
	set(v):
		if v != stub_above:
			stub_above = v
			queue_redraw()
var stub_below := false:
	set(v):
		if v != stub_below:
			stub_below = v
			queue_redraw()
## 아래층 (2026-11-12 사용자 결정): 구조는 온전히(흑백·어둡게) 그리고 그 층 사람은 점선 테두리로 — 켜면 사람 테두리 노드를 보인다
var people_outline := false:
	set(v):
		if v != people_outline:
			people_outline = v
			if _ghost_units:
				_ghost_units.visible = ghost or v
			queue_redraw()
## 다른 층 그리는 방식: 0 지금 층 / 1 바로 위·아래 / 2 먼 아래층(외관 덩어리) / 3 먼 위층(사람 테두리만). ghost는 0이 아닐 때 켜진다
## 짝 층 바탕(흑백): 불·연기·사람은 그리지 않는다 — 색 겹(ghost_mode 4)이 따로 그린다
var skip_live := false:
	set(v):
		if v != skip_live:
			skip_live = v
			queue_redraw()
var ghost_mode := 0:
	set(v):
		if v != ghost_mode:
			ghost_mode = v
			# 색 겹(4)·바깥 땅 겹(5)은 사람 테두리를 그리지 않는다
			ghost = v != 0 and v != 4 and v != 5
			queue_redraw()
var _ghost_outdoor_idx: Dictionary = {}  # level -> 바깥 땅 칸 삼각형 index
const GHOST_CREW := Color(1.0, 0.85, 0.2, 0.9)
## 알파 1 = 테두리 셰이더가 표시 방식과 상관없이 늘 테두리를 그린다 (shaders/ghost_outline.gdshader)
const GHOST_VICTIM := Color(1.0, 0.3, 0.3, 1.0)
var _ghost_units: Node2D
var _smoke_outline: Node2D
## 연기 속 대원 헬멧 띠 층과 그릴 것 [[그림 묶음, 동작, 방향, 프레임, 발 자리, 헬멧 색]]
var _smoke_helmets: Node2D
var _smoke_helmet_items: Array = []
## 가려진 대원 표시 방식 견본 (2026-11-24): 테두리 셰이더 재질 둘 · 머리 위 표식 층 · 표식 목록 {"ghost"·"smoke": [..]} · 지금 맞춘 방식
var _ghost_other_mat: ShaderMaterial
var _ghost_smoke_mat: ShaderMaterial
var _badge_layer: Node2D
## 무전하고 있는 조 (World 가 무전 장면에 맞춰 넣는다, 없으면 -1): 조원 몸에 노란 테두리 깜빡임 + 조장 머리 위 무전기 (2026-12-22 사용자 결정)
static var radio_crew := -1
var _badge_items: Dictionary = {}
## 고른 대원 외곽선 겹 · 차량에 가려진 대원 겹 (2026-11-26)
var _mark_select: Node2D
## 계단 덩어리 사각형 (_stair_block) 기억
var _stair_blocks: Dictionary = {}
var _mark_occluded: Node2D
var _ghost_style_applied := "outline"
## 이번 그림에서 사람을 덮을 만큼 연기가 짙고 낮게 깔린 방 (Compartment.index → true)
var _smoky := {}
## 방마다 화면에 그린 연기 진하기 (Compartment.index → 0~1, 연기 판을 그릴 때 적는다) — 연기 속 물줄기가 같은 만큼 묻힌다 (2026-12-22)
var _smoke_op := {}
## 그림 명령이 그릴 판 (2026-12-22 성능): 평소 self, 연기 판(_smoke_node)·위 판(_over_node)을 다시 그리는 동안만 그 판
var _ci: CanvasItem = self
## 지금 층 색 겹의 연기 (2026-12-22 사용자: 내부 화면이 뚝뚝 끊긴다 — 연기 그리기가 매 프레임 7~13ms):
## 연기는 천천히 흐르므로 따로 떼어 smoke_redraw_ms 마다만 다시 그린다 (시뮬레이션 틱이 든 프레임은 피한다).
## 위 판은 연기 위에 오는 것(불빛 등·물줄기·폭발)을 매 프레임 그린다. 둘 다 색 겹(ghost_mode 4)에서만 쓴다
var _smoke_node: Node2D
var _over_node: Node2D
var _smoke_ms := -1000000
var _smoke_key: Array = []
var _smoke_glow: Array = []
var _frame_tick := -1
## 연기 상자 화면 윤곽 (진하기가 smoke_outline_opacity 이상인 방) — 그 안에 든 사람은 테두리로
var _smoke_hulls: Array[PackedVector2Array] = []
## 지금 그리는 방에 걸린 송풍기 걷힘 구역 (VentSystem.clear_zones)
var _clear_now: Array = []
## 지금 그리는 벽 조각 표시: UV.x = 1000 + 벽 깊이(칸 x + y). 0이면 벽이 아님 (unit_hole 셰이더가 대상 앞 벽만 옅게)
var _wall_uv := Vector2.ZERO
## 지금 그리는 문의 진하기 (내부 화면에서 잘린 앞벽의 문 = view_params cut_door_alpha, 나머지 1)
var _door_fade := 1.0
## 문 그림 배치 (2026-11-30): (level * 2 + 외부 보기) -> {"geo": {Opening: 모양}, "cut": {Vector2i: Vector4(서, 동, 북, 남 물림 칸)}}
var _door_layouts: Dictionary = {}
## 외장재 그림 값 (FacadeSkin.for_building, 2026-11-30) — 외부 보기의 바깥벽·층 띠·옥상 색과 무늬
var _facade: Dictionary = {}
var _ghost_walls: Dictionary = {}  # level -> 벽 줄 목록 (_ghost_wall_runs)

## 층 고르기 (P4-5): 외부 보기에서 노랗게 테두리를 그릴 층 (-99 = 없음)
var hover_floor := -99:
	set(v):
		if v != hover_floor:
			hover_floor = v
			queue_redraw()
## 층 띠 위 안내 문구 (비면 "N층 — 클릭: 내부 보기")
var hover_text := ""
## 외관 층 [{kind: "floor"|"gap", level, h0, h1, text}] (아래 → 위)
var _shell: Array[Dictionary] = []
var _shell_top := CEILING_M
var _shell_fp := Rect2i()
## 층 -> 보는 쪽(남·동) 바깥 창 [{o: Opening, face: "S"|"E", a, b}]
var _ext_windows: Dictionary = {}
## 이번 프레임에 불이 보인(또는 마지막으로 본) 방 index
var _fire_rooms: Dictionary = {}
## 그 가운데 불을 똑똑히 보는(또는 똑똑히 본 적 있는) 방 — 방 가득한 화염 그림은 이 방만 (유리 너머는 창 불빛만, 2026-12-07)
var _fire_rooms_clear: Dictionary = {}
## 이번에 그릴 랜턴 빛 [점들, 색들] — 대원을 그릴 때 모아 덧칠 층(LanternLayer)에 넘긴다 (연기 위, 빛처럼 밝게)
var _lanterns: Array = []
var _lantern_layer: LanternLayer
## 대원 id -> [빛 방향(rad), 빛 길이(m), 마지막 시각(ms)] — 헤드랜턴이 8방향 그림을 따라 45°씩 튀지 않고 천천히 돌도록 (2026-12-09 사용자: 아무 데서나 반짝거린다)
var _lantern_aim: Dictionary = {}
## 방금 그린 대원 그림 [묶음, 동작, 방향, 장] — 헤드랜턴이 그 그림의 헬멧 자리와 보는 방향을 읽는다 (없으면 [] → 도형 대원)
var _pose_drawn: Array = []

var _furniture_h: Dictionary = {}  # level -> PackedFloat32Array
var _opening_of: Dictionary = {}  # Vector3i -> Opening
var _footprint: Dictionary = {}  # level -> Rect2i
var _lit: Array[Opening] = []  # 불빛이 보이는 창 (그릴 때마다 갱신)
## 구운 그림(P15)의 마지막 방향 {대원 id: 0~7, 지휘관 -1} — 멈춰 있으면 마지막으로 움직인 쪽을 본다.
## 입체 화면(IsoView)의 겹들은 한 사전을 같이 쓴다 (share_facing) — 겹마다 따로 기억하면 외부 화면 겹과 내부 화면 겹이
## 같은 대원을 다른 방향으로 그린다 (2026-11-25 사용자: 내부 화면을 눌렀다 외부로 나오면 대원 방향·자리가 달라져 있다)
var _facing: Dictionary = {}
## 가구 그림 (P15): 층 -> {칸 index: 가구 번호} (그림으로 그리는 칸은 블록을 그리지 않는다), 층 -> {앞쪽 칸 index: 그릴 정보}
var _furn_cells: Dictionary = {}
var _furn_draw: Dictionary = {}
## 불빛 번짐 (P15-FX, 실시간 셰이더). 지금 층만
var _glow: FireGlowLayer
var _glow_spots: Array = []
## 지금 층의 불(채) 목록과 칸 번호 → 불들 (_fire_layout)
var _fire_bodies: Array[Dictionary] = []
var _fire_at: Dictionary = {}
var _fire_key: Array = []
## 도시 배경 (지도 땅에 걸치는 가로수를 이 겹이 그린다 — IsoView.set_city, 2026-12-13)
var city: CityMassView
var _edge_src: Array = []
var _edge_turn := -1
var _edge_chunks: Array = []
var _first_level := 0  # 지상층 (levels()는 부를 때마다 배열을 복사하므로 한 번만 읽는다)

## 바닥 캐시. 칸 모양은 층별로 고정이고, 색(바닥·그을음·열화상·정보 안개)은 시뮬레이션 틱이 바뀔 때만 달라진다.
## 그래서 모양은 setup에서 한 번 만들고, 색은 틱·층·열화상·안개 켜짐이 바뀔 때만 다시 계산해 한 번에 그린다.
var _ground_cells: Dictionary = {}  # level -> PackedInt32Array (VOID가 아닌 칸의 y * width + x)
var _ground_types: Dictionary = {}  # level -> PackedByteArray (_ground_cells 순서의 칸 종류)
var _ground_points: Dictionary = {}  # level -> PackedVector2Array (칸마다 꼭짓점 4개)
var _ground_indices: Dictionary = {}  # level -> PackedInt32Array (칸마다 삼각형 2개)
## 바깥 땅 무늬 (2026-12-12, GroundTexture): level -> {종류("road"·"ground"·"sidewalk"·"plain") -> 그 종류 칸의 삼각형}, level -> 꼭짓점 UV
var _ground_groups: Dictionary = {}
var _ground_uvs: Dictionary = {}
const _GROUND_KIND := {BuildingData.Cell.ROAD: "road", BuildingData.Cell.GROUND: "ground", BuildingData.Cell.SIDEWALK: "sidewalk"}
var _stair_cells: Dictionary = {}  # level -> PackedInt32Array
var _stair_points: Dictionary = {}  # level -> PackedVector2Array (계단 칸마다 선 4개 = 점 8개)
var _ground_colors := PackedColorArray()
var _stair_colors := PackedColorArray()
var _ground_key: Array = []

## 대각선(x + y) 순서로 그릴 물체가 있는 칸. 그 밖의 칸은 그릴 것이 없으므로 건너뛴다.
## 고정 물체(벽·창·문·가구·소화전·송수구·방수구·가스 밸브)는 setup에서, 화염 칸은 틱마다 다시 모은다.
var _static_objects: Dictionary = {}  # level -> {d: PackedInt32Array (x 오름차순)}
var _objects: Dictionary = {}  # 지금 층의 {d: PackedInt32Array}: 고정 물체 + 화염 칸
var _objects_key: Array = []

## 미리 그려 넣는 그림자·음영 (입체감 1단계, 2026-11-22 — ShadowDraw, data/ui/shadow_style.json).
## 움직이지 않는 것(건물 땅 그림자·벽 아래 띠)은 한 번 만들어 두고 삼각형 묶음 하나로 그린다: "층:외부 보기" -> {points, colors, indices}
var _shade_static: Dictionary = {}
## 가구 그림자: 층 -> [{x, y 보이는지 판정할 칸, pts 화면 좌표 사각형들}]. 확인한 방의 타지 않은 가구만 틱마다 모아 한 번에 그린다
var _furn_shadow: Dictionary = {}
var _furn_shadow_key: Array = []
var _furn_shadow_pts := PackedVector2Array()
var _furn_shadow_cols := PackedColorArray()
var _furn_shadow_idx := PackedInt32Array()
## 밤 정도 (0 낮 … 1 밤, 시나리오 시각) — 해 그림자를 옅게
var _night := 0.0


## 방향 기억을 다른 겹과 같이 쓴다 (IsoView.setup — 사전은 참조로 넘어온다)
func share_facing(store: Dictionary) -> void:
	_facing = store


## 방수의 부드러운 보기 (2026-11-26 사용자: 방수 중 방향을 바꾸면 대원들이 순간이동하듯 자리가 바뀌고 물줄기가 이상하다).
## 같은 _facing 사전에 겹치지 않는 음수 키로 적는다 (모든 겹이 같이 쓴다): 방수 방향 SPRAY_K_KEY − 조 id,
## 미끄러지는 자리 SPRAY_GLIDE_KEY − 대원 id ([자리, 밀리초])
const SPRAY_K_KEY := -100000
const SPRAY_GLIDE_KEY := -200000
## 호스 끼고 걷기 방향 (대원마다): CARRY_K_KEY − 대원 id
const CARRY_K_KEY := -300000
## 자연스러운 움직임 (2026-11-27 사용자: 방수·이동할 때 대원들이 왔다갔다 하는 게 어색하다 — tests/_probe_motion.gd 로 잰 세 원인 가운데 화면 쪽 둘):
##   자리 옮겨 서기 SETTLE_KEY − 대원 id ([그린 자리, 밀리초, 지난 목표 자리, 층]) — 대형이 바뀌어 설 자리가 뛰면 순간이동하지 않고 걸어서 간다
##   걷는 방향 WALK_K_KEY − 대원 id (여유각), 옮겨 서는 방향 SETTLE_DIR_KEY − 대원 id
##   동작 유지 ANIM_HOLD_KEY − 대원 id ([보이는 동작, 바꾸려는 동작, 그때 밀리초]) — 한순간 바뀌었다 돌아오는 깜빡임을 걸러낸다
const SETTLE_KEY := -400000
const WALK_K_KEY := -500000
const SETTLE_DIR_KEY := -600000
const ANIM_HOLD_KEY := -700000
## 들것 이송 (2026-12-20 사용자: 들것을 옮길 때 앞 대원이 이상하게 움직인다): 조장이 지나온 길 COT_PATH_KEY − 조장 id ([층, [점]]),
##   들것 방향(여유각) COT_K_KEY − 조장 id, 그리는 들것 각도 COT_TURN_KEY − 조장 id ([라디안, 밀리초])
const COT_PATH_KEY := -800000
const COT_K_KEY := -900000
const COT_TURN_KEY := -1000000
## 방수 방향이 바뀐 뒤 뒤 사람 다시 서기 (2026-12-20 사용자): SPRAY_REGROUP_KEY − 조 id ([자리 잡은 방향, 지금 방향, 지금 방향이 된 밀리초, 마지막 밀리초])
const SPRAY_REGROUP_KEY := -1100000
## 화면 시간 (밀리초). 테스트는 ui_ms_override 로 시간을 정한다 (0 이상이면 그 값)
var ui_ms_override := -1


func _ui_ms() -> int:
	return ui_ms_override if ui_ms_override >= 0 else Time.get_ticks_msec()


## 화면 시간으로 움직이는 보정(옮겨 서기·동작 유지)을 쓰는가. 창이 없는 테스트(headless)에서는 화면 시간이 흐르지 않아 끈다 — 테스트가 직접 켠다
var smooth := DisplayServer.get_name() != "headless"


## 방수 방향 (8방향): 겨눈 곳이 지금 방향의 칸(±22.5°)을 spray_turn_hysteresis_deg 넘게 벗어나야 바꾼다 — 경계에서 깜빡이지 않게
func _spray_k(crew_id: int, from: Vector2, aim: Vector2) -> int:
	# 시뮬레이션이 정한 관창 방향이 있으면 그대로 (2026-12-08 — 물줄기와 그림이 같은 방향)
	var hose := sim.water.held_hose(crew_id)
	if hose != null and not is_nan(hose.facing):
		return _hyst_k(SPRAY_K_KEY - crew_id, Vector2.from_angle(hose.facing), -1)
	return _hyst_k(SPRAY_K_KEY - crew_id, aim - from, -1)


## 여유각을 둔 8방향: v 가 지금 방향(key 에 기억)의 칸을 spray_turn_hysteresis_deg 넘게 벗어나야 바꾼다.
## v 가 거의 0이면 기억한 방향(없으면 fallback, 그것도 없으면 0)
func _hyst_k(key: int, v: Vector2, fallback: int) -> int:
	if v.length_squared() < 0.0001:
		if _facing.has(key):
			return int(_facing[key])
		return maxi(0, fallback)
	var raw := SpriteArt.dir8(v)
	if not _facing.has(key):
		_facing[key] = raw
		return raw
	var prev := int(_facing[key])
	if raw == prev:
		return prev
	var diff := absf(wrapf(v.angle() - prev * PI / 4.0, -PI, PI))
	if diff <= PI / 8.0 + deg_to_rad(float(HoseDraw.style().get("spray_turn_hysteresis_deg", 10.0))):
		return prev
	_facing[key] = raw
	return raw


## 방수 배치의 자리를 화면 시간으로 미끄러지게: 방향이 바뀌어 자리가 바뀌면 spray_regroup_mps 빠르기로 새 자리로 옮겨 간다.
## 잠깐(0.5초) 넘게 그리지 않았거나 멀리(spray_regroup_snap_m) 떨어졌으면 바로 그 자리
func _glide_spots(out: Dictionary) -> void:
	var now := _ui_ms()
	var cell_m := sim.units.cell_size_m
	var speed := float(HoseDraw.style().get("spray_regroup_mps", 1.2)) / cell_m
	var snap := float(HoseDraw.style().get("spray_regroup_snap_m", 3.0)) / cell_m
	var spots: Dictionary = out.get("spots", {})
	# 호스를 정리하며 오가는 사람(_spray_tidy)은 제 움직임이 있다 — 빼고
	var walkers: Dictionary = out.get("walk", {})
	for id: int in spots.keys():
		if walkers.has(id):
			continue
		var target: Vector2 = spots[id]
		var key := SPRAY_GLIDE_KEY - id
		var g: Variant = _facing.get(key)
		if not g is Array or now - int(g[1]) > 500 or (g[0] as Vector2).distance_to(target) > snap:
			_facing[key] = [target, now]
			continue
		var cur: Vector2 = (g[0] as Vector2).move_toward(target, speed * (now - int(g[1])) / 1000.0)
		_facing[key] = [cur, now]
		spots[id] = cur


func setup(p_sim: SimWorld, p_selection: SelectionController, p_proj: IsoProjection, p_stack: FloorStack = null) -> void:
	sim = p_sim
	selection = p_selection
	proj = p_proj
	var b := sim.building
	stack = p_stack if p_stack != null else FloorStack.new(b)
	skin = TileSkin.load_default()
	for lv in b.levels():
		var heights := PackedFloat32Array()
		heights.resize(b.width * b.height)
		for item in b.furniture(lv):
			var r: Rect2i = item.rect
			var h: float = FURNITURE_HEIGHTS.get(item.name, DEFAULT_FURNITURE_M)
			for y in range(r.position.y, r.end.y):
				for x in range(r.position.x, r.end.x):
					heights[y * b.width + x] = h
		_furniture_h[lv] = heights
		_footprint[lv] = b.footprint(lv)
		_build_furniture_sprites(lv)
	for o in sim.fire.openings:
		for c in o.cells:
			_opening_of[Vector3i(c.x, c.y, o.level)] = o
	_door_layouts.clear()
	_facade = FacadeSkin.for_building(sim.building)
	_first_level = b.levels()[0]
	for lv in b.levels():
		_build_ground_geometry(lv)
		_build_static_objects(lv)
	_ground_key = []
	_objects_key = []
	_fire_key = []
	_build_shell()
	_night = stack.params.night_factor(ViewParams.clock_hour(str(sim.scenario.get("clock", ""))))
	# 다른 층 사람 테두리: 테두리 셰이더를 입힌 자식에 따로 그린다 (벽 선은 이 층에 그대로)
	_ghost_units = Node2D.new()
	var outline_shader: Shader = load("res://shaders/ghost_outline.gdshader")
	# 다른 층 사람: 얇은 테두리만, 안쪽은 투명 (2026-11-12 사용자 결정)
	var other := ShaderMaterial.new()
	other.shader = outline_shader
	other.set_shader_parameter("fill", stack.params.ghost_other_fill)
	other.set_shader_parameter("thickness", stack.params.ghost_outline_px)
	# 다른 층 사람은 점선 테두리 (같은 층에서 가려진 사람은 실선) (2026-11-12 사용자 결정)
	other.set_shader_parameter("dash_px", stack.params.ghost_dash_px)
	_ghost_units.material = other
	# 같은 층에서 연기에 가려진 사람: 원래 색 + 얇은 테두리
	var mat := ShaderMaterial.new()
	mat.shader = outline_shader
	mat.set_shader_parameter("fill", stack.params.ghost_body_alpha)
	mat.set_shader_parameter("thickness", stack.params.ghost_outline_px)
	_ghost_units.visible = ghost or people_outline
	# 벽 너머 테두리처럼: 지금 층 그림 위에 그린다 (아래층 사람이 지금 층 바닥에 가려지지 않게)
	_ghost_units.z_as_relative = false
	_ghost_units.z_index = 100
	_ghost_units.draw.connect(_draw_ghost_units)
	add_child(_ghost_units)
	# 연기에 묻힌 사람 테두리 (2026-11-12 사용자 결정): 이 층 연기 바로 위에 (자식은 부모 그림 위에 그려진다)
	_smoke_outline = Node2D.new()
	_smoke_outline.material = mat
	_smoke_outline.draw.connect(_draw_smoke_outlines)
	add_child(_smoke_outline)
	# 연기 속 대원의 분대 헬멧 색 (2026-12-13 사용자: 농연 속에서 헬멧 색이 바뀌어 분대가 헷갈린다): 셰이더 없이 그 위에
	_smoke_helmets = Node2D.new()
	_smoke_helmets.draw.connect(_draw_smoke_helmets)
	_smoke_outline.add_child(_smoke_helmets)
	# 가려진 대원의 머리 위 표식 (ghost_style badge·mix — 2026-11-24 견본): 셰이더 없이 맨 위에
	_ghost_other_mat = other
	_ghost_smoke_mat = mat
	_badge_layer = Node2D.new()
	_badge_layer.z_as_relative = false
	_badge_layer.z_index = 101
	_badge_layer.draw.connect(_draw_badges)
	add_child(_badge_layer)
	# 고른 대원의 몸 외곽선 (2026-11-26 사용자 결정 ①): 맨 위에 노란 외곽선만 — 연기·차 뒤에서도 보인다
	var sel_mat := ShaderMaterial.new()
	sel_mat.shader = outline_shader
	sel_mat.set_shader_parameter("fill", 0.0)
	sel_mat.set_shader_parameter("thickness", stack.params.select_outline_px)
	_mark_select = Node2D.new()
	_mark_select.material = sel_mat
	_mark_select.z_as_relative = false
	_mark_select.z_index = 99
	_mark_select.draw.connect(_draw_select_marks)
	add_child(_mark_select)
	# 차량 그림에 가려진 대원 (2026-11-26 사용자 결정 ⑤): 출동대 색 외곽선 + 옅은 몸
	var occ_mat := ShaderMaterial.new()
	occ_mat.shader = outline_shader
	occ_mat.set_shader_parameter("fill", stack.params.occluded_fill)
	occ_mat.set_shader_parameter("thickness", stack.params.occluded_outline_px)
	occ_mat.set_shader_parameter("flat_tint", 0.6)
	_mark_occluded = Node2D.new()
	_mark_occluded.material = occ_mat
	_mark_occluded.z_as_relative = false
	_mark_occluded.z_index = 98
	_mark_occluded.draw.connect(_draw_occluded_marks)
	add_child(_mark_occluded)


# --- 외부 보기: 건물 외관 (R16) ---

func _build_shell() -> void:
	var b := sim.building
	# 외관 범위: 화재 건물 범위(한 칸 여유) 안에서 실제 벽·바닥이 있는 칸을 꼭 맞게 감싼다
	var rough: Rect2i = _footprint[_first_level].grow(1)
	var tight := Rect2i()
	var found := false
	for y in range(rough.position.y, rough.end.y):
		for x in range(rough.position.x, rough.end.x):
			if not b.cell(_first_level, x, y) in BuildingData.OUTDOOR:
				tight = Rect2i(x, y, 1, 1) if not found else tight.merge(Rect2i(x, y, 1, 1))
				found = true
	_shell_fp = tight if found else _footprint[_first_level]
	var above: Array[int] = []
	for lv in b.levels():
		if lv != _first_level and b.floor_number(lv) >= 1:
			above.append(lv)
	above.sort_custom(func(a: int, c: int) -> bool: return b.floor_number(a) < b.floor_number(c))
	var units := above.size()
	var prev: int = b.floor_number(_first_level)
	for lv in above:
		if b.floor_number(lv) - prev > 1:
			units += 2
		prev = b.floor_number(lv)
	var fh := clampf((SHELL_CAP_M - CEILING_M) / maxf(1.0, units), SHELL_MIN_FLOOR_M, FLOOR_M)
	var h := CEILING_M
	prev = b.floor_number(_first_level)
	_shell.clear()
	for lv in above:
		var n: int = b.floor_number(lv)
		if n - prev > 1:
			_shell.append({"kind": "gap", "level": -1, "h0": h, "h1": h + fh * 2.0, "text": "%d~%d층" % [prev + 1, n - 1]})
			h += fh * 2.0
		_shell.append({"kind": "floor", "level": lv, "h0": h, "h1": h + fh, "text": "%d층" % n})
		h += fh
		prev = n
	_shell_top = h + PARAPET_M
	_shell_ver += 1
	# 바깥 창을 네 면 모두 모은다 (창 칸 옆 바깥 칸의 방향으로 판단 — 건물 범위 값이 벽과 한 칸 어긋나도 된다).
	# 그릴 때 보는 쪽 두 면만 그린다 (외부 화면 돌리기, 2026-12-11)
	for o in sim.fire.openings:
		if o.kind != Opening.Kind.WINDOW or o.room_b != Opening.OUTSIDE:
			continue
		var out := Vector2i.ZERO
		for c in o.cells:
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if b.cell(o.level, c.x + d.x, c.y + d.y) in BuildingData.OUTDOOR:
					out += d
		if out == Vector2i.ZERO:
			continue
		var face := ("S" if out.y > 0 else "N") if absi(out.y) >= absi(out.x) else ("E" if out.x > 0 else "W")
		var ns := face in ["S", "N"]
		var lo := 1 << 30
		var hi := -(1 << 30)
		for c in o.cells:
			var k := c.x if ns else c.y
			lo = mini(lo, k)
			hi = maxi(hi, k + 1)
		if not _ext_windows.has(o.level):
			_ext_windows[o.level] = []
		_ext_windows[o.level].append({"o": o, "face": face, "a": lo, "b": hi})


## 지금 외부 보기인가 (외관은 바깥이 있는 맨 아래 층에서만)
func _outside() -> bool:
	return exterior and level == _first_level


## 외부 보기에서 카메라가 올라가야 하는 높이 (m)
func shell_top_m() -> float:
	return _shell_top


## 외관 바닥 범위 (칸)
func shell_rect() -> Rect2i:
	return _shell_fp


## 외관 층의 그리기 높이 [h0, h1]. 외관에 없는 층(1층·지하)은 빈 배열
func shell_band(lv: int) -> Array:
	for it in _shell:
		if it.kind == "floor" and int(it.level) == lv:
			return [it.h0, it.h1]
	return []


func _update_fire_rooms() -> void:
	_fire_rooms.clear()
	_fire_rooms_clear.clear()
	var grid := sim.fire.grid
	var p := sim.perception
	for i in grid.burning:
		var c3 := grid.cell_of(i)
		var now := not p.enabled or p.is_visible(c3.z, c3.x, c3.y)
		if not now and p.seen_burning[i] != 1:
			continue
		var comp := sim.fire.compartment_at(c3.z, c3.x, c3.y)
		if comp:
			_fire_rooms[comp.index] = true
			if not p.enabled or (p.clear_now[i] == 1 if now else p.seen_clear[i] == 1):
				_fire_rooms_clear[comp.index] = true


## 밖에서 본 창 색: 확인한 불 > 확인한 짙은 연기 > 실내등 > 깨진 창 > 유리 (모르는 창은 어둡게)
func _facade_glass(o: Opening) -> Color:
	if thermal:
		return THERMAL_STRUCTURE
	var p := sim.perception
	var cell := o.cells[0]
	var now := not p.enabled or p.is_visible(o.level, cell.x, cell.y)
	var seen := now or p.is_seen(o.level, cell.x, cell.y)
	if _fire_rooms.has(o.room_a):
		var flick := 0.85 + 0.15 * sin(Time.get_ticks_msec() / 90.0 + o.index)
		return Color(FIRE_GLASS.r, FIRE_GLASS.g * flick, FIRE_GLASS.b, FIRE_GLASS.a)
	var comp := sim.fire.comps[o.room_a]
	if seen and comp.layer_depth > 0.6:
		return SMOKE_GLASS
	if o in _lit:
		return PlanStyle.LIT_WINDOW
	if o.broken:
		return Color(0.05, 0.05, 0.06, 0.95)
	return GLASS_COLOR if seen else DARK_GLASS


## 외관 면의 바깥 방향 (S = 남 y = fp.end.y, E = 동 x = fp.end.x, N = 북 y = fp.position.y, W = 서 x = fp.position.x)
const FACE_NORMAL := {"S": Vector2(0, 1), "E": Vector2(1, 0), "N": Vector2(0, -1), "W": Vector2(-1, 0)}


## 지금 화면 방향에서 보는 쪽 두 면 (외부 화면 돌리기, 2026-12-11 — 기본 방향은 남·동)
func _front_faces() -> Array[String]:
	var out: Array[String] = []
	for f: String in ["S", "E", "N", "W"]:
		if proj.front(FACE_NORMAL[f]):
			out.append(f)
	return out


## 면 음영: 화면 왼쪽 아래를 보는 면은 SOUTH_SHADE, 오른쪽 아래를 보는 면은 EAST_SHADE
func _face_shade(face: String) -> float:
	return SOUTH_SHADE if proj.view_vec(FACE_NORMAL[face]).y > 0.5 else EAST_SHADE


## 면을 따라가는 칸 범위 [처음, 끝]
func _face_span(face: String) -> Vector2:
	var fp := _shell_fp
	return Vector2(fp.position.x, fp.end.x) if face in ["S", "N"] else Vector2(fp.position.y, fp.end.y)


## 칸 좌표 p 의 면 따라가는 값
static func _face_along(face: String, p: Vector2) -> float:
	return p.x if face in ["S", "N"] else p.y


## 외관 바닥 모서리 중 보는 사람에게 가장 가까운 것 (층 이름을 붙이는 모서리)
func _near_corner() -> Vector2:
	var fp := _shell_fp
	var best := Vector2(fp.end)
	for c: Vector2 in [Vector2(fp.position), Vector2(fp.end.x, fp.position.y), Vector2(fp.position.x, fp.end.y), Vector2(fp.end)]:
		if proj.depth(c) > proj.depth(best) + 0.001:
			best = c
	return best


## 외관 면 위의 사각형 (a~b는 그 면을 따라가는 칸 범위)
func _face_quad(face: String, a: float, b: float, h0: float, h1: float, color: Color) -> void:
	_quad(_face_point(face, a, h0), _face_point(face, b, h0), _face_point(face, b, h1), _face_point(face, a, h1), color)


func _draw_shell() -> void:
	# 외벽 색 = 외장재 색 (2026-11-30 사용자 결정 — 붉은 벽돌·콘크리트·드라이비트·패널·커튼월)
	var wall: Color = THERMAL_STRUCTURE if thermal else (_facade.get("wall", SHELL_WALL) as Color)
	var band: Color = _facade.get("band", FLOOR_BAND)
	var faces := _front_faces()
	var corner := _near_corner()
	var font := PlanStyle.font()
	# 이웃 건물(구조물 2번째부터): 1층 높이 지붕만 덮는다 (층수 정보가 없으므로)
	var structures := sim.building.structures
	var neighbor := THERMAL_STRUCTURE if thermal else SHELL_WALL
	for i in range(1, structures.size()):
		var nr := _tile_rect(structures[i].rect, CEILING_M)
		var roof_tex := _tex_name("roof")
		if roof_tex != "" and SurfaceArt.add_floor(_tx_pts, _tx_uvs, _tx_cols, _tx_idx, roof_tex, proj, Rect2(structures[i].rect), sim.building.cell_size_m, CEILING_M, Color.WHITE.darkened(0.1)):
			_flush_tex()
		else:
			_quad(nr[0], nr[1], nr[2], nr[3], Color(neighbor.darkened(0.15), 1.0))
		_ci.draw_polyline(PackedVector2Array([nr[0], nr[1], nr[2], nr[3], nr[0]]), SHELL_LINE, 1.0)
	_prof_mark("외관:이웃 지붕")
	# 외벽 면·층 띠·창틀은 저장해 둔 그림을 다시 보내고(바뀌었을 때만 다시 만든다), 유리 색·창 안 불꽃만 매 프레임 (2026-12-20 성능)
	var key := _shell_cache_key(faces)
	if key != _shell_key:
		_shell_key = key
		_build_shell_cache(faces, wall, band, corner)
	_prof_mark("외관:벽·띠·창 만들기")
	_draw_shell_cached()
	_prof_mark("외관:묶음 보내기")
	for t: Array in _shell_cache.get("texts", []):
		_ci.draw_string(font, t[0], t[1], HORIZONTAL_ALIGNMENT_LEFT, -1, t[2], t[3])
	_draw_shop_signs()
	_prof_mark("외관:글자·간판")
	_draw_shell_overlays(faces, wall)


## 외관 저장 그림을 다시 만들어야 하는 조건: 외관 층 목록·화면 방향·열화상·확대(외장 무늬 굵기)·창 열림/깨짐·외장재·사진 텍스처
func _shell_cache_key(faces: Array[String]) -> Array:
	var st := 0
	for lv: int in _ext_windows:
		for w: Dictionary in _ext_windows[lv]:
			var o: Opening = w.o
			st = (st * 31 + (1 if o.is_open else 0) + (2 if o.broken else 0)) % 1000000007
	return [_shell_ver, proj.turn, thermal, faces, snappedf(_view_scale(), 0.01), st, _facade.hash(), _tex_name("wall"),
		DisplaySettings.low_spec, SurfaceArt.texture() != null]


## 외관 고정 그림(벽·층 띠·외장 무늬·창틀·난간·층 이름)을 만들어 _shell_cache 에 둔다. 창의 바뀌는 부분은 _shell_dyn 에 자리만
func _build_shell_cache(faces: Array[String], wall: Color, band: Color, corner: Vector2) -> void:
	_shell_cache = {}
	_shell_dyn.clear()
	_shell_static = true
	_batching = true
	var texts: Array = []
	# 1층 위 바닥판 (1층 외벽 위로 위층이 없을 때는 지붕)
	if _shell.is_empty():
		for f in faces:
			_face_wall(f, CEILING_M, _shell_top, wall)
	for it in _shell:
		var h0: float = it.h0
		var h1: float = it.h1
		for f in faces:
			_face_wall(f, h0, h1, wall)
		var fh := h1 - h0
		if it.kind == "gap":
			# 줄여 그린 층: 흐린 창 띠와 끊김 표시
			for k in 2:
				var wh0 := h0 + fh * (0.18 + k * 0.5)
				for f in faces:
					var sp := _face_span(f)
					_face_quad(f, sp.x + 1, sp.y - 1, wh0, wh0 + fh * 0.18, Color(DARK_GLASS, 0.5))
			var mid := proj.to_screen(corner, (h0 + h1) * 0.5)
			texts.append([mid + Vector2(6, 5), it.text, 13, Color("cbd5e1")])
		else:
			var lv := int(it.level)
			for f in faces:
				var sp := _face_span(f)
				# 층 띠 (바닥판 높이의 밝은 띠)
				_face_quad(f, sp.x, sp.y, h0, h0 + fh * 0.12, Color(band.darkened(_face_shade(f)), SHELL_ALPHA))
				# 외장 무늬 (층 띠 위 ~ 다음 층, 창 밑에 깔린다)
				_facade_marks(func(u: float, hh: float) -> Vector2: return _face_point(f, u, hh), sp.x, sp.y, h0 + fh * 0.12, h1, _face_shade(f))
			for w: Dictionary in _ext_windows.get(lv, []):
				if w.face in faces:
					_draw_facade_window(w, h0, fh)
			if fh * IsoProjection.PX_PER_M >= 13.0:
				var at := proj.to_screen(corner, (h0 + h1) * 0.5)
				texts.append([at + Vector2(6, 5), it.text, 12, Color("e2e8f0")])
		# 층 경계선
		for f in faces:
			var sp := _face_span(f)
			_line(_face_point(f, sp.x, h0), _face_point(f, sp.y, h0), SHELL_LINE)
	if not _shell.is_empty():
		var top0: float = _shell[-1].h1
		for f in faces:
			_face_wall(f, top0, _shell_top, wall)
	# 만든 배열을 그대로 저장한다 (그리지 않는다 — _draw_shell_cached 가 매 프레임 보낸다)
	_batching = false
	_shell_static = false
	_shell_cache.tx = [_tx_pts.duplicate(), _tx_uvs.duplicate(), _tx_cols.duplicate(), _tx_idx.duplicate()]
	_shell_cache.under = [_bq_pts.duplicate(), _bq_cols.duplicate(), _bq_idx.duplicate()]
	_shell_cache.lines = [_bl_pts.duplicate(), _bl_cols.duplicate()]
	_shell_cache.texts = texts
	for arr: Variant in [_tx_pts, _tx_uvs, _tx_cols, _tx_idx, _bq_pts, _bq_cols, _bq_idx, _bl_pts, _bl_cols]:
		arr.clear()


## 저장한 외관 그림 + 매 프레임 바뀌는 유리 색을 예전과 같은 순서로: 창 안 불꽃 → 외벽 사진 → 벽·띠·무늬 → 유리 → 난간 → 선
func _draw_shell_cached() -> void:
	var ci := _ci.get_canvas_item()
	for d: Dictionary in _shell_dyn:
		_draw_window_inner_fire(d.o, d.face, d.a, d.b, d.g0, d.g1)
	var tx: Array = _shell_cache.get("tx", [])
	if not tx.is_empty() and not (tx[0] as PackedVector2Array).is_empty():
		RenderingServer.canvas_item_add_triangle_array(ci, tx[3], tx[0], tx[2], tx[1], PackedInt32Array(), PackedFloat32Array(), SurfaceArt.texture().get_rid())
	var under: Array = _shell_cache.get("under", [])
	if not under.is_empty() and not (under[0] as PackedVector2Array).is_empty():
		RenderingServer.canvas_item_add_triangle_array(ci, under[2], under[0], under[1])
	# 유리 (상태 색) · 열린 창의 빈 반쪽
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var shine := PackedVector2Array()
	var shine_cols := PackedColorArray()
	for d: Dictionary in _shell_dyn:
		var o: Opening = d.o
		var gc := _facade_glass(o)
		var quads: Array = [[d.glass, gc]]
		if not thermal and o.is_open and not o.broken:
			quads.append([d.dark, Color(0.03, 0.03, 0.04, 0.85)])
		for q: Array in quads:
			var base := pts.size()
			for p: Vector2 in q[0]:
				pts.append(p)
				cols.append(q[1])
			idx.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
		if not thermal and not o.broken and gc == GLASS_COLOR:
			shine.append_array(PackedVector2Array(d.shine))
			shine_cols.append(Color(1, 1, 1, 0.38))
	if not pts.is_empty():
		RenderingServer.canvas_item_add_triangle_array(ci, idx, pts, cols)
	if _shell_cache.has("over_pts"):
		RenderingServer.canvas_item_add_triangle_array(ci, _shell_cache.over_idx, _shell_cache.over_pts, _shell_cache.over_cols)
	var lines: Array = _shell_cache.get("lines", [])
	if not lines.is_empty() and not (lines[0] as PackedVector2Array).is_empty():
		_ci.draw_multiline_colors(lines[0], lines[1], 1.5)
	if not shine.is_empty():
		_ci.draw_multiline_colors(shine, shine_cols, 1.5)


## 외벽 위에 매 프레임 그리는 것: 창 상태 표시·옥상·연기 기둥·표시·층 가리킴
func _draw_shell_overlays(faces: Array[String], wall: Color) -> void:
	# 창 상태 표시: 화염 분출·깨진 유리·창가의 사람 (위층 외벽 위로 불꽃이 올라가도록 외벽 다음에)
	for it in _shell:
		if it.kind == "floor":
			for w: Dictionary in _ext_windows.get(int(it.level), []):
				if w.face in faces:
					_draw_window_signs(w, it.h0, it.h1 - it.h0)
	# 1층 창: 창 자체는 바닥 층 그림이 그리고, 그 위에 상태 표시만
	for w: Dictionary in _ext_windows.get(_first_level, []):
		if w.face in faces:
			_draw_window_signs(w, 0.0, CEILING_M)
	_prof_mark("외관:창 상태")
	_draw_roof(wall)
	_prof_mark("외관:옥상")
	_draw_shell_plumes()
	_prof_mark("외관:연기 기둥")
	_draw_shell_markers()
	_prof_mark("외관:표시")
	_draw_floor_hover()


## 외관 면 한 장 (외장재 색에 면 음영)
func _face_wall(face: String, h0: float, h1: float, wall: Color) -> void:
	var sp := _face_span(face)
	if _face_tex(face, sp.x, sp.y, h0, h1, "wall"):
		return
	_face_quad(face, sp.x, sp.y, h0, h1, Color(wall.darkened(_face_shade(face)), SHELL_ALPHA))


## 외장재 사진 텍스처 이름 ("wall"·"roof" + 재질). 열화상·텍스처 없음이면 "" (예전 색·무늬 선)
func _tex_name(kind: String) -> String:
	if thermal or _facade.is_empty():
		return ""
	var name := "%s:%s" % [kind, str(_facade.get("material", ""))]
	return name if SurfaceArt.has(name) else ""


## 외관 면(건물 전체 범위의 한 면) 위 a~b 칸 × h0~h1 m 에 사진 텍스처. 묶어 그리는 중이면 묶음에, 아니면 바로 그린다
func _face_tex(face: String, a: float, b: float, h0: float, h1: float, kind: String) -> bool:
	var name := _tex_name(kind)
	if name == "":
		return false
	return _wall_tex(name, _face_point_cell(face, a), _face_point_cell(face, b), a, h0, h1, Color.WHITE.darkened(_face_shade(face)))


## 벽 면 하나 (칸 좌표 바닥 선분 p0→p1, along0 = p0 의 면 따라가는 값)를 사진 텍스처로
func _wall_tex(name: String, p0: Vector2, p1: Vector2, along0: float, h0: float, h1: float, tint: Color) -> bool:
	if not SurfaceArt.add_wall(_tx_pts, _tx_uvs, _tx_cols, _tx_idx, name, proj, p0, p1, along0, sim.building.cell_size_m, h0, h1, tint):
		return false
	if not _batching and not _defer_tex:
		_flush_tex()
	return true


func _flush_tex() -> void:
	if not _tx_pts.is_empty():
		RenderingServer.canvas_item_add_triangle_array(_ci.get_canvas_item(), _tx_idx, _tx_pts, _tx_cols, _tx_uvs,
			PackedInt32Array(), PackedFloat32Array(), SurfaceArt.texture().get_rid())
	_tx_pts.clear()
	_tx_uvs.clear()
	_tx_cols.clear()
	_tx_idx.clear()


## 간판 (2026-12-08): 건물 JSON signs 를 외관 면에 그린다 (보는 쪽 두 면만 — 뒤쪽 면은 화면 뒤라 안 보인다).
## 낙하 경고(FallSystem.sign_due) 뒤에는 한쪽 끝이 처지고, 떨어지면 면에서 빠진다 (바닥 그림은 _draw_fallen_signs)
func _draw_shop_signs() -> void:
	var b := sim.building
	if b.signs.is_empty():
		return
	var fp := _shell_fp
	for i in b.signs.size():
		if sim.falls != null and sim.falls.sign_fallen.has(i):
			continue
		var sg: Dictionary = b.signs[i]
		var r: Rect2i = sg.rect
		var face := ""
		var u0 := 0.0
		var u1 := 0.0
		face = _sign_face(r)
		if face in ["S", "N"]:
			u0 = maxf(r.position.x, fp.position.x)
			u1 = minf(r.end.x, fp.end.x)
		elif face != "":
			u0 = maxf(r.position.y, fp.position.y)
			u1 = minf(r.end.y, fp.end.y)
		if face == "" or u1 <= u0 or not proj.front(FACE_NORMAL[face]):
			continue
		var span := _level_span(int(sg.level))
		if span.is_empty():
			continue
		var fh: float = span[1] - span[0]
		var hb: float = span[0] + fh * float(_facade.get("sign_bottom", 0.22))
		var ht: float = span[0] + fh * float(_facade.get("sign_top", 0.62))
		var drop := float(_facade.get("sign_drop_m", 0.6)) if sim.falls != null and sim.falls.sign_due.has(i) else 0.0
		var pts := PackedVector2Array([_face_point(face, u0, hb), _face_point(face, u1, hb - drop), _face_point(face, u1, ht - drop), _face_point(face, u0, ht)])
		var board: Color = THERMAL_STRUCTURE.lightened(0.15) if thermal else (_facade.get("sign_board", Color.WHITE) as Color)
		var edge: Color = SHELL_LINE if thermal else (_facade.get("sign_edge", Color.NAVY_BLUE) as Color)
		_ci.draw_colored_polygon(pts, board)
		_ci.draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), edge, 1.5)
		var text := str(sg.get("text", ""))
		if thermal or text == "":
			continue
		# 글자 크기 = 간판 높이의 60% (화면에서 너무 작으면 생략)
		var h_px := (pts[0] - pts[3]).length()
		var size := int(h_px * 0.6)
		var w_px := (pts[1] - pts[0]).length()
		var font := PlanStyle.font()
		while size >= 7 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > w_px * 0.9:
			size -= 1
		if size < 7:
			continue
		var mid := (pts[0] + pts[1] + pts[2] + pts[3]) * 0.25
		var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		# 글자를 벽면 방향으로 기울인다 (가로축 = 면을 따라, 세로축 = 화면 세로 — 벽에 쓴 글씨처럼)
		var along := (pts[1] - pts[0]).normalized()
		_ci.draw_set_transform_matrix(Transform2D(along, Vector2(0, 1), mid))
		_ci.draw_string(font, Vector2(-tw * 0.5, size * 0.35), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, _facade.get("sign_text", Color.BLUE) as Color)
		_ci.draw_set_transform_matrix(Transform2D.IDENTITY)


## 간판이 붙은 외관 면 (간판 칸이 외관 범위 끝에 닿은 쪽 — 남·동을 먼저 본다)
func _sign_face(r: Rect2i) -> String:
	var fp := _shell_fp
	if r.end.y >= fp.end.y:
		return "S"
	if r.end.x >= fp.end.x:
		return "E"
	if r.position.y <= fp.position.y:
		return "N"
	if r.position.x <= fp.position.x:
		return "W"
	return ""


## 외관에서 그 층의 [아래 높이, 위 높이] (1층 = 0 ~ 천장, 줄여 그린 층이면 빈 배열)
func _level_span(lv: int) -> Array:
	if lv == _first_level:
		return [0.0, CEILING_M]
	for it in _shell:
		if it.kind == "floor" and int(it.level) == lv:
			return [float(it.h0), float(it.h1)]
	return []


## 떨어진 간판: 낙하 지점(FallSystem 과 같은 곳 — 간판 칸 중심에서 바깥으로 2칸) 바닥에 눕힌다
func _draw_fallen_signs() -> void:
	var b := sim.building
	if b.signs.is_empty() or sim.falls == null or sim.falls.sign_fallen.is_empty():
		return
	var depth_c := float(_facade.get("sign_fallen_depth", 0.8))
	for i: int in sim.falls.sign_fallen:
		if i >= b.signs.size():
			continue
		var r: Rect2i = b.signs[i].rect
		var out: Vector2 = FACE_NORMAL.get(_sign_face(r), Vector2(0, 1))
		var c := Vector2(r.get_center()) + out * 2.0
		var along := Vector2(1, 0) if out.y != 0.0 else Vector2(0, 1)
		var half := along * maxf(r.size.x, r.size.y) * 0.5
		var d := out * depth_c * 0.5
		var tilt := along.orthogonal() * 0.3
		var pts := PackedVector2Array([proj.to_screen(c - half - d - tilt, 0.04), proj.to_screen(c + half - d + tilt, 0.04),
			proj.to_screen(c + half + d + tilt, 0.04), proj.to_screen(c - half + d - tilt, 0.04)])
		var board: Color = THERMAL_STRUCTURE.lightened(0.15) if thermal else (_facade.get("sign_board", Color.WHITE) as Color).darkened(0.25)
		_ci.draw_colored_polygon(pts, board)
		_ci.draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), _facade.get("sign_edge", Color.NAVY_BLUE) as Color, 1.5)


## 층 고르기 (P4-5): 마우스를 올린 층의 외벽 테두리를 노랗게 (SelectionController가 hover_floor를 정한다)
func _draw_floor_hover() -> void:
	if hover_floor == -99:
		return
	for band in _floor_bands():
		if int(band[0]) != hover_floor:
			continue
		var t := Time.get_ticks_msec() / 1000.0
		var glow := 0.55 + 0.25 * sin(t * 5.0)
		for poly: PackedVector2Array in _band_polys(float(band[1]), float(band[2])):
			_fill(poly, Color(PlanStyle.ENTRY_POINT, 0.18 * glow))
			var loop := poly.duplicate()
			loop.append(poly[0])
			_ci.draw_polyline(loop, Color(PlanStyle.ENTRY_POINT, 0.95), 3.0)
		# 이름은 남쪽 면 가운데 (긴 건물에서도 마우스 가까이)
		var s: PackedVector2Array = _band_polys(float(band[1]), float(band[2]))[0]
		var at := (s[0] + s[1] + s[2] + s[3]) * 0.25
		var text := hover_text if hover_text != "" else "%s — 클릭: 내부 보기" % sim.building.floor_name(hover_floor)
		var font := PlanStyle.font()
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		# 벽 위에서도 읽히게 어두운 바탕
		_ci.draw_rect(Rect2(at + Vector2(-w * 0.5 - 8.0, -14.0), Vector2(w + 16.0, 26.0)), Color(0.04, 0.07, 0.12, 0.8))
		_ci.draw_string(font, at + Vector2(-w * 0.5, 6), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)


## 외부 보기의 층 띠 [층, 아래 높이, 위 높이] (1층 포함, 줄여 그린 층 제외)
func _floor_bands() -> Array:
	var out: Array = [[_first_level, 0.0, CEILING_M]]
	for it in _shell:
		if it.kind == "floor":
			out.append([int(it.level), float(it.h0), float(it.h1)])
	return out


## 층 띠의 보는 쪽 두 외벽 면 (화면 다각형 2개)
func _band_polys(h0: float, h1: float) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for f in _front_faces():
		var sp := _face_span(f)
		out.append(PackedVector2Array([_face_point(f, sp.x, h0), _face_point(f, sp.y, h0), _face_point(f, sp.y, h1), _face_point(f, sp.x, h1)]))
	return out


## 외부 보기에서 화면 점(이 층 그림 좌표) 아래의 층. 없으면 -99
func shell_level_at(p: Vector2) -> int:
	if not _outside():
		return -99
	for band in _floor_bands():
		for poly in _band_polys(float(band[1]), float(band[2])):
			if Geometry2D.is_point_in_polygon(p, poly):
				return int(band[0])
	return -99


## 옥상: 바닥판 + 난간(파라펫) 안쪽 면 + 계단실 옥탑 (R17)
func _draw_roof(wall: Color) -> void:
	var fp := _shell_fp
	var top0 := _shell_top - PARAPET_M
	var roof := _tile_rect(fp, top0)
	# 옥상 바닥: 한국 옥상의 녹색 우레탄 방수 (창고는 골진 패널 지붕) — 외장재 표 roof (2026-11-30)
	var roof_tex := _tex_name("roof")
	if roof_tex != "" and SurfaceArt.add_floor(_tx_pts, _tx_uvs, _tx_cols, _tx_idx, roof_tex, proj, Rect2(fp), sim.building.cell_size_m, top0, Color.WHITE):
		_flush_tex()
	else:
		_quad(roof[0], roof[1], roof[2], roof[3], Color(wall if thermal else (_facade.get("roof", ROOF_TOP) as Color), 1.0))
	if not thermal and roof_tex == "" and str(_facade.get("roof_pattern", "")) == "ribs":
		var rib := float(_facade.get("rib_cells", 0.5)) * 2.0
		var segs := PackedVector2Array()
		var u := ceilf(fp.position.x / rib) * rib
		while u < fp.end.x - 0.01:
			segs.append(proj.to_screen(Vector2(u, fp.position.y), top0))
			segs.append(proj.to_screen(Vector2(u, fp.end.y), top0))
			u += rib
		if not segs.is_empty() and rib * 35.0 * _view_scale() >= float(_facade.min_mark_px):
			_ci.draw_multiline(segs, _facade.line, 1.0)
	# 뒤쪽 두 면 난간의 안쪽 면이 보인다 (안쪽은 반대 방향을 보므로 앞쪽 짝 면의 음영)
	var front := _front_faces()
	for f: String in ["S", "E", "N", "W"]:
		if f in front:
			continue
		var sp := _face_span(f)
		var shade := EAST_SHADE if _face_shade(f) == SOUTH_SHADE else SOUTH_SHADE
		var inner_tex := _tex_name("wall")
		if inner_tex == "" or not _wall_tex(inner_tex, _face_point_cell(f, sp.x), _face_point_cell(f, sp.y), sp.x, top0, _shell_top, Color.WHITE.darkened(shade)):
			_face_quad(f, sp.x, sp.y, top0, _shell_top, Color(wall.darkened(shade), 1.0))
	# 계단실 옥탑: 맨 위층 계단 칸 위
	if not _shell.is_empty():
		var cells := _stair_cells_in_shell(int(_shell[-1].level))
		if not cells.is_empty():
			var r := Rect2i(cells[0], Vector2i.ONE)
			for c in cells:
				r = r.merge(Rect2i(c, Vector2i.ONE))
			var pc := PENTHOUSE if not thermal else wall
			_box(Vector2(r.position), Vector2(r.end), top0, top0 + CEILING_M * 0.8, pc, pc, pc.lightened(0.1))
	# 앞쪽 두 면 난간 바깥 면은 옥상 바닥판 뒤에 다시 그린다
	for f in front:
		var sp := _face_span(f)
		if not _face_tex(f, sp.x, sp.y, top0, _shell_top, "wall"):
			_face_quad(f, sp.x, sp.y, top0, _shell_top, Color(wall.darkened(_face_shade(f)), 1.0))
	var rim := _tile_rect(fp, _shell_top)
	# 난간 위 두겁 (흰 띠)
	if not thermal:
		_ci.draw_polyline(PackedVector2Array([rim[0], rim[1], rim[2], rim[3], rim[0]]), _facade.get("roof_cap", Color.WHITE), 3.0, true)
	_ci.draw_polyline(PackedVector2Array([rim[0], rim[1], rim[2], rim[3], rim[0]]), SHELL_LINE, 1.0)


## 화면 배율 (카메라 확대 포함) — 멀리서 보면 무늬를 생략한다
func _view_scale() -> float:
	return get_global_transform_with_canvas().get_scale().x


## 화면 밖 건너뛰기에 쓰는 이 층 좌표의 화면 범위 (칸 물체 바닥점이 이 안이면 그린다). 좌우는 넓은 물체, 아래는 위로 솟은 물체만큼 여유
func _cull_rect() -> Rect2:
	var r := get_global_transform_with_canvas().affine_inverse() * get_viewport_rect()
	var side := stack.params.cull_side_m * IsoProjection.PX_PER_M
	var tall := stack.params.cull_tall_m * IsoProjection.PX_PER_M
	return Rect2(r.position.x - side, r.position.y - side, r.size.x + side * 2.0, r.size.y + side + tall)


## 지금 그리는 바깥벽 색: 외부 보기는 외장재 색 (2026-11-30), 실내 보기는 벽 색
func _wall_base() -> Color:
	if _outside() and _facade.has("wall"):
		return _structure_color(_facade.wall)
	return _structure_color(skin.color("wall"))


## 외장 무늬 (2026-11-30 사용자 결정): 면 위 점 pt(along 칸, 높이 m) 의 a~b × h0~h1 안에 재질 무늬 선.
## 벽돌 = 가로 줄눈 + 줄마다 반 장 엇갈린 세로 줄눈, 콘크리트 = 세로 조인트, 드라이비트 = 가로 홈, 패널 = 세로 골(어둡고 밝은 줄),
## 커튼월 = 멀리언 격자. 줄 위치는 절대 좌표라 칸·층이 나뉘어 그려져도 이어진다. 화면에서 줄 사이가 좁으면 생략.
## 묶어 그리는 중(외관)에는 얇은 사각형으로 넣어 창보다 먼저 그려지게 한다 (묶음의 선은 맨 마지막에 그려진다)
func _facade_marks(pt: Callable, a: float, b: float, h0: float, h1: float, shade: float) -> void:
	if thermal or not _facade.has("pattern") or b <= a or h1 <= h0 or _tex_name("wall") != "":
		return
	var f := _facade
	var base: Color = f.line
	var col := Color(base.darkened(shade * 0.5), base.a)
	var zs := _view_scale()
	var min_px: float = f.min_mark_px
	var cell_px := 35.0 * zs
	var m_px := IsoProjection.PX_PER_M * zs
	# 패킹 배열은 함수에 값으로 넘어가므로 Array 에 모은다
	var segs: Array[Vector2] = []
	var light: Array[Vector2] = []
	var add := func(arr: Array[Vector2], p: Vector2, q: Vector2) -> void:
		arr.append(p)
		arr.append(q)
	match str(f.pattern):
		"brick":
			var course := float(f.get("course_m", 0.3))
			if course * m_px < min_px:
				return
			var unit := float(f.get("unit_cells", 1.0))
			var k := floori(h0 / course)
			while k * course < h1 - 0.001:
				var hh := k * course
				if hh > h0 + 0.001:
					add.call(segs, pt.call(a, hh), pt.call(b, hh))
				if unit * cell_px >= min_px * 2.0:
					var lo := maxf(hh, h0)
					var hi := minf(hh + course, h1)
					var off := 0.5 * unit if k % 2 != 0 else 0.0
					var u := floorf((a - off) / unit) * unit + off
					while u < b - 0.001:
						if u > a + 0.001:
							add.call(segs, pt.call(u, lo), pt.call(u, hi))
						u += unit
				k += 1
		"panels":
			var j := float(f.get("joint_cells", 6.0))
			if j * cell_px < min_px:
				return
			var u := ceilf(a / j) * j
			while u < b - 0.001:
				if u > a + 0.001:
					add.call(segs, pt.call(u, h0), pt.call(u, h1))
				u += j
		"grooves":
			var gm := float(f.get("groove_m", 0.7))
			if gm * m_px < min_px:
				return
			var hh := ceilf(h0 / gm) * gm
			while hh < h1 - 0.001:
				if hh > h0 + 0.001:
					add.call(segs, pt.call(a, hh), pt.call(b, hh))
				hh += gm
		"ribs":
			var r := float(f.get("rib_cells", 0.5))
			if r * cell_px < min_px:
				return
			var u := ceilf(a / r) * r
			while u < b - 0.001:
				if u > a + 0.001:
					add.call(segs, pt.call(u, h0), pt.call(u, h1))
					if u + r * 0.2 < b:
						add.call(light, pt.call(u + r * 0.2, h0), pt.call(u + r * 0.2, h1))
				u += r
		"mullions":
			var mc := float(f.get("mullion_cells", 3.0))
			if mc * cell_px < min_px:
				return
			var u := ceilf(a / mc) * mc
			while u < b - 0.001:
				if u > a + 0.001:
					add.call(segs, pt.call(u, h0), pt.call(u, h1))
				u += mc
			add.call(segs, pt.call(a, (h0 + h1) * 0.5), pt.call(b, (h0 + h1) * 0.5))
	var light_col := Color(1, 1, 1, 0.22)
	if _batching:
		for i in range(0, segs.size(), 2):
			_mark_quad(segs[i], segs[i + 1], col)
		for i in range(0, light.size(), 2):
			_mark_quad(light[i], light[i + 1], light_col)
		return
	if not segs.is_empty():
		_ci.draw_multiline(PackedVector2Array(segs), col, 1.0)
	if not light.is_empty():
		_ci.draw_multiline(PackedVector2Array(light), light_col, 1.0)


## 무늬 선 하나를 얇은 사각형으로 (묶어 그릴 때 면과 같은 순서를 지키려고)
func _mark_quad(a: Vector2, b: Vector2, col: Color) -> void:
	var d := b - a
	if d.length_squared() < 0.01:
		return
	var o := Vector2(-d.y, d.x).normalized() * 0.5
	_quad(a - o, b - o, b + o, a + o, col)


## 외부 보기의 1층 바깥벽 칸: 바깥을 향한 보는 쪽 면에 외장 무늬 (h0~h1)
func _cell_facade(x: int, y: int, h0: float, h1: float, cut := Vector4.ZERO) -> void:
	if not _outside() or thermal:
		return
	var b := sim.building
	var out := func(cx: int, cy: int) -> bool: return not b.in_bounds(cx, cy) or b.cell(level, cx, cy) in BuildingData.OUTDOOR
	var tex := _tex_name("wall")
	for f in _front_faces():
		var n: Vector2 = FACE_NORMAL[f]
		if not out.call(x + int(n.x), y + int(n.y)):
			continue
		var shade := _face_shade(f)
		# 사진 텍스처 (2026-12-12): 칸 면 위에 덮는다 — 무늬가 이웃 칸과 이어지게 면 따라가는 절대 좌표로
		# cut = 문 옆에서 물린 상자 (서·동·북·남으로 물린 만큼, _wall_cut)
		if tex != "":
			var tint := Color.WHITE.darkened(shade)
			var x0 := x + cut.x
			var x1 := x + 1 - cut.y
			var y0 := y + cut.z
			var y1 := y + 1 - cut.w
			match f:
				"S": _wall_tex(tex, Vector2(x0, y1), Vector2(x1, y1), x0, h0, h1, tint)
				"N": _wall_tex(tex, Vector2(x0, y0), Vector2(x1, y0), x0, h0, h1, tint)
				"E": _wall_tex(tex, Vector2(x1, y0), Vector2(x1, y1), y0, h0, h1, tint)
				"W": _wall_tex(tex, Vector2(x0, y0), Vector2(x0, y1), y0, h0, h1, tint)
			continue
		match f:
			"S": _facade_marks(func(u: float, hh: float) -> Vector2: return proj.to_screen(Vector2(u, y + 1), hh), x, x + 1, h0, h1, shade)
			"N": _facade_marks(func(u: float, hh: float) -> Vector2: return proj.to_screen(Vector2(u, y), hh), x, x + 1, h0, h1, shade)
			"E": _facade_marks(func(u: float, hh: float) -> Vector2: return proj.to_screen(Vector2(x + 1, u), hh), y, y + 1, h0, h1, shade)
			"W": _facade_marks(func(u: float, hh: float) -> Vector2: return proj.to_screen(Vector2(x, u), hh), y, y + 1, h0, h1, shade)


func _stair_cells_in_shell(lv: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var b := sim.building
	for y in range(_shell_fp.position.y, _shell_fp.end.y):
		for x in range(_shell_fp.position.x, _shell_fp.end.x):
			if b.cell(lv, x, y) == BuildingData.Cell.STAIRS:
				out.append(Vector2i(x, y))
	return out


## 외관의 창 하나: 유리(상태 색) + 창틀 + (아파트) 발코니 난간 (상태 표시는 _draw_window_signs가 외벽 다음에)
func _draw_facade_window(w: Dictionary, h0: float, fh: float) -> void:
	var a := float(w.a) + 0.1
	var b := float(w.b) - 0.1
	var g0 := h0 + fh * 0.3
	var g1 := h0 + fh * 0.8
	if _shell_static:
		# 저장할 고정 그림을 만드는 중: 유리·열린 반쪽·창 안 불꽃·하늘 반사는 매 프레임 _draw_shell_dynamic 이 칠한다 (자리만 적는다)
		var span := b - a
		var mid0 := (a + b) * 0.5
		_shell_dyn.append({"o": w.o, "face": w.face, "a": a, "b": b, "g0": g0, "g1": g1,
			"glass": [_face_point(w.face, a, g0), _face_point(w.face, b, g0), _face_point(w.face, b, g1), _face_point(w.face, a, g1)],
			"dark": [_face_point(w.face, mid0, g0), _face_point(w.face, b, g0), _face_point(w.face, b, g1), _face_point(w.face, mid0, g1)],
			"shine": [_face_point(w.face, a + span * 0.06, g1 - (g1 - g0) * 0.3), _face_point(w.face, a + span * 0.18, g1 - (g1 - g0) * 0.05)]})
	else:
		_face_quad(w.face, a, b, g0, g1, _facade_glass(w.o))
		_draw_window_inner_fire(w.o, w.face, a, b, g0, g1)
	if not thermal:
		# 흰 창틀·가운데 문살·하늘 반사 (2026-11-27 시안). 열린 창은 한쪽이 비어 어둡다
		var o: Opening = w.o
		var mid := (a + b) * 0.5
		if o.is_open and not o.broken and not _shell_static:
			_face_quad(w.face, mid, b, g0, g1, Color(0.03, 0.03, 0.04, 0.85))
		var frame := Color(_structure_color(skin.color("window_frame")), 0.95)
		var p0 := _face_point(w.face, a, g0)
		var p1 := _face_point(w.face, b, g0)
		var p2 := _face_point(w.face, b, g1)
		var p3 := _face_point(w.face, a, g1)
		_line(p0, p1, frame)
		_line(p1, p2, frame)
		_line(p2, p3, frame)
		_line(p3, p0, frame)
		if not o.broken:
			_line(_face_point(w.face, mid, g0), _face_point(w.face, mid, g1), frame)
			if not _shell_static and _facade_glass(o) == GLASS_COLOR:
				var span := b - a
				_line(_face_point(w.face, a + span * 0.06, g1 - (g1 - g0) * 0.3), _face_point(w.face, a + span * 0.18, g1 - (g1 - g0) * 0.05), Color(1, 1, 1, 0.38))
	if sim.building.facade_style.get("balcony", false) and not thermal:
		# 발코니 난간: 창 아래 허리 높이 띠 (유리 아랫부분을 덮는다 — 저장 그림에서는 유리 위 겹에 따로 둔다)
		var r0 := h0 + fh * 0.12
		var r1 := h0 + fh * 0.36
		var shade := _face_shade(w.face)
		var n0 := _bq_pts.size()
		var i0 := _bq_idx.size()
		_face_quad(w.face, a - 0.3, b + 0.3, r0, r1, Color(RAILING.darkened(shade), RAILING.a))
		if _shell_static:
			_move_quads_over(n0, i0)
		_line(_face_point(w.face, a - 0.3, r1), _face_point(w.face, b + 0.3, r1), Color.WHITE)


## 창 안쪽 불 (불난 방, 확인한 불): 창 밖 분출 화염이 이 불에서 이어져 나온다 (2026-11-25 — 단색 주황 유리 대신).
## 진하기는 방의 상태로 (성장기에는 옅게 비치고, 플래시오버 뒤에는 창 가득).
## 닫힌 유리창 너머는 붉은 빛(_facade_glass)만 — 불 모양은 열리거나 깨진 창으로만 (2026-12-07 사용자 결정)
func _draw_window_inner_fire(o: Opening, face: String, a: float, b: float, g0: float, g1: float) -> void:
	if thermal or FxArt.fire_wall == null or not _fire_rooms.has(o.room_a) or not (o.is_open or o.broken):
		return
	var fm: Dictionary = FxArt.meta.get("fire_wall", {})
	var du := clampf((b - a) * sim.building.cell_size_m / maxf(1.0, float(fm.get("tile_m", 4.0))), 0.05, 0.9)
	var u0 := fposmod(float(o.index) * 0.37, 1.0 - du)
	var fk := _vent_k(sim.fire.comps[o.room_a])
	FxArt.draw_flip(_ci, FxArt.fire_wall, "fire_wall", PackedVector2Array([_face_point(face, a, g1), _face_point(face, b, g1),
		_face_point(face, b, g0), _face_point(face, a, g0)]), Vector2(u0, 0.3), Vector2(u0 + du, 1.0),
		Color(1, 1, 1, lerpf(0.45, 1.0, fk)), o.index)


## 방금 묶음에 더한 사각형(n0 점·i0 번호부터)을 저장 그림의 '유리 위' 겹으로 옮긴다 (난간)
func _move_quads_over(n0: int, i0: int) -> void:
	var over: Dictionary = _shell_cache
	var pts: PackedVector2Array = over.get("over_pts", PackedVector2Array())
	var cols: PackedColorArray = over.get("over_cols", PackedColorArray())
	var idx: PackedInt32Array = over.get("over_idx", PackedInt32Array())
	var base := pts.size()
	for i in range(i0, _bq_idx.size()):
		idx.append(_bq_idx[i] - n0 + base)
	pts.append_array(_bq_pts.slice(n0))
	cols.append_array(_bq_cols.slice(n0))
	over.over_pts = pts
	over.over_cols = cols
	over.over_idx = idx
	_bq_pts.resize(n0)
	_bq_cols.resize(n0)
	_bq_idx.resize(i0)


## 창 상태 표시 (R17): 화염 분출 · 깨진 유리 · 창가·발코니의 사람.
## 실내 불빛·짙은 연기는 유리 색(_facade_glass)이, 연기 분출은 연기 기둥(_draw_shell_plumes)이 보여 준다.
## 모두 바깥 시야(대원·차량·지휘관)에 들어왔거나 본 적 있는 것만 (기획안 9-1)
func _draw_window_signs(w: Dictionary, h0: float, fh: float) -> void:
	if thermal:
		return
	var o: Opening = w.o
	var p := sim.perception
	var cell := o.cells[0]
	var seen := not p.enabled or p.is_visible(o.level, cell.x, cell.y) or p.is_seen(o.level, cell.x, cell.y)
	var a := float(w.a) + 0.1
	var b := float(w.b) - 0.1
	var g0 := h0 + fh * 0.3
	var g1 := h0 + fh * 0.8
	var mid := (a + b) * 0.5
	var t := Time.get_ticks_msec() / 1000.0
	# 깨진 유리: 테두리에 남은 날카로운 조각 (2026-11-27 시안 — 금 간 선 대신)
	if o.broken and seen:
		var shard := Color(_structure_color(skin.color("glass_shard")), 0.95)
		for i in 5:
			var s := fposmod(sin(o.index * 7.0 + i * 2.3) * 0.5 + 0.5, 1.0)
			var uu := lerpf(a + 0.1, b - 0.1, (i + s * 0.6) / 5.0)
			var wd := (b - a) * (0.04 + s * 0.035)
			var down := i % 2 == 0
			var base_h := g1 if down else g0
			var tip_h := lerpf(base_h, (g0 + g1) * 0.5, 0.35 + s * 0.3)
			_fill(PackedVector2Array([_face_point(w.face, uu - wd, base_h), _face_point(w.face, uu + wd, base_h), _face_point(w.face, uu + wd * 0.2, tip_h)]), shard)
	# 백드래프트 징후 ③ 창에 짙은 연기 응축물(검은색 액체)이 흘러내린 얼룩 (화재1 p.44, 연기 읽기 2단계 2026-11-24) — 닫힌 창.
	# 외관의 창은 밖에서 늘 보인다 (문틈 연기와 같게 — 2026-11-24 검사)
	if not o.broken and not o.is_open and sim.hazards != null and sim.hazards.backdraft_sign(sim.fire.comps[o.room_a]):
		var st := SmokeLook.style()
		var sc: Array = st.get("bd_stain_color", [0.08, 0.06, 0.04, 0.6])
		var stain := Color(float(sc[0]), float(sc[1]), float(sc[2]), float(sc[3]))
		_ci.draw_colored_polygon(PackedVector2Array([_face_point(w.face, a, g1), _face_point(w.face, b, g1), _face_point(w.face, b, g0),
			_face_point(w.face, a, g0)]), stain)
		for k in 3:
			var x := lerpf(a, b, 0.25 + 0.25 * k)
			_ci.draw_line(_face_point(w.face, x, g1), _face_point(w.face, x + 0.04, lerpf(g1, g0, 0.55 + 0.12 * k)),
				Color(stain.darkened(0.5), minf(1.0, stain.a + 0.25)), 2.0)
	# 화염 분출: 불난 방(확인한 불)의 열린·깨진 창 위로 불꽃이 넘실댄다
	# (구운 불꽃 그림이 있으면 _draw_vent_flame 이 방의 상태에 맞는 크기로 그린다 — 4단계, 2026-11-25)
	if FxArt.fires.is_empty() and _fire_rooms.has(o.room_a) and (o.broken or o.is_open):
		var base := _face_point(w.face, mid, g1)
		var half := (_face_point(w.face, b, g1) - _face_point(w.face, a, g1)).length() * 0.5
		var flick := 0.8 + 0.25 * sin(t * 9.0 + o.index * 1.7)
		var tip := _face_point(w.face, mid, g1 + fh * 0.9 * flick) + Vector2(sin(t * 5.0 + o.index) * 4.0, 0)
		if not _draw_window_fire(o.index, base, half, (base - tip).length(), t):
			_fill(_flame_shape(base, half, tip), Color(1.0, 0.45, 0.1, 0.9))
			_fill(_flame_shape(base, half * 0.5, base.lerp(tip, 0.6)), Color(1.0, 0.85, 0.3, 0.95))
	# 창가·발코니의 사람 (구조대상자)
	var v := _victim_at_window(o)
	if v != null and _draw_window_victim(v, w, a, b, h0, g0, fh):
		return
	if v != null:
		var along := clampf(_face_along(w.face, v.pos), a + 0.3, b - 0.3)
		var foot := _face_point(w.face, along, g0)
		var body_h := (g1 - g0) * IsoProjection.PX_PER_M * 0.75
		var head := foot + Vector2(0, -body_h)
		_ci.draw_line(foot, head + Vector2(0, 6), PERSON_BODY, 6.0)
		_ci.draw_circle(head, 4.5, Color("f5d0a9"))
		# 손을 흔든다
		var wave := sin(t * 6.0 + v.id) * 5.0
		_ci.draw_line(head + Vector2(0, 8), head + Vector2(9 + wave * 0.3, -6 + wave), PERSON_BODY, 2.5)
		_ci.draw_arc(head + Vector2(0, body_h * 0.4), body_h * 0.75, 0.0, TAU, 20, PERSON_MARK, 1.5)


## 외관 창의 구조요청 사람: 구운 그림(창가는 손 흔들기 wave — 창밖을 보고, 쓰러졌으면 그리지 않음)을 줄인 층 높이에 맞춰 줄이고,
## 창턱 아래(벽에 가린 다리)는 자른다 (2026-12-10 사용자: 밖에서 창의 사람이 보이지 않았다). 그림이 없으면 false
func _draw_window_victim(v: Victim, w: Dictionary, a: float, b: float, h0: float, g0: float, fh: float) -> bool:
	var art := SpriteArt.victim_set(v.label())
	if art == null:
		return false
	var anim := "wave" if v.state == Victim.State.CONSCIOUS and art.frames("wave") > 0 else "idle"
	var n: Vector2 = FACE_NORMAL[w.face]
	var along := clampf(_face_along(w.face, v.pos), a + 0.3, b - 0.3)
	var size := fh / FLOOR_M
	# 발 = 그 층 바닥 높이에서 벽 안쪽(창턱 안), 창턱 아래는 자름
	var inward := proj.to_screen(-n * WAVE_SILL_IN_CELLS, 0.0) - proj.to_screen(Vector2.ZERO, 0.0)
	var feet := _face_point(w.face, along, h0) + inward * size
	var cut := _face_point(w.face, along, g0).y
	return art.draw_above(_ci, anim, SpriteArt.dir8(n), SpriteArt.frame_at(anim, art.frames(anim), v.id * 0.5), feet, cut, Color.WHITE, size)


## 창 가까이(2칸 안)에 있는, 밖에서 보이는(발견했거나 지금 보이는) 구조대상자
func _victim_at_window(o: Opening) -> Victim:
	var p := sim.perception
	for v in sim.rescue.victims:
		if v.level != o.level or not v.alive() or v.carried_by >= 0:
			continue
		var near := false
		for c in o.cells:
			if v.pos.distance_to(Vector2(c) + Vector2(0.5, 0.5)) <= 2.0:
				near = true
				break
		if not near:
			continue
		# 발견 규칙과 같게 (2026-11-30): 발견했거나, 의식 있는 사람이 창가에서 구조를 요청하며 밖에서 보일 때만 — 쓰러진 사람은 밖에서 안 보인다
		if not p.enabled or v.discovered or (v.state == Victim.State.CONSCIOUS and p.is_visible(v.level, floori(v.pos.x), floori(v.pos.y))):
			return v
	return null


## 외관 면의 바닥 선 위 한 점 (칸 좌표)
func _face_point_cell(face: String, along: float) -> Vector2:
	var fp := _shell_fp
	match face:
		"S": return Vector2(along, fp.end.y)
		"N": return Vector2(along, fp.position.y)
		"W": return Vector2(fp.position.x, along)
	return Vector2(fp.end.x, along)


## 외관 면 위의 한 점 (along은 그 면을 따라가는 칸 좌표)
func _face_point(face: String, along: float, h: float) -> Vector2:
	var fp := _shell_fp
	match face:
		"S": return proj.to_screen(Vector2(along, fp.end.y), h)
		"N": return proj.to_screen(Vector2(along, fp.position.y), h)
		"W": return proj.to_screen(Vector2(fp.position.x, along), h)
	return proj.to_screen(Vector2(fp.end.x, along), h)

func _tile_rect(r: Rect2i, h: float) -> PackedVector2Array:
	return PackedVector2Array([
		proj.to_screen(Vector2(r.position.x, r.position.y), h), proj.to_screen(Vector2(r.end.x, r.position.y), h),
		proj.to_screen(Vector2(r.end.x, r.end.y), h), proj.to_screen(Vector2(r.position.x, r.end.y), h),
	])


## 창 밖으로 분출하는 화염 (구운 그림): 창 윗부분에서 불덩이(Kenney Explosion)가 벽을 타고 오르며 사그라들고,
## 그 위로 셰이더 불꽃이 넘실댄다. 그림이 없으면 false → 도형으로
func _draw_window_fire(key: int, base: Vector2, half: float, rise: float, t: float) -> bool:
	if not FxArt.load_all():
		return false
	for k in 3:
		var f := fmod(k / 3.0 + t * 0.6 + key * 0.13, 1.0)
		var pos := base + Vector2(sin(t * 2.0 + k + key) * half * 0.2, -rise * (0.15 + f * 0.9))
		var size := half * (1.6 + f * 1.2)
		if not FxArt.draw_puff(_ci, pos, size, FxArt.PUFF_FIRE, key + k, Color(1, 1, 1, 0.85 * (1.0 - f * f))):
			return false
	FxArt.draw_flame(_ci, base, half * 2.2, rise * 1.1, key * 5 + 1)
	return true


## 창·열린 문에서 나오는 연기 (모든 층, 외관 높이에 맞춰)
func _draw_shell_plumes() -> void:
	if thermal:
		return
	var t := Time.get_ticks_msec() / 1000.0
	var levels: Array = [[_first_level, 0.0, CEILING_M]]
	for it in _shell:
		if it.kind == "floor":
			levels.append([it.level, it.h0, it.h1 - it.h0])
	for row: Array in levels:
		var base: float = row[1] + row[2] * 0.7
		if FxArt.spill != null:
			for sp in smoke_spills(sim, int(row[0])):
				if not bool(sp[4]):
					_draw_spill(sp, float(row[1]), float(row[2]), int(sp[5]))
			# 백드래프트 징후: 바깥으로 난 닫힌 문·창 틈 (밖에서 늘 보인다)
			for bs in backdraft_seeps(sim, int(row[0])):
				if bool(bs[6]):
					_draw_backdraft_seep(bs, float(row[1]))
			# 바깥으로 난 열린·깨진 창, 열린 문 밖으로 뿜는 화염 (외관의 창은 창 그림 높이에 맞춘다)
			for fv in flame_vents(sim, int(row[0])):
				if not bool(fv[4]):
					_draw_vent_flame(fv, float(row[1]), float(row[2]), true)
			continue
		for line in smoke_outlets(sim, int(row[0])):
			var at: Vector2 = line[0]
			var strength: float = line[1]
			for k in 5:
				var f := fmod(k / 5.0 + t * 0.35, 1.0)
				var pos := proj.to_screen(at, base + f * 2.5) + Vector2(sin(t + k) * 6.0, 0)
				var r := (8.0 + f * 18.0) * (0.6 + 0.4 * strength)
				var a := PlanStyle.SMOKE_PLUME.a * (1.0 - f) * strength
				if not FxArt.draw_puff(_ci, pos, r * 3.2, FxArt.PUFF_BLACK, k + int(t), Color(0.55, 0.55, 0.58, a * 1.6)):
					_ci.draw_circle(pos, r, Color(PlanStyle.SMOKE_PLUME, a))


## 건물 안 조·발견한 구조대상자를 그 층 높이에 표식으로 (벽 너머 위치를 알려 준다)
func _draw_shell_markers() -> void:
	var font := PlanStyle.font()
	for crew in sim.units.crews:
		var ff := crew.leader
		if ff.aboard or sim.building.cell(ff.level, floori(ff.pos.x), floori(ff.pos.y)) in BuildingData.OUTDOOR:
			continue
		var h := _marker_height(ff.level)
		if h < 0.0:
			continue
		var at := proj.to_screen(ff.pos, h)
		var squad := sim.units.squads[ff.squad_id]
		if crew.id in selection.selected:
			_ci.draw_arc(at, 13.0, 0.0, TAU, 24, PlanStyle.SELECTION, 2.5)
		_ci.draw_circle(at, 10.0, Color(squad.color, 0.95))
		_ci.draw_arc(at, 10.0, 0.0, TAU, 24, Color.WHITE, 1.5)
		_ci.draw_string(font, at + Vector2(-10, 5), str(crew.number), HORIZONTAL_ALIGNMENT_CENTER, 20, 13, Color.WHITE)
		_ci.draw_string(font, at + Vector2(-50, -14), squad.name, HORIZONTAL_ALIGNMENT_CENTER, 100, 11, Color("e2e8f0"))
	for v in sim.rescue.victims:
		if not v.discovered or not v.alive() or v.level == _first_level and sim.building.cell(v.level, floori(v.pos.x), floori(v.pos.y)) in BuildingData.OUTDOOR:
			continue
		var h := _marker_height(v.level)
		if h < 0.0:
			continue
		var at := proj.to_screen(v.pos, h)
		_ci.draw_circle(at, 7.0, Color("4ade80"))
		_ci.draw_arc(at, 7.0, 0.0, TAU, 16, Color.WHITE, 1.2)


## 소리 자리 (2026-12-19 위치 소리): 그 층 그 칸이 그려지는 전역 좌표 — 외부 화면은 그 층 높이(외벽 띠 가운데), 내부 화면은 바닥.
## 외벽 띠가 없는 층(가려짐)은 바닥 높이로
## 사람을 실제로 그린 자리의 가슴 높이 (전역 화면 좌표) — 무전한 분대로 화면을 옮길 때 (2026-12-22: 차에서 내려 선 대원은
## 계산 자리와 그린 자리가 달라, 계산 자리로 옮기면 분대가 화면 끝으로 밀렸다)
func person_point(ff: Firefighter) -> Vector2:
	return to_global(proj.to_screen(_shown_pos(ff, sim.clock.alpha()), 1.0))


func sound_point(lv: int, cell: Vector2) -> Vector2:
	var h := _marker_height(lv) if _outside() else 0.0
	return to_global(proj.to_screen(cell, maxf(h, 0.0)))


func _marker_height(lv: int) -> float:
	if lv == _first_level:
		return CEILING_M * 0.5
	var band := shell_band(lv)
	return -1.0 if band.is_empty() else (float(band[0]) + float(band[1])) * 0.5


## 외부 화면을 돌린 뒤 (2026-12-11): 화면 좌표로 미리 만들어 둔 바닥·그림자 묶음을 다시 만든다
func rebuild_for_turn() -> void:
	if sim == null:
		return
	for lv in sim.building.levels():
		_build_ground_geometry(lv)
	_shade_static.clear()
	_ground_key = []
	_objects_key = []
	_fire_key = []
	queue_redraw()


func _build_ground_geometry(lv: int) -> void:
	var b := sim.building
	var cells := PackedInt32Array()
	var types := PackedByteArray()
	var points := PackedVector2Array()
	var indices := PackedInt32Array()
	var stairs := PackedInt32Array()
	var stair_points := PackedVector2Array()
	var uvs := PackedVector2Array()
	var groups := {"plain": PackedInt32Array()}
	var reps := {}
	for k: String in _GROUND_KIND.values():
		groups[k] = PackedInt32Array()
		reps[k] = GroundTexture.repeat_cells(k)
	for y in b.height:
		for x in b.width:
			var t := b.cell(lv, x, y)
			if t == BuildingData.Cell.VOID:
				continue
			var base := points.size()
			cells.append(y * b.width + x)
			types.append(t)
			points.append_array(_tile(x, y, 0.0))
			var tri := PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3])
			indices.append_array(tri)
			var kind: String = _GROUND_KIND.get(t, "plain")
			var g: PackedInt32Array = groups[kind]
			g.append_array(tri)
			groups[kind] = g
			# 무늬 좌표 = 칸 좌표 ÷ 되풀이 칸 수 (_tile 꼭짓점 순서와 같게)
			var rp: float = reps.get(kind, 1.0)
			uvs.append_array([Vector2(x, y) / rp, Vector2(x + 1, y) / rp, Vector2(x + 1, y + 1) / rp, Vector2(x, y + 1) / rp])
			if t == BuildingData.Cell.STAIRS:
				stairs.append(y * b.width + x)
				for k in 4:
					var f := (k + 0.5) / 4.0
					stair_points.append(proj.to_screen(Vector2(x, y + f)))
					stair_points.append(proj.to_screen(Vector2(x + 1, y + f)))
	_ground_cells[lv] = cells
	_ground_types[lv] = types
	_ground_points[lv] = points
	_ground_indices[lv] = indices
	_ground_groups[lv] = groups
	_ground_uvs[lv] = uvs
	_stair_cells[lv] = stairs
	_stair_points[lv] = stair_points


func _build_static_objects(lv: int) -> void:
	var b := sim.building
	var heights: PackedFloat32Array = _furniture_h[lv]
	var by_diag := {}
	for y in b.height:
		for x in b.width:
			var t := b.cell(lv, x, y)
			var has := t in [BuildingData.Cell.WALL, BuildingData.Cell.WINDOW, BuildingData.Cell.DOOR] \
				or heights[y * b.width + x] > 0.0 \
				or Vector3i(x, y, lv) in b.outlets \
				or sim.plan.plan_cell(lv, x, y) != t
			if lv == _first_level:
				var c := Vector2i(x, y)
				has = has or c in b.hydrants or c == b.fdc or c == sim.gas.valve or c == sim.power.panel
				has = has or (not sim.plan.office.is_empty() and c == sim.plan.office.cell)
			if has:
				_add_object(by_diag, x, y)
	_static_objects[lv] = by_diag


## 대각선 d = x + y 목록에 x를 오름차순으로 넣는다 (같은 칸은 한 번만)
static func _add_object(by_diag: Dictionary, x: int, y: int) -> void:
	var d := x + y
	if not by_diag.has(d):
		by_diag[d] = PackedInt32Array([x])
		return
	var xs: PackedInt32Array = by_diag[d]
	var at := xs.bsearch(x)
	if at < xs.size() and xs[at] == x:
		return
	xs.insert(at, x)
	by_diag[d] = xs


## 지금 층에서 그릴 물체가 있는 칸: 고정 물체 + 타고 있는(또는 마지막으로 봤을 때 타던) 칸.
## 틱·층이 바뀔 때만 다시 모은다.
@warning_ignore("integer_division")
func _object_cells() -> Dictionary:
	var key := [sim.clock.tick, level, sim.perception.enabled]
	if key == _objects_key:
		return _objects
	_objects_key = key
	var by_diag := {}
	var fixed: Dictionary = _static_objects[level]
	for d in fixed:
		by_diag[d] = (fixed[d] as PackedInt32Array).duplicate()
	# 불은 칸마다가 아니라 묶은 불(채)의 자리에만 (FireDraw, 2026-11-22)
	var b := sim.building
	_fire_layout()
	for ci: int in _fire_at:
		_add_object(by_diag, ci % b.width, ci / b.width)
	_objects = by_diag
	return _objects


## 매 프레임 바뀔 수 있는 물체 칸: 공기안전매트·낙하물 위험구역 (몇 개뿐이라 매번 모은다)
func _dynamic_object_cells() -> Dictionary:
	var out := {}
	var b := sim.building
	for c in _ramp_cells():
		_add_dynamic(out, c, b)
	if level != _first_level:
		return out
	for m in sim.falls.mats:
		_add_dynamic(out, Vector2i(m.floor()), b)
	for z in sim.falls.zones:
		_add_dynamic(out, Vector2i(z.center.floor()), b)
	return out


static func _add_dynamic(out: Dictionary, c: Vector2i, b: BuildingData) -> void:
	if not b.in_bounds(c.x, c.y):
		return
	var d := c.x + c.y
	if not out.has(d):
		out[d] = []
	out[d].append(c.x)


func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	if sim != null and _badge_layer != null and not sim.rescue.ff_down.is_empty():
		_badge_layer.queue_redraw()
	if radio_crew >= 0 and _badge_layer != null and _mark_select != null:
		_badge_layer.queue_redraw()
		_mark_select.queue_redraw()
	if _smoke_node == null:
		# 사람·불(이 판) 다음, 다른 자식 겹(불빛 번짐·테두리·표식)보다 먼저 그린다 — 예전 순서 그대로
		_smoke_node = Node2D.new()
		_smoke_node.name = "Smoke"
		_smoke_node.draw.connect(_paint_smoke)
		add_child(_smoke_node)
		move_child(_smoke_node, 0)
		_over_node = Node2D.new()
		_over_node.name = "OverSmoke"
		_over_node.draw.connect(_paint_over)
		add_child(_over_node)
		move_child(_over_node, 1)
	if ghost_mode == 4 and sim != null:
		_schedule_smoke()
	if _glow == null:
		_glow = FireGlowLayer.new()
		add_child(_glow)
		_lantern_layer = LanternLayer.new()
		add_child(_lantern_layer)
		# 연기층 질감을 반복해 입힌다 (P15-FX)
		texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		# 사진 텍스처(벽·땅, 2026-12-12)는 밉맵으로 — 멀리서 볼 때 무늬가 지글거리지 않게 (밉맵 없는 그림은 그대로)
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	# 아래층(보이기만 하는 층)은 시뮬레이션 틱이 바뀔 때만, 두 아래층이 틱을 번갈아 다시 그린다 (R17 성능).
	# 지금 층은 대원 움직임·불꽃이 부드럽게 보이도록 매 프레임
	# 이웃 층의 색 겹(ghost_mode 4 — 사람·불·연기)은 지금 층 색 겹처럼 매 프레임 (2026-12-22 사용자: 두 개 층 보기에서 다른 층 대원에
	# 잔상이 남고 노란 테두리가 몸과 어긋났다 — 색 겹이 바탕처럼 가끔만 다시 그려졌다)
	if depth > 0 and sim != null and ghost_mode != 5 and ghost_mode != 4:
		# 다른 층 사람 테두리는 매 프레임 (걷는 동작·위치가 끊기지 않게, 2026-11-12) — 사람 몇 명뿐이라 가볍다
		if (ghost or people_outline) and _ghost_units:
			_ghost_units.queue_redraw()
		var tick := sim.clock.tick
		if tick == _drawn_tick or (tick % 2 != depth % 2 and _drawn_tick >= 0 and tick - _drawn_tick < 2):
			return
		# 느린 PC에서는 프레임마다 틱이 바뀌어 매 프레임 다시 그렸다 → 실제 시간 간격도 지킨다 (2026-12-08 성능)
		if _drawn_tick >= 0 and Time.get_ticks_msec() - _drawn_ms < stack.params.neighbor_redraw_ms:
			return
		# 사람을 그리지 않는 겹(흑백 바탕·벽 선)만 바뀔 때까지 둔다 — 사람을 그리는 겹은 예전처럼 간격마다
		if (skip_live or ghost) and not _base_due():
			return
		_drawn_tick = tick
		_drawn_ms = Time.get_ticks_msec()
	elif depth == 0 and skip_live and ghost_mode == 0 and not ghost and sim != null and not _outside():
		# 지금 층의 흑백 바탕(사람·불·연기는 색 겹이 매 프레임 따로 그린다)은 벽·문·가구뿐이라 틱이 바뀔 때만, 그리고
		# 실제 시간 간격(base_redraw_ms)을 두고 (2026-12-08 성능 — 15층 내부 화면에서 매 프레임 16~22ms를 썼다).
		# 층 배치·설정이 바뀌면 refresh()·setter 가 바로 다시 그린다
		if sim.clock.tick == _drawn_tick or (_drawn_tick >= 0 and Time.get_ticks_msec() - _drawn_ms < stack.params.base_redraw_ms):
			return
		if not _base_due():
			return
		_drawn_tick = sim.clock.tick
		_drawn_ms = Time.get_ticks_msec()
	queue_redraw()


## 흑백 바탕(벽·문·가구·바닥 색)이 실제로 바뀌었을 때만 다시 그린다 (2026-12-22 사용자: 내부 화면이 뚝뚝 끊긴다 —
## 바탕 한 번에 약 50ms인데 바뀐 것이 없어도 0.3초마다 다시 그렸다). 바탕이 읽는 것: 이 층 칸의 시야·불 상태·본 그을음,
## 문·창 열림·깨짐, 문 작업 진행 막대, 정보 안개 켜짐. 열화상은 온도를 그리므로 예전처럼 간격마다.
## 또 한 프레임에 무거운 바탕은 하나만, 시뮬레이션 틱이 든 프레임은 피한다 (base_spread_max_ms 를 넘게 밀리면 그냥 그린다)
var _base_sig := -1
var _base_wait_ms := -1
static var _heavy_frame := -1
static var _heavy_tick := -1
static var _last_seen_tick := -1
static var _tick_frame := -1


func _base_due() -> bool:
	var frame := Engine.get_process_frames()
	# 이번 프레임에 틱이 바뀌었는가 (모든 층이 같은 값을 본다)
	if sim.clock.tick != _last_seen_tick:
		_last_seen_tick = sim.clock.tick
		_tick_frame = frame
	if not thermal:
		var sig := _base_signature()
		if sig == _base_sig:
			return false
		var now := Time.get_ticks_msec()
		if _base_wait_ms < 0:
			_base_wait_ms = now
		var late := now - _base_wait_ms >= stack.params.base_spread_max_ms
		if not late and (_heavy_frame == frame or _tick_frame == frame):
			return false
		_base_sig = sig
		_base_wait_ms = -1
	_heavy_frame = frame
	return true


## 바탕이 읽는 상태의 지문 (C++ 배열 hash — 칸 수천 개도 마이크로초)
func _base_signature() -> int:
	var b := sim.building
	var n := b.width * b.height
	var start := sim.fire.grid.index(level, 0, 0)
	var p := sim.perception
	var parts := [level, p.enabled, hash(sim.fire.grid.state.slice(start, start + n))]
	if p.enabled:
		parts.append(hash(p.visible_now.slice(start, start + n)))
		parts.append(hash(p.seen_burnt.slice(start, start + n)))
	var doors := PackedInt32Array()
	for o in sim.fire.openings:
		if o.level == level:
			doors.append(int(o.is_open) + int(o.broken) * 2 + int(o.locked) * 4 + int(o.forced) * 8)
	parts.append(hash(doors))
	for t in sim.doors.tasks:
		parts.append(roundi(float(t.progress) / maxf(0.001, float(t.required)) * 20.0))
	# 글자·표시: 면 확인(A면 ✓), 방 이름 색(소리 들린 방·보고된 방), 대기 장소, 떨어진 간판, 불빛 보이는 창
	var survey := sim.command.survey
	for face: String in sim.building.faces:
		parts.append(survey.face_seen(face))
	parts.append(hash(sim.rescue.heard_rooms.keys()))
	parts.append(hash(survey.reported_rooms.keys()))
	parts.append(hash(sim.command.resources.staging_rects()))
	parts.append(hash(sim.falls.sign_fallen.keys()))
	var lit := PackedInt32Array()
	for o in survey.lit_windows():
		lit.append(o.index)
	parts.append(hash(lit))
	return hash(parts)


## 층 배치가 바뀌었다 — 아래층도 바로 다시 그린다
func refresh() -> void:
	_drawn_tick = -1
	_base_sig = -1
	queue_redraw()


## 열화상 모드 (2026-12-09 사용자: 사람도 지금 그림으로): 그 동안 SpriteArt 그림을 열화상 색 표식으로 그리고 층 그림에 셰이더를 씌운다
func _draw() -> void:
	# 열화상을 끄면 원래 셰이더(IsoView 의 흑백·구멍 셰이더)로 되돌린다 — 2026-12-11: 전에는 null 로 지워 이웃 층 흑백이 사라졌다
	if thermal != _thermal_on:
		if thermal:
			_base_material = material
			material = _thermal_material()
		else:
			material = _base_material
		_thermal_on = thermal
	SpriteArt.thermal_heat = THERMAL_PERSON_HEAT if thermal else -1.0
	_draw_layer()
	SpriteArt.thermal_heat = -1.0


static var _thermal_mat: ShaderMaterial
## 열화상을 켜기 전의 셰이더 (끄면 되돌린다)
var _base_material: Material
var _thermal_on := false


static func _thermal_material() -> ShaderMaterial:
	if _thermal_mat == null:
		_thermal_mat = ShaderMaterial.new()
		_thermal_mat.shader = load("res://shaders/thermal_people.gdshader")
		var tex := GradientTexture1D.new()
		tex.gradient = FireView.thermal_gradient()
		_thermal_mat.set_shader_parameter("palette", tex)
	return _thermal_mat


func _draw_layer() -> void:
	if sim == null:
		return
	if _mark_select:
		_mark_select.queue_redraw()
		_mark_occluded.queue_redraw()
	if ghost_mode != 4 and (not _smoky.is_empty() or not _smoke_hulls.is_empty()):
		_smoky.clear()
		_smoke_hulls.clear()
		_smoke_outline.queue_redraw()
	if ghost_mode == 4:
		_draw_live_only()
		return
	# 바깥 땅 겹 (ghost_mode 5): 아래로 보이는 땅 층(흑백 바탕) 위에 차량·바깥 사람만 원래 색으로
	if ghost_mode == 5:
		_draw_outdoor_people()
		return
	if people_outline and _ghost_units:
		_ghost_units.queue_redraw()
	if ghost:
		_draw_ghost()
		return
	var b := sim.building
	var alpha := sim.clock.alpha()
	_prof_start()
	_lit = sim.command.survey.lit_windows()
	if _outside():
		_update_fire_rooms()
	_mask_now = _draw_mask()
	_prof_mark("준비")
	_draw_ground()
	_prof_mark("땅")
	_draw_ground_shadows()
	if not skip_live:
		_draw_vehicle_shadows(alpha)
	_draw_slab_edges()
	_prof_mark("그림자")
	if stub_below and depth > 0 and not _outside():
		_draw_stub_below()
	if not _outside() and depth == 0:
		_draw_room_labels()
	if level == _first_level:
		if depth == 0:
			_draw_face_labels()
		_draw_staging()
		SurroundDraw.draw_zones(_ci, proj, sim.building)
		_draw_fallen_signs()
		if depth == 0 and not skip_live:
			ZoneDraw.draw_ground(_ci, sim.zones, func(p: Vector2) -> Vector2: return proj.to_screen(p, 0.03), 14)
	if not skip_live:
		_draw_route_lines(alpha)
	_prof_mark("구역·경로")
	# 대원·차량을 대각선(x + y) 깊이별로 모아 벽·가구와 함께 뒤에서 앞으로 그린다
	var buckets := {}
	for ff in sim.units.firefighters:
		if ff.level == level and not ff.aboard:
			if not _bucket_door_worker(buckets, ff, alpha):
				_bucket_person(buckets, _shown_pos(ff, alpha), ff, alpha)
	if level == _first_level:
		for v in sim.units.vehicles:
			if not v.away:
				_bucket(buckets, v.prev_pos.lerp(v.pos, alpha), v)
	for victim in sim.rescue.victims:
		if victim.discovered and victim.level == level:
			_bucket(buckets, _victim_shown_pos(victim, alpha), victim)
	var commander := sim.command.commander
	if commander.level == level and not commander.aboard:
		_bucket_person(buckets, UnitsView.display_pos(commander, alpha), commander, alpha)
	if level == _first_level:
		for w in sim.command.survey.witnesses:
			if w.present(sim.clock.tick):
				_bucket(buckets, w.pos, w)
		# 구경꾼 (그림만 — 통제선 밖 보도, 2026-12-18)
		var crowd := _onlookers()
		for i in crowd.size():
			_bucket(buckets, crowd[i].pos, {"onlooker": i})
		# 운전원 (소화전 점령·급수 연결 중에만 차에서 내려 있다)
		for v in sim.units.vehicles:
			var dl := _driver_layout(v)
			for who: String in ["driver", "other"]:
				if dl.has(who):
					_bucket(buckets, dl[who].pos, {"driver": v.id, "who": who})
	# 송풍기: 사람·차와 같은 깊이 순서로 (든 사람 사이에 보이게 — 2026-12-08)
	for f: VentSystem.Fan in sim.vent.fans:
		if f.level == level and not f.state in ["fetch", "load"]:
			_bucket(buckets, sim.vent.carried_pos(f), {"fan": f.uid})
	# 건물 둘레 집·담장 조각: 사람·차와 같은 대각선 순서로 (그 대각선의 맨 뒤에)
	if level == _first_level:
		for ch: Dictionary in _surround_chunks():
			var cd: int = ch.d
			if not buckets.has(cd):
				buckets[cd] = []
			buckets[cd].append([1.0e9, ch])
		# 도시 배경 가로수·가로등 중 지도 땅에 잎이 걸치는 것도 같은 순서로 (2026-12-13)
		if _outside():
			for ch: Dictionary in _city_edge_chunks():
				var ed: int = ch.d
				if not buckets.has(ed):
					buckets[ed] = []
				buckets[ed].append([1.0e9, ch])
	# 그릴 물체가 있는 칸만 대각선마다 x 오름차순으로 (빈 바닥 칸은 그릴 것이 없다)
	_prof_mark("깊이 모으기")
	var objects := _object_cells()
	var extra := _dynamic_object_cells()
	_prof_mark("물체 칸")
	# 돌린 외부 화면: 칸을 돌린 대각선으로 다시 묶는다 (기본 방향은 예전 그대로 — 매 프레임 배열을 만들지 않는다)
	var turned := {} if proj.turn == 0 else _turned_cells(objects, extra)
	var diags: Array = range(0, b.width + b.height - 1)
	if proj.turn != 0:
		var ks := {}
		for k in turned:
			ks[k] = true
		for k in buckets:
			ks[k] = true
		diags = ks.keys()
		diags.sort()
	# 외부 화면은 앞 바깥벽·바깥 칸만 그린다 (_draw_mask). 앞 바깥벽 칸끼리는 화면에서 겹치지 않으므로 벽 텍스처를 모아 두었다가
	# 바깥 칸 물체(소화전 등)·사람·차를 그리기 직전에만 한 번에 (그 물체가 벽 앞에 서도 순서가 맞는다)
	_defer_tex = _outside()
	# 화면 밖 건너뛰기 (2026-12-20 성능): 외부 화면은 매 프레임 다시 그리므로 카메라에 들어오지 않는 칸 물체는 그리지 않는다.
	# (흑백 바탕·이웃 층처럼 가끔만 다시 그리는 겹은 화면을 옮겨도 다시 그리지 않으므로 건너뛰지 않는다)
	var view := _cull_rect() if _outside() and depth == 0 else Rect2()
	for d: int in diags:
		if proj.turn != 0:
			for c: Vector2i in turned.get(d, []):
				if not _mask_now.is_empty() and _mask_now[c.y * b.width + c.x] == 0:
					continue
				if view.size.x > 0.0 and not view.has_point(proj.to_screen(Vector2(c) + Vector2(0.5, 0.5))):
					continue
				if _defer_tex and not _tx_pts.is_empty() and b.cell(level, c.x, c.y) in BuildingData.OUTDOOR:
					_flush_tex()
				_draw_cell_objects(c.x, c.y)
		else:
			var xs: PackedInt32Array = objects.get(d, PackedInt32Array())
			if extra.has(d):
				var merged := {d: xs.duplicate()}
				for x: int in extra[d]:
					_add_object(merged, x, d - x)
				xs = merged[d]
			for x in xs:
				if not _mask_now.is_empty() and _mask_now[(d - x) * b.width + x] == 0:
					continue
				if view.size.x > 0.0 and not view.has_point(proj.to_screen(Vector2(x + 0.5, d - x + 0.5))):
					continue
				if _defer_tex and not _tx_pts.is_empty() and b.cell(level, x, d - x) in BuildingData.OUTDOOR:
					_flush_tex()
				_draw_cell_objects(x, d - x)
		if _defer_tex and buckets.has(d):
			_flush_tex()
		if buckets.has(d):
			var group: Array = buckets[d]
			group.sort_custom(func(a: Array, c: Array) -> bool: return a[0] < c[0])
			for item: Array in group:
				var mass: bool = item[1] is Dictionary and item[1].has("rect")
				var crowd_i: int = int(item[1].onlooker) if item[1] is Dictionary and item[1].has("onlooker") else -1
				if skip_live and not (item[1] is Witness or mass or crowd_i >= 0):
					continue
				if mass:
					SurroundDraw.draw_chunk(_ci, item[1])
				elif crowd_i >= 0:
					_draw_onlooker(crowd_i)
				elif item[1] is Dictionary:
					if not skip_live:
						if item[1].has("fan"):
							_draw_fan_body(int(item[1].fan))
						else:
							_draw_driver(item[1])
				elif item[1] == commander:
					_draw_commander(alpha)
				elif item[1] is Firefighter:
					if not skip_live:
						_draw_unit(item[1], alpha)
				elif item[1] is Victim:
					if not skip_live:
						_draw_victim(item[1])
				elif item[1] is Witness:
					_draw_witness(item[1])
				else:
					_draw_vehicle(item[1], alpha)
	_defer_tex = false
	_flush_tex()
	_prof_mark("물체·사람·차")
	if _outside():
		# 외관이 실내(연기층 포함)를 가린다. 연기는 창·문으로 나오는 것만
		_draw_shell()
	elif not thermal and not skip_live:
		_draw_smoke()
	_prof_mark("외관·연기")
	_draw_lanterns()
	if not skip_live:
		_draw_blasts()
	if not _outside():
		_draw_open_walls()
	if _glow:
		_glow.z_as_relative = true
		_glow.z_index = 0
		_glow.spots = _glow_spots if not thermal and not _outside() else []
		_glow.queue_redraw()
		_glow_spots = []
	# 물줄기는 색 겹(연기 위)에서 그린다 — 바탕에서 그리면 흑백이 되고 연기에 묻힌다 (2026-11-12)
	if not skip_live:
		_draw_sprays(alpha)
	_draw_monitors_and_fans()
	for e in sim.rekindle.spotted_cells():
		if e.z == level and not _outside():
			var ep := proj.to_screen(Vector2(e.x, e.y) + Vector2(0.5, 0.5), 0.05)
			_ci.draw_circle(ep, 4.0, PlanStyle.EMBER)
			_ci.draw_arc(ep, 7.0, 0.0, TAU, 16, PlanStyle.EMBER, 1.5)
	if level == _first_level and depth == 0:
		_draw_staging_label()
		SurroundDraw.draw_zone_labels(_ci, proj, sim.building)
		ZoneDraw.draw_marks(_ci, sim.zones, func(p: Vector2) -> Vector2: return proj.to_screen(p, 0.03), 14, sim.clock.tick)
	_prof_mark("나머지")


## 성능 재기 (2026-12-18): prof_on 이면 _draw_layer 부분별 시간(µs)을 prof 에 더한다 — F12 성능 창·점검 스크립트가 읽는다
static var prof_on := false
static var prof: Dictionary = {}
var _prof_t := 0


func _prof_start() -> void:
	if prof_on:
		_prof_t = Time.get_ticks_usec()
		var who := "회:%s" % name
		prof[who] = int(prof.get(who, 0)) + 1


func _prof_mark(part: String) -> void:
	if not prof_on:
		return
	var now := Time.get_ticks_usec()
	prof[part] = int(prof.get(part, 0)) + now - _prof_t
	_prof_t = now


## 그릴 칸 표 (R17 성능): 가려져 화면에 나오지 않는 칸은 0. 빈 배열이면 모두 그린다.
##   외부 보기: 1층 실내는 외관(남·동 외벽과 위층·지붕)에 가려진다 → 바깥 칸과 바깥에 닿은 외벽 칸만
##   단면의 아래층: 바로 위층 바닥판에 가려진다 → 위층 바닥 밖으로 보이는 앞쪽 띠와 계단 구멍 아래만.
##     아래층 칸은 화면에서 위층 칸 (x+s, y+s)에 겹친다 (s = 0 ~ 층 높이/칸 세로 — 물체가 높을수록 s가 작다).
##     그 범위의 위층 칸이 하나라도 바닥이 아니면(밖·계단 구멍) 보인다고 본다 (넉넉하게)
func _draw_mask() -> PackedByteArray:
	var key := ""
	if _outside():
		key = "ext:%d:%d" % [level, proj.turn]
	elif upper_level >= 0 and depth > 0 and depth < ABOVE_DEPTH and not stack.staggered():
		# (제자리 쌓기만 — 층 분리에서는 층끼리 가리지 않는다) 아래로 보이는 층만: 위층 바닥에 가려지는 칸을 뺀다. 지금 층(depth 0)은 위층이 턱·점선뿐이라 다 그린다
		# (지금 층도 계단 디딤판 때문에 upper_level 을 가진다, 2026-11-12)
		key = "%d:%d" % [level, upper_level]
	else:
		return PackedByteArray()
	if _masks.has(key):
		return _masks[key]
	var b := sim.building
	var w := b.width
	var mask := PackedByteArray()
	mask.resize(w * b.height)
	if _outside():
		for y in b.height:
			for x in w:
				var t := b.cell(level, x, y)
				var keep := t in BuildingData.OUTDOOR
				if not keep and t in FloorStack.WALL_CELLS:
					# 보는 쪽으로 바깥에 닿은 외벽만 — 뒤쪽 외벽은 건물 뒤에 가려진다 (화면 방향마다)
					for f in _front_faces():
						var n: Vector2 = FACE_NORMAL[f]
						if b.cell(level, x + int(n.x), y + int(n.y)) in BuildingData.OUTDOOR:
							keep = true
				mask[y * w + x] = 1 if keep else 0
	else:
		var holes := {}
		for c: Vector2i in stack.stair_links_between(level, upper_level):
			holes[c] = true
		var reach := ceili(stack.params.floor_height_px / (2.0 * IsoProjection.HALF_H))
		for y in b.height:
			for x in w:
				var vis := false
				for k in reach + 1:
					for o: Vector2i in [Vector2i(k, k), Vector2i(k + 1, k), Vector2i(k, k + 1)]:
						var u := Vector2i(x + o.x, y + o.y)
						if not b.cell(upper_level, u.x, u.y) in BuildingData.STRUCTURE or holes.has(u):
							vis = true
							break
					if vis:
						break
				mask[y * w + x] = 1 if vis else 0
	_masks[key] = mask
	return mask


## 차량(긴 상자) 옆에 선 사람의 그리기 순서 보정 (2026-11-15, 하차 동작): 차 가운데의 깊이(x + y)만으로 견주면
## 운전석 문 옆처럼 차 앞쪽·뒤편에 선 사람이 차 위에 그려진다. 차체에서 가장 가까운 점을 기준으로 뒤(북서)·앞(남동)을 가려,
## 깊이 순서가 그와 어긋나면 [차 가운데 자리, -1(차보다 먼저 그린다) 또는 +1(나중에)]을 돌려준다. 어긋나지 않으면 빈 배열
func _vehicle_side(p: Vector2, alpha: float) -> Array:
	if level != _first_level:
		return []
	for v in sim.units.vehicles:
		if v.away:
			continue
		var vp := v.prev_pos.lerp(v.pos, alpha)
		if p.distance_to(vp) > v.length_cells * 0.5 + 2.0:
			continue
		var n := proj.view_vec(p - v.closest_body_point(p, vp))
		var side := n.x + n.y
		var ahead := proj.depth(p) - proj.depth(vp)
		if side < -0.01 and ahead >= 0.0:
			return [vp, -1.0]
		if side > 0.01 and ahead <= 0.0:
			return [vp, 1.0]
	return []


## 사람의 그리기 깊이 (x + y) — 차량 옆이면 차의 앞·뒤에 맞춘다
func _person_depth(p: Vector2, alpha: float) -> float:
	var fix := _vehicle_side(p, alpha)
	if fix.is_empty():
		return proj.depth(p)
	var vp: Vector2 = fix[0]
	return proj.depth(vp) + 0.01 * float(fix[1])


## 문·창 앞에서 작업하는 대원 (확인·개방·파괴·창 깨기): 화면 쪽(문 밖)에 서 있으면 그 문과 바로 옆 벽 칸까지 그린 다음에 그린다
## (2026-12-22 사용자: 문을 열 때 사람이 문 밖에 있는데 문 안에 있는 것처럼 옆 벽에 가려졌다 — 벽에 바짝 붙어 서는 자리가
## 옆 벽 칸보다 한 대각선 뒤였다). 벽 너머(화면 반대쪽)에 선 사람은 그대로. 넣었으면 true
func _bucket_door_worker(buckets: Dictionary, ff: Firefighter, alpha: float) -> bool:
	if sim.doors.tasks.is_empty() and sim.cards.checking_door(ff.crew_id) == null:
		return false
	var crew := sim.units.get_crew(ff.crew_id)
	if crew == null:
		return false
	var dt := sim.doors.task_of_crew(crew.id)
	var door: Opening = dt.opening if dt != null else sim.cards.checking_door(crew.id)
	if door == null or door.cells.is_empty() or door.level != level:
		return false
	var p := _shown_pos(ff, alpha)
	var center := door_center(door)
	if p.distance_to(center) > 3.5 or proj.depth(p) <= proj.depth(center):
		return false
	var dd := -1
	for c: Vector2i in door.cells:
		dd = maxi(dd, c.x + c.y)
	var d := maxi(_diag(p), dd + 1)
	if not _mask_now.is_empty() and sim.building.in_bounds(floori(p.x), floori(p.y)) \
			and _mask_now[floori(p.y) * sim.building.width + floori(p.x)] == 0:
		return true
	if not buckets.has(d):
		buckets[d] = []
	buckets[d].append([proj.depth(p) + 1000.0, ff])
	return true


## 사람을 깊이 묶음에 넣는다 — 차량 옆이면 그 차와 같은 묶음의 바로 앞·뒤 순서로
func _bucket_person(buckets: Dictionary, p: Vector2, obj: Object, alpha: float) -> void:
	var fix := _vehicle_side(p, alpha)
	if fix.is_empty():
		_bucket(buckets, p, obj)
		return
	if not _mask_now.is_empty() and sim.building.in_bounds(floori(p.x), floori(p.y)) \
			and _mask_now[floori(p.y) * sim.building.width + floori(p.x)] == 0:
		return
	var vp: Vector2 = fix[0]
	var d := _diag(vp)
	if not buckets.has(d):
		buckets[d] = []
	buckets[d].append([proj.depth(vp) + 0.01 * float(fix[1]), obj])


func _bucket(buckets: Dictionary, p: Vector2, obj: Variant) -> void:
	if not _mask_now.is_empty() and sim.building.in_bounds(floori(p.x), floori(p.y)) \
			and _mask_now[floori(p.y) * sim.building.width + floori(p.x)] == 0:
		return
	var d := _diag(p)
	if not buckets.has(d):
		buckets[d] = []
	buckets[d].append([proj.depth(p), obj])


## 건물 둘레 상자 조각 (화면 방향·외부 여부가 바뀔 때만 다시 만든다)
func _surround_chunks() -> Array:
	if sim.building.surroundings.is_empty():
		return []
	var key := "%d:%d" % [proj.turn, 1 if _outside() else 0]
	if key != _sur_key:
		_sur_key = key
		_sur_chunks = SurroundDraw.chunks(sim.building, proj, _outside(), _night)
	return _sur_chunks


## 도시 배경(CityMassView.site_edge_props)의 가로수·가로등을 둘레 집 조각과 같은 꼴 {rect, mesh, props, d} 로 (2026-12-13 —
## 배경이 지도보다 아래라 지도 바깥 보도의 나무 잎이 지도 땅에 덮였다). 배경이 다시 만들어지거나 화면을 돌리면 새로 만든다
func _city_edge_chunks() -> Array:
	if city == null or not is_instance_valid(city) or not city.edge_in_site or city.site_edge_props.is_empty() or not PropArt.ready():
		return []
	if is_same(city.site_edge_props, _edge_src) and proj.turn == _edge_turn:
		return _edge_chunks
	_edge_src = city.site_edge_props
	_edge_turn = proj.turn
	_edge_chunks = []
	var b := sim.building
	for pr: Dictionary in city.site_edge_props:
		var at: Vector2 = pr.at
		var pm := {"pts": PackedVector2Array(), "uvs": PackedVector2Array(), "cols": PackedColorArray(), "idx": PackedInt32Array()}
		city.add_prop_to(pm, pr)
		# 기본 방향은 그리는 대각선이 0 ~ 끝 번호뿐이다 — 지도 밖 소품은 가까운 끝 대각선에
		var d := clampi(floori(at.x) + floori(at.y), 0, b.width + b.height - 2) if proj.turn == 0 else _diag(at)
		_edge_chunks.append({"rect": Rect2(at, Vector2.ONE), "mesh": SurroundDraw.Tris.new(), "props": pm, "d": d})
	return _edge_chunks


## 그리기 대각선 번호 (화면 방향으로 돌린 칸 좌표의 x + y — 외부 화면 돌리기, 2026-12-11)
func _diag(p: Vector2) -> int:
	var q := proj.view_cell(p)
	return floori(q.x) + floori(q.y)


## 돌린 화면에서 물체 칸을 대각선별로 다시 묶는다: {대각선: [칸, …] (돌린 x 오름차순)}
func _turned_cells(objects: Dictionary, extra: Dictionary) -> Dictionary:
	var out := {}
	for src: Dictionary in [objects, extra]:
		for d: int in src:
			for x: int in src[d]:
				var c := Vector2i(x, d - x)
				var k := _diag(Vector2(c) + Vector2(0.5, 0.5))
				if not out.has(k):
					out[k] = []
				out[k].append(c)
	for k: int in out:
		(out[k] as Array).sort_custom(func(a: Vector2i, c: Vector2i) -> bool:
			return proj.view_cell(Vector2(a)).x < proj.view_cell(Vector2(c)).x)
	return out


# --- 바닥 ---

func _draw_ground() -> void:
	_update_ground_colors()
	if thermal or DisplaySettings.low_spec or not _ground_groups.has(level):
		RenderingServer.canvas_item_add_triangle_array(_ci.get_canvas_item(), _ground_indices[level], _ground_points[level], _ground_colors)
	else:
		# 바깥 땅은 종류마다 무늬를 곱해 한 번씩 (2026-12-12 — 차도·마당·보도, 실내 바닥은 무늬 없이)
		var groups: Dictionary = _ground_groups[level]
		for kind: String in groups:
			var idx: PackedInt32Array = groups[kind]
			if idx.is_empty():
				continue
			var tex := GroundTexture.texture(kind) if kind != "plain" else null
			if tex == null:
				RenderingServer.canvas_item_add_triangle_array(_ci.get_canvas_item(), idx, _ground_points[level], _ground_colors)
			else:
				RenderingServer.canvas_item_add_triangle_array(_ci.get_canvas_item(), idx, _ground_points[level], _ground_colors,
					_ground_uvs[level], PackedInt32Array(), PackedFloat32Array(), tex.get_rid())
	if not thermal and not _stair_colors.is_empty():
		_ci.draw_multiline_colors(_stair_points[level], _stair_colors, 1.0)
	if not thermal:
		_draw_grid_lines()
		_draw_lane_line()


## 바닥 색을 다시 계산한다 (틱·층·열화상·정보 안개 켜짐이 바뀌었을 때만).
## 정보 안개는 원래 바닥 위에 반투명 마름모를 한 번 더 그리던 것을, 불투명한 바닥 색에 미리 섞어 같은 색을 낸다.
## 계단선도 안개에 덮이던 색이 그대로 나오도록 같은 비율로 섞는다.
func _update_ground_colors() -> void:
	# 외부 화면의 땅(바깥 칸·외벽)은 거의 바뀌지 않으므로 1초(10틱)마다만 다시 계산한다 (2026-12-08 성능 — 72×72 지도에서 틱마다 약 9ms)
	var tick_key := sim.clock.tick / 10 if _outside() else sim.clock.tick
	var key := [tick_key, level, thermal, sim.perception.enabled, sim.plan.known, lower_level, _outside()]
	if key == _ground_key:
		return
	_ground_key = key
	# 내부 화면(층 분리): 바깥 땅은 어둡게 — 건물 안에 집중 (2026-11-14). 외부 화면에서는 그대로
	var outdoor_darken := stack.params.split_outdoor_darken if stack.staggered() and not _outside() else 0.0
	var b := sim.building
	var cells: PackedInt32Array = _ground_cells[level]
	var types: PackedByteArray = _ground_types[level]
	_ground_colors.resize(cells.size() * 4)
	var fog_of := {}
	# 칸마다 함수를 여러 번 부르면 느리므로 시야·그을음 배열을 직접 읽는다 (_fog_alpha·_cell_burnt와 같은 판정)
	var p := sim.perception
	var grid := sim.fire.grid
	var start := grid.index(level, 0, 0)
	var floor_dark: Color = skin.color("floor").darkened(0.3)
	# 아래층 계단이 이 층 바닥까지 올라오는 곳은 바닥을 뚫는다 (계단실)
	var holes := {}
	if lower_level >= 0:
		for c: Vector2i in stack.stair_links_between(lower_level, level):
			holes[c.y * b.width + c.x] = true
	for n in cells.size():
		var k := cells[n]
		var t := types[n]
		var structure := t == BuildingData.Cell.WALL or t == BuildingData.Cell.WINDOW
		if structure:
			@warning_ignore("integer_division")
			var wk := stack.wall_kind(level, k % b.width, k / b.width, _outside())
			if wk == FloorStack.Wall.HALF or wk == FloorStack.Wall.OPEN:
				structure = false
		var color: Color
		if thermal:
			@warning_ignore("integer_division")
			color = _thermal_ground_color(k % b.width, k / b.width)
		else:
			var i := start + k
			var outdoor := t in BuildingData.OUTDOOR
			var vis := not p.enabled or outdoor or p.visible_now[i] == 1
			var seen := vis or p.seen_tick[i] >= 0
			color = floor_dark if structure else _ground_base(t)
			var burnt := grid.state[i] == FuelGrid.State.BURNT if vis else (seen and p.seen_burnt[i] == 1)
			# 그을린 칸 (탄 칸은 가구 높이가 0이 되므로 _furniture_height 조건은 늘 참)
			if burnt:
				color = color.lerp(FireView.CHAR_COLOR, 0.8)
			if outdoor and outdoor_darken > 0.0:
				color = color.darkened(outdoor_darken)
			# 벽 바닥도 모르는 곳이면 덮는다 (외벽은 밖에서 보이므로 그대로)
			@warning_ignore("integer_division")
			var hidden_wall := structure and p.enabled and not sim.plan.structure_seen(level, k % b.width, k / b.width)
			# 2026-11-12: 구조는 늘 보인다. 본 적 있지만 지금 안 보이는 칸은 색만 조금 빼고,
			# 본 적 없는 칸은 색을 더 빼고 어둡게 (안의 것은 _draw_cell_objects가 숨긴다)
			if not structure and not vis:
				var gray := color.get_luminance()
				var dark := MEMORY_DARKEN if seen else UNKNOWN_DARKEN
				color = color.lerp(Color(gray, gray, gray), MEMORY_DESATURATE if seen else UNKNOWN_DESATURATE).darkened(dark)
				fog_of[k] = dark
		if holes.has(k):
			color = Color(0, 0, 0, 0)
		for j in 4:
			_ground_colors[n * 4 + j] = color
	var stairs: PackedInt32Array = _stair_cells[level]
	_stair_colors.resize(stairs.size() * 4)
	for n in stairs.size():
		var fog: float = fog_of.get(stairs[n], 0.0)
		var line := PlanStyle.STAIR_LINE.lerp(FOG_COLOR, fog)
		line.a = 0.0 if holes.has(stairs[n]) else PlanStyle.STAIR_LINE.a
		for k in 4:
			_stair_colors[n * 4 + k] = line


## 열화상 화면의 바닥 색 (열화상 모드에서만 쓰므로 느린 판정 함수를 그대로 쓴다)
func _thermal_ground_color(x: int, y: int) -> Color:
	var t := sim.building.cell(level, x, y)
	var t_amb := sim.fire.config.value("ambient_temp_c")
	if t == BuildingData.Cell.WALL or t == BuildingData.Cell.WINDOW:
		return THERMAL_STRUCTURE
	if t in BuildingData.OUTDOOR:
		return FireView.thermal_color(t_amb, t_amb)
	if sim.perception.is_thermal_visible(level, x, y):
		return FireView.thermal_color(_cell_temperature(x, y), t_amb)
	return THERMAL_UNKNOWN


# --- 미리 그려 넣는 그림자·음영 (입체감 1단계, 2026-11-22) ---
# 실시간 광원·그림자가 아니다: 바닥 바로 위에 반투명한 어두운 도형을 그린다 (ShadowDraw, data/ui/shadow_style.json).
# 호스·구역·이름·불·연기·선택 고리보다 먼저 그려 그 아래에 깔린다. 열화상 화면에는 그리지 않는다.

## 건물 땅 그림자·벽 아래 띠(한 번 만들어 둔 묶음)와 가구 그림자
func _draw_ground_shadows() -> void:
	if thermal or not ShadowDraw.on():
		return
	var key := "%d:%d" % [level, 1 if _outside() else 0]
	if not _shade_static.has(key):
		_shade_static[key] = _build_static_shade()
	var s: Dictionary = _shade_static[key]
	if not (s.indices as PackedInt32Array).is_empty():
		RenderingServer.canvas_item_add_triangle_array(_ci.get_canvas_item(), s.indices, s.points, s.colors)
	_draw_furniture_shadows()


## 사각형 하나를 묶음에 넣는다 (칸 좌표 4점, 점마다 진하기)
func _shade_quad(s: Dictionary, quad: PackedVector2Array, col: Color, alphas: Array) -> void:
	var points: PackedVector2Array = s.points
	var colors: PackedColorArray = s.colors
	var indices: PackedInt32Array = s.indices
	var at := points.size()
	for k in 4:
		points.append(proj.to_screen(quad[k], 0.0))
		colors.append(Color(col, col.a * float(alphas[k])))
	indices.append_array([at, at + 1, at + 2, at, at + 2, at + 3])
	s.points = points
	s.colors = colors
	s.indices = indices


## 움직이지 않는 음영: 건물이 땅에 드리우는 그림자(지상층)와 벽 아래 어두운 띠
func _build_static_shade() -> Dictionary:
	var s := {"points": PackedVector2Array(), "colors": PackedColorArray(), "indices": PackedInt32Array()}
	var b := sim.building
	var ext := _outside()
	var cast := ShadowDraw.cast_dir(proj)
	# 1) 건물 땅 그림자: 불난 건물(외부 보기는 외관 높이, 내부 화면은 잘린 벽 높이)과 이웃 건물(1층 높이)
	if level == _first_level:
		var sun := ShadowDraw.color("building_alpha", ShadowDraw.sun_scale(_night))
		var cut_m := ShadowDraw.num("interior_wall_m", CEILING_M)
		var masses: Array = [[Rect2(_shell_fp), _shell_top if ext else cut_m]]
		for i in range(1, b.structures.size()):
			masses.append([Rect2(b.structures[i].rect), cut_m])
		masses.append_array(SurroundDraw.shadow_masses(b, proj, ext))
		for m: Array in masses:
			var off := ShadowDraw.cast_offset(proj, float(m[1]), b.cell_size_m, "building_max_m")
			for quad in ShadowDraw.sweep_quads(ShadowDraw.rect_points(m[0]), off):
				_shade_quad(s, quad, sun, [1.0, 1.0, 1.0, 1.0])
	# 2) 벽 아래 띠: 벽 칸마다 그려지는 모양(칸 가득한 벽 / 얇은 실내 벽의 가로 막대·세로 팔)의 옆면 아래로
	var shadow_w := ShadowDraw.num("ao_shadow_m") / b.cell_size_m
	var lit_w := ShadowDraw.num("ao_lit_m") / b.cell_size_m
	var ao := ShadowDraw.num("ao_alpha")
	var lit_ratio := ShadowDraw.num("ao_lit_ratio")
	var t := clampf(stack.params.inner_wall_thick, 0.05, 1.0) * 0.5
	var bands: Array[Dictionary] = []
	for y in b.height:
		for x in b.width:
			var c := b.cell(level, x, y)
			if c != BuildingData.Cell.WALL and c != BuildingData.Cell.WINDOW:
				continue
			var kind := stack.wall_kind(level, x, y, ext)
			if kind == FloorStack.Wall.OPEN or kind == FloorStack.Wall.HIDDEN:
				continue
			if kind == FloorStack.Wall.HALF and c == BuildingData.Cell.WALL:
				# 얇은 실내 벽 (_thin_wall 과 같은 모양). 외부 보기에서는 외관에 가려 보이지 않는다
				if ext:
					continue
				var has := func(dx: int, dy: int) -> bool: return b.in_bounds(x + dx, y + dy) and b.cell(level, x + dx, y + dy) in FloorStack.WALL_CELLS
				var w: bool = has.call(-1, 0)
				var e: bool = has.call(1, 0)
				var n: bool = has.call(0, -1)
				var sth: bool = has.call(0, 1)
				var cx := x + 0.5
				var cy := y + 0.5
				var ns := ShadowDraw.NORTH | ShadowDraw.SOUTH
				var we := ShadowDraw.WEST | ShadowDraw.EAST
				if w:
					bands.append_array(ShadowDraw.box_bands(Rect2(x, cy - t, 0.5 - t, 2.0 * t), ns, cast, shadow_w, lit_w, ao, lit_ratio))
				if e:
					bands.append_array(ShadowDraw.box_bands(Rect2(cx + t, cy - t, 0.5 - t, 2.0 * t), ns, cast, shadow_w, lit_w, ao, lit_ratio))
				if n:
					bands.append_array(ShadowDraw.box_bands(Rect2(cx - t, y, 2.0 * t, 0.5 - t), we, cast, shadow_w, lit_w, ao, lit_ratio))
				if sth:
					bands.append_array(ShadowDraw.box_bands(Rect2(cx - t, cy + t, 2.0 * t, 0.5 - t), we, cast, shadow_w, lit_w, ao, lit_ratio))
				var mid := (0 if w else ShadowDraw.WEST) | (0 if e else ShadowDraw.EAST) | (0 if n else ShadowDraw.NORTH) | (0 if sth else ShadowDraw.SOUTH)
				bands.append_array(ShadowDraw.box_bands(Rect2(cx - t, cy - t, 2.0 * t, 2.0 * t), mid, cast, shadow_w, lit_w, ao, lit_ratio))
				continue
			var sides := 0
			for k in 4:
				var nb := Vector2i(x, y) + Vector2i(ShadowDraw.NORMALS[k])
				if _shade_ground_at(nb.x, nb.y, ext):
					sides |= ShadowDraw.SIDES[k]
			if sides != 0:
				bands.append_array(ShadowDraw.box_bands(Rect2(x, y, 1, 1), sides, cast, shadow_w, lit_w, ao, lit_ratio))
	var black := ShadowDraw.color("ao_alpha")
	black.a = 1.0
	for d in ShadowDraw.merge_bands(bands):
		var a := float(d.alpha)
		if d.has("fan"):
			_shade_quad(s, d.fan, black, [a, 0.0, 0.0, 0.0])
		else:
			_shade_quad(s, ShadowDraw.band_quad(d), black, [a, a, 0.0, 0.0])
	return s


## 벽 옆 칸에 띠를 그릴 바닥이 보이는가 (외부 보기에서는 바깥 땅만 — 실내는 외관에 가린다)
func _shade_ground_at(x: int, y: int, ext: bool) -> bool:
	var b := sim.building
	if not b.in_bounds(x, y):
		return false
	var c := b.cell(level, x, y)
	if c == BuildingData.Cell.VOID:
		return false
	if ext:
		return c in BuildingData.OUTDOOR
	if c in FloorStack.WALL_CELLS:
		# 얇은 실내 벽·없앤 앞벽 칸은 바닥이 보인다
		var kind := stack.wall_kind(level, x, y, false)
		return kind == FloorStack.Wall.HALF or kind == FloorStack.Wall.OPEN
	return true


## 가구 그림자: 확인한 방의 타지 않은 가구만 (모르는 방의 가구를 그림자로 알려 주지 않는다 — 기획안 9-1)
func _draw_furniture_shadows() -> void:
	var b := sim.building
	if not _furn_shadow.has(level):
		var list: Array[Dictionary] = []
		for item in b.furniture(level):
			var r: Rect2i = item.rect
			var h: float = FURNITURE_HEIGHTS.get(item.name, DEFAULT_FURNITURE_M)
			var off := ShadowDraw.cast_offset(proj, h, b.cell_size_m, "furniture_max_m")
			var pts := PackedVector2Array()
			for quad in ShadowDraw.sweep_quads(ShadowDraw.rect_points(Rect2(r)), off):
				for p in quad:
					pts.append(proj.to_screen(p, 0.0))
			list.append({"x": r.end.x - 1, "y": r.end.y - 1, "pts": pts})
		_furn_shadow[level] = list
	var key := [sim.clock.tick, level, sim.perception.enabled, _outside()]
	if key != _furn_shadow_key:
		_furn_shadow_key = key
		_furn_shadow_pts = PackedVector2Array()
		_furn_shadow_idx = PackedInt32Array()
		for f: Dictionary in _furn_shadow[level]:
			var x: int = f.x
			var y: int = f.y
			if not _mask_now.is_empty() and _mask_now[y * b.width + x] == 0:
				continue
			if not (b.cell(level, x, y) in BuildingData.OUTDOOR or sim.plan.structure_seen(level, x, y)) or _cell_burnt(x, y):
				continue
			var pts: PackedVector2Array = f.pts
			@warning_ignore("integer_division")
			for q in pts.size() / 4:
				var at := _furn_shadow_pts.size()
				_furn_shadow_pts.append_array(pts.slice(q * 4, q * 4 + 4))
				_furn_shadow_idx.append_array([at, at + 1, at + 2, at, at + 2, at + 3])
		_furn_shadow_cols.resize(_furn_shadow_pts.size())
		_furn_shadow_cols.fill(ShadowDraw.color("furniture_alpha"))
	if not _furn_shadow_idx.is_empty():
		RenderingServer.canvas_item_add_triangle_array(_ci.get_canvas_item(), _furn_shadow_idx, _furn_shadow_pts, _furn_shadow_cols)


## 차량이 땅에 드리우는 그림자 (지상층). 차량·사람·호스보다 먼저 그린다
func _draw_vehicle_shadows(alpha: float) -> void:
	if thermal or level != _first_level or not ShadowDraw.on():
		return
	var col := ShadowDraw.color("vehicle_alpha", ShadowDraw.sun_scale(_night))
	for v in sim.units.vehicles:
		if v.away:
			continue
		var center := v.prev_pos.lerp(v.pos, alpha)
		if not _mask_now.is_empty() and sim.building.in_bounds(floori(center.x), floori(center.y)) \
				and _mask_now[floori(center.y) * sim.building.width + floori(center.x)] == 0:
			continue
		var off := ShadowDraw.cast_offset(proj, minf(v.height_m, VEHICLE_CUT_M), sim.building.cell_size_m)
		ShadowDraw.fill_convex(_ci, _lift(ShadowDraw.sweep_hull(v.footprint(center), off), 0.0), col)


## 사람 발밑 그림자 (타원). 그림자 설정이 켜져 있으면 가장자리가 옅어지는 타원, 꺼져 있거나 열화상이면 예전의 또렷한 타원
func _contact_shadow(feet: Vector2, rx: float, ry: float, plain_alpha: float) -> void:
	if thermal or not ShadowDraw.on():
		_ci.draw_colored_polygon(_ellipse(feet, rx, ry), Color(0, 0, 0, plain_alpha))
		return
	var k := ShadowDraw.num("contact_scale", 1.0)
	ShadowDraw.soft_ellipse(_ci, feet, rx * k, ry * GROUND_RATIO * k, ShadowDraw.color("contact_alpha"))


## 대기1단계 장소: 차로 바닥에 점선 테두리와 이름
func _draw_staging() -> void:
	var rects := sim.command.resources.staging_rects()
	for r in rects:
		var corners := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
		for k in 4:
			_ci.draw_dashed_line(proj.to_screen(corners[k], 0.02), proj.to_screen(corners[(k + 1) % 4], 0.02), PlanStyle.STAGING_COLOR, 2.0, 8.0)



## 대기1단계 장소 이름: 차량에 가리지 않게 맨 위에 그린다
func _draw_staging_label() -> void:
	var rects := sim.command.resources.staging_rects()
	if not rects.is_empty():
		var p := proj.to_screen(Vector2(rects[0].position.x + 0.5, rects[0].end.y + 0.8), 0.02)
		_ci.draw_string(PlanStyle.font(), p, "대기1단계 장소 (%s)" % sim.command.resources.staging_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, PlanStyle.STAGING_COLOR.lightened(0.3))


func _draw_lane_line() -> void:
	if level != _first_level:
		return
	var rows := sim.building.road_rows(level)
	if rows.x < 0:
		return
	var y := (rows.x + rows.y + 1) * 0.5
	var x := 0
	while x < sim.building.width:
		_ci.draw_line(proj.to_screen(Vector2(x, y), 0.01), proj.to_screen(Vector2(x + 2, y), 0.01), PlanStyle.LANE_LINE, 2.0)
		x += 4


func _draw_grid_lines() -> void:
	var b := sim.building
	var line := Color(0, 0, 0, 0.06)
	for x in range(0, b.width + 1, 2):
		_ci.draw_line(proj.to_screen(Vector2(x, 0)), proj.to_screen(Vector2(x, b.height)), line, 1.0)
	for y in range(0, b.height + 1, 2):
		_ci.draw_line(proj.to_screen(Vector2(0, y)), proj.to_screen(Vector2(b.width, y)), line, 1.0)


func _draw_room_labels() -> void:
	if thermal:
		return
	var font := PlanStyle.font()
	for room in sim.building.rooms(level):
		if not _room_known(room.id):
			continue
		var r: Rect2i = room.rect
		var center := proj.to_screen(Vector2(r.position) + Vector2(r.size) * 0.5)
		_ci.draw_string(font, center + Vector2(-60, LABEL_FONT_SIZE * 0.35), room.name, HORIZONTAL_ALIGNMENT_CENTER, 120, LABEL_FONT_SIZE, PlanStyle.ROOM_LABEL)
		if _room_searched(room.id):
			_ci.draw_string(font, center + Vector2(-60, LABEL_FONT_SIZE * 1.6), "[검색 완료]", HORIZONTAL_ALIGNMENT_CENTER, 120, LABEL_FONT_SIZE, PlanStyle.SEARCHED)
		elif sim.rescue.heard_rooms.has(room.id):
			# 벽 너머로 사람 소리를 들은 방 — 위치는 모른다 (검색해야 찾는다, 2026-11-30)
			_ci.draw_string(font, center + Vector2(-90, LABEL_FONT_SIZE * 1.6), "[소리: 구조대상자 있음]", HORIZONTAL_ALIGNMENT_CENTER, 180, LABEL_FONT_SIZE, PlanStyle.REPORTED_ROOM)
		elif sim.command.survey.reported_rooms.has(room.id):
			_ci.draw_string(font, center + Vector2(-90, LABEL_FONT_SIZE * 1.6), "[제보: 구조대상자 가능]", HORIZONTAL_ALIGNMENT_CENTER, 180, LABEL_FONT_SIZE, PlanStyle.REPORTED_ROOM)


func _draw_face_labels() -> void:
	var fp: Rect2i = _footprint[level]
	var c := Vector2(fp.position) + Vector2(fp.size) * 0.5
	var gap := 2.0
	var anchors := {
		"south": Vector2(c.x, fp.end.y + gap),
		"north": Vector2(c.x, fp.position.y - gap),
		"west": Vector2(fp.position.x - gap, c.y),
		"east": Vector2(fp.end.x + gap, c.y),
	}
	for face: String in sim.building.faces:
		var side: String = sim.building.faces[face]
		if anchors.has(side):
			var p := proj.to_screen(anchors[side])
			var seen := sim.command.survey.face_seen(face)
			_ci.draw_string(PlanStyle.font(), p + Vector2(-50, 0), "%s면%s" % [face, " ✓" if seen else ""], HORIZONTAL_ALIGNMENT_CENTER, 100, FACE_FONT_SIZE, PlanStyle.FACE_LABEL)


func _draw_path(ff: Firefighter, alpha: float) -> void:
	if not ff.is_moving() or ff.level != level:
		return
	var points := PackedVector2Array([proj.to_screen(UnitsView.display_pos(ff, alpha), 0.02)])
	for wp in ff.path:
		if wp.z != level:
			break
		points.append(proj.to_screen(Vector2(wp.x + 0.5, wp.y + 0.5), 0.02))
	if points.size() >= 2:
		_ci.draw_polyline(points, PlanStyle.PATH_LINE, 1.5)


# --- 대각선 순서로 그리는 물체 ---

func _draw_cell_objects(x: int, y: int) -> void:
	var t := sim.building.cell(level, x, y)
	# 2026-11-12 사용자 결정: 구조(벽·문·창)는 늘 그린다. 본 적 없는 칸은 안의 것(가구·불꽃 등)만 숨긴다
	var contents_seen := t in BuildingData.OUTDOOR or sim.plan.structure_seen(level, x, y)
	match t:
		BuildingData.Cell.WALL:
			var wh := _wall_height(x, y)
			match stack.wall_kind(level, x, y, _outside()):
				FloorStack.Wall.GLASS:
					_wall_piece(x, y, 0.0, wh, _structure_color(skin.color("wall")), stack.params.front_wall_alpha, stack.params.front_wall_alpha, stack.params.wall_cap_alpha)
				FloorStack.Wall.OPEN:
					pass  # 인형집: 앞 바깥벽은 그리지 않는다 (문·창은 따로)
				FloorStack.Wall.HALF:
					# 실내 벽: 천장까지, 아래 진하게·위로 갈수록 옅게 + 흰 윗면 테두리, 두께는 바깥벽의 1/3 (2026-11-12 사용자 결정)
					# 문 옆 벽은 문 높이 아래만 그림에서 물린다 (문을 실제 폭으로 그리려고, 2026-11-30)
					var cut := _wall_cut(x, y)
					var wall_c := _structure_color(skin.color("wall"))
					if cut != Vector4.ZERO and wh > DOOR_TOP_M:
						_inner_wall(x, y, 0.0, DOOR_TOP_M, wall_c, cut)
						_inner_wall(x, y, DOOR_TOP_M, wh, wall_c)
					else:
						_inner_wall(x, y, 0.0, wh, wall_c, cut)
				_:
					var cut := _wall_cut(x, y)
					var wall_c := _wall_base()
					if cut == Vector4.ZERO:
						_block(x, y, 0.0, wh, wall_c, _cut_top(wh))
						_cell_facade(x, y, 0.0, wh)
					else:
						var low := minf(DOOR_TOP_M, wh)
						_box(Vector2(x + cut.x, y + cut.z), Vector2(x + 1 - cut.y, y + 1 - cut.w), 0.0, low, wall_c, wall_c, _cut_top(wh) if wh <= DOOR_TOP_M else wall_c)
						_cell_facade(x, y, 0.0, low, cut)
						if wh > DOOR_TOP_M:
							_block(x, y, DOOR_TOP_M, wh, wall_c, _cut_top(wh))
							_cell_facade(x, y, DOOR_TOP_M, wh)
			if sim.building.lift_doors.has(Vector3i(x, y, level)):
				_draw_lift_door(x, y)
		BuildingData.Cell.WINDOW:
			_draw_window(x, y)
		BuildingData.Cell.DOOR:
			_draw_door(x, y)
	if not contents_seen:
		return
	if level == _first_level and Vector2i(x, y) in sim.building.hydrants:
		if not draw_hydrant_sprite(_ci, proj, Vector2(x + 0.5, y + 0.5)):
			_box(Vector2(x + 0.3, y + 0.3), Vector2(x + 0.7, y + 0.7), 0.0, HYDRANT_M, PlanStyle.HYDRANT_COLOR, PlanStyle.HYDRANT_COLOR)
		var label := proj.to_screen(Vector2(x + 0.5, y + 0.5), HYDRANT_M + 0.4)
		_ci.draw_string(PlanStyle.font(), label + Vector2(-30, 0), "소화전", HORIZONTAL_ALIGNMENT_CENTER, 60, 13, PlanStyle.HYDRANT_COLOR.lightened(0.4))
	var b := sim.building
	if level == _first_level:
		for m in sim.falls.mats:
			if Vector2i(m.floor()) == Vector2i(x, y):
				_box(m - Vector2(1.2, 0.8), m + Vector2(1.2, 0.8), 0.0, 0.5, Color("fde047"), Color("facc15"))
				_ci.draw_string(PlanStyle.font(), proj.to_screen(m, 0.9) + Vector2(-50, 0), "공기안전매트", HORIZONTAL_ALIGNMENT_CENTER, 100, 13, Color("fef08a"))
		for z in sim.falls.zones:
			if Vector2i(z.center.floor()) == Vector2i(x, y):
				var pts := PackedVector2Array()
				for k in 25:
					var a := TAU * k / 24.0
					pts.append(proj.to_screen(z.center + Vector2(cos(a), sin(a)) * z.radius, 0.02))
				_ci.draw_polyline(pts, Color(0.95, 0.3, 0.3, 0.8), 2.0)
				_ci.draw_string(PlanStyle.font(), proj.to_screen(z.center, 0.1) + Vector2(-50, 0), "낙하물 위험", HORIZONTAL_ALIGNMENT_CENTER, 100, 13, Color(1, 0.6, 0.6))
	if b.has_standpipe() and ((level == _first_level and Vector2i(x, y) == b.fdc) or Vector3i(x, y, level) in b.outlets):
		var is_fdc := Vector2i(x, y) == b.fdc and level == _first_level
		var sc := PlanStyle.STANDPIPE_COLOR
		_box(Vector2(x + 0.2, y + 0.2), Vector2(x + 0.8, y + 0.8), 0.0, 0.8, sc, sc)
		var sl := proj.to_screen(Vector2(x + 0.5, y + 0.5), 1.2)
		var txt := "송수구%s" % (" (연결)" if sim.water.fdc_vehicle >= 0 else "") if is_fdc else "방수구"
		_ci.draw_string(PlanStyle.font(), sl + Vector2(-50, 0), txt, HORIZONTAL_ALIGNMENT_CENTER, 100, 13, sc.lightened(0.4))
	if level == _first_level and Vector2i(x, y) == sim.gas.valve and sim.gas.known(sim.command.survey):
		var gc := PlanStyle.GAS_COLOR if sim.gas.open else PlanStyle.GAS_COLOR.darkened(0.5)
		_box(Vector2(x + 0.25, y + 0.25), Vector2(x + 0.75, y + 0.75), 0.0, 0.9, gc, gc)
		var gl := proj.to_screen(Vector2(x + 0.5, y + 0.5), 1.3)
		_ci.draw_string(PlanStyle.font(), gl + Vector2(-60, 0), "%s%s" % [sim.gas.valve_text, "" if sim.gas.open else " (차단)"], HORIZONTAL_ALIGNMENT_CENTER, 120, 13, gc.lightened(0.4))
	if level == _first_level and Vector2i(x, y) == sim.power.panel and sim.power.known(sim.command.survey):
		var pc := PlanStyle.POWER_COLOR if sim.power.live else PlanStyle.POWER_COLOR.darkened(0.5)
		_box(Vector2(x + 0.25, y + 0.25), Vector2(x + 0.75, y + 0.75), 0.0, 1.1, pc, pc)
		var pl := proj.to_screen(Vector2(x + 0.5, y + 0.5), 1.5)
		_ci.draw_string(PlanStyle.font(), pl + Vector2(-70, 0), "%s%s" % [sim.power.panel_text, "" if sim.power.live else " (차단)"], HORIZONTAL_ALIGNMENT_CENTER, 140, 13, pc.lightened(0.4))
	if level == _first_level and not sim.plan.office.is_empty() and Vector2i(x, y) == sim.plan.office.cell:
		_draw_office(x, y)
	var fh := _furniture_height(x, y)
	var ci := y * sim.building.width + x
	if fh > 0.0 and (thermal or not SpriteArt.enabled() or not _furn_cells.get(level, {}).has(ci)):
		var color := THERMAL_FURNITURE if thermal else _furniture_color(x, y)
		_block(x, y, 0.0, fh, color)
	elif not thermal and SpriteArt.enabled() and _furn_draw.get(level, {}).has(ci):
		_draw_furniture_sprite(_furn_draw[level][ci], x, y)
	if upper_level >= 0 and t == BuildingData.Cell.STAIRS:
		_draw_stair_step(x, y)
	if not skip_live:
		_draw_fires_at(x, y)


## 승강기 문 한 칸 (2026-12-15, 건물 격자 글자 E): 승강로 벽의 남쪽 면에 붙인 철제 두 짝 문. 이어진 칸의 가운데에 문 틈,
## 양 끝에 문틀. 남쪽 면이 보이는 화면(돌리지 않은 화면)에서만 그린다
func _draw_lift_door(x: int, y: int) -> void:
	if proj.turn != 0 or _outside():
		return
	var doors := sim.building.lift_doors
	var lo := x
	while doors.has(Vector3i(lo - 1, y, level)):
		lo -= 1
	var hi := x + 1
	while doors.has(Vector3i(hi, y, level)):
		hi += 1
	var v := y + 0.5 + clampf(stack.params.inner_wall_thick, 0.05, 1.0) * 0.5
	var top := minf(DOOR_TOP_M, _wall_height(x, y))
	var steel := _structure_color(skin.color("shaft").lightened(0.25))
	var quad := func(a: float, b: float, h0: float, h1: float, c: Color) -> void:
		_quad(proj.to_screen(Vector2(a, v), h1), proj.to_screen(Vector2(b, v), h1), proj.to_screen(Vector2(b, v), h0), proj.to_screen(Vector2(a, v), h0), c)
	quad.call(float(x), x + 1.0, 0.0, top, steel)
	quad.call(float(x), x + 1.0, top - 0.08, top, steel.darkened(0.45))
	var frame := 0.14
	if x == lo:
		quad.call(float(x), x + frame, 0.0, top, steel.darkened(0.45))
	if x == hi - 1:
		quad.call(x + 1.0 - frame, x + 1.0, 0.0, top, steel.darkened(0.45))
	var mid := (lo + hi) * 0.5
	if mid >= x and mid < x + 1:
		quad.call(mid - 0.04, mid + 0.04, 0.0, top - 0.08, steel.darkened(0.6))


## 문: 닫힘(종류별 문짝 — 철문·방화문·목재문) / 열림(문틀 + 젖힌 문짝) / 잠김(자물쇠 표시) / 파괴·소실(문틀만, 문짝은 쓰러짐).
## 작업 중이면 진행 막대. (2026-11-27 사용자 결정 — 시안 mock_doors: 글자 '잠김'·'파괴' 대신 그림으로)
## 2026-11-30 사용자: 문이 너무 작고(도면 한 칸 0.5m) 상자처럼 두꺼웠다 — 그림만 실제 폭(view_params door_look)으로 넓히고
## 벽 두께 문틀 + 얇은 문짝으로 그린다. 시뮬레이션 문 폭(fire_params min_door_width_m)은 그대로.
## 문 전체는 개구부에서 가장 앞(x + y가 큰) 칸 차례에 한 번 그린다. 문 옆 벽은 _wall_cut 만큼 문 높이 아래가 물려 있다
func _draw_door(x: int, y: int) -> void:
	var o: Opening = _opening_of.get(Vector3i(x, y, level))
	if o == null:
		return
	var wh := _wall_height(x, y)
	var half := stack.wall_kind(level, x, y, _outside()) == FloorStack.Wall.HALF
	# 내부 화면에서 낮게 자른 앞벽의 문: 외부 화면과 같은 모양이 되게 문틀·문짝은 원래 높이로, 뒤가 비치게 반투명 (2026-11-27 사용자 요청)
	var cut := not _outside() and not half and wh < DOOR_TOP_M - 0.01
	var door_h := DOOR_TOP_M if cut else minf(DOOR_TOP_M, wh)
	# 실내 문 위(인방~천장)는 벽으로 채운다 (열려 있어도)
	if half and wh > DOOR_TOP_M:
		_inner_wall(x, y, DOOR_TOP_M, wh, _structure_color(skin.color("wall")))
	# 외부 보기: 문 위 벽 (외벽이 천장까지 서 있으므로)
	if _outside() and wh > DOOR_TOP_M:
		_block(x, y, DOOR_TOP_M, wh, _wall_base())
		_cell_facade(x, y, DOOR_TOP_M, wh)
	var g: Dictionary = _door_layout().geo.get(o, {})
	if g.is_empty() or g.last != Vector2i(x, y):
		return
	_door_fade = stack.params.cut_door_alpha if cut else 1.0
	if half:
		_wall_uv = Vector2(1000.0 + x + y + 1.0, 0.0)
	_draw_door_shape(o, g, door_h)
	# 잠긴 문: 문짝 가운데 높이에 자물쇠
	if not o.is_open and o.locked and not thermal:
		var front: float = g.leaf_front
		_draw_padlock(proj.to_screen(_door_uv(g, Vector2((g.a0 + g.a1) * 0.5, front)), minf(1.25, door_h * 0.6)))
	_wall_uv = Vector2.ZERO
	_door_fade = 1.0
	var task := sim.doors.task_of(o)
	if task:
		var top := proj.to_screen(o.center(), door_h + 0.3)
		var r := Rect2(top.x - 22.0, top.y + 4.0, 44.0, 5.0)
		_ci.draw_rect(r, PlanStyle.TANK_BG)
		_ci.draw_rect(Rect2(r.position, Vector2(r.size.x * task.progress / task.required, r.size.y)), Color("ffb74d"))
		if task.waiting_people:
			_ci.draw_string(PlanStyle.font(), top + Vector2(-40, 22), "인원 부족", HORIZONTAL_ALIGNMENT_CENTER, 80, 12, Color("ff8a80"))


## 지금 층(과 보기)의 문 그림 배치. 처음 부를 때 계산해 둔다 (건물 모양은 바뀌지 않는다)
func _door_layout() -> Dictionary:
	var key := level * 2 + (1 if _outside() else 0)
	if _door_layouts.has(key):
		return _door_layouts[key]
	var geo := {}
	var cuts := {}
	var seen := {}
	for k: Vector3i in _opening_of:
		if k.z != level:
			continue
		var o: Opening = _opening_of[k]
		if o.kind != Opening.Kind.DOOR or seen.has(o):
			continue
		seen[o] = true
		geo[o] = _door_geo(o, cuts)
	var lay := {"geo": geo, "cut": cuts}
	_door_layouts[key] = lay
	return lay


## 문 옆 벽 칸을 그림에서 물린 길이 Vector4(서, 동, 북, 남 — 칸). 문 높이 아래만 물린다
func _wall_cut(x: int, y: int) -> Vector4:
	return _door_layout().cut.get(Vector2i(x, y), Vector4.ZERO)


## 문 하나의 그림 모양: 벽을 따라가는 축(along_x = 동서로 선 벽)의 그림 범위 a0~a1, 벽 두께 v0~v1, 여는 쪽 swing(+1 = 남·동 = 화면 앞),
## 문짝 종류, 그릴 칸(last). 넓히는 만큼 옆 벽 칸의 물림을 cuts 에 더한다
func _door_geo(o: Opening, cuts: Dictionary) -> Dictionary:
	var b := sim.building
	var ext := _outside()
	var c0 := o.cells[0]
	var along_x := _opening_face(c0.x, c0.y) == "S"
	var lo := 1 << 30
	var hi := -(1 << 30)
	var last := c0
	for c in o.cells:
		var a := c.x if along_x else c.y
		lo = mini(lo, a)
		hi = maxi(hi, a + 1)
		if c.x + c.y > last.x + last.y:
			last = c
	var perp := c0.y if along_x else c0.x
	var wk := stack.wall_kind(level, c0.x, c0.y, ext)
	# 얇은 실내 벽·없앤 앞벽(인형집)의 문은 실내 벽 두께, 나머지(뒷벽·외부 보기)는 칸 가득한 벽 두께
	var thin := wk == FloorStack.Wall.HALF or wk == FloorStack.Wall.OPEN
	var t := clampf(stack.params.inner_wall_thick, 0.05, 1.0) * 0.5
	var v0 := perp + 0.5 - t if thin else float(perp)
	var v1 := perp + 0.5 + t if thin else float(perp + 1)
	var outer := o.room_a == Opening.OUTSIDE or o.room_b == Opening.OUTSIDE
	var kind := b.door_kind(o.cells, outer)
	var want := float(stack.params.door_widths.get(kind, 0.9)) / b.cell_size_m
	var extra := maxf(0.0, want - float(hi - lo))
	var wallish := [BuildingData.Cell.WALL, BuildingData.Cell.DOOR, BuildingData.Cell.WINDOW]
	var at := func(a: int, p: int) -> Vector2i: return Vector2i(a, p) if along_x else Vector2i(p, a)
	var is_cell := func(c: Vector2i, types: Array) -> bool: return b.in_bounds(c.x, c.y) and b.cell(level, c.x, c.y) in types
	# 옆 벽 칸(벽 축 좌표 a)을 물릴 수 있는 길이: 벽이 아니거나 창·반투명 앞벽이면 0, 직각으로 벽이 붙은 칸은 그 벽 앞까지
	var cap := func(a: int, far: int) -> float:
		var c: Vector2i = at.call(a, perp)
		if not is_cell.call(c, [BuildingData.Cell.WALL]):
			return 0.0
		var k := stack.wall_kind(level, c.x, c.y, ext)
		if k == FloorStack.Wall.GLASS:
			return 0.0
		var not_drawn := k == FloorStack.Wall.OPEN or k == FloorStack.Wall.HIDDEN
		var m := 0.9
		var arm: bool = is_cell.call(at.call(a, perp - 1), wallish) or is_cell.call(at.call(a, perp + 1), wallish)
		if arm and not not_drawn:
			m = (0.5 - t - 0.02) if k == FloorStack.Wall.HALF else 0.0
		# 그 너머도 문이면 양쪽 문이 나눠 쓴다
		if is_cell.call(at.call(far, perp), [BuildingData.Cell.DOOR]):
			m = minf(m, 0.45)
		return m
	var cap_lo: float = cap.call(lo - 1, lo - 2)
	var cap_hi: float = cap.call(hi, hi + 1)
	var left := minf(extra * 0.5, cap_lo)
	var right := minf(extra - left, cap_hi)
	left = minf(extra - right, cap_lo)
	if left > 0.0:
		var c: Vector2i = at.call(lo - 1, perp)
		var v: Vector4 = cuts.get(c, Vector4.ZERO)
		cuts[c] = v + (Vector4(0, left, 0, 0) if along_x else Vector4(0, 0, 0, left))
	if right > 0.0:
		var c: Vector2i = at.call(hi, perp)
		var v: Vector4 = cuts.get(c, Vector4.ZERO)
		cuts[c] = v + (Vector4(right, 0, 0, 0) if along_x else Vector4(0, 0, right, 0))
	# 여는 쪽 (2026-11-30 사용자): 바깥 문은 바깥으로, 방화문은 피난 방향(계단실 쪽)으로,
	# 세대 현관문(방화문·철문)은 복도 쪽으로, 방문은 화면 앞쪽으로 (벽 뒤에 숨지 않게)
	var lo_cell: Vector2i = at.call(lo, perp - 1)
	var hi_cell: Vector2i = at.call(lo, perp + 1)
	var out_at := func(c: Vector2i) -> bool: return not b.in_bounds(c.x, c.y) or b.cell(level, c.x, c.y) in BuildingData.OUTDOOR
	var swing := 1
	if outer:
		swing = 1 if out_at.call(hi_cell) else (-1 if out_at.call(lo_cell) else 1)
	elif kind != "wood":
		var s_lo := _stair_room_at(lo_cell)
		var s_hi := _stair_room_at(hi_cell)
		var c_lo := _common_room_at(lo_cell)
		var c_hi := _common_room_at(hi_cell)
		if s_hi != s_lo:
			swing = 1 if s_hi else -1
		elif c_hi != c_lo:
			swing = 1 if c_hi else -1
	var cm := b.cell_size_m
	var lt := stack.params.door_leaf_m / cm
	return {"along_x": along_x, "a0": lo - left, "a1": hi + right, "v0": v0, "v1": v1, "swing": swing, "kind": kind,
		"outer": outer, "last": last, "double": (hi - lo) * cm >= 1.5,
		"open_top": _wall_height(c0.x, c0.y) <= DOOR_TOP_M + 0.01 or wk == FloorStack.Wall.OPEN or wk == FloorStack.Wall.HIDDEN,
		"leaf_front": v1 if swing > 0 else v0 + lt}


## 그 칸이 든 방이 계단실인가 (방 사각형 안에 계단 칸이 있다)
func _stair_room_at(c: Vector2i) -> bool:
	var comp := sim.fire.compartment_at(level, c.x, c.y)
	if comp == null:
		return false
	var r := comp.rect
	for yy in range(r.position.y, r.end.y):
		for xx in range(r.position.x, r.end.x):
			if sim.building.in_bounds(xx, yy) and sim.building.cell(level, xx, yy) == BuildingData.Cell.STAIRS:
				return true
	return false


## 그 칸이 든 방이 공용 공간(복도·계단실·홀 등 — view_params door_look common_room_words)인가
func _common_room_at(c: Vector2i) -> bool:
	var comp := sim.fire.compartment_at(level, c.x, c.y)
	if comp == null:
		return false
	for w in stack.params.common_room_words:
		if comp.name.contains(w):
			return true
	return false


## 문 축 좌표 (u = 벽을 따라, v = 벽 두께 방향) → 칸 좌표
func _door_uv(g: Dictionary, uv: Vector2) -> Vector2:
	return uv if g.along_x else Vector2(uv.y, uv.x)


## 바닥 사각형(칸 좌표 네 점, 볼록)을 세운 판: 보이는 옆면(남·동을 향한 면)과 윗면
func _slab(pts: PackedVector2Array, h0: float, h1: float, color: Color, top := true) -> void:
	if h1 <= h0:
		return
	var c := (pts[0] + pts[1] + pts[2] + pts[3]) * 0.25
	var lo := Vector2(0, -h0 * IsoProjection.PX_PER_M)
	var hi := Vector2(0, -h1 * IsoProjection.PX_PER_M)
	var s := PackedVector2Array()
	for p in pts:
		s.append(proj.to_screen(p))
	for i in 4:
		var j := (i + 1) % 4
		var nrm := (pts[i] + pts[j]) * 0.5 - c
		if nrm.x + nrm.y <= 0.0001:
			continue
		var shade := SOUTH_SHADE if absf(nrm.y) >= absf(nrm.x) else EAST_SHADE
		_quad(s[i] + lo, s[j] + lo, s[j] + hi, s[i] + hi, Color(color.darkened(shade), color.a))
	if top:
		_quad(s[0] + hi, s[1] + hi, s[2] + hi, s[3] + hi, color)


# --- 문·창 그림 도우미 (2026-11-27) ---

## 문·창이 놓인 벽의 방향: "S" = 벽이 가로(서↔동)로 이어져 남쪽 면이 보인다, "E" = 세로로 이어져 동쪽 면이 보인다
func _opening_face(x: int, y: int) -> String:
	return opening_face(sim.building, level, x, y)


## 문·창 칸이 붙은 벽의 방향: "S" = 동서로 뻗은 벽(면이 남쪽), "E" = 남북으로 뻗은 벽. 선택 강조(SelectionController)도 쓴다
static func opening_face(b: BuildingData, lv: int, x: int, y: int) -> String:
	var wallish := [BuildingData.Cell.WALL, BuildingData.Cell.DOOR, BuildingData.Cell.WINDOW]
	var at := func(dx: int, dy: int) -> bool: return b.in_bounds(x + dx, y + dy) and b.cell(lv, x + dx, y + dy) in wallish
	var horiz: bool = at.call(-1, 0) or at.call(1, 0)
	var vert: bool = at.call(0, -1) or at.call(0, 1)
	return "E" if vert and not horiz else "S"


## 문·창의 보이는 면 사각형 (칸 좌표 바닥 두 점 [a, b] — 높이는 부르는 쪽이 붙인다). 여러 칸 문·창은 한 사각형으로
static func opening_span(b: BuildingData, o: Opening) -> Array[Vector2]:
	var c0: Vector2i = o.cells[0]
	var face := opening_face(b, o.level, c0.x, c0.y)
	var lo := INF
	var hi := -INF
	for c: Vector2i in o.cells:
		var u := float(c.x if face == "S" else c.y)
		lo = minf(lo, u)
		hi = maxf(hi, u + 1.0)
	# 보이는 면(남·동, 칸 안 깊이 1.0)에 — 창 꾸밈(_window_detail)과 같은 면
	if face == "S":
		return [Vector2(lo + 0.04, c0.y + 1.0), Vector2(hi - 0.04, c0.y + 1.0)]
	return [Vector2(c0.x + 1.0, lo + 0.04), Vector2(c0.x + 1.0, hi - 0.04)]


## 문·창 면 위의 점: u = 면을 따라 0~1(서→동 / 북→남), h = 높이(m), d = 칸 안에서 면까지 깊이
func _op_pt(x: int, y: int, face: String, d: float, u: float, h: float) -> Vector2:
	return proj.to_screen(Vector2(x + u, y + d) if face == "S" else Vector2(x + d, y + u), h)


func _op_quad(x: int, y: int, face: String, d: float, u0: float, u1: float, h0: float, h1: float, color: Color) -> void:
	_quad(_op_pt(x, y, face, d, u0, h0), _op_pt(x, y, face, d, u1, h0), _op_pt(x, y, face, d, u1, h1), _op_pt(x, y, face, d, u0, h1), color)


func _op_rect_line(x: int, y: int, face: String, d: float, u0: float, u1: float, h0: float, h1: float, color: Color, width := 1.5) -> void:
	var pts := PackedVector2Array([_op_pt(x, y, face, d, u0, h0), _op_pt(x, y, face, d, u1, h0), _op_pt(x, y, face, d, u1, h1),
		_op_pt(x, y, face, d, u0, h1), _op_pt(x, y, face, d, u0, h0)])
	_ci.draw_polyline(pts, color, width, true)


## 문 모양 (2026-11-30): 벽 두께 문틀(양쪽 기둥 + 윗틀) + 얇은 문짝. 닫힘 = 여는 쪽 면에 맞춘 문짝,
## 열림 = 경첩에서 open_deg 만큼 젖힌 문짝, 파괴 = 문틀만 + 바닥에 쓰러진 문짝. 넓은 문(1.5m 이상)은 양여닫이
func _draw_door_shape(o: Opening, g: Dictionary, h: float) -> void:
	var sp := stack.params
	var cm := sim.building.cell_size_m
	var fw := sp.door_frame_m / cm
	var lt := sp.door_leaf_m / cm
	var lh := h - sp.door_frame_m
	var a0: float = g.a0
	var a1: float = g.a1
	var v0: float = g.v0
	var v1: float = g.v1
	var swing: int = g.swing
	var kind: String = g.kind
	var frame := _structure_color(skin.color("door_frame_wood" if kind == "wood" else "door_frame"))
	frame.a *= _door_fade
	var leaf := _structure_color(skin.color("door_" + kind, PlanStyle.CELL_COLORS[BuildingData.Cell.DOOR]))
	leaf.a *= _door_fade
	var rect := func(r0: float, r1: float, w0: float, w1: float) -> PackedVector2Array:
		return PackedVector2Array([_door_uv(g, Vector2(r0, w0)), _door_uv(g, Vector2(r1, w0)), _door_uv(g, Vector2(r1, w1)), _door_uv(g, Vector2(r0, w1))])
	# 문틀 기둥 (벽 두께 그대로). 위에 벽이 있으면 윗면은 그 벽 속이라 그리지 않는다 (벽 앞에 밝은 네모가 떴다)
	var open_top: bool = g.open_top
	_slab(rect.call(a0, a0 + fw, v0, v1), 0.0, h, frame, open_top)
	_slab(rect.call(a1 - fw, a1, v0, v1), 0.0, h, frame, open_top)
	# 문짝: 한 짝(경첩 = 서·북 끝) 또는 양여닫이 두 짝
	var u0 := a0 + fw
	var u1 := a1 - fw
	if kind == "shutter":
		_draw_shutter(o, g, u0, u1, lh, lt)
		_slab(rect.call(a0, a1, v0, v1), lh, h, frame, open_top)
		return
	var leaves: Array = [[u0, u1, 1]]
	if bool(g.double):
		var mid := (u0 + u1) * 0.5
		leaves = [[u0, mid, 1], [mid, u1, -1]]
	if o.is_open and (o.forced or o.broken):
		# 쓰러진 문짝: 들어간 쪽 바닥에 눕는다 (바깥 문은 안쪽으로)
		var dir := -swing if bool(g.outer) else swing
		var side := v1 if dir > 0 else v0
		var far := side + dir * (0.05 + sp.door_fallen_cells)
		var near := side + dir * 0.05
		var p: PackedVector2Array = rect.call(u0, u1, minf(near, far), maxf(near, far))
		var c := leaf.darkened(0.35 if o.forced else 0.65)
		_slab(p, 0.0, 0.06, c)
		if not thermal:
			var crack := Color(0.08, 0.06, 0.05, 0.7 * _door_fade)
			var mid_p := (p[0] + p[2]) * 0.5
			_wall_line(proj.to_screen(p[0].lerp(p[2], 0.2), 0.07), proj.to_screen(mid_p, 0.07), crack)
			_wall_line(proj.to_screen(mid_p, 0.07), proj.to_screen(p[1].lerp(p[2], 0.6), 0.07), crack)
	else:
		var th := deg_to_rad(sp.door_open_deg) if o.is_open else 0.0
		var vh := v1 if swing > 0 else v0
		for lf: Array in leaves:
			var sgn: int = lf[2]
			var hinge := Vector2(float(lf[0]) if sgn > 0 else float(lf[1]), vh)
			var ln := float(lf[1]) - float(lf[0])
			var d := Vector2(sgn * cos(th), swing * sin(th))
			var k := Vector2(sgn * sin(th), -swing * cos(th))
			var q := PackedVector2Array([_door_uv(g, hinge), _door_uv(g, hinge + d * ln), _door_uv(g, hinge + d * ln + k * lt), _door_uv(g, hinge + k * lt)])
			_slab(q, 0.0, lh, leaf)
			if thermal or lh < 1.2:
				continue
			# 보이는 큰 면 (남·동을 향한 쪽)에 꾸밈. s = 경첩(0) → 문짝 끝(1)
			var kw := _door_uv(g, k) - _door_uv(g, Vector2.ZERO)
			var off := lt if kw.x + kw.y > 0.0 else 0.0
			var pt := func(s: float, hh: float) -> Vector2: return proj.to_screen(_door_uv(g, hinge + d * (ln * s) + k * off), hh)
			_door_leaf_marks(pt, lh, kind, ln * cm)
	# 윗틀 (문짝 위를 덮는다)
	_slab(rect.call(a0, a1, v0, v1), lh, h, frame, open_top)


## 셔터 (2026-12-08 — 창고 하역장·시장 아케이드 입구): 문짝 대신 벽 가운데를 내려오는 강판.
## 닫힘 = 바닥까지 내려온 강판과 가로 살, 열림 = 윗틀 밑에 감아 올린 통만, 파괴 = 동력절단기로 아래를 잘라 낸 구멍 위에 남은 강판
func _draw_shutter(o: Opening, g: Dictionary, u0: float, u1: float, lh: float, lt: float) -> void:
	var steel := _structure_color(skin.color("door_shutter", Color("8e969f")))
	steel.a *= _door_fade
	var vm := (float(g.v0) + float(g.v1)) * 0.5
	var box := func(r0: float, r1: float, w0: float, w1: float) -> PackedVector2Array:
		return PackedVector2Array([_door_uv(g, Vector2(r0, w0)), _door_uv(g, Vector2(r1, w0)), _door_uv(g, Vector2(r1, w1)), _door_uv(g, Vector2(r0, w1))])
	if o.is_open and not (o.forced or o.broken):
		_slab(box.call(u0, u1, vm - lt * 2.0, vm + lt * 2.0), lh - 0.35, lh, steel.darkened(0.2))
		return
	var bottom := 0.0
	if o.forced or o.broken:
		bottom = minf(lh - 0.3, 1.7)
	_slab(box.call(u0, u1, vm - lt * 0.5, vm + lt * 0.5), bottom, lh, steel)
	if thermal:
		return
	# 가로 살 (보이는 남·동 면)
	var line := Color(steel.darkened(0.45), 0.8 * _door_fade)
	var face := vm + lt * 0.5
	var hh := bottom + 0.15
	while hh < lh - 0.05:
		_wall_line(proj.to_screen(_door_uv(g, Vector2(u0, face)), hh), proj.to_screen(_door_uv(g, Vector2(u1, face)), hh), line)
		hh += 0.15
	if bottom > 0.0:
		# 잘라 낸 아래 끝
		_wall_line(proj.to_screen(_door_uv(g, Vector2(u0, face)), bottom), proj.to_screen(_door_uv(g, Vector2(u1, face)), bottom), Color(0.1, 0.08, 0.06, 0.9 * _door_fade))


## 문짝 꾸밈 (보이는 면). pt(s, 높이) = 문짝 면의 화면 점 (s: 경첩 0 → 끝 1), width_m = 문짝 폭.
## 목재문: 판넬 두 칸 + 놋쇠 손잡이. 철문·방화문: 테두리 + 도어클로저(경첩 쪽 위) + 레버 손잡이. 방화문: 녹색 "방화문" 표지
func _door_leaf_marks(pt: Callable, lh: float, kind: String, width_m: float) -> void:
	var line := Color(_structure_color(skin.color("door_frame")), 0.75 * _door_fade)
	var box := func(s0: float, s1: float, h0: float, h1: float, c: Color) -> void:
		var a: Vector2 = pt.call(s0, h0)
		var b: Vector2 = pt.call(s1, h0)
		var cc: Vector2 = pt.call(s1, h1)
		var dd: Vector2 = pt.call(s0, h1)
		_wall_line(a, b, c)
		_wall_line(b, cc, c)
		_wall_line(cc, dd, c)
		_wall_line(dd, a, c)
	var handle: Vector2 = pt.call(0.86, 1.0)
	if kind == "wood":
		var inset := Color(line, 0.5 * _door_fade)
		box.call(0.16, 0.84, 1.1, lh - 0.18, inset)
		box.call(0.16, 0.84, 0.18, 0.9, inset)
		_ci.draw_circle(handle, 2.6, Color(Color("d4a72c"), _door_fade))
		return
	box.call(0.05, 0.95, 0.04, lh - 0.04, line)
	# 도어클로저 (경첩 쪽 위 막대)
	var closer := Color(_structure_color(skin.color("door_frame")), 0.95 * _door_fade)
	_quad(pt.call(0.06, lh - 0.16), pt.call(0.4, lh - 0.16), pt.call(0.4, lh - 0.07), pt.call(0.06, lh - 0.07), closer)
	# 레버 손잡이
	var hc := _structure_color(skin.color("door_handle"))
	hc.a *= _door_fade
	_wall_line(handle, pt.call(0.72, 1.0), hc)
	_wall_line(handle + Vector2(0, 1), pt.call(0.72, 1.0) + Vector2(0, 1), hc)
	_ci.draw_circle(handle, 2.2, hc)
	if kind != "fire":
		return
	var sign_c := _structure_color(skin.color("fire_sign"))
	sign_c.a *= _door_fade
	_quad(pt.call(0.18, 1.42), pt.call(0.82, 1.42), pt.call(0.82, 1.62), pt.call(0.18, 1.62), sign_c)
	var sa: Vector2 = pt.call(0.18, 1.47)
	var sb: Vector2 = pt.call(0.82, 1.47)
	var w := (sb - sa).length()
	if w > 30.0 and width_m > 0.0:
		# 표지 글자는 면 방향으로 눕혀 쓴다 (기울기가 반대면 뒤집어 읽히지 않게)
		var ang := (sb - sa).angle()
		var start := sa
		if absf(ang) > PI * 0.5:
			ang += PI
			start = sb
		_ci.draw_set_transform(start, ang, Vector2.ONE)
		_ci.draw_string(PlanStyle.font(), Vector2(0, 0), "방화문", HORIZONTAL_ALIGNMENT_CENTER, w, maxi(8, roundi(w / 5.0)), Color(1, 1, 1, _door_fade))
		_ci.draw_set_transform(Vector2.ZERO)


## 자물쇠 표시 (글자 '잠김' 대신): 주황 몸통 + 고리 + 열쇠 구멍
func _draw_padlock(at: Vector2) -> void:
	var c := _structure_color(skin.color("lock_mark"))
	var body := Rect2(at + Vector2(-7, -6), Vector2(14, 11))
	_ci.draw_arc(at + Vector2(0, -6), 4.6, PI, TAU, 12, Color(0.05, 0.05, 0.06, 0.9), 4.2, true)
	_ci.draw_arc(at + Vector2(0, -6), 4.6, PI, TAU, 12, c, 2.4, true)
	_ci.draw_rect(body.grow(1.2), Color(0.05, 0.05, 0.06, 0.9))
	_ci.draw_rect(body, c)
	_ci.draw_circle(at + Vector2(0, -1.5), 1.6, Color(0.1, 0.08, 0.05))
	_ci.draw_line(at + Vector2(0, -1.5), at + Vector2(0, 2.0), Color(0.1, 0.08, 0.05), 1.4)


func _draw_window(x: int, y: int) -> void:
	var h := _wall_height(x, y)
	# 인형집: 앞 바깥벽의 창은 바닥 높이 창틀 + 유리 선으로 낮게 (깨서 배연·진입구 개척 — 누를 수 있게)
	if stack.wall_kind(level, x, y, _outside()) == FloorStack.Wall.OPEN:
		h = stack.params.wall_cut_m
	var wall := _wall_base()
	var o: Opening = _opening_of.get(Vector3i(x, y, level))
	var glass := GLASS_COLOR if not (o and o.broken) else Color(0, 0, 0, 0)
	if o and not o.broken and o in _lit:
		glass = PlanStyle.LIT_WINDOW
	if _outside() and o and o.room_b == Opening.OUTSIDE:
		glass = _facade_glass(o)
	if thermal:
		glass = THERMAL_STRUCTURE
	if h < WINDOW_SILL_M:
		# 잘린 창: 벽 단면 띠 위에 유리 선만 남긴다
		_block(x, y, 0.0, h, wall, _cut_top(h))
		if glass.a > 0.0 and not thermal:
			var g := _tile(x + 0.4, y + 0.4, h)
			_ci.draw_line((g[0] + g[3]) * 0.5, (g[1] + g[2]) * 0.5, Color(glass, 0.9), 2.0)
		return
	_block(x, y, 0.0, WINDOW_SILL_M, wall)
	_cell_facade(x, y, 0.0, WINDOW_SILL_M)
	var g1 := minf(WINDOW_TOP_M, h)
	# 깨진 창(밖에서 볼 때): 안이 검다 (시안 — 날카로운 유리 조각 + 검은 안)
	if o and o.broken and _outside() and not thermal:
		_op_quad(x, y, _opening_face(x, y), 1.0, 0.04, 0.96, WINDOW_SILL_M, g1, Color(0.03, 0.03, 0.04, 0.92))
	if glass.a > 0.0:
		_block(x, y, WINDOW_SILL_M, g1, glass)
	if o and not thermal:
		_window_detail(x, y, _opening_face(x, y), 1.0, WINDOW_SILL_M, g1, o, glass)
	# 창 위 벽: 앞 바깥벽이면 벽과 같은 반투명 (창 자체는 진하게 — 깨서 배연하는 대상)
	if stack.wall_kind(level, x, y, _outside()) == FloorStack.Wall.GLASS:
		_wall_piece(x, y, WINDOW_TOP_M, h, wall, stack.params.front_wall_alpha, stack.params.front_wall_alpha, stack.params.wall_cap_alpha)
	else:
		_block(x, y, WINDOW_TOP_M, h, wall)
		_cell_facade(x, y, WINDOW_TOP_M, h)


## 창 꾸밈 (2026-11-27 시안): 흰 창틀·가운데 문살·하늘 반사 / 깨짐 = 테두리에 남은 날카로운 유리 조각(+ 밖이면 바닥에 떨어진 조각) /
## 열림 = 창짝 한쪽이 밀려 겹치고 반대쪽이 비어 어둡다. 불빛·연기 얼룩·화염은 유리 색과 _draw_window_signs 가 그대로 맡는다
func _window_detail(x: int, y: int, face: String, d: float, g0: float, g1: float, o: Opening, glass: Color) -> void:
	var frame := Color(_structure_color(skin.color("window_frame")), 0.95)
	var k := o.cells.find(Vector2i(x, y))
	var u0 := 0.04 if k <= 0 else 0.0
	var u1 := 0.96 if k == o.cells.size() - 1 or o.cells.size() <= 1 else 1.0
	if o.broken:
		var shard := Color(_structure_color(skin.color("glass_shard")), 0.95)
		var sd := o.index * 7 + x * 3 + y
		# 테두리에 남은 조각: 위·아래·양옆에서 안으로 뾰족한 세모
		for i in 5:
			var s := fposmod(sin(sd + i * 2.3) * 0.5 + 0.5, 1.0)
			var uu := lerpf(u0 + 0.08, u1 - 0.08, (i + s * 0.6) / 5.0)
			var w := 0.06 + s * 0.05
			var down := i % 2 == 0
			var base_h := g1 if down else g0
			var tip_h := lerpf(base_h, (g0 + g1) * 0.5, 0.35 + s * 0.3)
			_fill(PackedVector2Array([_op_pt(x, y, face, d, uu - w, base_h), _op_pt(x, y, face, d, uu + w, base_h),
				_op_pt(x, y, face, d, uu + w * 0.2, tip_h)]), shard)
		_fill(PackedVector2Array([_op_pt(x, y, face, d, u0, g0 + 0.1), _op_pt(x, y, face, d, u0, g1 - 0.15),
			_op_pt(x, y, face, d, u0 + 0.16, lerpf(g0, g1, 0.45))]), shard)
		_op_rect_line(x, y, face, d, u0, u1, g0, g1, frame, 1.6)
		# 바깥 바닥에 떨어진 조각 (밖에서 볼 때)
		if _outside():
			var out := 1.15
			for i in 4:
				var s2 := fposmod(cos(sd + i * 1.7) * 0.5 + 0.5, 1.0)
				var p := Vector2(x + lerpf(u0, u1, (i + 0.5) / 4.0), y + out + s2 * 0.4) if face == "S" else Vector2(x + out + s2 * 0.4, y + lerpf(u0, u1, (i + 0.5) / 4.0))
				var c := proj.to_screen(p, 0.01)
				_fill(PackedVector2Array([c + Vector2(-3, 1), c + Vector2(3, 0), c + Vector2(0, -3)]), Color(shard, 0.8))
		return
	if o.is_open:
		# 열린 창: 오른쪽 창짝이 왼쪽 위로 밀려 겹치고, 빈 쪽은 어둡다. 여러 칸 창은 창 전체의 뒤쪽 절반 칸이 빈다
		var dark := Color(0.03, 0.03, 0.04, 0.85 if _outside() else 0.4)
		var n := o.cells.size()
		if n > 1:
			if k >= ceili(n / 2.0):
				_op_quad(x, y, face, d, u0, u1, g0, g1, dark)
			else:
				_op_rect_line(x, y, face, d, u0 + 0.04, u1 - 0.02, g0 + 0.04, g1 - 0.04, frame, 1.3)
		else:
			_op_quad(x, y, face, d, (u0 + u1) * 0.5, u1, g0, g1, dark)
			_op_rect_line(x, y, face, d, u0 + 0.04, (u0 + u1) * 0.5 + 0.03, g0 + 0.04, g1 - 0.04, frame, 1.3)
		_op_rect_line(x, y, face, d, u0, u1, g0, g1, frame, 1.8)
		return
	_op_rect_line(x, y, face, d, u0, u1, g0, g1, frame, 1.8)
	_line(_op_pt(x, y, face, d, (u0 + u1) * 0.5, g0), _op_pt(x, y, face, d, (u0 + u1) * 0.5, g1), frame)
	# 하늘 반사 (보통 유리일 때만 — 불빛·연기 색 창은 그 색을 읽어야 하므로)
	if glass == GLASS_COLOR:
		var r := Color(1, 1, 1, 0.38)
		_ci.draw_line(_op_pt(x, y, face, d, u0 + 0.06, g1 - 0.35), _op_pt(x, y, face, d, u0 + 0.2, g1 - 0.06), r, 2.0, true)
		_ci.draw_line(_op_pt(x, y, face, d, u0 + 0.06, g1 - 0.62), _op_pt(x, y, face, d, u0 + 0.3, g1 - 0.08), Color(r, 0.22), 1.5, true)


## 지금 층의 불(채) 목록 (FireDraw.bodies — 2026-11-22): 가까운 타는 칸을 묶어 열방출률에 맞는 크기의 불꽃 하나로.
## 정보 규칙은 예전과 같다 — 보이는 칸은 지금 타는 대로, 보이지 않지만 마지막으로 봤을 때 타던 칸은 흐리게.
## 틱·층이 바뀔 때만 다시 만든다. _fire_at: 칸 번호(y × 폭 + x) → 그 칸에서 그릴 불들 (깊이 순서에 끼워 그린다)
@warning_ignore("integer_division")
func _fire_layout() -> Array[Dictionary]:
	var key := [sim.clock.tick, level, sim.perception.enabled]
	if key == _fire_key:
		return _fire_bodies
	_fire_key = key
	var b := sim.building
	var grid := sim.fire.grid
	var p := sim.perception
	var remembered := FireDraw.num("remembered_intensity", 0.5)
	var cells: Array = []
	# 똑똑히 보이지 않는 불(유리창 너머·짙은 연기 속)은 불꽃 모양 없이 빛만 (2026-12-07 사용자 결정)
	var glow_cells: Array = []
	var start := grid.index(level, 0, 0)
	for k in b.width * b.height:
		var i := start + k
		var burning := grid.state[i] == FuelGrid.State.BURNING
		if not burning and p.seen_burning[i] != 1:
			continue
		var x := k % b.width
		var y := k / b.width
		var kw := 0.0
		var faded := false
		var sharp := true
		if p.is_visible(level, x, y):
			if not burning:
				continue
			kw = grid.hrr[i]
			sharp = p.is_clear(level, x, y)
		elif p.is_seen(level, x, y) and p.seen_burning[i] == 1:
			faded = true
			kw = grid.peak_kw(i) * remembered
			sharp = not p.enabled or p.seen_clear[i] == 1
		else:
			continue
		var comp := sim.fire.compartment_at(level, x, y)
		if not sharp:
			# 기억 속의 빛은 그리지 않는다 — 지금 보이는 빛만
			if not faded:
				glow_cells.append({"x": x, "y": y, "kw": kw, "room": comp.index if comp else -1, "base": 0.0, "faded": false, "full": false})
			continue
		# 플래시오버 뒤 최성기까지는 방 전체가 탄다 (화염이 천장까지 찬다)
		var full := comp != null and comp.flashed and (comp.stage == Compartment.Stage.FLASHOVER or comp.stage == Compartment.Stage.FULLY_DEVELOPED)
		cells.append({"x": x, "y": y, "kw": kw, "room": comp.index if comp else -1, "base": _furniture_height(x, y), "faded": faded, "full": full and not faded})
	_fire_bodies = FireDraw.bodies(cells, b.cell_size_m, CEILING_M)
	for f in FireDraw.bodies(glow_cells, b.cell_size_m, CEILING_M):
		f["glow_only"] = true
		_fire_bodies.append(f)
	_fire_at = {}
	for f in _fire_bodies:
		var at: Vector2 = f.pos
		var ci := clampi(floori(at.y), 0, b.height - 1) * b.width + clampi(floori(at.x), 0, b.width - 1)
		if not _fire_at.has(ci):
			_fire_at[ci] = []
		_fire_at[ci].append(f)
	return _fire_bodies


## 이 칸에 자리한 불들을 그린다 (물체 깊이 순서 안에서)
func _draw_fires_at(x: int, y: int) -> void:
	if thermal:
		return
	_fire_layout()
	var list: Array = _fire_at.get(y * sim.building.width + x, [])
	for f: Dictionary in list:
		_draw_fire_body(f)


## 불 한 채: 바닥의 주황빛 + 불빛 번짐 + 불꽃 그림 (크기는 화염 높이에 맞춘 s·m·l·xl).
## 열화상에서는 화염 모양 대신 바닥 온도 색으로만 보인다
## through > 0: 연기 상자 위에 다시 그리는 불 (연기 너머로 비치는 불 — 그 진하기로, 불꽃 그림만)
func _draw_fire_body(f: Dictionary, through := 0.0) -> void:
	if thermal:
		return
	if bool(f.get("glow_only", false)):
		if through <= 0.0:
			_draw_fire_glow_only(f)
		return
	var fade := FireDraw.num("remembered_fade", 0.4) if bool(f.faded) else 1.0
	if through > 0.0:
		fade *= through
	var at: Vector2 = f.pos
	var base_m := float(f.base_m)
	var base := proj.to_screen(at, base_m)
	var h_px := float(f.height_m) * IsoProjection.PX_PER_M
	var w_px := float(f.width_m) * IsoProjection.PX_PER_M
	var key := int(f.seed)
	# 바닥에서 1m가 화면에서 차지하는 길이 (px)
	var ground := (proj.to_screen(Vector2(1, -1), 0.0) - proj.to_screen(Vector2.ZERO, 0.0)).length() / (sqrt(2.0) * sim.building.cell_size_m)
	if not bool(f.satellite) and through <= 0.0:
		var rx := maxf(float(f.diameter_m) * 0.65, 0.3) * ground
		ShadowDraw.soft_ellipse(_ci, base, rx, rx * GROUND_RATIO, Color(1.0, 0.45, 0.1, FireDraw.num("ember_alpha", 0.4) * fade))
		# 전실 화재의 기둥은 저마다 불빛을 더하지 않는다 — 수십 개가 겹치면 방 전체가 뿌옇고 밝은 한 덩어리가 된다 (방 하나의 불빛은 _draw_room_fire 가 더한다)
		if depth == 0 and fade >= 1.0 and not bool(f.get("full", false)):
			var glow_m := float(f.width_m) * FireDraw.num("glow_per_m", 1.7) + FireDraw.num("glow_base_m", 1.6)
			_glow_spots.append([base, glow_m * ground, clampf(float(f.height_m) / CEILING_M, 0.3, 1.0), key % 9973])
	var tint := Color(1, 1, 1, fade)
	if bool(f.get("full", false)):
		# 전실 화재의 기둥 (2026-11-25): 뒤쪽 줄은 어둡고 붉게, 앞쪽 줄은 밝게 — 앞뒤 깊이가 보인다.
		# 플래시오버 순간에는 낮게 시작해 flash_surge_s 동안 제 높이로 솟는다
		var back: Array = FireDraw.style().get("full_back_tint", [0.8, 0.42, 0.3])
		var shade := float(f.get("shade", 1.0))
		tint = Color(lerpf(float(back[0]), 1.0, shade), lerpf(float(back[1]), 1.0, shade), lerpf(float(back[2]), 1.0, shade), fade)
		var room_i := int(f.get("room", -1))
		if room_i >= 0 and room_i < sim.fire.comps.size() and sim.fire.comps[room_i].flashover_tick >= 0:
			var sec := (sim.clock.tick - sim.fire.comps[room_i].flashover_tick) * SimClock.TICK_DT
			h_px *= lerpf(FireDraw.num("surge_start_ratio", 0.6), 1.0, FireDraw.flash_progress(sec))
	# 불에 붙은 연기를 먼저 (불꽃 뒤·위에 — 화염이미지처럼 불꽃이 앞에 선다). 연기 판 위에 다시 그릴 때도 그린다 — 진하기는 제 값으로
	if FxArt.fires.has(str(f.kind)):
		_draw_fire_smoke(f, h_px / IsoProjection.PX_PER_M, fade if through <= 0.0 else fade / through)
	if FxArt.draw_fire(_ci, str(f.kind), base, w_px, h_px, key, tint):
		return
	if through > 0.0:
		return
	# 구운 불꽃 그림이 없으면 예전 불꽃(셰이더로 구운 것), 그것도 없으면 도형
	if FxArt.draw_flame(_ci, base, w_px, h_px, key, Color(1, 1, 1, fade)):
		return
	var half := w_px * 0.35
	_fill(_flame_shape(base, half, proj.to_screen(at, base_m + float(f.height_m))), Color(0.95, 0.3, 0.06, 0.9 * fade))
	_fill(_flame_shape(base, half * 0.55, proj.to_screen(at, base_m + float(f.height_m) * 0.6)), Color(1.0, 0.8, 0.3, 0.95 * fade))


## 똑똑히 보이지 않는 불 (2026-12-07 사용자: 문을 열고 들어가 시야 안에 든 곳만 화염이 보여야 한다):
## 유리창 너머·짙은 연기 속의 불은 불꽃 모양 없이 바닥의 주황빛과 불빛 번짐만 (세기는 열방출률 — 클수록 넓고 밝다)
func _draw_fire_glow_only(f: Dictionary) -> void:
	var base := proj.to_screen(f.pos, 0.0)
	var ground := (proj.to_screen(Vector2(1, -1), 0.0) - proj.to_screen(Vector2.ZERO, 0.0)).length() / (sqrt(2.0) * sim.building.cell_size_m)
	var k := FireDraw.num("glow_only_strength", 0.75)
	var rx := maxf(float(f.diameter_m) * 0.8, 0.4) * ground
	ShadowDraw.soft_ellipse(_ci, base, rx, rx * GROUND_RATIO, Color(1.0, 0.42, 0.08, FireDraw.num("ember_alpha", 0.4) * k))
	if depth == 0:
		var glow_m := float(f.width_m) * FireDraw.num("glow_per_m", 1.7) + FireDraw.num("glow_base_m", 1.6)
		_glow_spots.append([base, glow_m * ground, clampf(float(f.height_m) / CEILING_M, 0.3, 1.0) * k, int(f.seed) % 9973])


## 연기 너머로 비치는 불 (2026-11-25 — 성장기의 불이 천장 연기 판에 덮여 주황 얼룩으로만 보였다): 그 방의 불을 연기 상자 위에
## fire_through_smoke 진하기로 한 번 더 그린다. 불기둥은 연기층을 뚫고 올라가고 불빛은 연기를 밝힌다 — 위에서 봐도 불의 모양이 보인다.
## 전실 화재의 방은 연기 상자를 옅게 하므로(full_smoke_cut) 다시 그리지 않는다
func _draw_fires_through_smoke(c: Compartment) -> void:
	var a := FireDraw.num("fire_through_smoke", 0.6)
	if thermal or a <= 0.0 or c.flashed:
		return
	for f: Dictionary in _fire_layout():
		if int(f.get("room", -1)) == c.index and not bool(f.get("full", false)):
			_draw_fire_body(f, a)


## 불과 함께 솟는 연기 (2026-11-25 사용자: 불꽃과 연기가 같이 움직이지 않는다 · 화염과 함께 연기도 뭉게뭉게 나와야 한다 ·
## 천장에 막혀 좌우로 퍼지는 연기 기둥 그림은 위에서 보는 화면에 맞지 않는다):
## 불꽃 끝에서 둥근 연기 덩어리가 차례로 솟아 커지며 천장 연기 속으로 들어간다. 둥근 덩어리라 어느 쪽에서 봐도 같고,
## 불꽃 자리에서 나오므로 불이 옮겨 가면 같이 옮겨 간다. 색·빠르기는 그 방의 연기 읽기(SmokeLook).
## 불이 클수록 덩어리가 많고 크다. 천장까지 찬 불(전실 화재)은 솟을 틈이 없어 그리지 않는다. flame_m = 지금 그린 불꽃 높이
func _draw_fire_smoke(f: Dictionary, flame_m: float, fade: float) -> void:
	if FxArt.puffs == null:
		return
	var full := bool(f.get("full", false))
	var tip := float(f.base_m) + flame_m * FireDraw.num("smoke_puff_from", 1.0)
	# 방 전체가 타는 불은 천장 너머로 연기가 솟는다 (잘라 본 방 위로 피어오른다), 그 전의 불은 천장 연기 속까지
	var top := maxf(tip, CEILING_M) + (FireDraw.num("smoke_full_rise_m", 1.2) if full else 0.15)
	var room_i := int(f.get("room", -1))
	var look: Dictionary = _smoke_look(sim.fire.comps[room_i]) if room_i >= 0 and room_i < sim.fire.comps.size() else {}
	var col: Color = look.get("color", Color(0.34, 0.34, 0.36))
	var width := float(f.width_m)
	var key := int(f.seed)
	var at: Vector2 = f.pos
	var cell := sim.building.cell_size_m
	var alpha := FireDraw.num("smoke_puff_alpha", 0.6) * fade * (FireDraw.num("smoke_full_alpha", 0.6) if full else 1.0)
	var t := Time.get_ticks_msec() / 1000.0 * FireDraw.num("smoke_puff_speed", 0.4) * float(look.get("rate", 1.0))
	# 불에 붙은 연기 (2026-11-25 사용자: 화염이미지처럼 — 불꽃 위에 검은 연기가 한 덩어리로 붙어 피어오른다): 불꽃 윗부분에 걸친
	# 연기 덩어리 하나가 늘 붙어 있다 (제자리에서 조금씩 부풀었다 줄어든다). 그 위로 덩어리들이 이어 솟는다
	var cap_at := float(f.base_m) + flame_m * FireDraw.num("smoke_cap_at", 0.8)
	var swell := 1.0 + 0.07 * sin(t * TAU + key)
	FxArt.draw_billow(_ci, proj.to_screen(at, cap_at), width * IsoProjection.PX_PER_M * FireDraw.num("smoke_cap_size", 1.3) * swell, key + 41,
		Color(col, alpha * FireDraw.num("smoke_cap_alpha", 0.85)))
	if top - tip < 0.25:
		return
	var n := clampi(2 + int(width / FireDraw.num("smoke_puff_per_m", 0.5)), 2, int(FireDraw.num("smoke_puff_max", 6)))
	for j in n:
		var ph := fposmod(t + float(j) / n + _rand01(key + j * 17), 1.0)
		# 솟으면서 옆으로 조금 흔들리고 퍼진다
		var sway := Vector2(sin(t * 2.1 + j * 2.3 + key), cos(t * 1.7 + j * 1.9 + key * 0.7)) * (0.12 + 0.3 * ph) * width / cell
		var pos := proj.to_screen(at + sway, lerpf(tip, top, ph))
		# 불꽃을 가리지 않게 작게 시작해 솟으면서 커진다 (처음엔 불꽃 폭의 절반)
		var size := width * IsoProjection.PX_PER_M * lerpf(0.5, 1.25, ph)
		var a := alpha * minf(1.0, ph * 5.0) * (1.0 - ph * ph * 0.55)
		if not FxArt.draw_billow(_ci, pos, size * 1.25, key + j, Color(col, a)):
			FxArt.draw_puff(_ci, pos, size, FxArt.PUFF_WHITE, key + j, Color(col, a))


func _draw_unit(ff: Firefighter, alpha: float) -> void:
	# 아직 찾지 못한 쓰러진 대원은 그리지 않는다 — 마지막 무전 위치 표시가 대신한다 (2026-12-22 사용자 결정, _draw_lost_marks)
	if ff.incapacitated and sim.rescue.ff_down.has(ff.id) and not sim.rescue.ff_located(ff.id):
		return
	var p := _shown_pos(ff, alpha)
	var squad := sim.units.squads[ff.squad_id]
	var crew := sim.units.get_crew(ff.crew_id)
	var lift := _climb_h(ff)
	var feet := proj.to_screen(p, lift)
	_pose_drawn = []
	_contact_shadow(feet, 10, 5, 0.3)
	# 들려 가는 쓰러진 대원(2인 운반)은 그 높이에 그린다 — 그림자는 바닥에
	var carried := _ff_carry_layout(ff, alpha)
	if not carried.is_empty():
		feet = proj.to_screen(p, float(carried.victim_h))
	if crew.id in selection.selected:
		# 발밑 입체 고리 (2026-12-13 사용자 결정). 팀장은 바깥 고리 하나 더 — 다시 누르면 분대 편성 둥근 버튼이 뜨는 사람 (2026-11-17)
		_select_ring(feet, ff.officer)
	# 열 스트레스가 쌓이면 붉게
	var body_color := squad.color.lerp(Color(1.0, 0.25, 0.1), clampf(ff.heat_stress, 0.0, 1.0) * 0.7)
	if ff.incapacitated:
		# 쓰러진 대원: 바닥에 누운 모습 + 경고 표시
		if not _draw_unit_sprite(ff, crew, squad, feet):
			_ci.draw_colored_polygon(_ellipse(feet, 16, 6), body_color.darkened(0.2))
			_ci.draw_circle(feet + Vector2(14, -2), UNIT_HEAD_R * 0.8, Color.WHITE)
		var warn := proj.to_screen(p, 0.9 + lift)
		_ci.draw_string(PlanStyle.font(), warn + Vector2(-40, 0), "행동 불능", HORIZONTAL_ALIGNMENT_CENTER, 80, 13, Color("ff6b6b"))
		return
	var scale := CROUCH_SCALE if ff.crouched else 1.0
	if not _draw_unit_sprite(ff, crew, squad, feet):
		_draw_figure(p, scale, body_color, SpriteArt.helmet_color(squad.type))
	# 헤드랜턴은 방금 그린 그림의 헬멧 자리·방향에서 (덧칠 층에 따로 그리므로 순서는 상관없다)
	if not thermal and _indoor_at(ff):
		_draw_lantern(ff, p, feet)
	var label := proj.to_screen(p, UNIT_LABEL_M * scale + lift)
	# 이름표: 나뉜 조는 사람마다 조 번호, 나누지 않은 분대는 말하는 사람(팀장) 위에만 분대 이름 (2026-11-16)
	if crew.solo:
		# 한 명 보내기로 나간 대원: 맡은 임무 (급수 지원·방재실 연락·장비 가져오기·복귀 중)
		_ci.draw_string(PlanStyle.font(), label + Vector2(-60, 0), sim.solo_label(crew.id), HORIZONTAL_ALIGNMENT_CENTER, 120, 12, Color("fde68a"))
	elif not sim.units.whole_squad(crew):
		_ci.draw_string(PlanStyle.font(), label + Vector2(-30, 0), str(crew.number) + _role_tag(crew), HORIZONTAL_ALIGNMENT_CENTER, 60, 12, Color.WHITE)
	elif ff == crew.speaker():
		_ci.draw_string(PlanStyle.font(), label + Vector2(-45, 0), squad.name + _role_tag(crew), HORIZONTAL_ALIGNMENT_CENTER, 90, 12, Color.WHITE)
	# 팀장(분대 지휘관): 머리 위 ★ (선착대장은 파란 헬멧 지휘관 캐릭터라 따로)
	if ff.officer:
		PlanStyle.draw_star(_ci, label + Vector2(0, -20), 7.0)
	# 할 일 없이 서 있는 분대: 앞사람 머리 위 '대기' (임무 완료 뒤 다음 지시를 기다림, 2026-11-17)
	if ff == crew.leader and not crew.solo and not sim.ems.is_ems_crew(crew.id) and sim.squad_idle(crew.id):
		_ci.draw_string(PlanStyle.font(), label + Vector2(-30, -32), "대기", HORIZONTAL_ALIGNMENT_CENTER, 60, 12, IDLE_TAG)
	# 공기 막대는 고른 분대이거나 잔량이 경고(air_warn) 아래일 때만 (2026-12-07 사용자: 늘 보이니 지저분하다 — 스타크래프트처럼 필요할 때만)
	if crew.id in selection.selected or ff.air_ratio() <= SidePanelStyle.get_default().air_warn:
		_draw_air_bar(label + Vector2(0, 4), ff)


## 헤드랜턴 빛 (2026-12-07 사용자 결정 — 대원은 헬멧에 단 헤드랜턴을 쓴다): 헬멧 높이에서 고개가 향한 쪽 앞 바닥으로 떨어지는 빛줄기 +
## 바닥에 닿는 자리의 둥근 빛. 건물 안 대원만. 그 자리 연기가 옅으면 길고 넓게,
## 짙으면 짧고 좁게 (길이 = 그 자리 연기 속 가시거리). 그림만 — 시야 계산은 Perception 그대로. 값은 data/art.json lantern
func _draw_lantern(ff: Firefighter, p: Vector2, feet: Vector2) -> void:
	var cfg: Dictionary = SpriteArt.config().get("lantern", {})
	if cfg.is_empty():
		return
	var cell := sim.building.cell_size_m
	var lo := float(cfg.get("min_len_m", 0.8))
	var hi := float(cfg.get("max_len_m", 6.0))
	var len_m := hi
	var comp := sim.fire.compartment_at(ff.level, floori(ff.pos.x), floori(ff.pos.y))
	if comp != null and comp.smoke_reaches(ff.pos):
		len_m = clampf(sim.fire.visibility_m(comp), lo, hi)
	var k := (len_m - lo) / maxf(0.01, hi - lo)
	var half := deg_to_rad(lerpf(float(cfg.get("min_angle_deg", 18.0)), float(cfg.get("max_angle_deg", 50.0)), k)) * 0.5
	# 방향 = 방금 그린 그림이 보는 쪽 (방수·검색·문 개방·운반은 걷는 방향과 다르다). 도형 대원은 걷는 방향
	var helm := Rect2()
	var k8 := int(_facing.get(ff.id, 1))
	if not _pose_drawn.is_empty():
		k8 = int(_pose_drawn[2])
		helm = (_pose_drawn[0] as SpriteArt.SpriteSet).helmet_rect(str(_pose_drawn[1]), k8, int(_pose_drawn[3]))
	# 방향·길이는 목표를 향해 천천히 따라간다 (실제 시간 — 멈춤·배속과 상관없는 화면 움직임)
	var aim := _lantern_follow(ff.id, k8 * PI / 4.0, len_m, cfg)
	var ang: float = aim[0]
	len_m = aim[1]
	k = (len_m - lo) / maxf(0.01, hi - lo)
	half = deg_to_rad(lerpf(float(cfg.get("min_angle_deg", 18.0)), float(cfg.get("max_angle_deg", 50.0)), k)) * 0.5
	var rgb: Array = cfg.get("color", [1.0, 0.95, 0.75])
	var base := Color(float(rgb[0]), float(rgb[1]), float(rgb[2]), 1.0)
	# 연기가 짙을수록 빛줄기 자체가 뿌옇게 보이고(연기 입자에 흩어짐) 바닥 빛은 흐리다. 맑으면 그 반대
	var beam_a := lerpf(float(cfg.get("beam_smoke_alpha", 0.5)), float(cfg.get("beam_alpha", 0.18)), k)
	var pool_a := lerpf(float(cfg.get("pool_smoke_alpha", 0.15)), float(cfg.get("pool_alpha", 0.45)), k)
	var start := float(cfg.get("start_m", 0.15)) / cell
	var r := len_m / cell
	var n := maxi(4, int(cfg.get("segments", 12)))
	var edge_pow := float(cfg.get("edge_power", 1.6))
	var dir := Vector2.from_angle(ang)
	# 빛이 나오는 곳 = 그림의 헬멧 앞쪽 (2026-12-08 사용자: 헬멧에서 나와야 하는데 자리가 맞지 않다 — 고정 높이 1.7m 는
	# 낮은 자세·검색·방수에서 머리와 어긋났다). 헬멧 칸 가운데에서 보는 쪽으로 헬멧 폭의 lamp_front_ratio 만큼.
	# 헬멧 칸이 없는 그림·도형 대원은 예전처럼 발밑 위 height_m (낮은 자세면 낮게)
	var src: Vector2
	if helm.has_area():
		var sdir := (proj.to_screen(p + dir, 0.0) - feet).normalized()
		src = feet + helm.get_center() + sdir * helm.size.x * float(cfg.get("lamp_front_ratio", 0.3))
	else:
		src = proj.to_screen(p + dir * start, float(cfg.get("height_m", 1.7)) * (CROUCH_SCALE if ff.crouched else 1.0))
	# 빛줄기 두 겹: 넓고 옅은 바깥 + 좁고 밝은 가운데. 가운데에서 가장자리로 갈수록 0.
	# 길이로는 헬멧(src_ratio) → 가운데쯤(mid_at, 가장 밝음) → 끝(0)으로 흐려져 바닥에서 선이 생기지 않는다.
	# 가운데 점은 헬멧과 바닥 끝을 잇는 줄 위 (투영이 1차 변환이라 화면에서 섞어도 같다)
	var mid_at := float(cfg.get("mid_at", 0.55))
	var src_k := float(cfg.get("src_ratio", 0.6))
	for layer: Array in [[1.0, 1.0], [float(cfg.get("core_ratio", 0.45)), float(cfg.get("core_alpha", 0.8))]]:
		var hw := half * float(layer[0])
		var la := beam_a * float(layer[1])
		for j in n:
			var t0 := -hw + 2.0 * hw * j / n
			var t1 := -hw + 2.0 * hw * (j + 1) / n
			var e0 := 1.0 - pow(absf(t0) / hw, edge_pow)
			var e1 := 1.0 - pow(absf(t1) / hw, edge_pow)
			var d0 := Vector2.from_angle(ang + t0)
			var d1 := Vector2.from_angle(ang + t1)
			# 가운데 점: 빛줄기를 따라 내려오는 중간 (헬멧과 바닥 끝 사이)
			# 벽·닫힌 문에서 빛이 멈춘다 (2026-12-09 사용자: 벽을 통과하지 못한다)
			var f0 := proj.to_screen(p + d0 * _lamp_ray(ff.level, p, d0, r), 0.02)
			var f1 := proj.to_screen(p + d1 * _lamp_ray(ff.level, p, d1, r), 0.02)
			var m0 := src.lerp(f0, mid_at)
			var m1 := src.lerp(f1, mid_at)
			var cm0 := Color(base, la * e0)
			var cm1 := Color(base, la * e1)
			_lanterns.append([PackedVector2Array([src, m0, m1]),
				PackedColorArray([Color(base, la * src_k * 0.5 * (e0 + e1)), cm0, cm1])])
			_lanterns.append([PackedVector2Array([m0, f0, f1, m1]),
				PackedColorArray([cm0, Color(base, 0.0), Color(base, 0.0), cm1])])
	# 바닥에 닿는 빛 웅덩이: 빛줄기 끝 쪽에 빛 방향으로 긴 타원 (가운데가 밝고 가장자리 0), 가운데 작은 밝은 점
	var across := r * sin(half) * float(cfg.get("pool_width_ratio", 0.9))
	var along := r * float(cfg.get("pool_len_ratio", 0.3))
	# 웅덩이도 벽 앞에서: 가운데는 벽까지 길이의 pool_at, 타원의 점마다 가운데에서 그 점까지 벽에 막히면 벽 앞으로 당긴다.
	# 잘린 타원은 모양이 찌그러져 한 다각형으로는 삼각형 나누기가 실패하므로 가운데에서 부채꼴 세모로 나눠 그린다
	var c0 := p + dir * minf(r * float(cfg.get("pool_at", 0.75)), _lamp_ray(ff.level, p, dir, r) * 0.85)
	var side := dir.orthogonal()
	var c0s := proj.to_screen(c0, 0.02)
	for ring: Array in [[1.0, pool_a], [float(cfg.get("hot_ratio", 0.4)), pool_a * float(cfg.get("hot_alpha", 0.9))]]:
		var s := float(ring[0])
		var mid_c := Color(base, float(ring[1]))
		var rim: Array[Vector2] = []
		for j in 17:
			var t := TAU * j / 16.0
			var q := c0 + (dir * cos(t) * along + side * sin(t) * across) * s
			var dq := q - c0
			var lq := dq.length()
			if lq > 0.01:
				q = c0 + dq / lq * _lamp_ray(ff.level, c0, dq / lq, lq)
			rim.append(proj.to_screen(q, 0.02))
		for j in 16:
			_lanterns.append([PackedVector2Array([c0s, rim[j], rim[j + 1]]),
				PackedColorArray([mid_c, Color(base, 0.0), Color(base, 0.0)])])
	# 헬멧의 작은 광원 (어두운 연기 속에서 대원 위치를 알려 주는 점)
	var lamp_px := float(cfg.get("lamp_px", 6.0))
	var lp := PackedVector2Array([src])
	var lc := PackedColorArray([Color(base, float(cfg.get("lamp_alpha", 0.9)))])
	for j in 13:
		var t := TAU * j / 12.0
		lp.append(src + Vector2(cos(t), sin(t) * 0.8) * lamp_px)
		lc.append(Color(base, 0.0))
	_lanterns.append([lp, lc])


## 헤드랜턴 방향·길이를 목표 쪽으로 천천히 옮긴다 → [방향 rad, 길이 m]. 처음 보는 대원은 바로 목표.
## 그림은 8방향이라 고개가 45°씩 바뀌는데 빛까지 그대로 따라 튀면 깜빡이는 것처럼 보였다 (2026-12-09 사용자)
func _lantern_follow(id: int, ang: float, len_m: float, cfg: Dictionary) -> Array:
	var now := Time.get_ticks_msec()
	var st: Array = _lantern_aim.get(id, [])
	if st.is_empty():
		_lantern_aim[id] = [ang, len_m, now]
		return [ang, len_m]
	var dt := clampf((now - int(st[2])) / 1000.0, 0.0, 0.25)
	var cur := float(st[0])
	var diff := wrapf(ang - cur, -PI, PI)
	var step := deg_to_rad(float(cfg.get("turn_deg_s", 240.0))) * dt
	cur = ang if absf(diff) <= step else cur + signf(diff) * step
	var l := move_toward(float(st[1]), len_m, float(cfg.get("len_m_s", 3.0)) * dt)
	_lantern_aim[id] = [cur, l, now]
	return [cur, l]


## 대원 자리 p 에서 d(단위 벡터) 쪽으로 빛이 닿는 길이(셀) — 벽·창·건물 밖 빈 곳·닫힌 문 칸에 들어서기 직전에 멈춘다. 최대 max_r.
## 칸 경계를 하나씩 넘어가며 본다 (일정 간격으로 찍으면 벽 모서리를 대각선으로 빠져나갔다)
func _lamp_ray(level: int, p: Vector2, d: Vector2, max_r: float) -> float:
	var c := Vector2i(floori(p.x), floori(p.y))
	var sx := 1 if d.x > 0.0 else -1
	var sy := 1 if d.y > 0.0 else -1
	var tdx := INF if absf(d.x) < 1e-6 else 1.0 / absf(d.x)
	var tdy := INF if absf(d.y) < 1e-6 else 1.0 / absf(d.y)
	var tx := INF if is_inf(tdx) else ((c.x + 1 - p.x) if sx > 0 else (p.x - c.x)) * tdx
	var ty := INF if is_inf(tdy) else ((c.y + 1 - p.y) if sy > 0 else (p.y - c.y)) * tdy
	while true:
		var t: float
		if tx < ty:
			t = tx
			c.x += sx
			tx += tdx
		else:
			t = ty
			c.y += sy
			ty += tdy
		if t >= max_r:
			return max_r
		if not sim.pathfinder.passable(level, c.x, c.y):
			# 벽 면에서 wall_gap_cells 앞에서 멈춘다 — 빛이 벽 그림 위로 번지지 않게
			return maxf(0.0, t - float(SpriteArt.config().get("lantern", {}).get("wall_gap_cells", 0.05)))
	return max_r


## 모은 랜턴 빛을 덧칠 층에 넘긴다 (연기 위 — 짙은 연기 속에서도 빛줄기가 보인다). 외부 화면은 외벽이 가리므로 그리지 않는다
func _draw_lanterns() -> void:
	if _lantern_layer:
		_lantern_layer.polys = [] if _outside() else _lanterns.duplicate()
		_lantern_layer.queue_redraw()
	_lanterns.clear()


## 구운 그림으로 대원 그리기 (P15). 그림이 없거나 열화상이면 false → 도형
func _draw_unit_sprite(ff: Firefighter, crew: Crew, squad: Squad, feet: Vector2) -> bool:
	var art := SpriteArt.crew_set(squad.type)
	if art == null:
		return false
	var pose := _unit_pose(ff, crew, art)
	# 헬멧 색은 출동대 종류로만 (진압 검정·구조 주황·구급 흰색). RIT·안전담당은 임무라 이름표로 (_role_tag)
	var tint := Color.WHITE.lerp(Color(1.0, 0.45, 0.35), clampf(ff.heat_stress, 0.0, 1.0) * 0.6)
	if not art.draw(_ci, pose[0], pose[1], pose[2], feet, tint, SpriteArt.helmet_color(squad.type)):
		return false
	_pose_drawn = [art, pose[0], pose[1], pose[2]]
	return true


## 대원 그림 자세 [동작, 방향, 장] — 실제 그림과 테두리(다른 층·연기 속)가 같은 것을 쓴다 (2026-11-12).
## 걷는 방향·방수 방향을 이 노드의 _facing 에 기억한다
func _unit_pose(ff: Firefighter, crew: Crew, art: SpriteArt.SpriteSet) -> Array:
	var delta := ff.pos - ff.prev_pos
	var moving := ff.level == ff.prev_level and delta.length_squared() > 0.000001
	if ff.climbing():
		# 계단을 오르내리는 중: 걷는 그림, 걷는 방향 (2026-12-10)
		var cl := _climb_layout(ff)
		if not cl.is_empty():
			moving = true
			delta = cl.dir
	var anim := "idle"
	var task := sim.rescue.task_of_crew(crew.id)
	var hose := sim.water.held_hose(crew.id)
	var door_task := sim.doors.task_of_crew(crew.id)
	if moving:
		# 걷는 방향도 여유각을 둔다 — 칸 경계에서 방향이 왔다갔다 하지 않게 (2026-11-27)
		_facing[ff.id] = _hyst_k(WALK_K_KEY - ff.id, delta * 100.0, int(_facing.get(ff.id, 1)))
	# 방향을 따로 정하는 동작 (운반): 0 이상이면 _facing 대신 쓴다
	var dir := -1
	# 진행 정도로 장을 고르는 동작 (문 개방): 0 이상이면 그 장
	var fixed_frame := -1
	if ff.incapacitated:
		anim = "down"
		# 들려·끌려 가는 쓰러진 대원: 엎드린 그림은 머리가 그림 방향 — 2인 운반은 머리가 뒷사람 쪽, 끌기는 끄는 사람 쪽
		var held := _ff_carry_layout(ff, 0.0)
		if not held.is_empty():
			dir = posmod(int(held.k) + 4, 8) if str(held.mode) == "lift" else int(held.k)
	elif not _helper_pose(ff).is_empty():
		# 소화전 급수를 둘이서 (2026-11-16 사용자): 차 옆에 남은 대원이 굴러온 호스 끝을 차 급수구에 결합한다
		var hp := _helper_pose(ff)
		anim = str(hp.anim)
		dir = int(hp.k)
		moving = false
		fixed_frame = int(hp.frame)
	elif not _ems_carry_layout(crew, art).is_empty():
		# 들것 이송 (A10, 2026-11-15 사용자가 블렌더에서 확인): 바깥은 주 들것(조장이 머리 쪽에서 밀고 짝은 발 쪽 옆에서 잡음),
		# 건물 안은 분리형 들것(둘이 앞뒤 끝을 쥐고 듦). 자리는 구울 때 적은 값 (조장 기준)
		var el := _ems_carry_layout(crew, art)
		anim = str(el.anims.get(ff.id, "cot_a"))
		dir = int(el.k)
		# 둘이 한 들것을 옮긴다 — 걷는지는 조장 걸음으로 (2026-12-20 사용자: 앞 대원이 이상하게 움직인다 — 제 걸음으로 장을 넘겨
		# 박자가 어긋나고, 멈춰 있을 때도 제자리걸음을 했다). 멈추면 첫 장으로 서 있다
		var cl := crew.leader
		moving = cl.level == cl.prev_level and (cl.pos - cl.prev_pos).length_squared() > 0.000001 and not bool(el.get("still", false))
		if not moving and anim in ["cot_a", "cot_b", "scoop_a", "scoop_b"]:
			fixed_frame = 0
	elif not _aid_layout(crew, art).is_empty():
		# 응급처치 (A9, 2026-11-15 사용자가 블렌더에서 확인): 조장은 환자 머리 옆에서 산소마스크·기도, 짝은 팔 옆에서 맥박.
		# 둘 다 두 무릎을 꿇고 앉아 숙인다. 자리는 구울 때 적은 값 (환자 가운데 기준)
		var al := _aid_layout(crew, art)
		anim = str(al.anims.get(ff.id, "aid_a"))
		dir = int(al.k)
		moving = false
	elif (ff == crew.leader or ff == crew.mate()) and sim.ems.observing(crew.id, true) >= 0 and not moving and art.frames("radio_low") > 0:
		# 구조자 관찰 (2026-12-19 사용자): 조장·짝이 구조된 사람 곁에 한쪽 무릎을 꿇고 지켜본다.
		# 관찰 그림이 아직 없어 낮은 자세 무전의 무릎 꿇은 첫 장을 빌려 쓴다 (가스 차단 자세는 용기까지 그려져 있다 — 나중에 관찰 그림을 구우면 바꾼다)
		var ov := sim.rescue.victims[sim.ems.observing(crew.id, true)]
		anim = "radio_low"
		fixed_frame = 0
		if (ov.pos - ff.pos).length_squared() > 0.0001:
			dir = SpriteArt.dir8(ov.pos - ff.pos)
	elif task is RescueSystem.CarryTask and (task as RescueSystem.CarryTask).lower_until >= 0:
		# 내려놓기 (2026-11-26): 바닥에 눕힌 요구조자 쪽을 보고 낮은 자세로 (구조대원 그림에 무릎 꿇기가 없어 낮은 자세 걷기 첫 장)
		# 2026-12-19 사용자: 숙이는 건 운반한 두 사람(조장·짝)만, lower_pose_s 동안만 — 그 뒤엔 서서 인계를 기다린다
		var lt := task as RescueSystem.CarryTask
		var lv := sim.rescue.victims[lt.target_id]
		var bowing := (ff == crew.leader or ff == crew.mate()) \
			and float(sim.clock.tick - lt.lower_start) * SimClock.TICK_DT < float(HoseDraw.style().get("lower_pose_s", 2.0))
		if bowing and art.frames("crouch_walk") > 0:
			anim = "crouch_walk"
			fixed_frame = 0
		if (lv.pos - ff.pos).length_squared() > 0.0001:
			dir = SpriteArt.dir8(lv.pos - ff.pos)
		moving = false
	elif task is RescueSystem.CarryTask and task.carrying:
		# 운반 (2026-11-15, 구조 교재 제4편 제2장 구출 및 운반): 선 자세로 갈 수 있으면 2인 운반(사지운반법 — 조장이 앞에서 다리,
		# 짝이 뒤에서 겨드랑이), 연기층 아래 낮은 자세이거나 혼자면 1인 운반(구조대상자 끌기 — 조장이 옷깃을 잡고 뒷걸음, 짝은 앞에서 길을 살핀다)
		var lay := _carry_layout(crew, 0.0)
		var k := int(lay.get("k", _facing.get(crew.leader.id, 1)))
		moving = crew.leader.level == crew.leader.prev_level and (crew.leader.pos - crew.leader.prev_pos).length_squared() > 0.000001
		if ff != crew.leader and ff != crew.mate():
			# 분대의 나머지 조원은 옆에서 같이 걷는다 (드는 사람은 선두와 그 짝 둘)
			anim = ("crouch_walk" if ff.crouched else "walk") if moving else ("crouch_walk" if ff.crouched else "idle")
			dir = k
		elif str(lay.get("mode", "")) == "lift" and art.frames("lift_f") > 0:
			anim = "lift_f" if ff == crew.leader else "lift_b"
			dir = k
		elif art.frames("drag") > 0:
			anim = "drag" if ff == crew.leader else "crouch_walk"
			dir = posmod(k + 4, 8) if ff == crew.leader else k
		else:
			# 운반 그림이 없는 묶음(예전 그림): 들고 걷기, 그것도 없으면 걷기
			anim = "carry" if art.frames("carry") > 0 else "walk"
	elif _overhaul_layout(crew, art).get("anims", {}).has(ff.id):
		# 잔불 정리 (B3, 2026-11-15 사용자가 블렌더에서 확인): 조장은 갈고리로 천장을 뜯어 내리고, 짝은 그 속을 관창으로 겨눈다
		var ol := _overhaul_layout(crew, art)
		anim = str(ol.anims.get(ff.id, "ovh_a"))
		dir = int(ol.k)
		moving = false
	elif _window_breaker(crew, art) == ff.id:
		# 창 파괴 (B2, 2026-11-15 사용자가 블렌더에서 확인): 창 옆 벽에 붙어 만능도끼 곡괭이 끝으로 창 위쪽을 옆으로 차례로 깬다
		var wl := _window_layout(crew, art)
		anim = "window_break"
		dir = int(wl.k)
		moving = false
	elif _door_opener(crew, art) == ff.id:
		# 문 확인 후 개방 (B1, 2026-11-15 사용자가 블렌더에서 확인): 문 옆 벽(손잡이 쪽)에 붙어 손등으로 문 위·가운데·아래 온도를
		# 짚고(확인하는 동안), 낮은 자세로 손잡이를 잡고 천천히 연다(여는 동안 — 진행 정도로 장을 고른다)
		var dl := _door_check_layout(crew, art)
		anim = str(dl.anim)
		dir = int(dl.k)
		moving = false
		fixed_frame = int(dl.frame)
	elif door_task != null and _forcing(door_task, ff) and art.frames("force_a") > 0 and _force_layout(door_task, crew, art).anims.has(ff.id):
		# 잠긴 문 개방 (A1, 2026-11-15 사용자가 블렌더에서 확인): 두 대원이 문틈 양쪽에 서서 빠루 끝을 문틈에 넣고
		# 몸은 그대로, 두 손으로 번갈아 젖힌다. 조장 = force_a, 짝 = force_b. 서는 자리는 _force_layout
		var lay := _force_layout(door_task, crew, art)
		anim = str(lay.anims.get(ff.id, "force_a"))
		dir = int(lay.k)
		moving = false
	elif _spray_layout(crew, art).get("anims", {}).has(ff.id):
		# 방수 (A4, 2026-11-15 사용자가 블렌더에서 확인): 관창수(조장)는 두 손으로 관창을 들고 앞굽이,
		# 관창보조는 그 뒤에서 호스를 겨드랑이에 끼고 버틴다 (2인 = spray_h, 분대 = spray_h1·h2). 물이 찬 호스는 일직선
		var sl := _spray_layout(crew, art)
		anim = str(sl.anims.get(ff.id, "spray_n"))
		dir = int(sl.ks.get(ff.id, sl.k))
		# 꺾인 곳의 3번은 호스를 정리하며 오간다 (_spray_tidy) — 걷는 동안만 걷는 그림이 움직인다
		moving = bool(sl.get("walk", {}).get(ff.id, false))
		if anim == "crouch_walk" and not moving:
			fixed_frame = 0
	elif hose and ff == crew.leader and int(_door_ready_layout(crew, art).get("id", -1)) == ff.id:
		# 문 앞 방수태세 (E4): 다른 조원이 문을 확인·개방·파괴하는 동안 관창수는 문 옆에서 낮은 자세로 관창을 문에 겨눈다 (A5 그림의 첫 장)
		var rl := _door_ready_layout(crew, art)
		anim = "spray_ln"
		dir = int(rl.k)
		moving = false
		fixed_frame = 0
	elif hose and hose.fetch_until >= 0 and _hose_fetch_layout(crew, art).get("anims", {}).has(ff.id):
		# 호스 꺼내기 (E1): 차 후면을 보고 서서 접어 쌓은 호스를 당겨 꺼낸다
		var fl := _hose_fetch_layout(crew, art)
		anim = str(fl.anims.get(ff.id, "hose_fetch_a"))
		dir = int(fl.k)
		moving = false
	elif hose and not hose.charged and _hose_carry_layout(crew, art).get("anims", {}).has(ff.id):
		# 호스 끼고 걷기 (E2·A6·E3, 2026-11-21 사용자가 블렌더에서 확인): 물이 차기 전 — 1번·2번은 접은 호스 묶음을 겨드랑이에 끼고,
		# 3번은 낮은 자세로 깔린 호스를 정리하며 따라간다. 멈춰 서 있으면 첫 장으로 서 있다
		var hl := _hose_carry_layout(crew, art)
		anim = str(hl.anims.get(ff.id, "hose_carry_a"))
		dir = int(hl.ks.get(ff.id, hl.k))
		moving = bool(hl.moving)
		if not moving:
			fixed_frame = 0
	elif hose and hose.flowing and not hose.approaching and not moving and ff == crew.leader:
		# 관창은 조장(관창수) 한 사람만 든다 — 짝은 뒤에서 서 있는다 (2026-11-12)
		anim = "spray"
		_facing[ff.id] = _spray_k(crew.id, ff.pos, hose.aim)
	elif hose and hose.flowing and not hose.approaching and not moving:
		_facing[ff.id] = SpriteArt.dir8(hose.aim - ff.pos)
		# 방수 줄에 들지 못한 조원도 건물 안에서는 낮은 자세로 (관창수·관창보조의 건물 안 방수는 늘 무릎 — 2026-11-26, 3번만 서 있었다 2026-12-07)
		if _indoor_at(ff) and art.frames("crouch_walk") > 0:
			anim = "crouch_walk"
			fixed_frame = 0
	elif task is RescueSystem.SearchTask and _search_layout(crew, art).get("anims", {}).has(ff.id):
		# 인명검색 이동 (A7, 2026-11-15 사용자가 블렌더에서 확인): 둘 다 낮은 자세로, 조장은 만능도끼로 앞바닥을 두드리며
		# 더듬고, 짝은 조장 공기호흡기 아래를 잡고 뒤따른다. 짝 자리는 구울 때 적은 값
		var sl := _search_layout(crew, art)
		anim = str(sl.anims.get(ff.id, "search_a"))
		dir = int(sl.ks.get(ff.id, sl.k))
	elif not _gas_layout(crew, art).is_empty() and ff == crew.leader:
		# 가스 차단 (B6, 2026-11-16 사용자가 블렌더에서 확인): LPG 용기 앞에 쪼그려 앉아 밸브 손잡이를 시계 방향으로 돌려 잠근다
		var gl := _gas_layout(crew, art)
		anim = "gas_off"
		dir = int(gl.k)
		moving = false
	elif ff == crew.leader and _crew_pulls_fan(crew, art):
		# 안쪽 문 송풍기 끌기 (2026-12-09 사용자): 조장이 바퀴 달린 송풍기를 오른손으로 끌고 간다 — 송풍기는 그림 안에 있다.
		# 멈춰 있어도 첫 장으로 (송풍기가 사라지지 않게)
		anim = "fan_pull"
		if not moving:
			fixed_frame = 0
	elif ff.swap_timer > 0.0 and not moving and art.frames("scba_swap") > 0:
		# 공기호흡기 용기 교체 (B5, 2026-11-16 사용자가 블렌더에서 확인): 각자 앉아 등지게를 바닥에 놓고 공병을 바꾼다
		anim = "scba_swap"
	elif task is RescueSystem.SearchTask and not moving:
		anim = "search"
	elif moving:
		anim = "crouch_walk" if ff.crouched else "walk"
	elif ff.crouched:
		anim = "crouch_walk"
	# 무전 보고 (A8, 2026-11-15 사용자가 블렌더에서 확인): 이 조가 지금 무전을 보내고 있으면, 손이 비어 멈춰 있는 조장이
	# 무전기를 입 앞에 대고 말한다 — 누가 말하는지 보이게. 방수·문 개방·운반 중에는 그 동작을 그대로 둔다
	# 말하는 사람 = 팀장(분대 지휘관), 팀장이 없으면 선두 (2026-11-16 결정)
	if ff == crew.speaker() and not moving and anim in ["idle", "crouch_walk", "search"] and art.frames("radio") > 0 and _talking(crew):
		anim = "radio_low" if ff.crouched and art.frames("radio_low") > 0 else "radio"
	# 구급가방 (2026-11-15 사용자): 구급대 조의 짝(두 번째 대원)이 오른손에 들고 다닌다
	if ff == crew.partner and anim in ["idle", "walk"] and art.frames(anim + "_bag") > 0:
		anim += "_bag"
	if smooth:
		# 새 자리로 옮겨 서는 중: 서 있는 자세 대신 걷는 그림으로, 가는 쪽을 보고 (2026-11-27)
		var gap := _settle_gap(ff)
		if not moving and not anim in NO_SETTLE_ANIMS and gap.length() * sim.units.cell_size_m > float(HoseDraw.style().get("settle_pose_m", 0.2)):
			# 낮은 방수(spray_l*) 뒤 자리 옮김도 건물 안에서만 낮은 자세 (밖에서는 서서 걷는다 — 2026-11-30)
			anim = "crouch_walk" if ff.crouched or (anim.begins_with("spray_l") and _indoor_at(ff)) else "walk"
			dir = _hyst_k(SETTLE_DIR_KEY - ff.id, gap, int(_facing.get(ff.id, 1)))
			moving = true
			fixed_frame = -1
		# 한순간 바뀌었다 돌아오는 동작은 걸러낸다 (걷기 시작은 바로)
		var held := _hold_anim(ff.id, anim, moving)
		if held != anim:
			anim = held
			fixed_frame = -1
	var frame := 0
	# 여럿이 한 장면으로 구운 동작(문 개방·2인 운반)은 조장 기준 같은 박자로 — 구울 때 맞춘 엇갈림이 그대로 보이게
	var phase := (crew.leader.id if anim in PAIRED_ANIMS else ff.id) * 0.37
	if moving or anim in ["idle", "idle_bag", "spray", "search", "force_a", "force_b", "radio", "radio_low", "door_feel", "window_break", "scba_swap", "gas_off"] or anim in PAIRED_ANIMS:
		frame = SpriteArt.frame_at(anim, art.frames(anim), phase)
		# 실제로 걷는 중이면 걸은 거리로 장을 넘긴다 — 발이 바닥과 맞게 (짝 동작은 앞사람 걸음에 맞춘다)
		var walker := crew.leader if anim in PAIRED_ANIMS else ff
		if moving and walker.level == walker.prev_level and walker.pos != walker.prev_pos:
			var by_dist: int = SpriteArt.frame_by_distance(anim, art.frames(anim), walker.walked_cells * sim.units.cell_size_m, phase)
			if by_dist >= 0:
				frame = by_dist
	if fixed_frame >= 0:
		frame = fixed_frame
	return [anim, dir if dir >= 0 else int(_facing.get(ff.id, 1)), frame]


## 여럿이 한 장면으로 구운 동작 (프레임을 조장 기준으로 맞춘다)
const PAIRED_ANIMS := ["hose_fetch_a", "hose_fetch_b", "hose_carry_a", "hose_carry_b", "hose_tidy", "force_a", "force_b", "lift_f", "lift_b", "drag", "spray_n", "spray_h", "spray_h1", "spray_h2",
	"spray_ln", "spray_lh", "spray_lh1", "spray_lh2", "search_a", "search_b", "aid_a", "aid_b",
	"cot_a", "cot_b", "scoop_a", "scoop_b", "ovh_a", "ovh_b"]


## 잔불 정리 배치 (B3): 그 조가 잔불 정리를 맡아 그 방에 멈춰 있으면 {k, anims {대원 id: 동작}, spots {짝 id: 칸 좌표}}, 아니면 빈 것.
## 기준점 = 조장 (조장 자리 그대로, 짝은 구울 때 적은 자리). 방향 = 조장이 마지막으로 본 쪽
func _overhaul_layout(crew: Crew, art: SpriteArt.SpriteSet, alpha := 0.0) -> Dictionary:
	if crew == null or art == null or art.frames("ovh_a") <= 0 or sim.rekindle.tasks.is_empty():
		return {}
	var t := sim.rekindle.task_of_crew(crew.id)
	var lead := crew.leader
	if t == null or lead.incapacitated or lead.is_moving():
		return {}
	var room := sim.fire.compartment_at(lead.level, floori(lead.pos.x), floori(lead.pos.y))
	if room == null or room.index != t.room:
		return {}
	var k := int(_facing.get(lead.id, 1))
	var facing := Vector2.RIGHT.rotated(k * PI / 4.0)
	var out := {"k": k, "anims": {lead.id: "ovh_a"}, "spots": {}}
	var mate := crew.partner
	if mate != null and not mate.incapacitated and mate.level == lead.level:
		out.anims[mate.id] = "ovh_b"
		out.spots[mate.id] = stand_spot(UnitsView.display_pos(lead, alpha), facing, art.stand("ovh_b"), sim.units.cell_size_m)
	return out


## 문 확인 후 개방 배치 (B1): 그 조가 문을 열기 전 확인 중(door_feel)이거나 잠기지 않은 문을 여는 중(door_open)이면
## {k 문을 보는 방향, opener 여는 대원 id, anim, frame(여는 중의 장, 확인 중은 -1), spot 서는 자리}, 아니면 빈 것.
## 여는 사람 = 짝(없으면 조장) — 조장(관창수)은 문 앞에서 기다린다. 기준점 = 문 가운데
func _door_check_layout(crew: Crew, art: SpriteArt.SpriteSet) -> Dictionary:
	if crew == null or art == null or art.frames("door_feel") <= 0:
		return {}
	var door: Opening = null
	var anim := "door_feel"
	var frame := -1
	var dt := sim.doors.task_of_crew(crew.id)
	if dt != null and dt.stacked(crew.id):
		dt = null
	# 창을 깨는 작업(배연·진입구 개척)은 문 확인·개방이 아니다 — 깨는 사람은 조장 하나, 짝은 옆에 서 있는다
	# (2026-12-22 사용자: 창을 깨는 동안 다른 대원이 창을 문처럼 더듬었다)
	if dt != null and dt.opening != null and dt.opening.kind == Opening.Kind.WINDOW:
		return {}
	if dt != null and dt.open and dt.opening != null and not dt.opening.locked and not dt.waiting_people:
		door = dt.opening
		anim = "door_open"
		var n := art.frames("door_open")
		frame = clampi(int(dt.progress / maxf(dt.required, 0.001) * n), 0, n - 1)
	else:
		door = sim.cards.checking_door(crew.id)
	if door == null or door.cells.is_empty():
		return {}
	var opener := crew.partner if crew.partner != null and not crew.partner.incapacitated else crew.leader
	if opener.incapacitated or opener.level != door.level or opener.is_moving() or opener.pos.distance_to(door_center(door)) > 3.5:
		return {}
	var fr := force_frame(door, opener.pos)
	return {"k": fr.k, "opener": opener.id, "anim": anim, "frame": frame,
		"spot": stand_spot(door_center(door), fr.facing, art.stand(anim), sim.units.cell_size_m)}


## 창 파괴 배치 (B2): 그 조가 창을 깨는 중이면 {k 창을 보는 방향, breaker 깨는 대원 id(조장), spot 서는 자리}, 아니면 빈 것.
## 기준점 = 창 가운데. 구울 때 적은 자리(창의 왼쪽 옆)
func _window_layout(crew: Crew, art: SpriteArt.SpriteSet) -> Dictionary:
	if crew == null or art == null or art.frames("window_break") <= 0 or sim.doors.tasks.is_empty():
		return {}
	var t := sim.doors.task_of_crew(crew.id)
	if t == null or t.stacked(crew.id) or t.opening == null or t.opening.kind != Opening.Kind.WINDOW or t.opening.cells.is_empty() or t.waiting_people:
		return {}
	var ff := crew.leader
	if ff.incapacitated or ff.level != t.opening.level or ff.is_moving() or ff.pos.distance_to(door_center(t.opening)) > 3.5:
		return {}
	var fr := force_frame(t.opening, ff.pos)
	return {"k": fr.k, "breaker": ff.id, "spot": stand_spot(door_center(t.opening), fr.facing, art.stand("window_break"), sim.units.cell_size_m)}


## 가스 차단 배치 (B6): 그 조가 가스 밸브 차단을 맡아 밸브 곁에 멈춰 있으면 {k, spot 조장 자리}, 아니면 빈 것.
## 기준점 = 밸브 칸(LPG 용기). 조장은 다가온 쪽에서 용기를 본다
func _gas_layout(crew: Crew, art: SpriteArt.SpriteSet) -> Dictionary:
	if crew == null or art == null or art.frames("gas_off") <= 0 or not sim.gas.workers.has(crew.id):
		return {}
	var lead := crew.leader
	var valve := Vector2(sim.gas.valve) + Vector2(0.5, 0.5)
	if lead.incapacitated or lead.is_moving() or lead.level != 1 or lead.pos.distance_to(valve) > 2.0:
		return {}
	var away := lead.pos - valve
	if away.length_squared() < 0.0001:
		away = Vector2.DOWN
	var st := art.stand("gas_off")
	var phi := away.angle() - atan2(float(st.get("right_m", 0.0)), float(st.get("fwd_m", 0.0)))
	var k := posmod(roundi(phi / (PI / 4.0)), 8)
	return {"k": k, "spot": stand_spot(valve, Vector2.RIGHT.rotated(k * PI / 4.0), st, sim.units.cell_size_m)}


## 문 앞 방수태세 자리 (E4): 문 가운데(center)에서 대원 쪽으로 back(칸)만큼 물러나고, 문을 여는 사람(opener_spot)의 반대쪽 옆으로
## side(칸)만큼 비킨 곳. 여는 사람이 없거나(문 파괴 — 두 사람이 문틈 양쪽에 선다) 가운데에 있으면 비키지 않는다.
## facing = 대원 쪽에서 문을 보는 방향
static func door_ready_spot(center: Vector2, facing: Vector2, opener_spot: Variant, back: float, side: float) -> Vector2:
	var right := facing.rotated(PI / 2.0)
	var away := 0.0
	if opener_spot is Vector2:
		away = -signf(((opener_spot as Vector2) - center).dot(right))
	return center - facing * back + right * away * side


## 문 앞 방수태세 배치 (E4 — 화재1 화점실 진입 '문의 측면에 위치해 엄호방수하면서 서서히 문을 개방', '방수태세를 갖춘 후 개방'):
## 수관을 가진 조가 문을 확인·개방·파괴하는 동안, 그 일을 하지 않는 관창수(선두)가 문 옆에서 낮은 자세로 관창을 문에 겨누고 기다린다.
## 새 그림 없이 낮은 자세 방수(A5 spray_ln)의 첫 장을 쓴다 (2026-11-21 결정). → {id 관창수, k 방향, spot 자리} 또는 빈 것
func _door_ready_layout(crew: Crew, art: SpriteArt.SpriteSet) -> Dictionary:
	if crew == null or art == null or art.frames("spray_ln") <= 0:
		return {}
	if sim.doors.tasks.is_empty() and sim.cards.checking_door(crew.id) == null:
		return {}
	var h := sim.water.held_hose(crew.id)
	if h == null or h.to_outlet or h.fetch_until >= 0:
		return {}
	var lead := crew.leader
	if lead == null or lead.incapacitated or lead.is_moving():
		return {}
	var door: Opening = null
	var opener_spot: Variant = null
	var busy: Array = []
	var dt := sim.doors.task_of_crew(crew.id)
	var dl := _door_check_layout(crew, art)
	if not dl.is_empty():
		door = dt.opening if dt != null and dt.open and dt.opening != null and not dt.opening.locked and not dt.waiting_people else sim.cards.checking_door(crew.id)
		busy = [int(dl.opener)]
		opener_spot = dl.spot
	elif dt != null and _forcing(dt, lead) and art.frames("force_a") > 0:
		door = dt.opening
		busy = _force_layout(dt, crew, art).anims.keys()
	if door == null or door.kind != Opening.Kind.DOOR or door.cells.is_empty() or lead.id in busy:
		return {}
	var center := door_center(door)
	if lead.level != door.level or lead.pos.distance_to(center) > 3.5:
		return {}
	# 자리는 문 개방 분대 배치(경첩 쪽, 문 정면 띠 밖 — 2026-11-24)를 따른다
	var tl := _door_team_layout(crew, art)
	var spot: Vector2
	if tl.get("spots", {}).has(lead.id):
		spot = tl.spots[lead.id]
	else:
		var st := HoseDraw.style()
		var cell_m := sim.units.cell_size_m
		var fr := force_frame(door, lead.pos)
		spot = door_ready_spot(center, fr.facing, opener_spot, float(st.get("ready_back_m", 1.1)) / cell_m, float(st.get("ready_side_m", 0.4)) / cell_m)
	return {"id": lead.id, "k": SpriteArt.dir8(center - spot), "spot": spot}


## 경첩 쪽 (칸 좌표의 단위 벡터, facing = 대원 쪽에서 문을 보는 방향). 문을 여는 사람은 손잡이 쪽 벽에 붙어 연다 —
## B1 문 확인(door_feel)을 구울 때 선 쪽(right_m 부호)이 손잡이 쪽이므로 그 반대
func _hinge_dir(facing: Vector2, art: SpriteArt.SpriteSet) -> Vector2:
	var right := facing.rotated(PI / 2.0)
	var r := -0.7
	if art != null and art.frames("door_feel") > 0:
		r = float(art.stand("door_feel").get("right_m", -0.7))
	return -right * (signf(r) if r != 0.0 else -1.0)


## 문 개방 때 분대 배치 (2026-11-24 사용자 결정 — 화재1 p.134 '문의 측면에 위치해 엄호방수하면서 서서히 문을 개방',
## p.215 '문을 개방하는 대원 및 관창의 위치는 정면을 피한다', p.217 '관창수는 문의 측면에서 주수', 관창수는 경첩 쪽):
## 문 일(확인·개방·파괴)을 하지 않는 조원은 문 정면 띠(문 폭 + 양옆 door_front_margin_m) 밖 경첩 쪽에 줄을 선다 —
## 선두(관창수)가 맨 앞(문에서 nozzle_door_back_m), 그 뒤로 관창보조(door_assist_gap_m), 나머지(팀장 등)(door_rest_gap_m씩).
## 그 조가 문을 여는 분대로서 문 일을 하고 있을 때만 → {door, facing, k 문을 보는 방향, spots {대원 id: 칸}}, 아니면 빈 것
func _door_team_layout(crew: Crew, art: SpriteArt.SpriteSet) -> Dictionary:
	if crew == null or art == null:
		return {}
	var door: Opening = null
	var dt := sim.doors.task_of_crew(crew.id)
	if dt != null and not dt.stacked(crew.id) and dt.open and dt.opening != null and not dt.waiting_people:
		door = dt.opening
	if door == null:
		door = sim.cards.checking_door(crew.id)
	if door == null or door.kind != Opening.Kind.DOOR or door.cells.is_empty():
		return {}
	var lead := crew.leader
	if lead == null or lead.incapacitated or lead.is_moving() or lead.level != door.level:
		return {}
	var center := door_center(door)
	if lead.pos.distance_to(center) > 3.5:
		return {}
	# 문 일을 하는 사람 (여는 사람 · 부수는 두 사람)은 뺀다
	var busy: Array = []
	var dl := _door_check_layout(crew, art)
	if not dl.is_empty():
		busy.append(int(dl.opener))
	if dt != null and not dt.stacked(crew.id) and _forcing(dt, lead) and art.frames("force_a") > 0:
		busy.append_array(_force_layout(dt, crew, art).anims.keys())
	var st := HoseDraw.style()
	var cell_m := maxf(0.01, sim.units.cell_size_m)
	var fr := force_frame(door, lead.pos)
	var facing: Vector2 = fr.facing
	var hinge := _hinge_dir(facing, art)
	var side := (door.cells.size() * cell_m * 0.5 + float(st.get("door_front_margin_m", 0.3))) / cell_m
	var back := float(st.get("nozzle_door_back_m", 1.0)) / cell_m
	var gap1 := float(st.get("door_assist_gap_m", 0.9)) / cell_m
	var gap2 := float(st.get("door_rest_gap_m", 0.8)) / cell_m
	# 줄 순서: 선두(관창수) → 일하는 조원 → 팀장(일하지 않는 지휘자)
	var order: Array[Firefighter] = [lead]
	for ff in crew.workers():
		if not ff in order:
			order.append(ff)
	for ff in crew.members():
		if not ff in order:
			order.append(ff)
	var spots := {}
	var n := 0
	for ff in order:
		if ff.incapacitated or ff.id in busy or ff.level != door.level:
			continue
		var d := back + (0.0 if n == 0 else gap1 + gap2 * (n - 1))
		spots[ff.id] = center - facing * d + hinge * side
		n += 1
	if spots.is_empty():
		return {}
	var first: Vector2 = spots.values()[0]
	return {"door": door, "facing": facing, "k": SpriteArt.dir8(center - first), "spots": spots}


## 문을 여는(확인·개방·파괴) 조의 선두가 그 일을 하지 않을 때 기다리는 자리 (방수태세가 없는 조 — 구조대 등).
## 방수태세 자리(door_ready_spot)와 같은 곳: 문에서 ready_back_m 물러나 여는 사람의 반대쪽 옆.
## 2026-11-24 — 선두가 실제 자리(문 앞 작업 칸)에 그대로 그려져 문틈 옆에서 문을 부수는 조원과 겹쳤다. 아니면 null
func _door_lead_wait_spot(crew: Crew, art: SpriteArt.SpriteSet) -> Variant:
	if crew == null or art == null:
		return null
	var lead := crew.leader
	if lead == null or lead.incapacitated or lead.is_moving():
		return null
	if not _door_ready_layout(crew, art).is_empty():
		return null
	var door: Opening = null
	var opener_spot: Variant = null
	var dt := sim.doors.task_of_crew(crew.id)
	var dl := _door_check_layout(crew, art)
	if not dl.is_empty():
		if int(dl.opener) == lead.id:
			return null
		door = dt.opening if dt != null and not dt.stacked(crew.id) and dt.opening != null else sim.cards.checking_door(crew.id)
		opener_spot = dl.spot
	elif dt != null and _forcing(dt, lead) and art.frames("force_a") > 0:
		if _force_layout(dt, crew, art).anims.has(lead.id):
			return null
		door = dt.opening
	if door == null or door.kind != Opening.Kind.DOOR or door.cells.is_empty():
		return null
	var center := door_center(door)
	if lead.level != door.level or lead.pos.distance_to(center) > 3.5:
		return null
	var tl := _door_team_layout(crew, art)
	if tl.get("spots", {}).has(lead.id):
		return tl.spots[lead.id]
	var st := HoseDraw.style()
	var cell_m := sim.units.cell_size_m
	var fr := force_frame(door, lead.pos)
	return door_ready_spot(center, fr.facing, opener_spot, float(st.get("ready_back_m", 1.1)) / cell_m, float(st.get("ready_side_m", 0.4)) / cell_m)


## 창을 깨는 대원 id (없으면 -1)
func _window_breaker(crew: Crew, art: SpriteArt.SpriteSet) -> int:
	var wl := _window_layout(crew, art)
	return int(wl.breaker) if not wl.is_empty() else -1


## 문을 확인·여는 대원 id (없으면 -1)
func _door_opener(crew: Crew, art: SpriteArt.SpriteSet) -> int:
	var dl := _door_check_layout(crew, art)
	return int(dl.opener) if not dl.is_empty() else -1


## 운전원 작업 (2026-11-16 사용자 결정, SOP 205): 차가 소화전 점령·급수 연결을 하는 동안만 운전원이 내려 직접 호스를 연결한다.
## 시간 순서 단계마다 동작·자리(_driver_plan, data/art.json driver_timing). 사람마다 {anim, k, frame, pos, depth}:
## driver = 이 차 운전원, helper = 둘이서 할 때 차 옆 조의 조장(차 쪽 결합), other = 급수받는 펌프차 운전원.
## hose = 굴려 펴는 중·편 뒤의 호스가 놓인 길 (셀 좌표 점들). 작업이 없으면 빈 것
func _driver_layout(v: Vehicle) -> Dictionary:
	if v != null and v.work.is_empty() and not v.away and not thermal:
		return _pump_operator(v)
	if v == null or v.work.is_empty() or v.away or thermal:
		return {}
	var dart := SpriteArt.get_set(str(SpriteArt.config().get("driver", "")))
	if dart == null:
		return {}
	var kind := str(v.work.kind)
	if kind == "fan" or kind == "fan_return":
		return _fan_driver_layout(v, dart)
	var helper := int(v.work.get("helper", -1))
	var a := Vector2.ZERO
	var b := Vector2.ZERO
	var a_body := v.pos
	var b_body := Vector2.ZERO
	var other_v: Vehicle = null
	var cell := sim.building.cell_size_m
	# fwd = 호스가 펴지는 길 (이 차 결합 자리 a → 상대 b). 소화전 쪽 길은 소화전에서 시작하므로 뒤집는다
	var fwd := PackedVector2Array()
	if kind == "hydrant" or kind == "hose_return":
		var hi := int(v.work.target)
		if hi < 0 or hi >= sim.building.hydrants.size():
			return {}
		b = Vector2(sim.building.hydrants[hi]) + Vector2(0.5, 0.5)
		# 차 쪽 결합 자리: 펌프차는 후면 보수구 (2026-11-21)
		a = HoseDraw.intake_point(v, b)
		b_body = b
		fwd = HoseDraw.supply_wavy(HoseDraw.supply_route(v, b, cell), cell, v.id)
		fwd.reverse()
	elif kind == "supply":
		other_v = sim.units.get_vehicle(int(v.work.target))
		if other_v == null:
			return {}
		# 물탱크차 후면에서 펌프차 후면으로 (두 차 모두 후면에 결합 — 2026-11-21)
		b = HoseDraw.intake_point(other_v, v.rear_point())
		a = HoseDraw.intake_point(v, b)
		b_body = other_v.pos
		fwd = HoseDraw.supply_wavy(HoseDraw.supply_between(v, other_v, cell), cell, v.id)
	else:
		return {}
	var total := maxf(0.1, float(v.work.total))
	var elapsed := clampf(sim.water.work_progress(v), 0.0, 1.0) * total
	var length_m := VentSystem.route_length(fwd) * cell
	var plan := _driver_plan(kind, helper >= 0, total, int(v.work.get("lengths", 1)), length_m)
	var out := {}
	for who: String in ["driver", "helper"]:
		if not plan.has(who):
			continue
		var art := dart if who != "helper" else SpriteArt.crew_set("진압대")
		var placed := _driver_step(plan[who], elapsed, art, a, b, a_body, b_body, kind, v.id, fwd)
		if not placed.is_empty():
			out[who] = placed
	if kind == "hydrant" and helper >= 0:
		out.helper_crew = helper
	if other_v != null:
		out.other_vehicle = other_v.id
	# 호스: 굴리는 동안 차에서 상대 쪽으로 호스 뭉치가 굴러가며 늘어나고, 다 편 뒤에는 끝까지 (복귀 때는 물이 찬 호스를 따로 그린다)
	var roll: Vector2 = plan.roll
	out.roll = roll
	if kind != "hose_return" and elapsed >= roll.x:
		var f := clampf((elapsed - roll.x) / maxf(0.001, roll.y - roll.x), 0.0, 1.0)
		out.hose = HoseDraw.cut(fwd, f)
		if f < 1.0:
			var along := f * VentSystem.route_length(fwd)
			out.roll_disc = {"pos": VentSystem.route_at(fwd, along), "dir": VentSystem.route_dir(fwd, along), "left": 1.0 - f, "turned_m": along * cell}
	return out


## 운전원 작업 순서 (2026-12-10 사용자 결정 — 예전: 진행률 구간 표 art.json driver_steps).
## 굴림(1본 roll_s_per_length 초)과 걸음(driver_walk_mps)은 실제 시간이고, 남는 시간을 결합·모래 빼기·열기에 나눈다 — 작업 총시간(task_times)은 그대로.
##   소화전 혼자: 차에 결합 → 굴림 → 호스 따라 소화전으로 → 모래 빼기 → 결합 → 엶 (이어서 hose_return = 호스 따라 조작반으로)
##   소화전 둘:   (운전원) 굴림 → 소화전으로 → 모래 빼기 → 결합 → 엶 / (차 옆 조장) 그동안 차에 결합
##   물탱크차 → 펌프차: 물탱크차에 결합 → 굴림 → 펌프차로 걸어가 결합 → 되돌아와 방수구를 엶
## → {driver: [[끝 초, 동작, 자리]…], helper: […], roll: Vector2(굴림 시작 초, 끝 초)}. 자리 = at_a·at_b·roll·walk_fwd·walk_back·""(안 보임)
func _driver_plan(kind: String, pair: bool, total: float, lengths: int, length_m: float) -> Dictionary:
	var cfg: Dictionary = SpriteArt.config().get("driver_timing", {})
	var walk_s := length_m / maxf(0.1, float(sim.water._tt.get("driver_walk_mps", 1.2)))
	if kind == "hose_return":
		return {"driver": [[total, "walk", "walk_back"]], "roll": Vector2(-1.0, -1.0)}
	var roll_s := float(cfg.get("roll_s_per_length", 1.5)) * maxi(1, lengths)
	var walks := 2 if kind == "supply" else 1
	# 굴림·걸음이 총시간을 넘으면 줄인다 (결합할 틈은 남긴다)
	var fixed := roll_s + walk_s * walks
	var room := total * float(cfg.get("fixed_max_ratio", 0.85))
	if fixed > room:
		roll_s *= room / fixed
		walk_s *= room / fixed
	var rest := maxf(0.0, total - roll_s - walk_s * walks)
	var shares: Dictionary = cfg.get("shares", {})
	var sh: Dictionary = shares.get(kind + ("_pair" if pair and kind == "hydrant" else ""), {})
	var steps: Array = []
	if (kind == "hydrant" and not pair) or kind == "supply":
		_push_step(steps, rest * float(sh.get("couple_a", 0.3)), "cpl_mid", "at_a")
	var roll := Vector2(_steps_end(steps), _steps_end(steps) + roll_s)
	_push_step(steps, roll_s, "roll_out", "roll")
	_push_step(steps, walk_s, "walk", "walk_fwd")
	if kind == "supply":
		_push_step(steps, rest * float(sh.get("couple_b", 0.4)), "cpl_mid", "at_b")
		_push_step(steps, walk_s, "walk", "walk_back")
		_push_step(steps, maxf(0.0, total - _steps_end(steps)), "open", "at_a")
	else:
		_push_step(steps, rest * float(sh.get("flush", 0.2)), "open", "at_b")
		_push_step(steps, rest * float(sh.get("couple_b", 0.3)), "cpl_low", "at_b")
		_push_step(steps, maxf(0.0, total - _steps_end(steps)), "open", "at_b")
	var out := {"driver": steps, "roll": roll}
	if pair and kind == "hydrant":
		# 차 옆 조장: 운전원이 굴리고 걷는 동안 차 쪽 결합, 그 뒤에는 제자리로 (조 그림으로 돌아간다)
		out.helper = [[roll.y + walk_s, "cpl_mid", "at_a"], [total + 1.0, "", ""]]
	return out


## 펌프 조작 (2026-11-26, SOP 206-1.1 "운전원은 화재 현장을 볼 수 있는 방향에서 펌프를 조작"): 펌프차가 물을 보내는 동안
## (그 차의 호스가 충수·방수 중이거나, 소화전·물탱크차 급수가 이어져 있을 때) 운전원이 차 후면 조작반 곁에 서서 건물 쪽을 본다.
## 전에는 급수 연결 작업이 끝나면 운전원이 보이지 않았다. → {"driver": {anim, k, frame, pos, depth}} 또는 빈 것
func _pump_operator(v: Vehicle) -> Dictionary:
	if not v.is_pump() or sim.units.squads[v.squad_id].type == "구급대":
		return {}
	var pumping := v.hydrant >= 0
	if not pumping:
		for h in sim.water.hoses:
			if h.vehicle_id == v.id and (h.charged or h.flowing):
				pumping = true
				break
	if not pumping:
		for o in sim.units.vehicles:
			if o.supply_to == v.id:
				pumping = true
				break
	if not pumping:
		return {}
	var dart := SpriteArt.get_set(str(SpriteArt.config().get("driver", "")))
	if dart == null:
		return {}
	var pos := v.rear_point(float(HoseDraw.style().get("pump_operator_behind_m", 0.7)) / sim.building.cell_size_m)
	var site := Vector2(sim.building.footprint(_first_level).get_center())
	var k := SpriteArt.dir8(site - pos) if (site - pos).length_squared() > 0.01 else 0
	var frame := SpriteArt.frame_at("idle", dart.frames("idle"), v.id * 0.37)
	return {"driver": {"anim": "idle", "k": k, "frame": frame, "pos": pos, "depth": pos.x + pos.y}}


## 송풍기를 나르는 운전원 (2026-12-08): 자기 차 후면 → 송풍기 실린 차 후면(꺼냄) → 문 앞으로 → 놓고 켬 → 자기 차로 복귀.
## 2026-12-09 사용자: 운전원 1명이 바퀴 달린 송풍기를 끌고 간다 — 끄는 구간은 구운 그림 fan_pull(송풍기가 그림 안에 있다).
## 운전원은 송풍기 자리에서 art.json ppv_pull 만큼 앞·왼쪽에 선다 (구운 그림 안의 송풍기가 송풍기 자리에 오게)
func _fan_driver_layout(v: Vehicle, dart: SpriteArt.SpriteSet) -> Dictionary:
	var walk_frame := SpriteArt.frame_at("walk", dart.frames("walk"), v.id * 0.37)
	if str(v.work.kind) == "fan_return":
		var from: Vector2 = v.work.get("from", v.pos)
		var back: PackedVector2Array = v.work.get("route", PackedVector2Array([from, v.rear_point(1.0)]))
		var d := clampf(sim.water.work_progress(v), 0.0, 1.0) * VentSystem.route_length(back)
		var at := VentSystem.route_at(back, d)
		return {"driver": {"anim": "walk", "k": SpriteArt.dir8(VentSystem.route_dir(back, d)), "frame": walk_frame, "pos": at, "depth": at.x + at.y}}
	var f := sim.vent.fan_of_vehicle(v.id)
	if f == null or f.plan.is_empty():
		return {}
	var slot := int(v.work.get("slot", 0))
	var prog := 1.0 - f.remain / maxf(0.1, f.total)
	var p: Array = f.plan.p
	var a: Vector2 = f.plan.a
	var b: Vector2 = f.plan.b
	var rears: Array = f.plan.rears
	var rear: Vector2 = rears[mini(slot, rears.size() - 1)]
	var w := (b - a).normalized() if (b - a).length_squared() > 0.0001 else f.dir
	var pulling := dart.frames("fan_pull") > 0
	var beside := w.orthogonal() * (1.15 if slot == 0 else -1.15) if f.carriers.size() >= 2 else -w * 1.0
	if pulling:
		beside = pull_lead(w, sim.building.cell_size_m)
	var anim := "walk"
	var at := a + beside
	var k := SpriteArt.dir8(w)
	var frame := walk_frame
	if prog < float(p[0]):
		# 꺼내기: 자기 차에서 송풍기 실린 차 뒤로 걸어온 뒤 꺼낸다
		var walked := prog * f.total * sim.vent.carry_cps()
		var fetches: Array = f.plan.get("fetch", [])
		var walk: PackedVector2Array = fetches[mini(slot, fetches.size() - 1)] if not fetches.is_empty() else PackedVector2Array([rear, a])
		var dist := VentSystem.route_length(walk)
		if walked < dist:
			# 바깥 길을 따라 걷고, 다 와 갈수록 꺼내는 자리(차 뒤 옆)로 비켜 선다
			at = VentSystem.route_at(walk, walked) + beside * clampf(walked / maxf(0.01, dist), 0.0, 1.0)
			k = SpriteArt.dir8(VentSystem.route_dir(walk, walked))
		else:
			anim = "cpl_mid"
			at = a + beside
			k = SpriteArt.dir8(v.pos - at) if slot == 0 else SpriteArt.dir8(a - at)
			frame = SpriteArt.frame_at(anim, dart.frames(anim), v.id * 0.37)
	elif prog < float(p[1]):
		var fr := (prog - float(p[0])) / maxf(0.001, float(p[1]) - float(p[0]))
		# 바깥 길을 따라 끈다 (건물을 가로지르지 않게, 2026-12-09)
		var path: PackedVector2Array = f.plan.get("path", PackedVector2Array([a, b]))
		var pd := fr * VentSystem.route_length(path)
		var wd := VentSystem.route_dir(path, pd)
		if pulling:
			beside = pull_lead(wd, sim.building.cell_size_m)
		at = VentSystem.route_at(path, pd) + beside
		k = SpriteArt.dir8(wd)
		if pulling:
			# 끌기: 발은 끌고 간 거리로 넘긴다 (걷기보다 느리다)
			anim = "fan_pull"
			var walked_m := pd * sim.building.cell_size_m
			frame = SpriteArt.frame_by_distance(anim, dart.frames(anim), walked_m, v.id * 0.37)
			if frame < 0:
				frame = SpriteArt.frame_at(anim, dart.frames(anim), v.id * 0.37)
	else:
		anim = "cpl_low"
		at = b + sim.vent.side_of(f, slot)
		k = SpriteArt.dir8(b - at)
		frame = SpriteArt.frame_at(anim, dart.frames(anim), v.id * 0.37)
	if dart.frames(anim) <= 0:
		anim = "idle"
		frame = SpriteArt.frame_at(anim, dart.frames(anim), v.id * 0.37)
	return {"driver": {"anim": anim, "k": k, "frame": frame, "pos": at, "depth": at.x + at.y}}


## 한 사람의 지금 구간: 동작·방향·자리 (elapsed = 작업 시작 뒤 초, steps = [[끝 초, 동작, 자리]…]). 동작이 ""이면 빈 것 (안 보임).
## fwd = 호스 길 (a → b) — 걸음은 호스 옆을 따라간다
func _driver_step(steps: Array, elapsed: float, art: SpriteArt.SpriteSet, a: Vector2, b: Vector2, a_body: Vector2, b_body: Vector2,
		kind: String, seed: int, fwd: PackedVector2Array) -> Dictionary:
	if art == null or steps.is_empty():
		return {}
	var t0 := 0.0
	var step: Array = steps[steps.size() - 1]
	for s: Array in steps:
		if elapsed < float(s[0]):
			step = s
			break
		t0 = float(s[0])
	if elapsed >= float(step[0]) and step == steps[steps.size() - 1]:
		t0 = float(steps[steps.size() - 2][0]) if steps.size() >= 2 else 0.0
	var anim := str(step[1])
	var where := str(step[2])
	# 바로 앞 단계의 자리 (걷다 멈출 때·걷기 시작할 때만 몸을 천천히 돌린다)
	var si := steps.find(step)
	var prev_where := str(steps[si - 1][2]) if si > 0 else ""
	if anim == "" or art.frames(anim) <= 0:
		return {}
	var span := maxf(0.001, float(step[0]) - t0)
	var f := clampf((elapsed - t0) / span, 0.0, 1.0)
	var cell := sim.units.cell_size_m
	var pos := a
	var k := 0
	var frame := -1
	# 단계가 바뀌어도 순간 이동하지 않게 (2026-12-22 사용자: 운전원이 호스를 깔 때 움직임이 튄다): 결합 자리(A)·상대 쪽 결합 자리(B)를
	# 먼저 정하고, 굴리기는 A 에서, 걷기는 A → B(되돌아올 때 B → A)로 호스 옆의 매끈한 길을 따라 간다
	var sa := _driver_stand(a, a - a_body, "cpl_mid", art, cell)
	var b_away := (a - b) if kind == "hydrant" else (b - b_body)
	var b_anim := "cpl_low" if kind == "hydrant" else "cpl_mid"
	var sb := _driver_stand(b, b_away, b_anim, art, cell)
	match where:
		"walk_fwd", "walk_back":
			# 깔린 호스 옆을 따라 걷되, 굽이마다 좌우로 튀지 않게 걸음 방향을 1.5m 범위로 고른 길 (A·B 자리에서 시작·끝)
			var path := _driver_walk_path(fwd, sa[0], sb[0], cell)
			if where == "walk_back":
				path = _reversed(path)
			var d := f * VentSystem.route_length(path)
			pos = VentSystem.route_at(path, d)
			var look := 1.0 / maxf(0.01, cell)
			var ahead := VentSystem.route_at(path, minf(VentSystem.route_length(path), d + look)) - VentSystem.route_at(path, maxf(0.0, d - look * 0.3))
			k = SpriteArt.dir8(ahead) if ahead.length_squared() > 0.0001 else int(sa[1])
			# 서 있던 방향에서 걷는 쪽으로 천천히
			var was := int(sa[1]) if prev_where in ["at_a", "roll"] else int(sb[1])
			if prev_where == "roll":
				was = SpriteArt.dir8(VentSystem.route_dir(fwd, minf(VentSystem.route_length(fwd), 1.0 / maxf(0.01, cell))) if fwd.size() >= 2 else b - a)
			k = _turn_k(was, k, elapsed - t0)
			frame = SpriteArt.frame_by_distance(anim, art.frames(anim), d * cell, seed * 0.37)
		"roll":
			# 결합하던 자리 그대로에서 상대 쪽으로 한 번 굴린다 (몸은 0.3초에 걸쳐 돌린다). 던지는 동작은 throw_s 안에 끝나고 그 뒤엔 굴러가는 호스를 본다
			var to := VentSystem.route_dir(fwd, minf(VentSystem.route_length(fwd), 1.0 / maxf(0.01, cell))) if fwd.size() >= 2 else (b - a).normalized()
			pos = sa[0]
			k = _turn_k(int(sa[1]), SpriteArt.dir8(to), elapsed - t0)
			var throw_s := float(SpriteArt.config().get("driver_timing", {}).get("throw_s", 1.2))
			var tf := clampf((elapsed - t0) / maxf(0.1, minf(throw_s, span)), 0.0, 1.0)
			if tf >= 1.0 and art.frames("idle") > 0:
				anim = "idle"
			else:
				frame = clampi(int(tf * art.frames(anim)), 0, art.frames(anim) - 1)
		"at_a", "at_b":
			var sp: Array = sa if where == "at_a" else sb
			pos = sp[0]
			k = int(sp[1])
			# 걸어와서 결합 자세로 돌 때도 0.3초에 걸쳐
			if prev_where in ["walk_fwd", "walk_back"]:
				# 걸어온 마지막 걸음 방향에서 돌기 시작한다
				var wp := _driver_walk_path(fwd, sa[0], sb[0], cell)
				if where == "at_a":
					wp = _reversed(wp)
				var last_step := wp[wp.size() - 1] - wp[maxi(0, wp.size() - 3)]
				var arrive := SpriteArt.dir8(last_step) if last_step.length_squared() > 0.0001 else k
				k = _turn_k(arrive, k, elapsed - t0)
	if frame < 0:
		frame = SpriteArt.frame_at(anim, art.frames(anim), seed * 0.37)
	return {"anim": anim, "k": k, "frame": frame, "pos": pos, "depth": pos.x + pos.y}


## 결합하는 사람이 설 자리·방향 [칸 좌표, 8방향]: spot 결합 자리, away = 차·소화전에서 나오는 쪽 (구울 때 적은 자리 stand 로)
func _driver_stand(spot: Vector2, away: Vector2, anim: String, art: SpriteArt.SpriteSet, cell: float) -> Array:
	if away.length_squared() < 0.0001:
		away = Vector2.DOWN
	var st := art.stand(anim)
	var phi := away.angle() - atan2(float(st.get("right_m", 0.0)), float(st.get("fwd_m", 0.0)))
	var k := posmod(roundi(phi / (PI / 4.0)), 8)
	return [stand_spot(spot, Vector2.RIGHT.rotated(k * PI / 4.0), st, cell), k]


## 몸 돌리기: from → to 를 driver_turn_s(0.3초) 동안 한 칸씩 (가까운 쪽으로)
static func _turn_k(from: int, to: int, t: float) -> int:
	var turn_s := float(SpriteArt.config().get("driver_timing", {}).get("turn_s", 0.3))
	var diff := posmod(to - from + 4, 8) - 4
	if diff == 0 or t >= turn_s:
		return posmod(to, 8)
	var steps := roundi(float(diff) * clampf(t / maxf(0.01, turn_s), 0.0, 1.0))
	return posmod(from + steps, 8)


## 운전원이 걷는 길: 호스 길 fwd 옆 walk_beside_m 를 1.5m 범위의 평균 방향으로 비켜 선 점들 (굽이마다 좌우로 튀지 않게),
## 앞뒤는 결합 자리 start·end 에서 시작·끝
func _driver_walk_path(fwd: PackedVector2Array, start: Vector2, end: Vector2, cell: float) -> PackedVector2Array:
	var out := PackedVector2Array([start])
	var total := VentSystem.route_length(fwd)
	if fwd.size() < 2 or total < 0.01:
		out.append(end)
		return out
	var beside := float(SpriteArt.config().get("driver_timing", {}).get("walk_beside_m", 0.45)) / maxf(0.01, cell)
	var win := 0.75 / maxf(0.01, cell)
	var stepc := 0.5 / maxf(0.01, cell)
	# 끝 쪽 1m 는 결합 자리로 곧장 (거기까지 비켜 선 길을 따라가면 마지막에 꺾인다)
	var d := minf(total * 0.5, 1.0 / maxf(0.01, cell))
	while d < total - 1.0 / maxf(0.01, cell):
		var dir := VentSystem.route_at(fwd, minf(total, d + win)) - VentSystem.route_at(fwd, maxf(0.0, d - win))
		if dir.length_squared() > 0.0001:
			out.append(VentSystem.route_at(fwd, d) - dir.normalized().orthogonal() * beside)
		d += stepc
	out.append(end)
	return out


static func _steps_end(steps: Array) -> float:
	return float(steps[steps.size() - 1][0]) if not steps.is_empty() else 0.0


static func _push_step(steps: Array, dur: float, anim: String, where: String) -> void:
	steps.append([_steps_end(steps) + dur, anim, where])


static func _reversed(r: PackedVector2Array) -> PackedVector2Array:
	var out := r.duplicate()
	out.reverse()
	return out


## 차 옆 조의 조장이 소화전 급수를 도와 차 쪽 결합을 하는 중이면 그 자세 {anim, k, frame, pos}, 아니면 빈 것
func _helper_pose(ff: Firefighter) -> Dictionary:
	var c := sim.units.get_crew(ff.crew_id)
	if c == null or c.leader != ff:
		return {}
	for v in sim.units.vehicles:
		if v.work.is_empty() or int(v.work.get("helper", -1)) != c.id:
			continue
		var dl := _driver_layout(v)
		if dl.has("helper"):
			return dl.helper
	return {}


func _append_drivers(items: Array) -> void:
	for v in sim.units.vehicles:
		var dl := _driver_layout(v)
		for who: String in ["driver", "other"]:
			if dl.has(who):
				items.append([float(dl[who].depth), {"driver": v.id, "who": who}])


## 송풍기를 깊이 순서 목록에 (outdoor_only: 바깥 겹은 건물 밖 송풍기만)
func _append_fans(items: Array, outdoor_only: bool) -> void:
	for f: VentSystem.Fan in sim.vent.fans:
		if f.level != level or f.state in ["fetch", "load"]:
			continue
		var at := sim.vent.carried_pos(f)
		if outdoor_only and not _outdoor_at(at):
			continue
		items.append([at.x + at.y, {"fan": f.uid}])


func _draw_driver(d: Dictionary) -> void:
	var v := sim.units.get_vehicle(int(d.driver))
	var dp := _driver_pose(v, str(d.get("who", "driver")))
	if dp.is_empty():
		return
	_contact_shadow(dp.feet, 10, 5, 0.3)
	# 고른 차의 운전원: 발밑 고리 (2026-12-13 사용자: 구조·운전·구급대원 모두)
	if str(d.get("who", "driver")) == "driver" and v.id in selection.selected_vehicles:
		_select_ring(dp.feet, false)
	dp.art.draw(_ci, dp.anim, dp.k, dp.frame, dp.feet, Color.WHITE, dp.helmet)
	# 누르면 그 차를 고르도록 화면 자리를 남긴다 (2026-12-10 사용자 결정 — SelectionController._driver_at)
	driver_spots[v.id] = [dp.feet, Engine.get_frames_drawn()]


## 운전원 그림 자세 {art, anim, k, frame, feet(이 층 그림 좌표), pos(바닥), helmet}. 차 안에 타고 있으면 빈 것
func _driver_pose(v: Vehicle, who := "driver") -> Dictionary:
	if v == null:
		return {}
	var dl := _driver_layout(v)
	if not dl.has(who):
		return {}
	var p: Dictionary = dl[who]
	var art := SpriteArt.get_set(str(SpriteArt.config().get("driver", "")))
	if art == null:
		return {}
	var owner := v if who == "driver" else sim.units.get_vehicle(int(dl.get("other_vehicle", v.id)))
	return {"art": art, "anim": str(p.anim), "k": int(p.k), "frame": int(p.frame), "pos": p.pos,
		"feet": proj.to_screen(p.pos, 0.0), "helmet": SpriteArt.helmet_color(sim.units.squads[owner.squad_id].type)}


## 화면에 그린 운전원의 발 자리 (차량 id → [이 층 그림 좌표, 그린 프레임]). 선택 판정이 읽는다
static var driver_spots: Dictionary = {}


## 지금 그려진 운전원의 발 자리 (이 층 그림 좌표). 최근 두 프레임 안에 안 그려졌으면 null
static func driver_spot(vid: int) -> Variant:
	var e: Array = driver_spots.get(vid, [])
	if e.is_empty() or Engine.get_frames_drawn() - int(e[1]) > 2:
		return null
	return e[0]


## 구급대 들것 이송 배치 (A10): 처치한 환자를 구급차로 옮기는 중이면
## {kind 들것 종류, k 방향, anims, spots {짝 id: 칸 좌표}, victim 환자(들것) 그림 자리, victim_anim}, 아니면 빈 것.
## 바깥(평지)은 주 들것(cot), 건물 안은 분리형 들것(scoop). 기준점 = 조장. 방향 = 조장이 걷는 쪽
func _ems_carry_layout(crew: Crew, art: SpriteArt.SpriteSet, alpha := 0.0) -> Dictionary:
	if crew == null or art == null or sim.ems.patients.is_empty():
		return {}
	var p := sim.ems.patient_of_crew(crew.id)
	if p != null and p.stage == EmsSystem.Stage.FETCHING:
		return _ems_fetch_layout(crew, art, p, alpha)
	if p == null or p.stage != EmsSystem.Stage.CARRYING or p.victim_id < 0 or p.victim_id >= sim.rescue.victims.size():
		return {}
	var lead := crew.leader
	if lead.incapacitated:
		return {}
	var v: Victim = sim.rescue.victims[p.victim_id]
	var vart := SpriteArt.victim_set(v.label())
	if vart == null:
		return {}
	var kind := "cot" if _outdoor_at(lead.pos) else "scoop"
	if art.frames(kind + "_a") <= 0 or vart.frames(kind + "_v") <= 0:
		kind = "cot"
		if art.frames("cot_a") <= 0 or vart.frames("cot_v") <= 0:
			return {}
	var d := lead.pos - lead.prev_pos
	var k := _cot_k(lead, SpriteArt.dir8(d) if lead.level == lead.prev_level and d.length_squared() > 0.000001 else int(_facing.get(lead.id, 1)))
	# 구급차에 싣는 중 (2026-12-10): 들것 머리가 뒷문(차 쪽)을 향한다
	var amb := sim.units.get_vehicle(p.vehicle_id)
	if p.cot_phase == EmsSystem.COT_LOAD and amb != null:
		k = SpriteArt.dir8(amb.heading)
	# 자리는 조장 둘레를 돌아가며 옮긴다 (그림 방향 k 는 바로)
	var facing := _cot_facing(lead.id, k)
	var cell := sim.units.cell_size_m
	var lp := UnitsView.display_pos(lead, alpha)
	var out := {"kind": kind, "k": k, "anims": {lead.id: kind + "_a"}, "spots": {},
		"victim": stand_spot(lp, facing, vart.stand(kind + "_v"), cell), "victim_anim": kind + "_v"}
	var mate := crew.partner
	if mate != null and not mate.incapacitated and mate.level == lead.level:
		out.anims[mate.id] = kind + "_b"
		out.spots[mate.id] = stand_spot(lp, facing, art.stand(kind + "_b"), cell)
	return out


## 빈 주 들것 가져오기 (2026-12-10 구급 이송): 구급차 뒤에서 내림(뒤 절반) → 빈 들것을 밀고 환자에게 → 옮겨 눕힘.
## 구급차로 걸어가는 동안은 보통 걷기 (빈 것). 들것 그림은 cot = {pos, k} (art.json cot_empty, 구운 들것 자리 stand cot_e)
func _ems_fetch_layout(crew: Crew, art: SpriteArt.SpriteSet, p: EmsSystem.Patient, alpha: float) -> Dictionary:
	var cart := SpriteArt.get_set(str(SpriteArt.config().get("cot_empty", "")))
	var lead := crew.leader
	if cart == null or lead.incapacitated or art.frames("cot_a") <= 0 or p.victim_id < 0 or p.victim_id >= sim.rescue.victims.size():
		return {}
	var v: Victim = sim.rescue.victims[p.victim_id]
	var amb := sim.units.get_vehicle(p.vehicle_id)
	var cell := sim.units.cell_size_m
	var lp := UnitsView.display_pos(lead, alpha)
	var mate := crew.partner if crew.partner != null and not crew.partner.incapacitated and crew.partner.level == lead.level else null
	match p.cot_phase:
		EmsSystem.COT_UNLOAD, EmsSystem.COT_PUSH:
			var half := p.phase_total * 0.5
			if p.cot_phase == EmsSystem.COT_UNLOAD and p.phase_left > half:
				return {}
			var k := 0
			var still := true
			if p.cot_phase == EmsSystem.COT_PUSH:
				var d := lead.pos - lead.prev_pos
				still = not (lead.level == lead.prev_level and d.length_squared() > 0.000001)
				k = _cot_k(lead, SpriteArt.dir8(d)) if not still else SpriteArt.dir8(v.pos - lead.pos)
			elif amb != null:
				# 내린 들것은 차 뒤쪽(차에서 멀어지는 쪽)을 향한다
				k = SpriteArt.dir8(-amb.heading)
			var facing := _cot_facing(lead.id, k)
			var out := {"kind": "cot", "k": k, "anims": {lead.id: "cot_a"}, "spots": {}, "still": still,
				"cot": {"pos": stand_spot(lp, facing, cart.stand("cot_e"), cell), "k": k}}
			if mate != null:
				out.anims[mate.id] = "cot_b"
				out.spots[mate.id] = stand_spot(lp, facing, art.stand("cot_b"), cell)
			return out
		EmsSystem.COT_TRANSFER:
			# 환자 곁에 무릎 꿇고 옮겨 눕힌다 (응급처치 자세), 빈 들것은 환자 옆에 나란히
			if art.frames("aid_a") <= 0:
				return {}
			var d := v.pos - lead.pos
			var k := SpriteArt.dir8(d) if d.length_squared() > 0.0001 else 1
			var facing := Vector2.RIGHT.rotated(k * PI / 4.0)
			var out := {"kind": "aid", "k": k, "anims": {lead.id: "aid_a"}, "spots": {lead.id: stand_spot(v.pos, facing, art.stand("aid_a"), cell)},
				"still": true, "cot": {"pos": v.pos + facing.orthogonal() * (COT_BESIDE_M / cell), "k": (k + 2) % 8}}
			if mate != null:
				out.anims[mate.id] = "aid_b"
				out.spots[mate.id] = stand_spot(v.pos, facing, art.stand("aid_b"), cell)
			return out
	return {}


## 들것 방향 (2026-12-20 사용자: 들것을 옮길 때 앞 대원이 이상하게 움직인다): 한 걸음 방향(대각선 길에서 칸마다 바뀐다) 대신
## 조장이 지나온 carry_dir_m 길의 방향 + 여유각 (호스 끼고 걷기와 같은 방식). 아직 그만큼 걷지 않았으면 fallback, 멈춰 있으면 기억한 방향
func _cot_k(lead: Firefighter, fallback: int) -> int:
	var key := COT_PATH_KEY - lead.id
	var rec: Variant = _facing.get(key)
	var pts: Array = (rec[1] as Array) if rec is Array and int(rec[0]) == lead.level else []
	if not pts.is_empty() and (pts[pts.size() - 1] as Vector2).distance_to(lead.pos) > 3.0:
		pts = []  # 멀리 뛰었으면 (다른 이송) 새로
	if pts.is_empty():
		_facing.erase(COT_K_KEY - lead.id)
	if pts.is_empty() or (pts[pts.size() - 1] as Vector2).distance_to(lead.pos) > 0.2:
		pts.append(lead.pos)
	var look := float(HoseDraw.style().get("carry_dir_m", 1.5)) / sim.units.cell_size_m
	while pts.size() > 2 and (pts[1] as Vector2).distance_to(lead.pos) >= look:
		pts.pop_front()
	_facing[key] = [lead.level, pts]
	var v := lead.pos - (pts[0] as Vector2)
	if v.length() < look * 0.5:
		if _facing.has(COT_K_KEY - lead.id):
			return int(_facing[COT_K_KEY - lead.id])
		return fallback
	return _hyst_k(COT_K_KEY - lead.id, v, fallback)


## 들것 자리를 놓는 방향 (단위 벡터): 그림 방향 k 가 바뀌면 앞 대원·들것이 조장 둘레를 cot_turn_dps 빠르기로 돌아간다 (화면 시간).
## 처음이거나 잠깐(0.5초) 넘게 그리지 않았으면 바로 그 방향
func _cot_facing(lead_id: int, k: int) -> Vector2:
	var want := k * PI / 4.0
	var key := COT_TURN_KEY - lead_id
	var now := _ui_ms()
	var g: Variant = _facing.get(key)
	if not smooth or not g is Array or now - int(g[1]) > 500:
		_facing[key] = [want, now]
		return Vector2.from_angle(want)
	var a := float(g[0])
	var diff := wrapf(want - a, -PI, PI)
	var step := deg_to_rad(float(HoseDraw.style().get("cot_turn_dps", 240.0))) * float(now - int(g[1])) / 1000.0
	a = want if absf(diff) <= step else a + signf(diff) * step
	_facing[key] = [a, now]
	return Vector2.from_angle(a)


## 옮겨 눕히는 동안 빈 들것을 환자 옆 이만큼(m)에 둔다 — 화면 설정
const COT_BESIDE_M := 1.0


## 빈 주 들것 그림 (구급 이송 중인 환자 그림과 함께 그린다)
func _draw_empty_cot(cot: Dictionary) -> void:
	var cart := SpriteArt.get_set(str(SpriteArt.config().get("cot_empty", "")))
	if cart != null and cart.frames("cot_e") > 0:
		cart.draw(_ci, "cot_e", int(cot.k), 0, proj.to_screen(cot.pos, 0.0))


## 응급처치 배치 (A9): 구급대 조가 환자 곁에 멈춰 처치 중이면
## {k 방향, anims {대원 id: 동작}, spots {대원 id: 칸 좌표}, victim 환자 그림 자리, victim_id}, 아니면 빈 것.
## 기준점 = 환자 자리(몸 가운데). 조장 = aid_a(머리 옆), 짝 = aid_b(팔 옆). 방향은 조장이 다가온 쪽에서 환자를 보는 쪽
func _aid_layout(crew: Crew, art: SpriteArt.SpriteSet, alpha := 0.0) -> Dictionary:
	if crew == null or art == null or art.frames("aid_a") <= 0 or sim.ems.patients.is_empty():
		return {}
	var p := sim.ems.patient_of_crew(crew.id)
	if p == null or p.stage != EmsSystem.Stage.TREATING or p.treat_start_tick < 0:
		return {}
	var lead := crew.leader
	if lead.incapacitated or lead.is_moving() or p.victim_id < 0 or p.victim_id >= sim.rescue.victims.size():
		return {}
	var v: Victim = sim.rescue.victims[p.victim_id]
	var vart := SpriteArt.victim_set(v.label())
	if vart == null or vart.frames("aid_v") <= 0:
		return {}
	var d := v.pos - lead.pos
	var k := SpriteArt.dir8(d) if d.length_squared() > 0.0001 else 1
	var facing := Vector2.RIGHT.rotated(k * PI / 4.0)
	var cell := sim.units.cell_size_m
	var out := {"k": k, "anims": {lead.id: "aid_a"}, "spots": {lead.id: stand_spot(v.pos, facing, art.stand("aid_a"), cell)},
		"victim": stand_spot(v.pos, facing, vart.stand("aid_v"), cell), "victim_id": v.id}
	var mate := crew.partner
	if mate != null and not mate.incapacitated and mate.level == lead.level:
		out.anims[mate.id] = "aid_b"
		out.spots[mate.id] = stand_spot(v.pos, facing, art.stand("aid_b"), cell)
	return out


## 이 조가 지금 무전을 보내는 중인가 (지휘망·작전망의 송신 중 무전). 보고 사건에 조 번호가 있으면 그것으로,
## 없으면 보낸 쪽 이름("진압1 1조")으로 찾는다
func _talking(crew: Crew) -> bool:
	var radios: Array = [sim.command.radio]
	for dv in sim.command.org.divisions:
		radios.append(dv.radio)
	var call := sim.units.crew_name(crew)
	for r in radios:
		var m: Radio.Message = r.current
		if m == null:
			continue
		if int(m.data.get("crew_id", -1)) == crew.id or m.sender == call:
			return true
	return false


## 인명검색 이동 배치 (A7): 검색 중인 조의 조장이 걷고 있으면 {k 방향, anims {대원 id: 동작}, spots {짝 id: 칸 좌표}}, 아니면 빈 것.
## 조장 = search_a(앞), 짝 = search_b(조장 뒤 — 구울 때 적은 자리). 조장이 멈추면 예전처럼 제자리 검색(search)
func _search_layout(crew: Crew, art: SpriteArt.SpriteSet, alpha := 0.0) -> Dictionary:
	if art == null or art.frames("search_a") <= 0 or crew == null:
		return {}
	if not sim.rescue.task_of_crew(crew.id) is RescueSystem.SearchTask:
		return {}
	# 2인 1조씩: 첫째 짝(조원 첫째·둘째), 4명 분대는 둘째 짝(셋째·넷째)도 — 짝마다 앞사람이 걷는 방향으로 (2026-11-16 결정)
	var pairs: Array = [[crew.leader, crew.partner]]
	if crew.list.size() >= 4:
		pairs.append([crew.list[2], crew.list[3]])
	var out := {"k": 1, "ks": {}, "anims": {}, "spots": {}}
	for pair: Array in pairs:
		var lead: Firefighter = pair[0]
		var mate: Firefighter = pair[1]
		if lead.incapacitated or mate == null or mate.incapacitated or mate.level != lead.level:
			continue
		var delta := lead.pos - lead.prev_pos
		if lead.level != lead.prev_level or delta.length_squared() <= 0.000001:
			continue
		# 바닥을 더듬는 낮은 자세 검색은 건물 안에서만 — 밖에서 건물로 가는 동안은 서서 걷는다 (2026-11-30 사용자: 밖에서도 앉아 미끄러지듯 갔다)
		if not _indoor_at(lead):
			continue
		var k := SpriteArt.dir8(delta)
		var facing := Vector2.RIGHT.rotated(k * PI / 4.0)
		var lp := UnitsView.display_pos(lead, alpha)
		out.anims[lead.id] = "search_a"
		out.anims[mate.id] = "search_b"
		out.ks[lead.id] = k
		out.ks[mate.id] = k
		out.spots[mate.id] = stand_spot(lp, facing, art.stand("search_b"), sim.units.cell_size_m)
		if lead == crew.leader:
			out.k = k
	return out if not out.anims.is_empty() else {}


## 호스 꺼내기 배치 (E1): 분대가 펌프차 후면에서 호스를 꺼내는 동안(수관 준비 시간), 1번(관창수)과 2번이 차 후면(열린 셔터)을 보고
## 나란히 서서 접어 쌓은 호스를 두 손으로 당겨 꺼낸다. 1번은 후면 가운데에서 fetch_stand_m 뒤, 2번은 구울 때 적은 옆자리.
## → {k 방향(차가 보는 쪽), anims {대원 id: 동작}, spots {대원 id: 칸 좌표}} 또는 빈 것 (그림이 아직 없으면 빈 것 — 서 있는 그림)
func _hose_fetch_layout(crew: Crew, art: SpriteArt.SpriteSet) -> Dictionary:
	if art == null or crew == null or art.frames("hose_fetch_a") <= 0:
		return {}
	var h := sim.water.held_hose(crew.id)
	if h == null or h.fetch_until < 0 or h.outlet >= 0:
		return {}
	var v := sim.units.get_vehicle(h.vehicle_id)
	var lead := crew.leader
	if v == null or lead == null or lead.incapacitated or lead.level != v.level:
		return {}
	var cell_m := sim.units.cell_size_m
	var k := SpriteArt.dir8(v.heading)
	var facing := Vector2.RIGHT.rotated(k * PI / 4.0)
	var base := v.rear_point(float(HoseDraw.style().get("fetch_stand_m", 0.75)) / cell_m)
	var out := {"k": k, "anims": {lead.id: "hose_fetch_a"}, "spots": {lead.id: base}}
	for ff in crew.workers():
		if ff != lead and not ff.incapacitated and ff.level == lead.level and art.frames("hose_fetch_b") > 0:
			out.anims[ff.id] = "hose_fetch_b"
			out.spots[ff.id] = stand_spot(base, facing, art.stand("hose_fetch_b"), cell_m)
			break
	return out


## 호스 끼고 걷기 배치 (E2·A6·E3, 2026-11-21 사용자가 블렌더에서 확인): 펌프차에서 꺼낸 호스에 아직 물이 차지 않은 동안,
## 관창수(1번) = hose_carry_a(접은 호스 묶음을 겨드랑이에), 다음 일하는 조원(2번) = hose_carry_b(더 큰 묶음 — 바닥으로는 여기서 떨어진다),
## 그다음(3번) = hose_tidy(낮은 자세로 깔린 호스를 들어 꼬임을 편다). 팀장은 그냥 걷는다. 멈춰 서 있을 때는 첫 장으로 서 있다.
## 2·3번은 호스가 깔린 길 위에서 1번 뒤로 구울 때 적은 거리만큼 떨어진 자리에 선다 (모퉁이를 돌아도 호스를 따라간다).
## 방수 위치에 닿아 관창을 겨누면(방수 배치) 묶음을 내려놓은 것으로 본다.
## → {k, ks {대원 id: 방향}, anims {대원 id: 동작}, spots {대원 id: 칸 좌표}, moving,
##    ground_end 바닥 호스가 끝나는 거리(칸, 2번이 있을 때), gap [from, to] 3번이 들어 올린 구간(칸)} 또는 빈 것
func _hose_carry_layout(crew: Crew, art: SpriteArt.SpriteSet, alpha := 0.0) -> Dictionary:
	if art == null or crew == null or art.frames("hose_carry_a") <= 0:
		return {}
	var h := sim.water.held_hose(crew.id)
	if h == null or h.outlet >= 0 or h.to_outlet or h.fetch_until >= 0 or h.charged or h.points.size() < 2:
		return {}
	var lead := crew.leader
	if lead == null or lead.incapacitated or lead.crouched or lead.level != h.points[h.points.size() - 1].z:
		return {}
	var moving := lead.level == lead.prev_level and (lead.pos - lead.prev_pos).length_squared() > 0.000001
	if h.flowing and not h.approaching and not moving:
		return {}
	var members: Array[Firefighter] = []
	for ff in crew.workers():
		if not ff.incapacitated:
			members.append(ff)
	if members.is_empty() or members[0] != lead:
		return {}
	var cell_m := sim.units.cell_size_m
	var trail := HoseDraw.trail(h, lead.level, UnitsView.display_pos(lead, alpha))
	if trail.is_empty():
		return {}
	var first: float = trail.dist[0]
	var end: float = trail.dist[trail.dist.size() - 1]
	var st := HoseDraw.style()
	# 방향 (2026-11-26 사용자: 호스를 깔고 가다 방향을 바꾸면 대원과 호스가 이랬다저랬다 순간이동한다):
	# 한 걸음 방향(8방향 — 대각선 길에서는 칸마다 번갈아 바뀐다)이 아니라 방금 깐 호스 carry_dir_m 구간의 방향 + 여유각
	var look := float(st.get("carry_dir_m", 1.5)) / cell_m
	var lead_pt: Vector2 = trail.pts[trail.pts.size() - 1]
	var k := _hyst_k(CARRY_K_KEY - lead.id, lead_pt - HoseDraw.point_at(trail, maxf(first, end - look)), int(_facing.get(lead.id, 1)))
	var out := {"k": k, "ks": {lead.id: k}, "anims": {lead.id: "hose_carry_a"}, "spots": {}, "moving": moving}
	# 2·3번 모두 호스를 끼고 앞사람 뒤를 따라 걷는다 (2026-11-26 사용자: 3번이 호스를 정리하는 것을 빼고 셋이 호스를 들고 연장 —
	# 2명일 때와 3명일 때 호스 모양이 다르다). 1번 뒤 구울 때의 거리만큼 떨어진 **깔린 호스 길 위**에 서서 그 자리의 호스 방향을 본다 —
	# 모퉁이에서는 기차처럼 차례로 돈다. 바닥 호스는 맨 뒤 사람 뒤에서 닿는다
	var drop := float(st.get("carry_drop_m", 0.8)) / cell_m
	# 2명 = 1번 → 2번(2본, 2번 뒤에서 바닥으로) / 3명 = 1번 → 2번 → 3번(1본씩, 3번 뒤에서 바닥으로) — 블렌더 장면 hose_carry·hose_carry3
	var names: Array = ["hose_carry_b"]
	if members.size() >= 3 and art.frames("hose_carry3_b") > 0 and art.frames("hose_carry3_c") > 0:
		names = ["hose_carry3_b", "hose_carry3_c"]
	for i in range(1, mini(members.size(), names.size() + 1)):
		var ff := members[i]
		var anim: String = names[i - 1]
		if ff.level != lead.level or art.frames(anim) <= 0:
			break
		# 구울 때 적은 자리: 1번 뒤로 몇 m (fwd_m이 음수)
		var d := end + float(art.stand(anim).get("fwd_m", 0.0)) / cell_m
		if d < first + 0.5:
			break  # 호스가 아직 거기까지 깔리지 않았다 — 이 사람(과 뒤 사람)은 그냥 걷는다
		var spot := HoseDraw.point_at(trail, d)
		# 앞사람들과 겹치지 않게 (2026-12-22 사용자: 4명이 내리면 3명으로 보인다 — 차 뒤에서 호스를 꺼내 바로 돌아 나가면 깔린 호스가
		# U자로 꺾여, 호스 길이로는 떨어져도 실제 자리가 겹쳤다): 앞사람과 carry_min_sep_m 넘게 떨어질 때까지 호스 길을 따라 더 물러난다
		var sep := float(st.get("carry_min_sep_m", 0.7)) / cell_m
		var taken: Array = [trail.pts[trail.pts.size() - 1]]
		for q: Vector2 in out.spots.values():
			taken.append(q)
		while d > first + 0.5 and taken.any(func(q: Vector2) -> bool: return q.distance_to(spot) < sep):
			d -= 0.25
			spot = HoseDraw.point_at(trail, d)
		if taken.any(func(q: Vector2) -> bool: return q.distance_to(spot) < sep):
			break  # 물러설 호스가 모자란다 — 이 사람(과 뒤 사람)은 그냥 걷는다 (제 자리에 그린다)
		var kk := _hyst_k(CARRY_K_KEY - ff.id, spot - HoseDraw.point_at(trail, maxf(first, d - look)), k)
		var facing := Vector2.RIGHT.rotated(kk * PI / 4.0)
		out.anims[ff.id] = anim
		out.spots[ff.id] = spot
		out.ks[ff.id] = kk
		# 앞사람 묶음 뒤 끝 → 이 사람 묶음 앞 끝을 게임이 줄로 잇는다 (그림에는 사람 사이 호스가 없다 — 2026-12-22 다시 구움)
		var prev: Firefighter = members[i - 1]
		var prev_anim: String = "hose_carry_a" if i == 1 else names[i - 2]
		var prev_spot: Vector2 = lead_pt if i == 1 else out.spots[prev.id]
		var prev_f := Vector2.RIGHT.rotated(int(out.ks[prev.id]) * PI / 4.0)
		var pb: Variant = HoseDraw.carry_end(prev_anim, "back", _carry_frame(prev_anim, art, crew, moving))
		var cf: Variant = HoseDraw.carry_end(anim, "front", _carry_frame(anim, art, crew, moving))
		if pb != null and cf != null:
			if not out.has("ropes"):
				out.ropes = []
			out.ropes.append({"a": HoseDraw.end_spot(prev_spot, prev_f, pb, cell_m), "a_dir": -prev_f, "a_h": (pb as Vector3).z,
				"b": HoseDraw.end_spot(spot, facing, cf, cell_m), "b_dir": -facing, "b_h": (cf as Vector3).z})
		# 바닥 호스의 끝을 그림 속 호스가 바닥에 닿은 자리(맨 뒤 사람 뒤)로 잇는다 — 길이 굽어 있어도 끊겨 보이지 않게.
		# 바닥 호스는 깔린 길에서 그 자리와 가장 가까운 곳까지만 그린다 (지나쳤다 되돌아오지 않게)
		var tail := spot - facing * drop
		var best_d := d - drop
		var best := INF
		var s := maxf(first, d - drop - 3.0)
		while s <= end:
			var q := HoseDraw.point_at(trail, s).distance_squared_to(tail)
			if q < best:
				best = q
				best_d = s
			s += 0.1
		out.ground_end = best_d
		out.ground_tail = tail
		out.tail_dir = facing
		# 바닥에서 이 사람 묶음 뒤 끝까지 올라간다 (그림에는 바닥으로 떨어지는 호스가 없다 — 2026-12-22)
		var bk: Variant = HoseDraw.carry_end(anim, "back", _carry_frame(anim, art, crew, moving))
		if bk != null:
			out.ground_tail = HoseDraw.end_spot(spot, facing, bk, cell_m)
			out.tail_h = (bk as Vector3).z
	# 혼자 끼고 걸으면(뒤 사람이 없거나 아직 호스가 짧다) 바닥 호스가 1번 묶음 뒤 끝으로 올라간다
	if not out.has("ground_tail"):
		var lf := Vector2.RIGHT.rotated(k * PI / 4.0)
		var lb: Variant = HoseDraw.carry_end("hose_carry_a", "back", _carry_frame("hose_carry_a", art, crew, moving))
		if lb != null:
			var drop1 := float(st.get("carry_drop_m", 0.8)) / cell_m
			out.ground_end = maxf(first, end - drop1)
			out.ground_tail = HoseDraw.end_spot(lead_pt, lf, lb, cell_m)
			out.tail_dir = lf
			out.tail_h = (lb as Vector3).z
	# 방향이 바뀌어 자리가 바뀌면 걸어서 옮겨 간다 (순간이동 없음)
	_glide_spots(out)
	return out


## 끼고 걷는 동작의 지금 장 — _unit_pose 와 같게 (여럿이 한 장면으로 구운 동작은 조장 기준 박자, 멈춰 있으면 첫 장)
func _carry_frame(anim: String, art: SpriteArt.SpriteSet, crew: Crew, moving: bool) -> int:
	if not moving:
		return 0
	return SpriteArt.frame_at(anim, art.frames(anim), crew.leader.id * 0.37)


## _spray_layout 이 계산해 둔 것 {조 id: [바뀌면 다시 계산할 값들, 결과]}
var _spray_cache: Dictionary = {}


## 방수 배치 (A4): 관창수(조장)가 방수 중이면 {k 방향, ks {대원 id: 방향}, anims {대원 id: 동작}, spots {대원 id: 칸 좌표},
## ground_end·ground_tail·tail_dir·tail_h 바닥 호스가 끝나는 곳 (맨 뒤 사람의 그림 속 호스 끝)}, 아니면 빈 것.
## 조가 2명이면 관창수 + 관창보조(spray_h), 3명 이상(분대)이면 관창보조1·2(spray_h1·h2). 자리는 구울 때 적은 값
func _spray_layout(crew: Crew, art: SpriteArt.SpriteSet, alpha := 0.0) -> Dictionary:
	if art == null or art.frames("spray_n") <= 0:
		return {}
	var hose := sim.water.held_hose(crew.id)
	var lead := crew.leader
	if hose == null or not hose.flowing or hose.approaching or lead.incapacitated or lead.is_moving():
		return {}
	var k := _spray_k(crew.id, lead.pos, hose.aim)
	var facing := Vector2.RIGHT.rotated(k * PI / 4.0)
	# 방수는 일하는 조원만 — 진압 분대의 팀장은 호스를 잡지 않고 옆에서 통솔한다 (2026-11-16 결정)
	var members: Array[Firefighter] = crew.workers()
	var names: Array = ["spray_n", "spray_h"] if members.size() <= 2 else ["spray_n", "spray_h1", "spray_h2"]
	# 낮은 자세 (A5, 2026-11-15 사용자가 블렌더에서 확인): 관창수가 낮은 자세면 모두 무릎을 꿇고 호스를 겨드랑이에 낀다.
	# 건물 안 방수는 늘 낮은 자세 (2026-11-26 사용자: 농연 속 내부 방수를 서서 했다 — 내부 공격은 연기층 아래에서 무릎 꿇고)
	var indoor := not sim.building.cell(lead.level, floori(lead.pos.x), floori(lead.pos.y)) in BuildingData.OUTDOOR
	if (lead.crouched or indoor) and art.frames("spray_ln") > 0:
		names = ["spray_ln", "spray_lh"] if members.size() <= 2 else ["spray_ln", "spray_lh1", "spray_lh2"]
	var lp := UnitsView.display_pos(lead, alpha)
	var out := {"k": k, "ks": {}, "anims": {}, "spots": {}}
	# 줄 선 사람들 (쓰러진 사람은 빼고 앞에서부터) — 관창수가 빠지면 예전처럼 곧게 세운다
	var line: Array[Firefighter] = []
	var line_names: Array = []
	for i in members.size():
		if not members[i].incapacitated:
			line.append(members[i])
			line_names.append(names[mini(i, names.size() - 1)])
	if line.is_empty():
		return out
	# 한 화면에 여러 번 묻는다 (사람마다 자리·자세, 호스) — 바뀐 것이 없으면 계산해 둔 것을 쓴다
	var key := [sim.clock.tick, alpha, lp, hose.aim, lead.crouched, hose.points.size(), line.size(), art.id]
	var cached: Array = _spray_cache.get(crew.id, [])
	if cached.size() == 2 and cached[0] == key:
		return cached[1]
	_spray_cache[crew.id] = [key, out]
	if line[0] != lead:
		for i in line.size():
			out.anims[line[i].id] = line_names[i]
			out.spots[line[i].id] = stand_spot(lp, facing, art.stand(line_names[i]), sim.units.cell_size_m)
		_glide_spots(out)
		return out
	# 뒤 사람은 늘 앞사람 바로 뒤, 관창수와 같은 쪽을 보고 선다 (2026-11-26 사용자: 좁은 곳에서 1·2번이 마주 보고 쏘거나
	# 3번이 호스를 정리하며 오가지 말고, 셋 다 방수하는 곳 뒤에 한 줄로). 벽이 가까우면 간격만 좁힌다 (_pull_in_line).
	# 그림 속 호스의 끝끼리 맞추므로 호스가 이어져 보인다 (HoseDraw.chain_spots — 꺾어 세우기는 쓰지 않는다)
	var cell_m := sim.units.cell_size_m
	var stands := {}
	for anim_name: String in line_names:
		stands[anim_name] = art.stand(anim_name)
		if HoseDraw.DROP_ANIM.has(anim_name):
			stands[HoseDraw.DROP_ANIM[anim_name]] = art.stand(str(HoseDraw.DROP_ANIM[anim_name]))
	var at_level := lead.level
	var always := func(_from: Vector2, _to: Vector2) -> bool: return true
	var trail := HoseDraw.trail(hose, at_level, lp)
	var chain := HoseDraw.chain_spots(lp, k, line_names, stands, cell_m, {}, always, 0.0)
	_pull_in_line(chain, at_level, cell_m)
	# 줄에 선 사람만 (꺾인 곳에서는 줄이 2번에서 끊긴다 — 2번은 호스가 바닥으로 떨어지는 그림으로 바뀌어 있다)
	var chained: int = (chain.spots as Array).size()
	for i in chained:
		out.anims[line[i].id] = chain.names[i]
		out.spots[line[i].id] = chain.spots[i]
		out.ks[line[i].id] = chain.ks[i]
	# 바닥 호스는 맨 뒤 사람의 그림 속 호스가 끝나는 곳까지만 그린다 (그 앞은 그림에 들어 있다)
	if chain.has("tail") and not trail.is_empty():
		var first: float = trail.dist[0]
		var end: float = trail.dist[trail.dist.size() - 1]
		out.ground_tail = chain.tail.pos
		out.tail_dir = chain.tail.dir
		out.tail_h = chain.tail.h_m
		out.ground_end = clampf(_tail_dist(trail, chain.tail.pos, float(chain.tail.h_m), chain.spots[chain.spots.size() - 1], cell_m), first, end)
	# 줄에서 빠진 사람(꺾인 곳의 3번)은 호스를 정리하며 호스를 따라 앞뒤로 움직인다
	if chained < line.size() and not trail.is_empty():
		_spray_tidy(out, line.slice(chained), art, trail, chain.spots, float(out.get("ground_end", trail.dist[trail.dist.size() - 1])), cell_m, alpha)
	# 관창수 뒤 사람들은 방향이 바뀌면 걸어서 새 자리로 (관창수는 그 자리에서 돈다)
	var lead_spot: Variant = out.spots.get(lead.id)
	_spray_regroup(crew.id, out, lead.id, k, str(line_names[0]), trail, lp, cell_m, lead.crouched or indoor)
	if lead_spot != null:
		out.spots[lead.id] = lead_spot
	return out


## 방수 방향이 바뀌면 (2026-12-20 사용자: 방향을 바꿀 때 호스와 분리되어 이상하다 — 뒤 사람은 걸어가서 방수 자세를 다시 잡는다):
##   관창수는 바로 돌고, 뒤 사람은 일어서서(건물 안은 낮은 자세) 기다리다가 새 방향이 spray_regroup_hold_s 넘게 이어지면
##   새 자리로 걸어가 도착하면 방수 자세로 돌아간다. 그동안 바닥 호스는 관창수 손(관창 결합구)까지 올라간다 (문 앞 방수태세와 같은 그림).
##   자리를 잡은 상태면 예전처럼 미끄러짐(_glide_spots)만 한다. out 의 spots·anims·ks·walk·ground_* 를 고친다
func _spray_regroup(crew_id: int, out: Dictionary, lead_id: int, k: int, lead_anim: String, trail: Dictionary, lp: Vector2, cell_m: float, low: bool) -> void:
	var walkers: Dictionary = out.get("walk", {})
	var targets: Dictionary = (out.spots as Dictionary).duplicate()
	var now := _ui_ms()
	var key := SPRAY_REGROUP_KEY - crew_id
	var st: Variant = _facing.get(key)
	if not smooth or not st is Array or now - int(st[3]) > 500:
		# 처음 그리거나 오래 안 그렸으면 (다른 곳에서 새로 방수) 그 자리에 바로 선다
		_facing[key] = [k, k, now, now]
		_glide_spots(out)
		return
	var settled := int(st[0])
	var since := int(st[2]) if k == int(st[1]) else now
	var hold_ms := float(HoseDraw.style().get("spray_regroup_hold_s", 1.0)) * 1000.0
	var holding := k != settled and float(now - since) < hold_ms
	if holding:
		# 새 방향이 이어지는지 보는 동안은 제자리 (미끄러짐 시간만 새로)
		for id: int in targets.keys():
			if id == lead_id or walkers.has(id):
				continue
			var g: Variant = _facing.get(SPRAY_GLIDE_KEY - id)
			if g is Array:
				out.spots[id] = g[0]
				_facing[SPRAY_GLIDE_KEY - id] = [g[0], now]
	else:
		_glide_spots(out)
	var away := false
	for id: int in targets.keys():
		if id != lead_id and not walkers.has(id) and (out.spots[id] as Vector2).distance_to(targets[id]) > 0.02:
			away = true
	if k != settled and not holding and not away:
		settled = k
	_facing[key] = [settled, k, since, now]
	if settled == k and not away:
		return
	# 다시 서는 중: 뒤 사람은 호스를 놓고 걷는 그림, 바닥 호스는 관창수의 관창 결합구까지
	for id: int in targets.keys():
		if id == lead_id or walkers.has(id):
			continue
		var cur: Vector2 = out.spots[id]
		var to_go: Vector2 = (targets[id] as Vector2) - cur
		var going := not holding and to_go.length() > 0.02
		out.anims[id] = "crouch_walk" if low else ("walk" if going else "idle")
		var look := to_go if going else lp - cur
		out.ks[id] = SpriteArt.dir8(look) if look.length_squared() > 0.0001 else k
		walkers[id] = going and not sim.clock.paused
	out.walk = walkers
	var back: Variant = HoseDraw.end_of(lead_anim, "back")
	if back == null or trail.is_empty():
		return
	var facing := Vector2.RIGHT.rotated(k * PI / 4.0)
	var tail := HoseDraw.end_spot(lp, facing, back, cell_m)
	out.ground_tail = tail
	out.tail_dir = facing
	out.tail_h = (back as Vector3).z
	out.ground_end = clampf(_tail_dist(trail, tail, (back as Vector3).z, lp, cell_m), float(trail.dist[0]), float(trail.dist[trail.dist.size() - 1]))


## 방수 줄이 벽을 넘으면 간격을 좁힌다: 뒤 사람이 앞사람과 벽 사이에 들어오도록 앞사람 쪽으로 당긴다 (spray_min_gap_m 까지).
## 맨 뒤 사람의 호스 끝(tail)도 같이 옮긴다
func _pull_in_line(chain: Dictionary, at_level: int, cell_m: float) -> void:
	var spots: Array = chain.spots
	var min_gap := float(HoseDraw.style().get("spray_min_gap_m", 0.45)) / cell_m
	for i in range(1, spots.size()):
		var prev: Vector2 = spots[i - 1]
		var want: Vector2 = spots[i]
		if _floor_clear(at_level, prev, want):
			continue
		var dir := want - prev
		var full := dir.length()
		var placed := prev + dir.normalized() * minf(full, min_gap)
		for f: float in [0.8, 0.65, 0.5]:
			var p := prev + dir * f
			if full * f >= min_gap and _floor_clear(at_level, prev, p):
				placed = p
				break
		var moved := placed - want
		spots[i] = placed
		# 뒤 사람들도 같이 당긴다
		for j in range(i + 1, spots.size()):
			spots[j] = (spots[j] as Vector2) + moved
		if chain.has("tail"):
			chain.tail.pos = (chain.tail.pos as Vector2) + moved


## 방수 중 호스 정리 (2026-11-24 사용자: 꺾인 곳에서는 3번이 호스 전개 때처럼 호스를 정리하며 호스 앞뒤로 움직인다).
## 줄에서 빠진 사람(loose)을 깔린 호스 길 위에 세운다: 2번 뒤(ground = 바닥 호스가 2번 그림에 닿는 거리)에서 spray_tidy_near_m 물러난 곳과
## 거기서 spray_tidy_range_m 더 뒤 사이를 낮은 자세로 오가고, 양 끝에서 잠깐 멈춘다. 줄에 선 사람(taken 자리)과는 chain_min_sep_m 넘게 떨어진다.
## 시간은 현장 시간 — 일시정지하면 멈춘다. 호스가 짧아 설 자리가 없으면 아무것도 하지 않는다 (그 사람은 제자리에 서 있다).
## out 에 anims·spots·ks 와 walk {대원 id: 걷는 중인가} 를 넣는다
func _spray_tidy(out: Dictionary, loose: Array[Firefighter], art: SpriteArt.SpriteSet, trail: Dictionary, taken: Array, ground: float, cell_m: float, alpha: float) -> void:
	if art.frames("crouch_walk") <= 0:
		return
	var st := HoseDraw.style()
	var first: float = trail.dist[0]
	var end: float = trail.dist[trail.dist.size() - 1]
	var sep := float(st.get("chain_min_sep_m", 1.2)) / cell_m
	var near := ground - float(st.get("spray_tidy_near_m", 1.0)) / cell_m
	while near > first:
		var apart := true
		for q: Vector2 in taken:
			apart = apart and HoseDraw.point_at(trail, near).distance_to(q) >= sep
		if apart:
			break
		near -= 0.25
	if near < first + 0.5:
		return
	var far := maxf(first + 0.5, near - float(st.get("spray_tidy_range_m", 2.5)) / cell_m)
	var speed := maxf(0.05, float(st.get("spray_tidy_speed_mps", 0.5)))
	var dwell := maxf(0.0, float(st.get("spray_tidy_dwell_s", 2.0)))
	var walk_s := (near - far) * cell_m / speed
	var now := (sim.clock.tick + alpha) * SimClock.TICK_DT
	out.walk = {}
	for n in loose.size():
		var ff := loose[n]
		# 가까운 끝에서 멈춤 → 뒤로 걷기 → 먼 끝에서 멈춤 → 앞으로 걷기
		var t := fposmod(now + ff.id * 1.7, 2.0 * (walk_s + dwell)) if walk_s + dwell > 0.0 else 0.0
		var d := near
		var forward := true
		var walking := false
		if walk_s >= 0.5:
			if t < dwell:
				pass
			elif t < dwell + walk_s:
				d = lerpf(near, far, (t - dwell) / walk_s)
				forward = false
				walking = true
			elif t < 2.0 * dwell + walk_s:
				d = far
				forward = false
			else:
				d = lerpf(far, near, (t - 2.0 * dwell - walk_s) / walk_s)
				walking = true
		# 둘째부터는 더 뒤에서
		d = maxf(first, d - n * sep)
		var along := HoseDraw.point_at(trail, minf(end, d + 0.6)) - HoseDraw.point_at(trail, maxf(first, d - 0.6))
		if along.length_squared() < 0.0001:
			continue
		# 호스 정리: 건물 안(연기층 아래)은 낮은 자세, 밖은 서서 (2026-11-30)
		out.anims[ff.id] = "crouch_walk" if _indoor_at(ff) else "walk"
		out.spots[ff.id] = HoseDraw.point_at(trail, d)
		out.ks[ff.id] = SpriteArt.dir8(along if forward else -along)
		out.walk[ff.id] = walking and not sim.clock.paused


## 문 앞 방수태세(E4)일 때 바닥 호스가 끝나는 곳 {ground_end, ground_tail, tail_dir, tail_h} — 관창수가 겨눈 관창의 결합구. 아니면 빈 것
func _ready_hose_end(crew: Crew, art: SpriteArt.SpriteSet, hose: HoseLine) -> Dictionary:
	if sim.doors.tasks.is_empty() and sim.cards.checking_door(crew.id) == null:
		return {}
	var rl := _door_ready_layout(crew, art)
	var back: Variant = HoseDraw.end_of("spray_ln", "back")
	if rl.is_empty() or back == null or crew.leader == null:
		return {}
	var cell_m := sim.units.cell_size_m
	var facing := Vector2.RIGHT.rotated(int(rl.k) * PI / 4.0)
	var spot: Vector2 = rl.spot
	var trail := HoseDraw.trail(hose, crew.leader.level, UnitsView.display_pos(crew.leader, 0.0))
	if trail.is_empty():
		return {}
	var tail := HoseDraw.end_spot(spot, facing, back, cell_m)
	return {"ground_tail": tail, "tail_dir": facing, "tail_h": (back as Vector3).z,
		"ground_end": clampf(_tail_dist(trail, tail, (back as Vector3).z, spot, cell_m), float(trail.dist[0]), float(trail.dist[trail.dist.size() - 1]))}


## 바닥 호스가 끝나는 거리 (칸): 그림 속 호스의 끝(tail)과 가장 가까운 호스 길 위의 곳.
## 끝이 바닥이 아니면 (관창수가 혼자 든 관창의 결합구 — 몸 앞에 있다) 그 사람 뒤 0.3m 에서 바닥을 떠나 올라간다
func _tail_dist(trail: Dictionary, tail: Vector2, h_m: float, spot: Vector2, cell_m: float) -> float:
	if h_m > 0.3:
		return HoseDraw._trail_dist(trail, spot) - 0.3 / cell_m
	return HoseDraw._trail_dist(trail, tail)


## 두 자리(칸 좌표) 사이가 걸을 수 있는 바닥으로 이어져 있는가 (벽·빈 곳을 지나지 않는가)
func _floor_clear(at_level: int, from: Vector2, to: Vector2) -> bool:
	var n := maxi(1, ceili(from.distance_to(to) / 0.25))
	for s in n + 1:
		var p := from.lerp(to, float(s) / n)
		if not sim.building.is_walkable(at_level, floori(p.x), floori(p.y)):
			return false
	return true


## 잠긴 문을 부수는 중인가 (그 문 가까이에서, 사람이 모자라 기다리는 중이 아닐 때)
func _forcing(task: DoorSystem.Task, ff: Firefighter) -> bool:
	if not task.open or task.waiting_people or task.opening == null or not task.opening.locked or task.opening.cells.is_empty():
		return false
	# 문 옆에서 기다리는 분대는 문을 부수지 않는다 (2026-11-24 — 두 분대가 같은 두 자리에 겹쳐 그려졌다)
	if task.stacked(ff.crew_id):
		return false
	if ff.level != task.opening.level:
		return false
	var c := door_center(task.opening)
	if ff.pos.distance_to(c) <= 3.5:
		return true
	# 조장이 문 앞에 와 있고 이 조원이 멈춰 섰으면 (대각선으로 줄을 서면 셋째가 3.5칸 밖에 선다 — 2026-12-08 옥타일 길찾기 뒤)
	var crew := sim.units.get_crew(ff.crew_id)
	return crew != null and not ff.is_moving() and crew.leader.level == ff.level and crew.leader.pos.distance_to(c) <= 3.5


## 문 칸들의 가운데 (칸 좌표)
static func door_center(o: Opening) -> Vector2:
	var c := Vector2.ZERO
	for cell in o.cells:
		c += Vector2(cell) + Vector2(0.5, 0.5)
	return c / maxf(1.0, o.cells.size())


## 문 개방 배치 (A1): 대원이 서 있는 쪽에서 문을 보는 방향(축 방향 4개 중 하나)과, 그쪽 벽면의 문틈(문 가운데).
## 문이 여러 칸이면 벽은 그 칸들이 놓인 방향이고 보는 방향은 그에 수직이다. → {k 방향(8방향), facing, seam 칸 좌표}
static func force_frame(o: Opening, from: Vector2) -> Dictionary:
	var center := door_center(o)
	var v := center - from
	var facing := Vector2.ZERO
	if o.cells.size() > 1:
		var along := Vector2(o.cells[o.cells.size() - 1] - o.cells[0])
		facing = Vector2(-along.y, along.x).normalized()
		if facing.dot(v) < 0.0:
			facing = -facing
	elif absf(v.x) >= absf(v.y):
		facing = Vector2(signf(v.x) if v.x != 0.0 else 1.0, 0.0)
	else:
		facing = Vector2(0.0, signf(v.y))
	return {"k": SpriteArt.dir8(facing), "facing": facing, "seam": center - facing * 0.5}


## 구울 때 적은 자리(기준점에서 보는 방향으로 fwd_m, 오른쪽으로 right_m)를 칸 좌표로 (cell_m = 칸 한 변 m)
static func stand_spot(seam: Vector2, facing: Vector2, stand: Dictionary, cell_m: float) -> Vector2:
	var right := facing.rotated(PI / 2.0)
	return seam + (facing * float(stand.get("fwd_m", 0.0)) + right * float(stand.get("right_m", 0.0))) / maxf(0.01, cell_m)


## 그 조가 이 문을 부수는 배치: {k, seam, spots {대원 id: 칸 좌표}, anims {대원 id: 동작}} — 조장 force_a, 짝 force_b
func _force_layout(task: DoorSystem.Task, crew: Crew, art: SpriteArt.SpriteSet) -> Dictionary:
	var fr := force_frame(task.opening, crew.leader.pos)
	var out := {"k": fr.k, "seam": fr.seam, "spots": {}, "anims": {}}
	var names := ["force_a", "force_b"]
	# 문을 젖히는 두 사람: 2인 조는 조장·짝, 분대(일하는 조원 3명 이상)는 둘째·셋째 —
	# 선두(관창수·팀장)는 문 앞에서 기다린다 (2026-11-16 결정, 방수태세 그림은 나중에)
	var workers: Array[Firefighter] = crew.workers()
	var order: Array[Firefighter] = workers.duplicate()
	if workers.size() >= 3:
		order = workers.slice(1)
		order.append(workers[0])
	var n := 0
	for ff in order:
		if ff.incapacitated or n >= 2:
			continue
		var anim: String = names[n]
		out.anims[ff.id] = anim
		out.spots[ff.id] = stand_spot(fr.seam, fr.facing, art.stand(anim), sim.units.cell_size_m)
		n += 1
	return out


# --- 운반 배치 (2026-11-15) ---

## 운반 배치의 자리 (칸). mode "lift" = 2인 운반(사지운반법): 앞사람 = 조장, 뒷사람 = 짝, 옮겨지는 사람은 그 사이에 들려 있다 /
## "drag" = 1인 운반(구조대상자 끌기): 조장이 끌고, 옮겨지는 사람은 뒤에 바닥으로, 짝은 앞에서 길을 살핀다. dir = 가는 방향.
## → {partner 짝의 자리, victim 옮겨지는 사람의 자리, victim_h 그 높이(m)}. 거리·높이는 data/art.json carry_layout
static func carry_spots(mode: String, lead: Vector2, dir: Vector2, cfg: Dictionary) -> Dictionary:
	if mode == "lift":
		var gap := float(cfg.get("lift_gap_cells", 3.0))
		return {"partner": lead - dir * gap, "victim": lead - dir * gap * 0.5, "victim_h": float(cfg.get("lift_height_m", 0.55))}
	return {"partner": lead + dir * float(cfg.get("drag_partner_cells", 1.6)),
		"victim": lead - dir * float(cfg.get("drag_victim_cells", 1.9)), "victim_h": float(cfg.get("drag_height_m", 0.05))}


## 운반 방식: 조장이 낮은 자세(연기층 아래)이거나 짝이 없으면 끌기, 아니면 2인 운반
static func carry_mode(crew: Crew) -> String:
	# 들 사람이 둘이 안 되면 끌기 (분대는 일하는 조원 중 움직일 수 있는 사람 수)
	var solo := crew.able_workers() < 2
	return "drag" if (crew.leader.crouched or solo) else "lift"


## 그 조가 누군가를 옮기는 중이면 배치 {mode, k 가는 방향(8방향), dir, lead, partner, victim, victim_h, kind, target}, 아니면 빈 것
func _carry_layout(crew: Crew, alpha: float) -> Dictionary:
	var task := sim.rescue.task_of_crew(crew.id)
	if not (task is RescueSystem.CarryTask and task.carrying):
		return {}
	var k := int(_facing.get(crew.leader.id, 1))
	var dir := Vector2.RIGHT.rotated(k * PI / 4.0)
	var lead := UnitsView.display_pos(crew.leader, alpha)
	var mode := carry_mode(crew)
	var out := carry_spots(mode, lead, dir, SpriteArt.config().get("carry_layout", {}))
	out.merge({"mode": mode, "k": k, "dir": dir, "lead": lead, "kind": task.kind, "target": task.target_id, "victim_anim": ""})
	# 2인 운반 (A2, 2026-11-15 사용자가 블렌더에서 확인): 구울 때 적은 자리 — 기준점 = 앞사람(조장), 뒷사람·구조대상자는 그 뒤
	if mode == "lift":
		var crew_art := SpriteArt.get_set(str(SpriteArt.config().get("crew", "")))
		var cell_m := sim.units.cell_size_m
		if crew_art != null and not crew_art.stand("lift_b").is_empty():
			out.partner = stand_spot(lead, dir, crew_art.stand("lift_b"), cell_m)
		if task.kind == "victim":
			var vart := SpriteArt.victim_set(sim.rescue.victims[task.target_id].label())
			if vart != null and vart.frames("lift_v") > 0:
				out.victim = stand_spot(lead, dir, vart.stand("lift_v"), cell_m)
				out.victim_h = 0.0
				out.victim_anim = "lift_v"
				out.victim_dir = k
	# 1인 운반 = 끌기 (A3, 2026-11-15 사용자가 블렌더에서 확인): 장면에서 대원은 구조대상자를 본다(가는 방향의 반대) —
	# 구조대상자 자리는 대원이 보는 쪽으로 구운 거리만큼
	elif task.kind == "victim":
		var vart := SpriteArt.victim_set(sim.rescue.victims[task.target_id].label())
		if vart != null and vart.frames("drag_v") > 0:
			out.victim = stand_spot(lead, -dir, vart.stand("drag_v"), sim.units.cell_size_m)
			out.victim_h = 0.0
			out.victim_anim = "drag_v"
			out.victim_dir = posmod(k + 4, 8)
	return out


## 그 대원이 옮겨지는 중(쓰러진 대원 구출)이면 그 배치
func _ff_carry_layout(ff: Firefighter, alpha: float) -> Dictionary:
	if not ff.incapacitated:
		return {}
	for t in sim.rescue.carries:
		if t.carrying and t.kind == "ff" and t.target_id == ff.id:
			return _carry_layout(sim.units.get_crew(t.crew_id), alpha)
	return {}


## 문을 확인·열거나(B1) 부수는(A1) 조원이 서는 자리 (칸 좌표). 그 일을 하는 조원이 아니면 null.
## 조건은 자세(_unit_pose)의 문 확인·개방·파괴와 같다 — 자세와 자리가 서로 다른 배치에서 나오지 않게
func _door_work_spot(ff: Firefighter, crew: Crew, art: SpriteArt.SpriteSet) -> Variant:
	if crew == null or art == null or (sim.doors.tasks.is_empty() and sim.cards.checking_door(crew.id) == null):
		return null
	var dl := _door_check_layout(crew, art)
	if not dl.is_empty() and int(dl.opener) == ff.id:
		return dl.spot
	var dt := sim.doors.task_of_crew(crew.id)
	if dt != null and _forcing(dt, ff) and art.frames("force_a") > 0:
		var lay := _force_layout(dt, crew, art)
		if lay.spots.has(ff.id):
			return lay.spots[ff.id]
	return null


## 옮겨 서기를 하지 않는 동작: 쓰러짐·들려 감·들것·응급처치처럼 자리가 다른 사람·환자에 묶인 것
const NO_SETTLE_ANIMS: Array[String] = ["down", "fan_pull", "lift_f", "lift_b", "drag", "carry", "cot_a", "cot_b", "stretcher_a", "stretcher_b", "aid_a", "aid_b"]


## 대원을 그리는 자리. 배치 자리(_shown_pos_raw)가 한순간에 뛰면 그리로 걸어서 옮겨 간다 (2026-11-27 — 스타크래프트·CoH 처럼 순간이동 없이):
##   - 목표 자리가 이어서 움직이면(걷기·미끄러짐) 그대로 따라간다
##   - 목표 자리가 뛰면(대형이 바뀜: 호스 꺼내기 → 끼고 걷기 → 문 앞 → 방수 줄) settle_mps 빠르기로 좁혀 간다
##   - 층이 바뀌었거나, 0.5초 넘게 그리지 않았거나, settle_snap_m 보다 멀면 바로 그 자리
func _shown_pos(ff: Firefighter, alpha: float) -> Vector2:
	var raw := _shown_pos_raw(ff, alpha)
	if not smooth or ff.incapacitated or ff.aboard:
		return raw
	var rt := sim.rescue.task_of_crew(ff.crew_id)
	if rt is RescueSystem.CarryTask and (rt as RescueSystem.CarryTask).carrying:
		return raw
	var key := SETTLE_KEY - ff.id
	var now := Time.get_ticks_msec()
	var cell_m := sim.units.cell_size_m
	var st: Variant = _facing.get(key)
	var style := HoseDraw.style()
	if not st is Array or now - int(st[1]) > 500 or int(st[3]) != ff.level \
			or (st[0] as Vector2).distance_to(raw) * cell_m > float(style.get("settle_snap_m", 6.0)):
		_facing[key] = [raw, now, raw, ff.level]
		return raw
	var pos: Vector2 = st[0]
	var d_raw: Vector2 = raw - (st[2] as Vector2)
	if d_raw.length() * cell_m <= float(style.get("settle_jump_m", 0.4)):
		pos += d_raw
	var dt := 0.0 if sim.clock.paused else (now - int(st[1])) / 1000.0 * maxf(1.0, sim.clock.speed)
	pos = pos.move_toward(raw, float(style.get("settle_mps", 2.2)) / cell_m * dt)
	_facing[key] = [pos, now, raw, ff.level]
	return pos


## 옮겨 서는 중이면 남은 거리(목표 − 그린 자리, 셀). 아니면 ZERO
func _settle_gap(ff: Firefighter) -> Vector2:
	var st: Variant = _facing.get(SETTLE_KEY - ff.id)
	if not st is Array or int(st[3]) != ff.level or Time.get_ticks_msec() - int(st[1]) > 500:
		return Vector2.ZERO
	return (st[2] as Vector2) - (st[0] as Vector2)


## 동작 유지: 서 있는 동작끼리 바뀔 때는 새 동작이 anim_hold_ms 동안 이어져야 바꾼다 — 한 틱 바뀌었다 돌아오는 깜빡임을 거른다.
## 걷기 시작(moving)과 쓰러짐은 바로 바꾼다
func _hold_anim(id: int, anim: String, moving: bool) -> String:
	var key := ANIM_HOLD_KEY - id
	var now := Time.get_ticks_msec()
	var st: Variant = _facing.get(key)
	if not st is Array or moving or anim == "down" or anim == str(st[0]) or now - int(st[3]) > 500:
		_facing[key] = [anim, anim, now, now]
		return anim
	var since := int(st[2]) if str(st[1]) == anim else now
	if now - since >= int(HoseDraw.style().get("anim_hold_ms", 200)):
		_facing[key] = [anim, anim, now, now]
		return anim
	_facing[key] = [st[0], anim, since, now]
	return str(st[0])


func _shown_pos_raw(ff: Firefighter, alpha: float) -> Vector2:
	if ff.climbing():
		var cl := _climb_layout(ff)
		if not cl.is_empty():
			return cl.pos
	var p := UnitsView.display_pos(ff, alpha)
	if not ff.incapacitated and not sim.water.hoses.is_empty():
		# 호스 꺼내기 (E1): 1번·2번은 차 후면 앞 정해진 자리에
		var fc := sim.units.get_crew(ff.crew_id)
		var fh := sim.water.held_hose(fc.id) if fc != null else null
		if fh != null and fh.fetch_until >= 0:
			var fart := SpriteArt.get_set(str(SpriteArt.config().get("crew", "")))
			var fl := _hose_fetch_layout(fc, fart)
			if not fl.is_empty() and fl.spots.has(ff.id):
				return fl.spots[ff.id]
	if not ff.incapacitated and not sim.water.hoses.is_empty():
		var sc := sim.units.get_crew(ff.crew_id)
		if sc != null and sc.leader != ff:
			var sart := SpriteArt.get_set(str(SpriteArt.config().get("crew", "")))
			# 문을 확인·열거나 부수는 조원은 문 앞 자리가 먼저다 — 자세(_unit_pose)가 문 동작을 방수 줄·호스 끼고 걷기보다 먼저 고르므로
			# 자리도 같은 순서로 (2026-11-24 사용자: 호스를 가진 조가 문을 열 때 관창수만 문 앞에 남고 다른 조원이 사라졌다 —
			# 문 여는 자세를 한 채 호스 길 위 자리(문에서 몇 칸 뒤, 펌프차 쪽)에 그려졌다)
			var ds: Variant = _door_work_spot(ff, sc, sart)
			if ds != null:
				return ds
			# 문 개방 중인 분대의 나머지 조원은 경첩 쪽 문 정면 띠 밖에 줄을 선다 (2026-11-24) — 호스 길 위(문 정면일 수 있다)가 아니라
			var dtl := _door_team_layout(sc, sart)
			if dtl.get("spots", {}).has(ff.id):
				return dtl.spots[ff.id]
			var sl := _spray_layout(sc, sart, alpha)
			if not sl.is_empty():
				return sl.spots.get(ff.id, p)
			# 호스 끼고 걷기: 2·3번은 호스가 깔린 길 위, 1번 뒤 정해진 거리에
			var hl := _hose_carry_layout(sc, sart, alpha)
			if not hl.is_empty():
				return hl.spots.get(ff.id, p)
	if not ff.incapacitated:
		var hp := _helper_pose(ff)
		if not hp.is_empty():
			return hp.pos
	if not sim.ems.patients.is_empty() and not ff.incapacitated:
		var ec := sim.units.get_crew(ff.crew_id)
		if ec != null:
			var eart := SpriteArt.crew_set(sim.units.squads[ec.squad_id].type)
			var al := _aid_layout(ec, eart, alpha)
			if not al.is_empty():
				return al.spots.get(ff.id, p)
			var el := _ems_carry_layout(ec, eart, alpha)
			if not el.is_empty():
				return el.spots.get(ff.id, p)
	if not ff.incapacitated and (not sim.doors.tasks.is_empty() or sim.cards.checking_door(ff.crew_id) != null):
		var dc := sim.units.get_crew(ff.crew_id)
		var dart := SpriteArt.crew_set(sim.units.squads[dc.squad_id].type) if dc != null else null
		var dl := _door_check_layout(dc, dart)
		if not dl.is_empty() and int(dl.opener) == ff.id:
			return dl.spot
		# 호스 없는 조(구조대 등)의 조원도 문 개방 중에는 경첩 쪽 문 정면 띠 밖에 줄을 선다 (2026-11-24)
		if dc != null and dc.leader != ff:
			var dtl := _door_team_layout(dc, dart)
			if dtl.get("spots", {}).has(ff.id):
				return dtl.spots[ff.id]
		# 문 앞 방수태세 (E4): 관창수는 문 옆 정해진 자리에
		if dc != null and dc.leader == ff and not sim.water.hoses.is_empty():
			var rl := _door_ready_layout(dc, dart)
			if not rl.is_empty():
				return rl.spot
		# 호스 없는 조(구조대 등)의 선두는 방수태세 자리처럼 문에서 물러나 기다린다
		if dc != null and dc.leader == ff:
			var lw: Variant = _door_lead_wait_spot(dc, dart)
			if lw != null:
				return lw
		var wl := _window_layout(dc, dart)
		if not wl.is_empty() and int(wl.breaker) == ff.id:
			return wl.spot
	if not ff.incapacitated and not sim.gas.workers.is_empty():
		var gc := sim.units.get_crew(ff.crew_id)
		if gc != null and gc.leader == ff:
			var gart := SpriteArt.crew_set(sim.units.squads[gc.squad_id].type)
			var gl := _gas_layout(gc, gart)
			if not gl.is_empty():
				return gl.spot
	if not ff.incapacitated and not sim.rekindle.tasks.is_empty():
		var oc := sim.units.get_crew(ff.crew_id)
		if oc != null and oc.partner == ff:
			var oart := SpriteArt.crew_set(sim.units.squads[oc.squad_id].type)
			var ol := _overhaul_layout(oc, oart, alpha)
			if not ol.is_empty():
				return ol.spots.get(ff.id, p)
	if not sim.rescue.searches.is_empty() and not ff.incapacitated:
		var scr := sim.units.get_crew(ff.crew_id)
		if scr != null and scr.leader != ff:
			var art0 := SpriteArt.get_set(str(SpriteArt.config().get("crew", "")))
			var srl := _search_layout(scr, art0, alpha)
			if not srl.is_empty():
				return srl.spots.get(ff.id, p)
	if not sim.doors.tasks.is_empty() and not ff.incapacitated:
		var dt := sim.doors.task_of_crew(ff.crew_id)
		if dt != null and _forcing(dt, ff):
			var art := SpriteArt.get_set(str(SpriteArt.config().get("crew", "")))
			if art != null and art.frames("force_a") > 0:
				var lay := _force_layout(dt, sim.units.get_crew(ff.crew_id), art)
				return lay.spots.get(ff.id, p)
	if sim.rescue.carries.is_empty():
		return _line_stagger(ff, p)
	if ff.incapacitated:
		var held := _ff_carry_layout(ff, alpha)
		return held.victim if not held.is_empty() else p
	var crew := sim.units.get_crew(ff.crew_id)
	if crew != null and crew.leader != ff and crew.mate() == ff:
		var lay := _carry_layout(crew, alpha)
		if not lay.is_empty():
			return lay.partner
	return _cross_crew_nudge(ff, _line_stagger(ff, p))


## 다른 분대 사람과 겹쳐 지나가지 않게 (2026-12-08 대원 움직임 — 걷는 분대가 선 분대를 뚫고 지나갔다):
## 걷는 대원이 다른 분대 대원(·지휘관)과 cross_avoid_m 안으로 붙으면 그 사람에게서 멀어지는 쪽으로 비켜 그린다.
## 선 사람은 그대로 두고 걷는 사람만 비킨다. 비킨 자리가 벽이면 그대로. 시뮬레이션 자리는 바꾸지 않는다
func _cross_crew_nudge(ff: Firefighter, p: Vector2) -> Vector2:
	if ff.incapacitated or ff.aboard or ff.pos.distance_squared_to(ff.prev_pos) < 0.000001:
		return p
	var r := float(HoseDraw.style().get("cross_avoid_m", 0.7)) / sim.units.cell_size_m
	var push := Vector2.ZERO
	var others: Array = sim.units.firefighters.duplicate()
	others.append(sim.command.commander)
	for o: Firefighter in others:
		if o == ff or o.crew_id == ff.crew_id or o.level != ff.level or o.aboard:
			continue
		var d := p - o.pos
		var dist := d.length()
		if dist >= r:
			continue
		if dist < 0.001:
			d = (ff.pos - ff.prev_pos).rotated(PI / 2.0)
		push += d.normalized() * (r - dist)
	if push == Vector2.ZERO:
		return p
	push = push.limit_length(r)
	var q := p + push
	return q if sim.building.is_walkable(ff.level, floori(q.x), floori(q.y)) else p


## 줄지어 걷거나 선 분대: 조원을 걷는 방향의 옆으로 번갈아 비켜 그린다 (2026-12-08 — 0.5m 간격이라 셋이 한 몸처럼 겹쳐 보였다).
## 조장은 그대로, 2번은 오른쪽·3번은 왼쪽… 비킨 자리가 벽이면 반대쪽, 둘 다 벽이면 그대로. 시뮬레이션 자리는 바꾸지 않는다
func _line_stagger(ff: Firefighter, p: Vector2) -> Vector2:
	if ff.incapacitated:
		return p
	var crew := sim.units.get_crew(ff.crew_id)
	if crew == null or crew.leader == ff or crew.list.size() < 2:
		return p
	var k := crew.list.find(ff)
	if k < 1:
		return p
	var lead := crew.leader
	if lead.level != ff.level or lead.pos.distance_to(ff.pos) * sim.units.cell_size_m > float(HoseDraw.style().get("settle_snap_m", 6.0)):
		return p
	# 걷는 방향: 조장이 걷고 있으면 그 방향, 서 있으면 조장이 보는 방향
	var dir := lead.pos - lead.prev_pos
	if dir.length_squared() < 0.000001:
		dir = Vector2.RIGHT.rotated(int(_facing.get(lead.id, 1)) * PI / 4.0)
	var side := dir.normalized().rotated(PI / 2.0) * (float(HoseDraw.style().get("line_stagger_m", 0.3)) / sim.units.cell_size_m)
	if k % 2 == 0:
		side = -side
	var b := sim.building
	for q: Vector2 in [p + side, p - side]:
		if b.is_walkable(ff.level, floori(q.x), floori(q.y)):
			return q
	return p


## 구조대상자를 그리는 자리: 옮겨지는 중이면 배치 자리
func _victim_shown_pos(v: Victim, alpha: float) -> Vector2:
	if v.carried_by < 0:
		return v.pos
	var lay := _carry_layout(sim.units.get_crew(v.carried_by), alpha)
	return lay.victim if not lay.is_empty() else v.pos


## 요구조자 그림 자세 [동작, 방향, 장, 색] — 실제 그림과 테두리가 같은 것을 쓴다
func _victim_pose(v: Victim, art: SpriteArt.SpriteSet) -> Array:
	var walking := sim.evac.paths.has(v.id) and v.state == Victim.State.CONSCIOUS
	var standing := v.state == Victim.State.CONSCIOUS
	var anim := "walk" if walking else ("idle" if standing else "down_up")
	# 구조 요청 (B8, 2026-11-16 사용자가 블렌더에서 확인): 창가 요구조자가 의식이 있으면 창밖으로 몸을 내밀어 두 팔을 흔든다
	if v.jumper and standing and not walking and v.carried_by < 0 and art.frames("wave") > 0:
		anim = "wave"
	var tint := Color(0.55, 0.55, 0.6) if v.state == Victim.State.DEAD else Color.WHITE
	var dir := (v.id * 3) % 8
	if anim == "wave":
		# 창밖을 보고 흔든다 (2026-12-10 사용자: 다른 방향을 보고 흔들어 밖에서 구조 요청이 보이지 않았다)
		var ww := _wave_window(v)
		if not ww.is_empty():
			dir = SpriteArt.dir8(ww.n)
	return [anim, dir, SpriteArt.frame_at(anim, art.frames(anim), v.id * 0.5), tint]


## 창가에서 손 흔드는 요구조자의 창: 같은 층에서 가장 가까운(WAVE_WINDOW_CELLS 안) 바깥 창.
## {n: 바깥 방향, at: 그림 자리(창 안쪽 창턱, 칸 좌표), o: 창} — 없으면 빈 것
func _wave_window(v: Victim) -> Dictionary:
	var best: Opening = null
	var best_d := WAVE_WINDOW_CELLS
	for o in sim.fire.openings:
		if o.kind != Opening.Kind.WINDOW or o.level != v.level or (o.room_a != Opening.OUTSIDE and o.room_b != Opening.OUTSIDE):
			continue
		var d := o.center().distance_to(v.pos)
		if d < best_d:
			best_d = d
			best = o
	if best == null:
		return {}
	var n := sim.perception.outward(best)
	if n == Vector2.ZERO:
		return {}
	# 창 칸 안쪽 가장자리 (몸이 창틀에 닿고 상체는 창밖으로 — 구운 wave 그림이 그렇다)
	return {"n": n, "at": best.center() - n * WAVE_SILL_IN_CELLS, "o": best}


## 요구조자를 그릴 자리 (칸 좌표): 창가에서 손 흔들면 창턱, 아니면 제자리
func _victim_draw_pos(v: Victim, anim: String) -> Vector2:
	if anim == "wave":
		var ww := _wave_window(v)
		if not ww.is_empty():
			return ww.at
	return v.pos


## 임무 역할 이름표: RIT·현장안전담당 (헬멧 색은 바꾸지 않는다)
func _role_tag(crew: Crew) -> String:
	match sim.command.safety.role_of(crew.id):
		SafetySystem.Role.RIT:
			return " RIT"
		SafetySystem.Role.OFFICER:
			return " 안전"
	return ""


## 현장지휘관: 흰 몸체·빨간 안전모, "지휘" 표시
func _draw_commander(alpha: float) -> void:
	var c := sim.command.commander
	var p := UnitsView.display_pos(c, alpha)
	var feet := proj.to_screen(p, 0.0)
	_contact_shadow(feet, 10, 5, 0.3)
	if selection.commander_selected:
		# 대원과 같은 발밑 입체 고리 (2026-12-13). 몸 노란 외곽선은 가려졌을 때만 (_draw_select_marks)
		_select_ring(feet, true)
	var art := SpriteArt.get_set(str(SpriteArt.config().get("commander", "")))
	var delta := c.pos - c.prev_pos
	var moving := c.level == c.prev_level and delta.length_squared() > 0.000001
	if moving:
		_facing[-1] = SpriteArt.dir8(delta)
		_cmd_turn_t = 0.0
	else:
		_face_building(c)
	var anim := "walk" if moving else "idle"
	if art == null or not art.draw(_ci, anim, int(_facing.get(-1, 1)), SpriteArt.frame_at(anim, art.frames(anim)), feet,
			Color.WHITE, SpriteArt.helmet_color("지휘")):
		_draw_figure(p, 1.0, PlanStyle.COMMANDER_BODY, PlanStyle.COMMANDER_HELMET)
	var label := proj.to_screen(p, UNIT_LABEL_M)
	_ci.draw_string(PlanStyle.font(), label + Vector2(-30, 0), "지휘", HORIZONTAL_ALIGNMENT_CENTER, 60, 12, Color.WHITE)


## 멈춘 지휘관이 건물 쪽으로 한 칸(45°)씩 몸을 돌릴 때까지 쌓인 실제 초
var _cmd_turn_t := 0.0
var _cmd_turn_ms := 0


## 멈춘 지휘관은 건물 바깥 땅에 서 있으면 건물에서 가장 가까운 곳을 바라본다 (2026-12-12 사용자 결정 —
## 고정지휘·이동지휘 모두 현장을 보며 지휘한다, SOP 101-3). 45°씩 commander_turn_step_s 마다 돌아 휙 돌지 않는다.
## 건물 안(전진지휘)·다른 층이면 걸어온 방향 그대로
func _face_building(c: Firefighter) -> void:
	var now := Time.get_ticks_msec()
	var dt := clampf((now - _cmd_turn_ms) / 1000.0, 0.0, 0.5)
	_cmd_turn_ms = now
	var b := sim.building
	var lv := b.levels()[0]
	if c.level != lv:
		return
	var fp := Rect2(b.footprint(lv))
	if fp.has_point(c.pos):
		return
	var near := Vector2(clampf(c.pos.x, fp.position.x, fp.end.x), clampf(c.pos.y, fp.position.y, fp.end.y))
	var want := SpriteArt.dir8(near - c.pos)
	var cur := int(_facing.get(-1, want))
	if cur == want:
		_cmd_turn_t = 0.0
		return
	var step_s := stack.params.commander_turn_step_s if stack != null and stack.params != null else 0.0
	if step_s <= 0.0:
		_facing[-1] = want
		return
	_cmd_turn_t += dt
	while _cmd_turn_t >= step_s and cur != want:
		_cmd_turn_t -= step_s
		var diff := posmod(want - cur, 8)
		cur = posmod(cur + (1 if diff <= 4 else -1), 8)
	_facing[-1] = cur


## 관계인: 사복 차림, 머리 위 이름
func _draw_witness(w: Witness) -> void:
	var feet := proj.to_screen(w.pos, 0.0)
	_contact_shadow(feet, 10, 5, 0.3)
	var art := _witness_art(w)
	if art == null or not art.draw(_ci, "idle", 1, SpriteArt.frame_at("idle", art.frames("idle"), 0.5), feet):
		_draw_figure(w.pos, 1.0, PlanStyle.WITNESS_BODY, PlanStyle.WITNESS_HEAD, false)
	var label := proj.to_screen(w.pos, UNIT_LABEL_M)
	_ci.draw_string(PlanStyle.font(), label + Vector2(-60, 0), "관계인 · %s" % w.name, HORIZONTAL_ALIGNMENT_CENTER, 120, 12, PlanStyle.WITNESS_HEAD)


## 구경꾼 자리 (지도 자료로 한 번만 고른다 — Onlookers)
var _crowd: Array = []
var _crowd_ready := false


func _onlookers() -> Array:
	if not _crowd_ready:
		_crowd_ready = true
		_crowd = Onlookers.place(sim.building, _footprint.get(_first_level, Rect2i()))
	return _crowd


## 구경꾼: 시민 그림이 건물 쪽을 보고 서서 숨쉰다 (이름표 없음 — 관계인과 구별)
func _draw_onlooker(i: int) -> void:
	var o: Dictionary = _crowd[i]
	var feet := proj.to_screen(o.pos, 0.0)
	_contact_shadow(feet, 10, 5, 0.3)
	var art := SpriteArt.citizen_set(str(o.kind))
	if art == null or not art.draw(_ci, "idle", int(o.dir), SpriteArt.frame_at("idle", art.frames("idle"), float(o.phase)), feet):
		_draw_figure(o.pos, 1.0, PlanStyle.WITNESS_BODY, PlanStyle.WITNESS_HEAD, false)


## 공기호흡기 잔량 막대 (경보 이하면 빨강)
## 머리 위 공기 막대 (2026-12-11 사용자 결정 — 잔량은 bar): 55bar(탈출 압력) 자리에 흰 눈금,
## 그 아래로 내려가면 막대가 빨갛게 깜빡이고 옆에 남은 압력 "48bar"
func _draw_air_bar(at: Vector2, ff: Firefighter) -> void:
	var r := Rect2(at.x - 13.0, at.y, 26.0, 5.0)
	_ci.draw_rect(r, PlanStyle.TANK_BG)
	var f := ff.air_ratio()
	var alarmed := ff.air_alarmed()
	var col := PlanStyle.AIR_LOW if alarmed else PlanStyle.AIR_OK
	if alarmed:
		col.a = 0.45 + 0.55 * (0.5 + 0.5 * sin(Time.get_ticks_msec() / 140.0))
	_ci.draw_rect(Rect2(r.position, Vector2(r.size.x * f, r.size.y)), col)
	var tx := r.position.x + r.size.x * Firefighter.alarm_ratio
	_ci.draw_line(Vector2(tx, r.position.y - 1.0), Vector2(tx, r.end.y + 1.0), Color(1, 1, 1, 0.85), 1.0)
	if alarmed:
		var tp := Vector2(r.end.x + 3.0, r.end.y + 2.0)
		var txt := "%dbar" % ff.air_bar()
		_ci.draw_string_outline(PlanStyle.font(), tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 4, Color(0, 0, 0, 0.9))
		_ci.draw_string(PlanStyle.font(), tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("fca5a5"))


# --- 차량·수관·방수 ---

## 수관: 물이 차기 전에는 납작한 띠, 찬 뒤에는 통통한 관, 1본마다 결합구 (HoseDraw — docs/motions.md D1·D2·D4)
func _draw_hoses(alpha := 0.0) -> void:
	var to_screen := func(p: Vector2) -> Vector2: return proj.to_screen(p, 0.03)
	var one: float = sim.water.hose_length_cells()
	# 높이 1m가 화면에서 올라가는 거리 — 부푼 호스를 반지름만큼 띄워 그린다
	var up := proj.to_screen(Vector2.ZERO, 1.0) - proj.to_screen(Vector2.ZERO, 0.0)
	var art := SpriteArt.get_set(str(SpriteArt.config().get("crew", ""))) if not thermal else null
	for h in sim.water.hoses:
		var lay := HoseDraw.layout(h, sim.units.get_vehicle(h.vehicle_id), sim.building)
		# 호스 끼고 걷는 중: 바닥 호스는 2번 뒤에서 끝나고 3번이 들어 올린 구간은 비운다 (그 부분은 대원 그림에 들어 있다)
		# 관창을 놓고 떠났거나 다시 잡으러 가는 수관은 아무도 들고 있지 않다 — 호스는 바닥에 깔린 그대로, 끝에 놓인 관창 (draw_nozzle)
		var hose_crew := sim.units.get_crew(h.crew_id) if h.held() else null
		var carry := _hose_carry_layout(hose_crew, art, alpha) if not h.charged else {}
		# 방수 중: 바닥 호스는 맨 뒤 사람의 그림 속 호스가 바닥에 닿은 곳에서 끝난다 (2026-11-24 — 전에는 관창수 발밑까지 그려 그림과 어긋났다)
		if carry.is_empty() and hose_crew != null and art != null and h.flowing:
			carry = _spray_layout(hose_crew, art, alpha)
		# 문 앞 방수태세 (E4): 관창수가 문 옆에서 겨눈 관창의 결합구까지 호스가 올라간다.
		# 이때 다른 조원은 문을 열고 있어 호스를 끼고 있지 않다 — 끼고 걷기 배치보다 먼저 본다
		if hose_crew != null and art != null and not h.flowing and h.fetch_until < 0:
			var ready_end := _ready_hose_end(hose_crew, art, h)
			if not ready_end.is_empty():
				carry = ready_end
		if carry.has("ground_end") or carry.has("gap"):
			lay = lay.duplicate()
			if carry.has("ground_end"):
				lay.ground_end = carry.ground_end
				lay.ground_tail = carry.ground_tail
				if carry.has("tail_dir"):
					lay.tail_dir = carry.tail_dir
					lay.tail_h = float(carry.get("tail_h", 0.0))
			if carry.has("gap"):
				lay.gap = carry.gap
		HoseDraw.draw(_ci, h, level, to_screen, IsoProjection.PX_PER_M, sim.building.cell_size_m, h.water_head, one, up, lay)
		if carry.has("ropes") and hose_crew != null and hose_crew.leader.level == level:
			HoseDraw.draw_ropes(_ci, carry.ropes, to_screen, IsoProjection.PX_PER_M, sim.building.cell_size_m, up)
		HoseDraw.draw_nozzle(_ci, h, level, to_screen, IsoProjection.PX_PER_M, sim.building.cell_size_m, up)


## 열린 후면 셔터 (2026-11-22 사용자 결정: 차 그림을 다시 굽지 않고 게임에서 덧그린다 — 펌프차는 후면 셔터 안에 접어 쌓은 호스와
## 동작 패널이 있다). fp = [뒤 왼쪽, 앞 왼쪽, 앞 오른쪽, 뒤 오른쪽], h = 차 높이(m). 후면이 화면 뒤쪽을 보면 그리지 않는다.
## 크기·색은 data/ui/hose_style.json shutter_*
func _draw_open_shutter(fp: PackedVector2Array, h: float) -> void:
	if ((fp[0] + fp[3]) * 0.5 - (fp[1] + fp[2]) * 0.5).dot(Vector2.ONE) <= 0.0:
		return
	var st := HoseDraw.style()
	var side := float(st.get("shutter_side_ratio", 0.08))
	var a := fp[0].lerp(fp[3], side)
	var b := fp[0].lerp(fp[3], 1.0 - side)
	var bottom := float(st.get("shutter_bottom_m", 0.85))
	var top := minf(float(st.get("shutter_top_m", 2.05)), h - 0.1)
	if top <= bottom:
		return
	var quad := func(from: Vector2, to: Vector2, z0: float, z1: float) -> PackedVector2Array:
		return PackedVector2Array([proj.to_screen(from, z0), proj.to_screen(to, z0), proj.to_screen(to, z1), proj.to_screen(from, z1)])
	# 열린 칸 (어두운 안쪽)
	_ci.draw_colored_polygon(quad.call(a, b, bottom, top), Color(str(st.get("shutter_dark_color", "#0e0e11"))))
	# 접어 쌓은 호스
	var rows := int(st.get("shutter_stack_rows", 7))
	var pitch := float(st.get("shutter_stack_pitch_m", 0.07))
	var stack_to := float(st.get("shutter_stack_ratio", 0.72))
	var hose_color := Color(str(st.get("flat_color", "#cfc5a8")))
	for i in rows:
		var z0 := bottom + 0.1 + i * pitch
		if z0 + pitch * 0.65 > top:
			break
		_ci.draw_colored_polygon(quad.call(a.lerp(b, 0.04), a.lerp(b, stack_to), z0, z0 + pitch * 0.65), hose_color)
	# 동작 패널
	_ci.draw_colored_polygon(quad.call(a.lerp(b, stack_to + 0.06), a.lerp(b, 0.96), bottom + 0.15, minf(top - 0.1, bottom + 0.75)),
		Color(str(st.get("shutter_panel_color", "#73787f"))))
	# 말려 올라간 셔터
	_ci.draw_colored_polygon(quad.call(a, b, top, minf(h, top + 0.14)), Color(str(st.get("shutter_roll_color", "#9ea3a8"))))


func _draw_vehicle(v: Vehicle, alpha: float) -> void:
	var center := v.prev_pos.lerp(v.pos, alpha)
	var fp := v.footprint(center)
	var h := minf(v.height_m, VEHICLE_CUT_M)
	var color := THERMAL_FURNITURE if thermal else v.color
	color.a = VEHICLE_ALPHA
	var art := SpriteArt.vehicle_set(v.type) if not thermal else null
	var anim := _vehicle_anim(v, art)
	var frame := SpriteArt.frame_at(anim, art.frames(anim), v.id * 0.5) if art != null else 0
	if art != null and art.draw(_ci, anim, SpriteArt.dir8(v.heading), frame, proj.to_screen(center, 0.0), Color(1, 1, 1, VEHICLE_ALPHA)):
		_vehicle_details_sprite(v, center)
	else:
		_prism(fp, 0.0, h, color)
		# 앞쪽 1/4 운전석 지붕
		var cab := PackedVector2Array([fp[0].lerp(fp[1], 0.75), fp[1], fp[2], fp[3].lerp(fp[2], 0.75)])
		_ci.draw_colored_polygon(_lift(cab, h), Color(color.darkened(0.35), VEHICLE_ALPHA))
		if not thermal:
			_vehicle_details(v, fp, h)
	if not thermal:
		# 분대가 호스를 꺼내는 동안 후면 셔터가 열려 있다 (docs/motions.md E1 — 차 후면이 카메라 쪽을 볼 때만 보인다)
		for hz in sim.water.hoses:
			if hz.vehicle_id == v.id and hz.fetch_until >= 0:
				_draw_open_shutter(fp, h)
				break
	if not thermal:
		# 운전원 작업 진행 막대 (기획안 6-1)
		var wp := sim.water.work_progress(v)
		if wp >= 0.0:
			var top := proj.to_screen(center, h + 1.2)
			_ci.draw_rect(Rect2(top + Vector2(-30, 0), Vector2(60, 6)), Color(0.1, 0.1, 0.1, 0.8))
			_ci.draw_rect(Rect2(top + Vector2(-30, 0), Vector2(60 * wp, 6)), Color("ffb74d"))
			_ci.draw_string(ThemeDB.fallback_font, top + Vector2(-50, -4), "%s %d초" % [v.work.label, ceili(float(v.work.remain))], HORIZONTAL_ALIGNMENT_CENTER, 100, 13, Color("ffe0b2"))
		# 분대가 후면에서 호스를 꺼내는 중 (docs/motions.md E1): 차 후면 위에 진행 막대 (여러 분대면 위로 쌓는다)
		var row := 0
		for hz in sim.water.hoses:
			if hz.vehicle_id != v.id or hz.fetch_until < 0 or hz.fetch_ticks <= 0:
				continue
			var left := maxi(0, hz.fetch_until - sim.clock.tick)
			var at := proj.to_screen(v.rear_point(0.0, 0.0, center), h + 0.4) + Vector2(0, -20.0 * row)
			_ci.draw_rect(Rect2(at + Vector2(-30, 0), Vector2(60, 6)), Color(0.1, 0.1, 0.1, 0.8))
			_ci.draw_rect(Rect2(at + Vector2(-30, 0), Vector2(60 * (1.0 - float(left) / hz.fetch_ticks), 6)), Color("ffb74d"))
			_ci.draw_string(ThemeDB.fallback_font, at + Vector2(-50, -4), "수관 준비 %d초" % ceili(left * SimClock.TICK_DT), HORIZONTAL_ALIGNMENT_CENTER, 100, 13, Color("ffe0b2"))
			row += 1
	# 고른 차량은 차 그림 전체 외곽선 (노랑, _draw_select_marks — 2026-12-10 사용자 결정: 지붕 사각형만 초록이던 것)
	if v.id in selection.selected_vehicles and (art == null or thermal):
		var hull := _vehicle_hull(v, center)
		hull.append(hull[0])
		_ci.draw_polyline(hull, Color(stack.params.select_color, 0.97), 2.5)
	var label := proj.to_screen(center, h + 0.6)
	var text := v.short_name + (" · 후진" if v.reversing else "")
	_ci.draw_string(PlanStyle.font(), label + Vector2(-50, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 100, 14, Color.WHITE)
	# 물탱크 칩: 차 이름 위 (2026-12-11 — 숫자 없는 작은 막대였다)
	if v.tank_capacity > 0.0:
		var z := get_global_transform_with_canvas().get_scale().x
		TankGauge.draw(_ci, label + Vector2(0, -18.0), v, z, TankGauge.trend(v, sim.clock.tick), Time.get_ticks_msec())


## 달리는 중이면 바퀴가 도는 동작 (그 그림이 구워져 있는 차량만, 2026-11-12 사용자 결정)
func _vehicle_anim(v: Vehicle, art: SpriteArt.SpriteSet) -> String:
	return "drive" if art != null and v.is_moving() and art.frames("drive") > 0 else "idle"


## 차 바닥~지붕 상자를 화면에 비춘 볼록 윤곽 (이 층 그림 좌표)
func _vehicle_hull(v: Vehicle, center: Vector2) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for q in v.footprint(center):
		pts.append(proj.to_screen(q, 0.0))
		pts.append(proj.to_screen(q, minf(v.height_m, VEHICLE_CUT_M)))
	var hull := Geometry2D.convex_hull(pts)
	if hull.size() > 1 and hull[0] == hull[hull.size() - 1]:
		hull.remove_at(hull.size() - 1)
	return hull


## 차량 세부: 보이는 옆면의 바퀴·반사띠, 앞면 유리창, 지붕 경광등
func _vehicle_details(v: Vehicle, fp: PackedVector2Array, h: float) -> void:
	# fp = [뒤 왼쪽, 앞 왼쪽, 앞 오른쪽, 뒤 오른쪽]. 화면 앞쪽(x + y가 큰 쪽) 옆면만 보인다
	var left := [fp[0], fp[1]]
	var right := [fp[3], fp[2]]
	var side: Array = right if (right[0] + right[1]).dot(Vector2.ONE) > (left[0] + left[1]).dot(Vector2.ONE) else left
	var stripe_color := Color.WHITE if v.color.get_luminance() < 0.6 else Color("ef4444")
	var band := PackedVector2Array([proj.to_screen(side[0], h * 0.38), proj.to_screen(side[1], h * 0.38),
		proj.to_screen(side[1], h * 0.46), proj.to_screen(side[0], h * 0.46)])
	_ci.draw_colored_polygon(band, Color(stripe_color, 0.9))
	for f in [0.18, 0.78]:
		var wp := proj.to_screen(side[0].lerp(side[1], f), 0.45)
		_ci.draw_circle(wp, 0.45 * IsoProjection.PX_PER_M, Color(0.08, 0.08, 0.1))
		_ci.draw_circle(wp, 0.2 * IsoProjection.PX_PER_M, Color(0.5, 0.5, 0.55))
	# 앞면(fp[1] → fp[2])이 보이면 유리창
	if ((fp[1] + fp[2]) * 0.5 - (fp[0] + fp[3]) * 0.5).dot(Vector2.ONE) > 0.0:
		var glass := PackedVector2Array([proj.to_screen(fp[1], h * 0.62), proj.to_screen(fp[2], h * 0.62),
			proj.to_screen(fp[2], h * 0.92), proj.to_screen(fp[1], h * 0.92)])
		_ci.draw_colored_polygon(glass, Color(0.15, 0.25, 0.35, 0.95))
	# 지붕 경광등 (운전석 위, 빨강·파랑 깜빡임)
	var t := Time.get_ticks_msec() / 1000.0
	var on := int(t * 3.0) % 2 == 0
	var bar_a := fp[1].lerp(fp[0], 0.12).lerp(fp[2].lerp(fp[3], 0.12), 0.3)
	var bar_b := fp[1].lerp(fp[0], 0.12).lerp(fp[2].lerp(fp[3], 0.12), 0.7)
	_ci.draw_circle(proj.to_screen(bar_a, h + 0.1), 5.0, Color("ef4444") if on else Color("7f1d1d"))
	_ci.draw_circle(proj.to_screen(bar_b, h + 0.1), 5.0, Color("3b82f6") if not on else Color("1e3a8a"))


## 구운 차량 그림 위에 경광등 깜빡임만 (P15). 차체·바퀴·유리는 그림에 있다
func _vehicle_details_sprite(v: Vehicle, center: Vector2) -> void:
	if not (v.is_pump() or v.is_aerial() or v.type in ["구급차", "구조공작차", "물탱크차", "지휘차"]):
		return
	var t := Time.get_ticks_msec() / 1000.0
	var on := int(t * 3.0) % 2 == 0
	# 불빛 위치는 차종별 그림의 경광등 막대에 맞춘다 (data/art.json vehicle_lightbar, 2026-11-12)
	var bars: Dictionary = SpriteArt.config().get("vehicle_lightbar", {})
	var bar: Dictionary = bars.get(v.type, bars.get("default", {}))
	var front := center + v.heading * v.length_cells * float(bar.get("forward", 0.3))
	var side := Vector2(-v.heading.y, v.heading.x) * v.width_cells * float(bar.get("side", 0.2))
	var h := float(bar.get("h_m", v.height_m)) + 0.05
	_ci.draw_circle(proj.to_screen(front + side, h), 4.0, Color("ef4444") if on else Color("7f1d1d"))
	_ci.draw_circle(proj.to_screen(front - side, h), 4.0, Color("3b82f6") if not on else Color("1e3a8a"))


func _draw_sprays(alpha: float) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for h in sim.water.hoses:
		# 실제로 물이 나간 틱만 그린다 (HoseLine.spraying, 2026-11-24 — 전에는 방수 위치로 걸어가는 동안에도 예전 자리로 물줄기가 남았다)
		if not h.flowing or h.flow_fraction <= 0.0 or not h.spraying or h.burst_off:
			continue
		var leader := sim.units.get_crew(h.crew_id).leader
		if leader.level != level:
			continue
		# 외부 보기: 건물 안에서 쏘는 물은 외관에 가려진다
		if _outside() and not sim.building.cell(level, floori(leader.pos.x), floori(leader.pos.y)) in BuildingData.OUTDOOR:
			continue
		# 관창수를 실제로 그린 자리·자세·방향·장 (2026-11-26 사용자: 물줄기가 아무 데서나 나온다 — 전에는 계산상 위치와
		# 연기 기준으로 짐작한 자세를 써서, 배치 자리에 선 사람·건물 안 무릎 방수와 어긋났다)
		var crew := sim.units.get_crew(h.crew_id)
		var lp := _shown_pos(leader, alpha)
		var from := proj.to_screen(lp, NOZZLE_M)
		var crew_art := SpriteArt.crew_set(sim.units.squads[crew.squad_id].type)
		var k_nozzle := _spray_k(h.crew_id, leader.pos, h.aim)
		if crew_art != null and not h.approaching:
			var feet := proj.to_screen(lp, 0.0)
			var pose := _unit_pose(leader, crew, crew_art)
			k_nozzle = int(pose[1])
			from = feet + crew_art.nozzle_offset(str(pose[0]), k_nozzle, int(pose[2]), from - feet)
		# 펄싱은 상층부 연기층(천장 쪽), 페인팅은 벽면 높이를 겨눈다 (3D 주수, 2026-11-30)
		var hit_m := IMPACT_M
		if h.pattern == HoseLine.Pattern.PULSE:
			hit_m = CEILING_M - 0.3
		elif h.pattern == HoseLine.Pattern.PAINT:
			hit_m = CEILING_M * 0.7
		# 물줄기 (2026-12-22 사용자 결정 — 전에는 그림 한 장을 늘려 관창 방향과 겨눈 곳 차이만큼 억지로 휘고, 위아래를 번갈아 뒤집어 떨렸다):
		# 길은 물리로 — 관창 높이에서 맞는 곳까지 포물선(WaterStream.path), 시작은 그림 속 관창 입. 경계 관창은 그 층 창 높이 벽면으로 올려 쏜다
		var straight := h.pattern == HoseLine.Pattern.STRAIGHT or h.pattern == HoseLine.Pattern.PENCIL
		var spread := 0.0 if straight else sim.water.radius_cells(h.pattern) * IsoProjection.HALF_W
		var kind := WaterStream.kind_of(h.pattern)
		var end_cell := _smooth_impact(h)
		var end_h := hit_m
		var extra_m := 0.0
		var on_wall := false
		var to_override := Vector2.INF
		if h.exterior:
			end_cell = Vector2(h.target.x + 0.5, h.target.y + 0.5)
			end_h = exterior_hit_height(h.target.z)
			extra_m = lp.distance_to(end_cell) * sim.building.cell_size_m * WaterStream.num("exterior_arc_ratio", 0.12)
			to_override = _exterior_hit(h)
			on_wall = true
		if not thermal and FxArt.load_all():
			var pts := WaterStream.path(proj, lp, NOZZLE_M, end_cell, end_h, kind, sim.building.cell_size_m, from, extra_m, 16, to_override)
			WaterStream.draw(_ci, pts, kind, IsoProjection.PX_PER_M, spread, h.crew_id, Color(0.88, 0.95, 1.0, 0.95), on_wall,
				FxArt.water_splash if straight else FxArt.water_fog_splash, FxArt.water_fog, _spray_murk(lp, end_cell, h.flow_fraction))
			continue
		var to := proj.to_screen(end_cell, end_h) if not h.exterior else to_override
		if straight:
			# 포물선을 그리며 날아가는 물방울
			var arc := PackedVector2Array()
			for k in 13:
				var f := k / 12.0
				arc.append(from.lerp(to, f) + Vector2(0, -sin(f * PI) * 16.0))
			_ci.draw_polyline(arc, Color(PlanStyle.WATER_COLOR, 0.45), 2.0)
			for k in 8:
				var f := fmod(k / 8.0 + t * 1.6, 1.0)
				_ci.draw_circle(from.lerp(to, f) + Vector2(0, -sin(f * PI) * 16.0), 2.4, PlanStyle.WATER_COLOR)
			_ci.draw_colored_polygon(_ellipse(to, 9, 4.5), Color(PlanStyle.WATER_COLOR, 0.5))
		else:
			var r := sim.water.radius_cells(h.pattern) * IsoProjection.HALF_W
			var side := (to - from).orthogonal().normalized() * r * 0.8
			# 관창이 목표 칸 바로 앞이면 물줄기 삼각형이 넓이 0이 된다 (그리기 경고 'triangulation failed') — 원만 그린다
			if from.distance_to(to) > 1.0:
				_ci.draw_colored_polygon(PackedVector2Array([from, to + side, to - side]), PlanStyle.FOG_COLOR)
			_fill(_ellipse(to, r, r * 0.5), Color(PlanStyle.FOG_COLOR, 0.25))


## 연기 속 물줄기 (2026-12-22 사용자: 농연 속 물줄기가 너무 밝아 빛줄기처럼 보인다): 관창이 선 방·맞는 방의 화면 연기 진하기(_smoke_op),
## 그 방 가시거리, 맞는 곳이 불·뜨거운 연기층인가 (수증기·불빛). WaterStream.draw 의 murk
func _spray_murk(a: Vector2, b: Vector2, flow := 1.0) -> Dictionary:
	var ca := sim.fire.compartment_at(level, floori(a.x), floori(a.y))
	var cb := sim.fire.compartment_at(level, floori(b.x), floori(b.y))
	var op := 0.0
	if ca != null:
		op = float(_smoke_op.get(ca.index, 0.0))
	if cb != null:
		op = maxf(op, float(_smoke_op.get(cb.index, 0.0)))
	var room := ca if ca != null else cb
	var out := {"op": op, "cell_m": sim.building.cell_size_m, "flow": flow}
	if room != null:
		out.color = _smoke_look(room).get("color", FireView.SMOKE_COLOR)
		out.vis_m = sim.fire.visibility_m(room)
	if cb != null:
		out.burning = cb.burning_area_m2 > 0.0 or cb.flashed
		out.hot = out.burning or cb.t_upper >= WaterStream.num("steam_hot_c", 100.0)
	return out


## 물이 맞는 곳을 화면 시간으로 따라간다 (spray_impact_follow_s) — 물줄기가 벽에 걸렸다 풀렸다 할 때 길이가 한 번에 바뀌지 않게.
## 화면에만 쓴다 (물이 닿는 계산은 그대로). 0.5초 넘게 그리지 않았으면 바로 그 자리
var _impact_disp: Dictionary = {}


func _smooth_impact(h: HoseLine) -> Vector2:
	var now := Time.get_ticks_msec()
	var g: Variant = _impact_disp.get(h.crew_id)
	if not g is Array or now - int(g[1]) > 500:
		_impact_disp[h.crew_id] = [h.impact, now]
		return h.impact
	var tau := maxf(0.01, float(HoseDraw.style().get("spray_impact_follow_s", 0.25)))
	var cur: Vector2 = (g[0] as Vector2).lerp(h.impact, 1.0 - exp(-(now - int(g[1])) / 1000.0 / tau))
	_impact_disp[h.crew_id] = [cur, now]
	return cur


## 경계 관창의 물이 맞는 곳 (화면 좌표): 겨눈 창·외벽의 벽면, 그 층 창 높이.
## 외부 보기에서는 외관의 그 층 높이(층이 많으면 줄여 그린 높이 — _shell), 내부 보기에서는 층 높이 그대로
func _exterior_hit(h: HoseLine) -> Vector2:
	var at := Vector2(h.target.x + 0.5, h.target.y + 0.5)
	var up_m := exterior_hit_height(h.target.z)
	if _outside():
		for w: Dictionary in _ext_windows.get(h.target.z, []):
			if Vector2i(h.target.x, h.target.y) in (w.o as Opening).cells:
				return _face_point(str(w.face), (float(w.a) + float(w.b)) * 0.5, up_m)
	return proj.to_screen(at, up_m)


## 그 층의 창 가운데 높이 (m, 맨 아래 층 바닥에서) — 외관에 그리는 층 높이를 따른다
func exterior_hit_height(target_level: int) -> float:
	var win := float(HoseDraw.style().get("exterior_window_m", 1.5))
	if target_level == _first_level:
		return win
	for s: Dictionary in _shell:
		if int(s.level) == target_level:
			return float(s.h0) + (float(s.h1) - float(s.h0)) * 0.55
	return (sim.building.floor_number(target_level) - sim.building.floor_number(_first_level)) * FLOOR_M + win


## 바닥 다각형(셀 좌표)을 h0~h1 높이의 기둥으로 그린다. 보는 쪽 옆면과 윗면만 그린다.
func _prism(base: PackedVector2Array, h0: float, h1: float, color: Color) -> void:
	var center := Vector2.ZERO
	for p in base:
		center += p
	center /= base.size()
	for k in base.size():
		var a := base[k]
		var b := base[(k + 1) % base.size()]
		var n := proj.view_vec((a + b) * 0.5 - center)
		if n.x + n.y <= 0.01:
			continue
		var face := PackedVector2Array([proj.to_screen(a, h0), proj.to_screen(b, h0), proj.to_screen(b, h1), proj.to_screen(a, h1)])
		_fill(face, Color(color.darkened(SOUTH_SHADE if n.y >= n.x else EAST_SHADE), color.a))
	_fill(_lift(base, h1), color)


func _lift(base: PackedVector2Array, h: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in base:
		out.append(proj.to_screen(p, h))
	return out


# --- 연기층 ---

func _draw_smoke() -> void:
	var rooms: Array[Compartment] = []
	for c in sim.fire.comps:
		if c.level == level:
			rooms.append(c)
	rooms.sort_custom(func(a: Compartment, b: Compartment) -> bool:
		return a.rect.end.x + a.rect.end.y < b.rect.end.x + b.rect.end.y)
	# 연기층 하단 높이에 반투명 평면 하나를 그린다. 연기층이 내려올수록 평면이 바닥에 가까워지고,
	# 대원 머리 높이를 지나면 대원 상체가 연기에 묻혀 보인다.
	# 지금 보이는 방은 실제 상태, 본 적 있는 방은 마지막으로 확인한 상태(흐리게), 모르는 방은 그리지 않는다
	var p := sim.perception
	# 불이 보이는(또는 본 적 있는) 방 — 전실 화재 그림(_draw_room_fire)이 쓴다. 외부 화면은 _draw 가 이미 갱신했다
	if not _outside():
		_update_fire_rooms()
	# 불에서 솟는 연기 기둥 (연기층보다 먼저 — 위쪽은 연기층에 묻힌다)
	_prof_mark("연기:준비")
	var fires := _draw_fire_plumes()
	_prof_mark("연기:불 연기 기둥")
	var ppv_zones := sim.vent.clear_zones(level)
	for c in rooms:
		# 천장을 다 덮기 전에는 출발점에서 선두까지 둥글게, 천장류 두께로만 (기획안 5-3-1)
		var layer_d := c.shown_layer_depth()
		var reach := c.smoke_reach_m if not c.smoke_covered() else INF
		var vis := sim.fire.visibility_m(c)
		var fade := 1.0
		# 똑똑히 본 적 없는 방 (2026-12-07 사용자: 문을 열고 내부를 보지 않았다면 화염이 보이면 안 된다 — 연기만으로 가려지게):
		# 실제 상태와 상관없이 같은 짙은 회색 연기 덮개 (불이 났는지 연기 모양으로 미리 알지 못하게). 유리창 너머 불빛은 위에서 따로
		var cover := p.enabled and not p.room_known(c) and not p.room_visible(c)
		if cover:
			var cv: Dictionary = FireDraw.style().get("unknown_room_cover", {}).get("value", {})
			layer_d = float(cv.get("depth_m", 1.8))
			vis = float(cv.get("visibility_m", 1.5))
			reach = INF
			fade = float(cv.get("alpha", 0.9))
		elif not p.room_visible(c):
			if p.room_seen[c.index] == 0:
				continue
			layer_d = p.room_seen_depth[c.index]
			vis = p.room_seen_visibility[c.index]
			reach = p.room_seen_reach[c.index]
			if reach < 1.0e5 and c.smoke_started():
				layer_d = minf(layer_d, c.jet_depth_m)
			else:
				reach = INF
			fade = 0.5
		var spread := Vector3(0, 0, -1)
		if reach < INF:
			spread = Vector3(c.smoke_origin.x, c.smoke_origin.y, reach / c.cell_m)
		layer_d = clampf(layer_d, 0.0, CEILING_M)
		if layer_d < 0.05:
			continue
		var density := 1.0 - clampf(vis / 10.0, 0.0, 1.0)
		var a := (SMOKE_MIN_ALPHA + SMOKE_DENSITY_ALPHA * density) * fade
		var r := c.rect
		var h := CEILING_M - layer_d
		# 연기 진하기 하나 (2026-11-12 사용자 결정): 위에서 보면 연기층 두께를 꿰뚫어 본다 → 두꺼울수록 진하다.
		# 커튼 천장 쪽·윗면 판이 같은 값을 쓴다
		var sp0 := stack.params
		var op := minf(sp0.smoke_max_opacity, 1.0 - exp(-sp0.smoke_opacity_k * (0.25 + 0.75 * density) * layer_d)) * fade
		# 전실 화재의 방 (2026-11-25): 연기 상자를 옅게 한다 — 방을 채운 불기둥이 연기 판·커튼에 덮여 탁해지지 않게.
		# 상부층이 식으면(쇠퇴) 제 진하기로 돌아온다
		if c.flashed and _fire_rooms_clear.has(c.index):
			var cut := 1.0 - FireDraw.num("full_smoke_cut", 0.75) * FireDraw.rollover_strength(c.t_upper, c.flashover_temp)
			a *= cut
			op *= cut
		_smoke_op[c.index] = op
		# 화면에서 이 연기 상자(윗면 + 앞면)에 덮인 사람은 테두리로 — 어느 방 연기든 (2026-11-12 사용자 결정)
		if op >= stack.params.smoke_outline_opacity:
			_smoke_hulls.append(Geometry2D.convex_hull(PackedVector2Array([
				proj.to_screen(Vector2(r.position), CEILING_M), proj.to_screen(Vector2(r.end.x, r.position.y), CEILING_M),
				proj.to_screen(Vector2(r.end), CEILING_M), proj.to_screen(Vector2(r.position.x, r.end.y), CEILING_M),
				proj.to_screen(Vector2(r.end.x, r.position.y), h), proj.to_screen(Vector2(r.end), h),
				proj.to_screen(Vector2(r.position.x, r.end.y), h)])))
		# 송풍기 바람이 지나간 곳은 연기를 걷어 그린다 (보이는 방만 — 2026-12-08)
		_clear_now = []
		if not cover and (not p.enabled or p.room_visible(c)):
			for z: Dictionary in ppv_zones:
				if c.index in z.rooms:
					_clear_now.append(z)
		_prof_mark("연기:방 준비")
		var drew := _draw_smoke_cloud(c, h, layer_d, a, density, fires, spread, op, cover)
		_clear_now = []
		_prof_mark("연기:방 연기층")
		if drew:
			_draw_fires_through_smoke(c)
			_prof_mark("연기:연기 속 불")
			if c.rollover and p.rollover_visible(c):
				_draw_rollover(c, h, fires, spread)
			elif c.flashed and _fire_rooms_clear.has(c.index):
				_draw_room_fire(c, fires, spread, fade)
			continue
		# 덩어리 그림이 없을 때만 예전 판
		var plane := PackedVector2Array([
			proj.to_screen(Vector2(r.position), h), proj.to_screen(Vector2(r.end.x, r.position.y), h),
			proj.to_screen(Vector2(r.end), h), proj.to_screen(Vector2(r.position.x, r.end.y), h),
		])
		# 단면(남·동 앞면): 천장부터 연기층 아래 경계(중성대)까지 채워 연기층 두께가 보이게 한다 (R17)
		var front := Color(FireView.SMOKE_COLOR, minf(0.6, a + 0.1))
		_face_room("S", r, h, CEILING_M, front.darkened(SOUTH_SHADE))
		_face_room("E", r, h, CEILING_M, front.darkened(EAST_SHADE))
		_fill(plane, Color(FireView.SMOKE_COLOR, a * 0.65))
		_draw_smoke_texture(plane, r, a, c.index)
		plane.append(plane[0])
		_ci.draw_polyline(plane, Color(FireView.SMOKE_COLOR.darkened(0.3), minf(1.0, a + 0.15)), 1.5)
		_draw_fires_through_smoke(c)
		if c.rollover and p.rollover_visible(c):
			_draw_rollover(c, h, fires, spread)
		elif c.flashed and _fire_rooms_clear.has(c.index):
			_draw_room_fire(c, fires, spread, fade)
	_prof_mark("연기:방 나머지")
	if not _draw_smoke_spills():
		_draw_smoke_plumes()
	_prof_mark("연기:새는 연기")
	if _smoke_outline:
		_smoke_outline.queue_redraw()


## 연기층 = 천장에서부터 겹겹이 쌓이는 연기 덩어리 (Kenney Smoke Particles, 2026-11-12 사용자 결정).
## 잘린 앞면(남·동 가장자리): 천장부터 smoke_row_m 간격으로 줄을 겹쳐 쌓는다. 연기층이 두꺼워지면 아래에 새 줄이
##   옅게 생겨 진해지고, 맨 아래 줄은 연기층 하단을 따라 내려온다 — 쌓이며 내려오는 모습.
## 방 안쪽: 맨 아래 줄 하나만 옅게 (바닥·대원이 비친다).
## 덩어리는 제자리에서 천천히 아래로 흘러내리며 옅어지고 위에서 다시 생긴다 (smoke_sink_s 주기).
## 짙으면(가시거리 짧음) 검은 연기, 옅으면 회색 연기
func _draw_smoke_cloud(c: Compartment, h: float, thick: float, a: float, density: float, fires: Array[Vector2] = [], reach := Vector3(0, 0, -1), op := -1.0, cover := false) -> bool:
	if FxArt.puffs == null and not FxArt.load_all():
		return false
	if FxArt.puffs == null:
		return false
	var sp := stack.params
	var r := c.rect
	var t := Time.get_ticks_msec() / 1000.0
	var dark := density >= sp.smoke_dark_density
	var kind := FxArt.PUFF_BLACK if dark else FxArt.PUFF_WHITE
	var tint := Color(1, 1, 1) if dark else Color(0.62, 0.63, 0.66)
	var step := maxf(1.0, sp.smoke_puff_spacing_m / sim.building.cell_size_m)
	var w0 := step * IsoProjection.HALF_W * 3.4
	var row_m := maxf(0.1, sp.smoke_row_m)
	var h0 := minf(w0 * 0.6, row_m * IsoProjection.PX_PER_M * 2.6)
	var rows := clampi(ceili(thick / row_m - 0.001), 1, sp.smoke_max_rows)
	var nx := maxi(1, ceili(r.size.x / step))
	var ny := maxi(1, ceili(r.size.y / step))
	# 뭉게구름 방식 (2026-11-26): 흐린 판 + 매달린 덩어리 — 상자처럼 보이지 않게
	if sp.smoke_style == "billow" and FxArt.billow != null:
		_draw_smoke_billows(c, h, thick, density, fires, reach, op, cover)
		return true
	# 커튼 방식: 앞면은 Blender로 구운 커튼이 맡고, 덩어리는 방 안쪽 아랫면 한 줄만
	var curtain := sp.smoke_style == "curtain" and FxArt.curtain != null
	# 윗면 그림이 있으면 방 안쪽 덩어리 대신 연기 판 하나
	var sheet := curtain and FxArt.sheet != null
	var col := Color(0.36, 0.36, 0.38) if dark else Color(0.8, 0.81, 0.84)
	# 연기층 색도 연기 읽기 색으로 (흰 → 회 → 검, 수증기) — 2026-11-24. 덩어리 그림(검은·흰 묶음)은 짙기로 고른 그대로
	col = _smoke_look(c).get("color", col)
	if op < 0.0:
		op = minf(sp.smoke_max_opacity, a * 1.3)
	if sheet:
		# 연기 상자 (2026-11-12 사용자 결정): 윗면은 천장 높이에 — 윗면·앞면 두 개만 그려 화면에서 겹치지 않는다
		_draw_smoke_sheet(r, CEILING_M, Color(col, op), c.index, _spread_dir(r, fires), reach)
	# 그릴 덩어리: [깊이 순서, 칸, 줄]. 뒤(북서)에서 앞(남동)으로, 같은 자리는 위 줄부터
	var draws: Array = []
	for j in (0 if sheet else ny):
		for i in nx:
			var front := (i == nx - 1 or j == ny - 1) and not curtain
			for k in (rows if front else 1):
				var row := k if front else rows - 1
				# 연기 선두 밖은 아직 연기가 없다
				var cc := Vector2(r.position) + (Vector2(i, j) + Vector2(0.5, 0.5)) * step
				if not _in_front(reach, cc):
					continue
				draws.append([i + j, Vector2i(i, j), row])
	if draws.size() > sp.smoke_max_puffs:
		# 많으면 앞쪽을 남긴다
		draws.sort_custom(func(m: Array, n: Array) -> bool: return m[0] > n[0])
		draws.resize(sp.smoke_max_puffs)
	draws.sort_custom(func(m: Array, n: Array) -> bool: return m[0] < n[0] or (m[0] == n[0] and m[2] < n[2]))
	var lo := Vector2(r.position) + Vector2(0.4, 0.4)
	var hi := Vector2(r.end) - Vector2(0.4, 0.4)
	for d: Array in draws:
		var g: Vector2i = d[1]
		var k: int = d[2]
		var front := (g.x == nx - 1 or g.y == ny - 1) and not curtain
		var seed := c.index * 97 + g.x * 13 + g.y * 31 + k * 7
		var jit := Vector2(_rand01(seed) - 0.5, _rand01(seed + 3) - 0.5) * step * 0.5
		var drift := Vector2(sin(t * 0.3 + seed), cos(t * 0.23 + seed * 1.3)) * step * 0.12
		var at := (Vector2(r.position) + (Vector2(g) + Vector2(0.5, 0.5)) * step + jit + drift).clamp(lo, hi)
		# k번째 줄 아랫면: 천장에서 (k+1)줄 아래, 연기층 하단보다 내려가지 않는다
		var slot := maxf(h, CEILING_M - (k + 1) * row_m)
		# 새로 생기는 줄은 옅게 시작해 두꺼워질수록 진해진다
		var grow := clampf((thick - k * row_m) / row_m, 0.25, 1.0)
		# 흘러내림: 줄 안에서 위 → 아래로 내려오며 옅어지고 위에서 다시
		var phase := fposmod(t / sp.smoke_sink_s + _rand01(seed + 11), 1.0)
		var bottom_m := maxf(h - 0.05, slot + row_m * (0.35 - 0.6 * phase))
		var pulse := sin(phase * PI)
		var base_a := minf(sp.smoke_front_alpha, a + 0.15) if front else a * (sp.smoke_top_alpha * 1.5 if curtain else sp.smoke_top_alpha)
		var alpha := base_a * grow * (0.55 + 0.45 * pulse) * _clear_mul(at)
		var w := w0 * (0.9 + 0.2 * _rand01(seed + 5))
		var hh := h0 * (0.9 + 0.25 * pulse)
		var bottom := proj.to_screen(at, bottom_m)
		FxArt.draw_puff_rect(_ci, Rect2(bottom - Vector2(w * 0.5, hh * 0.9), Vector2(w, hh)), kind, seed, Color(tint, alpha))
	if curtain:
		_draw_curtain_faces(r, h, Color(col, op), c.index, reach)
	if reach.z >= 0.0:
		_draw_smoke_front_edge(r, h, reach, Color(col, op), c.index)
	return true


## 뭉게구름 연기층 (2026-11-26 사용자: 천장 연기가 상자처럼 네모반듯해 연기인지 구분이 안 간다 — RimWorld·Frostpunk 의 덩어리 연기):
##   ① 천장 판은 가장자리를 smoke_sheet_feather_m 에 걸쳐 흐리게 (직사각형 모서리 없음)
##   ② 잘린 앞 가장자리(남·동)에는 세로 커튼 대신 smoke_billow_edge_m 마다 천장에서 연기층 아래까지 늘어진 덩어리 —
##      아래 끝이 덩어리마다 다르고 천천히 일렁인다
##   ③ 방 안쪽 연기층 아랫면에 smoke_billow_under_m 마다 매달린 덩어리 — 아랫면이 울퉁불퉁
## 덩어리는 연기 기둥과 같은 그림(art/fx/smoke_billow.png)에 연기 읽기 색을 곱한다. 선두 원 밖(아직 연기가 없는 곳)은 그리지 않는다
## cover: 안 본 방 덮개 — 거의 불투명해 안쪽 덩어리가 보이지 않으니 천장 판과 앞 가장자리만 (2026-12-08 성능: 15층 한 층에 방이 스물 넘어 연기만 매 프레임 20ms)
func _draw_smoke_billows(c: Compartment, h: float, thick: float, density: float, fires: Array[Vector2], reach: Vector3, op: float, cover := false) -> void:
	var sp := stack.params
	var r := c.rect
	var cell := sim.building.cell_size_m
	var t := Time.get_ticks_msec() / 1000.0
	var col: Color = _smoke_look(c).get("color", Color(0.36, 0.36, 0.38) if density >= sp.smoke_dark_density else Color(0.8, 0.81, 0.84))
	if op < 0.0:
		op = sp.smoke_max_opacity
	if FxArt.sheet != null:
		# 덮개 방은 가장자리 흐림 없이 (흐림은 판을 작은 조각으로 나눠 그려 무겁다)
		_draw_smoke_sheet(r, CEILING_M, Color(col, op), c.index, _spread_dir(r, fires), reach, 0.0 if cover else sp.smoke_sheet_feather_m / cell)
	var spread := _spread_dir(r, fires)
	var drift := spread * fposmod(t * sp.smoke_sheet_flow_mps / cell, 1.0)
	# 덩어리 종류: 0 = 연기층 아랫면, 1 = 잘린 앞 가장자리, 2 = 천장 가운데 (2026-11-30 사용자: 벽면에만 뭉게뭉게 — 천장 가운데에도)
	var under_items: Array = []
	var edge_items: Array = []
	var top_items: Array = []
	var under := maxf(1.0, sp.smoke_billow_under_m / cell)
	var y := float(r.position.y) + under * 0.5
	if cover:
		y = INF
	while y < r.end.y - 0.2:
		var x := float(r.position.x) + under * 0.5
		while x < r.end.x - 0.2:
			under_items.append([Vector2(x, y), 0])
			x += under
		y += under
	var edge := maxf(1.0, sp.smoke_billow_edge_m / cell)
	var e := float(r.position.x) + edge * 0.5
	while e < r.end.x:
		edge_items.append([Vector2(e, r.end.y - 0.35), 1])
		e += edge
	e = float(r.position.y) + edge * 0.5
	while e < r.end.y:
		edge_items.append([Vector2(r.end.x - 0.35, e), 1])
		e += edge
	var top := maxf(1.0, sp.smoke_billow_top_m / cell)
	y = float(r.position.y) + top * 0.5 if not cover else INF
	while y < r.end.y - 0.3:
		var x := float(r.position.x) + top * 0.5
		while x < r.end.x - 0.3:
			top_items.append([Vector2(x, y), 2])
			x += top
		y += top
	# 덩어리 수 상한 (사무실 PC): 앞 가장자리 → 아랫면 → 천장 가운데 순으로 남긴다
	var items: Array = edge_items
	var room := sp.smoke_max_puffs - items.size()
	items = items + under_items.slice(0, maxi(0, room))
	room = sp.smoke_max_puffs - items.size()
	items = items + top_items.slice(0, maxi(0, room))
	# 깊이 순서: 뒤(북서) → 앞(남동)
	items.sort_custom(func(a: Array, b: Array) -> bool: return (a[0] as Vector2).x + (a[0] as Vector2).y < (b[0] as Vector2).x + (b[0] as Vector2).y)
	var lo_r := Vector2(r.position) + Vector2(0.2, 0.2)
	var hi_r := Vector2(r.end) - Vector2(0.2, 0.2)
	for it: Array in items:
		var p: Vector2 = it[0]
		var kind: int = it[1]
		var front := kind == 1
		if not _in_front(reach, p):
			continue
		var seed := c.index * 131 + int(p.x * 7.0) * 17 + int(p.y * 7.0) * 29 + kind * 5
		if kind == 2:
			# 천장 가운데: 불난 곳에서 멀어지는 쪽으로 한 칸 간격만큼 흘러가며 끝에서 옅어져 다시 (끊김 없이), 천천히 부풀었다 줄었다
			var ph := fposmod(t * sp.smoke_sheet_flow_mps / (top * cell) + _rand01(seed + 9), 1.0)
			var jt := Vector2(_rand01(seed) - 0.5, _rand01(seed + 3) - 0.5) * top * 0.4
			var at2 := (p + jt + spread * top * (ph - 0.5)).clamp(lo_r, hi_r)
			var swell := 1.0 + sp.smoke_billow_top_swell * sin(t * 0.5 + seed * 0.61)
			var size2 := sp.smoke_billow_top_m * 2.2 * swell * IsoProjection.PX_PER_M
			var a2 := op * sp.smoke_billow_top_alpha * sin(ph * PI) * clampf(thick / 0.6, 0.3, 1.0) * _clear_mul(at2)
			FxArt.draw_billow(_ci, proj.to_screen(at2, CEILING_M), size2, seed, Color(col, a2))
			continue
		var jit := Vector2(_rand01(seed) - 0.5, _rand01(seed + 3) - 0.5) * (0.25 if front else under * 0.35)
		var at := (p + jit + (drift if not front else Vector2.ZERO)).clamp(lo_r, hi_r)
		var sway := sin(t * 0.6 + seed * 0.37)
		var size: float
		var mid: float
		var alpha: float
		if front:
			# 천장에서 연기층 아래까지 — 아래 끝은 덩어리마다 조금씩 다르다
			var low := maxf(0.0, h - (0.12 + 0.18 * _rand01(seed + 5)) + 0.05 * sway)
			mid = (CEILING_M + low) * 0.5
			size = maxf((CEILING_M - low) * 2.2, sp.smoke_billow_edge_m * 2.6) * IsoProjection.PX_PER_M
			alpha = op * (0.6 + 0.12 * sway)
		else:
			mid = h + 0.12 + 0.06 * sway
			size = sp.smoke_billow_under_m * (2.0 + 0.5 * _rand01(seed + 7)) * IsoProjection.PX_PER_M
			alpha = op * 0.22 * clampf(thick / 0.6, 0.3, 1.0)
		FxArt.draw_billow(_ci, proj.to_screen(at, mid), size, seed, Color(col, alpha * _clear_mul(at)))


## 송풍기 바람이 지나간 만큼 연기를 옅게 그리는 배율 (1 = 그대로). 선두 안쪽 CLEAR_EDGE_CELLS 에 걸쳐 CLEAR_MIN_ALPHA 까지
func _clear_mul(p: Vector2) -> float:
	var m := 1.0
	for z: Dictionary in _clear_now:
		var inside := clampf((float(z.radius) - (z.center as Vector2).distance_to(p)) / CLEAR_EDGE_CELLS, 0.0, 1.0)
		m = minf(m, lerpf(1.0, FireDraw.num("ppv_clear_alpha", 0.3), inside))
	return m


## 연기 선두 원(출발점 x·y, 반지름 z — 셀) 안인가. z < 0 = 다 덮임
func _in_front(front: Vector3, p: Vector2) -> bool:
	return front.z < 0.0 or Vector2(front.x, front.y).distance_to(p) <= front.z


## 퍼지는 연기 선두 가장자리: 둥근 선두를 따라 연기 덩어리가 말려 나간다 (방 안쪽만)
func _draw_smoke_front_edge(r: Rect2i, h: float, front: Vector3, col: Color, seed: int) -> void:
	var o := Vector2(front.x, front.y)
	var rad := front.z
	if rad <= 0.05:
		return
	var t := Time.get_ticks_msec() / 1000.0
	var n := clampi(ceili(TAU * rad / 2.0), 6, 28)
	var size := IsoProjection.HALF_W * 2.6
	var inner := Rect2(r).grow(-0.2)
	for k in n:
		var ang := TAU * (k + 0.5 * _rand01(seed + k)) / n + t * 0.05
		var p := o + Vector2(cos(ang), sin(ang)) * rad
		if not inner.has_point(p):
			continue
		var roll := sin(t * 1.3 + k * 1.7)
		var w := size * (0.85 + 0.25 * _rand01(seed * 3 + k))
		var hh := w * 0.5
		var bottom := proj.to_screen(p, h - 0.05 + 0.04 * roll)
		# 흰 김 덩어리에 연기 판 색을 곱한다 (검은 덩어리는 작게 그리면 테두리가 고리처럼 보인다)
		FxArt.draw_puff_rect(_ci, Rect2(bottom - Vector2(w * 0.5, hh * 0.85), Vector2(w, hh)), FxArt.PUFF_WHITE, seed + k, Color(col, col.a * (0.6 + 0.25 * roll)))


## 잘린 앞면(동·남)에 연기 커튼: 위 = 천장, 그림의 body_v 높이 = 연기층 아랫면(h), 그 아래는 말려 내려오는 가장자리.
## 가로는 tile_m 마다 한 장 (건물 좌표에 맞춰 이웃 방과 무늬가 이어진다)
func _draw_curtain_faces(r: Rect2i, h: float, col: Color, seed: int, front := Vector3(0, 0, -1)) -> void:
	var m: Dictionary = FxArt.meta.get("smoke_curtain", {})
	var body_v := clampf(float(m.get("body_v", 0.75)), 0.3, 1.0)
	var tile := maxf(1.0, float(m.get("tile_m", 2.0)) / sim.building.cell_size_m)
	var bottom := maxf(0.0, CEILING_M - (CEILING_M - h) / body_v)
	# 천장 쪽 진하기 = col.a (그림 평균 불투명도로 나눠 맞춘다). 아래 끝 배율은 연기층 아랫면에서
	# smoke_curtain_low 가 되게 그림 맨 아래까지 늘인다
	col = Color(col, minf(1.0, col.a / FxArt.mean_alpha("smoke_curtain", 0.86)))
	var low := clampf(stack.params.smoke_curtain_low, 0.0, 1.0)
	var fade_end := maxf(0.0, 1.0 - (1.0 - low) / body_v)
	# 동쪽 면 (x = 끝, y 방향) → 남쪽 면 (y = 끝, x 방향)
	for face in 2:
		var from := float(r.position.y if face == 0 else r.position.x)
		var to := float(r.end.y if face == 0 else r.end.x)
		var fixed := float(r.end.x if face == 0 else r.end.y)
		# 연기 선두가 이 면에 닿은 구간만
		if front.z >= 0.0:
			var d := fixed - (front.x if face == 0 else front.y)
			if absf(d) >= front.z:
				continue
			var half := sqrt(front.z * front.z - d * d)
			var mid := front.y if face == 0 else front.x
			from = maxf(from, mid - half)
			to = minf(to, mid + half)
		var s := from
		while s < to - 0.001:
			var e := minf(to, (floorf(s / tile) + 1.0) * tile)
			var u0 := s / tile - floorf(s / tile)
			var u1 := u0 + (e - s) / tile
			var pa := Vector2(fixed, s) if face == 0 else Vector2(s, fixed)
			var pb := Vector2(fixed, e) if face == 0 else Vector2(e, fixed)
			FxArt.draw_curtain(_ci, proj.to_screen(pa, CEILING_M), proj.to_screen(pb, CEILING_M), proj.to_screen(pb, bottom), proj.to_screen(pa, bottom), u0, u1, col, seed + face, fade_end)
			s = e


## 연기 상자 윗면 (Blender 플립북, 가로·세로 타일): 방 바닥 모양 그대로 높이 h(천장)에 깐다.
## 진하기 = 시선이 연기층 두께를 지나는 만큼 — 쌓일수록 진해진다. 틈으로 바닥·대원이 비친다.
## spread: 무늬가 흘러가는 방향 (불난 방에서 멀어지는 쪽 — 연기가 퍼지는 모습). 불난 방은 제자리에서 끓는다
func _draw_smoke_sheet(r: Rect2i, h: float, col: Color, seed: int, spread: Vector2, front := Vector3(0, 0, -1), feather := 0.0) -> void:
	var m: Dictionary = FxArt.meta.get("smoke_sheet", {})
	var cell := sim.building.cell_size_m
	var tile := maxf(1.0, float(m.get("tile_m", 2.0)) / cell)
	var t := Time.get_ticks_msec() / 1000.0
	# 무늬를 spread 쪽으로 밀면 그림 좌표는 반대로 간다
	var off := (-spread * stack.params.smoke_sheet_flow_mps / cell * t).posmod(tile)
	# 평균 진하기 = col.a: 그림 평균(mean)보다 옅으면 그림만 옅게, 진하면 그림 아래에 고른 색 B를 깐다
	# (1 - (1 - B)(1 - mean) = col.a)
	var mean := FxArt.mean_alpha("smoke_sheet", 0.42)
	var base := Color(col, maxf(0.0, 1.0 - (1.0 - col.a) / (1.0 - mean)) if col.a > mean else 0.0)
	col = Color(col, minf(1.0, col.a / mean))
	_draw_sheet_tiles(FxArt.sheet, "smoke_sheet", r, h, col, base, seed, tile, off, front, feather)


## 가로·세로로 이어지는 플립북을 방 바닥 모양 그대로 높이 h 에 깐다 (연기 윗면·롤오버 천장 화염이 같이 쓴다).
## tile = 그림 한 장의 길이(칸), off = 무늬를 민 거리(칸, 0~tile), base = 그림 아래에 까는 고른 색 (진하기 0이면 안 깐다),
## front = 연기 선두 원 — 그 안쪽만 그린다
## feather > 0 (칸): 방 가장자리에서 이 거리에 걸쳐 흐려진다 — 판을 그 크기의 조각으로 나눠 꼭짓점마다 진하기를 준다
## (천장 화염 판이 칼로 자른 직사각형으로 보이지 않게, 2026-11-25)
func _draw_sheet_tiles(tex: Texture2D, key: String, r: Rect2i, h: float, col: Color, base: Color, seed: int, tile: float, off: Vector2,
		front := Vector3(0, 0, -1), feather := 0.0) -> void:
	var x := float(r.position.x)
	while x < r.end.x - 0.001:
		var kx := floorf((x + off.x) / tile + 0.0001)
		var xe := minf(r.end.x, (kx + 1.0) * tile - off.x)
		var u0 := maxf(0.0, (x + off.x) / tile - kx)
		var u1 := u0 + (xe - x) / tile
		var y := float(r.position.y)
		while y < r.end.y - 0.001:
			var ky := floorf((y + off.y) / tile + 0.0001)
			var ye := minf(r.end.y, (ky + 1.0) * tile - off.y)
			var v0 := maxf(0.0, (y + off.y) / tile - ky)
			var v1 := v0 + (ye - y) / tile
			var cut := _front_cut(front, Rect2(x, y, xe - x, ye - y))
			# 송풍기 바람이 지나간 곳은 꼭짓점마다 옅게 — 조각으로 나눠 그린다 (2026-12-08)
			var clearing := not _clear_now.is_empty()
			if cut.is_empty() and (feather > 0.0 or clearing):
				# 가장자리 흐림: feather 크기의 조각으로 나눠, 꼭짓점의 진하기 = 방 가장자리까지의 거리 ÷ feather
				var piece := feather if feather > 0.0 else CLEAR_PIECE_CELLS
				if clearing:
					piece = minf(piece, CLEAR_PIECE_CELLS)
				var sx := x
				while sx < xe - 0.001:
					var ex := minf(xe, sx + piece)
					var sy := y
					while sy < ye - 0.001:
						var ey := minf(ye, sy + piece)
						var corners: Array[Vector2] = [Vector2(sx, sy), Vector2(ex, sy), Vector2(ex, ey), Vector2(sx, ey)]
						var fpts := PackedVector2Array()
						var fuvs := PackedVector2Array()
						var fcols := PackedColorArray()
						for q in corners:
							fpts.append(proj.to_screen(q, h))
							fuvs.append(Vector2(u0 + (q.x - x) / tile, v0 + (q.y - y) / tile))
							var edge := minf(minf(q.x - r.position.x, r.end.x - q.x), minf(q.y - r.position.y, r.end.y - q.y))
							var fe := clampf(edge / feather, 0.0, 1.0) if feather > 0.0 else 1.0
							fcols.append(Color(col, col.a * fe * _clear_mul(q)))
						if base.a > 0.0:
							var bcols := PackedColorArray()
							for fc in fcols:
								bcols.append(Color(base, base.a * fc.a / maxf(0.001, col.a)))
							_ci.draw_polygon(fpts, bcols)
						FxArt.draw_flip_poly(_ci, tex, key, fpts, fuvs, col, seed, fcols)
						sy = ey
					sx = ex
			elif cut.is_empty():
				var pts := PackedVector2Array([proj.to_screen(Vector2(x, y), h), proj.to_screen(Vector2(xe, y), h),
					proj.to_screen(Vector2(xe, ye), h), proj.to_screen(Vector2(x, ye), h)])
				if base.a > 0.0:
					_fill(pts, base)
				FxArt.draw_flip(_ci, tex, key, pts, Vector2(u0, v0), Vector2(u1, v1), col, seed)
			else:
				# 선두 원과 겹친 조각만
				for poly: PackedVector2Array in cut:
					var spts := PackedVector2Array()
					var uvs := PackedVector2Array()
					var pcols := PackedColorArray()
					for q in poly:
						spts.append(proj.to_screen(q, h))
						uvs.append(Vector2(u0 + (q.x - x) / tile, v0 + (q.y - y) / tile))
						if clearing:
							pcols.append(Color(col, col.a * _clear_mul(q)))
					if base.a > 0.0 and spts.size() >= 3:
						if clearing:
							var bc := PackedColorArray()
							for pc in pcols:
								bc.append(Color(base, base.a * pc.a / maxf(0.001, col.a)))
							_ci.draw_polygon(spts, bc)
						else:
							_fill(spts, base)
					FxArt.draw_flip_poly(_ci, tex, key, spts, uvs, col, seed, pcols)
			y = ye
		x = xe


## 직사각형(셀 좌표)을 연기 선두 원으로 자른다: 빈 배열 = 통째로 안(자르지 않음), [[]] 꼴의 빈 조각 = 통째로 밖
func _front_cut(front: Vector3, rect: Rect2) -> Array:
	if front.z < 0.0:
		return []
	var o := Vector2(front.x, front.y)
	var far := 0.0
	for p: Vector2 in [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]:
		far = maxf(far, o.distance_to(p))
	if far <= front.z:
		return []
	var near := o.clamp(rect.position, rect.end).distance_to(o)
	if near >= front.z:
		return [PackedVector2Array()]
	var circle := PackedVector2Array()
	for k in 32:
		circle.append(o + Vector2.from_angle(TAU * k / 32.0) * front.z)
	var quad := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])
	var out: Array = Geometry2D.intersect_polygons(quad, circle)
	return out if not out.is_empty() else [PackedVector2Array()]


## 연기가 퍼지는 방향: 가장 가까운 불난 곳에서 이 방 쪽 (불난 방 자신·불 없음이면 0)
func _spread_dir(r: Rect2i, fires: Array[Vector2]) -> Vector2:
	var center := Vector2(r.get_center())
	var best := Vector2.ZERO
	var best_d := INF
	for f in fires:
		if Rect2(r).has_point(f):
			return Vector2.ZERO
		var d := center.distance_squared_to(f)
		if d < best_d:
			best_d = d
			best = f
	return Vector2.ZERO if best_d == INF else (center - best).normalized()


## 불에서 솟아 천장에 부딪혀 퍼지는 연기 기둥 (Blender 플립북). 방마다 타는 칸 가운데에 하나,
## 타는 칸이 많을수록 굵게. 불꽃과 같은 정보 규칙 — 보이는 불은 진하게, 본 적 있는 불은 흐리게.
## 돌려주는 값: 불난 곳들(방마다 타는 칸 가운데, 셀 좌표) — 연기층 무늬가 퍼지는 방향에 쓴다
func _draw_fire_plumes() -> Array[Vector2]:
	var fires: Array[Vector2] = []
	var grid := sim.fire.grid
	var p := sim.perception
	var sums := {}
	for i in grid.burning:
		var c3 := grid.cell_of(i)
		if c3.z != level:
			continue
		var fade := 1.0
		if not p.is_visible(level, c3.x, c3.y):
			if not (p.is_seen(level, c3.x, c3.y) and p.seen_burning[i] == 1):
				continue
			fade = 0.4
		var comp := sim.fire.compartment_at(level, c3.x, c3.y)
		var key := comp.index if comp else -1
		var acc: Array = sums.get(key, [Vector2.ZERO, 0, 0.0])
		sums[key] = [acc[0] + Vector2(c3.x, c3.y) + Vector2(0.5, 0.5), int(acc[1]) + 1, maxf(float(acc[2]), fade)]
	var sp := stack.params
	for key: int in sums:
		var acc: Array = sums[key]
		var n := float(acc[1])
		var at: Vector2 = acc[0] / n
		fires.append(at)
		# 연기 기둥 그림(앞에서 본 모양 — 천장에 막혀 좌우로 퍼진다)은 위에서 보는 화면에 맞지 않아 쓰지 않는다 (2026-11-25 사용자).
		# 불꽃 끝에서 솟는 둥근 연기 덩어리(_draw_fire_smoke)가 대신한다. 덩어리 그림이 없을 때만 예전 기둥
		if FxArt.plume == null or FxArt.puffs != null:
			continue
		var base := _furniture_height(floori(at.x), floori(at.y)) + 0.5
		if base > CEILING_M - 0.4:
			continue
		var bottom := proj.to_screen(at, base)
		var top := proj.to_screen(at, CEILING_M)
		var hh := bottom.y - top.y
		var m: Dictionary = FxArt.meta.get("smoke_plume", {})
		var ratio := float(m.get("w", 120)) / maxf(1.0, float(m.get("h", 192)))
		var hw := hh * ratio * clampf(0.6 + 0.1 * n, 0.7, 1.4) * 0.5
		# 불 위 연기 기둥도 그 방의 연기 읽기 색·빠르기 (2026-11-24)
		var plk: Dictionary = _smoke_look(sim.fire.comps[key]) if key >= 0 and key < sim.fire.comps.size() else {}
		var col: Color = plk.get("color", Color(0.32, 0.32, 0.34))
		col.a = sp.smoke_plume_alpha * float(acc[2]) * clampf(0.5 + 0.1 * n, 0.5, 1.0)
		# 전실 화재의 방은 불 위 연기 기둥도 옅게 (불기둥 한가운데에 검은 기둥이 서지 않게 — 연기 상자와 같은 비율, 2026-11-25)
		if key >= 0 and key < sim.fire.comps.size() and sim.fire.comps[key].flashed:
			col.a *= 1.0 - FireDraw.num("full_smoke_cut", 0.75) * FireDraw.rollover_strength(sim.fire.comps[key].t_upper, sim.fire.comps[key].flashover_temp)
		FxArt.draw_flip(_ci, FxArt.plume, "smoke_plume", PackedVector2Array([top + Vector2(-hw, 0), top + Vector2(hw, 0),
			bottom + Vector2(hw, 0), bottom + Vector2(-hw, 0)]), Vector2.ZERO, Vector2.ONE, col, key + 3, 1.0, float(plk.get("rate", 1.0)))
	return fires


## 개구부 윗부분으로 흘러나오는 연기 (Blender 플립북): 바깥으로 난 창·문에서 밖으로 나와 솟아오른다.
## 방 사이 문은 그리지 않는다 — 인방~천장 틈이 좁아 눌러 그리면 검은 붓 자국처럼 보이고,
## 옆방으로 번진 연기는 그 방 연기층(윗면·커튼)이 보여 준다. 그림이 없으면 false (예전 덩어리 기둥으로)
func _draw_smoke_spills() -> bool:
	if FxArt.spill == null:
		return false
	for s in smoke_spills(sim, level):
		if not bool(s[4]):
			_draw_spill(s, 0.0, CEILING_M, int(s[5]))
	# 열린·깨진 창과 열린 문 밖으로 뿜는 화염 — 밖으로도, 옆 방(복도)으로도 (4단계, 2026-11-25)
	for fv in flame_vents(sim, level):
		_draw_vent_flame(fv, 0.0, CEILING_M, false)
	# 백드래프트 징후: 지금 보이는 닫힌 문·창 틈에서만 (정보 안개 — 본 적만 있는 곳의 지금 상태를 보여 주지 않는다, 2026-11-24 검사)
	var p := sim.perception
	for s in backdraft_seeps(sim, level):
		var at: Vector2 = s[0]
		if p.enabled and not p.is_visible(level, floori(at.x), floori(at.y)):
			continue
		_draw_backdraft_seep(s, 0.0)
	return true


## 흘러나오는 연기 한 줄기. floor_h = 그 층 바닥 높이, ceil_m = 층 높이 (방 사이 문은 천장까지만)
func _draw_spill(s: Array, floor_h: float, ceil_m: float, seed: int) -> void:
	var m: Dictionary = FxArt.meta.get("smoke_spill", {})
	var cell := sim.building.cell_size_m
	var at: Vector2 = s[0]
	var dir: Vector2 = s[2]
	var top: float = s[3]
	var interior: bool = s[4]
	var img_h := float(m.get("height_m", 2.0))
	var lintel := (1.0 - float(m.get("lintel_v", 0.75))) * img_h
	# 세로 배율: 밖은 그대로 솟고, 방 사이 문은 인방~천장 틈에 맞춰 눌러 그린다
	var k := 1.0 if not interior else clampf((ceil_m - top) / maxf(0.1, img_h - lintel), 0.3, 1.0)
	# 연기 읽기 (2026-11-24, data/ui/smoke_look.json): 나오는 방의 그을음·산소·온도로 색(흰 → 회 → 검), 온도로 빠르기·뻗는 길이,
	# 방수로 빼앗긴 열만큼 흰 수증기 (화재1 p.342·124·255)
	var src_i := int(s[5]) if s.size() > 5 else -1
	var lk: Dictionary = _smoke_look(sim.fire.comps[src_i]) if src_i >= 0 and src_i < sim.fire.comps.size() else {}
	var reach := float(lk.get("reach", 1.0))
	var out := float(m.get("out_m", 1.6)) * (0.75 if interior else 1.0) * (0.7 + 0.4 * float(s[1])) * reach / cell
	var wall := at + dir * 0.5
	var lo := floor_h + top - lintel * k
	var hi := floor_h + top + (img_h - lintel) * k * lerpf(1.0, reach, 0.5)
	var col: Color = lk.get("color", Color(0.34, 0.34, 0.36) if float(s[1]) >= 0.6 else Color(0.78, 0.79, 0.82))
	col.a = stack.params.smoke_spill_alpha * clampf(float(s[1]), 0.3, 1.0)
	FxArt.draw_flip(_ci, FxArt.spill, "smoke_spill", PackedVector2Array([proj.to_screen(wall, hi), proj.to_screen(wall + dir * out, hi),
		proj.to_screen(wall + dir * out, lo), proj.to_screen(wall, lo)]), Vector2.ZERO, Vector2.ONE, col, seed, 1.0, float(lk.get("rate", 1.0)))


## 개구부 밖으로 뿜는 화염 (불·연기 그림 4단계, 2026-11-25 — 전에는 외부 화면의 창 위에만 늘 같은 크기의 작은 불꽃을 그렸고,
## 열린 문으로 뿜는 화염은 없었다): 타는 방의 열린·깨진 창, 열린 문마다 방의 상태에 맞는 세기로 (FireDraw.vent_strength).
## 방 사이 문은 더 센 쪽에서 약한 쪽으로 — 둘 다 플래시오버 뒤면 그리지 않는다 (양쪽이 이미 화염으로 찼다).
## → [위치(개구부 가운데, 셀), 세기 0~1, 뿜는 방향(셀 단위 축), 인방 높이(m), 방 사이 문인가, 뿜는 방 번호, 개구부 번호, 개구부 폭(m), 창인가]
static func flame_vents(p_sim: SimWorld, lv: int) -> Array[Array]:
	var out: Array[Array] = []
	var fire := p_sim.fire
	for o in fire.openings:
		if o.level != lv or o.cells.is_empty() or o.room_a == Opening.OUTSIDE or o.kind == Opening.Kind.STAIR:
			continue
		if not (o.is_open or o.broken):
			continue
		var src := fire.comps[o.room_a]
		var dst := src
		var interior := o.room_b != Opening.OUTSIDE
		if interior:
			var cb := fire.comps[o.room_b]
			if cb.flashed and src.flashed:
				continue
			if _vent_k(cb) > _vent_k(src):
				dst = src
				src = cb
			else:
				dst = cb
		# 타고 있고 연기층이 인방 아래로 내려온 방만 (불꽃은 고온층을 타고 나온다)
		if src.q_potential <= 0.5 or src.height - src.layer_depth >= o.top:
			continue
		# 롤오버·플래시오버 뒤에만 뿜는다 (2026-11-25 사용자 확인 화면: 성장기의 작은 불인데 창마다 화염이 크게 나왔다 —
		# 성장기에는 개구부로 연기만 나온다)
		if not (src.flashed or src.rollover):
			continue
		var center := o.center()
		var width := maxf(float(o.cells.size()) * fire.building.cell_size_m, 0.5)
		out.append([center, _vent_k(src), _spill_dir(p_sim, lv, o, src, dst, center), o.top, interior, src.index, o.index, width,
			o.kind == Opening.Kind.WINDOW])
	return out


static func _vent_k(c: Compartment) -> float:
	return FireDraw.vent_strength(c.flashed, c.rollover, c.t_upper, c.flashover_temp) if c.q_potential > 0.5 else 0.0


## 분출 화염 하나. floor_h = 그 층 바닥 높이, fh = 층 높이, facade = 외부 화면인가 (창은 외관의 창 그림 높이에 맞춘다).
## 불이 보이는(또는 본 적 있는) 방만 — 지금 보이지 않으면 흐리게. 방 사이 문은 천장을 넘지 않는다
func _draw_vent_flame(v: Array, floor_h: float, fh: float, facade: bool) -> void:
	var src := int(v[5])
	if not _fire_rooms.has(src) or FxArt.fires.is_empty():
		return
	var cell := sim.building.cell_size_m
	var at: Vector2 = v[0]
	var k := float(v[1])
	var dir: Vector2 = v[2]
	var interior: bool = v[4]
	var top := float(v[3])
	# 외부 화면에서 건물 뒤쪽 면(북·서)의 개구부는 건물에 가려 보이지 않는다 — 그리면 지붕 위에 뜬 불처럼 보인다 (연기는 위로 솟아 보인다)
	if facade and (dir.x < 0.0 or dir.y < 0.0):
		return
	# 외관의 창은 창 그림(층 높이의 0.3~0.8)에 맞추고, 문은 층 높이를 넘지 않게
	var lintel := floor_h + (fh * 0.8 if facade and bool(v[8]) else minf(top, fh * 0.9))
	var rise := FireDraw.vent_rise_m(k)
	if interior:
		rise = minf(rise, maxf(0.2, floor_h + fh - lintel))
	var p := sim.perception
	var room := sim.fire.comps[src]
	var now := not p.enabled or p.room_visible(room) or p.is_visible(room.level, floori(at.x), floori(at.y))
	var a := FireDraw.num("vent_alpha", 0.95) * (1.0 if now else FireDraw.num("remembered_fade", 0.4))
	var key := int(v[6]) * 7 + 3
	if FxArt.billow != null:
		# 사용자 제공 화염 그림으로 (2026-11-25 — 참고 그림 '건물화재 화염표시 예시': 창 안이 타고, 불꽃이 창 밖으로 기울어 나와 위로 솟고,
		# 그 위로 검은 연기가 피어오른다). 불꽃 그림은 내려다본 시점이라 화면을 보고 세워도 부피가 있다 —
		# 개구부 폭에 걸쳐 1~3개를 세우고, 꼭대기를 밖으로 밀어 뿜어 나오는 모양으로 기울인다
		var lo := lintel - minf(top, fh * 0.9) * lerpf(0.35, 0.6, k)
		var flame_h := (lintel - lo) + rise
		var open_m := float(v[7])
		# 불덩이는 그림의 제 비율 그대로 (늘이지 않는다) — 개구부가 그보다 넓으면 여러 개를 나란히
		var each_w := FireDraw.draw_width_m(FireDraw.kind_for(flame_h, open_m), flame_h, open_m)
		var n := clampi(ceili(open_m / maxf(0.3, each_w) - 0.2), 1, 3)
		var out_px := proj.to_screen(at + dir, lintel) - proj.to_screen(at, lintel)
		var lean := out_px * (FireDraw.num("vent_out_m", 0.7) * lerpf(0.5, 1.0, k) / cell)
		var tangent := Vector2(-dir.y, dir.x)
		var spots: Array[Vector2] = []
		for i in n:
			spots.append(at + dir * 0.55 + tangent * ((float(i) + 0.5) / n - 0.5) * open_m * 0.7 / cell)
		spots.sort_custom(func(m0: Vector2, m1: Vector2) -> bool: return m0.x + m0.y < m1.x + m1.y)
		var glow_at := proj.to_screen(at + dir * 0.8, lintel + rise * 0.3) + lean * 0.5
		var glow_r := maxf(open_m, rise) * IsoProjection.PX_PER_M * (0.7 + 0.5 * k)
		ShadowDraw.soft_ellipse(_ci, glow_at, glow_r, glow_r * 0.8, Color(1.0, 0.5, 0.12, 0.28 * k * a))
		# 불꽃 위로 피어오르는 연기 (그 방의 연기 색)
		var look: Dictionary = _smoke_look(room)
		var scol: Color = look.get("color", Color(0.2, 0.2, 0.22))
		var t := Time.get_ticks_msec() / 1000.0 * FireDraw.num("smoke_puff_speed", 0.4) * float(look.get("rate", 1.0))
		var tip := proj.to_screen(at + dir * 0.55, lintel + rise * 0.8) + lean
		# 불꽃 윗부분에 붙은 연기 덩어리 하나 + 그 위로 솟는 덩어리들
		FxArt.draw_billow(_ci, tip + Vector2(0, rise * 0.15 * IsoProjection.PX_PER_M), each_w * IsoProjection.PX_PER_M * FireDraw.num("smoke_cap_size", 1.3), key + 41,
			Color(scol, FireDraw.num("smoke_puff_alpha", 0.6) * FireDraw.num("smoke_cap_alpha", 0.85) * a))
		var puffs := 3 + int(k * 2.0)
		for j in puffs:
			var ph := fposmod(t + float(j) / puffs + _rand01(key + j * 13), 1.0)
			# 밖으로 나온 불의 연기는 길게 솟는다 (천장이 없다)
			var pos := tip + Vector2(sin(t * 2.0 + j * 2.1 + key) * 6.0, -ph * (0.8 + 2.2 * k) * IsoProjection.PX_PER_M) + lean * ph * 0.4
			var size := each_w * IsoProjection.PX_PER_M * lerpf(0.8, 1.9, ph)
			FxArt.draw_billow(_ci, pos, size, key + j, Color(scol, FireDraw.num("smoke_puff_alpha", 0.6) * a * minf(1.0, ph * 5.0) * (1.0 - ph * ph * 0.7)))
		for i in spots.size():
			FxArt.draw_fire(_ci, FireDraw.kind_for(flame_h, each_w), proj.to_screen(spots[i], lo), each_w * IsoProjection.PX_PER_M,
				flame_h * IsoProjection.PX_PER_M * (0.88 + 0.12 * _rand01(key + i * 7)), key + i * 5, Color(1, 1, 1, a), lean, 0.0)
		return
	# 분출 화염 그림이 없으면: 불꽃 그림을 개구부 위에 세운다
	var drop := FireDraw.num("vent_drop_m", 0.6) * k
	var height := rise + drop
	var width := float(v[7]) * (0.8 + FireDraw.num("vent_width_gain", 0.6) * k)
	var base_at := at + dir * (0.5 + FireDraw.num("vent_out_m", 0.7) * k * 0.5 / cell)
	var base := proj.to_screen(base_at, lintel - drop)
	# 외벽·옆 방 천장에 번지는 불빛
	var glow := maxf(width, height) * IsoProjection.PX_PER_M * (0.7 + 0.5 * k)
	ShadowDraw.soft_ellipse(_ci, base + Vector2(0, -height * IsoProjection.PX_PER_M * 0.45), glow, glow * 0.8, Color(1.0, 0.5, 0.12, 0.28 * k * a))
	FxArt.draw_fire(_ci, FireDraw.kind_for(height, width), base, width * IsoProjection.PX_PER_M, height * IsoProjection.PX_PER_M, key, Color(1, 1, 1, a))


## 개구부로 넘치는 연기: [위치(개구부 가운데, 셀), 세기 0~1, 흐르는 방향(셀 단위 축), 인방 높이(m),
## 방 사이 문인가, 연기가 나오는 방 번호, 받는 방 번호(밖이면 나오는 방)]
static func smoke_spills(p_sim: SimWorld, lv: int) -> Array[Array]:
	var out: Array[Array] = []
	var fire := p_sim.fire
	for o in fire.openings:
		if o.level != lv or not o.is_open or o.cells.is_empty() or o.room_a == Opening.OUTSIDE:
			continue
		var src := fire.comps[o.room_a]
		var dst := src
		var interior := o.room_b != Opening.OUTSIDE
		if interior:
			var cb := fire.comps[o.room_b]
			# 연기층 아랫면이 더 낮은(연기가 더 찬) 방에서 나온다
			if cb.height - cb.layer_depth < src.height - src.layer_depth:
				dst = src
				src = cb
			else:
				dst = cb
			var gap := (dst.height - dst.layer_depth) - (src.height - src.layer_depth)
			if gap < 0.15:
				continue
		if src.height - src.layer_depth >= o.top or src.soot <= 0.001:
			continue
		var center := o.center()
		if not src.smoke_reaches(center, CompartmentModel.FRONT_DOOR_MARGIN_M):
			continue
		var density := 1.0 - clampf(fire.visibility_m(src) / 10.0, 0.0, 1.0)
		out.append([center, clampf(0.3 + density, 0.0, 1.0), _spill_dir(p_sim, lv, o, src, dst, center), o.top, interior, src.index, dst.index])
	return out


## 방의 연기 모습 (SmokeLook.look) — 같은 틱 안에서는 방마다 한 번만 셈한다 (그리기마다 줄기·덩어리마다 불렸다, 2026-11-24 검사)
var _look_cache: Dictionary = {}
var _look_tick := -1


func _smoke_look(c: Compartment) -> Dictionary:
	if c == null:
		return {}
	# 똑똑히 본 적 없는 방의 연기 덮개는 실제 연기 색과 상관없이 같은 회색 (2026-12-07)
	if sim.perception.enabled and not sim.perception.room_known(c) and not sim.perception.room_visible(c):
		var cv: Dictionary = FireDraw.style().get("unknown_room_cover", {}).get("value", {})
		var cc: Array = cv.get("color", [0.3, 0.3, 0.32])
		return {"color": Color(float(cc[0]), float(cc[1]), float(cc[2])), "rate": float(cv.get("rate", 0.4))}
	if sim.clock.tick != _look_tick:
		_look_tick = sim.clock.tick
		_look_cache.clear()
	if not _look_cache.has(c.index):
		_look_cache[c.index] = SmokeLook.look(sim.fire, c)
	return _look_cache[c.index]


## 백드래프트 징후 (연기 읽기 2단계, 2026-11-24 — 화재1 p.44 '닫힌 문 주위에서 나오는 무겁고 검은 연기', '연기가 건물 내로
## 되돌아오거나 맴도는 현상'): 징후가 있는 방(HazardSystem.backdraft_sign — 무전 징후 보고와 같은 조건)의 닫힌 문·창.
## → [틈 위치(셀), 새어 나가는 방향, 인방 높이(m), 방 번호, 창인가, 개구부 번호, 바깥으로 난 것인가]
static func backdraft_seeps(p_sim: SimWorld, lv: int) -> Array[Array]:
	var out: Array[Array] = []
	if p_sim.hazards == null:
		return out
	for o in p_sim.fire.openings:
		if o.level != lv or o.is_open or o.cells.is_empty() or o.room_a == Opening.OUTSIDE:
			continue
		if o.kind == Opening.Kind.STAIR or (o.kind == Opening.Kind.WINDOW and o.broken):
			continue
		var rooms: Array[int] = [o.room_a]
		if o.room_b != Opening.OUTSIDE:
			rooms.append(o.room_b)
		for r in rooms:
			var src := p_sim.fire.comps[r]
			if not p_sim.hazards.backdraft_sign(src):
				continue
			var other := o.room_b if r == o.room_a else o.room_a
			var dst := p_sim.fire.comps[other] if other != Opening.OUTSIDE else src
			var center := o.center()
			out.append([center, _spill_dir(p_sim, lv, o, src, dst, center), o.top, r, o.kind == Opening.Kind.WINDOW, o.index,
				o.room_b == Opening.OUTSIDE])
			break
	return out


## 백드래프트 징후 연기 한 줄기: 닫힌 틈 위로 검은 연기가 새어 나왔다가 빨려 들어가기를 되풀이한다 (bd_pulse_s 주기)
func _draw_backdraft_seep(s: Array, floor_h: float) -> void:
	if FxArt.spill == null:
		return
	var st := SmokeLook.style()
	var period := maxf(0.5, float(st.get("bd_pulse_s", 2.6)))
	var t := Time.get_ticks_msec() / 1000.0
	var phase := sin(TAU * t / period + float(s[5]) * 1.3)
	# 밀려 나올 때 길고 진하게, 빨려 들어갈 때 짧고 옅게
	var push := 0.5 + 0.5 * phase
	var cell := sim.building.cell_size_m
	var at: Vector2 = s[0]
	var dir: Vector2 = s[1]
	var top: float = s[2]
	var wall := at + dir * 0.5
	var out := (0.15 + 0.55 * push) / cell
	var lo := floor_h + top - 0.12
	var hi := floor_h + top + 0.35 + 0.45 * push
	var col: Color = _smoke_look(sim.fire.comps[int(s[3])]).get("color", Color(0.1, 0.1, 0.11))
	col = col.darkened(0.25)
	col.a = float(st.get("bd_alpha", 0.8)) * (0.45 + 0.55 * push)
	FxArt.draw_flip(_ci, FxArt.spill, "smoke_spill", PackedVector2Array([proj.to_screen(wall, hi), proj.to_screen(wall + dir * out, hi),
		proj.to_screen(wall + dir * out, lo), proj.to_screen(wall, lo)]), Vector2.ZERO, Vector2.ONE, col, int(s[5]) + 11, 1.0, 0.6)


## 나오는 방에서 멀어지는 축 방향: 개구부 칸 양옆을 보고 정한다 (안 되면 방 가운데 → 개구부)
static func _spill_dir(p_sim: SimWorld, lv: int, o: Opening, src: Compartment, dst: Compartment, center: Vector2) -> Vector2:
	var c0 := o.cells[0]
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var back := p_sim.fire.compartment_at(lv, c0.x - d.x, c0.y - d.y)
		var ahead := p_sim.fire.compartment_at(lv, c0.x + d.x, c0.y + d.y)
		if back == src and ahead != src:
			return Vector2(d)
	var target := Vector2(dst.rect.get_center()) if dst != src else center
	var v := target - Vector2(src.rect.get_center())
	if v == Vector2.ZERO:
		return Vector2(1, 0)
	return Vector2(signf(v.x), 0) if absf(v.x) >= absf(v.y) else Vector2(0, signf(v.y))


## 0~1 고정 난수 (덩어리 위치 흩뜨리기)
func _rand01(seed: int) -> float:
	return fposmod(sin(float(seed) * 12.9898) * 43758.5453, 1.0)


## 연기층 평면에 셰이더로 구운 연기 질감을 두 겹, 서로 다른 쪽으로 흘려 입힌다 (P15-FX)
func _draw_smoke_texture(plane: PackedVector2Array, r: Rect2i, a: float, seed: int) -> void:
	if not FxArt.load_all() or FxArt.noise == null:
		return
	var t := Time.get_ticks_msec() / 1000.0
	var corners := [Vector2(r.position), Vector2(r.end.x, r.position.y), Vector2(r.end), Vector2(r.position.x, r.end.y)]
	for layer in 2:
		var uvs := PackedVector2Array()
		var drift := Vector2(t * 0.018, t * 0.011) if layer == 0 else Vector2(-t * 0.013, t * 0.02)
		var scale := 0.09 if layer == 0 else 0.15
		for cv: Vector2 in corners:
			uvs.append(cv * scale + drift + Vector2(seed * 0.37, seed * 0.21))
		var col := Color(FireView.SMOKE_COLOR.lightened(0.15 * layer), a * (0.55 if layer == 0 else 0.35))
		_ci.draw_polygon(plane, PackedColorArray([col, col, col, col]), uvs, FxArt.noise)


## 방 직사각형의 앞면(남 "S" 또는 동 "E")에서 높이 h0~h1 띠
func _face_room(face: String, r: Rect2i, h0: float, h1: float, color: Color) -> void:
	var a := Vector2(r.position.x, r.end.y) if face == "S" else Vector2(r.end.x, r.position.y)
	var b := Vector2(r.end)
	_quad(proj.to_screen(a, h0), proj.to_screen(b, h0), proj.to_screen(b, h1), proj.to_screen(a, h1), color)


func _room_searched(room_id: String) -> bool:
	for c in sim.fire.comps:
		if c.level == level and c.id == room_id:
			return c.searched_tick >= 0
	return false


## 롤오버 징후: 연기층 속에서 천장을 타고 굴러가는 화염 (플래시오버 임박).
## 2026-11-25 (불·연기 그림 2단계 — 사용자: 롤오버가 선으로 보인다): 구운 그림 두 가지를 연기 상자 위에 겹친다 —
##   윗면(천장 높이)에 화염 판: 연기 사이로 군데군데 불붙은 덩어리가 불에서 멀어지는 쪽으로 흘러간다
##   잘린 앞면(동·남)에 화염 띠: 천장에 붙어 아래로 날름거린다 (연기층 두께를 넘지 않는다)
## 진하기는 플래시오버에 가까울수록 진하다 (FireDraw.rollover_strength). 방 전체가 주황 불빛으로 물든다.
## h = 연기층 아랫면 높이, fires = 불난 곳들, reach = 연기 선두 원. 그림이 없으면 예전 물결선
func _draw_rollover(c: Compartment, h: float, fires: Array[Vector2] = [], reach := Vector3(0, 0, -1)) -> void:
	var r := c.rect
	if FxArt.load_all() and FxArt.roll_sheet != null:
		var t0 := Time.get_ticks_msec() / 1000.0
		var k := FireDraw.rollover_strength(c.t_upper, c.flashover_temp)
		var a := FireDraw.rollover_alpha(k) * (1.0 + FireDraw.num("roll_pulse", 0.12) * sin(t0 * 2.3 + c.index))
		var col := Color(1, 1, 1, clampf(a, 0.0, 1.0))
		_draw_roll_sheet(c, col, fires, reach, c.index)
		if FxArt.roll_curtain != null:
			# 띠 높이는 그림의 band_m 이되 연기층 두께를 넘지 않는다
			var band := clampf(CEILING_M - h, 0.3, float(FxArt.meta.get("fire_rollc", {}).get("band_m", 0.8)))
			# 앞면 띠는 윗면보다 옅게 — 진하면 방 가장자리를 따라 밝은 직사각형 테두리처럼 보인다 (2026-11-25)
			_draw_fire_faces(FxArt.roll_curtain, "fire_rollc", r, CEILING_M - band, 1.0, Color(col, col.a * FireDraw.num("roll_band_alpha", 0.55)), c.index, reach)
		_room_glow(r, FireDraw.num("roll_glow_ratio", 0.55), lerpf(0.5, 1.0, k), c.index)
		return
	var t := Time.get_ticks_msec() / 1000.0
	for k in 4:
		var f := (k + 0.5) / 4.0
		var pts := PackedVector2Array()
		for j in 13:
			var u := j / 12.0
			var wave := sin(u * 10.0 + t * 6.0 + k) * 0.25
			pts.append(proj.to_screen(Vector2(lerpf(r.position.x, r.end.x, u), lerpf(r.position.y, r.end.y, f) + wave), h + 0.05))
		_ci.draw_polyline(pts, Color(1.0, 0.45 + 0.2 * sin(t * 9.0 + k), 0.1, 0.75), 2.5)


## 천장 화염 판 (롤오버·전실 화재가 같이 쓴다): 윗면(천장 높이)에 깔고, 무늬를 불에서 멀어지는 쪽으로 흘린다.
## 흘러가는 쪽 = 이 방의 불에서 방 가운데 쪽 (불이 가운데면 정해 둔 쪽), 다른 방의 불이면 그 불에서 멀어지는 쪽
func _draw_roll_sheet(c: Compartment, col: Color, fires: Array[Vector2], reach: Vector3, seed: int) -> void:
	var r := c.rect
	var cell := sim.building.cell_size_m
	var dir := _spread_dir(r, fires)
	for f in fires:
		if Rect2(r).has_point(f):
			dir = Vector2(r.get_center()) - f
			dir = dir.normalized() if dir.length() > 0.6 else Vector2(0.93, 0.37)
	if dir == Vector2.ZERO:
		dir = Vector2(0.93, 0.37)
	var m: Dictionary = FxArt.meta.get("fire_roll", {})
	var tile := maxf(1.0, float(m.get("tile_m", 4.0)) / cell)
	var off := (-dir * FireDraw.num("roll_flow_mps", 0.6) / cell * (Time.get_ticks_msec() / 1000.0)).posmod(tile)
	_draw_sheet_tiles(FxArt.roll_sheet, "fire_roll", r, CEILING_M + 0.02, col, Color(0, 0, 0, 0), seed, tile, off, reach,
		maxf(1.0, FireDraw.num("roll_feather_m", 1.0) / cell))


## 방 전체에 번지는 불빛 (방 가운데에서 방 대각선 × ratio 크기)
func _room_glow(r: Rect2i, ratio: float, strength: float, key: int) -> void:
	var cell := sim.building.cell_size_m
	var ground := (proj.to_screen(Vector2(1, -1), 0.0) - proj.to_screen(Vector2.ZERO, 0.0)).length() / (sqrt(2.0) * cell)
	var diag_m := Vector2(r.size).length() * cell
	_glow_spots.append([proj.to_screen(Vector2(r.get_center()), 0.0), diag_m * ratio * ground, strength, (key * 131 + 7) % 9973])


## 플래시오버 전이와 최성기 (불·연기 그림 3단계, 2026-11-25 — 사용자: 플래시오버 표현이 이상하다. 참고 그림 '플래시오버: 구획 내 광범위한
## 발화 — 전면화'). 전에는 플래시오버가 나면 롤오버 화염이 사라져 오히려 불이 약해진 것처럼 보였고, 최성기에는 불꽃이 연기에 묻혀 탁했다.
##   전이 (플래시오버 순간부터 flash_surge_s): 천장 화염이 한 겹 더 겹쳐 번쩍 밝아지고, 잘린 앞면의 화염이 천장에서 바닥까지 내려온다
##   최성기: 천장 화염 판 + 잘린 앞면에 바닥에서 천장까지 차는 화염 벽 — 방 전체가 탄다
##   쇠퇴: 상부층이 플래시오버 온도 아래로 식으면 roll_ramp_c 에 걸쳐 옅어져 사라진다 (불꽃 그림·연기는 그대로 남는다)
## 불이 보이는(또는 본 적 있는) 방만 그린다 (_fire_rooms). fade = 지금 보이지 않는 방의 흐림. 화염에 덮인 사람은 테두리로
func _draw_room_fire(c: Compartment, fires: Array[Vector2], reach: Vector3, fade := 1.0) -> void:
	if not FxArt.load_all() or FxArt.roll_sheet == null:
		return
	var k := FireDraw.rollover_strength(c.t_upper, c.flashover_temp) * fade
	if k <= 0.01:
		return
	var r := c.rect
	var t0 := Time.get_ticks_msec() / 1000.0
	var sec := (sim.clock.tick - c.flashover_tick) * SimClock.TICK_DT if c.flashover_tick >= 0 else INF
	var prog := FireDraw.flash_progress(sec)
	var pulse := 1.0 + FireDraw.num("roll_pulse", 0.12) * 0.5 * sin(t0 * 2.9 + c.index)
	_draw_roll_sheet(c, Color(1, 1, 1, clampf(FireDraw.num("full_sheet_alpha", 0.95) * k * pulse, 0.0, 1.0)), fires, reach, c.index)
	var boost := (1.0 - prog) * FireDraw.num("surge_boost", 0.6) * k
	if boost > 0.01:
		_draw_roll_sheet(c, Color(1, 1, 1, boost), fires, reach, c.index + 5)
	# 잘린 앞면에는 화염 벽을 바르지 않는다 (2026-11-25 사용자: 입체감이 없다 — 상자에 그림을 바른 것처럼 보였다).
	# 방 안은 겹겹이 선 불기둥(FireDraw.bodies 의 full 기둥 — 깊이 순서로 그려진다)이 채운다
	_room_glow(r, lerpf(FireDraw.num("roll_glow_ratio", 0.55), FireDraw.num("full_glow_ratio", 0.8), prog) * (1.0 + 0.5 * (1.0 - prog)), k, c.index)
	# 화면에서 이 화염 상자(윗면 + 앞면)에 덮인 사람은 테두리로 (연기 상자와 같다)
	if k >= 0.5:
		_smoke_hulls.append(Geometry2D.convex_hull(PackedVector2Array([
			proj.to_screen(Vector2(r.position), CEILING_M), proj.to_screen(Vector2(r.end.x, r.position.y), CEILING_M),
			proj.to_screen(Vector2(r.end), CEILING_M), proj.to_screen(Vector2(r.position.x, r.end.y), CEILING_M),
			proj.to_screen(Vector2(r.end.x, r.position.y), 0.0), proj.to_screen(Vector2(r.end), 0.0),
			proj.to_screen(Vector2(r.position.x, r.end.y), 0.0)])))


## 잘린 앞면(동·남)에 화염 그림 (롤오버 띠 fire_rollc · 화염 벽 fire_wall): 위 = 천장, 아래 = bottom, 가로는 tile_m 마다 한 장.
## v1 = 그림의 위에서부터 쓰는 비율 (1 = 그림 전체)
func _draw_fire_faces(tex: Texture2D, key: String, r: Rect2i, bottom: float, v1: float, col: Color, seed: int, front := Vector3(0, 0, -1)) -> void:
	var m: Dictionary = FxArt.meta.get(key, {})
	var tile := maxf(1.0, float(m.get("tile_m", 2.0)) / sim.building.cell_size_m)
	for face in 2:
		var from := float(r.position.y if face == 0 else r.position.x)
		var to := float(r.end.y if face == 0 else r.end.x)
		var fixed := float(r.end.x if face == 0 else r.end.y)
		# 연기 선두가 이 면에 닿은 구간만 (연기 커튼과 같다)
		if front.z >= 0.0:
			var d := fixed - (front.x if face == 0 else front.y)
			if absf(d) >= front.z:
				continue
			var half := sqrt(front.z * front.z - d * d)
			var mid := front.y if face == 0 else front.x
			from = maxf(from, mid - half)
			to = minf(to, mid + half)
		var s := from
		while s < to - 0.001:
			var e := minf(to, (floorf(s / tile) + 1.0) * tile)
			var u0 := s / tile - floorf(s / tile)
			var u1 := u0 + (e - s) / tile
			var pa := Vector2(fixed, s) if face == 0 else Vector2(s, fixed)
			var pb := Vector2(fixed, e) if face == 0 else Vector2(e, fixed)
			FxArt.draw_flip(_ci, tex, key, PackedVector2Array([proj.to_screen(pa, CEILING_M), proj.to_screen(pb, CEILING_M),
				proj.to_screen(pb, bottom), proj.to_screen(pa, bottom)]), Vector2(u0, 0.0), Vector2(u1, clampf(v1, 0.05, 1.0)), col, seed + face)
			s = e


func _draw_blasts() -> void:
	for blast in sim.hazards.blasts:
		if int(blast[1]) != level:
			continue
		var age := float(sim.clock.tick - int(blast[2])) / HazardSystem.BLAST_SHOW_TICKS
		var at := proj.to_screen(blast[0], 1.0)
		if _draw_blast_art(at, age, int(blast[2])):
			continue
		_ci.draw_circle(at, 20.0 + age * 90.0, Color(1.0, 0.5, 0.1, 0.6 * (1.0 - age)))
		_ci.draw_circle(at, 10.0 + age * 50.0, Color(1.0, 0.9, 0.4, 0.8 * (1.0 - age)))


## 폭발(플래시오버·백드래프트) 순간 (구운 그림): 처음엔 흰 섬광, 이어서 불덩이 여럿이 퍼지며 검은 연기로 바뀐다
func _draw_blast_art(at: Vector2, age: float, key: int) -> bool:
	if not FxArt.load_all():
		return false
	var fade := 1.0 - age
	for k in 5:
		var dir := Vector2.from_angle(TAU * k / 5.0 + key) * Vector2(1.0, 0.55)
		var pos := at + dir * (10.0 + age * 70.0) + Vector2(0, -age * 30.0)
		var size := 60.0 + age * 110.0
		# 뒤쪽은 검은 연기로 번진다
		FxArt.draw_puff(_ci, pos + Vector2(0, -12), size * 1.15, FxArt.PUFF_BLACK, key + k, Color(0.3, 0.3, 0.32, 0.5 * fade * age))
		if not FxArt.draw_puff(_ci, pos, size, FxArt.PUFF_FIRE, key + k, Color(1, 1, 1, 0.95 * fade)):
			return false
	if age < 0.35:
		FxArt.draw_puff(_ci, at, 90.0 + age * 160.0, FxArt.PUFF_FLASH, key, Color(1, 1, 1, 1.0 - age / 0.35))
	return true


## 요구조자: 누운 모습, 상태별 색, 이름표. 업혀 있으면 대원 어깨 위에 작게
func _draw_victim(v: Victim) -> void:
	var color: Color = PlanStyle.VICTIM_COLORS[v.state]
	# 구급 이송 준비 (2026-12-10): 구급대가 빈 주 들것을 내려 밀고 오는 중이면 들것을 함께 그린다
	if v.state == Victim.State.RESCUED and not sim.ems.patients.is_empty():
		var fp := sim.ems.patient_of(v.id)
		if fp != null and fp.stage == EmsSystem.Stage.FETCHING:
			var fc := sim.units.get_crew(fp.crew_id)
			var fl := _ems_carry_layout(fc, SpriteArt.crew_set(sim.units.squads[fc.squad_id].type), sim.clock.alpha()) if fc != null else {}
			if fl.has("cot"):
				_draw_empty_cot(fl.cot)
	if v.carried_by >= 0:
		# 구급대 들것 이송 (A10): 들것 위에 누운 그림 (들것까지 함께 구웠다). 박자는 조장과 같게, 멈추면 첫 장
		var ep := sim.ems.patient_of(v.id)
		if ep != null and ep.stage == EmsSystem.Stage.CARRYING:
			var ec := sim.units.get_crew(v.carried_by)
			var el := _ems_carry_layout(ec, SpriteArt.crew_set(sim.units.squads[ec.squad_id].type), sim.clock.alpha()) if ec != null else {}
			if not el.is_empty():
				var vart := SpriteArt.victim_set(v.label())
				var va := str(el.victim_anim)
				var walking := ec.leader.level == ec.leader.prev_level and (ec.leader.pos - ec.leader.prev_pos).length_squared() > 0.000001
				var fr := SpriteArt.frame_at(va, vart.frames(va), ec.leader.id * 0.37) if walking else 0
				vart.draw(_ci, va, int(el.k), fr, proj.to_screen(el.victim, 0.0))
				return
	if v.carried_by >= 0:
		# 옮겨지는 중 (2026-11-15): 누운 그림을 운반 배치대로 — 2인 운반은 두 사람 사이에 들려서(머리가 뒷사람 쪽),
		# 끌기는 끄는 사람 뒤 바닥에(머리가 끄는 사람 쪽). 누운 그림은 발이 그림 방향을 향한다
		var lay := _carry_layout(sim.units.get_crew(v.carried_by), sim.clock.alpha())
		var held_art := SpriteArt.victim_set(v.label()) if not lay.is_empty() else null
		var held_anim := str(lay.get("victim_anim", ""))
		if held_art != null and held_anim != "" and held_art.frames(held_anim) > 0:
			# 2인 운반(lift_v): 두 사람 사이에 들린 그림 / 끌기(drag_v): 대원 앞 바닥에 끌려가는 그림.
			# 구울 때 높이까지 들어 있다. 박자는 조장과 같게
			var c := sim.units.get_crew(v.carried_by)
			var walking := c.leader.level == c.leader.prev_level and (c.leader.pos - c.leader.prev_pos).length_squared() > 0.000001
			var fr := SpriteArt.frame_at(held_anim, held_art.frames(held_anim), c.leader.id * 0.37) if walking else 0
			held_art.draw(_ci, held_anim, int(lay.get("victim_dir", lay.k)), fr, proj.to_screen(lay.victim, 0.0))
			return
		if held_art != null and held_art.frames("down_up") > 0:
			var spot: Vector2 = lay.victim
			_contact_shadow(proj.to_screen(spot, 0.0), 14, 5, 0.25)
			var feet_dir := int(lay.k) if str(lay.mode) == "lift" else posmod(int(lay.k) + 4, 8)
			held_art.draw(_ci, "down_up", feet_dir, 0, proj.to_screen(spot, float(lay.victim_h)))
			return
		var at := proj.to_screen(v.pos, 1.5)
		_ci.draw_colored_polygon(_ellipse(at, 12, 4), color)
		return
	if v.state == Victim.State.RESCUED:
		var p := sim.ems.patient_of(v.id)
		if p == null or not sim.ems.on_scene(p):
			return
		var tag: Color = sim.ems.shown_color(p)
		var at := proj.to_screen(v.pos, 0.05)
		# 응급처치 중 (A9): 구급대원 둘 사이에 반듯이 누운 그림 — 구울 때 자리·방향 그대로, 박자는 조장과 같게
		var ac := sim.units.get_crew(p.crew_id) if p.crew_id >= 0 else null
		var aart := SpriteArt.crew_set(sim.units.squads[ac.squad_id].type) if ac != null else null
		var al := _aid_layout(ac, aart, sim.clock.alpha()) if aart != null else {}
		var vart := SpriteArt.victim_set(v.label()) if not al.is_empty() else null
		if vart != null:
			var fr := SpriteArt.frame_at("aid_v", vart.frames("aid_v"), ac.leader.id * 0.37)
			vart.draw(_ci, "aid_v", int(al.k), fr, proj.to_screen(al.victim, 0.0))
		elif not _draw_victim_sprite(v, at):
			_ci.draw_colored_polygon(_ellipse(at + Vector2(0, -3), 13, 5), color)
		_ci.draw_circle(at + Vector2(12, -5), 5.0, tag)
		_ci.draw_string(PlanStyle.font(), at + Vector2(-70, -14), "%s · %s · %s" % [v.label(), sim.ems.shown_name(p), str(sim.ems.flow(v).step)], HORIZONTAL_ALIGNMENT_CENTER, 140, 12, tag.lightened(0.3))
		return
	var feet := proj.to_screen(v.pos, 0.05)
	_contact_shadow(feet, 15, 6, 0.35)
	if not _draw_victim_sprite(v, feet):
		_ci.draw_colored_polygon(_ellipse(feet + Vector2(0, -3), 13, 5), color)
		_ci.draw_circle(feet + Vector2(12, -5), 5.0, color.lightened(0.3))
	_ci.draw_string(PlanStyle.font(), feet + Vector2(-50, -14), "%s · %s" % [v.label(), v.state_name()], HORIZONTAL_ALIGNMENT_CENTER, 100, 12, color.lightened(0.4))


## 구운 그림으로 요구조자 (P15): 의식 있음 = 서 있음(대피 중이면 걷기), 그 밖 = 누움. 사망은 어둡게
func _draw_victim_sprite(v: Victim, feet: Vector2) -> bool:
	# 요구조자는 맨살이 드러나 대원(방화복)보다 밝게 (열화상, 2026-12-09)
	var keep_heat := SpriteArt.thermal_heat
	if thermal:
		SpriteArt.thermal_heat = THERMAL_VICTIM_HEAT
	var drawn := _draw_victim_sprite_art(v, feet)
	SpriteArt.thermal_heat = keep_heat
	return drawn


func _draw_victim_sprite_art(v: Victim, feet: Vector2) -> bool:
	var art := SpriteArt.victim_set(v.label())
	if art == null:
		return false
	var pose := _victim_pose(v, art)
	if pose[0] == "wave":
		feet = proj.to_screen(_victim_draw_pos(v, "wave"), 0.05)
	return art.draw(_ci, pose[0], pose[1], pose[2], feet, pose[3])


## 바깥으로 연기가 뿜어져 나오는 창·문 (밖에서 늘 보이는 상황 판단 단서)
func _draw_smoke_plumes() -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for line in smoke_outlets(sim, level):
		var at: Vector2 = line[0]
		var strength: float = line[1]
		for k in 5:
			var f := fmod(k / 5.0 + t * 0.35, 1.0)
			var pos := proj.to_screen(at, 1.6 + f * 2.5) + Vector2(sin(t + k) * 6.0, 0)
			var r := (8.0 + f * 18.0) * (0.6 + 0.4 * strength)
			var col := Color(PlanStyle.SMOKE_PLUME, PlanStyle.SMOKE_PLUME.a * (1.0 - f) * strength)
			if not FxArt.draw_puff(_ci, pos, r * 3.2, 0, k + int(t), Color(0.55, 0.55, 0.58, col.a * 1.6)):
				_ci.draw_circle(pos, r, col)


## 연기가 바깥으로 나오는 개구부: [위치(셀 좌표), 세기 0~1] 목록
static func smoke_outlets(p_sim: SimWorld, lv: int) -> Array[Array]:
	var out: Array[Array] = []
	for o in p_sim.fire.openings:
		if o.level != lv or o.room_b != Opening.OUTSIDE or not o.is_open:
			continue
		var c := p_sim.fire.comps[o.room_a]
		if c.height - c.layer_depth >= o.top or c.soot <= 0.001:
			continue
		var center := Vector2.ZERO
		for cell in o.cells:
			center += Vector2(cell) + Vector2(0.5, 0.5)
		var density := 1.0 - clampf(p_sim.fire.visibility_m(c) / 10.0, 0.0, 1.0)
		out.append([center / o.cells.size(), clampf(0.3 + density, 0.0, 1.0)])
	return out


# --- 정보 안개 도우미 ---

func _fog_alpha(x: int, y: int) -> float:
	var p := sim.perception
	if not p.enabled or p.is_visible(level, x, y):
		return 0.0
	return FOG_SEEN_ALPHA if p.is_seen(level, x, y) else FOG_UNKNOWN_ALPHA


## 그을음(탄 자리): 보이는 곳은 실제, 아니면 마지막으로 본 상태
func _cell_burnt(x: int, y: int) -> bool:
	var i := sim.fire.grid.index(level, x, y)
	if sim.perception.is_visible(level, x, y):
		return sim.fire.grid.state[i] == FuelGrid.State.BURNT
	return sim.perception.is_seen(level, x, y) and sim.perception.seen_burnt[i] == 1


# --- 도형 도우미 ---

func _tile(x: float, y: float, h: float) -> PackedVector2Array:
	return PackedVector2Array([
		proj.to_screen(Vector2(x, y), h), proj.to_screen(Vector2(x + 1, y), h),
		proj.to_screen(Vector2(x + 1, y + 1), h), proj.to_screen(Vector2(x, y + 1), h),
	])


## 셀 하나 크기의 상자. 보는 쪽 두 옆면(남·동)과 윗면을 그린다.
func _block(x: int, y: int, h0: float, h1: float, color: Color, top_color := Color(0, 0, 0, 0)) -> void:
	if h1 <= h0:
		return
	_box(Vector2(x, y), Vector2(x + 1, y + 1), h0, h1, color, color, top_color)


## 면은 모두 볼록 사각형이라 다각형 분할(draw_colored_polygon)이 필요 없다: draw_primitive로 바로 그린다.
## 높이는 화면에서 위로 PX_PER_M씩 올라가므로 바닥 모서리 4개만 변환하고 높이는 더한다.
func _box(p0: Vector2, p1: Vector2, h0: float, h1: float, color: Color, side_color: Color, top_color := Color(0, 0, 0, 0)) -> void:
	var nw := proj.to_screen(p0)
	var ne := proj.to_screen(Vector2(p1.x, p0.y))
	var se := proj.to_screen(p1)
	var sw := proj.to_screen(Vector2(p0.x, p1.y))
	var lo := Vector2(0, -h0 * IsoProjection.PX_PER_M)
	var hi := Vector2(0, -h1 * IsoProjection.PX_PER_M)
	_side_faces(nw, ne, se, sw, lo, hi, side_color, true, true, true, true)
	_quad(nw + hi, ne + hi, se + hi, sw + hi, top_color if top_color.a > 0.0 else color)


## 상자의 옆면 중 보는 쪽 두 면 (외부 화면 돌리기, 2026-12-11). 면마다 그려도 되는가(이웃과 이어지면 끝면을 빼는 등)를 받는다.
## a0 >= 0 이면 아래 a0 → 위 a1 투명도로 (실내 벽)
func _side_faces(nw: Vector2, ne: Vector2, se: Vector2, sw: Vector2, lo: Vector2, hi: Vector2, color: Color,
		n_ok: bool, e_ok: bool, s_ok: bool, w_ok: bool, a0 := -1.0, a1 := -1.0) -> void:
	var faces := [[Vector2(0, 1), sw, se, s_ok], [Vector2(1, 0), ne, se, e_ok], [Vector2(0, -1), nw, ne, n_ok], [Vector2(-1, 0), nw, sw, w_ok]]
	for f: Array in faces:
		if not f[3] or not proj.front(f[0]):
			continue
		var v := proj.view_vec(f[0])
		var c := color.darkened(SOUTH_SHADE if v.y > 0.5 else EAST_SHADE)
		var a: Vector2 = f[1]
		var b: Vector2 = f[2]
		if a0 >= 0.0:
			_quad_grad(a + lo, b + lo, b + hi, a + hi, Color(c, a0), Color(c, a1))
		else:
			_quad(a + lo, b + lo, b + hi, a + hi, Color(c, color.a))


## 얇은 벽 한 칸: 가로 막대(서↔동)와 세로 막대(북↔남)를 이어 그린다. 두께 = 칸 × inner_wall_thick.
## 이웃 칸으로 벽이 이어지는 쪽 끝면은 그리지 않아 이음새 줄무늬가 생기지 않는다. 그리는 순서: 북쪽 팔 → 가로 막대 → 남쪽 팔
func _thin_wall(x: int, y: int, h0: float, h1: float, color: Color, top: Color, a0 := -1.0, a1 := -1.0, cut := Vector4.ZERO) -> void:
	var b := sim.building
	var wallish := [BuildingData.Cell.WALL, BuildingData.Cell.DOOR, BuildingData.Cell.WINDOW]
	var has := func(dx: int, dy: int) -> bool: return b.in_bounds(x + dx, y + dy) and b.cell(level, x + dx, y + dy) in wallish
	var t := clampf(stack.params.inner_wall_thick, 0.05, 1.0) * 0.5
	var cx := x + 0.5
	var cy := y + 0.5
	var w: bool = has.call(-1, 0)
	var e: bool = has.call(1, 0)
	var n: bool = has.call(0, -1)
	var sth: bool = has.call(0, 1)
	# 칸 끝까지 이어 그리되 끝면(마구리)은 그릴 쪽 (2026-11-30 사용자): 옆 칸이 문(문 위 조각만 있다)이거나
	# 그리지 않는 앞 바깥벽(인형집)이면 이어질 벽이 없어 끝면이 빠진 빈 판처럼 보였다. 보이는 끝은 동·남쪽뿐
	var ends := func(dx: int, dy: int) -> bool:
		if b.cell(level, x + dx, y + dy) == BuildingData.Cell.DOOR:
			return true
		var k := stack.wall_kind(level, x + dx, y + dy, _outside())
		return k == FloorStack.Wall.OPEN or k == FloorStack.Wall.HIDDEN
	# cut = 문 옆에서 그림으로 물린 길이 (서, 동, 북, 남 — 칸). 물린 쪽은 끝면을 그린다
	var x0 := (x + cut.x) if w else cx - t
	var x1 := (x + 1 - cut.y) if e else cx + t
	var y0 := (y + cut.z) if n else cy - t
	var y1 := (y + 1 - cut.w) if sth else cy + t
	var horiz := w or e
	var n_arm := y0 < cy - t - 0.001
	var s_arm := y1 > cy + t + 0.001
	var e_end: bool = not e or cut.y > 0.0 or ends.call(1, 0)
	var s_end: bool = s_arm and (cut.w > 0.0 or ends.call(0, 1))
	if n_arm:
		_thin_box(Vector2(cx - t, y0), Vector2(cx + t, cy - t), h0, h1, color, top, false, true, a0, a1)
	if horiz:
		_thin_box(Vector2(x0, cy - t), Vector2(x1, cy + t), h0, h1, color, top, not s_arm or x1 - x0 > 2.0 * t + 0.001, e_end, a0, a1)
	else:
		# 남북 벽만: 가운데 토막 (문 옆에서 깊이 물리면 줄어든다)
		var m0 := maxf(y0, cy - t)
		var m1 := minf(y1, cy + t)
		if m1 > m0 + 0.001:
			_thin_box(Vector2(cx - t, m0), Vector2(cx + t, m1), h0, h1, color, top, not s_arm, true, a0, a1)
	if s_arm:
		_thin_box(Vector2(cx - t, cy + t), Vector2(cx + t, y1), h0, h1, color, top, s_end, true, a0, a1)
	# 실내 벽(a0 >= 0)은 윗면 테두리·끝 모서리에 어두운 선 — 두께가 또렷하게 (2026-11-30). 이어지는 쪽에는 긋지 않는다
	if a0 >= 0.0 and stack.params.inner_wall_edge_alpha > 0.0:
		_thin_wall_edges(h1, t, cx, cy, Rect2(x0, y0, x1 - x0, y1 - y0), horiz, n_arm, s_arm,
			not w or cut.x > 0.0, e_end, not n or cut.z > 0.0, not sth or s_end or cut.w > 0.0, color)


## 실내 벽 윗면의 바깥 테두리와 끝 모서리 세로선 (2026-11-30). 벽이 이어지는 쪽·막대와 팔이 만나는 곳은 긋지 않는다 —
## 칸마다 그으면 줄무늬가 생긴다. 끝 모서리 세로선은 보이는 끝면(동쪽 끝·남쪽 끝)의 남동 모서리에만.
## r = 막대 서~동(x0~x1)·팔 북~남(y0~y1) 범위, *_end = 그쪽이 끝나 끝면이 있는가
func _thin_wall_edges(h: float, t: float, cx: float, cy: float, r: Rect2, horiz: bool, n_arm: bool, s_arm: bool,
		w_end: bool, e_end: bool, n_end: bool, s_end: bool, color: Color) -> void:
	var col := Color(color.darkened(0.55), stack.params.inner_wall_edge_alpha)
	var seg := func(a: Vector2, b: Vector2) -> void: _wall_line(proj.to_screen(a, h), proj.to_screen(b, h), col)
	var post := func(p: Vector2) -> void: _wall_line(proj.to_screen(p, h), proj.to_screen(p, 0.0), col)
	var x0 := r.position.x
	var x1 := r.end.x
	var y0 := r.position.y
	var y1 := r.end.y
	if horiz:
		# 동서로 뻗은 막대: 북·남 긴 테두리 (남북 팔이 붙은 자리는 비움), 끝난 쪽만 끝 테두리
		for side: Array in [[cy - t, n_arm], [cy + t, s_arm]]:
			var yy: float = side[0]
			if side[1]:
				if cx - t > x0:
					seg.call(Vector2(x0, yy), Vector2(cx - t, yy))
				if x1 > cx + t:
					seg.call(Vector2(cx + t, yy), Vector2(x1, yy))
			else:
				seg.call(Vector2(x0, yy), Vector2(x1, yy))
		if w_end:
			seg.call(Vector2(x0, cy - t), Vector2(x0, cy + t))
		if e_end:
			seg.call(Vector2(x1, cy - t), Vector2(x1, cy + t))
			post.call(Vector2(x1, cy + t))
		# 남북 팔의 서·동 긴 테두리
		for arm: Array in [[n_arm, y0, cy - t], [s_arm, cy + t, y1]]:
			if arm[0]:
				seg.call(Vector2(cx - t, arm[1]), Vector2(cx - t, arm[2]))
				seg.call(Vector2(cx + t, arm[1]), Vector2(cx + t, arm[2]))
		if n_arm and n_end:
			seg.call(Vector2(cx - t, y0), Vector2(cx + t, y0))
		if s_arm and s_end:
			seg.call(Vector2(cx - t, y1), Vector2(cx + t, y1))
			post.call(Vector2(cx + t, y1))
		return
	# 남북으로 뻗은 벽 (또는 외톨이 기둥): 서·동 긴 테두리, 끝난 쪽만 끝 테두리
	var m0 := minf(y0, cy - t) if n_arm else maxf(y0, cy - t)
	var m1 := maxf(y1, cy + t) if s_arm else minf(y1, cy + t)
	if m1 <= m0:
		return
	seg.call(Vector2(cx - t, m0), Vector2(cx - t, m1))
	seg.call(Vector2(cx + t, m0), Vector2(cx + t, m1))
	if n_end:
		seg.call(Vector2(cx - t, m0), Vector2(cx + t, m0))
	if s_end:
		seg.call(Vector2(cx - t, m1), Vector2(cx + t, m1))
		post.call(Vector2(cx + t, m1))


## 벽 모서리 선 (1px 띠). draw_line은 벽 표시 UV가 없어 대원 둘레에서 면만 옅어지고 선만 남았다 (2026-11-30 사용자) —
## 띠를 벽 UV로 그려 면과 함께 옅어지게 한다
func _wall_line(a: Vector2, b: Vector2, col: Color) -> void:
	var d := b - a
	if d.length_squared() < 0.0001:
		return
	var o := Vector2(-d.y, d.x).normalized() * 0.5
	_ci.draw_primitive(PackedVector2Array([a - o, b - o, b + o, a + o]), PackedColorArray([col, col, col, col]), _wall_uvs())


## 실내 벽 (2026-11-12 사용자 결정 F04): 높이 h0~h1 구간을 바닥 0m 진하기 inner_wall_alpha_bottom → 천장 inner_wall_alpha_top 으로
## 높이에 따라 옅게 (문 위 조각도 같은 높이면 같은 진하기). 천장 높이에 닿으면 윗면을 흰 테두리로
func _inner_wall(x: int, y: int, h0: float, h1: float, color: Color, cut := Vector4.ZERO) -> void:
	var sp := stack.params
	var a_at := func(hm: float) -> float: return lerpf(sp.inner_wall_alpha_bottom, sp.inner_wall_alpha_top, clampf(hm / CEILING_M, 0.0, 1.0))
	# 윗면: 바깥벽처럼 벽 색 단면 (2026-11-30 — 흰 띠는 빛 반사선처럼 보여 두께가 안 보였다)
	var cap := Color(color.lightened(sp.inner_wall_cap_light), sp.inner_wall_cap_alpha) if h1 >= CEILING_M - 0.01 \
		else Color(_structure_color(skin.color("cut_face")), a_at.call(h1))
	_wall_uv = Vector2(1000.0 + x + y + 1.0, 0.0)
	_thin_wall(x, y, h0, h1, color, cap, a_at.call(h0), a_at.call(h1), cut)
	_wall_uv = Vector2.ZERO


## 상자 (_box와 같고 남·동 면을 고를 수 있다). a0·a1 >= 0 이면 옆면 진하기를 아래 a0 → 위 a1 로
func _thin_box(p0: Vector2, p1: Vector2, h0: float, h1: float, color: Color, top: Color, south: bool, east: bool, a0 := -1.0, a1 := -1.0) -> void:
	var nw := proj.to_screen(p0)
	var ne := proj.to_screen(Vector2(p1.x, p0.y))
	var se := proj.to_screen(p1)
	var sw := proj.to_screen(Vector2(p0.x, p1.y))
	var lo := Vector2(0, -h0 * IsoProjection.PX_PER_M)
	var hi := Vector2(0, -h1 * IsoProjection.PX_PER_M)
	if proj.turn == 0:
		_side_faces(nw, ne, se, sw, lo, hi, color, false, east, south, false, a0, a1)
	else:
		# 돌린 화면: 이어지는 끝면 정보는 남·동 기준이라 보이는 면을 다 그린다 (위에 이웃 토막이 덮는다)
		_side_faces(nw, ne, se, sw, lo, hi, color, true, true, true, true, a0, a1)
	_quad(nw + hi, ne + hi, se + hi, sw + hi, top if top.a > 0.0 else color)


## 없앤 앞 바깥벽 자리 (인형집, 2026-11-12): 바닥선은 얇은 실선, 벽 꼭대기선·양 끝 세로선은 반투명 점선
func _draw_open_walls() -> void:
	var a := stack.params.open_wall_alpha
	var line := Color(1, 1, 1, a)
	var dash := Color(1, 1, 1, a * 0.85)
	for run: Dictionary in _ghost_wall_runs(level):
		if not run.outer:
			continue
		var ac := Vector2i(run.a.floor())
		if stack.wall_kind(level, ac.x, ac.y, false) != FloorStack.Wall.OPEN:
			continue
		var a0 := proj.to_screen(run.a, 0.02)
		var b0 := proj.to_screen(run.b, 0.02)
		var a1 := proj.to_screen(run.a, CEILING_M)
		var b1 := proj.to_screen(run.b, CEILING_M)
		_ci.draw_line(a0, b0, line, 1.5)
		_ci.draw_dashed_line(a1, b1, dash, 1.5, 6.0)
		# 세로기둥은 건물 바깥 모서리에만 (벽이 꺾이는 곳), 굵고 진하게
		var post := Color(1, 1, 1, stack.params.corner_post_alpha)
		for end: Vector2 in [run.a, run.b]:
			if _outer_corner(Vector2i(end.floor())):
				_ci.draw_dashed_line(proj.to_screen(end, 0.02), proj.to_screen(end, CEILING_M), post, 2.5, 8.0)


## 건물 바깥 모서리 칸인가: 바깥에 닿은 벽 칸이 가로·세로 두 방향으로 꺾인다
func _outer_corner(c: Vector2i) -> bool:
	var b := sim.building
	var outer := func(p: Vector2i) -> bool:
		if not b.in_bounds(p.x, p.y) or not b.cell(level, p.x, p.y) in [BuildingData.Cell.WALL, BuildingData.Cell.DOOR, BuildingData.Cell.WINDOW]:
			return false
		for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n := p + d
			if not b.in_bounds(n.x, n.y) or b.cell(level, n.x, n.y) in BuildingData.OUTDOOR:
				return true
		return false
	var horizontal: bool = outer.call(c + Vector2i.LEFT) or outer.call(c + Vector2i.RIGHT)
	var vertical: bool = outer.call(c + Vector2i.UP) or outer.call(c + Vector2i.DOWN)
	return horizontal and vertical


## 경로·수관·급수선 (지금 층의 색 겹이나, 나누지 않을 때 바탕에서)
func _draw_route_lines(alpha: float) -> void:
	if depth == 0:
		for crew_id in selection.selected:
			_draw_path(sim.units.get_crew(crew_id).leader, alpha)
		if selection.commander_selected:
			_draw_path(sim.command.commander, alpha)
	_draw_hoses(alpha)
	if level == _first_level:
		# 연결이 끝난 급수 호스 = 물이 찬 부푼 관
		for fl: Dictionary in UnitsView.supply_flows(sim):
			_draw_supply_hose(fl.line, true)
			# 물이 흐르는 동안 급수 수관에 물결이 보내는 차·소화전 → 받는 차 쪽으로 (2026-12-22 사용자 결정)
			if float(fl.lpm) > 1.0 and not thermal:
				_draw_supply_flow(fl.line, bool(fl.forward))
		# 운전원이 연결하는 중인 호스 = 굴려 편 납작한 띠: 첫 결합한 곳에서 운전원(또는 연장이 끝났으면 다음 결합 자리)까지
		for v in sim.units.vehicles:
			var dl := _driver_layout(v)
			if not dl.is_empty() and dl.has("hose"):
				_draw_supply_hose(dl.hose, false)
			if dl.has("roll_disc"):
				_draw_hose_roll(dl.roll_disc)


## 급수 호스 (소화전·물탱크차 → 차): 진압대 호스와 같은 그림 (2026-11-26 사용자: 파란 선 대신 호스로).
## charged = 연결이 끝나 물이 찼다 (부푼 관), 아니면 운전원이 굴려 펴는 중 (납작한 띠). 열화상에서는 예전처럼 한 줄
func _draw_supply_hose(line: PackedVector2Array, charged := true) -> void:
	if line.size() < 2:
		return
	if thermal:
		var px := PackedVector2Array()
		for p in line:
			px.append(proj.to_screen(p, 0.05))
		_ci.draw_polyline(px, PlanStyle.SUPPLY_LINE, 4.0)
		return
	var to_screen := func(p: Vector2) -> Vector2: return proj.to_screen(p, 0.03)
	var up := proj.to_screen(Vector2.ZERO, 1.0) - proj.to_screen(Vector2.ZERO, 0.0)
	HoseDraw.draw_path(_ci, line, to_screen, IsoProjection.PX_PER_M, charged, up, float(HoseDraw.style().get("supply_width_scale", 1.4)))


## 급수 수관 물결: 수관 위로 밝은 물 조각들이 물 가는 쪽으로 흘러간다 (forward = 줄의 앞에서 뒤로). 값은 hose_style.json supply_flow
func _draw_supply_flow(line: PackedVector2Array, forward: bool) -> void:
	if line.size() < 2:
		return
	var st: Dictionary = HoseDraw.style().get("supply_flow", {}).get("value", {})
	var cell := sim.building.cell_size_m
	var gap := float(st.get("gap_m", 1.2)) / cell
	var dash := float(st.get("dash_m", 0.4)) / cell
	var speed := float(st.get("speed_mps", 1.6)) / cell
	var lift := float(st.get("height_m", 0.09))
	var col := Color(str(st.get("color", "#bfe8ff")))
	col.a = float(st.get("alpha", 0.75))
	var w := float(st.get("width_m", 0.05)) * IsoProjection.PX_PER_M
	var pts := line if forward else line.duplicate()
	if not forward:
		pts.reverse()
	var total := VentSystem.route_length(pts)
	var t := Time.get_ticks_msec() / 1000.0
	var d := fposmod(t * speed, gap)
	while d < total:
		var a := VentSystem.route_at(pts, d)
		var b := VentSystem.route_at(pts, minf(total, d + dash))
		_ci.draw_line(proj.to_screen(a, lift), proj.to_screen(b, lift), col, w)
		d += gap


## 굴러가는 호스 뭉치 (2026-12-10 사용자 결정): 세워진 원반이 호스 길을 따라 구르며 작아진다 (풀린 만큼).
## 원반 면 = 구르는 방향과 위쪽이 이루는 면 → 화면에서는 [구르는 방향 화면 벡터, 위 화면 벡터]로 그린 타원
func _draw_hose_roll(d: Dictionary) -> void:
	if thermal:
		return
	var st := HoseDraw.style()
	var cfg: Dictionary = SpriteArt.config().get("driver_timing", {})
	var r_m := float(cfg.get("roll_radius_m", 0.28)) * sqrt(0.25 + 0.75 * float(d.left))
	var cell := sim.building.cell_size_m
	var pos: Vector2 = d.pos
	var dir: Vector2 = d.dir
	var c := proj.to_screen(pos, r_m)
	var u := proj.to_screen(pos + dir * (r_m / cell), r_m) - c
	var up := proj.to_screen(pos, r_m * 2.0) - c
	var body := Color(str(st.get("flat_color", "#cfc5a8")))
	var edge := Color(str(st.get("flat_edge_color", "#7d7455")))
	_contact_shadow(proj.to_screen(pos, 0.0), maxf(6.0, absf(u.x) + 4.0), 3, 0.3)
	var pts := PackedVector2Array()
	var inner := PackedVector2Array()
	for i in 20:
		var a := TAU * i / 20.0
		pts.append(c + u * cos(a) + up * sin(a))
		inner.append(c + (u * cos(a) + up * sin(a)) * 0.32)
	_ci.draw_colored_polygon(pts, body)
	pts.append(pts[0])
	_ci.draw_polyline(pts, edge, 1.5, true)
	# 감긴 결: 동심 고리 둘 + 구른 만큼 도는 살 하나
	for ring: float in [0.72, 0.5]:
		var rp := PackedVector2Array()
		for i in 21:
			var a := TAU * i / 20.0
			rp.append(c + (u * cos(a) + up * sin(a)) * ring)
		_ci.draw_polyline(rp, Color(edge, 0.6), 1.0, true)
	_ci.draw_colored_polygon(inner, edge)
	var turn := float(d.turned_m) / maxf(0.05, r_m)
	_ci.draw_line(c + (u * cos(turn) + up * sin(turn)) * 0.32, c + (u * cos(turn) + up * sin(turn)) * 0.95, Color(edge, 0.8), 1.5, true)


## 색 겹 (ghost_mode 4, 2026-11-12 사용자 결정 — 정적인 것은 무채색, 움직이는 것만 색):
## 바탕(바닥·벽·가구)은 색을 뺀 같은 층 노드가 그리고, 여기서는 구역·경로·수관·차량·불꽃·사람·연기만 원래 색으로
## 연기 판을 다시 그릴 때인가 (색 겹의 _process 에서 매 프레임): 보는 층·열화상·화면 방향이 바뀌면 바로,
## 아니면 smoke_redraw_ms 가 지나고 이번 프레임에 시뮬레이션 틱이 들지 않았을 때 (두 배가 지나면 틱과 겹쳐도)
func _schedule_smoke() -> void:
	var key := [level, thermal, proj.turn, visible]
	var now := Time.get_ticks_msec()
	var tick := sim.clock.tick
	var wait := now - _smoke_ms
	var every := stack.params.smoke_redraw_ms
	if key != _smoke_key or wait >= every * 2 or (wait >= every and tick == _frame_tick):
		_smoke_key = key
		_smoke_ms = now
		_smoke_node.queue_redraw()
	_frame_tick = tick


## 연기 판 그리기 — 예전 색 겹의 _draw_smoke 그대로, 그릴 판만 연기 판
func _paint_smoke() -> void:
	if sim == null or ghost_mode != 4:
		return
	_prof_start()
	_smoky.clear()
	_smoke_op.clear()
	_smoke_hulls.clear()
	var before := _glow_spots.size()
	_ci = _smoke_node
	if not thermal:
		_draw_smoke()
	_ci = self
	_smoke_glow = _glow_spots.slice(before)
	_glow_spots.resize(before)
	if _smoke_outline:
		_smoke_outline.queue_redraw()
	_prof_mark("색 겹:연기")


## 위 판 그리기 (매 프레임): 연기 위에 와야 하는 것
func _paint_over() -> void:
	if sim == null or ghost_mode != 4:
		return
	_prof_start()
	_ci = _over_node
	_draw_over_smoke(sim.clock.alpha())
	_ci = self
	_prof_mark("색 겹:물줄기·나머지")


func _draw_over_smoke(alpha: float) -> void:
	_draw_lanterns()
	_draw_sprays(alpha)
	_draw_blasts()


func _draw_live_only() -> void:
	var alpha := sim.clock.alpha()
	_prof_start()
	_draw_vehicle_shadows(alpha)
	if level == _first_level and depth == 0:
		ZoneDraw.draw_ground(_ci, sim.zones, func(p: Vector2) -> Vector2: return proj.to_screen(p, 0.03), 14)
	_draw_route_lines(alpha)
	_prof_mark("색 겹:그림자·경로")
	for f in _fire_layout():
		_draw_fire_body(f)
	_prof_mark("색 겹:불꽃")
	# 사람·차량은 깊이(x + y) 순서로
	var items: Array = []
	for ff in sim.units.firefighters:
		if ff.level == level and not ff.aboard:
			var p := _shown_pos(ff, alpha)
			items.append([_person_depth(p, alpha), ff])
	for v in sim.rescue.victims:
		if v.discovered and v.level == level:
			var vp := _victim_shown_pos(v, alpha)
			items.append([vp.x + vp.y, v])
	var cmd := sim.command.commander
	if cmd.level == level and not cmd.aboard:
		var cp := UnitsView.display_pos(cmd, alpha)
		items.append([cp.x + cp.y, cmd])
	if level == _first_level:
		for veh in sim.units.vehicles:
			if not veh.away:
				var vp := veh.prev_pos.lerp(veh.pos, alpha)
				items.append([vp.x + vp.y, veh])
		_append_drivers(items)
	_append_fans(items, false)
	items.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for it: Array in items:
		var o: Variant = it[1]
		if o is Dictionary:
			if o.has("fan"):
				_draw_fan_body(int(o.fan))
			else:
				_draw_driver(o)
		elif o == cmd:
			_draw_commander(alpha)
		elif o is Firefighter:
			_draw_unit(o, alpha)
		elif o is Victim:
			_draw_victim(o)
		else:
			_draw_vehicle(o, alpha)
	_prof_mark("색 겹:사람·차")
	# 연기는 연기 판(_paint_smoke, 가끔), 그 위 불빛 등·물줄기·폭발은 위 판(_paint_over, 매 프레임)이 그린다
	if _over_node:
		_over_node.queue_redraw()
	else:
		_draw_over_smoke(alpha)
	# 연기 판에서 나온 불빛 번짐 자리는 다시 그릴 때까지 그대로 쓴다
	_glow_spots.append_array(_smoke_glow)
	if _glow:
		_glow.z_as_relative = true
		_glow.z_index = 0
		_glow.spots = _glow_spots if not thermal else []
		_glow.queue_redraw()
		_glow_spots = []


## 투명한 벽 한 칸: 이웃이 벽(벽·문·창)인 쪽 면은 그리지 않아 겹친 이음새가 보이지 않는다.
## 면은 바닥(a0) → 꼭대기(a1)로 진하기가 바뀐다. 꼭대기 윗면은 cap 진하기 (벽 경계가 또렷하게)
func _wall_piece(x: int, y: int, h0: float, h1: float, color: Color, a0: float, a1: float, cap: float) -> void:
	if h1 <= h0:
		return
	var b := sim.building
	var wallish := [BuildingData.Cell.WALL, BuildingData.Cell.DOOR, BuildingData.Cell.WINDOW]
	var nw := proj.to_screen(Vector2(x, y))
	var ne := proj.to_screen(Vector2(x + 1, y))
	var se := proj.to_screen(Vector2(x + 1, y + 1))
	var sw := proj.to_screen(Vector2(x, y + 1))
	var lo := Vector2(0, -h0 * IsoProjection.PX_PER_M)
	var hi := Vector2(0, -h1 * IsoProjection.PX_PER_M)
	if not (b.in_bounds(x, y + 1) and b.cell(level, x, y + 1) in wallish):
		var c := color.darkened(SOUTH_SHADE)
		_quad_grad(sw + lo, se + lo, se + hi, sw + hi, Color(c, a0), Color(c, a1))
	if not (b.in_bounds(x + 1, y) and b.cell(level, x + 1, y) in wallish):
		var c := color.darkened(EAST_SHADE)
		_quad_grad(ne + lo, se + lo, se + hi, ne + hi, Color(c, a0), Color(c, a1))
	if cap > 0.0:
		_quad(nw + hi, ne + hi, se + hi, sw + hi, Color(_structure_color(skin.color("cut_face")), cap))


## 아래 두 점은 bottom 색, 위 두 점은 top 색 (a, b = 아래 / c, d = 위)
func _quad_grad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, bottom: Color, top: Color) -> void:
	if _batching:
		var base := _bq_pts.size()
		_bq_pts.append_array([a, b, c, d])
		_bq_cols.append_array([bottom, bottom, top, top])
		_bq_idx.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
		return
	_ci.draw_primitive(PackedVector2Array([a, b, c, d]), PackedColorArray([bottom, bottom, top, top]), _wall_uvs())


## 벽 조각이면 네 점 모두 벽 표시 UV, 아니면 빈 배열
func _wall_uvs() -> PackedVector2Array:
	if _wall_uv == Vector2.ZERO:
		return PackedVector2Array()
	return PackedVector2Array([_wall_uv, _wall_uv, _wall_uv, _wall_uv])


func _quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, color: Color) -> void:
	if _batching:
		var base := _bq_pts.size()
		_bq_pts.append_array([a, b, c, d])
		_bq_cols.append_array([color, color, color, color])
		_bq_idx.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
		return
	_ci.draw_primitive(PackedVector2Array([a, b, c, d]), PackedColorArray([color, color, color, color]), _wall_uvs())


## 선 (묶어 그리는 중이면 모았다가 한 번에)
func _line(a: Vector2, b: Vector2, color: Color) -> void:
	if _batching:
		_bl_pts.append(a)
		_bl_pts.append(b)
		_bl_cols.append(color)
		return
	_ci.draw_line(a, b, color, 1.5)


func _flush_batch() -> void:
	_batching = false
	_flush_tex()
	if not _bq_pts.is_empty():
		RenderingServer.canvas_item_add_triangle_array(_ci.get_canvas_item(), _bq_idx, _bq_pts, _bq_cols)
	if not _bl_pts.is_empty():
		_ci.draw_multiline_colors(_bl_pts, _bl_cols, 1.5)
	_bq_pts.clear()
	_bq_cols.clear()
	_bq_idx.clear()
	_bl_pts.clear()
	_bl_cols.clear()


func _flame_shape(base: Vector2, half_w: float, tip: Vector2) -> PackedVector2Array:
	var mid_y := lerpf(base.y, tip.y, 0.45)
	return PackedVector2Array([
		base + Vector2(-half_w, 0), Vector2(base.x - half_w * 0.8, mid_y), tip,
		Vector2(base.x + half_w * 0.8, mid_y), base + Vector2(half_w, 0),
	])


## 다각형 채우기 — 넓이가 거의 0이면 건너뛴다 (작은 불꽃·관창 바로 앞 물줄기 등: 그리기 경고 'triangulation failed' 방지, 2026-11-17)
func _fill(pts: PackedVector2Array, color: Color) -> void:
	if pts.size() < 3:
		return
	var area := 0.0
	for k in pts.size():
		var a := pts[k]
		var b := pts[(k + 1) % pts.size()]
		area += a.x * b.y - b.x * a.y
	if absf(area) < 1.0:
		return
	_ci.draw_colored_polygon(pts, color)


static func _ellipse(center: Vector2, rx: float, ry: float, closed := false) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var n := 16
	for k in n + (1 if closed else 0):
		var a := TAU * k / n
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry * GROUND_RATIO))
	return pts


## 사람 모양: 발 → 엉덩이 → 어깨로 넓어지는 몸통, 반사띠, 머리(안전모). 키 약 1.75m
func _draw_figure(p: Vector2, scale: float, body: Color, helmet: Color, stripes := true) -> void:
	var feet := proj.to_screen(p, 0.0)
	var hip := proj.to_screen(p, UNIT_HIP_M * scale).y
	var shoulder := proj.to_screen(p, UNIT_BODY_M * scale).y
	var w := UNIT_HALF_W
	var poly := PackedVector2Array([
		Vector2(feet.x - UNIT_FOOT_HALF_W, feet.y), Vector2(feet.x + UNIT_FOOT_HALF_W, feet.y),
		Vector2(feet.x + w * 0.8, hip), Vector2(feet.x + w, shoulder + 3.0), Vector2(feet.x + w * 0.7, shoulder),
		Vector2(feet.x - w * 0.7, shoulder), Vector2(feet.x - w, shoulder + 3.0), Vector2(feet.x - w * 0.8, hip)])
	_ci.draw_colored_polygon(poly, body)
	# 장화·다리 사이
	_ci.draw_rect(Rect2(feet.x - UNIT_FOOT_HALF_W, feet.y - 5.0, UNIT_FOOT_HALF_W * 2.0, 5.0), body.darkened(0.55))
	_ci.draw_line(Vector2(feet.x, feet.y), Vector2(feet.x, lerpf(feet.y, hip, 0.85)), body.darkened(0.45), 1.5)
	if stripes:
		for h in [0.35, 1.05]:
			var y := proj.to_screen(p, h * scale).y
			var half := lerpf(UNIT_FOOT_HALF_W, w * 0.8, clampf(h / UNIT_HIP_M, 0.0, 1.0)) if h < UNIT_HIP_M else w * 0.85
			_ci.draw_line(Vector2(feet.x - half, y), Vector2(feet.x + half, y), REFLECTIVE, 2.5)
	poly.append(poly[0])
	_ci.draw_polyline(poly, PlanStyle.UNIT_OUTLINE, 1.0)
	var head := proj.to_screen(p, UNIT_HEAD_M * scale)
	_ci.draw_circle(head + Vector2(0, 2), UNIT_HEAD_R * 0.8, Color(0.93, 0.78, 0.65))
	_ci.draw_colored_polygon(_ellipse(head + Vector2(0, 1), UNIT_HEAD_R * 1.25, UNIT_HEAD_R * 0.3), helmet.darkened(0.15))
	_ci.draw_circle(head - Vector2(0, 2), UNIT_HEAD_R * 0.9, helmet)
	_ci.draw_arc(head - Vector2(0, 2), UNIT_HEAD_R * 0.9, PI, TAU, 10, PlanStyle.UNIT_OUTLINE, 1.0)


func _wall_height(x: int, y: int) -> float:
	# R17: 뒷벽(바깥이 북·서) 천장까지. 외부 보기는 외벽이 모두 천장까지.
	# 2026-11-11: 앞 바깥벽은 천장 높이 반투명(GLASS), 실내 벽은 허리 높이(HALF)
	match stack.wall_kind(level, x, y, _outside()):
		FloorStack.Wall.FULL, FloorStack.Wall.GLASS, FloorStack.Wall.OPEN:
			return CEILING_M
		FloorStack.Wall.CUT:
			return stack.params.wall_cut_m
		FloorStack.Wall.HALF:
			return stack.params.inner_wall_m
	return 0.0


## 잘린 벽 윗면 색 (두께가 보이는 밝은 단면 띠). 천장까지 선 벽은 몸체 색 그대로
func _cut_top(h: float) -> Color:
	if h >= CEILING_M - 0.01:
		return Color(0, 0, 0, 0)
	return _structure_color(skin.color("cut_face"))


## 바닥 칸 색 (실내 바닥·계단은 타일 종류표, 바깥은 평면도 색)
func _ground_base(t: int) -> Color:
	match t:
		BuildingData.Cell.FLOOR:
			return skin.color("floor")
		BuildingData.Cell.STAIRS:
			return skin.color("stairs")
		BuildingData.Cell.GROUND:
			return skin.color("ground", PlanStyle.CELL_COLORS[t])
		BuildingData.Cell.ROAD:
			return skin.color("road", PlanStyle.CELL_COLORS[t])
		BuildingData.Cell.SIDEWALK:
			return skin.color("sidewalk", PlanStyle.CELL_COLORS[t])
	return PlanStyle.CELL_COLORS[t]


## 위층과 이어지는 계단 칸 (위층이 함께 보일 때만)
func _ramp_cells() -> Array[Vector2i]:
	if upper_level < 0:
		return []
	var key := "%d:%d" % [level, upper_level]
	if not _ramps.has(key):
		var cells := stack.stair_links_between(level, upper_level)
		_ramps[key] = cells
		var r := Rect2i()
		for i in cells.size():
			r = Rect2i(cells[i], Vector2i.ONE) if i == 0 else r.merge(Rect2i(cells[i], Vector2i.ONE))
		_ramp_rects[key] = r
	return _ramps[key]


## 계단을 오르내리는 대원의 그림 자리 (2026-12-10 사용자: 1층에서 5층으로 순간이동 — 보이는 층에서는 계단을 오르는 모습이 보여야 한다).
## 계단 덩어리(두 층에 다 계단인 칸들 중 대원 칸과 이어진 것)는 남쪽이 낮고 북쪽이 높다 (_draw_stair_step 과 같다).
## 오를 때: 처음(걷는 거리 비율만큼) 계단참을 걸어 남쪽 끝(아래)으로, 나머지 동안 디딤판을 따라 북쪽 끝(위)까지 올라간다.
## 내릴 때: 위층에서 북쪽 끝(위)으로 걸어간 뒤 디딤판을 따라 남쪽 끝(아래)까지 내려간다. 층(ff.level)은 다 오른 뒤 바뀐다.
## {pos: 바닥 자리(칸), h: 그 층 바닥에서의 높이(m), dir: 걷는 방향} — 계단 덩어리를 못 찾으면 빈 것
func _climb_layout(ff: Firefighter) -> Dictionary:
	var up := sim.building.floor_number(ff.climb_to) > sim.building.floor_number(ff.level)
	var lower := ff.level if up else ff.climb_to
	var upper := ff.climb_to if up else ff.level
	var r := _stair_block(lower, upper, Vector2i(floori(ff.pos.x), floori(ff.pos.y)))
	if r.size == Vector2i.ZERO:
		return {}
	var rise := _stair_rise_m()
	var x := clampf(ff.pos.x, r.position.x + 0.5, r.end.x - 0.5)
	var south := Vector2(x, r.end.y - 0.25)
	var north := Vector2(x, r.position.y + 0.25)
	var t := ff.climb_progress()
	var start := ff.pos
	var foot := south if up else north
	# 계단참과 디딤판에 쓰는 시간을 걷는 거리 비율로 나눈다 (2026-12-13 — 몸이 고른 빠르기로 움직여 다리 그림과 맞게)
	var cell_m := sim.units.cell_size_m
	var land_m := start.distance_to(foot) * cell_m
	var ramp_m := Vector2(north.distance_to(south) * cell_m, rise).length()
	var landing := land_m / maxf(0.001, land_m + ramp_m)
	if t < landing:
		var q := t / landing
		var d := foot - start
		return {"pos": start.lerp(foot, q), "h": 0.0, "dir": d if d.length_squared() > 0.0001 else (Vector2.UP if up else Vector2.DOWN)}
	var u := (t - landing) / maxf(0.001, 1.0 - landing)
	if up:
		return {"pos": south.lerp(north, u), "h": rise * u, "dir": Vector2.UP}
	return {"pos": north.lerp(south, u), "h": -rise * u, "dir": Vector2.DOWN}


## 계단을 오르내리는 대원의 높이 (그 층 바닥에서, m) — 아니면 0
func _climb_h(ff: Firefighter) -> float:
	if not ff.climbing():
		return 0.0
	return float(_climb_layout(ff).get("h", 0.0))


## 층 사이 디딤판 높이 (m): 층 그림 간격과 같다 (위층 바닥에 닿게)
func _stair_rise_m() -> float:
	return stack.params.floor_height_px / IsoProjection.PX_PER_M if stack != null else FLOOR_M


## 두 층에 다 계단인 칸들 중 at 과 이어진 덩어리의 사각형 (없으면 크기 0)
func _stair_block(lower: int, upper: int, at: Vector2i) -> Rect2i:
	var key := "%d:%d:%d:%d" % [lower, upper, at.x, at.y]
	if _stair_blocks.has(key):
		return _stair_blocks[key]
	var b := sim.building
	var is_link := func(c: Vector2i) -> bool:
		return b.in_bounds(c.x, c.y) and b.cell(lower, c.x, c.y) == BuildingData.Cell.STAIRS and b.cell(upper, c.x, c.y) == BuildingData.Cell.STAIRS
	var r := Rect2i()
	if is_link.call(at):
		var seen := {at: true}
		var todo: Array[Vector2i] = [at]
		r = Rect2i(at, Vector2i.ONE)
		while not todo.is_empty():
			var c: Vector2i = todo.pop_back()
			r = r.merge(Rect2i(c, Vector2i.ONE))
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var n := c + d
				if not seen.has(n) and is_link.call(n):
					seen[n] = true
					todo.append(n)
	_stair_blocks[key] = r
	return r


## 아래층 바닥에서 위층 바닥까지 올라가는 계단 디딤판 (칸마다 두 단, 북쪽으로 올라간다 — 챌판이 보는 쪽)
func _draw_stair_step(x: int, y: int) -> void:
	var key := "%d:%d" % [level, upper_level]
	if not _ramp_rects.has(key):
		return
	var r: Rect2i = _ramp_rects[key]
	if not r.has_point(Vector2i(x, y)):
		return
	var rise := stack.params.floor_height_px / IsoProjection.PX_PER_M
	var steps := r.size.y * 2
	var color := _structure_color(skin.color("stair_step"))
	for k in 2:
		var y0 := y + k * 0.5
		var from_south := int(roundf((r.end.y - (y0 + 0.5)) / 0.5))
		var h := rise * float(from_south + 1) / float(steps)
		_box(Vector2(x, y0), Vector2(x + 1, y0 + 0.5), 0.0, h, color, color)


## 층 사이 바닥판 앞 모서리 (바깥이 빈 공중인 남·동쪽): 두께가 보이는 진회색 띠
func _draw_slab_edges() -> void:
	if not _slab_edges.has(level):
		var list: Array[Vector3i] = []
		var b := sim.building
		for y in b.height:
			for x in b.width:
				if not b.cell(level, x, y) in BuildingData.STRUCTURE:
					continue
				var bits := 0
				if b.cell(level, x, y + 1) == BuildingData.Cell.VOID:
					bits |= 1
				if b.cell(level, x + 1, y) == BuildingData.Cell.VOID:
					bits |= 2
				if bits != 0:
					list.append(Vector3i(x, y, bits))
		_slab_edges[level] = list
	var slab := _structure_color(skin.color("slab_edge"))
	var lo := Vector2(0, stack.params.slab_m * IsoProjection.PX_PER_M)
	for e: Vector3i in _slab_edges[level]:
		var se := proj.to_screen(Vector2(e.x + 1, e.y + 1))
		if e.z & 1:
			var sw := proj.to_screen(Vector2(e.x, e.y + 1))
			_quad(sw, se, se + lo, sw + lo, slab)
		if e.z & 2:
			var ne := proj.to_screen(Vector2(e.x + 1, e.y))
			_quad(ne, se, se + lo, ne + lo, slab.darkened(0.15))


## 가구마다 그림 묶음·방향·이어 붙일 조각을 정해 둔다 (P15). 앞면은 그 방 가운데를 본다
func _build_furniture_sprites(lv: int) -> void:
	var b := sim.building
	var cells := {}
	var draws := {}
	var items := b.furniture(lv)
	for n in items.size():
		var item: Dictionary = items[n]
		var art := SpriteArt.furniture_set(str(item.name))
		if art == null:
			continue
		var r: Rect2i = item.rect
		var center := Vector2(r.position) + Vector2(r.size) * 0.5
		var room := sim.fire.compartment_at(lv, floori(center.x), floori(center.y))
		var rc := Vector2(room.rect.get_center()) if room else center
		var along_x := r.size.x >= r.size.y
		var long_cells := float(maxi(r.size.x, r.size.y))
		var info := {"art": art, "rect": r}
		if art.directions == 8:
			# 차량 그림 (주차 차량): 긴 쪽 방향, 크기는 실제 길이 비율
			info.dir = 0 if along_x else 2
			var size_m: Array = art.meta.get("size_m", [long_cells * b.cell_size_m])
			info.segments = [center]
			info.size = long_cells * b.cell_size_m / float(size_m[0])
		else:
			if along_x:
				info.dir = 0 if rc.y >= center.y else 2
			else:
				info.dir = 3 if rc.x >= center.x else 1
			var nominal: Array = art.meta.get("nominal", [long_cells, 1])
			var count := maxi(1, roundi(long_cells / float(nominal[0])))
			var seg := long_cells / count
			var segs: Array[Vector2] = []
			for k in count:
				var off := -long_cells * 0.5 + seg * (k + 0.5)
				segs.append(center + (Vector2(off, 0) if along_x else Vector2(0, off)))
			info.segments = segs
			info.size = seg / float(nominal[0])
		for yy in range(r.position.y, r.end.y):
			for xx in range(r.position.x, r.end.x):
				cells[yy * b.width + xx] = n
		draws[(r.end.y - 1) * b.width + (r.end.x - 1)] = info
	_furn_cells[lv] = cells
	_furn_draw[lv] = draws


func _draw_furniture_sprite(info: Dictionary, x: int, y: int) -> void:
	var art: SpriteArt.SpriteSet = info.art
	# 다 탄 가구는 어둡게, 타는 중이면 붉게
	var grid := sim.fire.grid
	var i := grid.index(level, x, y)
	var tint := Color.WHITE
	if _cell_burnt(x, y):
		tint = Color(0.25, 0.22, 0.2)
	elif grid.state[i] == FuelGrid.State.BURNING and sim.perception.is_visible(level, x, y):
		tint = Color(0.6, 0.4, 0.3)
	for c: Vector2 in info.segments:
		art.draw(_ci, "idle", int(info.dir), 0, proj.to_screen(c, 0.0), tint, Color(0, 0, 0, 0), float(info.size))


func _furniture_height(x: int, y: int) -> float:
	var heights: PackedFloat32Array = _furniture_h[level]
	if heights[y * sim.building.width + x] <= 0.0 or _cell_burnt(x, y):
		return 0.0
	return heights[y * sim.building.width + x]


func _furniture_color(x: int, y: int) -> Color:
	var grid := sim.fire.grid
	var i := grid.index(level, x, y)
	var base := Color("a7b0ba")
	var m := grid.material_name(i)
	if m != "" and sim.fire.config.materials.has(m):
		base = Color(str(sim.fire.config.materials[m].get("color", "#a7b0ba")))
	if grid.state[i] == FuelGrid.State.BURNING and sim.perception.is_visible(level, x, y):
		base = base.lerp(Color(0.2, 0.12, 0.08), 0.6)
	return base


func _structure_color(color: Color) -> Color:
	return THERMAL_STRUCTURE if thermal else color


func _cell_temperature(x: int, y: int) -> float:
	var fire := sim.fire
	var temp := fire.config.value("ambient_temp_c")
	var c := fire.compartment_at(level, x, y)
	if c:
		temp = c.t_lower + (c.t_upper - c.t_lower) * 0.5
	var o: Opening = _opening_of.get(Vector3i(x, y, level))
	if o:
		temp = fire.comps[o.room_a].t_upper
		if o.room_b != Opening.OUTSIDE:
			temp = maxf(temp, fire.comps[o.room_b].t_upper)
	var i := fire.grid.index(level, x, y)
	if fire.grid.state[i] == FuelGrid.State.BURNING:
		temp = maxf(temp, 400.0 + 500.0 * fire.grid.hrr[i] / maxf(fire.grid.peak_kw(i), 1.0))
	return temp


# --- 도면 (R8) ---


## 방 이름을 보여도 되는가: 대원이 그 방을 봤거나 도면이 있다
func _room_known(room_id: String) -> bool:
	if not sim.perception.enabled or sim.plan.known:
		return true
	for c in sim.fire.comps:
		if c.id == room_id:
			return sim.perception.room_seen[c.index] != 0
	return true


## 관리사무소·방재실: 조를 보내 머물게 하면 도면을 얻는다 (R8)
func _draw_office(x: int, y: int) -> void:
	var oc := Color("a78bfa")
	_box(Vector2(x - 0.4, y - 0.4), Vector2(x + 1.4, y + 1.4), 0.0, 1.6, oc.darkened(0.3), oc.darkened(0.5), oc)
	var at := proj.to_screen(Vector2(x + 0.5, y + 0.5), 2.2)
	var label := str(sim.plan.office.name)
	if sim.plan.known:
		label += " — 도면 확보"
	elif sim.plan.dwell_progress() > 0.0:
		label += " — 도면 확인 중 %d%%" % roundi(sim.plan.dwell_progress() * 100.0)
	else:
		label += " (조를 보내면 도면)"
	_ci.draw_string(PlanStyle.font(), at + Vector2(-110, 0), label, HORIZONTAL_ALIGNMENT_CENTER, 220, 13, oc.lightened(0.4))


## 방수포 물줄기(펌프차 → 창)와 송풍기 표시 (R11). 지금 층의 창만 그린다
func _draw_monitors_and_fans() -> void:
	for st in sim.monitors.streams:
		var v := sim.units.get_vehicle(st.vehicle_id)
		var o: Opening = sim.fire.openings[st.opening]
		# 물이 실제로 나간 틱만 (2026-12-22 사용자: 차량 물이 떨어져도 방수포 물이 계속 나갔다)
		if v == null or o.level != level or not st.delivering:
			continue
		# 차량 방수포 물줄기 (2026-12-22 사용자: 아직 파란 선이었다): 관창과 같은 물줄기 그림, 굵고 높은 포물선 (WaterStream monitor)
		var wc := Vector2(o.cells[0]) + Vector2(0.5, 0.5)
		var pts := WaterStream.path(proj, v.pos, v.height_m + 0.6, wc, 1.2, "monitor", sim.building.cell_size_m)
		var b := pts[pts.size() - 1]
		if not thermal and FxArt.load_all():
			WaterStream.draw(_ci, pts, "monitor", IsoProjection.PX_PER_M, 0.0, st.vehicle_id + 500, Color(0.88, 0.95, 1.0, 0.95), true, FxArt.water_splash, FxArt.water_fog,
				{"flow": st.flow_fraction if st.fed_tick >= 0 else 1.0})
		else:
			_ci.draw_polyline(pts, Color(0.55, 0.8, 1.0, 0.85), 5.0, true)
		_ci.draw_string(PlanStyle.font(), b + Vector2(-40, -18), "방수포", HORIZONTAL_ALIGNMENT_CENTER, 80, 13, Color("bae6fd"))
	# 라이트라인·비상용승강기는 건물 안 — 외부 보기에서는 외관에 가려진다
	for lc: Vector3i in sim.lifeline.cells:
		if lc.z == level and not _outside():
			_ci.draw_circle(proj.to_screen(Vector2(lc.x + 0.5, lc.y + 0.5), 0.15), 3.0, Color("facc15"))
	if sim.elevator.available() and not _outside():
		# 승강로: 위층이 함께 보이면 위층 바닥까지 이어 그려 여러 층을 관통한다 (R17)
		var ec := Vector2(sim.elevator.cell) + Vector2(0.5, 0.5)
		var top := stack.params.floor_height_px / IsoProjection.PX_PER_M if upper_level >= 0 else 2.2
		var shaft := _structure_color(skin.color("shaft"))
		# 승강로가 격자에 있는 건물(승강기 문 칸)은 벽과 문으로 그리므로 기둥 상자를 세우지 않는다 (2026-12-15)
		if sim.building.lift_doors.is_empty():
			_box(ec - Vector2(0.45, 0.45), ec + Vector2(0.45, 0.45), 0.0, top, shaft, shaft.darkened(0.25), shaft.lightened(0.4))
		if depth == 0:
			_ci.draw_string(PlanStyle.font(), proj.to_screen(ec, 2.6) + Vector2(-60, 0), sim.elevator.name, HORIZONTAL_ALIGNMENT_CENTER, 120, 13, Color("e2e8f0"))
	_draw_fans()


## 송풍기 (2026-12-08 사용자 결정): 몸통은 사람·차와 같은 깊이 순서로(_draw_fan_body), 여기(색 겹 — 연기 위)는
## 가동 중 문 안으로 들어가는 바람 줄기와 이름표만
func _draw_fans() -> void:
	var vent := sim.vent
	var t := Time.get_ticks_msec() / 1000.0
	var cell := sim.building.cell_size_m
	for f: VentSystem.Fan in vent.fans:
		if f.level != level or f.state in ["fetch", "load"]:
			continue
		var at := vent.carried_pos(f)
		var placed := at.distance_to(f.center()) < 0.05
		var on := f.active()
		if on and f.exhaust and not f.forced:
			_draw_fan_wind(f, t, cell)
		var label := "송풍기 가동" if on and f.exhaust and not f.forced else ("송풍기 — 배출구 없음" if on else ("송풍기 설치 중" if placed else ""))
		if label != "":
			_ci.draw_string(PlanStyle.font(), proj.to_screen(at, 1.45) + Vector2(-70, 0), label, HORIZONTAL_ALIGNMENT_CENTER, 140, 13,
				Color("fde68a") if on and f.exhaust else Color("e2e8f0"))


## 끌리는 송풍기 자리에서 앞서 걷는 운전원 발밑까지 (칸). w = 걷는 방향 (art.json ppv_pull — 구운 그림 fan_pull 안의 송풍기 자리)
static func pull_lead(w: Vector2, cell_m: float) -> Vector2:
	var cfg: Dictionary = SpriteArt.config().get("ppv_pull", {})
	return (w * float(cfg.get("lead_m", 0.67)) + w.orthogonal() * float(cfg.get("right_m", 0.23))) / maxf(0.01, cell_m)


## 조가 안쪽 문 송풍기를 나르는 중이고 조장 그림에 끄는 동작이 있는가 (2026-12-09)
func _crew_pulls_fan(crew: Crew, art: SpriteArt.SpriteSet) -> bool:
	if crew == null or art == null or art.frames("fan_pull") <= 0 or crew.leader.incapacitated:
		return false
	var f := sim.vent.fan_of_crew(crew.id)
	return f != null and not f.outside and f.state == "carry"


## 송풍기를 끌고 가는 중인가 (그때 송풍기는 끄는 사람 그림 fan_pull 안에 있다 — 따로 그리지 않는다).
## 바깥 문 = 운전원, 안쪽 문 = 조장 (2026-12-09)
func _fan_pulled(f: VentSystem.Fan) -> bool:
	if not f.outside:
		var c := sim.units.get_crew(f.crew_id)
		return c != null and _crew_pulls_fan(c, SpriteArt.crew_set(sim.units.squads[c.squad_id].type))
	if f.state != "carry" or f.plan.is_empty():
		return false
	var prog := 1.0 - f.remain / maxf(0.1, f.total)
	var p: Array = f.plan.p
	if prog < float(p[0]) or prog >= float(p[1]):
		return false
	var dart := SpriteArt.get_set(str(SpriteArt.config().get("driver", "")))
	return dart != null and dart.frames("fan_pull") > 0


## 송풍기 몸통: 놓였으면 바닥에 문 쪽을 보고, 나르는 중이면 걷는 쪽을 보고 (날개는 가동 중에만 돈다)
func _draw_fan_body(uid: int) -> void:
	var f := sim.vent.get_fan(uid)
	if f == null or _fan_pulled(f):
		return
	var at := sim.vent.carried_pos(f)
	var placed := at.distance_to(f.center()) < 0.05
	var dir := f.dir
	if not placed and f.outside and not f.plan.is_empty():
		dir = sim.vent.carried_dir(f)
	# 구운 송풍기 그림 (2026-12-09): 바퀴로 굴러가니 들고 띄우지 않고 늘 바닥에
	if draw_fan_sprite(_ci, proj, at, dir, Color.WHITE):
		return
	var spin := Time.get_ticks_msec() / 1000.0 * 14.0 + f.uid if f.active() else f.uid * 0.7
	draw_fan(_ci, proj, at, dir, sim.building.cell_size_m, 0.0 if placed else 0.35, spin, Color("f59e0b"), 1.0)


## 가동 중인 송풍기의 바람 줄기: 송풍기에서 문을 지나 방 안으로 흘러가며 퍼진다 (문까지는 문 폭만큼 좁게)
func _draw_fan_wind(f: VentSystem.Fan, t: float, cell: float) -> void:
	var d := f.dir
	var side := d.orthogonal()
	var k := 1.0 / cell
	var door_m := 1.0 if f.outside else 0.5
	for i in 9:
		var r1 := _rand01(f.uid * 31 + i * 7)
		var r2 := _rand01(f.uid * 17 + i * 13)
		var ph := fposmod(t * 0.8 + r1, 1.0)
		var along := 0.35 + ph * 4.2
		var w := 0.35 + maxf(0.0, along - door_m) * 0.45
		var p0 := f.center() + d * along * k + side * (r2 - 0.5) * 2.0 * w * k
		var p1 := p0 + d * 0.55 * k
		var hh := 0.5 + (r1 - 0.5) * 0.45
		var a := 0.6 * sin(ph * PI)
		_ci.draw_line(proj.to_screen(p0, hh), proj.to_screen(p1, hh), Color(0.86, 0.94, 1.0, a), 2.0, true)


## 구운 송풍기 그림 (art.json ppv_fan, 2026-12-09 — 사용자 참고 그림 송풍기.jpg): 원통 가운데 아래 바닥이 at, 철망이 dir 쪽을 본다.
## 묶음이 없으면 false (그러면 아래 draw_fan 으로 그린다)
static func draw_fan_sprite(ci: CanvasItem, pj: IsoProjection, at: Vector2, dir: Vector2, modulate: Color, off := Vector2.ZERO) -> bool:
	var art := SpriteArt.get_set(str(SpriteArt.config().get("ppv_fan", "")))
	if art == null or art.frames("placed") <= 0:
		return false
	var d := dir if dir.length_squared() > 0.0001 else Vector2.DOWN
	return art.draw(ci, "placed", SpriteArt.dir8(d), 0, pj.to_screen(at, 0.0) + off, modulate)


## 구운 지상식 소화전 그림 (art.json hydrant_art, 2026-12-10 사용자 확인): 밑동 가운데 바닥이 at, 명판(앞)이 face 칸 방향을 본다.
## 묶음이 없으면 false (그러면 빨간 상자로 그린다)
static func draw_hydrant_sprite(ci: CanvasItem, pj: IsoProjection, at: Vector2, off := Vector2.ZERO) -> bool:
	var cfg: Dictionary = SpriteArt.config().get("hydrant_art", {})
	var art := SpriteArt.get_set(str(cfg.get("set", "")))
	if art == null or art.frames("placed") <= 0:
		return false
	var f: Array = cfg.get("face", [1, 1])
	return art.draw(ci, "placed", SpriteArt.dir8(Vector2(float(f[0]), float(f[1]))), 0, pj.to_screen(at, 0.0) + off)


## 송풍기 그림 (화면·지시 미리보기가 같이 쓴다): 바닥 받침 + 다리 + 바람 방향(dir)을 보는 둥근 테 + 날개 3장.
## at = 칸 좌표, lift_m = 들고 있으면 바닥에서 띄운 높이, spin = 날개 각도, rim = 테 색, alpha = 진하기, off = 화면 위치 차이
static func draw_fan(ci: CanvasItem, pj: IsoProjection, at: Vector2, dir: Vector2, cell_m: float, lift_m: float, spin: float, rim: Color,
		alpha: float, off := Vector2.ZERO) -> void:
	var d := dir.normalized() if dir.length_squared() > 0.0001 else Vector2.UP
	var side := d.orthogonal()
	var k := 1.0 / cell_m
	var r := 0.36
	var hc := lift_m + 0.5
	var dark := Color(0.13, 0.13, 0.15, 0.85 * alpha)
	var base := PackedVector2Array()
	for q: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		base.append(pj.to_screen(at + side * q.x * 0.32 * k + d * q.y * 0.24 * k, lift_m) + off)
	ci.draw_primitive(base, PackedColorArray([dark, dark, dark, dark]), PackedVector2Array())
	for sgn: float in [-1.0, 1.0]:
		ci.draw_line(pj.to_screen(at + side * sgn * 0.3 * k, lift_m) + off, pj.to_screen(at + side * sgn * 0.24 * k, hc - r * 0.5) + off,
			Color(0.22, 0.22, 0.25, alpha), 2.0)
	var c0 := pj.to_screen(at, hc) + off
	var ring := PackedVector2Array()
	for i in 20:
		var a := TAU * i / 20.0
		ring.append(pj.to_screen(at + side * cos(a) * r * k, hc + sin(a) * r) + off)
	var grille := Color(0.1, 0.1, 0.12, 0.8 * alpha)
	for i in 20:
		ci.draw_primitive(PackedVector2Array([c0, ring[i], ring[(i + 1) % 20]]), PackedColorArray([grille, grille, grille]), PackedVector2Array())
	var blade := Color(0.78, 0.8, 0.84, 0.92 * alpha)
	for b in 3:
		var a0 := spin + TAU * b / 3.0
		var tri := PackedVector2Array([c0,
			pj.to_screen(at + side * cos(a0 - 0.34) * r * 0.86 * k, hc + sin(a0 - 0.34) * r * 0.86) + off,
			pj.to_screen(at + side * cos(a0 + 0.34) * r * 0.86 * k, hc + sin(a0 + 0.34) * r * 0.86) + off])
		ci.draw_primitive(tri, PackedColorArray([blade, blade, blade]), PackedVector2Array())
	ring.append(ring[0])
	ci.draw_polyline(ring, Color(rim, alpha), 3.0, true)
	ci.draw_circle(c0, 2.5, Color(rim.darkened(0.35), alpha))


# --- 다른 층: 실루엣 (F01) ---

## 벽 줄: 이어진 벽 칸(벽·문·창)을 가로·세로 줄로 묶는다. 층마다 한 번.
## [{a: 시작(칸 가운데), b: 끝, outer: 바깥벽인가, comps: 맞닿은 방 index}]
func _ghost_wall_runs(lv: int) -> Array:
	if _ghost_walls.has(lv):
		return _ghost_walls[lv]
	var b := sim.building
	var wallish := [BuildingData.Cell.WALL, BuildingData.Cell.DOOR, BuildingData.Cell.WINDOW]
	var is_wall := func(x: int, y: int) -> bool: return b.in_bounds(x, y) and b.cell(lv, x, y) in wallish
	var runs: Array = []
	for horizontal in [true, false]:
		var outer_n: int = b.height if horizontal else b.width
		var inner_n: int = b.width if horizontal else b.height
		for o in outer_n:
			var k := 0
			while k < inner_n:
				var x: int = k if horizontal else o
				var y: int = o if horizontal else k
				if not is_wall.call(x, y):
					k += 1
					continue
				var start := k
				while k < inner_n and is_wall.call(k if horizontal else o, o if horizontal else k):
					k += 1
				var end := k - 1
				if end - start < 1:
					continue
				var cells: Array[Vector2i] = []
				for t in range(start, end + 1):
					cells.append(Vector2i(t, o) if horizontal else Vector2i(o, t))
				var outdoor := 0
				var touch: Array[int] = []
				for c in cells:
					var near_out := false
					for e: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
						var n := c + e
						if not b.in_bounds(n.x, n.y) or b.cell(lv, n.x, n.y) in BuildingData.OUTDOOR:
							near_out = true
						var comp := sim.fire.compartment_at(lv, n.x, n.y)
						if comp and not comp.index in touch:
							touch.append(comp.index)
					if near_out:
						outdoor += 1
				runs.append({"a": Vector2(cells[0]) + Vector2(0.5, 0.5), "b": Vector2(cells[-1]) + Vector2(0.5, 0.5),
					"outer": outdoor * 2 >= cells.size(), "comps": touch})
	_ghost_walls[lv] = runs
	return runs


## 다른 층 (2026-11-11 사용자 결정):
##   ghost_mode 1 = 바로 위·아래 층: 벽·바닥만 회백색 한 톤 adjacent_alpha (바깥벽 천장 높이, 확인된 실내 벽 허리 높이)
##   ghost_mode 2 = 먼 아래층: 건물 외관 덩어리 (외벽·창·지붕) — 땅에서부터 이어진 건물로 보인다
##   ghost_mode 3 = 먼 위층: 아무것도 그리지 않는다 (지금 층을 가리므로 잘라 낸다 — 인형집 단면)
## 어느 경우든 그 층의 대원은 노란 테두리, 발견한 요구조자는 빨간 테두리 (_draw_ghost_units, 지금 층 위에 비쳐 보임).
## 1층(땅)이면 바깥 땅과 차량은 그대로 그린다
func _draw_ghost() -> void:
	_update_fire_rooms()
	if level == _first_level and ghost_mode != 3:
		_draw_outdoor_ground()
		_draw_outdoor_people()
	# 다른 층은 바로 위·아래든 먼 아래층이든 평면도 선만 (2026-11-12 사용자 결정)
	if ghost_mode == 1 or ghost_mode == 2:
		_draw_adjacent()
	_draw_ghost_glow()
	if _ghost_units:
		_ghost_units.queue_redraw()


## 다른 층으로 보이는 땅(1층)의 바깥: 차량·대원·지휘관·관계인·발견한 요구조자를 원래대로 (2026-11-12 사용자 결정 —
## 바깥 땅은 어느 층을 보든 그대로 보인다). 깊이(x + y) 순서로. 위층 건물에 가려지는 자리는 테두리도 함께 (_draw_ghost_units)
func _draw_outdoor_people() -> void:
	var alpha := sim.clock.alpha()
	_draw_vehicle_shadows(alpha)
	var items: Array = []
	for v in sim.units.vehicles:
		if not v.away:
			var vp := v.prev_pos.lerp(v.pos, alpha)
			items.append([vp.x + vp.y, v])
	for ff in sim.units.firefighters:
		if ff.level == level and not ff.aboard:
			var fp := _shown_pos(ff, alpha)
			if _outdoor_at(fp):
				items.append([_person_depth(fp, alpha), ff])
	for victim in sim.rescue.victims:
		if victim.discovered and victim.level == level and _outdoor_at(victim.pos):
			var vp := _victim_shown_pos(victim, alpha)
			items.append([vp.x + vp.y, victim])
	var cmd := sim.command.commander
	if cmd.level == level and not cmd.aboard:
		var cp := UnitsView.display_pos(cmd, alpha)
		if _outdoor_at(cp):
			items.append([cp.x + cp.y, cmd])
	for w in sim.command.survey.witnesses:
		if w.present(sim.clock.tick):
			items.append([w.pos.x + w.pos.y, w])
	if level == _first_level:
		_append_drivers(items)
	_append_fans(items, true)
	items.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for it: Array in items:
		var o: Variant = it[1]
		if o is Dictionary:
			if o.has("fan"):
				_draw_fan_body(int(o.fan))
			else:
				_draw_driver(o)
		elif o == cmd:
			_draw_commander(alpha)
		elif o is Firefighter:
			_draw_unit(o, alpha)
		elif o is Victim:
			_draw_victim(o)
		elif o is Witness:
			_draw_witness(o)
		else:
			_draw_vehicle(o, alpha)


## 바깥 땅 칸인가
func _outdoor_at(p: Vector2) -> bool:
	return sim.building.cell(level, floori(p.x), floori(p.y)) in BuildingData.OUTDOOR


## 그 대원이 건물 안(바깥 땅이 아닌 칸)에 있는가 — 낮은 자세 그림은 건물 안에서만 (2026-11-30)
func _indoor_at(ff: Firefighter) -> bool:
	return not sim.building.cell(ff.level, floori(ff.pos.x), floori(ff.pos.y)) in BuildingData.OUTDOOR


## 이 층(아래로 보이는 층)의 그 자리 사람이 바로 위층 건물(바닥~천장 덩어리)에 화면에서 가려지는가
func _hidden_by_upper(p: Vector2, h: float) -> bool:
	if upper_level < 0 or depth <= 0 or depth >= ABOVE_DEPTH or stack.staggered():
		return false
	var fp: Rect2i = sim.building.footprint(upper_level)
	var shift := stack.offset_vec(depth - 1) - stack.offset_vec(depth)
	var pts := PackedVector2Array()
	for hh: float in [0.0, CEILING_M]:
		for c: Vector2 in [Vector2(fp.position), Vector2(fp.end.x, fp.position.y), Vector2(fp.end), Vector2(fp.position.x, fp.end.y)]:
			pts.append(proj.to_screen(c, hh) + shift)
	return Geometry2D.is_point_in_polygon(proj.to_screen(p, h), Geometry2D.convex_hull(pts))


## 다른 층의 불은 화면에 그리지 않는다 (2026-11-12 사용자 결정): 지금 층 바닥 위·방 위에 비쳐 이 층 불처럼 헷갈린다.
## 어느 층에 불이 있는지는 층 막대(본 불 = 빨강·주황 창)와 무전·상황판으로 안다. 지금 층이었을 때 남은 빛만 지운다
func _draw_ghost_glow() -> void:
	if _glow == null or _glow.spots.is_empty():
		return
	_glow.spots = []
	_glow.queue_redraw()


## 바깥 땅만 (건물 안 바닥 칸은 빼고)
func _draw_outdoor_ground() -> void:
	_update_ground_colors()
	if not _ghost_outdoor_idx.has(level):
		var idx := PackedInt32Array()
		var types: PackedByteArray = _ground_types[level]
		for n in types.size():
			if types[n] in BuildingData.OUTDOOR:
				var base := n * 4
				idx.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
		_ghost_outdoor_idx[level] = idx
	var oi: PackedInt32Array = _ghost_outdoor_idx[level]
	if not oi.is_empty():
		RenderingServer.canvas_item_add_triangle_array(_ci.get_canvas_item(), oi, _ground_points[level], _ground_colors)


## 다른 층 (2026-11-12 사용자 결정): 면 칠 없이 흰 점선만 — 지금 층 연기와 겹쳐 진해지지 않는다.
## 바깥벽은 바닥·천장·모서리 세로선의 3차원 점선 상자, 실내 벽은 바닥 높이 점선 (확인된 곳만)
func _draw_adjacent() -> void:
	var tone := Color(0.86, 0.87, 0.9)
	var line := Color(tone, stack.params.ghost_line_alpha)
	var dash := stack.params.ghost_dash_px
	var upper := depth >= ABOVE_DEPTH
	var bd := sim.building
	var p := sim.perception
	var plan_known := sim.command.interior.plan_known
	for run: Dictionary in _ghost_wall_runs(level):
		var outer: bool = run.outer
		var ra: Vector2 = run.a
		var rb: Vector2 = run.b
		if upper:
			# 위층: 뒷벽(북)·왼쪽 벽(서)만 지금 층 바깥벽과 같은 한 칸 두께의 반투명 상자 — 지금 층 윤곽 바깥(배경 쪽)에 놓여
			# 지금 층을 가리지 않는다. 그 밖의 벽·실내 벽은 그리지 않고 건물 바깥 윤곽 점선 한 줄로 (_draw_upper_outline)
			if not outer:
				continue
			var horizontal := is_equal_approx(ra.y, rb.y)
			var mid := Vector2i(((ra + rb) * 0.5).floor())
			var out_cell := mid + (Vector2i(0, -1) if horizontal else Vector2i(-1, 0))
			if not bd.in_bounds(out_cell.x, out_cell.y) or bd.cell(level, out_cell.x, out_cell.y) in BuildingData.OUTDOOR:
				var p0 := ra - Vector2(0.5, 0.5)
				var p1 := rb + Vector2(0.5, 0.5)
				# 왼쪽 벽의 맨 위 모서리 칸은 뒷벽 상자가 이미 그렸다 (겹쳐 진해지지 않게)
				var first := Vector2i(ra.floor())
				if not horizontal and bd.in_bounds(first.x + 1, first.y) 						and bd.cell(level, first.x + 1, first.y) in [BuildingData.Cell.WALL, BuildingData.Cell.DOOR, BuildingData.Cell.WINDOW]:
					p0.y += 1.0
				var body := Color(tone, stack.params.ghost_back_wall_alpha)
				# 벽 아래에도 바닥판 두께만큼 — 턱의 바닥판 아랫면과 벽 아랫면이 맞는다 (2026-11-12 사용자 지적)
				_box(p0, p1, -stack.params.ghost_slab_m, CEILING_M, body, body, body)
				if stub_above:
					# 안쪽 면(북벽은 남쪽 면, 서벽은 동쪽 면)을 한 층 위에 반쯤
					var fa := Vector2(p0.x, p1.y) if horizontal else Vector2(p1.x, p0.y)
					_stub_face(fa, p1, stack.upper_vec(1), 1.0,
						tone.darkened(SOUTH_SHADE if horizontal else EAST_SHADE), stack.params.ghost_back_wall_alpha, level * 7 + (0 if horizontal else 3))
			continue
		# 아래층: 바깥벽은 바닥선 + 천장선 + 양 끝 세로선의 점선, 확인된 실내 벽은 바닥 높이 점선
		var known := outer or plan_known or not p.enabled
		for ci: int in run.comps:
			if not known and p.room_seen[ci] == 1:
				known = true
		if not known:
			continue
		if outer:
			var along: Vector2 = (rb - ra).normalized() * 0.5
			ra -= along
			rb += along
		var a0 := proj.to_screen(ra, 0.02)
		var b0 := proj.to_screen(rb, 0.02)
		_ci.draw_dashed_line(a0, b0, line, 1.2, dash)
		if outer:
			var a1 := proj.to_screen(ra, CEILING_M)
			var b1 := proj.to_screen(rb, CEILING_M)
			_ci.draw_dashed_line(a1, b1, line, 1.2, dash)
			_ci.draw_dashed_line(a0, a1, line, 1.2, dash)
			_ci.draw_dashed_line(b0, b1, line, 1.2, dash)
	# 위층은 뒷벽·왼쪽 벽 상자와 바닥 턱만 — 바깥 윤곽 점선은 그리지 않는다 (2026-11-12 사용자 결정: 지금 층 위를 가로질러 복잡)
	if upper:
		_draw_upper_ledge(tone)


## 잘린 벽 한 면: 바닥선 a→b (셀 좌표)를 화면에서 lift 만큼 옮긴 곳을 밑변으로, dir(1 = 위로, -1 = 아래로) 쪽으로
## 층 높이 × stub_height_ratio(±0.15) 만큼. 밑변은 진하기 alpha, 잘린 변은 거의 투명. 한 칸 남짓마다 높이가 달라 들쭉날쭉하다
func _stub_face(a: Vector2, b: Vector2, lift: Vector2, dir: float, color: Color, alpha: float, seed: int) -> void:
	var length := a.distance_to(b)
	if length < 0.5:
		return
	var n := maxi(2, ceili(length / 1.5))
	var ratio := stack.params.stub_height_ratio
	var base := Color(color, alpha)
	var faded := Color(color, alpha * 0.08)
	var prev_p := a
	var prev_h := CEILING_M * (ratio + (_rand01(seed) - 0.5) * 0.3)
	for k in range(1, n + 1):
		var cur_p := a.lerp(b, float(k) / n)
		var cur_h := CEILING_M * (ratio + (_rand01(seed + k * 17) - 0.5) * 0.3)
		_ci.draw_polygon(PackedVector2Array([proj.to_screen(prev_p, 0.0) + lift, proj.to_screen(cur_p, 0.0) + lift,
			proj.to_screen(cur_p, cur_h * dir) + lift, proj.to_screen(prev_p, prev_h * dir) + lift]),
			PackedColorArray([base, base, faded, faded]))
		prev_p = cur_p
		prev_h = cur_h


## 보이는 맨 아래층 밑으로 층이 더 있다: 건물 앞면(남)·오른쪽 면(동) 바깥벽을 바닥 아래로 반쯤 내려 그린다
func _draw_stub_below() -> void:
	var fp: Rect2i = sim.building.footprint(level)
	var wall := _structure_color(skin.color("wall"))
	var se := Vector2(fp.end)
	_stub_face(Vector2(fp.position.x, fp.end.y), se, Vector2.ZERO, -1.0, wall.darkened(SOUTH_SHADE), 1.0, level * 11)
	_stub_face(Vector2(fp.end.x, fp.position.y), se, Vector2.ZERO, -1.0, wall.darkened(EAST_SHADE), 1.0, level * 13 + 5)


## 위층 바닥 (2026-11-12 사용자 결정): 가운데가 둥글고 불규칙하게 뚫린 바닥판 — 뒷벽(북)·왼쪽 벽(서)에 붙은 쪽만 남는다.
## 구멍 가장자리: 뒷벽 쪽은 양 끝이 두껍고 가운데가 얇은 활 모양, 두 벽이 만나는 모서리는 둥글게, 한 칸 남짓마다 들쭉날쭉(고정 난수).
## 위층은 뒤(북)로 비켜 놓여 있어 뒷벽 쪽 폭은 그 거리만큼 넓다 — 가장 두꺼운 곳이 지금 층 뒷벽 바로 위까지 (방 안은 가리지 않는다).
## 바닥판 두께(ghost_slab_m)는 구멍 가장자리를 따라 어둡고 진하게 — 두께 있는 판으로 보이게
func _draw_upper_ledge(tone: Color) -> void:
	var fp: Rect2i = sim.building.footprint(level)
	var sp := stack.params
	var cell := sim.building.cell_size_m
	var w := sp.ghost_ledge_m / cell
	if w <= 0.0 or fp.size.x < 4 or fp.size.y < 4:
		return
	var x0 := fp.position.x + 1.0
	var y0 := fp.position.y + 1.0
	var x1 := float(fp.end.x)
	var y1 := float(fp.end.y)
	w = minf(w, (x1 - x0) * 0.3)
	# 뒷벽 쪽 가장 두꺼운 폭 = 턱 폭 + 뒤로 비켜 놓은 거리
	var wn := minf(w + stack.upper_back_cells(), (y1 - y0) * 0.8)
	var jag := sp.ghost_ledge_jag_m / cell
	var bow := minf(sp.ghost_ledge_bow_m / cell, wn - w * 0.5)
	var r := minf(sp.ghost_ledge_round_m / cell, minf((x1 - x0 - w) * 0.4, (y1 - y0 - wn) * 0.6))
	# 구멍 가장자리 (동쪽 끝 → 서쪽으로 활 모양 → 둥근 모서리 → 남쪽 끝)
	var hole: Array[Vector2] = [Vector2(x1, y0 + wn)]
	var k := 0
	var xa := x0 + w + r
	var n := maxi(4, ceili((x1 - xa) / 1.2))
	for q in range(1, n):
		var u := float(q) / n
		hole.append(Vector2(lerpf(x1, xa, u), y0 + wn - bow * sin(PI * u) + (_rand01(level * 53 + k) - 0.5) * 2.0 * jag))
		k += 1
	for q in 5:
		var ang := PI * 0.5 * q / 4.0
		var rr := r + (_rand01(level * 59 + k) - 0.5) * jag
		hole.append(Vector2(x0 + w + r - sin(ang) * rr, y0 + wn + r - cos(ang) * rr))
		k += 1
	var ya := y0 + wn + r
	n = maxi(2, ceili((y1 - ya) / 1.2))
	for q in range(1, n + 1):
		var u := float(q) / n
		hole.append(Vector2(x0 + w - bow * 0.3 * sin(PI * u) + (_rand01(level * 61 + k) - 0.5) * 2.0 * jag * (0.0 if q == n else 1.0), lerpf(ya, y1, u)))
		k += 1
	# 윗면
	var a := sp.ghost_back_wall_alpha
	var top := PackedVector2Array([proj.to_screen(Vector2(x0, y0), 0.0), proj.to_screen(Vector2(x1, y0), 0.0)])
	for q in hole:
		top.append(proj.to_screen(q, 0.0))
	top.append(proj.to_screen(Vector2(x0, y1), 0.0))
	_fill(top, Color(tone.lightened(0.25), a))
	# 바닥판 두께: 보는 쪽(남·동)을 향한 변만, 윗면보다 어둡고 진하게
	var t := sp.ghost_slab_m
	var side_a := minf(1.0, a + 0.25)
	var edge: Array[Vector2] = [Vector2(x1, y0)]
	edge.append_array(hole)
	edge.append(Vector2(x0, y1))
	for q in edge.size() - 1:
		var e0 := edge[q]
		var e1 := edge[q + 1]
		var d := e1 - e0
		var out := Vector2(d.y, -d.x)
		if out.x + out.y <= 0.0:
			continue
		_quad(proj.to_screen(e0, -t), proj.to_screen(e1, -t), proj.to_screen(e1, 0.0), proj.to_screen(e0, 0.0),
			Color(tone.darkened(0.35 if absf(out.y) >= absf(out.x) else 0.5), side_a))


## 다른 층의 대원(노랑)·발견한 요구조자(빨강): 그림을 테두리 셰이더로. 그림이 없으면 동그라미 테두리
func _draw_ghost_units() -> void:
	if sim == null or not (ghost or people_outline):
		_set_badges("ghost", [])
		return
	_draw_outlines(_ghost_units, {})


## 연기에 묻힌 대원(노랑)·요구조자(빨강): 벽 너머 사람과 같은 테두리를 연기 위에 (2026-11-12 사용자 결정)
func _draw_smoke_outlines() -> void:
	_smoke_helmet_items.clear()
	if sim == null or _smoke_hulls.is_empty() or thermal:
		_set_badges("smoke", [])
		_smoke_helmets.queue_redraw()
		return
	_draw_outlines(_smoke_outline, {}, _smoke_hulls)
	_smoke_helmets.queue_redraw()


func _draw_smoke_helmets() -> void:
	for it: Array in _smoke_helmet_items:
		(it[0] as SpriteArt.SpriteSet).draw_stripe(_smoke_helmets, it[1], it[2], it[3], it[4], it[5])


## 가려진 대원 표시 방식(ViewParams.ghost_style)에 맞게 테두리 셰이더 값을 맞춘다 (바뀌었을 때만)
func _apply_ghost_style(style: String) -> void:
	if style == _ghost_style_applied or _ghost_other_mat == null:
		return
	_ghost_style_applied = style
	var p := stack.params
	for m: ShaderMaterial in [_ghost_smoke_mat, _ghost_other_mat]:
		m.set_shader_parameter("edge_strength", 1.0)
		m.set_shader_parameter("flat_tint", 0.0)
	match style:
		"silhouette", "mix":
			# 실제 그림을 반투명으로 + 출동대 색의 얇은 테두리 (다른 층은 더 옅게, 점선 없이)
			_ghost_smoke_mat.set_shader_parameter("fill", 0.6 if style == "silhouette" else 0.5)
			_ghost_smoke_mat.set_shader_parameter("thickness", 0.9)
			_ghost_other_mat.set_shader_parameter("fill", 0.35)
			_ghost_other_mat.set_shader_parameter("thickness", 0.9)
			_ghost_other_mat.set_shader_parameter("dash_px", 0.0)
		"badge_soft", "badge_flat":
			# 테두리 없이: 옅은 몸(원래 색) 또는 출동대 색 한 가지로 채운 실루엣
			_ghost_smoke_mat.set_shader_parameter("fill", 0.45 if style == "badge_soft" else 0.5)
			_ghost_smoke_mat.set_shader_parameter("edge_strength", 0.0)
			_ghost_smoke_mat.set_shader_parameter("flat_tint", 0.0 if style == "badge_soft" else 1.0)
		_:
			_ghost_smoke_mat.set_shader_parameter("fill", p.ghost_body_alpha)
			_ghost_smoke_mat.set_shader_parameter("thickness", p.ghost_outline_px)
			_ghost_other_mat.set_shader_parameter("fill", p.ghost_other_fill)
			_ghost_other_mat.set_shader_parameter("thickness", p.ghost_outline_px)
			_ghost_other_mat.set_shader_parameter("dash_px", p.ghost_dash_px)


## 머리 위 표식으로 그릴 대원 목록을 바꾸고 다시 그리게 한다 (which = "ghost" 다른 층 · "smoke" 연기 속)
func _set_badges(which: String, items: Array) -> void:
	if (_badge_items.get(which, []) as Array).is_empty() and items.is_empty():
		return
	_badge_items[which] = items
	if _badge_layer:
		_badge_layer.queue_redraw()


## 사람 테두리를 target에 그린다. rooms가 비어 있지 않으면 그 방(구획 index)에 있는 사람만,
## hulls가 비어 있지 않으면 화면에서 그 윤곽(연기 상자) 안에 몸이 든 사람만.
## 표시 방식(ghost_style): outline = 노란 테두리(지금) · silhouette = 출동대 색 실루엣 · badge = 머리 위 표식만 ·
## mix = 연기 속은 실루엣 + 표식, 다른 층은 표식만
func _draw_outlines(target: CanvasItem, rooms: Dictionary, hulls: Array[PackedVector2Array] = []) -> void:
	var alpha := sim.clock.alpha()
	var style: String = stack.params.ghost_style
	var other_floor := target == _ghost_units
	_apply_ghost_style(style)
	var badges: Array = []
	for it: Array in _outline_crew(other_floor, rooms, hulls, alpha):
		var ff: Firefighter = it[0]
		var c: Crew = it[1]
		var squad := sim.units.squads[c.squad_id]
		var crew_art := SpriteArt.crew_set(squad.type) if not thermal else null
		var feet := proj.to_screen(it[2], 0.0)
		var pose := _unit_pose(ff, c, crew_art) if crew_art else []
		var tint := GHOST_CREW
		var body := true
		if style != "outline":
			tint = Color(squad.color.lightened(0.25), 0.95)
			body = style == "silhouette" or (style in ["mix", "badge_soft", "badge_flat"] and not other_floor)
			if style != "silhouette":
				# 조원 자리 표시: 점 · 바닥 고리 · 없음(몸이 보이는 방식)
				var mark := "ring" if style == "badge_ring" else ("none" if body else "dot")
				badges.append({"ff": ff, "crew": c, "pos": it[2], "anim": str(pose[0]) if not pose.is_empty() else "idle", "mark": mark})
		if not body:
			continue
		if crew_art == null or not crew_art.draw(target, pose[0], pose[1], pose[2], feet, tint):
			target.draw_arc(feet + Vector2(0, -18), 9.0, 0.0, TAU, 16, tint, 2.0)
		elif target == _smoke_outline:
			# 셰이더 층은 헬멧 띠 색을 칠하지 못한다 — 분대 헬멧 색을 그 위에 따로
			_smoke_helmet_items.append([crew_art, pose[0], pose[1], pose[2], feet, Color(SpriteArt.helmet_color(squad.type), 0.95)])
	_set_badges("ghost" if other_floor else "smoke", badges)
	for v in sim.rescue.victims:
		if not v.discovered or v.level != level or v.carried_by >= 0:
			continue
		if not rooms.is_empty() and not _in_rooms(v.pos, rooms):
			continue
		if not hulls.is_empty() and not _in_hulls(proj.to_screen(v.pos, 0.4), hulls):
			continue
		if target == _ghost_units and _outdoor_at(v.pos) and not _hidden_by_upper(v.pos, 0.4):
			continue
		var feet := proj.to_screen(v.pos, 0.05)
		var art := SpriteArt.victim_set(v.label()) if not thermal else null
		var vpose := _victim_pose(v, art) if art else []
		if not vpose.is_empty() and vpose[0] == "wave":
			feet = proj.to_screen(_victim_draw_pos(v, "wave"), 0.05)
		if art == null or not art.draw(target, vpose[0], vpose[1], vpose[2], feet, GHOST_VICTIM):
			target.draw_arc(feet + Vector2(0, -6), 9.0, 0.0, TAU, 16, GHOST_VICTIM, 2.0)


## 이 층에 서 있는(차에 탄 사람 빼고) 대원과 그 그림 자리·자세를 그 겹(ci)에 tint 로 그린다
func _draw_person_mark(ci: CanvasItem, ff: Firefighter, c: Crew, tint: Color, alpha: float) -> void:
	var art := SpriteArt.crew_set(sim.units.squads[c.squad_id].type)
	var feet := proj.to_screen(_shown_pos(ff, alpha), _climb_h(ff))
	var pose := _unit_pose(ff, c, art) if art else []
	if art == null or not art.draw(ci, pose[0], pose[1], pose[2], feet, tint):
		ci.draw_arc(feet + Vector2(0, -18), 9.0, 0.0, TAU, 16, tint, 2.0)


## 고른 사람 발밑 노란 고리 (2026-12-13 사용자 결정 — 스타크래프트 2 선택 고리처럼 바닥에 붙은 입체감):
## 옅은 안쪽 + 아래로 내린 어두운 그림자 고리 + 노란 고리 + 뒤쪽(위) 반에 밝은 선. outer = 바깥 고리 하나 더 (팀장·지휘관)
func _select_ring(feet: Vector2, outer: bool) -> void:
	var rx := stack.params.select_ring_px
	var col := stack.params.select_color
	_ci.draw_colored_polygon(_ellipse(feet, rx, rx * 0.5), Color(col, 0.16))
	_ci.draw_polyline(_ellipse(feet + Vector2(0, 1.5), rx, rx * 0.5, true), Color(0.05, 0.05, 0.03, 0.55), 3.6, true)
	_ci.draw_polyline(_ellipse(feet, rx, rx * 0.5, true), Color(col, 0.95), 2.4, true)
	# 뒤쪽 반(화면 위쪽)에 밝은 선 — 빛을 받는 고리 윗면
	var top := PackedVector2Array()
	for i in 17:
		var a := PI + PI * i / 16.0
		top.append(feet + Vector2(cos(a) * (rx - 0.8), sin(a) * (rx * 0.5 - 0.6)))
	_ci.draw_polyline(top, Color(col.lightened(0.55), 0.9), 1.0, true)
	if outer:
		_ci.draw_polyline(_ellipse(feet + Vector2(0, 1.0), rx + 5.0, rx * 0.5 + 2.5, true), Color(0.05, 0.05, 0.03, 0.45), 2.4, true)
		_ci.draw_polyline(_ellipse(feet, rx + 5.0, rx * 0.5 + 2.5, true), Color(col, 0.8), 1.4, true)


## 고른 사람이 가려졌는가 (2026-12-13 사용자 결정: 노란 몸 외곽선은 가려졌을 때만): 차 그림 뒤 · 짙은 연기 속 · 외부 보기에서 건물 안
func _select_hidden(p: Vector2, indoor: bool) -> bool:
	if _outside() and indoor:
		return true
	var body := proj.to_screen(p, 0.9)
	if not _smoke_hulls.is_empty() and _in_hulls(body, _smoke_hulls):
		return true
	for v in sim.units.vehicles:
		if v.away or v.level != level:
			continue
		var center := v.prev_pos.lerp(v.pos, sim.clock.alpha())
		var fp := v.footprint(center)
		var depth := -INF
		var pts := PackedVector2Array()
		for q in fp:
			depth = maxf(depth, q.x + q.y)
			pts.append(proj.to_screen(q, 0.0))
			pts.append(proj.to_screen(q, v.height_m))
		if p.x + p.y < depth and Geometry2D.is_point_in_polygon(body, Geometry2D.convex_hull(pts)):
			return true
	return false


## 고른 대원의 몸 외곽선 (노랑): 같은 층에 보이는(내린) 사람 가운데 가려진 사람만 (2026-12-13). 열화상에서는 그리지 않는다
func _draw_select_marks() -> void:
	if sim == null or thermal or ghost:
		return
	_draw_witness_hover()
	if skip_live:
		return
	_draw_vehicle_marks()
	_draw_radio_marks()
	if selection.selected.is_empty() and not selection.commander_selected:
		return
	var alpha := sim.clock.alpha()
	var tint := Color(stack.params.select_color, 0.97)
	# 고른 지휘관도 대원과 같은 노란 몸 외곽선
	var cmdr := sim.command.commander
	if selection.commander_selected and cmdr != null and cmdr.level == level and not cmdr.aboard 			and _select_hidden(UnitsView.display_pos(cmdr, alpha), sim.command.interior != null and sim.command.interior.indoor(cmdr.level, cmdr.pos)):
		var cart := SpriteArt.get_set(str(SpriteArt.config().get("commander", "")))
		var cfeet := proj.to_screen(UnitsView.display_pos(cmdr, alpha), 0.0)
		var cmoving := cmdr.level == cmdr.prev_level and (cmdr.pos - cmdr.prev_pos).length_squared() > 0.000001
		var canim := "walk" if cmoving else "idle"
		if cart == null or not cart.draw(_mark_select, canim, int(_facing.get(-1, 1)), SpriteArt.frame_at(canim, cart.frames(canim)), cfeet, tint):
			_mark_select.draw_arc(cfeet + Vector2(0, -18), 9.0, 0.0, TAU, 16, tint, 2.0)
	for id in selection.selected:
		var c := sim.units.get_crew(id)
		if c == null:
			continue
		for ff in c.members():
			if ff.level == level and not ff.aboard and _select_hidden(_shown_pos(ff, alpha), _indoor_at(ff)):
				_draw_person_mark(_mark_select, ff, c, tint, alpha)


## 무전하고 있는 조: 조원 몸에 노란 테두리가 깜빡인다 (상용 게임의 '말하는 유닛' 표시)
func _draw_radio_marks() -> void:
	var c := sim.units.get_crew(radio_crew) if radio_crew >= 0 else null
	if c == null:
		return
	var alpha := sim.clock.alpha()
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * TAU * stack.params.radio_blink_hz)
	var tint := Color(stack.params.select_color, 0.55 + 0.45 * pulse)
	if c.leader.aboard:
		var v := vehicle_of_crew(sim, c)
		if v != null and not v.away and v.level == level:
			var art := SpriteArt.vehicle_set(v.type)
			var anim := _vehicle_anim(v, art)
			if art != null:
				art.draw(_mark_select, anim, SpriteArt.dir8(v.heading), SpriteArt.frame_at(anim, art.frames(anim), v.id * 0.5), proj.to_screen(v.prev_pos.lerp(v.pos, alpha), 0.0), tint)
		return
	for ff in c.members():
		if ff.level == level and not ff.aboard:
			_draw_person_mark(_mark_select, ff, c, tint, alpha)


## 조가 탄 차 (그 출동대의 첫 차 — 대원은 출동대 차에 탄다). 없으면 null
static func vehicle_of_crew(p_sim: SimWorld, c: Crew) -> Vehicle:
	var list := p_sim.units.vehicles_of_squad(c.squad_id)
	return list[0] if not list.is_empty() else null


## 아직 찾지 못한 쓰러진 대원: 마지막 무전 위치(쓰러진 방 가운데)에 빨간 깜빡이는 원 + "?" + 이름 (2026-12-22 사용자 결정 — RIT 는 여기부터 찾는다)
func _draw_lost_marks(ci: CanvasItem) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	var pulse := 0.5 + 0.5 * sin(t * TAU * 1.2)
	var red := Color("f87171")
	for ff in sim.units.firefighters:
		if not ff.incapacitated or not sim.rescue.ff_down.has(ff.id) or sim.rescue.ff_located(ff.id):
			continue
		var info: Dictionary = sim.rescue.ff_down[ff.id]
		if int(info.level) != level:
			continue
		var cell: Vector2 = (Vector2(sim.rescue._room_spot(sim.fire.comps[int(info.room)])) if int(info.room) >= 0 else Vector2(info.at)) + Vector2(0.5, 0.5)
		var at := proj.to_screen(cell, 0.05)
		ci.draw_colored_polygon(_ellipse(at, 26.0 + 6.0 * pulse, 13.0 + 3.0 * pulse), Color(red, 0.18 + 0.12 * pulse))
		ci.draw_polyline(_ellipse(at, 26.0 + 6.0 * pulse, 13.0 + 3.0 * pulse, true), Color(red, 0.85), 2.4, true)
		var top := proj.to_screen(cell, 1.6)
		ci.draw_circle(top, 13.0, Color(0.06, 0.07, 0.09, 0.9))
		ci.draw_circle(top, 11.0, red)
		ci.draw_string(PlanStyle.font(), top + Vector2(-6, 6), "?", HORIZONTAL_ALIGNMENT_CENTER, 12, 16, Color.WHITE)
		ci.draw_string(PlanStyle.font(), top + Vector2(-90, -18), "%s — 마지막 무전 위치" % ff.name, HORIZONTAL_ALIGNMENT_CENTER, 180, 12, red.lightened(0.3))


## 무전하고 있는 조원 몸이 노랗게 번쩍인다 (2026-12-22 사용자: 테두리만으로는 깜빡이는 줄 모른다) — 노란빛을 입힌 몸 그림을 맨 위에 겹친다
## (연기·차 뒤에서도 보인다). 차에 탄 조는 차 테두리가 맡는다
func _draw_radio_body(ci: CanvasItem) -> void:
	var c := sim.units.get_crew(radio_crew) if radio_crew >= 0 else null
	if c == null or c.leader.aboard:
		return
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * TAU * stack.params.radio_blink_hz)
	var glow := Color(stack.params.select_color.lightened(0.35), stack.params.radio_body_alpha * pulse)
	if glow.a < 0.02:
		return
	var alpha := sim.clock.alpha()
	for ff in c.members():
		if ff.level == level and not ff.aboard:
			_draw_person_mark(ci, ff, c, glow, alpha)


## 무전기 아이콘 (조장 머리 위): 노란 원 + 무전기 몸통·안테나·소리 선, 깜빡임
func _draw_radio_icon(ci: CanvasItem) -> void:
	var c := sim.units.get_crew(radio_crew) if radio_crew >= 0 else null
	if c == null:
		return
	var at := Vector2.ZERO
	if c.leader.aboard:
		var v := vehicle_of_crew(sim, c)
		if v == null or v.away or v.level != level:
			return
		at = proj.to_screen(v.prev_pos.lerp(v.pos, sim.clock.alpha()), v.height_m + 1.4)
	elif c.leader.level == level:
		at = proj.to_screen(_shown_pos(c.leader, sim.clock.alpha()), 3.6)
	else:
		return
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * TAU * stack.params.radio_blink_hz)
	var col := stack.params.select_color
	var dark := Color(0.06, 0.07, 0.09, 0.92)
	ci.draw_colored_polygon(PackedVector2Array([at + Vector2(-7, 15), at + Vector2(7, 15), at + Vector2(0, 26)]), dark)
	ci.draw_circle(at, 19.0 + 2.0 * pulse, dark)
	ci.draw_circle(at, 16.5 + 2.0 * pulse, Color(col, 0.8 + 0.2 * pulse))
	# 무전기: 몸통 + 안테나 + 화면 + 소리 선 두 줄
	var ink := Color(0.08, 0.09, 0.11)
	ci.draw_rect(Rect2(at + Vector2(-7, -6), Vector2(10, 15)), ink)
	ci.draw_line(at + Vector2(1, -6), at + Vector2(1, -13), ink, 2.4)
	ci.draw_rect(Rect2(at + Vector2(-5, -4), Vector2(6, 4)), Color(col, 0.9))
	for k in 2:
		var r := 6.0 + k * 4.0
		ci.draw_arc(at + Vector2(3, 1), r, -0.7, 0.7, 8, Color(ink, 0.45 + 0.55 * pulse), 2.0)


## 고른 차량: 차 그림 전체 외곽선 + 그 차 운전원 몸 외곽선 (노랑 — 스타크래프트 선택 테두리).
## 마우스가 올라간 운전원도 노란 외곽선 (누르면 그 차를 고른다 — 2026-12-10 사용자 결정)
func _draw_vehicle_marks() -> void:
	var hover: int = selection.hovered_driver() if selection.has_method("hovered_driver") else -1
	if selection.selected_vehicles.is_empty() and hover < 0:
		return
	var alpha := sim.clock.alpha()
	var tint := Color(stack.params.select_color, 0.97)
	for v in sim.units.vehicles:
		if v.away or v.level != level:
			continue
		var picked := v.id in selection.selected_vehicles
		if not picked and v.id != hover:
			continue
		if picked:
			var center := v.prev_pos.lerp(v.pos, alpha)
			var art := SpriteArt.vehicle_set(v.type)
			var anim := _vehicle_anim(v, art)
			if art != null:
				art.draw(_mark_select, anim, SpriteArt.dir8(v.heading), SpriteArt.frame_at(anim, art.frames(anim), v.id * 0.5), proj.to_screen(center, 0.0), tint)
		var dp := _driver_pose(v)
		# 고른 차의 운전원은 발밑 고리 — 몸 외곽선은 차·연기에 가렸을 때만. 마우스 올림은 외곽선 그대로
		if not dp.is_empty() and (not picked or v.id == hover or _select_hidden(dp.pos, false)):
			var t := tint
			if not picked:
				t.a = 0.97 * (0.75 + 0.25 * sin(Time.get_ticks_msec() / 1000.0 * 4.0))
			dp.art.draw(_mark_select, dp.anim, dp.k, dp.frame, dp.feet, t)


## 마우스가 올라간 관계인: 몸 둘레 노란 외곽선 (2026-12-10 사용자: 노란 원통 대신 캐릭터 외곽 표시 — 스타크래프트 마우스 올림 테두리).
## 관계인은 흑백 바탕 층(skip_live)에도 그려지므로 이 층에 관계인이 그려질 때면 여기서도 그린다
func _draw_witness_hover() -> void:
	if selection == null or level != _first_level or not selection.has_method("hovered_witness"):
		return
	var w: int = selection.hovered_witness()
	if w < 0 or w >= sim.command.survey.witnesses.size():
		return
	var wt: Witness = sim.command.survey.witnesses[w]
	var art := _witness_art(wt)
	var feet := proj.to_screen(wt.pos, 0.0)
	var pulse := 0.75 + 0.25 * sin(Time.get_ticks_msec() / 1000.0 * 4.0)
	var tint := Color(stack.params.select_color, 0.97 * pulse)
	if art == null or not art.draw(_mark_select, "idle", 1, SpriteArt.frame_at("idle", art.frames("idle"), 0.5), feet, tint):
		_mark_select.draw_arc(feet + Vector2(0, -18), 9.0, 0.0, TAU, 16, tint, 2.0)


## 관계인 그림: 진술 장면 초상(portrait)과 같은 종류의 시민 그림 (2026-12-11 NPC 4종)
func _witness_art(w: Witness) -> SpriteArt.SpriteSet:
	return SpriteArt.witness_set(w.portrait, w.name)


## 차량에 가려진 대원: 차 그림이 덮는 화면 영역(차 바닥 ~ 지붕 상자) 안에 몸이 들고, 차가 그 사람보다 앞(화면 아래쪽 깊이)에 있으면
## 출동대 색 외곽선과 옅은 몸으로 덧그린다 — 스타크래프트2·CoH 의 가린 유닛 실루엣. 고른 대원은 노란 외곽선이 이미 있어 뺀다
func _draw_occluded_marks() -> void:
	if sim == null or thermal or ghost or skip_live:
		return
	var alpha := sim.clock.alpha()
	var hulls: Array = []
	for v in sim.units.vehicles:
		if v.away or v.level != level:
			continue
		var center := v.prev_pos.lerp(v.pos, alpha)
		var fp := v.footprint(center)
		var pts := PackedVector2Array()
		for q in fp:
			pts.append(proj.to_screen(q, 0.0))
			pts.append(proj.to_screen(q, v.height_m))
		var hull := Geometry2D.convex_hull(pts)
		var depth := -INF
		for q in fp:
			depth = maxf(depth, q.x + q.y)
		hulls.append([hull, depth])
	if hulls.is_empty():
		return
	# 운전원 (2026-12-10 사용자: 차에 가려지면 테두리가 없었다). 고른 차의 운전원은 노란 외곽선이 이미 있다
	for v in sim.units.vehicles:
		if v.away or v.level != level or v.id in selection.selected_vehicles:
			continue
		var dp := _driver_pose(v)
		if dp.is_empty():
			continue
		var p: Vector2 = dp.pos
		var body := proj.to_screen(p, 0.9)
		for h: Array in hulls:
			if p.x + p.y < float(h[1]) and Geometry2D.is_point_in_polygon(body, h[0]):
				dp.art.draw(_mark_occluded, dp.anim, dp.k, dp.frame, dp.feet, Color(sim.units.squads[v.squad_id].color.lightened(0.3), 0.9))
				break
	for c in sim.units.crews:
		if c.id in selection.selected:
			continue
		var sq := sim.units.squads[c.squad_id]
		var tint := Color(sq.color.lightened(0.3), 0.9)
		for ff in c.members():
			if ff.level != level or ff.aboard or ff.incapacitated:
				continue
			var p := _shown_pos(ff, alpha)
			var body := proj.to_screen(p, 0.9)
			for h: Array in hulls:
				# 차 바닥의 가장 앞(x + y 가 큰) 모서리보다 사람이 뒤에 있고, 몸 가운데가 차 그림 안
				if p.x + p.y < float(h[1]) and Geometry2D.is_point_in_polygon(body, h[0]):
					_draw_person_mark(_mark_occluded, ff, c, tint, alpha)
					break


## 가려진 대원의 머리 위 표식 (ghost_style badge·mix): 조장 머리 위에 출동대 색 원 + 하는 일 그림 + 공기 잔량,
## 다른 조원은 발밑에 작은 점. 무엇을 하는지는 자세가 아니라 표식으로 읽는다 (프로스트펑크·EMERGENCY 방식)
func _draw_badges() -> void:
	if sim == null:
		return
	var ci := _badge_layer
	if not thermal and not ghost and not skip_live:
		_draw_radio_body(ci)
		_draw_lost_marks(ci)
		_draw_radio_icon(ci)
	for which: String in _badge_items:
		for it: Dictionary in _badge_items[which]:
			var ff: Firefighter = it.ff
			var c: Crew = it.crew
			var col: Color = sim.units.squads[c.squad_id].color
			var pos: Vector2 = it.pos
			var feet := proj.to_screen(pos, 0.0)
			# 발밑 자리 표시 (조장·조원 같게): 점 또는 바닥 고리 (몸이 보이는 방식에서는 없음)
			match str(it.get("mark", "dot")):
				"dot":
					ci.draw_circle(feet, 4.5, Color(0.06, 0.07, 0.09, 0.85))
					ci.draw_circle(feet, 3.2, col)
				"ring":
					ci.draw_polyline(_ellipse(feet, 13, 6.5, true), Color(0.06, 0.07, 0.09, 0.8), 4.0)
					ci.draw_polyline(_ellipse(feet, 13, 6.5, true), col, 2.2)
			if ff != c.leader:
				continue
			var at := proj.to_screen(pos, 2.3)
			ci.draw_colored_polygon(PackedVector2Array([at + Vector2(-6, 9), at + Vector2(6, 9), at + Vector2(0, 19)]), Color(0.06, 0.07, 0.09, 0.9))
			ci.draw_circle(at, 13.5, Color(0.06, 0.07, 0.09, 0.9))
			ci.draw_circle(at, 11.5, col)
			_badge_icon(ci, at, _badge_kind(str(it.anim)), Color.WHITE if col.get_luminance() < 0.6 else Color(0.08, 0.09, 0.11))
			# 공기 잔량 — 고른 조이거나 경고 아래일 때만 (2026-12-07)
			var f := ff.air_ratio()
			if not (c.id in selection.selected or f <= SidePanelStyle.get_default().air_warn):
				continue
			var bar := Rect2(at.x - 12.0, at.y - 21.0, 24.0, 4.0)
			ci.draw_rect(bar.grow(1.0), Color(0.06, 0.07, 0.09, 0.9))
			ci.draw_rect(Rect2(bar.position, Vector2(bar.size.x * f, bar.size.y)), PlanStyle.AIR_LOW if f < 0.18 else PlanStyle.AIR_OK)


## 자세 이름 → 표식 그림 종류
static func _badge_kind(anim: String) -> String:
	if anim.begins_with("spray") or anim.begins_with("ovh"):
		return "water"
	if anim.begins_with("search"):
		return "search"
	if anim.begins_with("door") or anim.begins_with("force") or anim.begins_with("window"):
		return "door"
	if anim.begins_with("lift") or anim.begins_with("drag") or anim.begins_with("carry") or anim.begins_with("aid") or anim.begins_with("cot") or anim.begins_with("scoop"):
		return "rescue"
	if anim.contains("walk") or anim.begins_with("hose"):
		return "move"
	return "wait"


## 표식 안의 작은 그림 (지름 14px 안): 물방울 · 돋보기 · 문 · 십자 · 화살표 · 멈춤
static func _badge_icon(ci: CanvasItem, at: Vector2, kind: String, col: Color) -> void:
	match kind:
		"water":
			ci.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -8), at + Vector2(5, 0), at + Vector2(4, 4), at + Vector2(0, 6.5),
				at + Vector2(-4, 4), at + Vector2(-5, 0)]), col)
		"search":
			ci.draw_arc(at + Vector2(-1.5, -1.5), 4.5, 0.0, TAU, 20, col, 2.2)
			ci.draw_line(at + Vector2(2, 2), at + Vector2(6.5, 6.5), col, 2.6)
		"door":
			ci.draw_rect(Rect2(at + Vector2(-4.5, -7), Vector2(9, 14)), col, false, 2.0)
			ci.draw_circle(at + Vector2(2, 0.5), 1.4, col)
		"rescue":
			ci.draw_rect(Rect2(at + Vector2(-2, -7), Vector2(4, 14)), col)
			ci.draw_rect(Rect2(at + Vector2(-7, -2), Vector2(14, 4)), col)
		"move":
			for dx: float in [-4.0, 1.5]:
				ci.draw_polyline(PackedVector2Array([at + Vector2(dx, -5), at + Vector2(dx + 4.5, 0), at + Vector2(dx, 5)]), col, 2.2)
		_:
			ci.draw_rect(Rect2(at + Vector2(-5, -6), Vector2(3.5, 12)), col)
			ci.draw_rect(Rect2(at + Vector2(1.5, -6), Vector2(3.5, 12)), col)


## 테두리로 그릴 이 층 대원 [[대원, 조, 그리는 자리(칸 좌표)], ...]. other_floor = 다른 층 사람 테두리(_ghost_units)인가.
## 자리는 몸을 그리는 자리(_shown_pos)다 — 연기에 덮였는지도 그 자리로 본다 (2026-11-24 사용자: 문 개방·방수 때 대원이 사라지고
## 선택 원만 남았다 — 실제 자리로 판정하고 그려서, 문 앞 방수태세·문 여는 자리·방수 줄처럼 배치 자리에 선 대원은
## 몸이 연기에 묻혀도 테두리가 딴 곳에 뜨거나 아예 없었다)
func _outline_crew(other_floor: bool, rooms: Dictionary, hulls: Array[PackedVector2Array], alpha: float) -> Array:
	var out: Array = []
	for c in sim.units.crews:
		for ff in c.members():
			if ff.level != level or ff.aboard:
				continue
			var p := _shown_pos(ff, alpha)
			if not rooms.is_empty() and not _in_rooms(p, rooms):
				continue
			if not hulls.is_empty() and not _in_hulls(proj.to_screen(p, 1.0), hulls):
				continue
			if other_floor and _outdoor_at(p) and not _hidden_by_upper(p, 1.0):
				continue
			out.append([ff, c, p])
	return out


## 화면 점이 윤곽들 중 하나 안인가
func _in_hulls(at: Vector2, hulls: Array[PackedVector2Array]) -> bool:
	for hull in hulls:
		if Geometry2D.is_point_in_polygon(at, hull):
			return true
	return false


## 그 자리(칸 좌표)가 rooms(구획 index 모음) 안인가
func _in_rooms(p: Vector2, rooms: Dictionary) -> bool:
	var comp := sim.fire.compartment_at(level, int(p.x), int(p.y))
	return comp != null and rooms.has(comp.index)
