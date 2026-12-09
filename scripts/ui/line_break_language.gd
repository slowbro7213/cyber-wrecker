class_name LineBreakLanguage
extends Node
## 글자 노드(Label, Button, RichTextLabel, Label3D 등)의 줄바꿈 언어를 현재 언어에 맞춘다.
## Godot 줄바꿈(ICU)은 기본으로 한글을 음절마다 끊는다. ICU 언어 태그 "ko@lw=phrase" 를 주면
## 띄어쓰기 단위로 끊는다 (CSS word-break: keep-all). 번역 서버의 언어 이름은 이 키워드를 지우므로
## 노드마다 language 속성에 넣는다. 트리에 들어오는 노드와 언어가 바뀔 때 기존 노드에 적용한다.

## 언어 → 줄바꿈에 쓸 ICU 언어 태그. 없는 언어는 language 를 비워 기본 규칙을 쓴다.
const BREAK_LANGUAGE := {
	"ko": "ko@lw=phrase",
}


## 현재 언어의 줄바꿈 태그 ("" = 기본)
static func current_tag() -> String:
	return BREAK_LANGUAGE.get(TranslationServer.get_locale().get_slice("_", 0), "")


## node 가 글자 노드면 줄바꿈 태그를 넣는다. 다른 값을 직접 정한 노드는 건드리지 않는다.
static func apply_to(node: Node, tag: String) -> void:
	if not "language" in node:
		return
	var current: String = node.get("language")
	if current.is_empty() or BREAK_LANGUAGE.values().has(current):
		node.set("language", tag)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	get_tree().node_added.connect(_on_tree_node_added)
	_apply_all()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_inside_tree():
		_apply_all()


func _apply_all() -> void:
	var tag := current_tag()
	var stack: Array[Node] = [get_tree().root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		apply_to(node, tag)
		stack.append_array(node.get_children())


func _on_tree_node_added(node: Node) -> void:
	apply_to(node, current_tag())
