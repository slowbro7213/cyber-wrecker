# tools/blender — Blender 에셋 빌드

파이프라인 규칙(격자, 내보내기, `.import` 보정, LFS)은 [AGENTS.md](../../AGENTS.md) §9. 이 문서는 도구 설치와 세트별 내용 목록이다.

## 1. 도구 설치 (PC마다 한 번)
- 3D 모델링 작업(메쉬, 텍스처, 재질, 에셋 내보내기)은 **blender-skills**로 검토하고 계획한다.
  - 출처: https://github.com/arjun988/blender-skills (MIT). 저장소에는 넣지 않는다. 각자 받아서 PC의 사용자 skill 폴더에 둔다: Claude Code는 `~/.claude/skills/`, Codex는 `~/.agents/skills/`. 두 도구를 다 쓰면 양쪽에 같은 내용을 복사하고, 갱신할 때도 둘 다 바꾼다. 공용 참조 문서는 같은 폴더의 `references/`에 있어야 skill 안의 `../references/...` 링크가 맞는다.
  - 진입점은 `blender-director`다. 작업을 분석하고, Production Brief(유형·예산·내보내기·기준점)를 먼저 쓰고, 필요한 전문 skill의 순서를 정한다.
  - 참조 사진이 있으면 `references/reference-image-match.md` 절차를 따른다 (분석 → 카메라 맞춤 → 실루엣 → 재질 → 조명 → 스크린샷 비교 반복).
  - 자주 쓰는 skill: 모듈 키트 `environment-artist`, 텍스처 `texture-workflow`·`uv-workflow`, 출고 전 점검 `asset-optimization`·`qa-review`, Godot 납품 `godot-export`.
- Blender 5.1+(현재 5.2)와 **공식 Blender Lab MCP**를 쓴다.
  - Blender 쪽: 애드온 `mcp`. 자동 시작이고 `localhost:9876`에서 대기한다.
  - 에이전트 쪽: 공식 git에서 설치한다. `pip install "git+https://projects.blender.org/lab/blender_mcp.git#subdirectory=mcp"` (전용 venv 권장). **PyPI의 `blender-mcp`는 이름만 같은 서드파티 패키지다.**
  - 등록은 PC마다 경로가 달라서 각자 한다: `claude mcp add --scope project blender -- <venv>/Scripts/blender-mcp.exe`. 결과 파일 `.mcp.json`은 gitignore 대상이다. Codex는 `.codex/config.toml`의 `[mcp_servers.blender]`(`command = "<venv>/Scripts/blender-mcp.exe"`)로 등록하고, 이 파일도 gitignore 대상이다.
  - skill 문서에 나오는 도구 이름은 다른 MCP 기준이다. 공식 서버의 대응: `get_viewport_screenshot` → `get_screenshot_of_window_as_image` / `get_screenshot_of_area_as_image`, `get_scene_info` → `get_objects_summary`.

## 2. 공용 코드 (`common/`)
세트 스크립트가 `sys.path`에 추가해서 가져온다.
- `texlib.py`: 주기 노이즈·줄눈·노멀 변환·맵 묶기 (numpy, Blender 없이도 돈다)
- `bl_image.py`: numpy 배열 → PNG 저장 (`T_<이름>_<종류>.png`, 색공간 지정)
- `meshkit.py`: `MeshBuilder`(사각형·상자·원기둥·개구부 있는 판), 월드 크기 기준 UV, 오브젝트 생성
- `godot_import.py`: Godot 헤드리스 가져오기 뒤에 돌려서 `.import`를 고친다 (AGENTS.md §9.3)

## 3. apartment 키트 (`apartment_kit/`)
- 참조: 2020년대 국내 고층 아파트 외관. 수직 색 띠 패널 + 가로 줄눈과 띠 사이 어두운 줄눈, 짙은 알루미늄 창, 창 열을 감싼 밝은 프레임, 세로로 쌓인 실외기실 루버, 2개 층(로비 + 그 위층) 라임스톤 석재 포디움과 상가, 짙은 금속 포털의 공동현관, 옥상 크라운.
- 층 구성: 로비(1층) → 포디움(2층, 석재) → 코니스(포디움 위, 3층 바닥) → 일반층 패널 → 옥상. 로비 위층은 패널이 아니라 석재이고 개구부가 깊다.
- 모듈 31개 (`apartment_kit.glb`, 합계 약 1.9k 삼각형):
  - 일반층 `SM_Apt_Facade_*`: `Wall_2p8m`, `Wall_1p4m`, `WindowLarge`, `WindowDouble`, `WindowSmall`, `WindowSmallVent`, `Vent`, `WindowBay`(흰 프레임 날개벽 + 창대 띠, 층마다 쌓으면 세로 줄이 이어진다), `ACLouver`(실외기실 루버, 층마다 쌓으면 어두운 세로 띠), `Corner`, `Pilaster`(색 띠 경계의 수직 리브), `BandJoint`(색 띠 경계의 어두운 줄눈, 모듈 경계선에 놓는다)
  - 포디움(로비 위층) `SM_Apt_Podium_*`: `Wall`(석재 + 아래 그림자 줄눈), `Window`(깊은 창 + 석재 창대), `Terrace`(1.2m 돌출 석재 틀 + 유리 난간 + 전면 유리, 소핏 조명), `Overhang`(1.4m 캔틸레버 석재 박스, 어두운 하부 소핏 + 조명)
  - 로비(1층) `SM_Apt_Lobby_*`: `Wall`(석재 + 화강석 걸레받이), `Storefront`(상가 유리 + 간판 띠), `Entrance`(유리문 + 캐노피), `EntrancePortal`(공동현관: 1.2m 돌출 짙은 금속 포털, 슬랫 띠 + 빈 간판 판, 소핏 조명, 인터폰. 문 없음, 안쪽 폭 2.54m·높이 2.7m로 코어 로비문(2.52m × `DOOR_HEIGHT`)보다 크다), `PortalDoors_2p54m`(포털 안 미닫이 유리문 + 옆창, 미리보기용), `Louver`(석재 벽의 주차장·기계실 급기 루버), `Column`(필로티), `Corner`(포디움 모서리에도 쓴다), `Cornice`·`Cornice_Corner`(석재 띠, 포디움 위에 놓는다)
  - 옥상 `SM_Apt_Roof_*`: `Parapet`·`Parapet_Corner`, `Crown`·`Crown_Corner`(옥상 크라운 프레임), `MachineRoom`(승강기 기계실)
- 재질 15종: 띠 색 `MAT_Panel_{Cream,LightGray,Gray,Brown,DarkBrown}`(배치마다 바꾸는 색), 고정 색 `MAT_Trim_White`(창 프레임), `MAT_Stone_{Limestone,Granite}`, `MAT_Concrete_Raw`, `MAT_Metal_Frame`, `MAT_Metal_Dark`(포털·루버·소핏·줄눈), `MAT_Glass_Window`, `MAT_Glass_Rail`(반투명), `MAT_Sign_Blank`(글자 없는 간판 판), `MAT_Light_Downlight`(발광)
  - 간판 판에는 글자가 없다. 동 번호·단지명 표기는 정해지지 않았다 (실존 단지명·브랜드는 쓰지 않는다).
- 텍스처 3세트: `PanelSiding`(2.8 × 3.075m, 줄눈이 모듈 경계·층 경계와 맞는다), `Limestone`(같은 크기, 6단 반장 엇쌓기), `Concrete`(3 × 3m, 거푸집 줄눈과 폼타이 구멍). `texgen.py`가 numpy로 만들며 주기 노이즈라 이음매가 없다.
- 다시 빌드: `blender --background --factory-startup --python tools/blender/apartment_kit/build_kit.py -- [--preview <png>] [--skip-textures] [--size 2048]`. `--preview`는 거리 전경(`<png>`)과 로비·포디움 근경(`<png 이름>_podium.png`) 두 장을 렌더한다.
- 게임 연동: 외피 층(작업층 아래)만 ([DESIGN.md](../../docs/DESIGN.md) §5 "외관"). 평면 외벽 길이가 모듈 폭(2.8m)의 배수가 아니라서 외벽 면은 `FacadeShell`이 조각 자리마다 그리고 키트의 띠 색 재질·석재 재질·텍스처를 쓴다. 메쉬로 쓰는 모듈은 `Lobby_Cornice`·`Cornice_Corner`(길이에 맞춰 늘임), `Facade_BandJoint`, `Lobby_EntrancePortal`뿐이다. 창은 평면 개구부에 맞춰 interior 키트 창을 쓴다. 나머지 모듈(창 모듈, 테라스, 캔틸레버, 루버, 옥상 등)은 미리보기·이후 작업용이다.

## 4. interior 키트 (`interior_kit/`)
- 참조: 낡은 국내 복도식·계단식 아파트의 공용부와 세대 내부. 위는 흰색·연한 청색, 아래는 회색으로 칠한 2단 벽(징두리 띠 + 걸레받이), 벗겨진 페인트, 텍스(흡음) 천장판, 테라조 계단참, 철문, 노출 배관·전선관, 방범 창살.
- 조각 표면은 UV가 없는 코드 상자(`Building`, `BuildingCore`)라서 **월드 좌표 투영 셰이더** `assets/shader/interior_surface.gdshader`를 쓴다.
  - 면 방향(법선의 가장 큰 축)으로 옆면 / 윗면 / 아랫면 텍스처를 고른다. 슬래브 하나가 위층 바닥(윗면)과 이 층 천장(아랫면)을 같이 그린다.
  - 징두리·걸레받이는 월드 높이(`floor_height` 주기)로 그린다. 그래서 벽 조각을 어떻게 나눠도 띠가 이어진다. 바닥면이 y = 층 × `FLOOR_HEIGHT`라는 전제다 (`floor_offset`으로 조정).
  - 벽 BC의 알파는 페인트 마스크다. 틴트(`side_tint`, `dado_tint`)는 칠한 부분에만 먹는다. 벗겨진 자리는 바탕(미장면)색이 남는다.
  - 파손 표시는 `damage`(0~1)다. 균열 마스크(`T_Cracks_Mask`)에서 `1 − damage`보다 큰 곳을 균열로 그린다. `_Damaged` 재질은 `damage = 0.65`이고, `Destructible`의 손상 재질 교체에 그대로 쓸 수 있다. 인스턴스마다 값을 바꾸려면 셰이더 파라미터를 인스턴스 uniform으로 옮긴다.
  - 큰 얼룩 텍스처(`T_GrimeMacro_Mask`, 8m 주기)를 곱해서 타일 반복을 가린다.
- 표면 재질(각각 `_Damaged` 변형 있음): `MAT_Int_Wall_{Plaster,PlasterMint,Wallpaper,Concrete}`, `MAT_Int_Slab_{Unit,Corridor}`(세대: 장판 바닥 + 텍스 천장 / 복도: 콘크리트 바닥 + 텍스 천장), `MAT_Int_Floor_Terrazzo`(계단참), `MAT_Int_Door_Steel`, `MAT_Int_Door_Wood`(체리 필름 목문, 알파 = 필름, 벗겨진 곳은 MDF)
- 골조(내장 철거 후, 또는 마감 없이 시간이 지난 노출 콘크리트) 표면 재질(각각 `_Damaged` 변형 있음):
  - `MAT_Int_Bare_Wall`: 마감을 뜯어낸 벽. 알파 = 남은 석고·퍼티(틴트 대상), 0.47m 간격 스터드 자국(접착제·나사 구멍), 거푸집 줄눈·폼타이, 전선관 홈(모르타르 메움), 누수 줄
  - `MAT_Int_Bare_Concrete`: 노출 콘크리트(기둥·코어 벽·슬래브 단면). 0.6 × 1.2m 거푸집 판, 콘 폼타이 구멍, 기포, 백화·흘러내린 얼룩
  - `MAT_Int_Bare_Slab`: 윗면 = 장판을 걷어낸 모르타르 바닥(빗살 접착제 잔재, 긁힌 자국, 보수 자국, 수축 균열), 아랫면 = 천장재를 걷어낸 슬래브 하부(거푸집 줄눈, 행거 앵커와 녹, 옛 천장틀 자국, 누수 얼룩)
- 소품 28개 (`interior_props.glb`, 약 4.3k 삼각형, 소품 재질은 `StandardMaterial3D`/`ORMMaterial3D`):
  - 공용부: `SM_Int_Conduit_2p8m`(천장 밑 배관 + 전선관 + 케이블), `SM_Int_PipeRiser`(입상관), `SM_Int_Light_Fluorescent`(형광등, 발광 재질), `SM_Int_MeterBox`, `SM_Int_FireExtinguisher`, `SM_Int_Handrail_2p8m`, `SM_Int_WindowGrille_1p4m`
  - 골조 설비: `SM_Int_CableTray_2p8m`(사다리형 트레이 + 케이블), `SM_Int_Sprinkler_2p8m`(적색 배관 + 헤드 2개), `SM_Int_Duct_2p8m`(원형 스파이럴 덕트), `SM_Int_StudTrack`(철거하고 남은 경량 스터드, 바닥 → 천장), `SM_Int_OutletBox`(덮개 없는 콘센트 박스 + 잘린 전선)
  - 몰딩: `SM_Int_Molding_Crown_2p8m`(천장 코너 오목 몰딩, 원점 = 벽면·천장면 모서리), `SM_Int_Molding_Base_2p8m`(85mm 걸레받이, 원점 = 바닥·벽면)
  - 문(문짝만, 원점 = 바닥 + 벽 두께 중심면 + 개구부 중앙, 닫힌 상태, 경첩은 −x 쪽): `SM_Int_Door_Bath_1p12m`(욕실, 무늬유리 채광창), `SM_Int_Door_Wood_1p26m`(방문, 2단 판넬), `SM_Int_Door_Fire_1p26m`(방화문, 도어클로저), `SM_Int_Door_Entrance_1p4m`(현관 철문, 보조키·도어스코프·신문 투입구)
  - 문틀(원점은 문과 같다, 개구부 + 양쪽 문선): `SM_Int_DoorFrame_Wood_{1p12m,1p26m}`, `SM_Int_DoorFrame_Steel_{1p26m,1p4m}`(문턱 포함)
  - 창(창틀 + 2줄 레일 미서기 창짝 + 유리 + 크레센트 + 실내 쪽 문선 + 석재 창대): 허리창 `SM_Int_Window_{1p4m,1p68m,2p1m,2p52m}`(원점 = 창대 높이 `SILL_HEIGHT`), 전창 `SM_Int_SlidingDoor_{1p68m,2p52m}`(원점 = 바닥, 알루미늄)
  - 천장에 다는 소품은 원점이 천장면이고 아래로 늘어진다. 벽 소품은 원점이 벽면 하단 중앙이다.
  - 문·창·몰딩 재질: `MAT_Int_Wood_Film`·`MAT_Int_Wood_Film_Dark`(문틀·문선·판넬 테), `MAT_Int_Trim_White`, `MAT_Int_Sash_{PVC,Alu}`, `MAT_Int_Door_Steel_{Leaf,Frame}`, `MAT_Int_Door_Fire`, `MAT_Int_Hardware`, `MAT_Int_Rubber`, `MAT_Int_Sill_Stone`, `MAT_Int_Glass_{Clear,Pattern}`
  - 조각용 유리: `MAT_Int_Window_Glass`(먼지·빗물 자국), `MAT_Int_Window_Glass_Damaged`(충격점 방사 균열). UV 없는 창 조각에 바로 쓰도록 월드 트라이플래너 + 알파 투명이다. `build_kit.py`의 `FLAT` 항목 6번째 `extra`(`transparent`, `triplanar`)가 이 설정을 쓴다.
- 텍스처 18세트 (`interior_tex.py`): `PlasterPaint`·`Wallpaper`·`BareWall`(2.8 × 3.075m, 세로가 바닥 → 천장이라 층고와 맞는다), `CeilingTile`(600mm 판 + T바), `Terrazzo`(1.2m 황동 줄눈), `VinylJangpan`(노란 장판), `ConcreteFloor`, `SteelPaint`(알파 = 페인트, ORM B = 금속성), `BareSoffit`·`ExposedConcrete`(2.4m, 거푸집 0.6 × 1.2m 판), `BareScreed`(3m), `Cracks`·`GrimeMacro`(단일 채널 마스크), `WoodGrainFilm`(1.2 × 2.4m 체리 필름), `SashFinish`(창틀 오염), `GlassGrime`·`GlassCracked`(1.5m, 알파 = 불투명도), `PatternGlass`(0.6m 무늬유리).
- 다시 빌드: `blender --background --factory-startup --python tools/blender/interior_kit/build_kit.py -- [--preview <png>] [--skip-textures] [--scale <배율>]`, 이어서 AGENTS.md §9.3의 가져오기 절차.
- 게임 연동(문·창·천장 몰딩, `InteriorDressing`)은 [DESIGN.md](../../docs/DESIGN.md) §5 "조각 꾸미기". **나머지 연동은 아직 없다.** `Building.MAT_COLORS`(천장/벽 단색)와 `BuildingCore` 재질을 이 `.tres`로 바꾸는 것은 따로 정한다:
  - 세대 내부(벽지·장판)와 공용부(2단 페인트·콘크리트)를 어느 조각에 어떤 재질로 줄지 (평면 데이터에 재질 필드를 둘지)
  - 골조 재질(`MAT_Int_Bare_*`)을 언제 쓸지 (처음부터 내장이 철거된 동으로 볼지, 층·세대마다 섞을지, 천장 조각을 부수면 그 위 슬래브 하부가 골조로 드러나게 할지)
  - 손상 단계를 지금처럼 재질 교체 2단계로 둘지, `damage`를 HP 비율에 맞춰 연속으로 바꿀지
  - 소품을 어디에 둘지 (코어 복도·계단실 고정 배치 또는 세대 안 무작위 배치), 파괴 대상인지
  - 걸레받이(`SM_Int_Molding_Base_2p8m`)를 붙일지, 코어(`BuildingCore`)의 현관 쪽 문틀·방화문을 쓸지
