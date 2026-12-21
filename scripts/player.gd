class_name Player
extends CharacterBody3D

## First-person controller: WASD movement, mouse look with pointer lock,
## and raycast-based E interaction against Interactable areas.
##
## See docs/interact-api.md for the focus/interact contract.

signal focus_changed(previous: Interactable, current: Interactable)
signal interacted(interactable: Interactable)

const GRAVITY: float = 9.8
const INTERACT_MASK: int = 2

@export var speed: float = 3.0
@export var mouse_sensitivity: float = 0.002
@export var interact_range: float = 3.0

var focused_interactable: Interactable = null

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var hud: HUD = $HUD


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		return
	if Input.mouse_mode == Input.MOUSE_MODE_VISIBLE and event.is_action_pressed("interact"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return
	if event.is_action_pressed("interact") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		try_interact()
		return
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and event is InputEventMouseMotion:
		var motion: InputEventMouseMotion = event as InputEventMouseMotion
		rotate_y(-motion.relative.x * mouse_sensitivity)
		head.rotate_x(-motion.relative.y * mouse_sensitivity)
		head.rotation.x = clampf(head.rotation.x, deg_to_rad(-89.0), deg_to_rad(89.0))


func _physics_process(delta: float) -> void:
	var input_dir: Vector2 = Input.get_vector(
		"move_left", "move_right", "move_forward", "move_back"
	)
	var forward: Vector3 = -global_transform.basis.z
	var right: Vector3 = global_transform.basis.x
	var desired: Vector3 = right * input_dir.x + forward * -input_dir.y
	desired.y = 0.0
	if desired.length() > 1.0:
		desired = desired.normalized()
	velocity.x = desired.x * speed
	velocity.z = desired.z * speed
	if is_on_floor():
		velocity.y = -0.1
	else:
		velocity.y -= GRAVITY * delta
	move_and_slide()


func _process(_delta: float) -> void:
	update_focus()


func update_focus() -> void:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var from: Vector3 = camera.global_position
	var to: Vector3 = from + (-camera.global_transform.basis.z * interact_range)
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, to)
	query.collide_with_areas = true
	query.collide_with_bodies = false
	query.collision_mask = INTERACT_MASK
	query.exclude = [get_rid()]
	var hit: Dictionary = space.intersect_ray(query)
	var target: Interactable = null
	if not hit.is_empty():
		var collider: Object = hit.get("collider", null)
		if collider is Interactable and (collider as Interactable).is_focusable():
			target = collider as Interactable
	if target != focused_interactable:
		var previous: Interactable = focused_interactable
		if previous != null:
			previous.set_focused(false)
		focused_interactable = target
		if focused_interactable != null:
			focused_interactable.set_focused(true)
		focus_changed.emit(previous, focused_interactable)
	if hud != null:
		if focused_interactable != null:
			hud.set_prompt(focused_interactable.get_prompt_text())
		else:
			hud.set_prompt("")


func try_interact() -> bool:
	if focused_interactable == null:
		return false
	focused_interactable.interact()
	interacted.emit(focused_interactable)
	return true


func get_focused_interactable() -> Interactable:
	return focused_interactable
