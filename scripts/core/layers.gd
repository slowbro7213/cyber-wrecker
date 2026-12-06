class_name Layers
extends RefCounted
## 물리 충돌 레이어 비트값. project.godot 의 layer_names/3d_physics 와 일치시킬 것.

const WORLD := 1          # 레이어 1: 지면/울타리/캠프 등 정적 월드
const DESTRUCTIBLE := 2   # 레이어 2: 파괴 가능 조각
const PLAYER := 4         # 레이어 3: 플레이어
const CLICKABLE := 8      # 레이어 4: 좌클릭 상호작용 대상 (AI 부관 등)
