class_name InteriorModelDB
extends RefCounted
## 벽 조각에 입히는 내피 키트 메쉬 정의 (assets/models/interior, tools/blender/interior_kit/build_kit.py).
## 메쉬는 조각 하나에 하나씩 붙고 조각이 부서지면 같이 사라진다. 그래서 문·창 메쉬 폭은 개구부 폭이 아니라
## 조각 폭(Building.wall_layout 의 "len")이다. 이름의 폭 태그 규칙은 width_tag().

const KIT_PATH := "res://assets/models/interior/interior_kit.glb"
const MATERIAL_DIR := "res://assets/materials/interior/"

## 문 조각: 폭 태그 → [문짝(조각 본체), 문틀]
const DOORS := {
	"1p12m": ["SM_Int_Door_Bath_1p12m", "SM_Int_DoorFrame_Wood_1p12m"],    # 욕실 (평면 0.8)
	"1p26m": ["SM_Int_Door_Wood_1p26m", "SM_Int_DoorFrame_Wood_1p26m"],    # 방 (평면 0.9)
	"1p4m": ["SM_Int_Door_Entrance_1p4m", "SM_Int_DoorFrame_Steel_1p4m"],  # 현관 (평면 1.0)
}
## 창 조각: 개구부 type → 메쉬 이름 접두사 (+ 폭 태그)
const WINDOW_PREFIX := {"window": "SM_Int_Window_", "sliding": "SM_Int_SlidingDoor_"}
## 천장과 벽이 만나는 곳의 몰딩. 맨 윗줄 벽 조각의 실내 쪽 면마다 조각 폭에 맞춰 늘여 붙인다.
const CROWN_MOLDING := "SM_Int_Molding_Crown_2p8m"
const MOLDING_LENGTH := 2.8
## 단계 조각(Balance.PIECE_STAGES)의 단계 이름 → 그 단계가 깨지면 키트 메쉬에서 숨길 표면 재질 (MAT_ 이름)
const STAGE_MATERIALS := {"glass": ["MAT_Int_Glass_Clear", "MAT_Int_Glass_Pattern"]}
## 손상(HP 절반 이하) 때 바꾸는 표면 재질: 원래 재질 → 손상 재질 (MAT_ 이름, MATERIAL_DIR 의 .tres)
const DAMAGED_SWAPS := {
	"MAT_Int_Wood_Film": "MAT_Int_Door_Wood_Damaged",
	"MAT_Int_Door_Steel_Leaf": "MAT_Int_Door_Steel_Damaged",
	"MAT_Int_Glass_Clear": "MAT_Int_Window_Glass_Damaged",
	"MAT_Int_Glass_Pattern": "MAT_Int_Window_Glass_Damaged",
}


## 폭(m) → 메쉬 이름 태그. build_kit.py 의 wtag() 와 같다: 1.26 → "1p26m", 1.4 → "1p4m".
static func width_tag(w: float) -> String:
	var s := "%.2f" % w
	s = s.rstrip("0").rstrip(".")
	return s.replace(".", "p") + "m"


## 개구부 조각에 쓸 메쉬 이름 [본체, 부속...]. span_type = 개구부 type(door/window/sliding),
## width = 조각 폭. 맞는 메쉬가 없으면 빈 배열 (상자로 그린다).
static func opening_models(span_type: String, width: float) -> Array[String]:
	var tag := width_tag(width)
	var out: Array[String] = []
	if span_type == "door":
		if DOORS.has(tag):
			out.assign(DOORS[tag])
	elif WINDOW_PREFIX.has(span_type):
		out.append(String(WINDOW_PREFIX[span_type]) + tag)
	return out
