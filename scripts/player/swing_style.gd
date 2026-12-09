class_name SwingStyle
extends Resource
## 1인칭 공격 동작 하나(세로 내려치기, 가로 휘두르기 …)의 자세 데이터. WeaponView 가 재생한다.
## 인스턴스는 resources/swing/*.tres, 무기별 선택은 WeaponDB 의 "swing_style"(없으면 WeaponView.DEFAULT_SWING_STYLE).
## 공격 1회 = 쉬는 자세 → raise(들기, SWING_WINDUP_RATIO) → strike(치기, 끝 = 피해 시점, SWING_STRIKE_RATIO)
## → [follow(밀어 치기, 되돌리기 시간 × follow_ratio)] → 쉬는 자세.
## 자세 = rotation(손(그립) 기준 오일러 각, 도, Godot YXZ 순서: z 화면 앞 축 기울기 → x 들기 → y 세로 축 돌기)
## + offset(손이 쉬는 자리에서 움직이는 양, 카메라 기준 m, +x 오른쪽, +y 위, +z 뒤).
## 무기는 휘두르는 동안 손잡이 축으로 돌지 않는다 (치는 면이 바뀌지 않게).

## 쉬는 자세의 무기 기울기 (도, x + 손잡이 앞이 들림 / y + 화면 중앙 쪽). 휘두르는 동안에도 그대로 (그 위에 자세를 더한다).
@export var hold_rotation := Vector3(34.95, 5.73, 0.0)
## 손잡이 축 굴림 (도, 쉴 때 포함 항상). 0이면 머리 아래쪽 끝(-X)이 앞면.
@export var hold_roll := 0.0
@export var raise_rotation := Vector3.ZERO
@export var raise_offset := Vector3.ZERO
## 치는 자세 (끝 = 피해 시점). 가로 휘두르기는 머리가 화면 중앙(조준점)에 오도록 맞춘다.
@export var strike_rotation := Vector3.ZERO
@export var strike_offset := Vector3.ZERO
## 치고 나서 조금 더 밀어 치는 자세. follow_ratio = 0 이면 쓰지 않고 바로 되돌린다.
@export var follow_rotation := Vector3.ZERO
@export var follow_offset := Vector3.ZERO
@export_range(0.0, 0.9, 0.01) var follow_ratio := 0.0
