extends SceneTree

## Headless smoke/unit checks for issue #1 (walkable empty shop).
## Run: godot --headless -s tests/run_tests.gd
## Exits 0 when every check passes, 1 otherwise.

var _failures: Array[String] = []
var _checks: int = 0


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("ok: " + label)
	else:
		_failures.append(label)
		printerr("FAIL: " + label)


func _initialize() -> void:
	var packed: PackedScene = load("res://scenes/shop.tscn") as PackedScene
	_check(packed != null, "shop.tscn loads")
	if packed == null:
		_finish()
		return
	var shop: Node = packed.instantiate()
	root.add_child(shop)
	await process_frame
	await physics_frame
	_check(shop is Shop, "shop root uses Shop script")
	_check(is_equal_approx((shop as Shop).ROOM_WIDTH_X, 9.0), "room width is 9 m")
	_check(is_equal_approx((shop as Shop).ROOM_DEPTH_Z, 6.0), "room depth is 6 m")
	_check(is_equal_approx((shop as Shop).ROOM_HEIGHT, 3.0), "room height is 3 m")
	for node_name in [
		"Floor",
		"WallSouth",
		"WallEast",
		"WallWest",
		"WallNorthLeft",
		"WindowGlass",
		"CeilingFixture1",
		"CeilingLight1",
		"SunThroughWindow",
		"WindowInteractable"
	]:
		_check(shop.get_node_or_null(node_name) != null, "scene contains " + node_name)
	var ceiling_light: OmniLight3D = shop.get_node("CeilingLight1") as OmniLight3D
	_check(ceiling_light.light_color.r > ceiling_light.light_color.b, "ceiling light is warm")
	var sun: DirectionalLight3D = shop.get_node("SunThroughWindow") as DirectionalLight3D
	_check(sun.light_color.b > sun.light_color.r, "window light is cool")
	var player: Player = shop.get_node("Player") as Player
	_check(player != null, "player present")
	if player == null:
		_finish()
		return
	_check(
		player.global_position.x > -4.5 and player.global_position.x < 4.5, "spawn inside room (x)"
	)
	_check(
		player.global_position.z > -3.0 and player.global_position.z < 3.0, "spawn inside room (z)"
	)
	_check(player.hud.is_crosshair_visible(), "crosshair visible")
	_check(player.hud.get_prompt_text() == "", "prompt hidden before focus")
	# Movement: hold forward for 10 physics frames, expect travel toward -Z.
	var start_z: float = player.global_position.z
	Input.action_press("move_forward")
	for _i in range(10):
		await physics_frame
	Input.action_release("move_forward")
	_check(player.global_position.z < start_z - 0.1, "WASD forward movement moves player")
	# Focus: face the window from 2.6 m out (within interact_range).
	player.global_position = Vector3(0.0, 0.1, -0.5)
	player.rotation = Vector3.ZERO
	player.head.rotation = Vector3.ZERO
	await physics_frame
	player.update_focus()
	var window_target: Interactable = shop.get_node("WindowInteractable") as Interactable
	_check(player.get_focused_interactable() == window_target, "aiming at window focuses it")
	_check(player.hud.get_prompt_text().contains("Window"), "E prompt shows window text")
	var interact_calls: Array[int] = [0]
	window_target.interacted.connect(func(_t: Interactable) -> void: interact_calls[0] += 1)
	_check(player.try_interact(), "try_interact succeeds on focused object")
	_check(interact_calls[0] == 1, "interact() emits Interactable.interacted")
	# No focus when facing the south wall.
	player.rotation = Vector3(0.0, PI, 0.0)
	await physics_frame
	player.update_focus()
	_check(player.get_focused_interactable() == null, "no focus when not aiming at interactable")
	_check(player.hud.get_prompt_text() == "", "prompt hidden when no focus")
	_finish()


func _finish() -> void:
	print("checks: %d, failures: %d" % [_checks, _failures.size()])
	if _failures.is_empty():
		print("ALL TESTS PASSED")
		quit(0)
	else:
		printerr("TESTS FAILED: " + ", ".join(_failures))
		quit(1)
