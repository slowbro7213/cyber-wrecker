extends SceneTree
## 자원 픽업 렌더링 벤치마크 CLI. 렌더러가 필요하므로 --headless 없이 창 모드로 실행한다.
##   "C:/Program Files/Godot/Godot.exe" --path . -s res://tools/perf/run_pickup_bench.gd -- [옵션]
##
## 옵션
##   --counts=100,300,1000   동시에 놓인 픽업 수 (쉼표 목록)
##   --variants=nodes,nodes_shadow,multimesh
##       nodes        현재 방식 (PickupField, 픽업마다 MeshInstance3D, 그림자 끔)
##       nodes_shadow 위 + 그림자 켬 (비교용)
##       multimesh    같은 배치를 돌 메쉬별 MultiMeshInstance3D 로 그린 비교 기준 (움직임 없음)
##   --frames=180            측정 프레임 수 (앞에 워밍업 60프레임)
##   --player=1              습득 반경 밖에 가짜 플레이어를 둔다 (실제 게임 조건, 기본 없음)
## 결과: 변형·개수별 평균/최대 프레임 시간(ms), 드로우 콜, 그린 오브젝트 수, 프리미티브 수.
## 프리미티브 모니터는 MultiMesh 인스턴스를 세지 않으므로 multimesh 행의 프리미티브는 비교하지 않는다.
## 수직 동기화를 끄고 재므로 절대값보다 변형 간 비교로 본다.

## 이 파일은 실행 진입점일 뿐이다. -s 스크립트는 오토로드보다 먼저 컴파일되므로
## 프로젝트 클래스(PickupField → GameState)를 직접 참조하지 않고, 실행 시점에 pickup_bench.gd 를 불러온다.


func _initialize() -> void:
	_launch.call_deferred()


func _launch() -> void:
	var bench: Node = load("res://tools/perf/pickup_bench.gd").new()
	root.add_child(bench)
