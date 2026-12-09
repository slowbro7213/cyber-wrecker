class_name LoreItem
extends Node3D
## 노트/태블릿. 플레이어가 가까이에서 상호작용(E) 하면 열람.

var entry: Dictionary = {}
var floor_index := 0


func setup(data: Dictionary) -> void:
	entry = data
	floor_index = int(data["floor"])
	add_to_group("interactable")

	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	var mat := StandardMaterial3D.new()
	if data["type"] == "tablet":
		box.size = Vector3(0.35, 0.03, 0.25)
		mat.albedo_color = Color(0.1, 0.1, 0.12)
		mat.emission_enabled = true
		mat.emission = Color(0.1, 0.25, 0.4)
	else:
		box.size = Vector3(0.3, 0.02, 0.4)
		mat.albedo_color = Color(0.92, 0.9, 0.8)
		mat.emission_enabled = true
		mat.emission = Color(0.3, 0.28, 0.2)
	box.material = mat
	mesh.mesh = box
	add_child(mesh)

	var label := Label3D.new()
	label.text = "UI_LORE_TABLET" if data["type"] == "tablet" else "UI_LORE_NOTE"  # 키 (Label3D 자동 번역)
	label.font = UiKit.font()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = 0.004
	label.font_size = 32
	label.outline_size = 6
	label.position = Vector3(0, 0.45, 0)
	label.modulate = Color(1, 0.9, 0.5)
	add_child(label)


func prompt_text() -> String:
	if entry["type"] == "tablet":
		return tr("UI_LORE_TABLET_PROMPT") % int(Balance.TABLET_POWER_COST)
	return tr("UI_LORE_NOTE_PROMPT")


func interact() -> void:
	if entry["type"] == "tablet" and not GameState.lore_read.has(entry["id"]):
		if GameState.energy <= Balance.TABLET_POWER_COST:
			EventBus.adjutant_message.emit(AdjutantLines.pick("tablet_no_power", GameState.rng))
			return
		GameState.consume_energy(Balance.TABLET_POWER_COST)
	GameState.mark_lore_read(entry["id"])
	EventBus.lore_opened.emit(entry)
