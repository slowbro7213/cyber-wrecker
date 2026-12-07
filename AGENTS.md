# AGENTS.md — CyberWrecker

이 저장소에서 작업하는 AI 에이전트/개발자를 위한 지침입니다. 작업 전에 반드시 읽으세요.
상세 시스템 설계는 [docs/DESIGN.md](docs/DESIGN.md)를 참고합니다. 이 문서는 **기획 의도 + 규칙 + 주의사항**을 다룹니다.

---

## 1. 프로젝트 개요

| 항목 | 내용 |
|---|---|
| 가제 | CyberWrecker — SF 세계관의 철거용역 |
| 엔진 | Godot 4.7 (GDScript, GL Compatibility, Jolt Physics) |
| 장르 | 1인칭 클릭커 / 증분(incremental) |
| 핵심 재미 | ① 건물을 빠르고 액션감 있게 부수는 스트레스 해소 ② 성장 + 자동화가 결합된 기하급수적 파괴력 |
| 현재 단계 | 프로토타입 뼈대 (전체 루프 동작, 수치·연출·콘텐츠는 임시) |

---

## 2. 기획 요약

### 2.1 세계관
- 서기 2100년 안팎. 카르다쇼프 척도로 0유형 극후반(0.9~)에 해당한다. 초기 핵융합, 일부 자연재해 제어, 태양계 개발 초중기, 노화 역전, 사이보그화, 마인드 업로딩, 인공 자궁이 존재한다.
- 기술 혜택은 자본과 권력 순으로 돌아간다. 이 기술적 불평등이 생물학적 계급화로 이어졌다.
- 인구가 폭증했지만 지구의 **공간**은 한정되어 있다. 그래서 부동산이 최상위 자산이다. 하층민은 지하나 닭장 아파트에 살면서 가상 세계에서 주로 활동한다.
- 초지능(ASI)은 최상위 전략만 맡고, 실제 실행은 '멍청하지만 예측 가능한' 하위 AI가 맡는다. 하위 AI도 목적 바깥에서는 자율적으로 판단한다.
- 무대 사회: **자유주의 블록**에 속하지만 빈부격차가 극심하다. 슬럼화된 아파트 단지에 남아 있던 무단 점유민들은 초대형 부동산 기업에 의해 쫓겨났다.
- 전체 분위기는 음울한 디스토피아가 아니다. 극단적으로 나쁜 것은 최하층의 삶뿐이다.

### 2.2 컨셉 / 스토리
- 사람은 모두 떠났고 폐가전과 가구만 남은 대규모 아파트 단지다. 구조는 2026년의 철근콘크리트 벽식 아파트와 거의 같다.
- 플레이어는 **완전한 로봇**이고 향상된 AI를 탑재했다. 임무는 단지 내 아파트 **1개 동** 철거다. 상부는 비용 최적화를 이유로 단독 작업, 외부 지원 최소화, 현장 자원 재활용을 결정했다.
- **AI 부관**: 상부(기업)에 충실하게 프로그래밍되어 있다. 효율과 최적화만 말한다. 플레이어는 부관에게 아이템을 청구한다. 무기는 캠프의 제조기에서 직접 제조한다.
- **기록물**(노트, 아이패드)로 세계관과 이야기를 짐작할 수 있다. 아이패드는 전력을 공급해야 볼 수 있다.
- 전달하려는 주제:
  - 수익성만 좇느라 미감, 도시의 미래 설계, 주거민의 삶의 질과 거주권이 무시되는 한국 사회의 부동산 인식
  - 극도로 자본화·기업화된 시장에 의해 원주민이 쫓겨나는 유럽의 실상
- 톤 가이드: 부관과 상부는 수익성과 효율 이야기만 한다. 주민의 목소리는 기록물로만 남는다. **설교하지 말고 대비로 보여준다.**

### 2.3 엔딩 (세력 친밀도 + 클리어 방식)
| 엔딩 | 조건 | 내용 |
|---|---|---|
| 1 | 일반 클리어 | 로봇의 지능이 지침에 길들여졌음이 확인되고, 다른 지역으로 재배치되어 다음 철거를 이어간다. (AI는 목표와 윤리 사이에서 선택한다는 테마) |
| 2 | 자동화 최대 | 기획 미정 |
| 3.1 | 자동화 + 무기강화 최대 | 인간에게 위협 요인으로 판정되어 제거된다 |
| 3.2 | 자동화 + 무기강화 최대 | 로봇 단체가 스카우트해 간다 |
| 4 | 자동화 0 + 무기강화 최대 | 기획 미정 (4.1) |

### 2.4 게임 시스템 (기획 원문 기준)
- 캠프에서 하루를 시작한다. 게임을 시작하면 UI 없이 캠프에서 자유롭게 이동한다. 캠프 UI(스킬트리, 청구 탭 2개. 청구는 장비 / 모듈 / 장치 서브탭)는 **AI 부관을 조준하고 좌클릭할 때** 열린다. 무기 제조 UI는 부관 옆 **제조기**를 좌클릭하면 열리며, Level 2 스킬 '제조술'을 습득해야 해금된다. 청구와 무기 제조는 항목을 **행렬 카드**(미리보기 이미지/메시 자리 + 이름표 + 버튼·요구 자원)로 보여 주고, 상세 효과와 설명은 마우스오버 설명창에만 띄운다. 상태(스탯) 화면은 따로 뺀 **상태 팝업**이고, 아파트에 들어가기 전(캠프)에만 HUD 좌상단 [상태] 버튼(또는 Tab)으로 연다. 작업 중에는 버튼이 숨는다. 1층 로비문으로 들어가 로비 엘리베이터 앞(노란 표시)에 들어서면 하루가 시작되고, 아직 철거하지 않은 최고층(작업층)의 엘리베이터 앞으로 곧바로 이동한다 (출근 이동 시간 개념은 쓰지 않는다). 건물은 계단식(홀식)으로, 한 층에 2세대(판상형 1자 + 타워형 ㄴ자, 각 32평형 도면을 게임용으로 면적 약 2배·천장고 1.25배 과장)가 계단·엘리베이터 코어 양옆에 있다. 건물 안에서는 외벽·창이 뚫려도 밖으로 나가거나 떨어질 수 없다. 철거 순서는 **천장 → 벽 → 아래층**이다. 동 사이 경계는 울타리로 막혀 있다.
- 공격: 사거리 안에서 마우스 포인터(화면 중앙)를 대고 있기만 하면 자동으로 공격한다. 캐주얼하고 빠르게 진행되지만 **실력 요소도 일부 있어야 한다**.
  - 조준점은 흰 점이고 **건물 밖에서도 항상 표시**된다 (좌클릭 대상을 조준하면 하늘색). 건물 안에서 사거리에 닿으면 장비의 공격 반경을 빨간 원으로 표시한다.
- 천장/벽 HP 10. 부수면 철거량이 쌓이고 자원이 떨어진다. 근처로 가면 자동으로 습득된다. 이후 원거리에서도 자동 습득하는 아이템이 생긴다.
- 에너지: 기본 100. 초당 2.0씩 상시 소모되고, 공격할 때마다 추가로 소모된다. **0이 되면 하루가 끝난다.** 대기 중인 영감 카드를 먼저 고르고(작업 도중 조건을 채워도 카드는 이때 뜬다), 저장 후 결과 팝업(이번 철거량, 누적 철거량, 획득·보유 철거 경험치, 천장/벽/창문/문 파괴 수, 습득 자원, 현재 보유 자원 전체)이 뜨고, [캠프 복귀]를 누르면 캠프로 간다. 게임오버는 없다.
- 하루가 끝나면 캠프에서 스킬트리(철거 경험치 소모), AI 부관 청구(자원 소모), 무기 제조(자원 소모, 제조술 필요)를 한다.
- 누적 철거량이 일정 값을 넘으면 영감 카드 3장이 나오고, 반드시 1장을 고른다. 자원을 써서 다시 뽑을 수 있다.
- 스킬트리는 **Level 1 ~ 12의 트리 노드 그래프**다. Level 1은 루트 스킬 1개(액츄에이터 안정성 강화)이고, 노드마다 선행 노드(`parents`, 하나 이상)를 **모두** 습득해야 열린다 (첫 선행은 선행 중 가장 높은 레벨(보통 바로 아래 레벨), 나머지는 더 아래 아무 레벨). 효과는 노드마다 독립이다. UI는 모서리가 둥근 정사각형 노드(글자 없음, 추후 아이콘, 빈 레벨 칸도 글자 없음) + 연결선이고, Level 1이 맨 아래인 아래→위 배치다. 스크롤 대신 **마우스 휠(또는 오른쪽 막대)로 확대/축소**하고, 확대 상태에서는 좌클릭 드래그로 이동한다. 최대로 축소하면 Level 1~12 전체가 창에 들어오고, 메뉴를 열면 이 상태로 시작한다.  마우스를 올리면 큰 설명창(스킬명 + 간략 설명 + 능력치 + 비용)이 뜬다.
- 공격 속성 기본값: 피해량 0(정수), 치명타 1.0%, 치명타 배수 2.0, 빗맞을 확률 10%(조각마다 따로 판정, 약점 적중 시 절반, 빗나가면 "빗나감!" 표시, 장비별 증감 가능, 스킬로 빗나가도 기본 피해의 일부를 줄 수 있음), 드론 빗맞을 확률 15%(별도 스탯), 충격파(스킬로 개방: 치명타 시 확률 발동, 공격 반경 ×10 구 안의 현재 층 조각 전부에 기본 피해 5%), 공격 속도 1.2/s, 반경 1.5 → **0.4로 조정**(사용자 결정, 오함마로 벽이 한꺼번에 깨지지 않게), 사거리 5.0, 공격당 에너지 3.0
- 자원 가치(골재 환산): 철근 5, 목재 10, 구리 100, 유리 500, 고무 1000
- 일격(스킬 '특이점 일격'으로 개방): 플레이어 타격이 맞은 조각마다 확률로 피해량과 상관없이 즉시 파괴 (`Combat.roll_execute`).
- 행운(스킬 '쿼크의 행운'으로 개방): 조각이 자원을 떨어뜨리며 부서질 때 확률로 발동, 그 조각의 습득 자원량 × 배율(기본 ×2, 상위 스킬 ×3 → ×5, L12 확률 +0.25%p 두 개). 규칙은 `Combat.roll_luck`.
  - 골재·철근(일반): 아이템, 에너지 충전/확장, 무기 강화
  - 유리·목재·구리·고무(특수): 아이템, 무기 특수 강화, 무기 특수 조합
- 자동화 드론: 궤도 파쇄 드론(로봇 주위를 돌며 작업 반경 안 조각 자동 타격) + 커터 드론(같이 배치, 커터가 부순 조각은 철근 드랍 확률 가산). 둘 다 청구 탭 자동화 아이템이고 `DroneController` 하나가 돌린다.
- 무기: 오함마(기본, 피해 +1) → 모닝스타(+4) → 워해머(+8) → 해머드릴(+20, 철근 채취). 곁가지: 매시브 브레이커(티어 3, +12, 에너지 많이·공속 느림 대신 철근 드랍·자원 획득 증가). 상세 수치는 `scripts/data/weapon_db.gd`

### 2.5 기획 미정 → 임시 구현 (확정 시 교체)
`[TODO(기획)]` 주석으로 표시되어 있습니다. 목록은 [docs/DESIGN.md §9](docs/DESIGN.md)에 있습니다.
- 무기 요구자원, 장비별 빗맞을 확률 증감, 엔딩 2·4 내용, 세력 친밀도 시스템(지금은 기록물 열람 비율로 대체), 조준 대상이 없을 때의 원 표시, 특수 자원 획득 수단, 특수 강화/조합
- 약점(확정 치명타)은 '실력 요소' 요구에 대한 **임시 제안**이다.

---

## 3. 아키텍처

```
autoload/      EventBus(시그널 허브), GameState(영속 상태·규칙·저장)  ← 로드 순서: EventBus → GameState
scripts/core/  Balance(수치), StatBlock(스탯 계산), Combat(피해/드랍), Overclock(오버클럭 발동 규칙)  ← 순수 로직, 노드 비의존
scripts/data/  *DB — 정적 데이터 정의 (무기/스킬/카드/상점/기록물/대사/힌트/엔딩/동 평면 BuildingPlanDB/세대 평면 UnitPlanDB)
scripts/world/ Building, BuildingCore, Elevator, ClickPanel, StaticGeo, Destructible, Pickup, LoreItem, Fx, AdjutantNpc, Fabricator
scripts/player/Player, AttackController, DroneController, OverclockController
scripts/ui/    Hud, Crosshair, CampMenu, StatusPopup, ItemCard, SkillTreeView, SkillTreeGraph, SkillTooltip, WeaponCraftMenu, DayReportPopup, CardPicker, TextPopup, UiKit
scripts/main.gd 하루 사이클 상태 머신 + 씬 조립
tests/         GUT 테스트 — unit/(순수 로직), integration/(하루 사이클 흐름), hooks/(세이브·설정 경로 격리)
tools/balance_sim/  밸런스 시뮬레이터 (개발 도구, 게임 빌드에 포함하지 않음) — §8
```

데이터 흐름: **입력 → 컨트롤러 → GameState API(상태 변경) → EventBus 시그널 → 월드/UI 반영**

---

## 4. 코딩 지침 (객체지향 · 확장성 · 재사용성)

### 4.1 책임 분리 (단일 책임)
- 클래스 하나는 책임 하나만 진다. 예: `Player`는 이동/시점/상호작용, `AttackController`는 조준/타격, `DroneController`는 자동화. 기능을 추가할 때 기존 클래스를 키우지 말고 **컴포넌트(자식 노드)를 새로 만든다**.
- **규칙(로직)과 표현(노드/연출)을 분리한다.** 계산은 `StatBlock`, `Combat`, `EndingResolver`처럼 노드에 의존하지 않는 클래스(정적 함수 또는 RefCounted)에 둔다. 그래야 테스트할 수 있다.
- `main.gd`는 흐름 제어와 조립만 한다. 게임 규칙을 여기 넣지 않는다.

### 4.2 상태와 통신
- 영속 상태는 **`GameState`만 소유**한다. 다른 곳에서 `GameState`의 필드를 직접 바꾸지 말고 공개 메서드(`spend`, `buy_item`, `add_demolition` 등)를 쓴다. 새 상태를 추가할 때는 `reset_new_game` / `to_dict` / `from_dict`에도 함께 반영한다.
- 시스템 간 통신은 `EventBus` 시그널을 우선한다. 부모-자식처럼 소유 관계가 분명할 때만 직접 참조나 로컬 시그널(예: `Destructible.broken`)을 쓴다.
- **아래로는 호출, 위로는 시그널**: 부모는 자식 메서드를 호출하고, 자식은 부모에게 시그널로 알린다. 자식이 `get_parent()`에 의존하지 않게 한다.

### 4.3 데이터 주도 설계 (확장성)
- 기획 수치와 콘텐츠는 코드에 하드코딩하지 않는다. 수치는 `Balance`에, 콘텐츠는 `scripts/data/*_db.gd`에 둔다.
- 새 무기, 카드, 스킬, 아이템, 기록물은 **DB에 항목만 추가해서** 동작해야 한다. 코드 분기(`if id == "..."`)가 필요하다면 데이터 스키마를 확장한다 (예: `category`, `harvest`, `type` 필드).
- 스탯 효과는 공통 모디파이어 형식 `{"add": {...}, "mul": {...}}`으로 표현한다. 새 스탯은 `Balance.BASE_STATS`, `STAT_LABELS`(필요하면 `STAT_MIN`)에 등록한다. 데이터 무결성 테스트가 미등록 키를 잡아낸다.
- 콘텐츠가 많아져 디자이너 편집이 필요해지면 `Resource`(.tres) 기반으로 옮긴다. 이때 DB의 조회 API(`get_weapon`, `get_card` 등)는 유지해서 호출부가 바뀌지 않게 한다.

### 4.4 재사용성
- 공통 기능은 헬퍼로 뽑는다: UI 생성은 `UiKit`, 연출은 `Fx`, 파괴되지 않는 상자 지오메트리는 `StaticGeo`, 범위 조각 질의는 `AttackController.query_pieces`. 비슷한 코드를 세 번째로 쓰게 되면 추출한다.
- 메시, 셰이프, 머티리얼은 **공유 캐시**를 쓴다 (`Building._get_mesh`, `Pickup._meshes`). 조각마다 리소스를 새로 만들지 않는다.
- 범용 UI(`TextPopup` 등)는 특정 콘텐츠를 모르게 만든다. 내용은 호출부에서 넣는다.

### 4.5 GDScript 스타일
- `class_name`을 선언하고 **정적 타입을 명시**한다. Variant를 반환하는 식(`dict.get()`, `Dictionary[...]`, 동적 `get()`)에는 `:=`를 쓰지 말고 `var x: T =`처럼 타입을 직접 쓴다.
- 이름 규칙: 클래스는 PascalCase, 함수와 변수는 snake_case, 상수는 UPPER_SNAKE, 비공개 멤버는 `_` 접두사.
- 데이터 id는 문자열 상수로 쓴다 (저장 JSON과 호환). 표시용 문자열(한국어)은 DB나 라벨 테이블에 두고, 로직 비교에 쓰지 않는다.
- 공개 함수와 클래스에는 `##` 문서 주석으로 의도를 적는다. 기획 미정 사항은 `TODO(기획):`로 표시한다.
- 과설계하지 않는다. 지금 필요한 확장점만 만들고, 추측성 추상화는 하지 않는다.

---

## 5. Godot 표준 개발 지침

Godot 공식 문서의 *GDScript style guide*, *Best practices*, *Static typing*을 기준으로 합니다. 이 프로젝트 고유의 규칙(§4)과 충돌하면 §4를 따릅니다.

### 5.1 파일 / 이름 규칙
| 대상 | 규칙 | 예 |
|---|---|---|
| 파일, 폴더 | snake_case | `attack_controller.gd`, `main.tscn` |
| 클래스(`class_name`), 노드 이름 | PascalCase | `AttackController`, `Player` |
| 함수, 변수, 시그널 | snake_case | `take_hit()`, `aim_valid` |
| 상수, enum 값 | UPPER_SNAKE | `FLOOR_HEIGHT`, `State.WORKING` |
| enum 이름 | PascalCase | `enum State { ... }` |
| 비공개 멤버, 내부 함수 | `_` 접두사 | `_cooldown`, `_update_aim()` |
| 시그널 | **과거형 동사** | `broken`, `floor_cleared`, `energy_depleted` |
| 시그널 핸들러 | `_on_<발신자>_<시그널>` | `_on_piece_broken` |
| 불리언 | `is_`, `has_`, `can_` 접두사 | `is_broken()`, `can_afford()` |

- 들여쓰기는 **탭**이고, 문자열은 큰따옴표를 쓴다. 최상위 함수 사이는 빈 줄 2개로 띄운다.
- 한 줄은 100자 안팎으로 맞추고, 길어지면 괄호 안에서 줄을 바꾼다.

### 5.2 스크립트 내 선언 순서
```
@tool / @icon
class_name / extends
## 클래스 문서 주석
signal
enum
const
static var
@export var
var (public → _private)
@onready var
_static_init() / _init() / _enter_tree() / _ready()
_process() / _physics_process() / 기타 내장 가상 함수(_input, _unhandled_input ...)
public 메서드
_private 메서드
내부 클래스
```

### 5.3 정적 타입
- 변수, 매개변수, 반환형에 타입을 붙인다: `func take_hit(amount: int) -> void:`
- 우변 타입이 명확하면 `:=`로 추론한다 (`var v := Vector3.ZERO`). Variant를 돌려주는 식에는 타입을 명시한다.
- 타입 있는 컬렉션을 쓴다: `Array[String]`, `Array[Destructible]`. JSON에서 받은 값은 `.assign()`으로 넣는다.
- 형변환은 `as`를 쓴다. `as`는 실패하면 null을 돌려주므로 null 검사를 함께 한다.
- 프로젝트 설정 `debug/gdscript/warnings/untyped_declaration`을 경고로 켜는 것을 권장한다.

### 5.4 노드 / 씬 구성
- **상속보다 조합**을 우선한다. 기능은 자식 노드(컴포넌트)로 붙인다.
- 씬은 **자기 완결적**이어야 한다. 외부 의존은 `@export`, 시그널, 주입 메서드(`setup()`, `bind()`)로 받는다. 부모나 형제를 경로로 찾지 않는다.
- 노드 참조:
  - 같은 씬 내부는 `@onready var x: T = %UniqueName` (씬 고유 이름)으로 참조한다. 긴 `$A/B/C` 경로는 쓰지 않는다.
  - 씬 바깥 여러 대상에 접근할 때는 그룹(`add_to_group`, `get_nodes_in_group`)을 쓴다.
  - `get_parent()`, `get_node("../..")`, `get_tree().root.get_node(...)`는 쓰지 않는다.
- **오토로드는 최소한으로 둔다.** 진짜 전역인 상태와 서비스만 넣는다 (현재 EventBus, GameState). 편의 때문에 늘리지 않는다.
- 프로토타입 단계에서는 노드를 코드로 조립한다. 아트와 레벨 디자인이 들어가면 해당 부분을 `.tscn`으로 옮기고, 스크립트는 `@export`와 `%이름` 참조 방식으로 바꾼다.

### 5.5 시그널
- 연결은 Callable 문법을 쓴다: `sig.connect(_on_x)`, 인자 추가는 `.bind(...)`. 문자열 기반 `connect("sig", obj, "method")`는 쓰지 않는다.
- 시그널은 "일어난 일"을 알리는 용도다. 명령을 내리는 용도로 쓰지 않는다. 명령은 메서드 호출로 한다.
- 수명이 짧은 객체가 오토로드 시그널에 연결하면, 객체가 해제될 때 연결도 자동으로 끊긴다. 람다를 연결했다면 직접 끊거나, 캡처한 대상을 `is_instance_valid()`로 확인한다.

### 5.6 리소스
- `Resource`는 **기본적으로 공유**된다. 인스턴스마다 다른 값이 필요하면 `duplicate()`하거나 `resource_local_to_scene`을 쓴다. 공유 머티리얼을 직접 수정하면 모든 인스턴스가 바뀌므로, 인스턴스별 연출에는 `material_overlay`, `material_override` 교체, 인스턴스 셰이더 파라미터를 쓴다.
- 데이터 정의가 커지면 커스텀 `Resource`(`class_name WeaponData extends Resource` + `@export`)와 `.tres` 파일로 옮겨 에디터에서 편집할 수 있게 한다.
- 무거운 리소스는 `preload`(컴파일 시점, 상수 경로)로 불러온다. 동적 경로나 큰 에셋은 `load`나 `ResourceLoader.load_threaded_request`를 쓴다.

### 5.7 프레임 처리 / 입력
- 물리 질의, 이동, `move_and_slide`는 `_physics_process`에서 한다. 시각적 보간과 UI 갱신은 `_process`에서 한다.
- 매 프레임 할 일이 없는 노드는 `set_process(false)`로 꺼 둔다. 주기 작업은 `Timer`나 누적 타이머를 쓴다.
- 입력 처리:
  - 게임플레이 입력은 `_unhandled_input`에서 받는다. UI가 먼저 소비할 수 있도록 하기 위해서다.
  - UI 입력은 Control의 `_gui_input`이나 시그널로 받는다.
  - 키를 하드코딩하지 않는다. InputMap 액션 이름(`is_action_pressed("interact")`)을 쓴다.
- 일시정지 대응: 노드마다 `process_mode`를 명시적으로 정한다 (모달 UI는 ALWAYS).

### 5.8 메모리 / 수명
- 노드 삭제는 `queue_free()`로 한다. `free()`는 즉시 해제가 꼭 필요한 경우에만 쓴다.
- 해제됐을 수 있는 참조는 `is_instance_valid()`로 확인한다. `await` 뒤에도 마찬가지다.
- `RefCounted`는 자동으로 해제된다. `Object`를 직접 상속했다면 수동으로 해제해야 한다. 데이터와 로직 클래스는 `RefCounted`를 상속한다.
- 자주 생기고 사라지는 객체(피해 숫자, 파편, 자원 등)가 성능 병목이 되면 오브젝트 풀링을 적용한다.

### 5.9 성능 가이드
- 같은 메시를 대량으로 그리면 `MultiMeshInstance3D`를 검토한다. 머티리얼과 메시는 공유해서 드로우콜과 메모리를 줄인다.
- 물리 질의(`intersect_ray`, `intersect_shape`)를 쓸 때는 `collision_mask`로 범위를 좁힌다.
- 문자열로 노드를 찾거나 `get_nodes_in_group`을 매 프레임 많이 호출하는 것은 피하고, 결과를 캐시한다.
- 최적화는 프로파일러(디버거 > 프로파일러/모니터)로 측정한 다음에 한다.

### 5.10 프로젝트 / 버전 관리
- 버전 관리 대상:
  - **커밋한다:** `project.godot`, `.tscn`, `.tres`, `.gd`, **`*.uid`**(Godot 4.4+ 리소스 UID), `*.import`
  - **커밋하지 않는다:** `.godot/` 폴더
- 리소스 파일은 텍스트 포맷(`.tscn`, `.tres`)을 쓴다. 바이너리(`.scn`, `.res`)는 diff가 불가능하므로 쓰지 않는다.
- 파일 이동이나 이름 변경은 **Godot 에디터의 FileSystem 독에서** 한다. 탐색기에서 옮기면 참조가 깨질 수 있다. 부득이하게 바깥에서 옮겼다면 `.uid` 파일도 함께 옮긴다.
- `project.godot`은 가능하면 에디터에서 편집한다. 직접 편집할 때는 섹션 형식을 지킨다.
- 충돌 레이어에는 프로젝트 설정의 `layer_names/3d_physics`로 이름을 붙이고, 코드에서는 `Layers` 상수(`scripts/core/layers.gd`)로 참조한다.
- 표시 문자열은 이후 현지화를 고려해 `tr()` 키로 옮길 수 있게 DB나 테이블에 모아 둔다.

---

## 6. 구현 주의사항 (Godot 4.7 함정 — 실제로 겪은 것)

| 증상 | 원인 / 해결 |
|---|---|
| `Cannot infer the type of "x"` 파싱 에러 | Variant 반환값에 `:=`를 썼다. 타입을 명시한다. |
| `String formatting error: unsupported format character` | GDScript `%` 포맷은 `%g`를 지원하지 않는다. `UiKit.signed_num()` 등을 쓴다. |
| 코드로 만든 Control의 크기가 0이거나 위치가 이상함 | `set_anchors_preset()`는 오프셋을 다시 계산하지 않는다. **`add_child` 후에 `set_anchors_and_offsets_preset(preset, PRESET_MODE_MINSIZE, margin)`** 을 호출한다. 앵커를 쓰는 노드에 `position`을 직접 대입하지 않는다. |
| 한글이 깨질 수 있음 | `UiKit.theme()`(SystemFont: 맑은 고딕 등)을 `get_window().theme`에 적용한다. `Label3D`는 `font = UiKit.font()`를 직접 지정한다. |
| VSCode가 `GameState`/클래스명을 "not declared"로 표시 | LSP가 Godot 에디터와 연결되지 않아서 생기는 **오탐**이다. 판단은 Godot CLI 결과로 한다. |
| 새 `class_name`이 인식되지 않음 | `Godot --headless --path . --import`로 클래스 캐시를 갱신한다. |
| 화면 설정이 적용되지 않음 / `Embedded window can't be moved.` 로그 | 에디터 Game 탭에 **내장 실행**되면 OS 창을 이동, 리사이즈, 전체 화면으로 바꿀 수 없다. 창 조작 전에는 `GameSettings.can_change_window()`(`Engine.is_embedded_in_editor()` 확인)를 거친다. 창 동작은 단독 창 실행(`Godot --path .` 또는 에디터의 내장 실행 해제)으로 확인한다. |
| 화면 설정 | `GameSettings`(정적 클래스, `user://settings.cfg`)에서 관리한다. 헤드리스와 내장 실행에서는 `apply()`가 아무것도 하지 않으므로, 창 동작은 단독 GUI 실행으로 확인한다. 테스트에서는 `GameSettings.path`를 바꿔 사용자 설정을 덮어쓰지 않게 한다. |
| ESC 처리 순서 | 열린 UI(캠프 메뉴, 일시정지 메뉴)가 자식이므로 `_unhandled_input`을 먼저 받아 닫고 `set_input_as_handled()`한다. 자유 이동 중일 때만 `main`이 일시정지 메뉴를 연다. 게임 종료 시에는 저장 후 종료한다. |
| 일시정지 중 UI가 반응하지 않음 | 모달 UI는 `process_mode = PROCESS_MODE_ALWAYS`로 둔다. `main`은 PAUSABLE이어야 에너지가 멈춘다. |
| 파괴 처리 중 재귀/중복 | `Destructible.break_piece`는 `_is_broken` 가드가 있다. 층 붕괴 중에는 `Building._collapsing` 가드로 재진입을 막는다. |
| 시그널 콜스택 안에서 씬 전환이나 모달을 열 때 문제 | `call_deferred`로 미룬다 (`_show_ending`, `_try_show_cards`). |
| 테스트가 실제 세이브/설정을 덮어씀 | GUT pre-run 훅(`tests/hooks/pre_run.gd`)이 `GameState.save_path`와 `GameSettings.path`를 테스트 경로로 바꾸고, post-run 훅이 지운다. 훅을 거치지 않는 실행 경로를 만들지 않는다. |
| GUT 테스트가 일시정지 중 멈춤 | GUT의 `wait_seconds()`는 `_physics_process` 기반이라 `get_tree().paused` 동안 진행되지 않는다. 일시정지 구간에서는 `get_tree().create_timer(t).timeout`(process_always)으로 기다린다. `wait_process_frames`/`wait_physics_frames`는 트리 시그널 기반이라 괜찮다. |
| 통합 테스트 순서 | `tests/integration/test_gameplay_loop.gd`는 main 씬 하나를 공유하는 순서 의존 흐름이다 (GUT는 선언 순서대로 실행). 단계를 추가할 때 번호 순서를 지키고, `after_each`에서 일시정지를 해제한다. |

게임 규칙 관련 불변식:
- 공격과 드론은 **`GameState.current_floor`에 속한 조각만** 대상으로 한다. 발밑 슬래브는 아래층 천장이다.
- `destroyed_ids`에는 현재 층 것만 저장한다. 철거가 끝난 윗층은 아예 생성하지 않는다.
- 35층 전체를 조각으로 만들지 않는다. 조각은 현재 층과 아래층만 만들고(`Building.LIVE_FLOORS`), 그 아래는 외피(`_shell`)다. 층을 내려갈 때 `_stream_floors()`가 다음 층을 만든다. 모든 층의 조각이 있다고 가정하는 코드(`_alive[f]` 직접 접근 등)를 쓰지 않는다. `built_floors()`로 확인한다.
- 조각 id(`f{층}_{세대}_c_{사각형}_{x}_{z}`, `f{층}_{세대}_w_{벽}_{열}_{행}`)는 평면이 결정론적이라는 전제로 저장된다. **`BuildingPlanDB.UNITS`(순서·offset·mirror), `UnitPlanDB` 각 유형의 footprint/walls 순서나 개구부, `Building`의 분할 규칙(`CEILING_TILE_MAX`, `WALL_SEG_MAX`, 세로 구성)을 바꾸면 기존 세이브와 호환되지 않으므로** `SAVE_VERSION`을 올리고 `GameState.from_dict`에 마이그레이션을 넣는다 (v1→v2: 파괴 기록만 버리고 층 진행은 유지, v2→v3: 6층 → 35층으로 철거한 층 수를 유지한 채 층 번호와 조각 id를 옮김, v3→v4: 1세대 → 2세대, 파괴 기록만 버림).
- 세대 평면 유형(32평형, 판상형 `flat` / 타워형 ㄴ자 `tower_l`, 도면 천장고 2.3m)은 `UnitPlanDB.TYPES`에 데이터로 둔다. 평면 수치는 **도면 좌표(실제 치수)** 이고 월드 = 도면 × `Balance.PLAN_SCALE`(세로는 `HEIGHT_SCALE`)이다. 월드 좌표는 `BuildingPlanDB`의 배율 적용 함수(`to_world`, `hall()`, `shaft()`, `stair()`, `core_walls()`, `hall_spawn()` 등)로만 얻는다. 분할 기준(`CEILING_TILE_MAX`, `WALL_SEG_MAX`)도 같은 배율이라 배율 변경은 조각 id를 바꾸지 않지만, 1타당 조각 수가 바뀌므로 §8 절차(calibrate + summary)를 따른다. 벽은 세대 로컬 축 정렬 중심선 `a→b`(a<b)이고, 개구부는 `at`(축 좌표)·`w`·`type`(door/window/sliding)으로 적는다. 동 배치(세대 offset/mirror_x, 코어 홀·샤프트·계단실, 코어 벽)는 `BuildingPlanDB`에 둔다. 세대 좌표 → 건물 좌표 변환은 `BuildingPlanDB.to_world`/`unit_walls`만 쓴다. 실(rooms)과 기록물(`unit` + 세대 로컬 `pos`)은 평면 안이어야 하고, 두 현관문은 계단홀로 나야 하며, 세대·코어는 겹치지 않아야 한다 (`tests/unit/test_unit_plan.gd`가 검증).
- 코어(`BuildingCore`)는 파괴되지 않는 WORLD 구조이고 1층~작업층만 있다. 계단은 경사로 충돌(40° 미만) + 시각용 단이다. 엘리베이터 정지층은 1층과 작업층뿐이고, 승강장 문은 카가 서 있을 때만 열린다.
- **건물 밖으로 나가는 것은 원천 차단한다.** 작업층 외곽선(`BuildingPlanDB.outline()`, 세대+코어 직사각형 합집합의 경계) 바로 바깥에 보이지 않는 벽(`BuildingCore._boundary`, WORLD)을 둔다. 외벽 조각보다 바깥이라 조준 레이는 조각에 먼저 닿는다. 평면을 바꾸면 외곽선도 자동으로 따라간다.
- 조각 HP는 재질별이다(`Balance.piece_hp`, 문 5 / 나머지 10).
- 피해량은 정수다 (`Combat.roll_hit`). 기본 피해가 0보다 크면 최소 1이다.
- 충돌 레이어(`Layers`): 1 = `WORLD`, 2 = `DESTRUCTIBLE`, 3(값 4) = `PLAYER`, 4(값 8) = `CLICKABLE`. 좌클릭 대상의 규약은 `CLICKABLE` 레이어 + `click()` + `click_prompt()`이다 (예: `AdjutantNpc`, `Fabricator`).
- 좌클릭 입력은 `Player.try_click()`에서 처리한다. 헤드리스 환경에서는 마우스를 캡처할 수 없으므로, 테스트에서는 `try_click()`을 직접 호출한다.

---

## 7. 작업 절차

1. 변경 전에 이 문서와 관련 DB/클래스를 읽는다. 기획 미정 사항은 임의로 확정하지 말고 `TODO(기획)`로 남긴 뒤 사용자에게 보고한다.
2. 구현 후 반드시 검증한다:
   ```bash
   "C:/Program Files/Godot/Godot.exe" --headless --path . --import          # 클래스 캐시
   "C:/Program Files/Godot/Godot.exe" --headless --path . --quit-after 120  # 런타임 에러 확인
   "C:/Program Files/Godot/Godot.exe" --headless --path . -s addons/gut/gut_cmdln.gd   # GUT, 종료 코드 0 = 통과
   ```
3. 밸런스에 영향을 주는 변경은 §8 절차를 따른다.
4. 새 규칙이나 시스템에는 **GUT** 테스트를 추가한다 (`extends GutTest`, 파일·함수 모두 `test_` 접두사, `assert_*` 사용). 순수 로직은 `tests/unit/`, 흐름은 `tests/integration/`에 둔다. 설정은 `.gutconfig.json`이고, 에디터 하단 GUT 패널에서도 실행할 수 있다. 테스트 결과 확인에 `print()`를 쓰지 않는다.
5. 시각적인 변경은 `--write-movie <scratch>/shot.png --fixed-fps 30 --quit-after N`으로 프레임을 캡처해서 확인한다. 임시 스크립트는 작업 후 삭제한다.
6. 구조가 바뀌면 이 문서와 `docs/DESIGN.md`를 같이 갱신한다.
7. 커밋과 푸시는 사용자가 요청할 때만 한다.


---

## 8. 밸런스 작업 지침 (밸런스 시뮬레이터 필수)

밸런스 작업에는 임시 스크립트를 새로 만들지 않는다. **`tools/balance_sim/` 시뮬레이터를 쓰고, 필요한 기능은 시뮬레이터에 추가한다.**

### 8.1 대상
다음을 바꾸는 작업은 모두 밸런스 작업이다.
- `Balance`의 수치: 스탯 기본값·하한, 층수, 조각 HP, 철거량, 드랍 표, 카드 임계치, 드론 수치
- 수치 DB(`WeaponDB`, `SkillTreeDB`, `CardDB`, `ShopDB`)의 비용·모디파이어
- 평면(`BuildingPlanDB`, `UnitPlanDB`)이나 조각 분할 규칙, 공격 판정(`AttackController.query_pieces`)
- 진행 속도에 영향을 주는 새 시스템

### 8.2 절차
1. **변경 전 기준선**: `--mode=summary`를 돌려 결과를 기록한다.
2. 수치를 바꾼다.
3. **변경 후 비교**: `--mode=summary`를 다시 돌린다. 사용자에게 보고할 때는 유형별 완료 일수, 카드 등장일·간격, 무기 획득일, 엔딩의 전/후를 표로 보여 준다.
4. 목표(`SimSuite.TARGETS`)를 어기면 해당 수치를 다시 맞춘다. 카드 주기라면 `--mode=sweep`으로 후보를 찾는다. 시드 1개만 보고 정하지 않는다. 기본 12개 시드를 쓰고, 운(카드 선택)에 따른 편차까지 확인한다.
5. 평면, 조각 분할, 공격 판정을 바꿨다면 `--mode=calibrate`로 1타당 조각 수를 다시 재서 `ProgressionSim.PIECES_PER_HIT`를 갱신한다. `test_hit_calibration.gd`가 표와 실측이 ±20%를 넘게 어긋나면 실패한다.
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
| 파일 | 역할 |
|---|---|
| `progression_sim.gd` (`ProgressionSim`) | 한 판 진행 모델. 실제 규칙(StatBlock, DB, Balance, EndingResolver)을 그대로 쓰고 플레이만 평균으로 근사한다. 조각 수·재질 구성·기대 드랍은 실제 평면에서 계산한다 |
| `sim_profiles.gd` (`SimProfiles`) | 플레이어 유형 데이터(성실형=기준, 캐주얼, 최적화형, 자동화, 무기 위주, 청구 안 함). 새 유형은 항목만 추가한다 |
| `sim_suite.gd` (`SimSuite`) | 여러 시드 실행·요약, **밸런스 목표 `TARGETS`**, 카드 임계치 탐색, 출력 |
| `hit_calibrator.gd` (`HitCalibrator`) | 실제 건물에서 1타당 조각 수 실측 |
| `run_sim.gd` → `sim_cli.gd` | CLI. `run_sim.gd`는 오토로드보다 먼저 컴파일되므로 프로젝트 클래스를 참조하지 않는 진입점으로만 쓴다 |

- **시뮬레이터와 게임의 규칙을 이중으로 구현하지 않는다.** 공식이 필요하면 게임 쪽 정적 함수(`Balance.card_threshold_with`, `EndingResolver.automation_ratio` 등)로 빼서 둘이 함께 쓴다.
- 진행 속도에 영향을 주는 시스템(새 스탯, 자원 소비처, 자동화 등)을 추가하면 **같은 작업에서 `ProgressionSim`에도 반영한다.** 반영하지 않으면 시뮬레이션 결과가 틀린다. 지금 모델에 없는 것은 `progression_sim.gd` 상단 주석에 적어 둔다 (약점 치명타·약점 적중 시 빗맞음 절반·약점 계열 스킬, 드론 작업 반경, 이동 속도, 공격 사거리, 아이패드 에너지, 리롤, 자원 줍기 실패).
- **밸런스 목표(`TARGETS`)는 사용자와 합의한 값이다.** 임의로 바꾸지 않는다. 바꾸면 `docs/DESIGN.md` §9도 같이 고친다.
- 시뮬레이터는 경향을 보는 도구다. 결론을 보고할 때 "모델 기준"임을 밝히고, 체감 확인이 필요한 부분은 사용자에게 실제 플레이 확인을 요청한다.
- `tools/`는 개발 도구다. 내보내기 프리셋을 만들 때 내보내기 대상에서 제외한다.

조작: WASD 또는 화살표 키, 마우스, Space, 좌클릭(AI 부관, 엘리베이터 버튼 등), E(기록물), Tab(캠프에서 상태 팝업), Esc(일시정지 메뉴: 이어하기 / 설정 / 게임 종료, 열린 메뉴나 설정은 닫기, 일시정지 중 팝업 바깥 좌/우클릭도 이어하기). 디버그 키: F1 자원, F2 철거량, F3 하루 종료.
