class_name Gallery
extends Node3D

## Readability Gallery (issue #5, scenes/gallery.tscn).
##
## Shows both hero shelves stocked, facing +Z, on a neutral floor/back
## wall so product silhouettes read without shop clutter. The five fixed
## Camera3D nodes (Front3m, Angle45, OnShelf, Top, Crop1p5m) have no
## hand-computed transforms in the .tscn: _ready() places them from the
## named constants below and look_at()s a deterministic target, so tests
## can assert distances, angles and heights. Cameras stay non-current
## until scripts/capture_gallery.gd activates one at a time.
##
## Targets: the general views look at SHELF_CENTRE (midpoint between the
## two shelves at Bay2 height); Crop1p5m looks at KEYBOARD_TARGET (the
## keyboard shelf centre) for a tight product crop.

const VIEW_NAMES: Array[String] = ["Front3m", "Angle45", "OnShelf", "Top", "Crop1p5m"]
# Horizontal (XZ) distances from camera to target. Front/Angle/Crop sit
# above target height (FRONT_HEIGHT / CROP_HEIGHT) so keyboard tops and
# mouse tops read; OnShelf stays at board height by definition, at
# 1.75 m (not 1.0 m) so both products frame inside the FOV (issue #6,
# see docs/calibration.md).
const FRONT_DISTANCE: float = 3.0
const FRONT_HEIGHT: float = 1.6
const ANGLE45_DISTANCE: float = 3.0
const ANGLE45_DEGREES: float = 45.0
const ON_SHELF_DISTANCE: float = 1.75
const ON_SHELF_HEIGHT: float = 0.9
const TOP_DISTANCE: float = 3.0
const CROP_DISTANCE: float = 1.5
const CROP_HEIGHT: float = 1.3
const CAMERA_FOV: float = 50.0
const KEYBOARD_SHELF_POSITION: Vector3 = Vector3(-1.0, 0.0, 0.0)
const MOUSE_SHELF_POSITION: Vector3 = Vector3(1.0, 0.0, 0.0)
const SHELF_CENTRE: Vector3 = Vector3(0.0, 0.9, 0.0)
const KEYBOARD_TARGET: Vector3 = Vector3(-1.0, 0.9, 0.0)
const MOUSE_TARGET: Vector3 = Vector3(1.0, 0.9, 0.0)


func _ready() -> void:
	_place_shelf("HeroKeyboardShelf", KEYBOARD_SHELF_POSITION)
	_place_shelf("HeroMouseShelf", MOUSE_SHELF_POSITION)
	_place_camera(
		"Front3m",
		Vector3(SHELF_CENTRE.x, FRONT_HEIGHT, FRONT_DISTANCE),
		SHELF_CENTRE,
		Vector3.UP,
	)
	var angle_rad: float = deg_to_rad(ANGLE45_DEGREES)
	var angle_offset: Vector3 = Vector3(sin(angle_rad), 0.0, cos(angle_rad)) * ANGLE45_DISTANCE
	_place_camera(
		"Angle45",
		Vector3(SHELF_CENTRE.x + angle_offset.x, FRONT_HEIGHT, angle_offset.z),
		SHELF_CENTRE,
		Vector3.UP,
	)
	_place_camera(
		"OnShelf",
		Vector3(SHELF_CENTRE.x, ON_SHELF_HEIGHT, ON_SHELF_DISTANCE),
		SHELF_CENTRE,
		Vector3.UP,
	)
	# Looking straight down is parallel to Vector3.UP, so use a horizontal
	# up vector for the top view.
	_place_camera(
		"Top",
		Vector3(SHELF_CENTRE.x, SHELF_CENTRE.y + TOP_DISTANCE, SHELF_CENTRE.z),
		SHELF_CENTRE,
		Vector3(0.0, 0.0, -1.0)
	)
	_place_camera(
		"Crop1p5m",
		Vector3(KEYBOARD_TARGET.x, CROP_HEIGHT, CROP_DISTANCE),
		KEYBOARD_TARGET,
		Vector3.UP,
	)


func get_view_names() -> Array[String]:
	return VIEW_NAMES.duplicate()


func get_camera(view_name: String) -> Camera3D:
	return get_node_or_null(view_name) as Camera3D


func get_view_target(view_name: String) -> Vector3:
	match view_name:
		"Crop1p5m":
			return KEYBOARD_TARGET
		"Front3m", "Angle45", "OnShelf", "Top":
			return SHELF_CENTRE
	return SHELF_CENTRE


## Horizontal (XZ) distance for Front3m/Angle45/OnShelf/Crop1p5m
## (their Euclidean distance is larger where the camera is above the
## target); vertical distance for Top.
func get_view_distance(view_name: String) -> float:
	match view_name:
		"Front3m":
			return FRONT_DISTANCE
		"Angle45":
			return ANGLE45_DISTANCE
		"OnShelf":
			return ON_SHELF_DISTANCE
		"Top":
			return TOP_DISTANCE
		"Crop1p5m":
			return CROP_DISTANCE
	return 0.0


func _place_shelf(node_name: String, position: Vector3) -> void:
	var shelf: Node3D = get_node_or_null(node_name) as Node3D
	if shelf != null:
		shelf.position = position


func _place_camera(view_name: String, position: Vector3, target: Vector3, up: Vector3) -> void:
	var camera: Camera3D = get_node_or_null(view_name) as Camera3D
	if camera == null:
		return
	camera.current = false
	camera.fov = CAMERA_FOV
	camera.global_position = position
	camera.look_at(target, up)
