# 프로그램 구성 (모듈 지도)

> 이 문서는 `python tools/make_architecture.py` 가 코드에서 만든다 — 직접 고치지 말고 `tools/modules.json`(모듈 나누기)을 고친 뒤 다시 실행한다.
> 그림으로 보기: `docs/architecture.html` 을 브라우저로 연다 (상자를 누르면 파일·데이터·테스트가 나온다).

## 모듈별로 수정 시키는 법

- 지시 앞에 모듈 번호를 붙인다. 예: **"M3 방수: 펄싱 물 양을 줄여줘"**, **"S2 튜토리얼 안내판을 왼쪽으로"**.
- Claude 는 그 모듈의 파일·데이터만 먼저 읽고, 그 모듈의 테스트로 확인한다: `powershell -ExecutionPolicy Bypass -File tools/test_quick.ps1 -Module M3`
- 고친 것이 다른 모듈에 닿으면(아래 '쓰는 모듈'·'쓰이는 곳') 그 모듈 테스트도 같이 돌린다.

## 그림

화살표 = 왼쪽 모듈이 오른쪽 모듈을 쓴다 (숫자 = 참조하는 파일 쌍 수, 2 이상만). 큰 흐름은 위에서 아래로(화면 → 지휘 → 시뮬레이션 → 뼈대)이고, 꼭 지킬 규칙은 하나다: 화면 층이 아닌 코드는 화면 파일을 참조하지 않는다 (CLAUDE.md 코드 규칙 3 — 생성기가 검사한다). 사건 기록(M11)·SimWorld(M0)처럼 여러 층이 함께 쓰는 것은 위로 가는 선도 있다.

```mermaid
flowchart TB
  subgraph screen["화면 (보이는 것·조작)"]
    S0["S0 게임 씬 연결"]
    S1["S1 건물·불·대원 그림"]
    S2["S2 조작·HUD·창"]
    S3["S3 시작 화면·메뉴"]
    S4["S4 소리"]
  end
  subgraph command["지휘·규칙 (SOP)"]
    M7["M7 지휘 명령·임무"]
    M8["M8 질문 카드"]
    M9["M9 정보·무전·상황판 기록"]
    M10["M10 단계·안전·자원·구역"]
    M11["M11 평가·기록"]
    M12["M12 스테이지·캠페인·설정"]
  end
  subgraph sim["시뮬레이션 (현장 계산)"]
    M1["M1 건물·문·길찾기"]
    M2["M2 화재·연기"]
    M3["M3 방수·물·호스·배연"]
    M4["M4 위험·특수현상"]
    M5["M5 대원·분대·차량"]
    M6["M6 요구조자·구조·구급"]
  end
  subgraph core["뼈대"]
    M0["M0 뼈대·게임 흐름"]
  end
  S0 -->|12| S1
  S0 -->|9| S2
  S0 -->|7| M0
  S0 -->|4| M7
  S0 -->|3| S3
  S0 -->|2| M12
  S0 -->|2| S4
  S0 -->|2| M10
  S0 -->|2| M11
  S1 -->|22| M0
  S1 -->|16| S2
  S1 -->|14| M1
  S1 -->|11| M2
  S1 -->|9| M5
  S1 -->|4| S3
  S1 -->|4| M3
  S1 -->|4| M6
  S1 -->|3| M10
  S1 -->|2| M7
  S1 -->|2| M4
  S1 -->|2| M9
  S2 -->|35| M0
  S2 -->|21| M7
  S2 -->|18| S1
  S2 -->|16| M5
  S2 -->|11| M10
  S2 -->|7| M1
  S2 -->|5| M9
  S2 -->|5| M6
  S2 -->|4| M2
  S2 -->|3| M8
  S2 -->|3| M11
  S2 -->|3| S3
  S2 -->|2| M3
  S3 -->|12| M12
  S3 -->|7| M0
  S3 -->|4| M11
  S4 -->|4| M0
  S4 -->|4| M7
  M7 -->|14| M0
  M7 -->|12| M1
  M7 -->|11| M5
  M7 -->|9| M9
  M7 -->|9| M2
  M7 -->|7| M10
  M7 -->|5| M11
  M7 -->|5| M3
  M7 -->|4| M6
  M7 -->|3| M4
  M8 -->|4| M5
  M8 -->|3| M6
  M8 -->|3| M2
  M8 -->|3| M0
  M8 -->|3| M3
  M8 -->|2| M1
  M9 -->|10| M2
  M9 -->|8| M5
  M9 -->|7| M0
  M9 -->|4| M1
  M9 -->|3| M11
  M9 -->|2| M6
  M9 -->|2| M7
  M10 -->|14| M5
  M10 -->|10| M0
  M10 -->|7| M1
  M10 -->|5| M11
  M10 -->|5| M2
  M10 -->|4| M3
  M10 -->|3| M4
  M10 -->|3| M7
  M10 -->|2| M9
  M10 -->|2| M6
  M11 -->|6| M0
  M11 -->|3| M10
  M11 -->|2| M7
  M11 -->|2| M12
  M11 -->|2| M6
  M11 -->|2| M2
  M11 -->|2| M5
  M12 -->|7| M0
  M12 -->|2| M1
  M1 -->|5| M0
  M1 -->|5| M5
  M1 -->|3| M2
  M1 -->|2| M11
  M2 -->|2| M0
  M2 -->|2| M1
  M3 -->|20| M2
  M3 -->|15| M5
  M3 -->|7| M11
  M3 -->|7| M0
  M3 -->|5| M6
  M3 -->|5| M1
  M3 -->|2| M4
  M4 -->|25| M2
  M4 -->|16| M0
  M4 -->|14| M5
  M4 -->|10| M11
  M4 -->|9| M1
  M4 -->|7| M6
  M4 -->|5| M9
  M4 -->|3| M3
  M5 -->|4| M2
  M5 -->|3| M1
  M5 -->|2| M0
  M6 -->|7| M5
  M6 -->|4| M0
  M6 -->|4| M1
  M6 -->|3| M2
  M6 -->|2| M10
  M6 -->|2| M11
  M0 -->|10| M4
  M0 -->|8| M7
  M0 -->|7| M3
  M0 -->|6| M9
  M0 -->|6| M5
  M0 -->|6| M1
  M0 -->|5| M10
  M0 -->|4| M2
  M0 -->|3| M6
  M0 -->|2| M11
  M0 -->|2| M12
```

## 모듈 한눈에

| 번호 | 모듈 | 하는 일 | 파일 | 줄 | 테스트 |
| --- | --- | --- | --- | --- | --- |
| S0 | 게임 씬 연결 | 시작 화면 → 게임 씬(main), 시뮬레이션을 만들고 화면 노드들을 잇는 월드 루트(world — 화면 전환·입력 연결) | 2 | 1710 | 0 |
| S1 | 건물·불·대원 그림 | 입체(아이소메트릭) 건물 단면, 외장재, 불꽃·연기·호스·그림자, 도시 배경, 카메라 | 31 | 15631 | 23 |
| S2 | 조작·HUD·창 | 상단 바, 알림, 무전 자막·기록, 정보 창·명령 칸, 선택·우클릭 지시, 출동 장면, 무전 장면(카드 창), 상황판, 층 막대, 튜토리얼 안내판, 힌트 | 33 | 14676 | 10 |
| S3 | 시작 화면·메뉴 | 시나리오 고르기, 캠페인, 시나리오 편집기, 내 기록, 교관 설정, 화면 설정, 디브리핑 화면 | 10 | 2470 | 3 |
| S4 | 소리 | 사이렌·무전 송신음·경보음·배경음악 — 사건·무전·출동 상태를 듣고 낸다, 음량 갈래·설정, 파일 없는 임시 소리 만들기 (data/audio/sounds.json) | 4 | 1214 | 1 |
| M7 | 지휘 명령·임무 | 지휘권 선언·상황보고, 이동·진입·진압·검색 같은 분대 명령을 SOP 순서의 행동으로 풀기, 진입구, 지휘소, 지휘권 이양, 현장대응조직 | 11 | 4956 | 19 |
| M8 | 질문 카드 | 대원이 판단을 무전으로 묻고 지휘관이 고르는 카드 — 정답·피드백·SOP 근거 (틀린 답도 그대로 수행) | 1 | 1044 | 7 |
| M9 | 정보·무전·상황판 기록 | 대원 눈에 보이는 것(정보 안개), 무전 채널·우선순위, 보고된 정보만 쌓는 KnowledgeBoard, 도면 정보, 360° 둘러보기, 관계인 진술 | 8 | 1636 | 4 |
| M10 | 단계·안전·자원·구역 | 활동 8단계·초진·완진, 대원 안전(RIT·긴급탈출·인원점검), 후착대 도착·대기단계·차량 배치, 안전구역·환자 집결지, 게임 종료 조건 | 6 | 2798 | 7 |
| M11 | 평가·기록 | 사건 기록, 상태 샘플, SOP 규칙 판정·등급, 결과 출력, 대원 성장, 개인 기록 | 5 | 2295 | 6 |
| M12 | 스테이지·캠페인·설정 | 시나리오 목록·검증·변형(발화층 무작위), 캠페인 장, 교관 설정, 프로필, 시나리오 편집 데이터 | 6 | 612 | 9 |
| M1 | 건물·문·길찾기 | 건물 도면 격자·방, 층·세대 변형과 집기, 계단실, 길찾기, 문 열기·파괴, 비상용승강기 | 6 | 1582 | 10 |
| M2 | 화재·연기 | 칸 단위 가연물 착화·연소, 방(구획) 2층 연기 모델, 개구부 흐름, 플래시오버·백드래프트 | 6 | 1654 | 8 |
| M3 | 방수·물·호스·배연 | 차량 물·소화전·중계 송수, 수관 연장, 관창 주수(직사·분무·3D 펄싱·페인팅), 방수포, 굴절차, 물탱크차 순환, 양압배연 | 8 | 3580 | 17 |
| M4 | 위험·특수현상 | 롤오버 징후, 붕괴, 인접 건물 연소, 추락·안전매트, 가스, 재발화·잔불, 샤프트 수직 확대, 자력 대피, 라이트라인 | 10 | 2136 | 5 |
| M5 | 대원·분대·차량 | 출동대·조·대원·차량 상태와 이동, 자세·복사열·공기호흡기·행동 불능 | 6 | 1742 | 17 |
| M6 | 요구조자·구조·구급 | 요구조자 배치·노출, 인명검색·발견, 업어 나오기, 구급 분류·처치·이송 | 3 | 1942 | 8 |
| M0 | 뼈대·게임 흐름 | EventBus·GameManager 오토로드, 고정 틱 시계, SimWorld(한 틱의 순서 — 모든 시뮬레이션 시스템을 묶는다), 다시 하기, JSON·수치 표 읽기 | 7 | 1726 | 3 |

## S0 게임 씬 연결

시작 화면 → 게임 씬(main), 시뮬레이션을 만들고 화면 노드들을 잇는 월드 루트(world — 화면 전환·입력 연결)

- 쓰는 모듈: S1(12), S2(9), M0(7), M7(4), S3(3), M12(2), S4(2), M10(2), M11(2), M8(1), M1(1)
- 쓰이는 곳: 없음
- 데이터: `data/scenarios/dev_house_fire.json`
- 테스트: 없음

| 파일 | 줄 | 하는 일 |
| --- | --- | --- |
| [main.gd](../scripts/main.gd) | 68 | 진입점. 시작 화면(시나리오 선택)을 띄우고, 고른 시나리오로 게임 씬을 붙인다. 다시 시작·다시 하기는 GameManager에 값을 남기고 씬을 다시 불러와 시작 화면을 건너뛴다. F5: 같은 시나리오를 처음부터  |
| [world.gd](../scripts/world.gd) | 1642 | 게임 월드 루트. 시뮬레이션(SimWorld)을 소유하고 화면 노드들을 연결한다. 화면은 두 가지이며 Tab으로 전환한다. 입체(기본): Iso/IsoView 하나가 도면·화염·연기층·대원을 모두 그린다. 상황판:  |

## S1 건물·불·대원 그림

입체(아이소메트릭) 건물 단면, 외장재, 불꽃·연기·호스·그림자, 도시 배경, 카메라

- 쓰는 모듈: M0(22), S2(16), M1(14), M2(11), M5(9), S3(4), M3(4), M6(4), M10(3), M7(2), M4(2), M9(2)
- 쓰이는 곳: S2(18), S0(12)
- 데이터: `data/art.json`, `data/ui/city.json`, `data/ui/facades.json`, `data/ui/fire_style.json`, `data/ui/ground_pattern.json`, `data/ui/hose_ends.json`, `data/ui/hose_style.json`, `data/ui/onlookers.json`, `data/ui/props.json`, `data/ui/shadow_style.json`, `data/ui/smoke_look.json`, `data/ui/surroundings.json`, `data/ui/tank_gauge.json`, `data/ui/tile_skin.json`, `data/ui/view_params.json`, `data/ui/view_turn.json`
- 테스트: `test_art.gd`, `test_city.gd`, `test_cutaway.gd`, `test_door_look.gd`, `test_facade_skin.gd`, `test_fire_draw.gd`, `test_hose_draw.gd`, `test_hydrant_art.gd`, `test_hydrant_visible.gd`, `test_lantern.gd`, `test_motion_smooth.gd`, `test_posture.gd`, `test_props.gd`, `test_shadow_draw.gd`, `test_smoke_look.gd`, `test_split_view.gd`, `test_surfaces.gd`, `test_tank_gauge.gd`, `test_thermal_art.gd`, `test_three_d.gd`, `test_view_facing.gd`, `test_view_turn.gd`, `test_window_wave.gd`
- 화면 점검(창 띄움): `ui_cutaway.gd`

| 파일 | 줄 | 하는 일 |
| --- | --- | --- |
| [ui/building/facade_skin.gd](../scripts/ui/building/facade_skin.gd) | 65 | 건물 외장재 그림 (2026-11-30 사용자 결정): data/ui/facades.json 의 재질별 색·무늬. 건물 JSON facade_style.material 이 있으면 그것, 없으면 structure 글자 |
| [ui/building/fire_glow_layer.gd](../scripts/ui/building/fire_glow_layer.gd) | 28 | 불빛 번짐 (P15-FX, 실시간 셰이더 shaders/fire_glow.gdshader). 지금 층의 보이는 타는 칸마다 바닥에 주황빛 타원을 덧칠한다. FloorLayer가 자식으로 두고 매 프레임 spots를  |
| [ui/building/floor_layer.gd](../scripts/ui/building/floor_layer.gd) | 8571 | 입체(아이소메트릭) 화면의 층 하나 (R17: IsoView가 층마다 하나씩 둔다). 시뮬레이션 상태를 읽어 매 프레임 그린다. 그리는 순서 (뒤 → 앞): 1) 바닥 타일, 방 이름, 선택한 조의 경로 2) 대각선 |
| [ui/building/floor_stack.gd](../scripts/ui/building/floor_stack.gd) | 315 | 건물 안을 볼 때 어느 층을 어디에 그릴지 정한다 (R17, 화면 계산만 — 시뮬레이션과 무관). 내부 화면 = 층 분리 (stack_mode "stagger", 2026-11-14 사용자 결정): 고른 층은 제자리 |
| [ui/building/ground_texture.gd](../scripts/ui/building/ground_texture.gd) | 114 | 바깥 땅 무늬 (2026-12-12 사용자 결정 — 단색 땅이 휑했다). 그림 파일 없이 64px 반복 무늬를 코드로 한 번 만든다. 땅 색에 곱하므로 평균 밝기(base)가 1보다 조금 낮다. 수치는 data/ui |
| [ui/building/lantern_layer.gd](../scripts/ui/building/lantern_layer.gd) | 27 | 헤드랜턴 빛 (2026-12-08 사용자: 빛이 평평한 회색 삼각형 같다 → 입체적으로). FloorLayer 의 자식. 덧칠(가산)로 그려 겹치면 밝아지고 연기·벽을 밝힌다 — 회색 막이 아니라 빛으로 보인다. 불 |
| [ui/building/surface_art.gd](../scripts/ui/building/surface_art.gd) | 133 | 외장재 사진 텍스처 (2026-12-12 사용자 결정: 실사 느낌, ambientCG CC0). tools/prep_surfaces.py 가 만든 art/textures/surfaces.png 한 장(맨 앞 흰 칸  |
| [ui/building/surround_draw.gd](../scripts/ui/building/surround_draw.gd) | 500 | 건물 둘레 그림 (2026-12-11 사용자 결정 — 지도 ③안): 뒷집·옆집·길 건너 집·담장은 상자로, 현장지휘소·구급 자리는 바닥 표시로. 집·담장 칸은 격자에서 빈 칸이라 지나가지 못하고, 그림만 여기서 그린 |
| [ui/building/tile_skin.gd](../scripts/ui/building/tile_skin.gd) | 36 | 입체 화면 타일 종류표 (R17). data/ui/tile_skin.json에서 종류마다 색(지금)과 그림 영역(그래픽 교체 G1 때)을 읽는다. 그리는 코드는 색을 바로 쓰지 않고 종류 이름으로 묻는다 — 나중에  |
| [ui/building/view_params.gd](../scripts/ui/building/view_params.gd) | 318 | 건물 화면(외부 보기·인형집 단면) 설정. data/ui/view_params.json에서 읽는다 (R17). 화면 분위기 (2026-11-14): 시나리오 시각에 따라 낮 값과 밤 값 사이를 쓴다 (mood_at) |
| [ui/city_mass_view.gd](../scripts/ui/city_mass_view.gd) | 719 | 전체 지도의 도시 배경 (기획안 4-4, 결정 ①): 화재 건물·도로·소화전·차량 등 활동에 영향을 주는 것만 색을 넣고, 나머지 건물은 흰색 매스 모형(아이소 박스, 윗면 밝게·옆면 조금 어둡게)으로만 그린다. 2 |
| [ui/city_plan.gd](../scripts/ui/city_plan.gd) | 320 | 출동 단계에 보는 도시의 배치 (기획안 4-4, 2026-11-14). 그리기(CityMassView)와 따로 두어 화면 없이 점검할 수 있다. 현장 앞 도로를 큰길로 이어 격자 도로망을 만들고, 블록을 필지로 나눠 |
| [ui/fire_draw.gd](../scripts/ui/fire_draw.gd) | 322 | 불꽃 배치 (2026-11-22 사용자 결정 — 참고 그림 '화재성장속도, 4단계'). 화면 없이 계산만 한다. 타는 칸마다 같은 불꽃을 하나씩 세우면 방이 다 탈 때 고깔이 줄 맞춰 선 것처럼 보인다. 그래서 1) |
| [ui/fire_view.gd](../scripts/ui/fire_view.gd) | 215 | 화염·연기·그을음 표시, 그리고 열화상 화면. - 일반 화면: 방마다 연기층 깊이와 농도에 따라 회색으로 덮고, 타는 셀에 일렁이는 화염을 그린다. - 열화상 화면: 셀마다 온도를 색으로 칠한다 (실제 열화상카메라처 |
| [ui/floor_plan_view.gd](../scripts/ui/floor_plan_view.gd) | 153 | 건물 도면을 벡터로 그린다. 보고 있는 층을 진하게 그리고, 그 층의 빈 공간에는 아래층을 흐리게 비춰 보인다. 직하층 확인 추정 구조 (P2-2): TacticalSystem과 세대 배치. 없으면 그리지 않는다 1 |
| [ui/fx_art.gd](../scripts/ui/fx_art.gd) | 379 | 불·연기 그림 (P15-FX). tools/bake_fx.gd가 Godot 셰이더로 구운 art/fx/*.png를 불러 그린다. 그림이 없으면 null → 부르는 쪽은 예전 도형으로 그린다. 시간은 화면 시간(Tim |
| [ui/hose_draw.gd](../scripts/ui/hose_draw.gd) | 973 | 소방호스 그리기 (docs/motions.md '라. 소방호스 표현', 2026-11-18). 입체 화면(FloorLayer)과 평면 화면(UnitsView)이 같이 쓴다. D1 납작한 호스 (송수 전): 넓고 납작 |
| [ui/iso_view.gd](../scripts/ui/iso_view.gd) | 572 | 입체(아이소메트릭) 화면. 층 노드(FloorLayer)를 묶어 건물을 두 모습으로 보여 준다 (R17). 외부 보기: 지상층 노드 하나가 바깥(도로·차량)과 건물 외관을 그린다. 내부 화면(층 분리, 2026-11 |
| [ui/onlookers.gd](../scripts/ui/onlookers.gd) | 134 | 구경꾼 (2026-12-18 사용자 결정 — 묶음 4, 그림만): 통제선 밖 보도에 몰려 서서 불난 건물을 바라보는 시민. 시뮬레이션에는 없다 — 막지도, 다치지도, 평가에 들어가지도 않는다 (규칙은 나중에 따로 정 |
| [ui/projection/iso_projection.gd](../scripts/ui/projection/iso_projection.gd) | 79 | 입체 화면 (45° 돌려 약 50° 내려다보는 정사영). 셀의 +x는 화면 오른쪽 아래, +y는 왼쪽 아래로 간다. 바닥 비율(HALF_H/HALF_W = sin 50°)과 높이 비율(PX_PER_M = 1m 바닥  |
| [ui/projection/plan_projection.gd](../scripts/ui/projection/plan_projection.gd) | 17 | 상황판(평면도) 화면: 위에서 내려다본 좌표. 높이는 무시한다. |
| [ui/projection/view_projection.gd](../scripts/ui/projection/view_projection.gd) | 35 | 셀 좌표(x, y)와 높이(m) ↔ 월드 화면 좌표 변환. 상황판(평면도)과 입체(아이소메트릭) 화면이 각각 구현하고, 선택·이동·카메라는 이것만 사용한다. 대원을 클릭으로 고를 때 기준이 되는 높이 (m)와 허용  |
| [ui/prop_art.gd](../scripts/ui/prop_art.gd) | 220 | 바깥 소품 그림 (2026-12-12 사용자: Kenney 로 나무·가로등부터). Blender 로 구운 묶음(art/sprites/props_*, tools/blender/bake.py props)을 한 장의 텍스 |
| [ui/rts_camera.gd](../scripts/ui/rts_camera.gd) | 121 | RTS 카메라. 방향키 이동, 휠 버튼 끌기 이동, 마우스 휠로 커서 위치 기준 줌. 실제 시간으로 움직이므로 일시정지 중에도 조작할 수 있다. 휠로 확대·축소했다 (커서 아래 지점의 world 좌표) — 줌으로 외 |
| [ui/shadow_draw.gd](../scripts/ui/shadow_draw.gd) | 245 | 미리 그려 넣는 그림자·음영 (입체감 1단계, 2026-11-22). 입체 화면(FloorLayer)과 배경 도시(CityMassView)가 같이 쓴다. 1) 건물·차량·가구가 땅에 드리우는 그림자: 바닥 다각형을  |
| [ui/smoke_look.gd](../scripts/ui/smoke_look.gd) | 53 | 연기 읽기 (2026-11-24 사용자 결정): 개구부로 나오는 연기의 색·속도·뻗는 길이를 그 방의 시뮬레이션 값으로 정한다. 화면 계산만 한다. 수치는 data/ui/smoke_look.json (교재 근거는 그 |
| [ui/sprite_art.gd](../scripts/ui/sprite_art.gd) | 300 | 구운 그림(P15) 불러오기·그리기. 연결은 data/art.json, 아틀라스는 res://art/sprites (tools/import_sprites.gd). 그림이 없으면 null을 돌려주고, 부르는 쪽은 지금 |
| [ui/tank_gauge.gd](../scripts/ui/tank_gauge.gd) | 140 | 차량 위 물탱크 칩 (2026-12-11 사용자 결정 — 머리 위 무전 칩과 같은 둥근 알약): 💧 물방울 · 4칸 눈금 막대 · 남은 리터 · ▼ 쓰는 중(막대 안 물결이 흘러 나감) / ▲ 채우는 중 색: 절반  |
| [ui/units_view.gd](../scripts/ui/units_view.gd) | 359 | 대원을 원형 아이콘으로 그린다. 색 = 출동대, 숫자 = 조 번호. 다른 층의 대원은 흐리게 표시한다. 선택된 조는 고리와 남은 경로를 표시한다. 발견한 요구조자: 상태별 색 마름모 + 이름표 방별 표시: 검색 완료 |
| [ui/view_turn.gd](../scripts/ui/view_turn.gd) | 75 | 외부 화면 돌리기 규칙 (2026-12-11 사용자 결정, data/ui/view_turn.json). 화면을 그리지 않는 순수 계산: turn 0~3 = 셀 좌표를 +90°(x,y → -y,x)씩 돌린 화면 방향  |
| [ui/zone_draw.gd](../scripts/ui/zone_draw.gd) | 93 | 구역 지정 그리기 (P10-2 ⓑ): 입체 화면·평면 화면·미니맵이 같이 쓴다. to_screen: 칸 좌표(Vector2) → 그 화면 좌표. 글자는 font_size가 0이면 쓰지 않는다 (미니맵) 입체 화면은  |

## S2 조작·HUD·창

상단 바, 알림, 무전 자막·기록, 정보 창·명령 칸, 선택·우클릭 지시, 출동 장면, 무전 장면(카드 창), 상황판, 층 막대, 튜토리얼 안내판, 힌트

- 쓰는 모듈: M0(35), M7(21), S1(18), M5(16), M10(11), M1(7), M9(5), M6(5), M2(4), M8(3), M11(3), S3(3), M3(2)
- 쓰이는 곳: S1(16), S0(9), S3(1), S4(1)
- 데이터: `data/commands.json`, `data/sop/hints.json`, `data/ui/board_style.json`, `data/ui/dispatch.json`, `data/ui/floor_model.json`, `data/ui/notices.json`, `data/ui/radio_chips.json`, `data/ui/side_panel.json`, `data/ui/speech.json`, `data/ui/top_bar.json`, `data/units/equipment.json`
- 테스트: `test_board.gd`, `test_chip_group.gd`, `test_dispatch_prep.gd`, `test_dispatch_scenes.gd`, `test_hints.gd`, `test_notice_feed.gd`, `test_radio_subtitles.gd`, `test_side_panel.gd`, `test_text_lines.gd`, `test_tutorial.gd`
- 화면 점검(창 띄움): `ui_clicks.gd`, `ui_command_card.gd`, `ui_pick.gd`, `ui_split.gd`, `ui_tour.gd`

| 파일 | 줄 | 하는 일 |
| --- | --- | --- |
| [ui/bar_icon.gd](../scripts/ui/bar_icon.gd) | 56 | 아래 바 단추의 작은 그림 — 선으로 직접 그린다 (그림 파일 없음). kind: report(보고) · support(지원) · safety(안전) · zone(구역) · board(전술상황판) · radio(무전 |
| [ui/board_map.gd](../scripts/ui/board_map.gd) | 699 | 전술상황판 가운데 평면도 (기획안 9-2-1, P10-1). 실제 불·연기·사람을 읽지 않고 KnowledgeBoard(무전 보고)만 그린다. 2026-11-14 화이트보드: 흰 판에 마커 선으로 그린 평면도 + 기 |
| [ui/board_style.gd](../scripts/ui/board_style.gd) | 143 | 전술상황판(화이트보드) 모양·기호 설정. data/ui/board_style.json에서 읽는다 (2026-11-14). 우선순위 칸에 쓰는 '확인 필요' 최대 건수 (나머지는 "… N건 더") 범례 글자 크기 색  |
| [ui/board_symbols.gd](../scripts/ui/board_symbols.gd) | 173 | 전술상황판(화이트보드) 기호 그리기 (2026-11-14). 평면도와 범례가 같은 그림을 쓴다. 모두 선·도형으로만 그린다 (그림 파일 없음 — 사무용 PC). 색·크기는 BoardStyle(data/ui/board |
| [ui/card_ui.gd](../scripts/ui/card_ui.gd) | 559 | 무전 장면 (2026-11-14 사용자 결정, 프로스트펑크의 사건 창 방식 — 사용자 예시 그림. 예전: 화면 위쪽의 질문 카드, P7). 대원·상황실이 지휘관에게 판단을 물어 오면 화면 가운데에 띄운다: 먹물이 번 |
| [ui/chip_group.gd](../scripts/ui/chip_group.gd) | 143 | 칩 단추 묶음 (2026-11-27 사용자 결정: 지휘권 선언 양식의 드롭다운·체크박스 대신 한 번 눌러 고르는 칩 — EMERGENCY·시티즈 옆 패널 방식). multi = false: 하나만 고른다 (다른 칩을 |
| [ui/cmd_button.gd](../scripts/ui/cmd_button.gd) | 154 | 오른쪽 정보 창의 명령 칸 하나 (2026-11-27 — 스타크래프트 명령판처럼): 가운데 선 아이콘, 아래 짧은 이름, 왼쪽 위 단축키. 상태 표시 (사용자 결정 — 상용 게임 방식): STATE_TARGET  명 |
| [ui/cmd_icon.gd](../scripts/ui/cmd_icon.gd) | 399 | 명령·상태 아이콘 — 선으로 직접 그린다 (그림 파일 없음, 사무실 PC에서도 가볍다). 2026-11-27. 좌표는 아이콘 상자 안 -1..1 로 쓰고 크기에 맞춰 늘린다. 모르는 종류는 빈 원. 명령: data/ |
| [ui/command_card.gd](../scripts/ui/command_card.gd) | 222 | 명령 카드 상태 (기획안 9-1 "명령 카드 하나로 통일", P10-2). data/commands.json 하나를 오른쪽 명령 칸·단축키(Q W E R A S)·팀장 둥근 버튼이 같이 쓴다. - 세트: team(진 |
| [ui/command_ui.gd](../scripts/ui/command_ui.gd) | 1962 | 지휘 화면 요소: 출동 중 장면 (시작 시, DispatchUi), 지휘권 선언·최초 상황보고 양식 (SOP 101-2.1), 전략 변경 창 (106-2), 방어 전략 중 진입 명령 확인 창, 무전 기록 (107), |
| [ui/dispatch_ui.gd](../scripts/ui/dispatch_ui.gd) | 957 | 출동 중 장면 (기획안 4-4, 2026-11-14 사용자 결정 — 예전: 출동 지령 창 하나에 지령·배치·장비·임무를 한꺼번에). 소방차가 도시를 달리는 동안 결정을 한 번에 하나씩 묻는다 (프로스트펑크의 사건 창 |
| [ui/emergency_cut_in.gd](../scripts/ui/emergency_cut_in.gd) | 185 | 긴급탈출 컷인 (2026-12-07 사용자 결정). 긴급탈출이 선언되면 약 2초 동안 먹물 얼룩이 번지며 말한 사람 그림과 빨간 "긴급탈출" 글자를 보여 주고 화면을 짧게 흔든다. - 지휘관 지시 (사건 evacua |
| [ui/floor_bar_view.gd](../scripts/ui/floor_bar_view.gd) | 541 | 왼쪽 층 막대 = 반투명 입체 건물 모형 (2026-12-11 사용자 결정 — 예전 평면 입면 R16·기획안 9-2를 바꿈). 층마다 유리 상자 하나를 쌓는다: 본 불(빨강·불꽃)·짙은 연기(회색)·대원 수, 지금  |
| [ui/game_menu.gd](../scripts/ui/game_menu.gd) | 247 | 게임 메뉴 (Esc, 기획안 8-4, P11-1). 열면 게임을 멈추고(get_tree().paused) 지도·질문 카드를 어둡게 가린다. 메뉴를 연 채 질문을 오래 고민해 '항상 실시간' 규칙을 피하지 못하게 하려 |
| [ui/hint_ui.gd](../scripts/ui/hint_ui.gd) | 163 | 교육 모드 힌트 카드 (data/sop/hints.json). 판단이 필요한 순간에 SOP 조항·원리·권장 행동을 보여 주고 게임을 멈춘다. 지휘권을 선언하기 전에 뜬 힌트는 멈추지 않는다 (2026-12-17 사용 |
| [ui/hud.gd](../scripts/ui/hud.gd) | 1301 | 화면 정보: 게임 시계·배속·모드, 층 탭, 선택 정보, 명령 패널, 조작 안내, 열화상 범례, 개발용 화재 정보 패널. 지휘 화면(무전·상황보고·전략)은 command_ui.gd, 디브리핑은 debrief_ui.g |
| [ui/minimap_view.gd](../scripts/ui/minimap_view.gd) | 203 | 미니맵 (기획안 9-1 "도면과 미니맵", 9-2 ① 하단 콘솔 왼쪽, R8 → R16 스타크래프트식). 바깥 배치도(도로·보도·마당·이웃 건물·소화전·차량)는 지휘관 눈에 보이는 곳이라 처음부터 그린다. 건물 안은 |
| [ui/mission_ui.gd](../scripts/ui/mission_ui.gd) | 635 | 임무형 내부 지휘 화면 (기획안 9-1·9-2, R7c) - 지시 창 (2026-11-16·17 사용자 결정, open_order): 분대를 고른 채 층을 우클릭하면 임무(분대 기본 임무가 골라져 있다) + 진입구  |
| [ui/notice_feed.gd](../scripts/ui/notice_feed.gd) | 317 | 위쪽 알림 칩 (2026-11-27 사용자 결정 — 예전: 노란 글자만 위 가운데에 4초, 무엇인지·어디서인지 몰랐다). CoH·프로스트펑크의 아이콘 알림처럼 종류마다 아이콘·색 띠(위험 빨강·구조대상자 주황·차량  |
| [ui/plan_style.gd](../scripts/ui/plan_style.gd) | 101 | 전술 상황판(도면) 스타일의 공통 크기와 색상. 셀(0.5m) 하나의 화면 크기 소화전 흡수관 · 물탱크차 급수관 전기 분전반 표시 (2026-12-08 B4) — 가스(노랑)와 구별되는 하늘색 요구조자 상태별 색  |
| [ui/radial_menu.gd](../scripts/ui/radial_menu.gd) | 159 | 둥근 버튼 (기획안 9-1·9-3): 커서 주변에 둥글게 펼쳐 손을 덜 움직인다. 지금은 팀장 둥근 버튼(분대 편성)에만 쓴다. 항목 {id, label, enabled, tip}. 첫 항목이 위쪽, 시계 방향. 고 |
| [ui/radio_log_panel.gd](../scripts/ui/radio_log_panel.gd) | 261 | 오른쪽 무전 기록 패널 (기획안 9-2, P10-1): 실시간 무전만. 상황 요약·팀 카드·확인 필요는 전술상황판으로 옮겼다. - 긴급 고정줄(맨 위 최대 2줄): 긴급탈출 · 인원 점검 무응답 · 잔압 경보 · 물 |
| [ui/radio_subtitles.gd](../scripts/ui/radio_subtitles.gd) | 245 | 무전 자막 줄 (2026-11-27 사용자 결정 — 위쪽 알림 칩에서 무전을 빼고 무전은 여기 한 곳에): 화면 아래 가운데(팀 초상화 줄 위, 2026-12-08), 최근 무전 2~3줄 + 지금 송신 중인 무전.  |
| [ui/selection_controller.gd](../scripts/ui/selection_controller.gd) | 2393 | 마우스 선택과 명령. 좌클릭 = 보기·고르기, 우클릭 = 지시 (2026-11-16 사용자 결정 — docs/decisions.md '조작'). - 좌클릭: 조·차량·지휘관 고르기 / Shift+좌클릭: 추가·해제  |
| [ui/selection_info.gd](../scripts/ui/selection_info.gd) | 204 | 오른쪽 정보 창의 위쪽 (2026-11-27 사용자: 글이 너무 많다 → 아이콘·막대, 이름 대신 대원1·2·3과 임무, 초상 크게). 한 Control 이 직접 그린다 (노드를 매번 만들지 않아 가볍다). 자세한  |
| [ui/selection_model.gd](../scripts/ui/selection_model.gd) | 332 | 고른 조·차량·지휘관 → 오른쪽 정보 창 모델 (SelectionInfo 가 그린다). 2026-11-27 사용자 결정: - 대원 이름 대신 "대원1·2·3" + 임무(관창수·관창보조 / 구조대원 / 주처치자·보조처 |
| [ui/side_panel_style.gd](../scripts/ui/side_panel_style.gd) | 106 | 오른쪽 정보 창 모양 설정. data/ui/side_panel.json 에서 읽는다 (2026-11-27). 대원 줄에 열 막대를 띄우는 열 스트레스 (이 아래면 숨김) 옆 패널 창 (지휘권 선언 등 — 2026-1 |
| [ui/speech_reveal.gd](../scripts/ui/speech_reveal.gd) | 89 | 말하는 것처럼 한 문장씩 나타나기 (2026-12-08 사용자 결정). 글(TextLines.split 으로 문장마다 줄을 나눈 것)을 한 글자씩 말하는 빠르기로 보이고, 문장(줄)이 끝나면 잠깐 쉰다. Label. |
| [ui/tactical_board.gd](../scripts/ui/tactical_board.gd) | 509 | 전술상황판 (기획안 9-2-1, P10-1): 아래 바 단추·Tab·M으로 여닫는 판. 게임은 계속 간다. 2026-11-14 화이트보드 (사용자 결정): 화면의 85%, 가로형 16:9, 알루미늄 틀·모서리 캡·마 |
| [ui/team_strip.gd](../scripts/ui/team_strip.gd) | 326 | 팀 초상 줄 (기획안 9-2, P10-1): 하단 콘솔 가운데에 현장의 조마다 헬멧 카드 + 공기 3칸 막대 + 질문 대기 "?". 누르면 선택, 두 번 누르면 그 조로 화면 이동. 숫자키 1~9는 이 순서의 조를  |
| [ui/text_lines.gd](../scripts/ui/text_lines.gd) | 40 | 한 문장은 한 줄, 다음 문장은 아랫줄 (2026-12-07 사용자 결정 — 글이 이어 붙어 길고 읽기 어렵다). 문장 끝(. ? !) 뒤 빈칸을 줄바꿈으로 바꾼다. 숫자 사이 점(101-1.2, 2.5m)과 줄임표 |
| [ui/top_bar.gd](../scripts/ui/top_bar.gd) | 397 | 위 가운데 상단 바 (2026-11-30 사용자 결정 — 시계·상황 줄·단계 줄·배속 단추 세 줄이 따로 놀아 어색했다). 한 줄 캡슐: 시간 / ● 전략 / ② 지금 단계 / ↘ 바람 / ❚❚ 1× 2× 4×. 자 |
| [ui/tutorial_ui.gd](../scripts/ui/tutorial_ui.gd) | 455 | 튜토리얼 안내 (시나리오 tutorial: 단계 파일). 지금 할 일과 SOP 근거를 보여 주고, 조건이 이루어지면 다음 단계로 넘어간다. 시뮬레이션은 읽기만 한다 (시계 멈춤만 건드린다). 단계 조건(check)  |

## S3 시작 화면·메뉴

시나리오 고르기, 캠페인, 시나리오 편집기, 내 기록, 교관 설정, 화면 설정, 디브리핑 화면

- 쓰는 모듈: M12(12), M0(7), M11(4), M10(1), S4(1), S2(1)
- 쓰이는 곳: S1(4), S0(3), S2(3)
- 데이터: `data/credits.json`, `data/ui/debrief.json`, `data/ui/scenario_groups.json`
- 테스트: `test_cut_in.gd`, `test_editor.gd`, `test_title_menu.gd`
- 화면 점검(창 띄움): `ui_end_menu.gd`

| 파일 | 줄 | 하는 일 |
| --- | --- | --- |
| [ui/campaign_ui.gd](../scripts/ui/campaign_ui.gd) | 76 | 캠페인 화면 (시작 화면에서 연다). 장별 진행(완료·도전 가능·잠김·준비 중)과 시나리오별 최고 등급. 도전 가능한 장의 시나리오를 누르면 시작 화면에서 그 시나리오를 고른다. |
| [ui/debrief_ui.gd](../scripts/ui/debrief_ui.gd) | 668 | 디브리핑 화면 (SOP 113-2.1). 활동이 끝나면 전체 화면으로 띄운다. (2026-12-11 사용자 결정 — 부분별 카드) 위: 등급 배지 · 시나리오와 종료 사유 · 5축 막대 / 기록 칸 6개 (초진·완진 |
| [ui/display_settings.gd](../scripts/ui/display_settings.gd) | 86 | 화면 설정 (user://display.json). 시작 화면의 '화면 설정'에서 바꾼다. resolution: "hd" 1280×720 / "hd_plus" 1600×900 / "fhd" 1920×1080 — 창  |
| [ui/display_ui.gd](../scripts/ui/display_ui.gd) | 181 | 화면·소리 설정 화면 (시작 화면에서 연다). 해상도·창/전체 화면·프레임 상한을 고르고 바로 적용해 user://display.json에 저장한다. 소리 음량(2026-12-07)은 갈래마다 0~100 — 움직이면 |
| [ui/editor_ui.gd](../scripts/ui/editor_ui.gd) | 276 | 시나리오 편집기 화면 (시작 화면에서 연다). 기존 시나리오를 사본으로 불러와 제목·설명·출동 지령·난이도·제한 시간을 고치고, 도면을 클릭해 발화점·구조대상자·관계인 위치를 정한 뒤 저장한다. 데이터 처리는 Sce |
| [ui/history_ui.gd](../scripts/ui/history_ui.gd) | 107 | 내 기록 화면 (시작 화면에서 연다). 지난 판의 등급·점수, 축별 성장(처음 3판 → 최근 3판), 익명 집계 내보내기. 다른 사람과의 순위 비교는 없다 (SOP 113-3.1.6). |
| [ui/instructor_ui.gd](../scripts/ui/instructor_ui.gd) | 182 | 교관 설정 화면 (시작 화면에서 연다). 이번 주 훈련 시나리오와 안내 문구, 시작 화면 기본값, 수치 덮어쓰기(화재 위험·구급·대원 안전)를 user://instructor.json에 저장한다. 결과 파일에는 바뀐 |
| [ui/scenario_groups.gd](../scripts/ui/scenario_groups.gd) | 70 | 훈련 고르기 화면의 건물 종류 탭과 카드 글 (data/ui/scenario_groups.json, 2026-12-11 첫 화면) 탭 목록 [{id, name, items}] — items 는 ScenarioLoad |
| [ui/scenario_menu.gd](../scripts/ui/scenario_menu.gd) | 336 | 시작 화면 (2026-12-11 첫 화면 — 프로스트펑크·도어 키커스 방식): 제목 화면: 큰 메뉴(훈련 시작·캠페인·내 기록·설정, 종료), 오른쪽 위 교육생 프로필 훈련 시작 → 훈련 고르기(ScenarioPic |
| [ui/scenario_picker.gd](../scripts/ui/scenario_picker.gd) | 488 | 훈련 고르기 (2026-12-11 첫 화면 — 프로스트펑크·도어 키커스 방식): 위에 건물 종류 탭, 왼쪽에 카드(외관 사진·이름·난이도 점·시간), 오른쪽에 고른 카드의 한 줄 요약·목표 3줄·교육/평가 스위치·접 |

## S4 소리

사이렌·무전 송신음·경보음·배경음악 — 사건·무전·출동 상태를 듣고 낸다, 음량 갈래·설정, 파일 없는 임시 소리 만들기 (data/audio/sounds.json)

- 쓰는 모듈: M0(4), M7(4), M9(1), M2(1), M1(1), S2(1), M5(1)
- 쓰이는 곳: S0(2), S3(1)
- 데이터: `data/audio/sounds.json`
- 테스트: `test_sound.gd`

| 파일 | 줄 | 하는 일 |
| --- | --- | --- |
| [ui/audio_settings.gd](../scripts/ui/audio_settings.gd) | 113 | 소리 음량 (user://audio.json, 2026-12-07 소리 1단계). 시작 화면의 '화면·소리 설정'에서 바꾼다. 음량 갈래(버스)는 data/audio/sounds.json buses — 전체(Mast |
| [ui/music_player.gd](../scripts/ui/music_player.gd) | 172 | 배경음악 (2026-12-07 사용자 결정 — 소리 3단계). 게임에 하나만 있고 GameManager 아래에 붙어 시작 화면 ↔ 게임 화면을 오가도(다시 하기 포함) 끊기지 않는다. 곡 목록·반복 지점·겹침 시간은 |
| [ui/sound_director.gd](../scripts/ui/sound_director.gd) | 675 | 게임 소리 (2026-12-07 사용자 결정 — 소리 1단계 뼈대). 화면 쪽 노드: 시뮬레이션을 읽기만 하고, 시뮬레이션은 소리를 모른다. 무엇을 언제 낼지는 data/audio/sounds.json (AudioS |
| [ui/sound_synth.gd](../scripts/ui/sound_synth.gd) | 254 | 파일 없이 만드는 임시 소리 (2026-12-07 소리 1단계). data/audio/sounds.json 의 gen·params 로 AudioStreamWAV(16비트 모노)를 만든다. 실제 녹음(사이렌·무전기)· |

## M7 지휘 명령·임무

지휘권 선언·상황보고, 이동·진입·진압·검색 같은 분대 명령을 SOP 순서의 행동으로 풀기, 진입구, 지휘소, 지휘권 이양, 현장대응조직

- 쓰는 모듈: M0(14), M1(12), M5(11), M9(9), M2(9), M10(7), M11(5), M3(5), M6(4), M4(3)
- 쓰이는 곳: S2(21), M0(8), S0(4), S4(4), M10(3), M9(2), M11(2), S1(2), M8(1), M3(1)
- 데이터: `data/command/mission_params.json`, `data/command/radio_lines.json`
- 테스트: `test_command.gd`, `test_command_board.gd`, `test_command_post.gd`, `test_command_tour.gd`, `test_commander_post.gd`, `test_door_entry.gd`, `test_entry_flow.gd`, `test_entry_request.gd`, `test_entry_verdict_floor.gd`, `test_forward_command.gd`, `test_instant_orders.gd`, `test_interior.gd`, `test_medical_post.gd`, `test_mission_done.gd`, `test_mission_end.gd`, `test_missions.gd`, `test_organization.gd`, `test_tactical.gd`, `test_transfer.gd`

| 파일 | 줄 | 하는 일 |
| --- | --- | --- |
| [command/command_order.gd](../scripts/command/command_order.gd) | 174 | 지휘 명령. 실행하면 CommandSystem이 무전으로 송신하고, 송신이 끝나야 받는 쪽에 전달된다. declare:        지휘권 선언 + 최초 상황보고 (answers) entry:          내부  |
| [command/command_post.gd](../scripts/command/command_post.gd) | 344 | 지휘소와 후착대 임무 받기 (P4-4, 기획안 9-1-1, SOP 101-2.1⑤·101-3·103-2.1·104-1.3). 지휘 방식: 이동지휘(MOBILE, 시작) / 고정지휘(FIXED) / 전진지휘(FORWA |
| [command/command_system.gd](../scripts/command/command_system.gd) | 2128 | 현장지휘 계층. 근거: 2025 재난현장표준작전절차 (조항 번호는 이 판 기준). 지휘권 선언 + 최초 상황보고 (SOP 101-1.2, 2.1): 8개 항목 + 차량 진입·회차(교재 참고, 채점 안 함)를 무전으로 |
| [command/command_transfer.gd](../scripts/command/command_transfer.gd) | 189 | 지휘권 이양 (SOP 112, 기획안 4장 2-2·R13): 지휘대가 도착하면 선착대장이 브리핑하고 지휘권을 넘긴다. 이양 뒤 플레이어는 지휘대장으로 계속 지휘한다 (2026-11-08 결정: 이양 = 역할 전환,  |
| [command/entry_points.gd](../scripts/command/entry_points.gd) | 116 | 진입구 (기획안 9-1 '진입 지시', P4-2): 밖에서 건물 안으로 들어가는 문. 건물 데이터의 바깥 출입문(공동현관·현관·계단실 입구·비상계단·지하주차장 연결문)에서 만든다. 이름은 건물 JSON entry_n |
| [command/equipment_command.gd](../scripts/command/equipment_command.gd) | 181 | 차량·수관·방수 명령. action에 따라 WaterSystem의 해당 동작을 실행한다. vehicle_move: 차량 이동 (target) hydrant:      소화전 점령 (vehicle_id, other = |
| [command/interior_orders.gd](../scripts/command/interior_orders.gd) | 178 | 임무형 내부 지휘 (기획안 9-1, R7). "보이는 곳은 직접, 안 보이는 곳은 임무와 무전으로." - 건물 안에 있는 조에게 내리는 명령은 무전으로 간다: 지휘망에 지시가 송신된 뒤 실행되고, 조가 복명복창한다  |
| [command/move_command.gd](../scripts/command/move_command.gd) | 49 | 이동 명령. 모든 지시는 명령 객체로 만들어 기록한다 (리플레이·평가·무전 지연의 기반). 지나갈 칸 (지휘관이 고른 계단). x < 0이면 가장 짧은 길 |
| [command/organization.gd](../scripts/command/organization.gd) | 151 | 현장대응조직 (SOP 105). 단위대 (105-1.3, 2.2, 2.3): 방면(A~D면)·층·기능별로 출동대를 묶고 단위지휘관(소속 출동대장)을 지정한다 통솔범위 (용어 정의): 3~7, 5가 적정. 현장지휘관이 |
| [command/tactical_command.gd](../scripts/command/tactical_command.gd) | 49 | 분대 명령칸의 고수준 명령. TacticalSystem이 SOP 순서대로 여러 행동을 이어서 실행한다. attack: 진압 (target = 방 안 셀) / exterior: 외부 방수 (target = 창·개구부) |
| [command/tactical_system.gd](../scripts/command/tactical_system.gd) | 1397 | 고수준 명령 (분대 명령칸). 명령 하나에 SOP 순서대로 여러 행동이 자동으로 이어진다. 진압 (attack): 수관 연장(호스부터 — 자기 펌프차 후면에서 꺼낸다, 2026-11-24) → 길의 닫힌 문 개방 → |

## M8 질문 카드

대원이 판단을 무전으로 묻고 지휘관이 고르는 카드 — 정답·피드백·SOP 근거 (틀린 답도 그대로 수행)

- 쓰는 모듈: M5(4), M6(3), M2(3), M0(3), M3(3), M1(2), M10(1), M7(1), M11(1), M4(1)
- 쓰이는 곳: S2(3), S0(1), M11(1), M0(1)
- 데이터: 직접 읽는 파일 없음
- 테스트: `test_apt_cards.gd`, `test_basement_foam.gd`, `test_card_balance.gd`, `test_cards.gd`, `test_cards_r4.gd`, `test_media.gd`, `test_staging2.gd`

| 파일 | 줄 | 하는 일 |
| --- | --- | --- |
| [command/card_system.gd](../scripts/command/card_system.gd) | 1044 | 질문 카드 (기획안 3-3, 7장, P7). 대원이 판단을 묻고 지휘관이 고르며, 결과는 시뮬레이션이 만든다. 트리거: 사건(tactical_halt 종류·air_alarm·knockdown_reported)이 생기 |

## M9 정보·무전·상황판 기록

대원 눈에 보이는 것(정보 안개), 무전 채널·우선순위, 보고된 정보만 쌓는 KnowledgeBoard, 도면 정보, 360° 둘러보기, 관계인 진술

- 쓰는 모듈: M2(10), M5(8), M0(7), M1(4), M11(3), M6(2), M7(2), M10(1)
- 쓰이는 곳: M7(9), M0(6), M4(5), S2(5), M10(2), S1(2), M12(1), M6(1), S4(1)
- 데이터: 직접 읽는 파일 없음
- 테스트: `test_fog_clear.gd`, `test_plan.gd`, `test_site_survey.gd`, `test_speech.gd`
- 화면 점검(창 띄움): `ui_radio.gd`

| 파일 | 줄 | 하는 일 |
| --- | --- | --- |
| [command/command_log.gd](../scripts/command/command_log.gd) | 17 | 실행된 명령의 기록. 디브리핑 타임라인과 리플레이에 쓰인다. |
| [command/knowledge_board.gd](../scripts/command/knowledge_board.gd) | 118 | 지휘관이 아는 것 (기획안 9-1 '보이는 것과 기록되는 것은 다르다', CLAUDE.md 규칙 7, P10-1). 무전으로 보고가 전달된 때에만 쌓는다 — 전술상황판은 이것만 읽어 그린다 (실제 상태를 직접 읽지  |
| [command/plan_intel.gd](../scripts/command/plan_intel.gd) | 146 | 도면과 구조 정보 (기획안 9-1 "도면과 미니맵", R8). - 처음에는 도면이 없다. 외벽은 밖에서 보이므로 알고, 건물 안 벽·문·가구는 대원이 본 곳만 안다 ("구조는 직접 밝힌다"). - 대원(조)을 관리사 |
| [command/radio.gd](../scripts/command/radio.gd) | 162 | 무전 채널 하나 (SOP 107). 지휘망 하나와 단위대마다 작전망을 둔다 (107-3.2). 한 번에 한 사람만 송신하고, 기다리는 송신은 우선순위 순으로 나간다. 우선순위 (107-1.3): 대원 안전 → 구조대 |
| [command/radio_speech.gd](../scripts/command/radio_speech.gd) | 37 | 무전은 말이다 (2026-12-08 사용자: 마침표 뒤에 글이 이어 나와 말이 아니라 글처럼 느껴진다). 보고 무전은 사건 기록 문장(SimEventLog.describe_text — "제목 — 내용 (덧붙임)")을 |
| [command/site_survey.gd](../scripts/command/site_survey.gd) | 560 | 현장 정보 수집과 현장지휘소 판정. 360° 둘러보기 (SOP 101-2.2, 102-2.2): 지휘관이 건물 면 앞에 서야 그 면을 확인한다. 면에 숨은 정보(위험 요소)가 열린다 관계인 진술 (101-2.2②,  |
| [command/witness.gd](../scripts/command/witness.gd) | 40 | 관계인·목격자 (SOP 101-2.2②, 202-1.2, 2.1). 지휘관이 가까이 가서 질문하면 진술한다. 진술은 틀릴 수 있다 (reliable = false). 게임 중에는 알려주지 않고 디브리핑(M6)에서 밝 |
| [simulation/perception.gd](../scripts/simulation/perception.gd) | 556 | 지휘관이 아는 것 (정보 안개). 건물 밖은 늘 보인다. 건물 안은 대원이 지금 보고 있거나, 밖에서 창·열린 문으로 보이는 곳만 보인다. 한 번 본 곳은 마지막으로 확인한 상태(화염·그을음·연기층)를 기억한다.   |

## M10 단계·안전·자원·구역

활동 8단계·초진·완진, 대원 안전(RIT·긴급탈출·인원점검), 후착대 도착·대기단계·차량 배치, 안전구역·환자 집결지, 게임 종료 조건

- 쓰는 모듈: M5(14), M0(10), M1(7), M11(5), M2(5), M3(4), M4(3), M7(3), M9(2), M6(2)
- 쓰이는 곳: S2(11), M7(7), M0(5), M11(3), S1(3), S0(2), M6(2), M8(1), M9(1), M3(1), S3(1)
- 데이터: `data/units/dismount.json`
- 테스트: `test_arrival.gd`, `test_first_due.gd`, `test_phases.gd`, `test_placement.gd`, `test_safety.gd`, `test_zone_parking.gd`, `test_zones.gd`

| 파일 | 줄 | 하는 일 |
| --- | --- | --- |
| [command/mission_end_checker.gd](../scripts/command/mission_end_checker.gd) | 162 | 게임이 끝나는 조건 (기획안 8-3, P11-1). 시나리오 제한시간은 두지 않고 현장 상황으로 끝낸다. 작전 완료 / 조기 종료: 지휘관의 활동 종료 선언(CommandOrder "end"). 완진·연소·미검색 + |
| [command/phase_system.gd](../scripts/command/phase_system.gd) | 209 | 활동 단계와 종료 체계 (SOP 111~113, 202-6, 소방전술 I 현장지휘권 확립 8단계). ① 출동·도착 → ② 지휘권 확립 → ③ 진압·인명구조 → ④ 초진 → ⑤ 잔불정리·2차 검색 → ⑥ 완진 선언 → |
| [command/placement.gd](../scripts/command/placement.gd) | 73 | 선착대 차량 배치 (SOP 200-3.1.1). 시나리오 approach.options 중 하나를 출동 중 장면(DispatchUi)에서 고르면 선착 출동대 차량이 그 자리에 선다. 배치마다 장단점(낙하물·화염, 후 |
| [command/resource_system.gd](../scripts/command/resource_system.gd) | 1396 | 자원의 동원과 관리 (SOP 103). 후착대 도착: 시나리오 도착표(arrivals) 시각에 차량이 지도 동쪽 끝에서 들어와 대기1단계 장소에 선다 대기1단계 (103-2.1.1): 차량이 서면 조가 내려 기다리고 |
| [command/safety_system.gd](../scripts/command/safety_system.gd) | 707 | 대원 안전 지휘 (2025 SOP 108·109, SSG 9). 긴급탈출 선언 (109-1.2): 대원이 쓰러지면 같은 조가 "긴급탈출"을 3회 송신한다. 조 전원이 쓰러지면 무응답으로 본다 (109-1.1) 무선  |
| [command/zone_system.gd](../scripts/command/zone_system.gd) | 251 | 구역 지정 (기획안 9-1, P10-2 ⓑ): 지휘관이 외부 지도에 찍는 안전구역·임시의료소·진입통제선과 구급대 분류소. - 안전구역: 건물 밖 사각형 (칸). 낙하물 위험구역과 겹치면 경고만 한다 - 임시의료소 ( |

## M11 평가·기록

사건 기록, 상태 샘플, SOP 규칙 판정·등급, 결과 출력, 대원 성장, 개인 기록

- 쓰는 모듈: M0(6), M10(3), M7(2), M12(2), M6(2), M2(2), M5(2), M8(1), M3(1), M1(1)
- 쓰이는 곳: M4(10), M3(7), M7(5), M10(5), S3(4), M9(3), S2(3), S0(2), M1(2), M6(2), M0(2), M8(1), M12(1), M5(1), M2(1)
- 데이터: `data/sop/rules.json`
- 테스트: `test_debrief_ext.gd`, `test_evaluation.gd`, `test_history.gd`, `test_power.gd`, `test_report_flow.gd`, `test_scoring.gd`

| 파일 | 줄 | 하는 일 |
| --- | --- | --- |
| [evaluation/evaluator.gd](../scripts/evaluation/evaluator.gd) | 1292 | 활동이 끝난 뒤 SOP 판정·평가·디브리핑 자료를 만든다. 규칙 (data/sop/rules.json): 시나리오 evaluation.rules가 고른 규칙마다 check 함수로 0~1 점수와 설명을 낸다 근거: 2 |
| [evaluation/play_history.gd](../scripts/evaluation/play_history.gd) | 132 | 개인 성장 기록과 익명 집계 (SOP 113-3.1.6: 평가는 지도·개선 용도로만, 직원 간 순위 경쟁 없음). 결과 파일(user://reports/*.json, Evaluator.save)을 읽어 내 기록을 보 |
| [evaluation/report_export.gd](../scripts/evaluation/report_export.gd) | 101 | 교육 결과 출력 (기획안 8-1 ⑤ "PDF·CSV", R12): 인쇄용 HTML(브라우저에서 PDF로 저장) + 결과 CSV 한 줄. HTML에는 시나리오·등급·5축 점수·판정 항목·판단 요청 해설·틀린 SOP 조 |
| [evaluation/sim_event_log.gd](../scripts/evaluation/sim_event_log.gd) | 726 | 시뮬레이션에서 일어난 사건의 기록 (예: 거실 플래시오버, 방1 창 파손). 디브리핑 타임라인과 평가의 원재료가 된다. 사건을 한 줄 문장으로 (예: "06:02 플래시오버 — 1층 거실 (597℃)") 시각 없이  |
| [evaluation/sim_recorder.gd](../scripts/evaluation/sim_recorder.gd) | 44 | 평가용 상태 기록. 1초마다 사건 기록에 남지 않는 상태(연소 칸 수, 직접 지휘 수, 내부 대원)를 샘플링한다. 판정(Evaluator)은 활동이 끝난 뒤 사건 기록과 이 기록만 읽는다. 초마다: 연소 중인 칸 수 |

## M12 스테이지·캠페인·설정

시나리오 목록·검증·변형(발화층 무작위), 캠페인 장, 교관 설정, 프로필, 시나리오 편집 데이터

- 쓰는 모듈: M0(7), M1(2), M9(1), M11(1)
- 쓰이는 곳: S3(12), S0(2), M11(2), M0(2)
- 데이터: `data/campaign/campaign.json`, `data/command/safety_params.json`, `data/fire/hazard_params.json`, `data/scenarios`, `data/scenarios/ (기본 제공) + user://scenarios/ (직접 추가). meta(SOP·난이도·역할·예상 시간·요약)를 읽는다
##   검증: 필수 항목, 파일 경로, 좌표가 도면 안·올바른 칸인지, 방·문·차종·출동대·규칙 id. 문제는 한글 문장으로 돌려준다

const DIRS := [`, `data/units/ems_params.json`
- 테스트: `test_alley.gd`, `test_apartment.gd`, `test_apt_bots.gd`, `test_campaign.gd`, `test_general.gd`, `test_highrise.gd`, `test_realism.gd`, `test_scenario_loader.gd`, `test_stages.gd`

| 파일 | 줄 | 하는 일 |
| --- | --- | --- |
| [scenario/campaign.gd](../scripts/scenario/campaign.gd) | 79 | 캠페인 뼈대 (data/campaign/campaign.json). 장마다 시나리오를 묶고, 앞 장을 min_grade 이상으로 끝내면 다음 장이 열린다. 진행은 내 기록(결과 파일)의 최고 등급으로 계산한다. 좋은 |
| [scenario/instructor_settings.gd](../scripts/scenario/instructor_settings.gd) | 70 | 교관 설정 (user://instructor.json). 교관이 시작 화면의 '교관 설정'에서 바꾼다. weekly: 이번 주 훈련 시나리오 {scenario: id, note} params: 수치 덮어쓰기 {표 이 |
| [scenario/profile.gd](../scripts/scenario/profile.gd) | 36 | 교육생 프로필 (기획안 8-4 화면 흐름 '프로필(이름·소속)', P11-1). 결과 파일·결과 CSV(교관 제출용)에만 쓰고, 순위는 만들지 않는다 (SOP 113-3.1.6 지도·개선 용도). {name, uni |
| [scenario/scenario_draft.gd](../scripts/scenario/scenario_draft.gd) | 164 | 시나리오 편집기의 데이터 (화면과 분리). 기존 시나리오를 사본으로 불러와 고치고 user://scenarios/에 저장한다. 저장할 때 ScenarioLoader.validate로 검증해 한글 오류를 돌려준다. 기 |
| [scenario/scenario_loader.gd](../scripts/scenario/scenario_loader.gd) | 175 | 시나리오 목록과 검증. 목록: res://data/scenarios/ (기본 제공) + user://scenarios/ (직접 추가). meta(SOP·난이도·역할·예상 시간·요약)를 읽는다 검증: 필수 항목, 파일 |
| [simulation/scenario_variant.gd](../scripts/simulation/scenario_variant.gd) | 88 | 시나리오 변형 (기획안 P9 "발화 세대 번호와 요구조자 배치는 시드로 무작위"): 시나리오 파일의 {F}·{F+1}·{F-1} 토큰을 발화층 숫자로 바꿔 읽는다. "level": "{F+1}"  → 숫자 (따옴표째 |

## M1 건물·문·길찾기

건물 도면 격자·방, 층·세대 변형과 집기, 계단실, 길찾기, 문 열기·파괴, 비상용승강기

- 쓰는 모듈: M0(5), M5(5), M2(3), M11(2), M4(1)
- 쓰이는 곳: S1(14), M7(12), M4(9), M10(7), S2(7), M0(6), M3(5), M9(4), M6(4), M5(3), M8(2), M12(2), M2(2), S0(1), M11(1), S4(1)
- 데이터: 직접 읽는 파일 없음
- 테스트: `test_attack_spot.gd`, `test_building.gd`, `test_door_kind.gd`, `test_door_layout.gd`, `test_door_material.gd`, `test_door_stack.gd`, `test_floor_flow.gd`, `test_passages.gd`, `test_pathfinder.gd`, `test_stair_climb.gd`

| 파일 | 줄 | 하는 일 |
| --- | --- | --- |
| [simulation/door_system.gd](../scripts/simulation/door_system.gd) | 520 | 문 개방·폐쇄·파괴. - 닫힌 문은 지나갈 수 없다 (길찾기에서 막힘). 조가 문 앞으로 가서 열어야 한다. - 잠기지 않은 문: 1명, door_open_s 초. - 잠긴 문: 파괴(강제 개방). 문 앞에 forc |
| [simulation/elevator_system.gd](../scripts/simulation/elevator_system.gd) | 108 | 비상용승강기 (SOP 222, 기획안 4장 2-2·R13): 고층에서 대원을 승강장에서 다른 층 승강장으로 옮긴다. - 화재층 2개층 아래까지만 탄다 (그 위는 계단). 화재층에 가까이 타고 오르면 대원 안전 위반으 |
| [simulation/grid/building_data.gd](../scripts/simulation/grid/building_data.gd) | 360 | 건물 도면 데이터. 층마다 셀 격자(문자 행)와 방(구획) 목록을 가진다. 도면 표시, 길찾기, 그리고 M2 이후 화재 시뮬레이션의 구획 정보로 함께 쓰인다. SHAFT = 승강로 (2026-12-15, 15층 아파 |
| [simulation/grid/pathfinder.gd](../scripts/simulation/grid/pathfinder.gd) | 307 | 셀 격자 길찾기. 층마다 AStarGrid2D를 두고, 다른 층으로 갈 때는 계단을 거친다. 경로는 Vector3i(x, y, 층) 목록이다. 대형 슬롯 탐색 시 살펴볼 최대 셀 수 닫힌 문 등으로 일시적으로 막힌  |
| [simulation/grid/stair_cores.gd](../scripts/simulation/grid/stair_cores.gd) | 130 | 계단실 (P4-5 층·계단 고르기): 층마다 이어진 계단 칸 덩어리 = 계단 하나. 대원이 다른 층으로 갈 때 계단이 둘 이상이면 지휘관에게 어느 계단으로 갈지 묻는다 (급기측·배기측 판단, SSG 4). 그 층의  |
| [simulation/grid/unit_assembly.gd](../scripts/simulation/grid/unit_assembly.gd) | 157 | 층·세대마다 다른 구조와 집기 (기획안 4-2-1, P2-2). "같은 뼈대, 다른 속". 동(건물 JSON의 층 격자·계단실·샤프트)은 그대로 두고, 세대마다 (변형, 집기 세트)를 시드로 골라 끼운다. - 집기  |

## M2 화재·연기

칸 단위 가연물 착화·연소, 방(구획) 2층 연기 모델, 개구부 흐름, 플래시오버·백드래프트

- 쓰는 모듈: M0(2), M1(2), M11(1)
- 쓰이는 곳: M4(25), M3(20), S1(11), M9(10), M7(9), M10(5), M5(4), M0(4), S2(4), M8(3), M1(3), M6(3), M11(2), S4(1)
- 데이터: 직접 읽는 파일 없음
- 테스트: `test_fire.gd`, `test_fire_extras.gd`, `test_fire_literature.gd`, `test_flameover.gd`, `test_nearby_fire.gd`, `test_scba_refill.gd`, `test_smoke_front.gd`, `test_spread.gd`
- 화면 점검(창 띄움): `ui_smoke.gd`

| 파일 | 줄 | 하는 일 |
| --- | --- | --- |
| [simulation/compartment/compartment.gd](../scripts/simulation/compartment/compartment.gd) | 159 | 구획(방) 하나의 화재 상태. 상부 고온층 / 하부 저온층 2층 모델. 이 방의 플래시오버 상부층 온도 (판마다 교재 범위 안에서 정해짐) 천장에서 연기층 하단까지의 깊이 (m) — 방 전체 평균 (연기 부피 ÷ 바 |
| [simulation/compartment/compartment_model.gd](../scripts/simulation/compartment/compartment_model.gd) | 293 | 구획 2층 모델 계산. 1) 연소: 열방출, 산소 소비, 미연소가스·그을음 생성, 화염 기둥(플룸)이 만드는 연기층 2) 개구부 흐름: 연기층이 문 상단보다 내려오면 옆 구획·외부로 넘침, 계단으로 상승, 공기 교환 |
| [simulation/compartment/opening.gd](../scripts/simulation/compartment/opening.gd) | 75 | 구획 사이 또는 구획과 외부 사이의 개구부 (문·창·계단·문짝 없는 통로). PASSAGE = 문짝 없는 통로 (2026-12-15): 늘 열려 있고 천장까지 트였다. 명령·작업의 대상이 아니다 바닥에서 개구부 하단 |
| [simulation/fire_config.gd](../scripts/simulation/fire_config.gd) | 55 | 화재 수치(data/fire/fire_params.json)와 가연물 재질(data/materials/materials.json). 건물 구조에 따라 다른 값 (params[key].by_structure: {구조  |
| [simulation/fire_sim.gd](../scripts/simulation/fire_sim.gd) | 392 | 화재 시뮬레이션 통합. 도면에서 구획·개구부를 만들고, 매 틱 연료 격자와 구획 모델을 진행한 뒤 유리창 파손·플래시오버·단계 변화 같은 사건을 판정해 기록한다. 플래시오버 단계로 표시하는 시간 (초) 이 가시거리  |
| [simulation/grid/fuel_grid.gd](../scripts/simulation/grid/fuel_grid.gd) | 680 | 셀 단위 가연물. 각 셀은 가열 → 착화 → 연소 → 소진 순서로 진행한다. - 옆 셀의 화염과 천장 고온층의 복사열이 열량(dose)으로 쌓이고, 재질별 착화 열량을 넘으면 착화 - 착화 후 열방출률은 ramp_s |

## M3 방수·물·호스·배연

차량 물·소화전·중계 송수, 수관 연장, 관창 주수(직사·분무·3D 펄싱·페인팅), 방수포, 굴절차, 물탱크차 순환, 양압배연

- 쓰는 모듈: M2(20), M5(15), M11(7), M0(7), M6(5), M1(5), M4(2), M10(1), M7(1)
- 쓰이는 곳: M0(7), M7(5), M10(4), S1(4), M8(3), M4(3), S2(2), M11(1), M6(1)
- 데이터: 직접 읽는 파일 없음
- 테스트: `test_aerial.gd`, `test_driver_hose.gd`, `test_exterior_line.gd`, `test_fan_route.gd`, `test_field_work.gd`, `test_hose_fetch_cancel.gd`, `test_hose_first.gd`, `test_hose_leave.gd`, `test_hose_relief.gd`, `test_nozzle.gd`, `test_shuttle.gd`, `test_spray_smooth.gd`, `test_streams.gd`, `test_suppression.gd`, `test_water_block.gd`, `test_water_flow.gd`, `test_water_furniture.gd`

| 파일 | 줄 | 하는 일 |
| --- | --- | --- |
| [simulation/suppression/aerial_system.gd](../scripts/simulation/suppression/aerial_system.gd) | 159 | 굴절차 (기획안 6-1·P9, SOP 207·209·326): 전개해야 쓸 수 있는 고소 방수포와 바스켓 구조. - 전개: 차가 멈춘 자리에서 아웃트리거·붐을 펴는 데 deploy_s가 걸린다. 차를 옮기면 다시 접 |
| [simulation/suppression/foam_system.gd](../scripts/simulation/suppression/foam_system.gd) | 55 | 고발포 주입 (SOP 217-2.6 지하층: 진입이 곤란하고 구조대상자가 없으면 고발포·가스계 약제 주입, 2.7 있을 것 같으면 미분무·살수설비). 지휘관이 고르면(BASEMENT-FOAM-01) 급기구로 거품을  |
| [simulation/suppression/hose_line.gd](../scripts/simulation/suppression/hose_line.gd) | 124 | 수관 한 줄: 펌프차에서 관창을 든 조(조장 = 관창수)까지 깔린 호스와 관창 상태. 주수 형태 (2026-11-30 — 소방전술1 화재1 제11절 12. 3D 주수 기법): PENCIL = 펜슬링(직사 형태로 끊어 |
| [simulation/suppression/monitor_system.gd](../scripts/simulation/suppression/monitor_system.gd) | 187 | 방수포 (기획안 P6·R11, SOP 207-1.1): 펌프차에 달린 대용량 방수포로 밖에서 창·개구부 안을 친다. - 출동대의 펌프차 운전원이 조작한다. 차량에서 사거리(monitor_range_m) 안의 바깥 창 |
| [simulation/suppression/nearby_fire_system.gd](../scripts/simulation/suppression/nearby_fire_system.gd) | 128 | 가까운 불 스스로 대응 (잔불 1번, 2026-12-10 사용자 결정 — docs/decisions.md '잔불정리·재발화 감시' ①): 물 찬 호스를 든 조가 임무 없이 쉬거나(대기·임무 끝) 잔불정리·재발화 감시 |
| [simulation/suppression/shuttle_system.gd](../scripts/simulation/suppression/shuttle_system.gd) | 115 | 물탱크차 순환보수 (SOP 200-3.1.1.3: 수원 확보가 어려우면 현장지휘관이 물탱크차의 순환보수 전술을 지시한다). 시나리오 water: {hydrants_out: [고장 소화전 index], shuttle: |
| [simulation/suppression/vent_system.gd](../scripts/simulation/suppression/vent_system.gd) | 684 | 송풍기 양압배연 (기획안 P3·R11, 소방전술 화재1 배연전술 — 양압배연). 송풍기는 여러 대 — 차마다 실린 수(data/units/vehicles.json ppv_fans). - 바깥 출입문: 운전원 1명이  |
| [simulation/suppression/water_system.gd](../scripts/simulation/suppression/water_system.gd) | 2128 | 물 공급과 방수. - 차량: 탱크 물, 소화전 점령(계속 공급), 물탱크차 → 펌프차 급수 (SOP 200-3.1) - 수관: 펌프차에서 관창 조까지 깔리고, 조가 움직이면 따라 늘어난다. 적재 길이를 넘으면 더 못 |

## M4 위험·특수현상

롤오버 징후, 붕괴, 인접 건물 연소, 추락·안전매트, 가스, 재발화·잔불, 샤프트 수직 확대, 자력 대피, 라이트라인

- 쓰는 모듈: M2(25), M0(16), M5(14), M11(10), M1(9), M6(7), M9(5), M3(3)
- 쓰이는 곳: M0(10), M7(3), M10(3), M3(2), S1(2), M8(1), M1(1)
- 데이터: 직접 읽는 파일 없음
- 테스트: `test_exposure.gd`, `test_falls.gd`, `test_overhaul.gd`, `test_rescue_hazards.gd`, `test_rollover_sight.gd`

| 파일 | 줄 | 하는 일 |
| --- | --- | --- |
| [simulation/evac_system.gd](../scripts/simulation/evac_system.gd) | 226 | 자력 대피 (SOP 212-1.2 입체적으로 발생하는 구조대상자). 시나리오에서 self_evac: true인 요구조자는 화재를 알아차리면(사람마다 alert_s, 없으면 evac_alert_s 뒤) 가장 가까운 바 |
| [simulation/hazards/collapse_system.gd](../scripts/simulation/hazards/collapse_system.gd) | 86 | 노후 벽돌조 붕괴 (SOP 214-1.2, 214-2.5, 205). 화재 건물이 벽돌조이면, 최성기 상태로 오래 탄 구획부터 붕괴가 진행된다. 징후 (205-2.2 폭음·균열음·건물 진동): 진행이 정해진 비율에  |
| [simulation/hazards/exposure_system.gd](../scripts/simulation/hazards/exposure_system.gd) | 319 | 인접 건물로의 연소 확대 (SOP 214-2.4, RECEO의 E). 화재 건물 개구부로 나오는 화염의 복사열이 마주 보는 인접 건물 창을 가열하고, 누적 가열량이 기준을 넘으면 창이 깨지고 실내에 불이 옮겨 붙는다 |
| [simulation/hazards/fall_system.gd](../scripts/simulation/hazards/fall_system.gd) | 312 | 창가 주민 추락과 공기안전매트 (SOP 213-2.4.3), 낙하물 안전구역 (213-2.7.1). 추락: 시나리오에서 window: true인 요구조자가 3층 이상 창가에서 의식이 있을 때 창이 달궈지기 시작하거나 |
| [simulation/hazards/gas_system.gd](../scripts/simulation/hazards/gas_system.gd) | 125 | 난방연료(가스) 차단 (SOP 214-2.2). 시나리오 site.gas: 밸브 위치, 가스레인지 칸, 구획. 밸브가 열려 있으면 가스레인지 칸이 꺼져도 정해진 간격으로 다시 불붙는다 (가스 화염이 계속 공급됨) 열 |
| [simulation/hazards/hazard_system.gd](../scripts/simulation/hazards/hazard_system.gd) | 267 | 특수현상의 징후와 피해 (SOP 210, 교재 제2장 제5절). - 롤오버 징후: 상부층이 플래시오버 온도 가까이(rollover_margin_c) 오르면 천장 화염이 굽이친다 (플래시오버 전조) - 플래시오버: 그 |
| [simulation/hazards/power_system.gd](../scripts/simulation/hazards/power_system.gd) | 118 | 전기 차단 (SOP 200-3.2.1 선착대장 현장 안전조치 — 전기·가스·위험물 차단, SOP 206-2.7 "Off" 등 전원 차단이 확인되지 않은 전기설비에는 주수 금지). 시나리오 site.power: 분전반 |
| [simulation/hazards/rekindle_system.gd](../scripts/simulation/hazards/rekindle_system.gd) | 440 | 잔불정리·재발화 (SOP 202-6). 불씨: 물로 끈 셀에 연료가 남아 있으면 일정 확률로 불씨(심부 화재)가 숨는다. 겉으로는 꺼진 것처럼 보인다 확인 (6.1): 열화상카메라를 든 조장이 그 방에 들어가면 불씨 |
| [simulation/hazards/shaft_system.gd](../scripts/simulation/hazards/shaft_system.gd) | 151 | 배관 샤프트를 통한 수직 연소 확대 (SOP 212-2.3). 건물 shafts: 층마다 같은 자리의 샤프트 구획. 아래층 샤프트 옆 구획이 최성기·플래시오버면 그 층 샤프트에 불·연기가 들어가고(shaft_heat |
| [simulation/lifeline_system.gd](../scripts/simulation/lifeline_system.gd) | 92 | 라이트라인·방향감각 상실 (SOP 217 지하층, 기획안 4장 3-2·R14): 시계가 거의 없는 곳(가시거리 dark_vis_m 미만)에서 라이트라인(유도 로프·조명선) 가까이 있지 않은 조는 disorient_s |

## M5 대원·분대·차량

출동대·조·대원·차량 상태와 이동, 자세·복사열·공기호흡기·행동 불능

- 쓰는 모듈: M2(4), M1(3), M0(2), M11(1)
- 쓰이는 곳: S2(16), M3(15), M10(14), M4(14), M7(11), S1(9), M9(8), M6(7), M0(6), M1(5), M8(4), M11(2), S4(1)
- 데이터: 직접 읽는 파일 없음
- 테스트: `test_crew_and_vision.gd`, `test_crew_draw_spots.gd`, `test_crew_spacing.gd`, `test_crew_trapped.gd`, `test_heat_stop.gd`, `test_numbers.gd`, `test_role_names.gd`, `test_scba_staging.gd`, `test_squads.gd`, `test_unit_layout.gd`, `test_units.gd`, `test_vehicle_block.gd`, `test_vehicle_lane.gd`, `test_vehicle_layout.gd`, `test_walk_smooth.gd`, `test_withdraw_click.gd`, `test_withdraw_heat.gd`
- 화면 점검(창 띄움): `ui_squad.gd`

| 파일 | 줄 | 하는 일 |
| --- | --- | --- |
| [simulation/crew_condition_system.gd](../scripts/simulation/crew_condition_system.gd) | 711 | 대원 상태: 자세, 복사열, 열 스트레스, 공기호흡기, 행동 불능, 열기에 따른 접근 제한. - 연기층이 서 있는 눈높이보다 내려오면 낮은 자세 (느려지고, 고온층 복사를 덜 받는다. SOP 201-3.3) - 복사 |
| [units/crew.gd](../scripts/units/crew.gd) | 100 | 조. 선택과 명령의 기본 단위이다. 분대가 조 하나로 같이 움직이거나(3~4명), 2인 1조로 나뉜다 (2026-11-16 결정 — docs/decisions.md '분대'). 교재의 2인 1조(SOP 201-3.7 |
| [units/firefighter.gd](../scripts/units/firefighter.gd) | 187 | 대원 한 명. 위치는 셀 단위 좌표(셀 중심 = 정수 + 0.5)이다. 팀장 (분대 지휘관): 분대원 옆에서 통솔하고 무전·질문 카드의 주인이 된다 (2026-11-16 결정, 편성 파일 officer) 직전 틱의  |
| [units/squad.gd](../scripts/units/squad.gd) | 25 | 출동대 (예: 진압1, 구조1). 분대는 조 하나로 같이 움직이고, 4명 분대는 2인 1조 둘로 나눌 수 있다. 선착 (처음부터 현장) / 후착 (지원·후속 도착). 후착 진압대는 명령칸이 다르다 (포위·경계관창)  |
| [units/unit_system.gd](../scripts/units/unit_system.gd) | 529 | 현장의 모든 출동대·조·대원을 관리하고 이동 명령을 처리한다. 각 객체는 id를 배열 인덱스로 쓴다. 보행 속도 (셀/초) vehicle_stats: data/units/vehicles.json (차종 -> 제원)  |
| [units/vehicle.gd](../scripts/units/vehicle.gd) | 190 | 소방 차량 (펌프차·물탱크차). 위치는 차량 중심의 셀 좌표이다. 제자리에서 돌지 않는다: 차체 방향(heading) 그대로 전진·후진만 한다. 회전반경을 고려한 방향 전환은 교차로가 있는 지도에서 추가한다 (M8) |

## M6 요구조자·구조·구급

요구조자 배치·노출, 인명검색·발견, 업어 나오기, 구급 분류·처치·이송

- 쓰는 모듈: M5(7), M0(4), M1(4), M2(3), M10(2), M11(2), M9(1), M3(1)
- 쓰이는 곳: M4(7), M3(5), S2(5), M7(4), S1(4), M8(3), M0(3), M9(2), M10(2), M11(2)
- 데이터: 직접 읽는 파일 없음
- 테스트: `test_dropoff.gd`, `test_ems.gd`, `test_ems_transport.gd`, `test_hospital_split.gd`, `test_search_heat.gd`, `test_search_hose.gd`, `test_search_sweep.gd`, `test_victim_discovery.gd`

| 파일 | 줄 | 하는 일 |
| --- | --- | --- |
| [simulation/ems_system.gd](../scripts/simulation/ems_system.gd) | 907 | 구급대 현장처치·이송·인계 (SOP 400 구급 공통, 402 중증도 분류). 구조된 사람(밖으로 나온 요구조자)은 환자가 된다. 구조 때 상태로 중증도를 나눈다: 긴급(의식 잃음) / 응급(의식은 있지만 노출이 크 |
| [simulation/rescue_system.gd](../scripts/simulation/rescue_system.gd) | 965 | 요구조자, 인명검색, 구조(운반). - 배치: 시나리오가 정한 방 안의 인명검색 중점지역(침대 옆·창가·출입구·구석) 중 시드로 정한다 (SOP 202-4) - 생존: 호흡 높이의 연기(독성)·열 노출량(FED)이  |
| [units/victim.gd](../scripts/units/victim.gd) | 70 | 요구조자. 연기(독성)와 열 노출량이 쌓이면 의식을 잃고, 더 쌓이면 사망한다. 발견되기 전에는 지휘관 화면에 나타나지 않는다. 독성·열 노출량 (FED). 합이 1이면 의식 잃음 업고 있는 조 (-1: 없음) 구조 |

## M0 뼈대·게임 흐름

EventBus·GameManager 오토로드, 고정 틱 시계, SimWorld(한 틱의 순서 — 모든 시뮬레이션 시스템을 묶는다), 다시 하기, JSON·수치 표 읽기

- 쓰는 모듈: M4(10), M7(8), M3(7), M9(6), M5(6), M1(6), M10(5), M2(4), M6(3), M11(2), M12(2), M8(1)
- 쓰이는 곳: S2(35), S1(22), M4(16), M7(14), M10(10), S0(7), M9(7), M12(7), M3(7), S3(7), M11(6), M1(5), M6(4), S4(4), M8(3), M5(2), M2(2)
- 데이터: `data/cards/card_params.json`, `data/cards/cards.json`, `data/command/phase_params.json`, `data/command/radio_params.json`, `data/command/safety_params.json`, `data/command/survey_params.json`, `data/commands.json`, `data/fire/fire_params.json`, `data/fire/hazard_params.json`, `data/materials/materials.json`, `data/units/ems_params.json`, `data/units/equipment.json`, `data/units/firefighter.json`, `data/units/vehicles.json`
- 테스트: `test_replay.gd`, `test_sim_clock.gd`, `test_time_axis.gd`

| 파일 | 줄 | 하는 일 |
| --- | --- | --- |
| [autoload/event_bus.gd](../scripts/autoload/event_bus.gd) | 20 | 전역 시그널 허브. 시스템 간 직접 참조 대신 이 노드의 시그널을 통해 통신한다. (예: 시뮬레이션 → 평가, 지휘 계층 → UI) 선택된 조 목록이 바뀌었을 때 (조 id 배열) 선택된 차량 목록이 바뀌었을 때 ( |
| [autoload/game_manager.gd](../scripts/autoload/game_manager.gd) | 50 | 게임 전역 상태 관리. 씬을 다시 불러와도(F5·다시 하기) 남아야 하는 값을 갖는다. 플레이할 시나리오 경로 (시작 화면에서 고른다) true면 시작 화면 없이 scenario_path로 바로 시작한다 (다시 시작 |
| [simulation/json_data.gd](../scripts/simulation/json_data.gd) | 17 | JSON 데이터 파일 읽기. 파일을 읽어 파싱한 값을 반환한다. 실패하면 오류를 남기고 null을 반환한다. |
| [simulation/param_table.gd](../scripts/simulation/param_table.gd) | 19 | {"키": {"value": 값, "source": ...}} 형식 수치 표 (예: data/units/firefighter.json) |
| [simulation/replay.gd](../scripts/simulation/replay.gd) | 48 | 다시 하기: 같은 시나리오를 처음부터 다시 만들고, 기록된 명령을 내린 틱에 그대로 넣으며 target 틱까지 빠르게 진행한다. 시뮬레이션은 결정론적이므로(시드 난수만 쓴다) 그 시점의 상태가 원래 판과 같아진다.  |
| [simulation/sim_clock.gd](../scripts/simulation/sim_clock.gd) | 37 | 고정 틱 게임 시계. 화면 프레임과 무관하게 일정한 간격(TICK_DT)으로 시뮬레이션을 진행시킨다. 같은 명령을 같은 틱에 넣으면 항상 같은 결과가 나오도록 하는 결정론의 기반이다. 프레임이 크게 밀렸을 때 한 번 |
| [simulation/sim_world.gd](../scripts/simulation/sim_world.gd) | 1535 | 시뮬레이션 전체 상태. 화면 노드에 의존하지 않는다. 명령은 issue()로 받아 다음 틱 시작 시 실행하고 기록한다. 한 틱의 순서: 명령(투입·지연 판정) → 문 작업 → 열기 접근 판정 → 진입 통제 → 이동  |
