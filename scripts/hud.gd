class_name HUD
extends CanvasLayer

## Crosshair and E-interact prompt overlay.

@onready var crosshair: Label = $Crosshair
@onready var prompt: Label = $Prompt


func _ready() -> void:
	crosshair.visible = true
	prompt.visible = false


func set_prompt(text: String) -> void:
	if text == "":
		prompt.visible = false
		prompt.text = ""
	else:
		prompt.visible = true
		prompt.text = "[E] " + text


func get_prompt_text() -> String:
	return prompt.text


func is_crosshair_visible() -> bool:
	return crosshair.visible
