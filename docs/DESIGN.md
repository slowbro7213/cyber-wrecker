# CyberWrecker — 시스템 설계 (프로토타입 뼈대)

Godot 4.7 / GDScript / Forward+ (D3D12). 모든 씬 노드는 코드로 조립한다(`scenes/main.tscn`은 진입점만).
이 문서는 **현재 동작**을 적는다. 규칙·작업 절차는 [AGENTS.md](../AGENTS.md), 세계관은 [STORY.md](STORY.md). 수치의 원본은 `Balance`와 각 DB이고, 여기 적은 수치는 이해를 돕는 예시다. 변경 이력은 [CHANGELOG.md](CHANGELOG.md)에 남기고 여기 쌓지 않는다.

## 1. 폴더 구조

```
autoload/         EventBus(전역 시그널 허브), GameState(영속 상태 + 규칙 + 저장/로드)
scripts/core/     순수 로직: Balance(모든 수치), StatBlock, Combat(피해/드랍), PickupState(자원 픽업 규칙), Overclock, LeftoverReveal, Layers, GameSettings, PlayerId
scripts/data/     *_db.gd 정적 데이터: 무기, 스킬트리, 영감 카드, 청구 품목, 기록물, 부관 대사, 힌트, 엔딩 판정,
                  동 평면(BuildingPlanDB), 세대 평면(UnitPlanDB), 조각 키트 메쉬(InteriorModelDB), 외관(FacadeDB)
scripts/world/    Building(조각 생성·층 진행), BuildingCore(계단홀·계단·엘리베이터), Destructible(조각·겹),
                  표면·꾸미기, 외피 외관(FacadeShell·FacadeLayout), 자원(PickupField·PickupMeshes), 캠프(부관·제조기), 조명, 연출
scripts/player/   Player(이동/시점/상호작용) + 컴포넌트(공격, 드론, 오버클럭, 로봇개, 1인칭 무기, 공격 화면 반응)
scripts/ui/       HUD, 캠프·제조 메뉴, 스킬트리, 팝업(상태·결과·카드·일시정지·설정·선택), UiKit, LineBreakLanguage(한글 줄바꿈)
scripts/main.gd   하루 사이클 상태 머신 + 씬 조립
localization/     Godot 번역 CSV (keys, ko, en), 영역별: skills, weapons, shop, cards, lore, endings, adjutant, stats, ui — AGENTS.md §4.6
tests/            GUT — unit/, integration/(하루 사이클 흐름), hooks/(세이브·설정 경로 격리)
tools/            balance_sim/(AGENTS.md §8), perf/·pickups/(AGENTS.md §5·§9.5), blender/(규칙은 AGENTS.md §9, 설치·키트 목록은 tools/blender/README.md)
assets/           3D 에셋 (Git LFS): models/, textures/, materials/, shader/
resources/        게임 데이터 리소스(.tres): feedback/(공격 화면 반응 ImpactFeedback, 사건 화면 반응 ScreenFeedback)
```

## 2. 핵심 원칙

AGENTS.md §4: 데이터 주도, `GameState` 단일 상태 소유, `EventBus`로 느슨한 결합, 순수 로직 분리.

## 3. 스탯 시스템

`(base + Σadd) × (1 + Σmul)`에 `STAT_MIN` 하한을 적용한 뒤 `STAT_SCALE`의 최종 배율을 곱한다.

모디파이어 출처: **장착 무기 + 스킬 + 영감 카드 + 아이템(레벨 × mods)** (+ 오버클럭 지속 중 `Overclock.active_mods`). 변경이 생기면 `GameState.recalc_stats()`가 전체를 다시 계산한다.
형식은 `{"add": {"damage": 4}, "mul": {"attack_speed": 0.1}}`이다.

## 4. 하루 사이클 (main.gd)

```
CAMP(캠프 자유 이동) ─[1층 로비 엘리베이터 카 안 진입 = 하루 시작, 작업층 엘리베이터 앞으로 워프]→ WORKING ─[에너지 0 / 카 안 버튼 → 로비]→ REPORT (영감 카드 → 저장 + 결과 팝업) ─[캠프 복귀]→ CAMP (충전)
  └─[AI 부관 좌클릭]→ 캠프 메뉴 (닫으면 다시 자유 이동)
                                            └─[전 층 철거]→ ENDING
```
- **CAMP**: UI 없이 시작한다. 에너지 완충, 소모 없음.
  - AI 부관(`AdjutantNpc`) 좌클릭 → `CampMenu`(스킬트리 / 청구). 청구는 `ShopDB.TABS` 서브탭(장비 / 모듈 / 장치)으로 나뉘고 아이템의 `tab` 필드로 정한다 (분류는 `TODO(기획)` 임시안, 장치는 비어 있음).
  - 제조기(`Fabricator`) 좌클릭 → `WeaponCraftMenu`. 스킬 '제조술'(`unlocks` = `weapon_crafting`) 전에는 잠겨 있다(빨간 램프, 클릭 시 부관 안내).
  - 두 메뉴 모두 항목을 `ItemCard` 행렬로 놓는다: 미리보기(색 사각형, 무기에 `model` GLB가 있으면 `ModelPreview` 턴테이블) + 이름표 + 버튼·요구 자원. 상세 효과·설명은 마우스오버 `SkillTooltip`에만 뜬다.
  - 상태(`StatusPopup`)는 캠프에서만 HUD 좌상단 [상태] 버튼이나 Tab으로 연다. 작업이 시작되면 버튼을 숨긴다.
  - 하루 결산은 부관 로그와 메뉴 상단에 표시된다.
- 조준점(흰 점)은 조작이 가능하면 항상 표시된다. 공격 반경 원과 헤드램프는 WORKING일 때만.
- **조명**(`LightingRig`): 캠프는 하늘 환경광 + 태양. 작업 중(실내)은 어두운 단색 환경광 + 강한 태양 + 글로우로 볕이 드는 곳과 안 드는 곳의 명암 차를 키우고, 헤드램프가 최소 조명이다. Forward+에서 SSAO·SSIL·SSR·SDFGI를 켠다. 얇은 슬래브로 빛이 새지 않게 SDFGI 칸을 잘게 하고 바이어스를 낮췄다(`LightingRig.SDFGI_*`, 벽 윗단 모서리에 약한 누광은 남아 있다).
- **WORKING**: 상시 에너지 소모(`energy_drain`/초) + 공격당 소모.
- **REPORT**: 에너지가 0이 되면 대기 중인 영감 카드를 먼저 모두 고르게 한 뒤 저장하고 `DayReportPopup`을 띄운다(일시정지). 내용은 `GameState.day_report()`: 이번·누적 철거량, 획득·보유 철거 경험치, 재질별 파괴 수(천장/벽/창문/문, 겹 단위), 자원마다 이번 습득량 | 현재 보유량. [캠프 복귀] → CAMP.
- 영감 카드와 기록물 열람은 모달이고 게임을 일시정지한다. 영감 카드는 작업 도중 조건을 채워도 HUD 로그만 띄우고, 하루가 끝날 때 결과 팝업 직전에 고른다 (효과도 그때부터).
- ESC(자유 이동 중) → `PauseMenu`: SceneTree 전체 일시정지. [게임 이어하기], [설정], [게임 종료](저장 후 종료).
- **설정**(`SettingsPanel`, `GameSettings`, `user://settings.cfg`, 세이브와 분리). 탭 세 개:
  - 게임플레이: 언어(`locale`, 한국어/English, 기본 ko, `apply_locale`), 마우스 감도(0.1~3.0)
  - 비디오: 화면 모드(창 / 전체 화면), 해상도(창 모드만, 모니터 사용 가능 영역에 들어가는 것만), 밝기(50~150%, 3D 화면의 `Environment.adjustment_brightness`를 `LightingRig`가 적용, UI는 그대로)
  - 오디오: 마스터 볼륨(0~100%, Master 버스, 0이면 음소거, `apply_audio`). 아직 게임에 소리는 없다.

  모든 항목은 고르거나 슬라이더를 움직이는 즉시 반영·저장한다 ([적용] 버튼 없이 [뒤로]만 있다). 창 적용(가운데 정렬)은 화면 모드·해상도를 바꿀 때만 한다. 반영할 때마다 `EventBus.settings_applied`를 보낸다. 게임 시작 시에도 적용한다. 언어를 바꾸면 고정 문구는 바로 바뀌고, 조합 문구는 다음 갱신(메뉴를 열 때, 매 프레임 HUD) 때 바뀐다. 이미 뜬 부관 로그·연출 글자는 그대로다. 언어·감도·밝기·볼륨은 내장 실행에서도 적용된다. 기본값은 개발용 **2560×1440 창 모드**(`GameSettings.DEFAULT_*` = project.godot의 `window_width/height_override`). 저장된 해상도가 모니터에 안 들어가면 들어가는 것 중 가장 큰 것으로 바꾼다.

- **터미널 UI**: GNU Unifont 18.0.02 원본 OpenType 글꼴(`assets/fonts/unifont-18.0.02.otf`, SIL OFL 1.1)을 사용한다. 한·영 2:1 고정폭의 16픽셀 도트 자형이다. 시스템 글꼴 대체는 꺼 두어 OS마다 같게 보이고, 게임에 나오는 모든 글자가 글꼴에 있는지는 `test_font_coverage.gd`가 검사한다. 공용 테마(`UiKit.theme()`)는 `UiKit.install_theme()`이 Godot 기본 테마에 합쳐 CanvasLayer 아래 HUD·메뉴·팝업까지 적용된다. 한글은 띄어쓰기 단위로 줄을 바꾼다: `LineBreakLanguage`(main의 자식)가 글자 노드(Label, Button, RichTextLabel, Label3D 등)의 `language`에 ICU 태그 `ko@lw=phrase`를 넣는다 (기본 규칙은 음절마다 끊는다). 한 줄보다 긴 낱말은 `AUTOWRAP_WORD_SMART`가 낱말 안에서 끊는다. AI 부관 대사, 기록물·엔딩 팝업과 스킬 설명창은 검은색 무테 직사각형이다. 흰색은 일반 정보, 노란색은 주의·선택 가능, 초록색은 완료·습득, 빨간색은 오류·부족 상태에 쓴다.
- **오픈소스 라이선스**는 일시정지 메뉴에서 스크롤로 열람한다. 타이틀이나 엔딩에서도 `scenes/open_source_licenses_screen.tscn`을 자식으로 추가한 뒤 `open()`으로 열 수 있다. 닫으면 이전 일시정지 상태와 마우스 모드가 복원된다. GNU Unifont의 저작권 고지와 SIL Open Font License 1.1 전문은 `assets/fonts/OFL-Unifont.txt` 원문을 읽어 표시한다. 배포 프리셋의 비리소스 포함 필터에는 이 파일 경로와 추가된 원문 파일 경로를 넣는다.

## 5. 건물 / 철거 진행

- **35층**(`FLOOR_COUNT`), **계단식(홀식) 동**: 가운데 코어(계단홀 + 엘리베이터 + 계단실) 양옆에 32평형(전용 84㎡급) **2세대**. 두 현관문이 계단홀을 사이에 두고 마주 본다. 동 배치는 `BuildingPlanDB`, 세대 평면은 `UnitPlanDB`이고, 평면도는 각 파일 상단 주석에 있다.
  - **게임용 과장**: 평면 데이터는 실제 치수(도면 좌표)이고, 월드에서 수평 `Balance.PLAN_SCALE`(1.4, 면적 약 2배), 세로 `HEIGHT_SCALE`(1.25)을 곱한다. 분할 기준도 같은 배율이라 조각 수·id는 배율과 무관하다.
  - 서쪽 A호 = **판상형(1자, 3베이)**, 동쪽 B호 = **타워형 ㄴ자**(좌우 반전). B호 ㄴ자의 빈 칸이 계단실이다. 세대마다 방 3, 욕실 2, 거실·식당 → 주방 → 대피공간, 안방 발코니, 현관, 복도.
  - 천장고 2.875m(`CEILING_HEIGHT`), 슬래브 0.2m, 층고 3.075m(`FLOOR_HEIGHT`).
- **코어**(`BuildingCore`, 파괴 불가 WORLD): 1층~작업층에 홀 슬래브와 코어 벽. 작업층은 홀·계단실·샤프트 위에 임시 지붕. 층을 철거하면 그 층 코어를 걷어낸다.
  - 1층 남쪽 로비문. 캠프 동안 엘리베이터 카는 로비에 문을 열고 서 있고, **카 안**의 노란 표시에 들어서면 하루가 시작되고 **작업층 엘리베이터 앞(`hall_spawn()`)으로 곧바로 워프**한다 (사용자 결정, 문 앞은 트리거가 아니다). 워프한 플레이어는 엘리베이터가 아니라 **층 중앙(`BuildingPlanDB.floor_center()`) 쪽을 바라본다** (사용자 결정, `Player.look_toward`). 아래층·로비로 워프할 때도 같다.
  - **계단**: 반 층마다 꺾이는 2단 계단. 충돌은 경사로, 단 모양은 MultiMesh. **플레이어는 계단을 쓸 수 없다** (사용자 결정): `BuildingCore._stair_block`이 층마다 층 참을 뺀 계단 구간을 보이지 않는 상자(`stair_block_volume()`)로 채운다. 상자는 둘레 벽 안쪽이라 계단실 쪽 벽 겹도 조준할 수 있고, 벽을 부순 틈으로도 못 들어간다. 상자 둘레 구역(`stair_block_zone()`)에 들고 날 때 `EventBus.stair_block_changed(층, 안에 있음)` → HUD 중상단 "엘리베이터로 이동하세요"(1층) / "현재 층에서 작업하세요".
  - **엘리베이터**(`Elevator`, AnimatableBody3D): 정지층은 1층과 작업층(철거 완료 후 내려가기 전에는 아래층도). 카 안 버튼은 카를 움직이지 않고 `car_button_pressed`만 알리고, main이 워프로 처리한다 (사용자 결정): 로비(캠프)에서는 하루 시작, 작업 중에는 **로비로 워프 + 그날 작업 종료**(남은 에너지와 무관, 결과 팝업 → 캠프), 층 철거 완료 후 내려가기 전(아래층 정지가 열려 있음)에는 선택 팝업(`ChoicePopup`: 로비로 / 아래층으로, Esc·닫기는 취소)을 연다. 승강장 버튼(`ClickPanel`)으로 카를 부를 수는 있다. 승강장 문은 카가 서 있을 때만 열리고, 정지층이 아닌 층의 승강기 문은 벽이다.
  - **외곽 이탈 차단**: 작업층 외곽선(`BuildingPlanDB.outline()`) 바로 바깥의 보이지 않는 벽.
- **조각 분할**: 천장은 평면 직사각형을 타일로, 벽은 개구부 기준으로 자른 뒤 열로 나눈다 (`CEILING_TILE_MAX`, `WALL_SEG_MAX`). 개구부가 없는 열은 바닥부터 천장까지 한 조각이다. 개구부 열은 문 + 인방 / 허리벽 + 창 + 인방 / 큰 창 + 인방으로 구성한다. 벽이 없는 곳(복도 입구, 거실↔주방, 거실↔현관)은 트인 통로다. 조각 id 형식은 AGENTS.md §6.2.
- **재질**: ceiling / wall / window(유리) / door(목재). 재질별로 HP(문 15 = `Balance.PIECE_HP_BY_MATERIAL`, 창은 아래 단계 HP, 겹 조각은 아래 겹 HP), 드랍 테이블, 철거량이 다르다.
- **단계 조각**(`Balance.PIECE_STAGES`): 창(발코니 미닫이 포함)은 유리 1 → 틀 5 두 단계다 (사용자 결정). 피해는 앞 단계부터 깎이고 깨고 남은 피해는 다음 단계로 넘어간다 (`Destructible.stage()`, `hp`/`max_hp`는 지금 단계 값). 유리 단계가 깨지면 유리 표면을 뺀 메쉬로 바꾸고(`InteriorModelDB.STAGE_MATERIALS`, `InteriorDressing.stage_meshes`) 유리색 파편과 함께 유리 자원을 굴린다 (`stage_broken`, 단계 항목의 `drops`, `Balance.drop_table`, '행운' 포함). 나머지 자원(골재·고무)과 철거량은 틀이 깨져 조각이 부서질 때 준다 (사용자 결정). 충돌·조준 상자는 유리가 깨져도 그대로다. 일격은 남은 단계까지 모두 깎는다 (`remaining_hp`).
- **겹 구조**: 자리마다 두께 방향으로 겹을 나눈다 (전체 두께 그대로).
  | 대상 | 겹 (바깥 → 안) | 표면 |
  |---|---|---|
  | 천장 슬래브 (`CEILING_LAYERS` 3) | 상부 / 중앙부 / 하부 | 상부 윗면 바닥 마감, 하부 아랫면 천장 마감, 나머지 골조 |
  | 외벽 (`EXTERIOR_WALL_LAYERS` 3) | 겉 / 속 / 안 | 겉 바깥면 외벽 마감, 안 실내면 내장, 나머지 골조 |
  | 계단홀(코어)에 닿는 벽 | 외벽과 같은 3겹 | 홀 쪽 면은 외벽 마감 대신 골조 (사용자 결정) |
  | 세대 안 칸막이벽 (`INTERIOR_WALL_LAYERS` 2) | 양쪽 | 각 겹의 실내면 내장, 맞붙은 면 골조 |
  | 문·창 | 1겹 | 키트 메쉬 |
  - 벽 종류는 중심선 양옆이 세대 안인지로 판정한다 (`Building._classify_wall`). 표면 표는 `Building.WALL_SKINS`/`CEILING_SKINS`, 머티리얼은 `SurfaceMaterials`(interior_surface 셰이더의 face 세트로 한 방향 면만 마감).
  - 겹 밖 구조 표면: 코어 홀 벽 = 민트 도장 + 징두리(건물 바깥 면만 외벽 마감), 홀 슬래브·계단 = 테라조 + 천장재, 아래층 외피 = 외관(아래 "외관"), 승강장 문·카 바닥 = 도장 강판. 클릭 버튼과 캠프는 단색.
  - 외벽·코어에 닿는 벽의 맨 윗줄 조각은 위층 바닥(`FLOOR_HEIGHT`)까지 올린다. 슬래브가 벽 중심선까지만 덮어서, 이렇게 해야 천장 겹을 깨도 외벽 위로 하늘이 보이지 않는다. 칸막이벽은 `CEILING_HEIGHT`까지.
  - **보로노이 파쇄**: 벽·천장의 첫 유효 타격을 겹의 평면에 투영해 연속벽과 천장은 겹당 16셀, 개구부 위·아래의 벽은 각 조각의 겹당 4셀로 분할한다 (`VoronoiCells`, 사용자 결정). 각 셀의 최대 HP는 `Balance.layer_hp`의 겉면 20 / 가운데 30이다. `FractureSurface`는 셀이 처음 피해를 받은 공격의 중심을 겹 평면에 투영해 저장한다. HP 손실률이 커지면 잔균열이 늘고, 그 중심에서 큰 타격 균열이 점차 드러난다. 0 HP가 되면 해당 셀을 파편으로 떼어 내고 충돌을 끈다. 모두 부서져야 해당 겹의 철거량·자원을 지급한다 (× 1/겹 수, `Destructible.share`).
  - 자동 공격·충격파는 반경 안에서 보이는 셀마다 피해를 적용한다 (`AttackController.query_cell_hits`). 앞 겹이 가리는 부분을 빼므로 구멍을 통해 범위 안에서 드러난 뒤 겹 셀도 맞는다. 셀을 깨고 남은 피해는 타격 위치에서 다음으로 남은 뒤 겹으로 넘어간다. 일격은 맞은 셀의 남은 HP를 깎는다.
  - 현재 층의 부분 파괴는 첫 타격의 로컬 좌표와 셀별 HP로 저장한다 (`fractures`). 겹이 철거되면 부분 기록을 지우고 기존 파괴 ID에 넣는다. 이전 세이브에는 부분 기록이 없어도 로드된다.
  - 같은 평면·두께의 벽 또는 천장 조각이 완전히 떨어지면 이웃 겹의 맞닿았던 구간을 각진 파단면으로 그린다 (`FractureSeam`). 아직 타격하지 않은 겹과 이미 분할된 셀 모두 해당한다. 파단면은 최대 4.5cm 깊이의 렌더 형상이며, 셀의 충돌·공격 판정에는 기존 형상을 쓴다. 불러올 때는 파괴 ID로 노출 구간을 복원한다.
  - 치명타로 벽·천장 셀이 피해를 입으면 일반 가루 양에 알갱이 24개를 더한다. 충격파 등으로 여러 셀이 동시에 피해를 입으면 각 타격점에 최소량을 먼저 배정하고, 남는 양을 요청량에 따라 나눈다. 한 틱에 모두 담기 어려우면 다음 물리 틱에서 이어서 방출한다.
  - 표면 균열은 바탕 재질의 색을 어둡게 하고 주변광 차폐와 거칠기를 높인다. 표면과 같은 조명을 받으며, 균열 자체는 셰이더 마스크로 표현한다.
  - 벽·천장 셀이 HP를 잃으면 `ConcreteGrit`이 타격점에서 불투명한 가루를 짧게 쏟는다. 알갱이의 크기는 6~19mm이며 일부는 맞은 직후 표면 앞에서 떨어진다. 가루의 양은 깎인 HP에 따라 늘어나며 셀당·물리 틱당 상한을 둔다. 타격마다 좁은 줄기, 넓은 부채꼴, 두 번 나뉘어 쏟아지는 모양 중 하나를 고른다. 맞은 면의 텍스처와 마감 색을 작은 캐시 이미지에서 샘플링한다. 작업층 방출기 하나가 입자를 재사용하며 GPU에서 낙하와 바닥 한 번 튀기를 계산한다. 가루는 착지 후 사라진다.
  - 같은 타격점에서 `ConcreteDust`가 미세 분진을 퍼뜨린다. 마감 면은 고운 모래색, 노출 콘크리트 면은 어두운 회색이다. 노출 콘크리트에서 떨어지는 알갱이에도 밝기 하한을 둔다. 깎인 HP가 많을수록 분진을 더 많이 뿌리고, 동시 타격에서는 배정받은 가루 양에 맞춰 제한한다. 심플렉스 노이즈로 밀도와 가장자리가 불규칙하게 변하는 분진 덩어리를 반투명 빌보드로 그린다. 분진은 표면에서 멀어지며 옆으로 흩어지고 공중에서 사라진다.
  - 선형 잔균열은 두 가지, 큰 타격 균열은 다섯 가지 모양 중 하나를 고른다. 큰 균열은 거미줄형 두 가지, 중심이 잘게 깨지는 밀집 방사형, 굵은 줄기에서 가지가 갈라지는 형태, 불규칙한 판 경계가 벌어지는 형태다. 파쇄 셀의 잔균열은 각진 선분으로 생성한다. 큰 균열의 끝은 폭이 선형으로 좁아지고, 밀집 방사형 중심은 다각형 외곽선을 쓴다. 셰이더는 저장된 타격점 좌표를 해시해 두 모양을 독립적으로 정한다. 같은 겹에서 같은 타격점이 기록된 셀과 그 파편은 같은 모양을 유지한다. 타격점 정보가 없는 일반 손상 재질은 오브젝트 위치로 선형 모양을 고른다.
  - 떨어진 셀은 작업층 바닥에 착지하면 셀 안에서 다시 보로노이로 `Balance.DEBRIS_FRAGMENTS_MIN`~`MAX`(4~6) 파편으로 쪼개져(`FractureSurface.cell_fragments`, 너무 작은 셀·파편은 `DEBRIS_FRAGMENT_MIN_AREA`로 제한) `DEBRIS_SCATTER`만큼 흩어진다 (사용자 결정: 착지 때 쪼갬). `FloorDebris`가 파편을 6m 구역 × 표면 재질별 불투명 정적 메쉬로 모은다. 낙하 중인 셀과 착지 파편은 깨지기 전 월드 좌표와 방향으로 표면을 투영해(interior_surface 셰이더 `baked_projection`, 정점 `CUSTOM0` = 원래 월드 위치 + 균열, `CUSTOM1` = 원래 방향 회전) 도장·징두리·외벽 띠 등 원래 마감을 유지한다 (사용자 결정). 균열은 떨어질 때 값(0.95)으로 고정한다. 잔해는 충돌체·그림자 없이 현재 실행에서 유지되며, 하강 보너스 또는 마지막 층 엔딩 전환 때 낙하 중인 셀과 함께 걷어낸다.
- **조각 꾸미기**(`InteriorDressing`, 메쉬 정의 `InteriorModelDB`): 벽 조각의 자식으로 interior 키트 메쉬를 붙이고, **조각이 파괴되면 같이 사라진다.** 충돌·조준 판정은 상자 그대로다.
  - 문·창 조각은 상자 대신 메쉬로 그리고(`Destructible.use_model`) 문틀은 장식(`add_decor`)이다. 폭은 조각 폭이고(긴 개구부는 조각 2개), 실내 쪽(`BuildingPlanDB.unit_at`)을 향한다.
  - 손상(HP 절반 이하) 때는 표면 재질만 바꾼다 (`InteriorModelDB.DAMAGED_SWAPS`). 창 유리는 HP 1 단계라 금 간 상태 없이 바로 사라지고, 금 간 유리는 욕실 문 간유리에서만 보인다.
  - 천장 몰딩: 맨 윗줄 벽 조각의 내장 마감 겹, 실내 쪽 면마다 한 번 (`InteriorDressing.finish_sides`).
- **외관**(`FacadeDB` 데이터, `FacadeLayout` 배치 계산, `FacadeShell` 그리기, apartment 키트): 사용자 결정으로 외피 층에만 키트를 쓴다. 작업층 외벽은 조각 그대로이고 색 띠만 같다.
  - 색 띠: 외벽 조각마다 조각 중심으로 고른다 (`FacadeDB.band_for`, `wall_layout` 항목의 `band`). 세대·면별 색(A 크림, B 회색, 옆면 밝은 회색), 거실 전창 둘레 강조 띠(갈색), 코어 바깥 면은 진갈색(`CORE_BAND`, `BuildingCore`). 띠 경계 = 조각 경계라 작업층과 외피가 이어진다. 색은 `SurfaceMaterials`의 `band`(키트 `MAT_Panel_*` 색)로 입힌다.
  - 외피(`FacadeShell.rebuild`, 외피를 낮출 때마다): 외벽 바깥 겹 조각 자리마다 바깥 면을 그리고(층 종류별 메쉬 1개를 MultiMesh로), 창 조각 자리에는 작업층과 같은 내피 키트 창 메쉬를 놓는다. 창 너머는 어두운 상자, 볼록 모서리는 두께 절반 기둥으로 메운다.
  - 저층부(`STONE_FLOORS` = 2): 1층·2층은 석재(1층 화강석 걸레받이), 코어 바깥 면도 석재로 덮는다. 2층 위에 석재 코니스(외곽선 변마다 늘여 놓음 + 모서리 모듈). 상가는 없다 (사용자 결정: 주거 로비).
  - 공동현관: 1층 코어 로비문 앞에 키트 포털(문 없음, 안쪽 폭이 로비문보다 넓다). 포털 기둥만 충돌이 있다. 로비 간판(Label3D)은 포털 위.
  - 외피 층이 조각 층이 되면(내려감) 그 층의 외관은 조각으로 바뀐다. 1·2층 석재와 포털은 그 층들이 외피일 때만 보인다.
- **철거 완료**: 현재 층(2세대 합계)의 조각을 **모두** 부숴야 한다 (`FLOOR_CLEAR_RATIO` 1.0, 사용자 결정). **현재 층 조각만** 공격할 수 있다.
- **아래층으로는 직접 내려간다** (사용자 결정). 마지막 층이 아니면:
  1. `GameState.mark_floor_cleared()`(`floor_clear_pending`, 저장됨)로 기다림 상태. `current_floor`는 그대로라 공격 대상이 없다. HUD 중상단 "철거 완료, 아래층으로 이동하세요"(`Hud.FLOOR_CLEARED_TEXT`)와 동시에 화면 가장자리가 노랗게 한 번 점멸한다 (`Hud.FLOOR_CLEARED_FEEDBACK`). 남은 잔해 안내는 끈다.
  2. `BuildingCore.open_descent()`: 그 층과 아래층의 계단 막이를 풀고, 아래층을 엘리베이터 정지층에 넣는다. 아래층 참에서 그 아래 계단으로는 여전히 못 간다.
  3. 계단으로 내려가면 main이 매 프레임 `Building.is_descent_reached(발 위치)`를 확인한다 (철거한 층 바닥보다 `DESCENT_DEPTH` 아래, 계단 구간 밖). 엘리베이터 카 안 버튼 → 선택 팝업에서 아래층을 고르면 바로 4로 가고 아래층 엘리베이터 앞으로 워프한다.
  4. `Building.descend()`: 위층 코어 자리에 파편을 튀기고 철거 완료 보너스(`Balance.FLOOR_CLEAR_BONUS`, 습득 스탯과 무관)를 homing 픽업(`PickupField.spawn`)으로 떨어뜨린다 (습득 반경·회수 드론 없이 플레이어에게 날아온다). → `advance_floor()` → `_stream_floors()`(계단 막이·정지층 원래대로) → `EventBus.floor_descended` → HUD "철거 완료 보너스 획득!"와 동시에 가장자리 노란 빛이 짧게 3번 점멸 (`Hud.FLOOR_BONUS_FEEDBACK`), 떨어짐 복귀 지점과 로봇개를 새 작업층으로.
  - 내려가기 전에 하루가 끝나면 다음 날 `_start_work`에서 `descend()`를 먼저 부른다. 마지막 층(1층)은 완료 즉시 `advance_floor()` → 엔딩.
  - 붕괴 코드(`Building._check_floor_clear`, `COLLAPSE_DEMOLITION_RATIO`)는 `FLOOR_CLEAR_RATIO`가 1.0 미만일 때만 쓰인다.
- **남은 잔해 안내**: 현재 층의 `LEFTOVER_REVEAL_RATIO`(90%) 이상을 부순 뒤 `LEFTOVER_REVEAL_DELAY`(작업 시간 5초)가 지나면 남은 조각을 하이라이트(`Destructible.set_highlighted`, `leftover_highlight.gdshader`, 깊이 검사 없음)하고 HUD에 "남은 잔해까지 마무리하세요!". 규칙 `LeftoverReveal`, 표시 `LeftoverGuide`. 층이 바뀌거나 하루가 끝나면 끄고 다시 센다 (`EventBus.leftover_reveal_changed`). **레이더 드론**(`radar_drone` 스탯)이 있으면 대기 없이 안내한다 (어깨 위 표시용, 때리지 않는다).
- **저장**: `current_floor` + 현재 층의 `destroyed_ids` (+ `floor_clear_pending`). 윗층은 생성하지 않는다.
  - 마이그레이션 (`SAVE_VERSION`, `GameState.from_dict`): v1→v2 파괴 기록만 버림, v2→v3 6층 → 35층(철거한 층 수 유지, 층 번호·조각 id 이동), v3→v4 1세대 → 2세대(파괴 기록만 버림), v4→v5 겹 구조(부서진 조각 id마다 `_0`~`_2`를 붙여 모든 겹을 부서진 것으로), v5→v6 전고 벽(상·하가 모두 철거된 겹을 이전하고 옛 셀 HP 기록은 초기화).
- **층 스트리밍**: 조각은 현재 층과 바로 아래층(발밑 슬래브)만 만든다(`Building.LIVE_FLOORS` = 2, 층당 620조각). 그 아래는 세대마다 외피 충돌 상자(`_shell`) + 외관(`FacadeShell`)이고 코어는 1층까지 비어 있다. 한 층을 한 프레임에 만들면 수십 ms 멈칫해서, 새 아래층은 `STREAM_BUDGET_MSEC`씩 여러 프레임에 나눠 만들고(`_stream_step`, `is_streaming()`), 다 만든 뒤에 외피를 한 층 낮춘다(`_on_floors_ready`). 처음 생성(`build`, 로드 포함)은 두 층을 바로 만든다. 철거한 층은 `_alive`·`_totals`에서도 지운다. 기록물은 그 층을 만들 때 배치한다.

## 6. 전투

- **조준·스윙**: 화면 중앙 레이가 사거리 안의 현재 층 조각에 닿으면 빨간 원(공격 반경 투영)을 그리고 휘두르기를 시작한다 (`Player.start_swing` → `WeaponView.play_attack`). 1회 = 들기(`SWING_WINDUP_RATIO` 65%) → 치기(`SWING_STRIKE_RATIO` 15%) → [밀어 치기] → 되돌리기, 주기 1 / `attack_speed`. 동작 모양은 무기별 `AttackMotion` 리소스(`resources/attack_motion/`, `WeaponDB`의 `attack_motion`, 없으면 세로 내려치기). `AttackMotion`이 공격 주기를 준비·치기(끝 = 피해 시점)·되돌리기 구간으로 나누고, 형제 구현 `SwingMotion`(휘두르기)과 `ThrustMotion`(찌르기)이 구간별 자세를 정한다. `WeaponView`는 자세 목록(`AttackMotion.poses`)을 재생만 한다. 오함마·모닝스타·워해머는 가로 휘두르기 (사용자 결정): 평소에는 손잡이를 세워 들고 앞면이 앞을 본다(`hold_rotation` 75°) → 준비에서 손잡이(그립)를 축으로 머리를 화면 오른쪽까지 눕힌다(화면 앞 축 회전) → 공격에서 머리를 야구 배트처럼 세로 축으로 돌려 화면 중앙 조준점에 맞힌다 → 조금 밀어 친 뒤 제자리. 이 순서라 앞면이 휘두르는 방향을 이끌고, 무기는 손잡이 축으로 돌지 않는다. 해머드릴·브레이커는 창처럼 찌른다 (사용자 결정, `thrust.tres`): 평소 끝이 앞을 향하게 들고(`hold_rotation` 6°) → 준비에서 몸 쪽으로 당겼다가 → 공격에서 화면 중앙 조준점 쪽으로 곧게 내지르고 → 박힌 채 앞뒤로 불규칙하게 떤다(`chatter_*`: 튕길 때마다 폭·옆 흔들림·기울기·시간이 무작위, 연출 전용 난수). 공격이 이어지면 빼고 다시 찌르지 않고 박힌 채 계속 떨며(`AttackMotion.chain_poses`, 피해 시점은 같다), 공격이 끊기면 잠깐(`release_delay`) 더 떤 뒤 찌르기 전 자세로 돌아온다(`release_poses`) (사용자 결정). `WeaponView`는 박힌 동안 들어온 공격을 이어지는 공격으로 재생한다. 휘두르기는 마무리 자세가 없어 매번 처음부터 휘두른다. 하루 종료·엔딩·메뉴 등으로 작업이 중단되면(`Player.set_active`에서 작업 상태가 꺼짐) 진행 중인 공격은 취소되고 무기는 트윈 없이 바로 쉬는 자세로 돌아간다(`WeaponView.reset_pose`, 결과 팝업의 일시정지 중에도 적용) (사용자 결정). 내려친 순간(`Balance.swing_impact_delay`) 그때의 조준점으로 에너지 소모·판정·피해 (사용자 결정). 조준이 빠졌거나 에너지가 없으면 헛스윙(소모·피해 없음). 초당 타격 수는 그대로이고, 첫 타 지연은 시뮬레이터의 `work_efficiency`에 포함된다. 바닥을 걷는 동안에는 무기가 걸음에 맞춰 들썩인다 (`WeaponBob`, 스윙과 겹쳐 적용, 연출 전용).
- **장비별 기본 타격 범위** (사용자 결정): 오함마·모닝스타는 공격 반경 0.1m / 사거리 1.5m, 워해머·해머드릴·브레이커는 공격 반경 0.15m / 사거리 3m다. 스킬·카드 보너스를 포함한 공격 반경과 사거리의 최종값에 각각 0.25배, 0.5배를 적용한다.
- **공격 화면 반응**: 플레이어의 내려치기가 조각에 피해를 주면(빗나감 피해·일격·관통 포함, 0 피해·완전 헛스윙 제외) HUD를 포함한 화면 전체가 흔들리고, 치명타가 있으면 더 크게, 충격파가 터지면 그 위에 더 크게 흔든다. 드론·로봇개의 타격은 흔들지 않는다. `AttackController.struck`/`shockwave_fired`(로컬 시그널) → `ImpactFeedbackPlayer`가 종류별 `ImpactFeedback` 리소스(`resources/feedback/impact_{hit,crit,shockwave}.tres`, 지금은 흔들림 세기 0.6/0.8/1.0)를 재생 → `CameraShake`. 흔들림은 카메라를 조금 회전시켜(세기 1에 떨림 최대 3°, 더할 때마다 아래쪽 위주로 한 번 튀는 각 최대 1.5°, 세기는 초당 2.0씩 감소) 월드와 1인칭 무기를 함께 흔들고, HUD(`CanvasLayer.offset`)를 같은 화면 이동량만큼 옮겨 조준점이 실제 조준 방향 위에 남게 한다. 조준 레이는 흔들리지 않는 `Player.head` 기준이다 (1인칭 무기·헤드램프도 `head`의 자식). 효과음·이펙트는 `ImpactFeedback`에 필드를 추가해 같은 경로로 재생한다.
- **사건 화면 반응**: 층 철거 완료·보너스처럼 HUD 문구가 뜨는 사건은 HUD가 문구를 띄우는 순간 `ScreenFeedbackPlayer.play(ScreenFeedback)`를 부른다 (HUD 맨 아래 전체 화면 Control, 입력을 막지 않음). `ScreenFeedback` 리소스(`resources/feedback/screen_*.tres`)는 가장자리 빛의 색·횟수·밝아지기/유지/사라지기/간격·세기·깊이를 갖고, `EdgeFlash`(셰이더 `assets/shader/screen_edge_glow.gdshader`)가 그린다. 지금 값: 철거 완료 1회 약 1.1초, 보너스 3회 각 약 0.3초. 효과음 등은 `ScreenFeedback`에 필드를 추가한다.
- 반경과 시야가 겹치는 셀을 타격한다 (§5). 치명타·빗맞음은 대상마다 따로 굴린다.
- **빗맞음**: `miss_chance`(기본 10%, `Combat.roll_miss`). 빗나간 조각은 피해·약점 변화 없이 회색 "빗나감!"(`EventBus.hit_missed` → `Fx.miss_text`), 에너지는 소모. `miss_damage_ratio`(스킬)가 있으면 빗나간 조각에도 기본 피해 × 비율(최소 1, 치명타 없음, `Combat.miss_damage`, 플레이어만). 약점을 맞힌 주 타격은 확률 절반(`WEAK_SPOT_MISS_MULT`). 드론·로봇개는 별도 스탯 `drone_miss_chance`(기본 15%, `Combat.roll_drone_miss`).
- **약점** (실력 요소, 임시 제안): 약점 없는 조각을 조준점으로 직접 때리면 `weak_spot_chance`(기본 5%) 확률로 맞은 면에 주황 약점이 생긴다 (`Combat.roll_weak_spot`). 조준점이 약점 반경 안이면 확정 치명타이고, 맞을 때마다 약점이 이동한다. 범위에 휘말린 조각·드론으로는 생기지 않는다. 처음 나타나면 HUD 안내를 한 번 띄운다 (`HintDB`, `GameState.hints_seen`).
  - **약점 적중 성공**(약점 조준 + 주 타격 빗맞지 않음): 반경 + `weak_hit_radius_bonus` (`Combat.attack_radius`).
  - **약점 연쇄**: 적중 성공 시 `weak_chain_radius` 안의 다른 조각 약점 중 가까운 것부터 `weak_chain_count`곳에 기본 피해 × `weak_chain_damage_ratio`(최소 1, 판정 없음, 약점 이동 없음; `Combat.pick_chain_targets`, `AttackController.weak_chain`). 연출 `Fx.chain_bolt`.
- **충격파**: 플레이어 공격에 치명타가 하나라도 나면 `shockwave_chance` 확률 (`Combat.roll_shockwave`). 조준점 중심, 반지름 = 공격 반경 × `shockwave_radius_mult` 구 안의 현재 층 조각 전부(상한 `SHOCKWAVE_MAX_PIECES`)에 기본 피해 × `shockwave_damage_ratio`(최소 1, 빗맞음 없음). 드론은 일으키지 않는다. 연출 `Fx.shockwave`.
- **일격**: 플레이어 공격이 맞힌 조각(주 타격·범위)마다 `execute_chance` 확률로 남은 HP 전부(단계 조각은 뒤 단계 포함)를 잃고 파괴 (`Combat.roll_execute`). 드론·충격파·약점 연쇄에는 없다. 연출 붉은 "일격!".
- **관통**: 플레이어 공격이 맞힌 조각의 뒤 겹(`Destructible.layers_behind`, 가까운 것부터)에 이번 타격 피해(치명타 포함, 일격이면 기본 피해) × 비율(최소 1, `Combat.pierce_amount`). 비율은 `Combat.pierce_ratio`: 바로 뒤 = `pierce_ratio`, `pierce_falloff` > 0이면 뒤 모든 겹에 한 겹마다 × 감쇠 (0이면 바로 뒤만). 감쇠가 있는 장비를 들면 스킬 `pierce_ratio`에도 같은 감쇠가 적용된다 (사용자 결정). 출처: 스킬, 해머드릴, 브레이커(감쇠). 충격파 관통(`shockwave_pierce_ratio`)은 충격파가 맞힌 겹 바로 뒤 한 겹 (`Combat.shockwave_pierce_damage`). 대상은 앞 겹을 때리기 전에 정하고, 이월로 이미 깨진 겹은 건너뛴다. 1겹 조각·드론·약점 연쇄·빗나감 피해에는 없다. "뒤 = 같은 자리 뒤 겹" 해석과 비율 기준은 임시 구현 결정이다.
- **행운**: 조각이 자원을 떨어뜨리며 부서질 때(플레이어·드론·충격파·약점 연쇄, 붕괴 제외) `luck_chance` 확률로 습득 자원 × `luck_yield_mult` (`Combat.roll_luck`, `Building._on_piece_broken`). 연출 금색 "행운! ×N".
- **오버클럭** (발동형, 규칙 `Overclock` / 컴포넌트 `OverclockController`): 대기 중 플레이어 공격(빗맞음 포함)을 세어 `OVERCLOCK_MIN_HITS`번째부터 매 공격 `overclock_chance` 판정, `OVERCLOCK_RAMP_HITS`타마다 `overclock_chance_ramp`만큼 오른다. 발동하면 `overclock_duration` 동안 `GameState.overclock_active` → `Overclock.active_mods`(공격 속도·반경·공격당 에너지). 지속 중에는 세지 않는다. 작업이 끝나면 즉시 끝난다. HUD "오버클럭 발동!!".
- **자원 드랍**: 무기의 `harvest` 목록에 없는 자원은 드랍되지 않는다 (해머드릴·브레이커는 철근을 얻는다). 드랍 확률 가산 스탯(`drop_chance_<자원>`, `Balance.DROP_CHANCE_STATS`)이 있으면 드랍 표에 그 자원이 있는 재질에서 `(채취 가능 ? 표 확률 : 0) + 가산` (`Combat.drop_chance`, 게임·시뮬레이터 공용).
- 조각이 깨질 때 튀는 파편(`Fx.debris`: 조각 파괴·층 붕괴·위층 코어·로봇개 타격)도 같은 돌 메쉬 세 종을 입자마다 무작위로 쓴다. 입자 장치는 메쉬 하나만 쓰므로 입자 수를 돌 종류별로 나눠 종류마다 `CPUParticles3D` 하나를 만들고, 돌 재질 복제에 조각 재질 색(`Building.MAT_COLORS`, 로봇개 타격 포함)을 곱한다(종류·색별 캐시). 크기는 가장 긴 변 0.12m 기준 0.5~1.6배, 세로축 방향은 무작위, 그림자는 끈다.
- 골재는 돌 메쉬 세 종, 철근은 철근 묶음 메쉬 두 종을 생성 순서대로 번갈아 사용한다. 메쉬는 `assets/models/pickups/`에 있고, 재질·텍스처는 `tools/external_models/build_external_models.gd`가 GLB에서 꺼낸 외부 리소스(텍스처 최대 512²)를 쓰고, 픽업은 그림자를 드리우지 않는다. 픽업은 `Building`의 자식 컴포넌트 `PickupField`가 모아 관리한다: 규칙(낙하·습득 반경·자동 회수·homing)은 `PickupState`, 매 프레임 플레이어·습득 스탯은 한 번만 읽는다. 표현은 MultiMesh다: 구역(`CELL_SIZE` 8m 격자, 생성 위치 기준)·메쉬 종류(돌 3종, 철근 묶음 2종, 나머지 자원이 함께 쓰는 상자 1종)마다 `MultiMeshInstance3D` 하나이고, 버퍼는 32부터 두 배로 늘리며 지울 때는 마지막 인스턴스를 빈 자리로 옮긴다. 제자리 회전과 자원 색은 `assets/shader/pickup.gdshader`가 인스턴스 사용자 데이터(rgb = 색, a = 시작 각도)로 그리므로, 변환을 고치는 것은 떨어지거나 날아오는 픽업뿐이다. 회전은 셰이더 `TIME`을 쓰므로 일시정지 중에도 돈다. RTX 3060·Forward+ 실측(`tools/perf/run_pickup_bench.gd --player=1`)에서 골재 픽업 1,000개 1.2ms / 2,000개 1.7ms (픽업마다 `MeshInstance3D`였을 때 1.9 / 3.1ms, 움직임 없는 노드만 그린 기준 1.1 / 1.4ms)이고 드로우 콜은 46회다. 한 층 620조각이 다 쌓여도 픽업은 이 범위다.
- 자원 가치(골재 환산): 철근 5, 목재 10, 구리 100, 유리 500, 고무 1000. 용도(기획): 골재·철근(일반)은 아이템, 에너지 충전/확장, 무기 강화. 유리·목재·구리·고무(특수)는 아이템, 무기 특수 강화, 무기 특수 조합(미구현, §9).
- **상태 팝업**(`StatusPopup`)은 로봇 스탯과 [약점]·[충격파]·[오버클럭]·[궤도 파쇄 드론] 묶음을 보여 준다. 관통·행운·드랍 가산은 얻었을 때만 보인다 (`Balance.PIERCE_STATS`, `LUCK_STATS`).
- 시뮬레이터 반영 방식은 `progression_sim.gd` 상단 주석에 있다 (약점 계열·드론 작업 반경·사거리·이동 속도는 반영하지 않는다).

## 7. 성장 / 자동화

| 시스템 | 재화 | 구조 |
|---|---|---|
| 스킬트리 | 철거 경험치 | **Level 1~12 트리** (`SkillTreeDB`). 노드마다 선행(`parents`)을 **모두** 습득해야 열린다 (`is_unlocked`). 첫 선행은 선행 중 가장 높은 레벨이고 그래프에서 바로 위 열에 놓이며, 레벨을 건너는 연결선은 열 사이 통로로 돌아간다 (`SkillTreeGraph._free_lane`). Level 1은 루트 1개. 효과는 노드마다 독립(`mods` 또는 `unlocks`). 화면은 아래→위 그래프이고, 스크롤 대신 마우스 휠·오른쪽 막대로 확대/축소, 확대 상태에서 좌클릭 드래그로 이동한다 (드래그를 끝낸 놓기는 습득 클릭이 아니다, `press_blocked`). 메뉴를 열면 최대 축소(`fit_zoom`, 트리 전체)로 시작한다. 노드는 ASCII 기호([+] 습득, [>] 습득 가능, [!] 경험치 부족, [-] 잠김)로 표시하며 |, -, + 문자로 연결한다. 스킬명은 설명창에 표시한다. 이름·설명은 `localization/skills.csv`(`skill_name`·`skill_desc`). 옛 id는 `SkillTreeDB.RENAMED`로 옮긴다 |
| 영감 카드 | 누적 철거량 임계치 | 3장 중 1장 필수 선택, 골재로 리롤 (비용은 리롤마다 증가, `Balance.reroll_cost`). 임계치는 `Balance.card_threshold`: 다음 장까지 필요량의 배율이 장마다 줄어드는 누적 (지금 22, 101, 307, 637…). 목표는 약 3일마다 1장 |
| 무기 제조 | 자원 | 캠프 제조기, 스킬 '제조술' 후 해금. 오함마 → 모닝스타 → 워해머 → 해머드릴, 곁가지 브레이커(티어 3, `side`: 에너지 많이·공속 느림 대신 철근 드랍·자원 획득 증가, 뒤 모든 겹 관통). 제조하면 바로 장착. 시뮬레이터는 주 경로(`WeaponDB.upgrade_path`)만 만든다 |
| 부관 청구 | 자원 | 아이템 구매, 레벨제. category = weapon / automation / utility. 강화 항목은 `requires`로 선행 아이템을 건다 |
| 자동화 | — | 아래 |

- **궤도 파쇄 드론**: 로봇 주위를 돌며 작업 반경 `drone_range` 안의 현재 층 조각을 주기적으로 때린다. 1타 = 피해량 × `drone_damage_ratio`, 타격당 에너지 `DRONE_ENERGY_PER_HIT`. 충격파를 일으키지 않는다.
- **커터 드론**: 궤도 파쇄 드론과 같은 궤도·피해·반경. 커터가 부순 조각은 철근 드랍 확률 + `cutter_drone_rebar_bonus` (철근을 못 캐는 무기여도; `Destructible.take_hit`의 `drop_bonus` → `Combat.drop_bonuses`). 두 드론 모두 `DroneController`.
- **로봇개**(`RobotDog`, 최대 1마리): 플레이어 주위를 돌지 않고 작업층을 혼자 돌아다니며 `robot_dog_range` 안의 현재 층 조각 하나를 `ROBOT_DOG_INTERVAL`마다 때린다 (피해량 × `robot_dog_damage_ratio`, 빗맞음은 `drone_miss_chance`). 사거리 안에 조각이 없으면 가까운 남은 조각 중 하나로 `robot_dog_speed`로 직선 이동하고, 막히면 막은 조각부터 부순다. 오래 못 움직이면 층 전체에서 표적을 다시 고른다. 하루 시작·층 이동 때 main이 작업층 엘리베이터 앞에 내려놓고(`deploy`) 하루가 끝나면 거둔다(`recall`). 피해·이동 속도·사거리는 강화 청구(`requires: robot_dog`)로 올린다.
- **회수 드론**: 거리와 무관하게 자원 자동 습득. **레이더 드론**: §5 남은 잔해 안내.

## 8. 엔딩 판정 (EndingResolver)

- 자동화 축 = automation 아이템 레벨 합 / 최대
- 무기 축 = (무기 티어 + weapon 아이템 레벨) / 최대
- 세력 친밀도 = **임시로 기록물 열람 비율** 사용

| 조건 | 엔딩 |
|---|---|
| 자동화 최대 + 무기 최대 + 열람 ≥ 50% | 3.2 스카우트 |
| 자동화 최대 + 무기 최대 | 3.1 위협 판정 |
| 자동화 최대 | 2 |
| 자동화 0 + 무기 최대 | 4 |
| 그 외 | 1 재배치 |

## 9. 기획 미정 → 임시값 (TODO)

코드에서는 `TODO(기획)` 주석으로 표시한다.

- **밸런스 목표**(`SimSuite.TARGETS`, 사용자 합의, 기준 = 성실형): 첫 영감 카드 2~4일차, 카드 간격 2~4일, 모든 필수 유형이 60일 안에 철거 완료. `test_balance_targets.gd`가 검증한다.
- **현재 모델 결과** (2026-12-09, 시드 12개, 모델 기준이라 실제 플레이 확인 필요): 성실형 약 29일 완료, 카드 10장(4·7·10·13·16·19·21·23·25·28일). 캐주얼 39일, 최적화형 22일, 자동화 위주 29일, 무기 위주 25일. 무기는 성실형 기준 모닝스타 10일, 워해머 17일, 해머드릴 19일.
- **시뮬레이터가 보여 주는 기획 확인 사항** (모델 기준):
  - 엔딩이 구매 성향에 따라 갈린다: 성실형 3.1, 캐주얼·자동화 위주 3.2, 최적화형 1, 무기 위주 4. 엔딩 조건과 아이템 상한(`max_level`)을 기획에서 확인해야 한다.
  - 청구를 하지 않으면(스킬과 카드만) 60일 안에 끝나지 않는다. 청구가 진행에 사실상 필수다.
  - 유형별 카드 간격: 최적화형 1~3일, 캐주얼 2~5일 (목표는 성실형 기준).
  - 기본 수치로 첫날 작업 시간은 약 18초다. 의도된 증분 게임 초반 압박인지 확인이 필요하다.
- **수치 전반**: 무기 요구 자원(`WeaponDB`), 청구 품목 비용·강화 폭·분류(`ShopDB`), 스킬 노드의 수치·비용·선행 배정(Level 3 이상), 로봇개 기본 수치, 관통 감쇠 0.5는 모두 임시값이다.
- **공격 반경**: 반경 축소 후 실제 플레이에서 타격 범위와 진행 속도를 확인한다. 밸런스 시뮬레이터 재점검은 별도 작업으로 남긴다.
- **스킬트리**: Level 11~12는 약점·행운 계열과 일부 공격/이동 속도 노드만 있다 (빈 레벨은 잠긴 빈 칸). 쿼크의 행운 설명 첫 문장은 사용자 원문이다.
- 사거리 밖 조준 시 원 표시 (기획서 문장이 끊김): 희미한 회색 원.
- 엔딩 2, 4(4.1) 본문 / 세력 친밀도 시스템.
- 약점 표현: 지금은 주황색 구체. 추후 조각에서 금이 더 심하게 간 부분(균열 데칼/텍스처)으로 바꾼다.
- 빗맞을 확률: 장비별 증감 미정(지금은 모든 무기 0, `WeaponDB` `mods.add.miss_chance`). 드론 빗맞음을 줄이는 업그레이드는 없다.
- 특수 자원(목재/구리/유리/고무)을 채취하는 무기가 없다. 지금은 드랍 계열 스킬이 유일한 획득 수단이고, 특수 강화/조합이 미구현이라 쓸 곳이 없다.
- 청구 서브탭 분류(장비 / 모듈 / 장치)는 임시안이고 장치 탭은 비어 있다.
- 무기 3D 모델은 지금 있는 무기(오함마·모닝스타·워해머·해머드릴·브레이커) 모두에 있다. 모델이 없는 무기의 표시는 임시(색 상자·색 사각형)다.
- 남은 잔해 하이라이트·로봇개 모양은 임시 연출이다. 로봇개 이동은 길찾기 없이 직선이다.

## 10. 실행 / 테스트

- 실행: 에디터에서 F5. 테스트·검증 명령은 AGENTS.md §7.
- 조작: WASD 또는 화살표 키 이동, 마우스 시점, Space 점프, 좌클릭(AI 부관, 제조기, 엘리베이터 버튼), E(기록물), Tab(캠프에서 상태 팝업), Esc 일시정지 메뉴 / 메뉴 닫기 (일시정지 팝업 바깥 좌/우클릭 = 이어하기)
- 디버그 키: F1 자원 +500/+50, F2 철거량 +50, F3 하루 종료
- 개발자 도구: Esc 메뉴 > [개발자 도구] (디버그 빌드에서만, `DevToolsPanel`). 자원 모두 +10000, 철거 경험치 +10000 (`GameState.grant_xp`, 누적 철거량·영감 카드·하루 결산에는 넣지 않음)
- 세이브: `user://save.json` (캠프 화면의 "세이브 초기화" 버튼으로 삭제)
- 플레이어 ID: `ID-` + 무작위 숫자 6자리 (`PlayerId`, 예: `ID-042917`). 새 게임을 시작할 때(`GameState.reset_new_game`, 세이브 초기화 포함) 한 번 만들고 세이브(`player_id`)에 저장한다. 바꾸는 API는 없고 읽기는 `GameState.player_id()`. ID가 없거나 형식이 깨진 세이브는 로드할 때 한 번 만들고 그 뒤로 고정된다. 캠프 상태 팝업(Tab) 로봇 스탯 첫 줄에 표시한다.
