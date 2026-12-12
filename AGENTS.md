# AGENTS.md — CyberWrecker

이 저장소에서 작업하는 AI 에이전트/개발자를 위한 지침입니다. 작업 전에 반드시 읽으세요.
이 문서는 **규칙 + 결정 사항 + 주의사항**만 다룹니다. 시스템 동작은 [docs/DESIGN.md](docs/DESIGN.md), 세계관·스토리·엔딩은 [docs/STORY.md](docs/STORY.md), Blender 도구 설치·키트 목록은 [tools/blender/README.md](tools/blender/README.md)에 있습니다. **시스템을 고치기 전에 DESIGN.md의 해당 절을 먼저 읽습니다.**

---

## 1. 프로젝트 개요

| 항목 | 내용 |
|---|---|
| 가제 | CyberWrecker — SF 세계관의 철거용역 |
| 엔진 | Godot 4.7 (GDScript, Forward+ 렌더러(D3D12), Jolt Physics) |
| 장르 | 1인칭 클릭커 / 증분(incremental) |
| 핵심 재미 | ① 건물을 빠르고 액션감 있게 부수는 스트레스 해소 ② 성장 + 자동화가 결합된 기하급수적 파괴력 |
| 현재 단계 | 프로토타입 뼈대 (전체 루프 동작, 수치·연출·콘텐츠는 임시) |

로봇 철거원이 사람이 떠난 35층 아파트 1개 동(계단식, 한 층 2세대)을 위층부터 철거한다. 하루 = 캠프(성장: 스킬트리·청구·무기 제조) → 작업층(에너지가 0이 될 때까지 철거) → 결과. 게임오버는 없고, 1층까지 철거하면 엔딩이다.

---

## 2. 기획 원칙과 사용자 결정

### 2.1 톤
부관과 상부는 수익성과 효율 이야기만 한다. 주민의 목소리는 기록물로만 남는다. **설교하지 말고 대비로 보여준다.** (상세: STORY.md)

### 2.2 사용자가 정한 것 (임의로 되돌리지 않는다)
- 공격은 조준을 유지하면 자동이다. 스윙은 천천히 들기 → 빠르게 내려치기 → 되돌리기(`Balance.SWING_*_RATIO`)이고, **피해는 내려친 순간의 조준점**에 들어간다. 그때 조준이 빠졌으면 헛스윙이다. 캐주얼하지만 **실력 요소도 일부 있어야 한다** (약점 = 임시 제안).
- 모든 무기의 공격 반경에는 **0.25배**, 공격 속도에는 **2/3배**를 적용한다. 기본 오함마의 공격 반경은 **0.1m**다. 모든 무기의 사거리는 기존 값의 **0.5배**다.
- 층 철거는 조각을 **100%** 부숴야 완료다 (붕괴 없음). 완료해도 **자동으로 내려가지 않는다.** 플레이어가 계단·엘리베이터로 직접 내려서면 위층 코어를 부수고 보너스를 준다. 마지막 층(1층)은 완료 즉시 엔딩이다.
- **플레이어는 계단을 쓸 수 없다** (층 이동은 엘리베이터만). 층을 철거 완료하고 내려가기 전에만 막이가 풀린다.
- 건물 밖으로 나가거나 떨어질 수 없다. 출근 이동 시간 개념은 쓰지 않는다. 상태 팝업은 캠프에서만 연다.
- 겹 구조에서 범위 타격은 **반경 안에서 보이는 모든 셀**에 들어간다. 앞 겹의 구멍을 통해 드러난 뒤 겹 셀도 포함한다. 철거량·자원은 자리 단위로 유지한다. 벽·천장은 셀마다 겹 위치의 최대 HP를 적용한다 (겉면 20 / 가운데 30). HP 손실에 따라 균열이 늘고 0 HP가 된 셀의 메쉬와 충돌이 제거된다.
- 문·창·몰딩 메쉬는 조각의 자식이라 **조각이 파괴되면 같이 사라진다.**
- 그 밖의 개별 결정은 DESIGN.md에 "(사용자 결정)"으로 표시되어 있다.

### 2.3 기획 미정
`[TODO(기획)]` 주석으로 표시하고, 목록은 [DESIGN.md §9](docs/DESIGN.md)에 둔다. 미정 사항을 임의로 확정하지 않는다.

### 2.4 세계관 일관성 (아트·인게임 용어·텍스트)
대사, 기록물, 스킬·아이템·무기 이름과 설명, UI 문구, 3D 에셋, 텍스처를 만들거나 고칠 때 지킨다. 기준은 [docs/STORY.md](docs/STORY.md)이다.
- **새 설정을 만들지 않는다.** STORY.md에 없는 세계관 사실(조직명, 지명, 연표, 기술 원리, 인물 등)이 필요하면 `TODO(기획)`으로 두고 사용자에게 묻는다. 이미 정한 설정과 어긋나는 표현은 쓰지 않는다.
- **기술 수준 = 카르다쇼프 0.9~ (2100년 안팎).** 있는 것과 없는 것을 구분한다.
  - 있다: 초기 핵융합(소형·상용화 직전 수준), 자연재해 일부 제어, 자율 기계 생태계, 사이보그·완전 로봇화·마인드 업로딩, 노화 역전, 유전자 개조, 인공 자궁, 달·화성 돔 식민지, 소행성 채굴, 목성·토성 전초기지, 우주 태양광 발전 위성.
  - 없다 (1유형 이상): 자연재해 완전 제어, 완성된 핵융합 에너지, 테라포밍, 유인 외행성계 탐사, 초광속·순간이동.
  - **에너지는 여전히 아껴야 할 자원이다.** 효율·비용 최적화는 이 세계의 기본 논리다.
- **공간 대비.** 철거 대상 아파트는 2026년 무렵 국내 철근콘크리트 벽식 아파트가 낡은 모습이다 (구조·설비·마감이 그 시대). 2100년 기술은 플레이어 로봇, 캠프, 드론, 부관, 제조기, 기록물 기기에서 드러난다. 미래 기술을 아파트 구조나 마감에 섞지 않는다.
- **분위기.** 음울한 디스토피아가 아니다. 극단적으로 나쁜 것은 최하층의 삶뿐이다. 낡음과 방치는 표현하되 공포·폐허물처럼 과장하지 않는다.
- **용어 고정.** 같은 대상은 늘 같은 말로 쓴다 (한국어·영문 모두, 표시 문자열은 번역 CSV에서, §4.6).
  | 대상 | 용어 | 영문 | 쓰지 않는 말 |
  |---|---|---|---|
  | 최상위 전략 AI | 초지능(ASI) | superintelligence (ASI) | 슈퍼 AI, 신 |
  | 실행 계층 AI | 하위 AI (범용 인공지능·특화 AI) | sub-AI (AGI, ANI) | — |
  | 존재 구분 | 인간 / 클론 / 사이보그 / 로봇 (뇌만 남긴 인간 로봇 = 트랜스) | human / clone / cyborg / robot (trans) | 안드로이드, 복제인간(클론과 혼용) |
  | 사회 체제 | 자유주의 기술 블록 / 권위주의 기술 블록 | Liberal Tech Bloc / Authoritarian Tech Bloc | 연합, 제국 등 임의 명칭 |
  | 무대 | 자유주의 블록의 아파트 단지, 1개 동 철거 | apartment complex, one building | — |
  | 플레이어 | 로봇 (완전 기계 + 향상된 AI) | robot | 사이보그, 안드로이드 |
  | 부관·상부 | AI 부관, 상부(기업) | AI adjutant, HQ | — |
  | 게임 용어 | 겹 / 약점 / 충격파 / 일격 / 관통 / '행운' / 빗나감 | layer / weak spot / shockwave / execute / piercing / 'Luck' / miss | — |
- **목소리.** 부관과 상부는 수익성과 효율만 말한다. 주민의 목소리는 기록물에만 남긴다. 설교하지 않고 대비로 보여 준다. 기술 설명은 그럴듯한 공학 용어 수준으로 쓰고, 원리를 단정하지 않는다.
- **실존 브랜드·작품을 쓰지 않는다.** 게임 안 문구와 에셋에 실제 상표, 제품명, 기업명, 로고, 다른 작품의 고유명사·캐릭터·아트를 넣지 않는다. STORY.md의 참고 작품(사이버펑크 2077, "No, I'm not a Human" 등)은 기획 참고일 뿐이다.
- 기존 콘텐츠가 위 기준과 어긋나 보이면 고치기 전에 사용자에게 보고한다.

---

## 3. 아키텍처

```
autoload/       EventBus(시그널 허브) → GameState(영속 상태·규칙·저장)   (로드 순서)
scripts/core/   Balance(수치), StatBlock, Combat, Overclock, LeftoverReveal … 순수 로직, 노드 비의존
scripts/data/   *DB — 정적 데이터 (무기/스킬/카드/상점/기록물/대사/힌트/엔딩/평면/키트 메쉬)
scripts/world/  건물·코어·조각·자원·연출 등 월드 노드
scripts/player/ Player와 컴포넌트(AttackController, DroneController, OverclockController, RobotDog, WeaponView)
scripts/ui/     HUD·메뉴·팝업, 공통 UI 헬퍼 UiKit
scripts/main.gd 하루 사이클 상태 머신 + 씬 조립
localization/   Godot 번역 CSV (keys, ko, en) — §4.6
tests/          GUT — unit/(순수 로직), integration/(하루 사이클 흐름), hooks/(세이브·설정 경로 격리)
tools/          balance_sim/(§8), blender/(§9), external_models/(§9.3), perf/(§5) — 개발 도구, 빌드에 넣지 않는다
assets/         models/, textures/, materials/, shader/ — Git LFS (§9)
```

데이터 흐름: **입력 → 컨트롤러 → GameState API(상태 변경) → EventBus 시그널 → 월드/UI 반영**. 파일 목록은 DESIGN.md §1.

---

## 4. 코딩 지침

### 4.1 책임 분리
- 클래스 하나는 책임 하나. 기능을 추가할 때 기존 클래스를 키우지 말고 **컴포넌트(자식 노드)를 새로 만든다** (상속보다 조합).
- **규칙(로직)과 표현(노드/연출)을 분리한다.** 계산은 노드에 의존하지 않는 클래스(정적 함수 또는 `RefCounted`)에 둔다. 그래야 테스트할 수 있다.
- `main.gd`는 흐름 제어와 조립만 한다. 게임 규칙을 넣지 않는다.

### 4.2 상태와 통신
- 영속 상태는 **`GameState`만 소유**한다. 필드를 직접 바꾸지 말고 공개 메서드(`spend`, `buy_item`, `add_demolition` 등)를 쓴다. 새 상태는 `reset_new_game` / `to_dict` / `from_dict`에도 반영한다.
- 시스템 간 통신은 `EventBus` 시그널 우선. 소유 관계가 분명할 때만 직접 참조나 로컬 시그널(예: `Destructible.broken`)을 쓴다.
- **아래로는 호출, 위로는 시그널.** 시그널은 "일어난 일"(과거형 이름)을 알리고, 명령은 메서드 호출로 한다.
- 오토로드는 EventBus, GameState 둘뿐이다. 편의 때문에 늘리지 않는다.

### 4.3 데이터 주도
- 수치는 `Balance`에, 콘텐츠는 `scripts/data/*_db.gd`에 둔다. 하드코딩하지 않는다.
- 새 무기·카드·스킬·아이템·기록물은 **DB에 항목만 추가해서** 동작해야 한다. `if id == "..."` 분기가 필요하면 데이터 스키마를 확장한다 (`category`, `harvest`, `type` 필드 등).
- 스탯 효과는 `{"add": {...}, "mul": {...}}` 모디파이어. 새 스탯은 `Balance.BASE_STATS`(필요하면 `STAT_MIN`)와 `localization/stats.csv`의 `STAT_<키>`에 등록한다 (무결성·번역 테스트가 잡는다).
- DB를 `Resource`(.tres)로 옮기게 되면 조회 API(`get_weapon` 등)는 유지한다.
- 표시 문자열은 번역 CSV(§4.6)에 둔다. 코드·DB에 표시 문구를 쓰지 않는다 (개발용 로그·평면 데이터의 실 이름은 예외). 로직 비교에는 문자열 id 상수만 쓴다 (저장 JSON 호환).

### 4.4 재사용
- 공통 기능은 헬퍼로: UI `UiKit`, 연출 `Fx`, 정적 상자 `StaticGeo`, 범위 질의 `AttackController.query_cell_hits`·`query_pieces`. 비슷한 코드를 세 번째로 쓰면 추출한다.
- 메시·셰이프·머티리얼은 **공유 캐시**(`Building._get_mesh`, `PickupMeshes`). 공유 `Resource`를 인스턴스별로 직접 고치지 않는다 (`duplicate`, `material_overlay`/`override`, 인스턴스 셰이더 파라미터).
- 범용 UI(`TextPopup` 등)는 특정 콘텐츠를 모르게 만든다.
- 과설계하지 않는다. 지금 필요한 확장점만 만든다.

### 4.5 GDScript 스타일
- Godot 공식 *GDScript style guide*·*Static typing*을 따른다 (탭 들여쓰기, 큰따옴표, 한 줄 100자 안팎, 표준 이름·선언 순서). 이 문서와 충돌하면 이 문서를 따른다.
- `class_name`을 선언하고 **정적 타입을 명시**한다. Variant를 돌려주는 식(`dict.get()`, `Dictionary[...]`, 동적 `get()`)에는 `:=` 대신 `var x: T =`. 타입 있는 컬렉션(`Array[String]`), JSON 값은 `.assign()`, 형변환은 `as` + null 검사.
- 시그널 핸들러는 `_on_<발신자>_<시그널>`, 불리언은 `is_`/`has_`/`can_` 접두사.
- 공개 함수와 클래스에는 `##` 문서 주석. 기획 미정은 `TODO(기획):`.

### 4.6 다국어 (Godot 번역)
- Godot 내장 번역(`TranslationServer`, CSV 번역 리소스)을 쓴다. 지원 언어는 `GameSettings.LOCALES`(ko, en)이고, 원본은 `localization/<영역>.csv`(열: `keys,ko,en`, UTF-8)다. `project.godot`의 `internationalization/locale/translations`에 등록한다.
- **번역되는 문자열의 원본은 CSV 하나다.** DB에 같은 문구를 두지 않는다. DB는 id만 갖고, 키는 id에서 만든다 (DB의 `*_key` 함수).

  | CSV | 내용 | 키 |
  |---|---|---|
  | `skills` | 스킬 이름·설명·해금 기능 | `SKILL_<ID>_NAME`/`_DESC`, `SKILL_FEATURE_<기능>` |
  | `weapons` | 무기 이름·설명 | `WEAPON_<ID>_NAME`/`_DESC` |
  | `shop` | 청구 아이템 이름·설명, 서브탭 | `SHOP_<ID>_NAME`/`_DESC`, `SHOP_TAB_<탭>` |
  | `cards` | 영감 카드 이름 | `CARD_<ID>_NAME` |
  | `lore` | 기록물 제목·본문 | `LORE_<ID>_TITLE`/`_BODY` |
  | `endings` | 엔딩 제목·본문 | `ENDING_<번호>_TITLE`/`_BODY` (id 대문자) |
  | `adjutant` | 부관 대사 | `ADJUTANT_<이벤트>_<번호>` (`AdjutantLines.LINES`는 이벤트별 대사 수) |
  | `stats` | 스탯·조각 재질·자원 이름 | `STAT_<키>`, `MATERIAL_<재질>`, `RES_<ID>`, `RES_FREE` |
  | `ui` | UI 문구, 첫 힌트 | `UI_<화면>_<이름>`, `HINT_<ID>` |
- 조회: DB 데이터는 DB 함수(`WeaponDB.weapon_name`, `ShopDB.item_name`, `Balance.stat_label`, `Res.res_name` 등), UI 문구는 노드에서 `tr("UI_...")`, 정적 함수에서 `Loc.t("UI_...")`. UI 키는 코드에 문자열 그대로 적는다 (테스트가 코드에서 `"UI_..."`를 찾아 CSV와 맞춘다).
- **언어는 실행 중에 바뀐다** (설정 화면). 그래서:
  - 고정 문구(제목, 버튼, 탭 이름, 옵션 항목, `Label3D`)는 `tr()` 없이 **키를 그대로** 넣는다. Control·`Label3D`가 자동 번역해 그리고 언어가 바뀌면 다시 그린다. 이런 라벨의 글을 읽는 테스트용 함수는 `tr(label.text)`를 돌려준다 (`Hud.floor_text` 등).
  - 포맷·조합 문구는 `tr()`로 만들고 메뉴를 열 때나 갱신할 때 다시 만든다. 만든 글을 들고 있는 노드는 `NOTIFICATION_TRANSLATION_CHANGED`에서 다시 만든다 (`Elevator`).
- 포맷 문자열(`%d`, `%s`, `%.1f`)은 언어마다 **같은 순서·개수**로 쓴다 (GDScript `%`는 위치 지정이 없다). 줄바꿈은 CSV에 `
`으로 적는다 (가져오기가 풀어 준다).
- **새 항목을 추가하면 같은 작업에서 CSV에 모든 언어 행을 채운다.** 영문도 §2.4 용어표와 톤을 따른다. 빠진 키·빈 칸·남는 키·영역 간 중복·언어 간 자리표시자 불일치는 `tests/unit/test_localization.gd`가 잡는다. 새 영역 CSV는 그 테스트의 `AREAS`와 `project.godot`에 등록한다.
- 언어는 OS를 따르지 않고 `GameSettings.locale`(settings.cfg `[general] locale`, 기본 ko)을 `apply_locale()`로 적용한다. 테스트는 훅이 한국어로 고정한다.
- 플레이어에게 보이는 문구는 모두 CSV에 있다. 언어 선택은 설정 > 게임플레이에 있고, 선택 목록의 언어 이름(`GameSettings.LOCALE_NAMES`)은 번역하지 않는다.

---

## 5. Godot 사용 규칙 (프로젝트 고유)

- **노드 참조**: 같은 씬은 `%UniqueName`, 씬 바깥 여러 대상은 그룹. `get_parent()`, `get_node("../..")`, `get_tree().root.get_node(...)`는 쓰지 않는다. 외부 의존은 `@export`, 시그널, 주입 메서드(`setup()`, `bind()`)로 받는다.
- 프로토타입 단계라 노드를 **코드로 조립**한다. 아트·레벨이 들어가면 그 부분을 `.tscn`으로 옮기고 `@export`/`%이름` 참조로 바꾼다.
- 시그널은 Callable 문법(`sig.connect(_on_x)`, `.bind(...)`). 오토로드 시그널에 람다를 연결했다면 직접 끊거나 캡처 대상을 `is_instance_valid()`로 확인한다.
- **입력**: 게임플레이는 `_unhandled_input`, UI는 `_gui_input`/시그널. 키 대신 InputMap 액션 이름. 좌클릭 상호작용은 `Player.try_click()`에서 처리한다 (헤드리스 테스트는 `try_click()` 직접 호출).
- **일시정지**: 노드마다 `process_mode`를 명시한다. 모달 UI는 `ALWAYS`, `main`은 `PAUSABLE`(그래야 에너지가 멈춘다).
- 물리 질의·이동은 `_physics_process`, 시각 보간·UI는 `_process`. 할 일 없는 노드는 `set_process(false)`. 물리 질의는 `collision_mask`로 좁힌다.
- 해제됐을 수 있는 참조(`await` 뒤 포함)는 `is_instance_valid()`. 데이터·로직 클래스는 `RefCounted`.
- 최적화는 프로파일러로 측정한 다음에 한다.
- **대량 반복 오브젝트** (자원 픽업, 파편, 바닥 소품처럼 같은 메쉬가 수백 개 놓이는 것):
  - 메쉬·재질은 공유 캐시 하나를 쓴다 (§4.4). 색 차이는 인스턴스 색·재질 틴트로 낸다.
  - 재질은 불투명(Opaque) + 기본 PBR. 알파 클립·투명 블렌딩·추가 패스(`next_pass`)·무거운 셰이더를 쓰지 않는다.
  - 장식용에는 물리 바디·충돌체를 붙이지 않는다. 충돌이 필요한 개체는 게임플레이가 일어나는 소수로 한정하고 기본 도형(Box·Sphere·Capsule)을 쓴다. 자원 픽업은 충돌체 없이 고정 착지 높이를 쓴다.
  - 작은 개체는 그림자를 드리우지 않는다 (`cast_shadow = OFF`). 가시 거리(`visibility_range_end`)는 화면에서 2px 안팎이 되는 거리 안쪽에서만 의미가 있고, 게임플레이 아이템(픽업)은 숨기지 않는다. 쓰게 되면 투명 페이드(`VISIBILITY_RANGE_FADE_SELF`) 대신 즉시 전환(`FADE_DISABLED`).
  - `MultiMeshInstance3D`는 측정으로 병목(프레임 시간, 노드별 `_process`)이 확인된 뒤에 쓴다. Forward+는 같은 메쉬·재질의 개별 `MeshInstance3D`도 묶어 그리므로 드로우 콜만으로는 판단하지 않는다. 쓰게 되면 구역·층 단위로 나눠 컬링이 유지되게 하고, 제자리 회전 같은 반복 움직임은 셰이더로, 인스턴스별 색·값은 인스턴스 사용자 데이터로 넘겨 움직이는 개체만 변환을 고친다 (예: `PickupField`). 측정: `"$G" --path . -s res://tools/perf/run_pickup_bench.gd` (창 모드, 옵션은 파일 주석).
- **충돌 레이어**는 `Layers` 상수(`scripts/core/layers.gd`)로 참조한다: 1 `WORLD`, 2 `DESTRUCTIBLE`, 4 `PLAYER`, 8 `CLICKABLE`. 좌클릭 대상 규약 = `CLICKABLE` 레이어 + `click()` + `click_prompt()` (예: `AdjutantNpc`, `Fabricator`).
- **버전 관리**: `project.godot`, `.tscn`, `.tres`, `.gd`, `*.uid`, `*.import`는 커밋하고 `.godot/`는 커밋하지 않는다. 리소스는 텍스트 포맷(`.tscn`/`.tres`)만. 파일 이동·이름 변경은 Godot FileSystem 독에서 (밖에서 옮겼으면 `.uid`도 함께). `project.godot`을 직접 고칠 때는 섹션 형식을 지킨다.
- **`addons/` 아래 플러그인(GUT 등)은 수정하지 않는다.** 외부 코드이므로 파일을 고치거나 지우거나 서식을 바꾸지 않는다. 플러그인 동작을 바꿔야 하면 프로젝트 쪽(설정 `.gutconfig.json`, 훅 `tests/hooks/` 등)에서 처리하고, 그래도 안 되면 사용자에게 묻는다. 작업 중 `addons/` 파일이 바뀌어 있으면 커밋에 넣지 않고 사용자에게 알린다.

---

## 6. 구현 주의사항

### 6.1 Godot 4.7 함정 (실제로 겪은 것)
| 증상 | 원인 / 해결 |
|---|---|
| `Cannot infer the type of "x"` | Variant 반환값에 `:=`를 썼다. 타입을 명시한다. |
| `String formatting error: unsupported format character` | GDScript `%` 포맷은 `%g`가 없다. `UiKit.signed_num()` 등을 쓴다. |
| 코드로 만든 Control의 크기가 0이거나 위치가 이상함 | `set_anchors_preset()`는 오프셋을 다시 계산하지 않는다. **`add_child` 후 `set_anchors_and_offsets_preset(preset, PRESET_MODE_MINSIZE, margin)`**. 앵커를 쓰는 노드에 `position`을 직접 대입하지 않는다. |
| 한글 깨짐 / UI 글꼴·스타일이 안 먹음 | 테마 상속은 `CanvasLayer`에서 끊긴다. `Window.theme`이 아니라 `UiKit.install_theme()`(Godot 기본 테마에 합침)을 쓴다. `Label3D`는 `font = UiKit.font()` 직접 지정. |
| 한글이 낱말 중간에서 줄바꿈됨 | Godot 줄바꿈(ICU)은 한글을 음절마다 끊는다. `LineBreakLanguage`가 글자 노드 `language`에 `ko@lw=phrase`를 넣는다. 번역 서버 언어에 키워드를 붙이면 지워지므로 노드 속성으로 준다. 노드에 직접 `language`를 정하면 그 값이 우선한다. |
| 글자가 □로 나옴 | UI 글꼴은 시스템 대체가 꺼져 있다. 새 언어·기호의 글리프가 들어 있는지 `test_font_coverage.gd`로 확인한다. |
| VSCode가 `GameState`/클래스명을 "not declared"로 표시 | LSP 오탐이다. Godot CLI 결과로 판단한다. |
| 새 `class_name`이 인식되지 않음 | `Godot --headless --path . --import`로 클래스 캐시 갱신. |
| 화면 설정 미적용 / `Embedded window can't be moved.` | 에디터 내장 실행에서는 OS 창을 조작할 수 없다. 창 조작 전 `GameSettings.can_change_window()`. 화면 설정은 `GameSettings`(`user://settings.cfg`)이고 헤드리스·내장 실행에서는 `apply()`가 아무것도 안 한다. 창 동작은 단독 GUI 실행으로 확인한다. |
| ESC 처리 순서 | 열린 UI(자식)가 `_unhandled_input`을 먼저 받아 닫고 `set_input_as_handled()`. 자유 이동 중일 때만 `main`이 일시정지 메뉴를 연다. 종료 시 저장 후 종료. |
| 파괴 처리 중 재귀/중복 | `Destructible.break_piece`의 `_is_broken` 가드, 층 붕괴 중 `Building._collapsing` 가드. |
| 시그널 콜스택 안에서 씬 전환·모달 열기 | `call_deferred`로 미룬다 (`_show_ending`, `_try_show_cards`). |
| 실행 중 환경광 세기를 바꿔도 그대로 | 실행 중 바꿀 환경광은 하늘(`AMBIENT_SOURCE_SKY`) 대신 단색(`AMBIENT_SOURCE_COLOR`)을 쓴다 (`LightingRig`). |
| 테스트가 실제 세이브/설정을 덮어씀 | GUT 훅(`tests/hooks/pre_run.gd`/post-run)이 `GameState.save_path`·`GameSettings.path`를 바꾸고 지운다. 훅을 거치지 않는 실행 경로를 만들지 않는다. |
| GUT 테스트가 일시정지 중 멈춤 | `wait_seconds()`는 일시정지 동안 진행되지 않는다. `get_tree().create_timer(t).timeout`(process_always)을 쓴다. `wait_process_frames`/`wait_physics_frames`는 괜찮다. |
| 번역 CSV를 고쳤는데 게임·테스트에 반영되지 않음 | `.translation`은 CSV 가져오기 결과물이다. 고친 뒤 `--import`를 돌린다. 커밋은 CSV와 `.csv.import`만 한다 (`.translation`은 gitignore, 가져오기가 다시 만든다). |
| 번역 리소스의 키 목록이 비어 있음 (`OptimizedTranslation does not store the message texts`) | 가져오기가 압축(`compress`)하므로 `get_message_list()`가 안 된다. 키 목록이 필요하면 CSV를 직접 읽는다 (`test_localization.gd`). |
| GUT가 통과(종료 코드 0)인데 테스트 파일 하나가 통째로 안 돌았음 | 테스트 스크립트에 파싱 에러가 있으면 GUT는 그 파일을 건너뛰고 나머지만 돌린다 (종료 코드 0). 결과의 `Scripts` 개수와 출력의 `SCRIPT ERROR`/`Parse Error`를 확인한다. 흔한 원인은 타입 없는 값(`_main.hud` 등)에 `:=`. |
| 헤드리스 테스트에서 MultiMesh 인스턴스 변환·데이터가 0이고 `buffer`가 비어 있음 | 더미 렌더러는 인스턴스 값을 저장하지 않는다. 인스턴스 값을 다시 읽지 말고(GPU 읽기도 느리다) 원본 상태 배열에서 다시 쓴다. 테스트는 그 원본 배열과 `visible_instance_count`로 확인한다 (`PickupField.Batch`). |
| 통합 테스트 순서 | `tests/integration/test_gameplay_loop.gd`는 main 씬 하나를 공유하는 순서 의존 흐름이다. 번호 순서를 지키고 `after_each`에서 일시정지를 해제한다. |

### 6.2 게임 규칙 불변식 (상세: DESIGN.md §5~6)
- 공격·드론·로봇개는 **`GameState.current_floor` 조각만** 대상으로 한다. 발밑 슬래브는 아래층 천장이다.
- **층 스트리밍**: 조각은 현재 층과 아래층만 만들고(`Building.LIVE_FLOORS`), 그 아래는 외피(`_shell`)다. 내려갈 때 새 아래층은 여러 프레임에 나눠 만든다(`_stream_floors`, `is_streaming()`). 모든 층에 조각이 있다고 가정하지 않는다 (`_alive[f]` 직접 접근 금지, `built_floors()`로 확인). `destroyed_ids`에는 현재 층 것만 저장한다.
- **세이브 호환**: 조각 id(`f{층}_{세대}_c_{사각형}_{x}_{z}_{겹}`, `f{층}_{세대}_w_{벽}_{열}_{행}_{겹}`)는 평면이 결정론적이라는 전제로 저장된다. `BuildingPlanDB.UNITS`(순서·offset·mirror), `UnitPlanDB` 유형의 footprint/walls 순서·개구부, `Building` 분할 규칙(`CEILING_TILE_MAX`, `WALL_SEG_MAX`, 세로 구성, `CEILING_LAYERS`/`EXTERIOR_WALL_LAYERS`/`INTERIOR_WALL_LAYERS`)을 바꾸면 **`SAVE_VERSION`을 올리고 `GameState.from_dict`에 마이그레이션을 넣는다** (이력: DESIGN.md §5).
- **평면 좌표**: 평면 수치는 도면 좌표(실제 치수)이고 월드 = 도면 × `Balance.PLAN_SCALE`(세로 `HEIGHT_SCALE`)이다. 월드 좌표는 `BuildingPlanDB`의 배율 적용 함수(`to_world`, `unit_walls`, `hall()`, `shaft()`, `stair()`, `core_walls()`, `hall_spawn()`, `outline()` 등)로만 얻는다. 배율 변경은 조각 id를 바꾸지 않지만 1타당 조각 수가 바뀌므로 §8 절차(calibrate + summary)를 따른다. 평면 데이터의 유효성(실·기록물이 평면 안, 현관문이 계단홀로, 세대·코어 비중첩)은 `tests/unit/test_unit_plan.gd`가 검증한다.
- 코어(`BuildingCore`)는 파괴되지 않는 WORLD 구조다. 계단 막이(`stair_block_volume()`), 외곽 이탈 차단 벽(`_boundary`, 외곽선 바로 바깥이라 조준 레이는 외벽 조각에 먼저 닿는다), 엘리베이터 정지층 규칙은 DESIGN.md §5.
- 조각 HP는 재질별(`Balance.piece_hp`), 겹 HP는 `Balance.layer_hp`, 철거량·자원은 `Destructible.share`를 곱한다. 범위 질의는 `viewpoint`를 넘겨 드러난 겹만 받고(공격·드론·충격파·약점 연쇄 모두), 남은 피해는 뒤 겹으로 넘어간다.
- 외벽·코어에 닿는 벽의 맨 윗줄 조각은 `FLOOR_HEIGHT`까지, 칸막이벽은 `CEILING_HEIGHT`까지다. 맨 윗줄 판정은 높이가 아니라 레이아웃의 `top_row`로 한다.
- 피해량은 정수다 (`Combat.roll_hit`). 기본 피해가 0보다 크면 최소 1.

---

## 7. 작업 절차

1. 변경 전에 이 문서, DESIGN.md의 관련 절, 관련 DB/클래스를 읽는다. 기획 미정 사항은 임의로 확정하지 말고 `TODO(기획)`로 남긴 뒤 사용자에게 보고한다.
2. 구현 후 반드시 검증한다:
   ```bash
   "C:/Program Files/Godot/Godot.exe" --headless --path . --import          # 클래스 캐시
   "C:/Program Files/Godot/Godot.exe" --headless --path . --quit-after 120  # 런타임 에러 확인
   "C:/Program Files/Godot/Godot.exe" --headless --path . -s addons/gut/gut_cmdln.gd   # GUT, 종료 코드 0 = 통과 (파싱 에러 파일은 건너뛴다, §6.1)
   ```
3. 밸런스에 영향을 주는 변경은 §8 절차를 따른다.
4. 새 규칙이나 시스템에는 **GUT** 테스트를 추가한다 (`extends GutTest`, 파일·함수 모두 `test_` 접두사, `assert_*`). 순수 로직은 `tests/unit/`, 흐름은 `tests/integration/`. 테스트 결과 확인에 `print()`를 쓰지 않는다.
5. 시각적인 변경은 `--write-movie <scratch>/shot.png --fixed-fps 30 --quit-after N`으로 프레임을 캡처해서 확인한다. 임시 스크립트는 작업 후 삭제한다.
6. 구조나 동작이 바뀌면 DESIGN.md를, 규칙이 바뀌면 이 문서를 갱신한다. 같은 사실을 두 문서에 중복해서 적지 않는다.
   - 문서 본문에는 현재 상태만 적는다. 문서(이 문서, `docs/`, `tools/blender/README.md`)의 **내용**을 바꾸면 이유와 이전 값을 [docs/CHANGELOG.md](docs/CHANGELOG.md) 맨 위 날짜 항목에 같은 작업에서 남긴다. 오탈자·서식 수정은 제외한다. CHANGELOG.md도 git으로 관리하며 문서 변경과 같은 커밋에 넣는다. 작업 전에 읽을 필요는 없다.
7. 커밋과 푸시는 사용자가 요청할 때만 한다.
8. 3D 모델링 작업은 **blender-skills**로 검토하고 계획한 뒤 §9를 따른다.
9. 오픈소스 코드·글꼴·에셋을 프로젝트에 추가할 때는 같은 작업에서 원본 저작권 고지와 라이선스 전문을 보관하고, [오픈소스 라이선스 씬](scenes/open_source_licenses_screen.tscn)에 표시되도록 `OpenSourceLicenseDB.ENTRIES`에 이름과 파일 경로를 등록한다. 게임에 배포하는 항목의 고지 파일은 내보내기에도 포함한다.

---

## 8. 밸런스 작업 지침 (밸런스 시뮬레이터 필수)

밸런스 작업에는 임시 스크립트를 새로 만들지 않는다. **`tools/balance_sim/` 시뮬레이터를 쓰고, 필요한 기능은 시뮬레이터에 추가한다.**

### 8.1 대상
`Balance`의 수치, 수치 DB(`WeaponDB`, `SkillTreeDB`, `CardDB`, `ShopDB`)의 비용·모디파이어, 평면(`BuildingPlanDB`, `UnitPlanDB`)·조각 분할 규칙·공격 판정(`AttackController.query_cell_hits`, `query_pieces`), 진행 속도에 영향을 주는 새 시스템.

### 8.2 절차
1. **변경 전 기준선**: `--mode=summary` 결과를 기록한다.
2. 수치를 바꾼다.
3. **변경 후 비교**: `--mode=summary`를 다시 돌린다. 유형별 완료 일수, 카드 등장일·간격, 무기 획득일, 엔딩의 전/후를 표로 보고한다.
4. 목표(`SimSuite.TARGETS`)를 어기면 다시 맞춘다. 카드 주기는 `--mode=sweep`으로 후보를 찾는다. 시드 1개만 보지 않는다 (기본 12개, 카드 선택 운에 따른 편차까지 확인).
5. 평면, 조각 분할, 공격 판정을 바꿨다면 `--mode=calibrate`로 `ProgressionSim.PIECES_PER_HIT`를 갱신한다 (`test_hit_calibration.gd`가 ±20% 초과 시 실패).
6. GUT 전체(`test_balance_targets.gd` 포함)를 통과시킨다.

### 8.3 명령
```bash
G="C:/Program Files/Godot/Godot.exe"
"$G" --headless --path . -s res://tools/balance_sim/run_sim.gd                      # 전체 유형 요약 + 목표 점검 (위반 시 종료 코드 1)
"$G" --headless --path . -s res://tools/balance_sim/run_sim.gd -- --profiles=standard --card_base=25   # 후보값 가정 실행
"$G" --headless --path . -s res://tools/balance_sim/run_sim.gd -- --mode=days --profile=casual --seed=3
"$G" --headless --path . -s res://tools/balance_sim/run_sim.gd -- --mode=sweep --card_base=25,30,35 --card_min=1.5,1.7
"$G" --headless --path . -s res://tools/balance_sim/run_sim.gd -- --mode=calibrate
"$G" --headless --path . -s res://tools/balance_sim/run_sim.gd -- --set=work_efficiency=0.6   # 유형 필드 덮어쓰기
```

### 8.4 구성과 확장 규칙
- 구성: `ProgressionSim`(한 판 진행 모델, 실제 규칙을 그대로 쓰고 플레이만 평균 근사), `SimProfiles`(플레이어 유형 데이터, 새 유형은 항목만 추가), `SimSuite`(시드 실행·요약, **목표 `TARGETS`**, 임계치 탐색), `HitCalibrator`(1타당 조각 수 실측), `run_sim.gd` → `sim_cli.gd`(CLI. `run_sim.gd`는 오토로드보다 먼저 컴파일되므로 프로젝트 클래스를 참조하지 않는다).
- **시뮬레이터와 게임의 규칙을 이중으로 구현하지 않는다.** 공식은 게임 쪽 정적 함수(`Balance.card_threshold_with`, `EndingResolver.automation_ratio` 등)로 빼서 함께 쓴다.
- 진행 속도에 영향을 주는 시스템을 추가하면 **같은 작업에서 `ProgressionSim`에도 반영한다.** 모델에 없는 것은 `progression_sim.gd` 상단 주석에 적는다.
- **밸런스 목표(`TARGETS`)는 사용자와 합의한 값이다.** 임의로 바꾸지 않는다. 바꾸면 DESIGN.md §9도 고친다.
- 시뮬레이터는 경향을 보는 도구다. 결론은 "모델 기준"임을 밝히고, 체감 확인이 필요한 부분은 실제 플레이 확인을 요청한다.

---

## 9. 3D 에셋 파이프라인 (Blender → Godot)

### 9.1 도구
- 3D 작업은 **blender-skills**(진입점 `blender-director`)로 검토·계획하고, Blender 5.1+와 **공식 Blender Lab MCP**를 쓴다. 설치·등록 방법과 MCP 도구 이름 대응은 [tools/blender/README.md](tools/blender/README.md). blender-skills는 PC의 사용자 skill 폴더(Claude Code `~/.claude/skills/`, Codex `~/.agents/skills/`)에 둔다. `.claude/`, `.agents/`, `.codex/`, `.mcp.json`은 커밋하지 않는다.
- 에셋은 **다시 만들 수 있는 빌드 스크립트**로 만든다 (`tools/blender/<세트>/build_kit.py`, `blender --background --factory-startup --python ...`). MCP는 열린 장면 조사, 스크린샷 비교, 검증에 쓴다.
  - 결과물(`.glb`, `.png`, `.tres`, `.blend`)을 손으로 고치지 않는다. 스크립트를 고쳐서 다시 빌드한다.
  - Blender에서 손으로 만든 에셋은 그 `.blend`가 원본이고 §9.2 폴더 규칙을 따른다.
- 세트끼리 공유하는 코드는 `tools/blender/common/`에 둔다.

### 9.2 폴더 / 이름
`<세트>`는 에셋 묶음 폴더 이름이다 (`apartment`, `interior`, `pickups`, `weapons`). 모델·텍스처·재질 폴더가 같은 세트 이름을 쓴다.

| 경로 | 내용 |
|---|---|
| `assets/models/<세트>/<세트>_kit.glb` | 빌드 스크립트로 만든 키트(메쉬 여러 개를 한 파일에) |
| `assets/models/<세트>/SM_<이름>.glb` | 메쉬 하나짜리 모델 (외부 제공 GLB 포함, 예: `pickups/SM_Stone01.glb`, `weapons/SM_HammerDrill.glb`). 이미지 파일을 모델 폴더에 두지 않는다 |
| `assets/models/<세트>/source/<세트>_kit.blend`, `SM_<이름>.blend` | Blender 원본 + 미리보기 장면 (`source/.gdignore`로 가져오기 제외) |
| `assets/textures/<세트>/T_<이름>_{BC,N,ORM,Mask}.png` | 텍스처. BC = 기본색(sRGB), N = OpenGL 노멀, ORM = R 차폐 / G 거칠기 / B 금속성, Mask = 단일 채널 마스크 |
| `assets/materials/<세트>/MAT_<이름>.tres` | 텍스처 있으면 `ORMMaterial3D`, 기본색만 있거나 없으면 `StandardMaterial3D`, 월드 투영 표면은 `ShaderMaterial` |
| `assets/shader/<이름>.gdshader` | 세트 공유 셰이더 (snake_case) |

- `<이름>`은 PascalCase(`HammerDrill`, `Stone01`)이고, 변형은 `_`로 잇는다 (`MAT_Int_Wall_Plaster_Damaged`, `T_Cracks_Mask`). 무기 모델 이름은 무기 id의 PascalCase다 (`massive_breaker` → `SM_MassiveBreaker`).
- Blender 안의 이름은 skill 폴더의 `references/naming-conventions.md`: 메쉬 `SM_`, 재질 `MAT_`, 텍스처 `T_`, 컬렉션 `COL_`, 카메라 `CAM_`, 조명 `LGT_`, 미리보기 전용 `PRV_`(내보내지 않음).
- 무기 모델은 `WeaponDB`의 `model`/`model_scale`로 연결하고, 축 규약은 `WeaponView` 주석에 있다.
- 파일 이름·위치 규칙은 `tests/unit/test_asset_naming.gd`가 검사한다.

### 9.3 규칙
- 단위 1 = 1m. Blender Z-up → glTF/Godot Y-up (내보내기가 변환). 실내 쪽/앞쪽은 Blender −Y = Godot +Z.
- **게임 격자에 맞춘다**: 모듈 폭 `Balance.WALL_SEG_MAX`(2.8m), 반 모듈 1.4m, 층고 `Balance.FLOOR_HEIGHT`(3.075m). 격자 수치를 바꾸면 `apartment_kit/texgen.py`, `interior_kit/interior_tex.py`의 `MODULE_WIDTH`/`FLOOR_HEIGHT`(/`CEILING_HEIGHT`)도 바꾸고 다시 빌드한다 (`test_apartment_kit.gd`, `test_interior_kit.gd`가 잡는다).
- 외관 모듈의 기준점은 바닥 중앙, 뒷면(로컬 y = 0)을 구조 외벽 바깥면에 붙여 바깥으로 돌출한다. 모서리 모듈은 건물 모서리가 원점이다.
- 문·창 메쉬 폭 = 문·창 조각 폭(개구부 폭 × `PLAN_SCALE`을 `WALL_SEG_MAX` 이하로 나눈 열), 높이 = `DOOR_HEIGHT`/`SILL_HEIGHT`. 개구부 폭이나 `WALL_SEG_MAX`를 바꾸면 `interior_kit/build_kit.py`의 `DOOR_WIDTHS`/`WINDOW_WIDTHS`/`SLIDING_WIDTHS`와 `InteriorModelDB.DOORS`를 맞춘다 (`test_opening_pieces_have_kit_meshes`).
- GLB에는 이미지를 넣지 않는다 (`export_image_format="NONE"`). `.glb.import`의 재질 매핑(`use_external`)이 `assets/materials/<세트>/*.tres`를 연결해 텍스처를 공유한다.
- 텍스처 `.import`는 3D용(`compress/mode=2`, `mipmaps/generate=true`, 노멀맵 `compress/normal_map=1`). 헤드리스 가져오기는 이를 감지하지 못한다.
- 위 두 가지는 손으로 고치지 않는다: 빌드 → `Godot --headless --path . --import` → `python tools/blender/common/godot_import.py <세트>` → 다시 `--import` (멱등).
- 색 변형은 텍스처를 늘리지 않고 재질 틴트(`albedo_color`)로. 인스턴스별 색은 `set_surface_override_material`.
- 반사 환경이 약한 실내에서는 금속성이 높은 재질이 검게 보인다. 소품 금속 재질은 금속성 0.4 안팎.
- 예산: 외관 모듈 1개당 1k 삼각형 이하, 타일 텍스처 2048². LOD는 Godot 자동 생성(`meshes/generate_lods`). 외관 모듈은 충돌체가 없다.
- 소형 소품(픽업·파편 등 1m 미만, 대량 배치) 텍스처는 512² 이하, 1인칭 무기 텍스처는 2048² 이하. 이미지가 내장된 외부 GLB도 §9.2 폴더·이름 규칙을 따른다: 도구 스크립트가 내장 이미지를 예산 크기의 `T_<이름>_BC.png`로, 재질을 `MAT_<이름>.tres`로 꺼내고 `.glb.import`가 내장 이미지를 버리고(`gltf/embedded_image_handling=0`) 그 재질을 `use_external`로 연결한다. GLB 원본은 고치지 않는다. Godot의 자동 추출(`embedded_image_handling=1`)은 모델 폴더에 `<glb>_<이미지>.jpg` 이름으로 꺼내므로 쓰지 않는다 외부 GLB를 추가하면 `tools/external_models/build_external_models.gd`의 `MODELS`에 세트·이름·예산 크기를 넣고 파일 주석의 순서로 실행한다 (검사: `test_pickup_assets.gd`, `test_asset_naming.gd`).
- 검증: ① 빌드 스크립트 `--preview <png>` 렌더로 참조와 비교 ② 헤드리스 가져오기 + GUT ③ `--write-movie` 엔진 화면 캡처 (Forward+ 화면으로 최종 판단).

### 9.4 Git LFS
- `.gitattributes` 기준: 3D 포맷(`*.blend`, `*.glb`, `*.fbx`, `*.obj` 등)·텍스처 원본(`*.psd`, `*.exr`, `*.tga` 등)은 어디서든, 이미지·glTF 버퍼·오디오는 `assets/` 아래만 LFS다.
- Godot 텍스트 파일(`.import`, `.uid`, `.tres`, `.tscn`)은 일반 커밋. 클론 후 `git lfs install` 한 번. `*.blend1`은 gitignore.

### 9.5 세트 현황
- `apartment_kit`(외관 모듈 31개): 외피 층 외관만 연동 (`FacadeShell`, DESIGN.md §5 "외관"). 작업층 외벽 조각은 색 띠만 같다.
- `interior_kit`(내피 표면 재질·소품 28개, 월드 투영 셰이더 `interior_surface.gdshader`): 문·창·천장 몰딩만 연동 (`InteriorDressing`, DESIGN.md §5 "조각 꾸미기"). 나머지 연동은 미정.
- `pickups`(외부 제공 GLB): 골재 `SM_Stone01~03.glb`와 철근 `SM_RebarBundle01~02.glb`를 `PickupMeshes`로 연동. 텍스처·재질(512²)은 `tools/external_models/build_external_models.gd`로 다시 만든다.
- `weapons`(1인칭 무기 5종 `SM_<무기 id PascalCase>.glb`, 외부 제공 GLB): `WeaponDB`의 `model`로 연동. 텍스처·재질(2048²)은 위 도구로 다시 만든다.
- 모듈·재질·텍스처 목록, 다시 빌드 명령, 연동 시 정할 것은 [tools/blender/README.md](tools/blender/README.md).

---

조작: WASD/화살표, 마우스, Space, 좌클릭(부관·제조기·엘리베이터 버튼), E(기록물), Tab(캠프 상태 팝업), Esc(일시정지 메뉴). 디버그: F1 자원, F2 철거량, F3 하루 종료. (상세: DESIGN.md §10)
