class_name ClickPanel
extends StaticBody3D
## 범용 좌클릭 패널 (엘리베이터 버튼 등). 좌클릭 대상 규약: Layers.CLICKABLE + click() + click_prompt().
## 무엇을 할지는 모른다 — clicked 를 받은 쪽이 결정하고, 안내 문구(prompt)도 호출부가 넣는다.

signal clicked

var prompt := ""


func _init() -> void:
	collision_layer = Layers.CLICKABLE   # 플레이어와 충돌하지 않는다
	collision_mask = 0


func setup(box_size: Vector3, color: Color, prompt_text: String) -> void:
	prompt = prompt_text
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 0.6
	StaticGeo.add_box(self, Transform3D.IDENTITY, box_size, mat)


func click() -> void:
	clicked.emit()


func click_prompt() -> String:
	return prompt
