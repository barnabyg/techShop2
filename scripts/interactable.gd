class_name Interactable
extends Area3D

## Base class for anything the player can focus and interact with via E.
##
## Convention (see docs/interact-api.md):
## - Extend Interactable (an Area3D). Set collision_layer to 2
##   ("interactable"), collision_mask to 0, and add a CollisionShape3D.
## - Set prompt_text; an empty string makes the object non-focusable.
## - Override interact() for behaviour and call super.interact() so the
##   signal is always emitted. Add a child MeshInstance3D named
##   "FocusIndicator" to show a highlight while focused.

signal interacted(interactable: Interactable)

@export var prompt_text: String = "Interact"

var focused: bool = false

var _focus_indicator: Node3D = null


func _ready() -> void:
	add_to_group("interactable")
	collision_layer = 2
	collision_mask = 0
	_focus_indicator = get_node_or_null("FocusIndicator") as Node3D
	if _focus_indicator != null:
		_focus_indicator.visible = false


func is_focusable() -> bool:
	return prompt_text != "" and is_inside_tree()


func get_prompt_text() -> String:
	return prompt_text


func set_focused(value: bool) -> void:
	if focused == value:
		return
	focused = value
	if _focus_indicator != null:
		_focus_indicator.visible = value


func interact() -> void:
	interacted.emit(self)
