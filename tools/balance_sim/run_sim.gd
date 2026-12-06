extends SceneTree
## 밸런스 시뮬레이터 CLI.
##   "C:/Program Files/Godot/Godot.exe" --headless --path . -s res://tools/balance_sim/run_sim.gd -- [옵션]
##
## 모드 (--mode=)
##   summary   (기본) 유형별 요약 + 목표 위반 표시. 밸런스 수정 전/후 비교의 기본 도구.
##   days      한 유형·한 시드의 일자별 기록 (--profile=standard --seed=1)
##   sweep     카드 임계치 후보 탐색. 축: --card_base= --card_growth= --card_decay= --card_min= (쉼표 목록)
##   calibrate 1타당 조각 수 실측 → ProgressionSim.PIECES_PER_HIT 갱신값 출력 (평면/분할/공격 질의 변경 시)
##
## 공통 옵션
##   --profiles=standard,casual | all   (summary)   --seeds=12   --days=200
##   --card_base=25 등 단일 값          → 카드 임계치를 그 값으로 가정해 실행 (summary/days)
##   --set=work_efficiency=0.6         → 유형 필드 덮어쓰기 (여러 번 가능)
##   --top=10                          (sweep 결과 개수)
## 종료 코드: summary 에서 목표 위반이 있으면 1.

## 이 파일은 실행 진입점일 뿐이다. -s 스크립트는 오토로드보다 먼저 컴파일되므로
## 프로젝트 클래스(GameState 를 참조하는 Building 등)를 직접 참조하지 않고, 실행 시점에 sim_cli.gd 를 불러온다.


func _initialize() -> void:
	_launch.call_deferred()


func _launch() -> void:
	var cli: Node = load("res://tools/balance_sim/sim_cli.gd").new()
	root.add_child(cli)
