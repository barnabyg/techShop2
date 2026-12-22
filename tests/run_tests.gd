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
	# Issue #2: catalog is data-driven, keyed by product_id.
	var catalog: Catalog = Catalog.load_default()
	_check(catalog.has_product("hero_keyboard"), "catalog has hero_keyboard")
	_check(catalog.has_product("hero_mouse"), "catalog has hero_mouse")
	for product_id: String in ["hero_keyboard", "hero_mouse"]:
		_check(catalog.is_valid(product_id), "catalog entry valid: " + product_id)
		_check(catalog.get_cost(product_id) > 0.0, "catalog cost recorded: " + product_id)
		_check(catalog.get_tier(product_id) != "", "catalog tier recorded: " + product_id)
		_check(
			catalog.get_signature_feature(product_id) != "",
			"catalog signature feature recorded: " + product_id,
		)
	_check(catalog.get_kind("hero_keyboard") == "keyboard", "hero_keyboard kind is keyboard")
	_check(catalog.get_kind("hero_mouse") == "mouse", "hero_mouse kind is mouse")
	_check(
		catalog.get_signature_feature("hero_keyboard").contains("key grid"),
		"keyboard signature feature names the key grid",
	)
	_check(
		catalog.get_signature_feature("hero_mouse").contains("scroll wheel"),
		"mouse signature feature names the scroll wheel",
	)
	# Issue #2: both hero shelves present, 3 distinct bays, inside the room.
	var keyboard_shelf: Shelf = shop.get_node("HeroKeyboardShelf") as Shelf
	var mouse_shelf: Shelf = shop.get_node("HeroMouseShelf") as Shelf
	_check(keyboard_shelf != null and mouse_shelf != null, "both hero shelves present")
	if keyboard_shelf == null or mouse_shelf == null:
		_finish()
		return
	_check(keyboard_shelf.product_id == "hero_keyboard", "keyboard shelf product_id")
	_check(mouse_shelf.product_id == "hero_mouse", "mouse shelf product_id")
	_check(
		keyboard_shelf.get_prompt_text().contains("Hero Mechanical Keyboard"),
		"keyboard shelf prompt shows catalog name",
	)
	var shelves: Array[Shelf] = [keyboard_shelf, mouse_shelf]
	for shelf: Shelf in shelves:
		_check(shelf.get_bay_count() == 3, "shelf has 3 bays: " + shelf.name)
		var previous_y: float = -1.0
		for bay_index: int in 3:
			var bay: Node3D = shelf.get_bay(bay_index)
			_check(bay != null, "bay present: " + shelf.name + " bay " + str(bay_index))
			if bay != null:
				_check(
					bay.global_position.y > previous_y,
					"bay heights increase: " + shelf.name + " bay " + str(bay_index),
				)
				previous_y = bay.global_position.y
	_check(
		keyboard_shelf.global_position.x < -4.0 and keyboard_shelf.global_position.x > -4.5,
		"keyboard shelf against west wall, inside room",
	)
	_check(
		mouse_shelf.global_position.x > 4.0 and mouse_shelf.global_position.x < 4.5,
		"mouse shelf against east wall, inside room",
	)
	_check(
		keyboard_shelf.global_position.z > -3.0 and keyboard_shelf.global_position.z < 3.0,
		"keyboard shelf z inside room",
	)
	_check(
		mouse_shelf.global_position.z > -3.0 and mouse_shelf.global_position.z < 3.0,
		"mouse shelf z inside room",
	)
	# Issue #2: hero keyboard geometry - key grid, cable, contrast.
	for bay_index: int in 3:
		if keyboard_shelf.get_stock(bay_index) <= 0:
			continue
		var keyboard: Node3D = (
			keyboard_shelf.get_bay(bay_index).get_node_or_null("Products/HeroKeyboard") as Node3D
		)
		_check(keyboard != null, "stocked keyboard bay shows HeroKeyboard")
		if keyboard == null:
			continue
		var base: MeshInstance3D = keyboard.get_node("Base") as MeshInstance3D
		var plate_size: Vector3 = (base.mesh as BoxMesh).size
		_check(
			plate_size.x >= 0.35 and plate_size.z >= 0.12,
			"keyboard plate footprint is hero-scale",
		)
		var key_grid: Node3D = keyboard.get_node("KeyGrid") as Node3D
		_check(key_grid.get_child_count() >= 40, "keyboard key grid has at least 40 keys")
		var first_key: MeshInstance3D = key_grid.get_child(0) as MeshInstance3D
		_check(
			first_key.material_override.albedo_color.r > base.material_override.albedo_color.r,
			"keys contrast with keyboard plate",
		)
		var cable: Node3D = keyboard.get_node_or_null("Cable") as Node3D
		_check(
			cable != null and cable.get_child_count() >= 4,
			"keyboard cable has at least 4 segments",
		)
	# Issue #2: hero mouse geometry - rounded body, scroll wheel on top.
	for bay_index: int in 3:
		if mouse_shelf.get_stock(bay_index) <= 0:
			continue
		var mouse: Node3D = (
			mouse_shelf.get_bay(bay_index).get_node_or_null("Products/HeroMouse") as Node3D
		)
		_check(mouse != null, "stocked mouse bay shows HeroMouse")
		if mouse == null:
			continue
		var body: MeshInstance3D = mouse.get_node("Body") as MeshInstance3D
		_check(body.mesh is SphereMesh, "mouse body is rounded (SphereMesh)")
		_check(
			body.scale.y < body.scale.x and body.scale.y < body.scale.z,
			"mouse body is a flattened ellipsoid",
		)
		_check(
			(
				body.scale.x >= 0.05
				and body.scale.x <= 0.09
				and body.scale.z >= 0.09
				and body.scale.z <= 0.13
			),
			"mouse footprint is hero-scale",
		)
		var wheel: MeshInstance3D = mouse.get_node_or_null("ScrollWheel") as MeshInstance3D
		_check(
			wheel != null and wheel.mesh is CylinderMesh,
			"mouse scroll wheel present (cylinder)",
		)
		if wheel != null:
			_check(
				wheel.global_position.y > body.global_position.y,
				"scroll wheel sits above mouse body",
			)
	# Issue #2: aiming at a shelf focuses it and shows its prompt.
	player.global_position = Vector3(-3.2, 0.1, 0.0)
	player.rotation = Vector3(0.0, PI * 0.5, 0.0)
	player.head.rotation = Vector3(-0.15, 0.0, 0.0)
	await physics_frame
	player.update_focus()
	_check(
		player.get_focused_interactable() == keyboard_shelf,
		"aiming at keyboard shelf focuses it",
	)
	_check(
		player.hud.get_prompt_text().contains("Hero Mechanical Keyboard"),
		"shelf prompt shows product name",
	)
	player.head.rotation = Vector3.ZERO
	# Issue #2: stock API, initialised from the catalog; interact is read-only.
	var initial_mouse_stock: int = mouse_shelf.get_total_stock()
	_check(
		initial_mouse_stock == 3 * catalog.get_initial_stock_per_bay("hero_mouse"),
		"mouse stock initialised from catalog",
	)
	var mouse_interact_calls: Array[int] = [0]
	mouse_shelf.interacted.connect(func(_t: Interactable) -> void: mouse_interact_calls[0] += 1)
	mouse_shelf.interact()
	_check(mouse_interact_calls[0] == 1, "shelf interact() emits interacted")
	_check(
		mouse_shelf.get_total_stock() == initial_mouse_stock,
		"shelf interact() does not mutate stock",
	)
	_check(mouse_shelf.take_one(0), "take_one succeeds on stocked bay")
	_check(
		mouse_shelf.get_stock(0) == catalog.get_initial_stock_per_bay("hero_mouse") - 1,
		"take_one decrements the bay",
	)
	mouse_shelf.set_stock(0, 0)
	_check(
		(mouse_shelf.get_bay(0).get_node("Products") as Node3D).get_child_count() == 0,
		"empty bay displays no product",
	)
	_check(not mouse_shelf.take_one(0), "take_one fails on empty bay")
	mouse_shelf.set_stock(0, -5)
	_check(mouse_shelf.get_stock(0) == 0, "set_stock clamps negative to 0")
	mouse_shelf.set_stock(0, 99)
	_check(mouse_shelf.get_stock(0) == mouse_shelf.bay_capacity, "set_stock clamps to bay_capacity")
	_check(mouse_shelf.restock(0, 1) == mouse_shelf.bay_capacity, "restock clamps to bay_capacity")
	# Issue #2: display is built from product_id, not hard-coded per scene.
	var shelf_scene: PackedScene = load("res://scenes/shelf.tscn") as PackedScene
	var standalone_mouse: Shelf = shelf_scene.instantiate() as Shelf
	standalone_mouse.product_id = "hero_mouse"
	root.add_child(standalone_mouse)
	await process_frame
	_check(
		standalone_mouse.get_bay(0).get_node_or_null("Products/HeroMouse") != null,
		"standalone mouse shelf builds HeroMouse from catalog",
	)
	_check(
		standalone_mouse.get_bay(0).get_node_or_null("Products/HeroKeyboard") == null,
		"mouse shelf has no keyboard",
	)
	var unknown_shelf: Shelf = shelf_scene.instantiate() as Shelf
	unknown_shelf.product_id = "no_such_product"
	root.add_child(unknown_shelf)
	await process_frame
	_check(
		unknown_shelf.get_prompt_text().contains("Unknown"),
		"unknown product_id shows Unknown prompt",
	)
	_check(unknown_shelf.get_total_stock() == 0, "unknown product has no stock")
	_check(
		(unknown_shelf.get_bay(0).get_node("Products") as Node3D).get_child_count() == 0,
		"unknown product displays nothing",
	)
	# No focus when facing the south wall.
	player.rotation = Vector3(0.0, PI, 0.0)
	player.head.rotation = Vector3.ZERO
	await physics_frame
	player.update_focus()
	_check(player.get_focused_interactable() == null, "no focus when not aiming at interactable")
	_check(player.hud.get_prompt_text() == "", "prompt hidden when no focus")
	# Issue #3: stock boxes present, targeted unambiguously, naming their product.
	var keyboard_box: StockBox = shop.get_node("KeyboardStockBox") as StockBox
	var mouse_box: StockBox = shop.get_node("MouseStockBox") as StockBox
	_check(keyboard_box != null and mouse_box != null, "both stock boxes present")
	if keyboard_box == null or mouse_box == null:
		_finish()
		return
	_check(
		keyboard_box.get_target_shelf() == keyboard_shelf,
		"keyboard stock box targets keyboard shelf",
	)
	_check(mouse_box.get_target_shelf() == mouse_shelf, "mouse stock box targets mouse shelf")
	_check(keyboard_box.get_product_id() == "hero_keyboard", "keyboard stock box product_id")
	_check(
		keyboard_box.get_prompt_text().contains("Hero Mechanical Keyboard"),
		"keyboard stock box prompt names its product",
	)
	_check(
		mouse_box.get_prompt_text().contains("Hero Wireless Mouse"),
		"mouse stock box prompt names its product",
	)
	_check(
		keyboard_box.get_node_or_null("CollisionShape3D") != null,
		"stock box has a collision shape",
	)
	_check(
		keyboard_box.get_node_or_null("FocusIndicator") != null,
		"stock box has a FocusIndicator",
	)
	_check(
		(
			keyboard_box.get_node_or_null("Box") != null
			and keyboard_box.get_node_or_null("Crate") != null
		),
		"stock box has a visible box mesh",
	)
	# Issue #3: player path - focus the box, try_interact() stocks one unit
	# and the bay display goes from empty to showing the hero product.
	for bay_index: int in keyboard_shelf.get_bay_count():
		keyboard_shelf.set_stock(bay_index, 0)
	_check(
		(keyboard_shelf.get_bay(0).get_node("Products") as Node3D).get_child_count() == 0,
		"unstocked bay displays empty",
	)
	player.global_position = keyboard_box.get_approach_position()
	player.rotation = Vector3(0.0, keyboard_box.get_approach_yaw(), 0.0)
	player.head.rotation = Vector3.ZERO
	await physics_frame
	player.update_focus()
	_check(player.get_focused_interactable() == keyboard_box, "aiming at stock box focuses it")
	_check(player.hud.get_prompt_text().contains("Stock"), "stock box prompt shows stocking action")
	var stock_before: int = keyboard_shelf.get_total_stock()
	_check(player.try_interact(), "try_interact succeeds on focused stock box")
	await process_frame
	_check(
		keyboard_shelf.get_total_stock() == stock_before + 1,
		"interacting with stock box stocks one unit",
	)
	_check(keyboard_shelf.get_stock(0) == 1, "stocked unit lands in first bay")
	_check(
		keyboard_shelf.get_bay(0).get_node_or_null("Products/HeroKeyboard") != null,
		"stocked bay display shows hero product",
	)
	keyboard_shelf.set_stock(0, 0)
	_check(
		(keyboard_shelf.get_bay(0).get_node("Products") as Node3D).get_child_count() == 0,
		"emptying a stocked bay removes its display",
	)
	# Issue #3: oracle bot stocks a shelf from empty through the player path.
	for bay_index: int in keyboard_shelf.get_bay_count():
		keyboard_shelf.set_stock(bay_index, 0)
	var bot: OracleBot = OracleBot.new(player)
	var stocked: int = await bot.stock_shelf(keyboard_box, 2)
	_check(stocked == 2, "oracle bot stocks two units via Player.try_interact()")
	_check(keyboard_shelf.get_total_stock() == 2, "oracle bot stocking raises shelf total")
	_check(keyboard_shelf.get_stock(0) == 2, "oracle bot fills first bay first")
	# Issue #3: a full shelf is not over-stocked.
	for bay_index: int in mouse_shelf.get_bay_count():
		mouse_shelf.set_stock(bay_index, mouse_shelf.bay_capacity)
	var full_total: int = mouse_shelf.get_total_stock()
	_check(not mouse_box.stock_one(), "stock_one refuses a full shelf")
	_check(mouse_shelf.get_total_stock() == full_total, "full shelf stock unchanged")
	_check(not await bot.stock_one(mouse_box), "oracle bot does not over-stock a full shelf")
	# Issue #3: seeded scenario replays deterministically.
	var runner: ScenarioRunner = ScenarioRunner.new(player, shop)
	var result_one: Dictionary = await runner.run(42)
	var result_two: Dictionary = await runner.run(42)
	_check(result_one.get("seed") == 42, "scenario runner records its seed")
	_check(not (result_one.get("log") as Array).is_empty(), "scenario runner produces a log")
	_check(result_one.get("log") == result_two.get("log"), "same seed replays identical log")
	_check(
		result_one.get("final_stock") == result_two.get("final_stock"),
		"same seed replays identical final stock",
	)
	var final_stock: Dictionary = result_one.get("final_stock") as Dictionary
	_check(
		final_stock.has("HeroKeyboardShelf") and final_stock.has("HeroMouseShelf"),
		"scenario final stock covers both shelves",
	)
	var scenario_total: int = 0
	for counts: Variant in final_stock.values():
		for count: Variant in counts as Array:
			scenario_total += int(count)
	_check(scenario_total > 0, "seeded scenario stocks shelves from empty")
	# Issue #5: Readability Gallery - scene, fixed cameras, stocked shelves.
	var gallery_packed: PackedScene = load("res://scenes/gallery.tscn") as PackedScene
	_check(gallery_packed != null, "gallery.tscn loads")
	if gallery_packed == null:
		_finish()
		return
	var gallery: Gallery = gallery_packed.instantiate() as Gallery
	root.add_child(gallery)
	await process_frame
	await process_frame
	_check(gallery != null, "gallery root uses Gallery script")
	for view_name: String in Gallery.VIEW_NAMES:
		var camera: Camera3D = gallery.get_camera(view_name)
		_check(camera != null, "gallery camera present: " + view_name)
		if camera != null:
			_check(not camera.current, "gallery camera initially non-current: " + view_name)
			var view_target: Vector3 = gallery.get_view_target(view_name)
			# Front/Angle/Crop/OnShelf distances are horizontal (XZ); Top is vertical.
			var view_offset: Vector3 = camera.global_position - view_target
			var measured_distance: float = (
				absf(view_offset.y)
				if view_name == "Top"
				else Vector2(view_offset.x, view_offset.z).length()
			)
			_check(
				is_equal_approx(measured_distance, gallery.get_view_distance(view_name)),
				"gallery camera distance: " + view_name,
			)
	var front_camera: Camera3D = gallery.get_camera("Front3m")
	_check(
		(
			front_camera != null
			and is_equal_approx(front_camera.global_position.z, 3.0)
			and is_equal_approx(front_camera.global_position.y, Gallery.FRONT_HEIGHT)
		),
		"Front3m is 3.0 m in front at eye height",
	)
	var crop_camera: Camera3D = gallery.get_camera("Crop1p5m")
	_check(
		(
			crop_camera != null
			and is_equal_approx(crop_camera.global_position.z, 1.5)
			and is_equal_approx(crop_camera.global_position.y, Gallery.CROP_HEIGHT)
		),
		"Crop1p5m is 1.5 m in front of the keyboard shelf",
	)
	var angle_camera: Camera3D = gallery.get_camera("Angle45")
	if angle_camera != null:
		var angle_offset: Vector3 = (
			angle_camera.global_position - gallery.get_view_target("Angle45")
		)
		var angle_horizontal: Vector2 = Vector2(angle_offset.x, angle_offset.z)
		_check(
			is_equal_approx(angle_horizontal.length(), Gallery.ANGLE45_DISTANCE),
			"Angle45 horizontal distance is 3.0 m",
		)
		_check(
			(
				absf(
					(
						atan2(angle_horizontal.x, angle_horizontal.y)
						- deg_to_rad(Gallery.ANGLE45_DEGREES)
					)
				)
				< 0.01
			),
			"Angle45 is offset 45 degrees from front",
		)
	else:
		_check(false, "Angle45 present for angle check")
	var top_camera: Camera3D = gallery.get_camera("Top")
	_check(
		top_camera != null and -top_camera.global_transform.basis.z.y < -0.99,
		"Top camera looks down",
	)
	_check(
		(
			top_camera != null
			and top_camera.global_position.y > gallery.get_view_target("Top").y + 2.9
		),
		"Top camera is above its target",
	)
	var on_shelf_camera: Camera3D = gallery.get_camera("OnShelf")
	_check(
		(
			on_shelf_camera != null
			and absf(on_shelf_camera.global_position.y - Gallery.ON_SHELF_HEIGHT) < 0.05
		),
		"OnShelf camera is at shelf height",
	)
	if on_shelf_camera != null:
		# Capture aspect comes from the project viewport size (2560x1440,
		# which capture_gallery.gd forces), not the headless viewport.
		# At 1.0 m both products fell outside the horizontal FOV
		# (issue #6, see docs/calibration.md).
		var capture_aspect: float = (
			float(ProjectSettings.get_setting("display/window/size/viewport_width"))
			/ float(ProjectSettings.get_setting("display/window/size/viewport_height"))
		)
		var horizontal_half_fov: float = atan(
			tan(deg_to_rad(on_shelf_camera.fov * 0.5)) * capture_aspect
		)
		# Decompose vectors into camera axes so horizontal and vertical
		# angles are checked separately (a total 3D angle would mix them).
		var right: Vector3 = on_shelf_camera.global_transform.basis.x.normalized()
		var up: Vector3 = on_shelf_camera.global_transform.basis.y.normalized()
		var forward: Vector3 = -on_shelf_camera.global_transform.basis.z.normalized()
		# Both shelf centres, plus each product's true horizontal extent:
		# keyboard plate half-width, mouse body half-width (radius 0.5
		# scaled by MOUSE_BODY_SCALE.x).
		var keyboard_half_width: float = Shelf.KEYBOARD_PLATE_SIZE.x * 0.5
		var mouse_half_width: float = Shelf.MOUSE_BODY_SCALE.x * 0.5
		var extents: Array[float] = [
			Gallery.KEYBOARD_SHELF_POSITION.x - keyboard_half_width,
			Gallery.KEYBOARD_SHELF_POSITION.x,
			Gallery.KEYBOARD_SHELF_POSITION.x + keyboard_half_width,
			Gallery.MOUSE_SHELF_POSITION.x - mouse_half_width,
			Gallery.MOUSE_SHELF_POSITION.x,
			Gallery.MOUSE_SHELF_POSITION.x + mouse_half_width,
		]
		var vertical_half_fov: float = deg_to_rad(on_shelf_camera.fov * 0.5)
		for extent_x: float in extents:
			var to_product: Vector3 = (
				Vector3(extent_x, Gallery.SHELF_CENTRE.y, 0.0) - on_shelf_camera.global_position
			)
			_check(
				atan2(absf(right.dot(to_product)), forward.dot(to_product)) < horizontal_half_fov,
				"OnShelf frames product extent at x=%s" % str(extent_x),
			)
			# Vertical bounding box (+-0.07 m covers plate keys and the
			# mouse wheel top) must also stay inside the vertical half-FOV.
			for y_offset: float in [-0.07, 0.07]:
				var to_bounding_box: Vector3 = (
					Vector3(extent_x, Gallery.SHELF_CENTRE.y + y_offset, 0.0)
					- on_shelf_camera.global_position
				)
				_check(
					(
						atan2(absf(up.dot(to_bounding_box)), forward.dot(to_bounding_box))
						< vertical_half_fov
					),
					(
						"OnShelf vertically frames bounding box at x=%s y_offset=%s"
						% [str(extent_x), str(y_offset)]
					),
				)
	var gallery_keyboard: Shelf = gallery.get_node_or_null("HeroKeyboardShelf") as Shelf
	var gallery_mouse: Shelf = gallery.get_node_or_null("HeroMouseShelf") as Shelf
	_check(gallery_keyboard != null and gallery_mouse != null, "gallery has both hero shelves")
	if gallery_keyboard == null or gallery_mouse == null:
		_finish()
		return
	_check(gallery_keyboard.product_id == "hero_keyboard", "gallery keyboard shelf product_id")
	_check(gallery_mouse.product_id == "hero_mouse", "gallery mouse shelf product_id")
	_check(gallery_keyboard.get_total_stock() > 0, "gallery keyboard shelf is stocked")
	_check(gallery_mouse.get_total_stock() > 0, "gallery mouse shelf is stocked")
	# Issue #5: deterministic GalleryChecks report all PASS for the heroes.
	var gallery_results: Dictionary = GalleryChecks.load_default().run_checks(gallery)
	_check(
		bool(gallery_results.get("passed", false)),
		"GalleryChecks all PASS for hero products",
	)
	var gallery_check_list: Array = []
	if gallery_results.get("checks") is Array:
		gallery_check_list = gallery_results["checks"] as Array
	_check(gallery_check_list.size() == 6, "GalleryChecks reports 6 checks (2 products x 3)")
	for entry: Variant in gallery_check_list:
		if entry is Dictionary:
			var entry_dict: Dictionary = entry as Dictionary
			_check(
				bool(entry_dict.get("passed", false)),
				(
					"gallery-check passes: %s %s"
					% [String(entry_dict.get("product", "")), String(entry_dict.get("check", ""))]
				),
			)
	# Issue #5: a deliberately broken profile (too-small scale limit) FAILs.
	var broken_profile: Dictionary = GalleryChecks.load_default().get_profile().duplicate(true)
	var broken_products: Dictionary = broken_profile["products"] as Dictionary
	var broken_keyboard: Dictionary = broken_products["hero_keyboard"] as Dictionary
	var broken_scale: Dictionary = broken_keyboard["scale"] as Dictionary
	var broken_max: Array = broken_scale["plate_max_size"] as Array
	broken_max[0] = 0.1
	broken_scale["plate_max_size"] = broken_max
	broken_keyboard["scale"] = broken_scale
	broken_products["hero_keyboard"] = broken_keyboard
	broken_profile["products"] = broken_products
	var broken_results: Dictionary = GalleryChecks.new(broken_profile).run_checks(gallery)
	_check(
		not bool(broken_results.get("passed", false)),
		"GalleryChecks fails with too-small scale limit",
	)
	var found_broken_scale: bool = false
	if broken_results.get("checks") is Array:
		for entry: Variant in broken_results["checks"] as Array:
			if (
				entry is Dictionary
				and String((entry as Dictionary).get("product", "")) == "hero_keyboard"
				and String((entry as Dictionary).get("check", "")) == "scale"
				and not bool((entry as Dictionary).get("passed", false))
			):
				found_broken_scale = true
	_check(found_broken_scale, "broken profile fails hero_keyboard scale specifically")
	# Issue #5: golden diff passes for identical PNGs and fails for changed ones.
	var golden_base: String = ProjectSettings.globalize_path("user://gallery_golden_test")
	DirAccess.make_dir_recursive_absolute(golden_base + "/captures")
	DirAccess.make_dir_recursive_absolute(golden_base + "/goldens")
	var golden_image: Image = Image.create(8, 8, false, Image.FORMAT_RGB8)
	golden_image.fill(Color(0.5, 0.5, 0.5))
	golden_image.save_png(golden_base + "/goldens/Front3m.png")
	golden_image.save_png(golden_base + "/captures/Front3m.png")
	var identical_result: Dictionary = GalleryChecks.check_goldens(
		"user://gallery_golden_test/captures", "user://gallery_golden_test/goldens"
	)
	_check(
		(
			bool(identical_result.get("passed", false))
			and not bool(identical_result.get("skipped", false))
		),
		"golden diff passes for identical captures",
	)
	var changed_image: Image = Image.create(8, 8, false, Image.FORMAT_RGB8)
	changed_image.fill(Color(1.0, 0.0, 0.0))
	changed_image.save_png(golden_base + "/captures/Front3m.png")
	var different_result: Dictionary = GalleryChecks.check_goldens(
		"user://gallery_golden_test/captures", "user://gallery_golden_test/goldens"
	)
	_check(not bool(different_result.get("passed", false)), "golden diff fails for changed capture")
	DirAccess.remove_absolute(golden_base + "/captures/Front3m.png")
	DirAccess.remove_absolute(golden_base + "/goldens/Front3m.png")
	DirAccess.remove_absolute(golden_base + "/captures")
	DirAccess.remove_absolute(golden_base + "/goldens")
	DirAccess.remove_absolute(golden_base)
	# Issue #4: Till, customer journey, and one-click payment.
	var till: Till = shop.get_node_or_null("Till") as Till
	if till != null:
		_check(till.get_prompt_text() == "", "till prompt initially empty")
		_check(not till.is_focusable(), "till not focusable before a customer waits")
		_check(till.get_waiting_customer() == null, "till has no waiting customer initially")
		_check(till.get_node_or_null("CollisionShape3D") != null, "till has a collision shape")
		_check(till.get_node_or_null("FocusIndicator") != null, "till has a FocusIndicator")
		_check(till.get_node_or_null("DingPlayer") != null, "till has a DingPlayer")
		_check(is_equal_approx((shop as Shop).get_money(), 0.0), "shop money starts at zero")
		for bay_index: int in keyboard_shelf.get_bay_count():
			keyboard_shelf.set_stock(bay_index, 0)
		keyboard_shelf.set_stock(0, 1)
		var stock_before_spawn: int = keyboard_shelf.get_total_stock()
		_check(stock_before_spawn == 1, "keyboard shelf stocked with one unit before spawn")
		var customer: Customer = (shop as Shop).spawn_customer("hero_keyboard")
		_check(customer != null, "spawn_customer returns a customer")
		if customer != null:
			var reached_waiting: bool = false
			for _attempt: int in range(600):
				if not is_instance_valid(customer):
					break
				if customer.get_state() == Customer.STATE_WAITING:
					reached_waiting = true
					break
				await physics_frame
			_check(reached_waiting, "customer reaches WAITING at the till")
			if reached_waiting and is_instance_valid(customer):
				_check(
					keyboard_shelf.get_total_stock() == stock_before_spawn - 1,
					"customer pick drops shelf stock by one",
				)
				_check(
					customer.get_carried_product_id() == "hero_keyboard",
					"customer carries the picked product",
				)
				_check(
					is_equal_approx(customer.get_total(), catalog.get_cost("hero_keyboard")),
					"customer total is the catalog cost",
				)
				_check(till.get_waiting_customer() == customer, "till waits on the customer")
				_check(
					till.get_prompt_text().contains(
						"Accept payment - $%.2f" % catalog.get_cost("hero_keyboard")
					),
					"till prompt shows the total",
				)
				var money_before_payment: float = (shop as Shop).get_money()
				player.global_position = till.get_approach_position()
				player.rotation = Vector3(0.0, till.get_approach_yaw(), 0.0)
				player.head.rotation = Vector3.ZERO
				await physics_frame
				player.update_focus()
				_check(player.get_focused_interactable() == till, "aiming at till focuses it")
				_check(
					player.hud.get_prompt_text().contains("Accept payment"),
					"till prompt shows payment action",
				)
				_check(player.try_interact(), "try_interact succeeds on focused till")
				await process_frame
				await physics_frame
				_check(
					is_equal_approx(
						(shop as Shop).get_money(),
						money_before_payment + catalog.get_cost("hero_keyboard"),
					),
					"one-click payment adds exactly the catalog cost",
				)
				_check(till.get_waiting_customer() == null, "till clears waiting after payment")
				_check(till.get_prompt_text() == "", "till prompt cleared after payment")
				_check(
					(
						not is_instance_valid(customer)
						or customer.get_state() == Customer.STATE_LEAVING
					),
					"customer leaves after payment",
				)
				for _attempt: int in range(600):
					if not is_instance_valid(customer):
						break
					await physics_frame
				_check(not is_instance_valid(customer), "customer is freed after leaving")
		var money_before_empty: float = (shop as Shop).get_money()
		player.global_position = till.get_approach_position()
		player.rotation = Vector3(0.0, till.get_approach_yaw(), 0.0)
		player.head.rotation = Vector3.ZERO
		await physics_frame
		player.update_focus()
		_check(
			player.get_focused_interactable() != till,
			"empty till is not focusable (prompt is empty)",
		)
		_check(not player.try_interact(), "try_interact fails with no focused till")
		till.interact()
		await process_frame
		await physics_frame
		_check(
			is_equal_approx((shop as Shop).get_money(), money_before_empty),
			"interacting with no waiting customer adds no money",
		)
		var sale_money_before: float = (shop as Shop).get_money()
		var sale_result: Dictionary = await SaleBot.new().run_sale(
			shop as Shop, player, keyboard_box
		)
		_check(
			bool(sale_result.get("success", false)),
			"SaleBot completes a full sale from an emptied shelf",
		)
		_check(
			is_equal_approx(
				float(sale_result.get("money_after", -1.0)),
				sale_money_before + catalog.get_cost("hero_keyboard"),
			),
			"SaleBot money rises by exactly the catalog cost",
		)
		_check(not (sale_result.get("log") as Array).is_empty(), "SaleBot returns a log")
		_check(
			keyboard_shelf.get_total_stock() == 0,
			"SaleBot sale leaves shelf stock at zero after the pick",
		)
	# Issue #12: queue for multiple waiting customers.
	var s: Shop = shop as Shop
	_check(till.get_queue_size() == 0, "queue empty before the queue test")
	_empty_shelves([keyboard_shelf, mouse_shelf])
	var queue_oracle: OracleBot = OracleBot.new(player)
	_check(await queue_oracle.stock_one(keyboard_box), "queue test stocks the keyboard shelf")
	_check(await queue_oracle.stock_one(mouse_box), "queue test stocks the mouse shelf")
	player.global_position = Vector3(-3.0, 0.1, -2.0)
	var money_before_queue: float = s.get_money()
	var queue_first: Customer = s.spawn_customer("hero_keyboard")
	var queue_second: Customer = s.spawn_customer("hero_mouse")
	_check(queue_first != null and queue_second != null, "queue test spawns two customers")
	if queue_first != null and queue_second != null:
		var both_waiting: bool = await _wait_for([queue_first, queue_second], &"WAITING")
		_check(both_waiting, "both customers reach WAITING at the till queue")
		if both_waiting and is_instance_valid(queue_first) and is_instance_valid(queue_second):
			_check(till.get_queue_size() == 2, "till queue holds two customers")
			var queued: Array[Customer] = till.get_queue_customers()
			_check(queued.size() == 2, "queue customers lists two customers")
			var front_total: float = queued[0].get_total()
			var rear_total: float = queued[1].get_total()
			_check(till.get_waiting_customer() == queued[0], "waiting customer is the queue front")
			_check(is_equal_approx(till.get_waiting_total(), front_total), "waiting total = front")
			_check(till.get_prompt_text() == _prompt_for(front_total), "front prompt = front")
			var front_pos: Vector3 = queued[0].global_position
			var rear_pos: Vector3 = queued[1].global_position
			var f_spot: bool = front_pos.distance_to(till.get_queue_position_for_index(0)) <= 0.3
			var r_spot: bool = rear_pos.distance_to(till.get_queue_position_for_index(1)) <= 0.3
			var spots_ok: bool = front_pos.distance_to(rear_pos) > 0.5 and f_spot and r_spot
			_check(spots_ok, "distinct front/rear spots")
			player.global_position = till.get_approach_position()
			player.rotation = Vector3(0.0, till.get_approach_yaw(), 0.0)
			player.head.rotation = Vector3.ZERO
			await physics_frame
			player.update_focus()
			_check(player.get_focused_interactable() == till, "aiming at till focuses it")
			_check(player.try_interact(), "queue test: try_interact pays the front customer")
			await physics_frame
			var paid1: bool = is_equal_approx(s.get_money(), money_before_queue + front_total)
			_check(paid1, "paying the front adds exactly the front total")
			_check(till.get_queue_size() == 1, "queue shrinks to one after paying the front")
			_check(till.get_waiting_customer() == queued[1], "second customer becomes the front")
			_check(is_equal_approx(till.get_waiting_total(), rear_total), "waiting total = second")
			_check(till.get_prompt_text() == _prompt_for(rear_total), "prompt = second total")
			var left1: bool = (
				not is_instance_valid(queued[0]) or queued[0].get_state() == &"LEAVING"
			)
			_check(left1, "paid front customer leaves")
			player.global_position = Vector3(-3.0, 0.1, -2.0)
			var rear_waiting: bool = await _wait_for([queued[1]], &"WAITING")
			var at_front: bool = false
			if rear_waiting and is_instance_valid(queued[1]):
				at_front = queued[1].global_position.distance_to(till.get_queue_position()) <= 0.3
			_check(at_front, "second customer advances to front spot")
			player.global_position = till.get_approach_position()
			player.rotation = Vector3(0.0, till.get_approach_yaw(), 0.0)
			player.head.rotation = Vector3.ZERO
			await physics_frame
			player.update_focus()
			_check(player.try_interact(), "queue test: try_interact pays the second customer")
			await physics_frame
			var both_total: float = front_total + rear_total
			var paid2: bool = is_equal_approx(s.get_money(), money_before_queue + both_total)
			_check(paid2, "paying both adds the sum of both catalog totals")
			_check(till.get_queue_size() == 0, "queue empty after paying both")
			_check(till.get_waiting_customer() == null, "no waiting customer after paying both")
			_check(till.get_prompt_text() == "", "prompt cleared after paying both")
			_check(await _wait_for([queued[0], queued[1]], &"", true), "both leave and are freed")
	# A customer picking from an empty shelf leaves without queueing.
	var empty_customer: Customer = s.spawn_customer("hero_keyboard")
	_check(empty_customer != null, "empty-shelf test spawns a customer")
	if empty_customer != null:
		_check(await _wait_for([empty_customer], &"", true), "empty-shelf customer freed")
		_check(
			till.get_queue_size() == 0 and till.get_prompt_text() == "", "never queues, no prompt"
		)
	# Issue #13: seeded continuous customer arrivals.
	var both_stocked: Array[String] = ["hero_mouse", "hero_keyboard"]
	var schedule_one: Array[Dictionary] = ArrivalSchedule.generate(12345, both_stocked)
	var replay_ok: bool = schedule_one == ArrivalSchedule.generate(12345, both_stocked)
	var differs_ok: bool = schedule_one != ArrivalSchedule.generate(999, both_stocked)
	_check(
		replay_ok and differs_ok and not schedule_one.is_empty(),
		"same seed replays, different differs"
	)
	_empty_shelves([keyboard_shelf, mouse_shelf])
	keyboard_shelf.set_stock(0, 1)
	var stocked_ids: Array[String] = s.get_stocked_product_ids()
	var stocked_only: bool = stocked_ids == ["hero_keyboard"]
	var stocked_sched: bool = (
		s.generate_schedule(12345, stocked_ids) == s.generate_schedule(12345, ["hero_keyboard"])
	)
	_check(stocked_only and stocked_sched, "arrivals only target the stocked shelf")
	mouse_shelf.set_stock(0, 1)
	var restocked_ok: bool = s.generate_schedule(12345, s.get_stocked_product_ids()) == schedule_one
	_check(restocked_ok, "restocking lets both products appear")
	_check(s.start_day() == schedule_one, "start_day defaults to DEFAULT_SEED")
	_empty_shelves([keyboard_shelf, mouse_shelf])
	keyboard_shelf.set_stock(0, 1)
	s.start_day(12345)
	_empty_shelves([keyboard_shelf, mouse_shelf])
	_check(s.spawn_next_arrival() == null, "arrival skipped when shelf emptied since generation")
	keyboard_shelf.set_stock(0, 1)
	mouse_shelf.set_stock(0, 1)
	player.global_position = Vector3(-3.0, 0.1, -2.0)
	var first_arrival: Customer = s.spawn_customer("hero_keyboard")
	_check(first_arrival != null, "schedule test spawns the first customer")
	if first_arrival != null:
		var first_waiting: bool = await _wait_for([first_arrival], &"WAITING")
		_check(first_waiting, "first customer reaches WAITING before the schedule spawn")
		if first_waiting and is_instance_valid(first_arrival):
			var front_before: Customer = till.get_waiting_customer()
			s.start_day(12345)
			var second_arrival: Customer = s.spawn_next_arrival()
			s.set_day_paused(true)
			_check(second_arrival != null, "schedule spawn returns the second customer")
			if second_arrival != null:
				_check(second_arrival.product_id == "hero_mouse", "arrival targets stocked mouse")
				var second_waiting: bool = await _wait_for([second_arrival], &"WAITING")
				_check(second_waiting, "schedule-spawned customer reaches WAITING")
				if second_waiting and is_instance_valid(second_arrival):
					var queued2: Array[Customer] = till.get_queue_customers()
					var joins_ok: bool = queued2.size() == 2 and queued2[0] == front_before
					var joins2_ok: bool = queued2.size() == 2 and queued2[1] == second_arrival
					_check(joins_ok and joins2_ok, "front unchanged, arrival joins behind")
					till.interact()
					_check(till.get_queue_size() == 1, "paying the front leaves the queue behind")
					till.interact()
					_check(till.get_queue_size() == 0, "paying both empties the queue")
	# Issue #14: customer patience â€” lost customers leave unpaid.
	var kb_cost: float = catalog.get_cost("hero_keyboard")
	_empty_shelves([keyboard_shelf, mouse_shelf])
	_check(await OracleBot.new(player).stock_one(keyboard_box), "patience: stock keyboard")
	var p_money: float = s.get_money()
	var patient: Customer = s.spawn_customer("hero_keyboard")
	if patient != null:
		patient.set_patience(0.5)
		_check(await _wait_for([patient], &"WAITING"), "patience: walking ok")
		if is_instance_valid(patient) and patient.get_state() == &"WAITING":
			player.global_position = till.get_approach_position()
			player.rotation = Vector3(0.0, till.get_approach_yaw(), 0.0)
			player.head.rotation = Vector3.ZERO
			await physics_frame
			player.update_focus()
			_check(player.try_interact(), "patience: pay before expiry")
			_check(is_equal_approx(s.get_money() - p_money, kb_cost), "money exact")
			_check(s.get_lost_count() == 0, "paid not lost")
	_check(await OracleBot.new(player).stock_one(keyboard_box), "front: stock keyboard")
	_check(await OracleBot.new(player).stock_one(mouse_box), "front: stock mouse")
	player.global_position = Vector3(-3.0, 0.1, -2.0)
	var f_base: Array = [s.get_money(), s.get_lost_count()]
	var f_first: Customer = s.spawn_customer("hero_keyboard")
	var f_second: Customer = s.spawn_customer("hero_mouse")
	if f_first != null and f_second != null:
		_check(await _wait_for([f_first, f_second], &"WAITING"), "front: both waiting")
		var f_queue: Array[Customer] = till.get_queue_customers()
		if f_queue.size() == 2:
			var f_expiring: Customer = f_queue[0]
			var f_next: Customer = f_queue[1]
			f_expiring.set_patience(0.5)
			f_next.set_patience(20.0)
			_check(await _wait_for([f_expiring], &"LEAVING"), "front: expires, leaves")
			_check(is_equal_approx(s.get_money(), f_base[0]), "front: no money")
			_check(s.get_lost_count() == int(f_base[1]) + 1, "front: one lost")
			_check(till.get_waiting_customer() == f_next, "front: next is front")
			var fp: String = _prompt_for(f_next.get_total())
			_check(till.get_prompt_text() == fp, "front: prompt to next")
			_check(await _wait_for([f_next], &"WAITING"), "front: next advances")
			till.interact()
			_check(await _wait_for([f_expiring, f_next], &"", true), "front: both freed")
	_empty_shelves([keyboard_shelf, mouse_shelf])
	_check(await OracleBot.new(player).stock_shelf(keyboard_box, 2) == 2, "rear: stock keyboards")
	_check(await OracleBot.new(player).stock_one(mouse_box), "rear: stock mouse")
	player.global_position = Vector3(-3.0, 0.1, -2.0)
	var r_base: Array = [s.get_money(), s.get_lost_count()]
	var r_first: Customer = s.spawn_customer("hero_keyboard")
	var r_second: Customer = s.spawn_customer("hero_mouse")
	var r_third: Customer = s.spawn_customer("hero_keyboard")
	if r_first != null and r_second != null and r_third != null:
		_check(await _wait_for([r_first, r_second, r_third], &"WAITING"), "rear: all waiting")
		var r_queue: Array[Customer] = till.get_queue_customers()
		if r_queue.size() == 3:
			var r_front: Customer = r_queue[0]
			var r_expiring: Customer = r_queue[1]
			var r_last: Customer = r_queue[2]
			r_front.set_patience(20.0)
			r_expiring.set_patience(0.5)
			r_last.set_patience(20.0)
			_check(await _wait_for([r_expiring], &"LEAVING"), "rear: expires, leaves")
			_check(is_equal_approx(s.get_money(), r_base[0]), "rear: no money")
			_check(s.get_lost_count() == int(r_base[1]) + 1, "rear: one lost")
			if is_instance_valid(r_expiring):
				_check(not till.customer_gave_up(r_expiring), "rear: duplicate gave_up false")
			_check(till.get_waiting_customer() == r_front, "rear: front unchanged")
			var rp: String = _prompt_for(r_front.get_total())
			_check(till.get_prompt_text() == rp, "rear: prompt unchanged")
			_check(await _wait_for([r_last], &"WAITING"), "rear: last closes ranks")
			_check(await _wait_for([r_expiring], &"", true), "rear: expiring freed")
	_finish()


func _empty_shelves(shelves: Array[Shelf]) -> void:
	for shelf: Shelf in shelves:
		for bay_index: int in shelf.get_bay_count():
			shelf.set_stock(bay_index, 0)


func _ready(customer: Variant, wanted: StringName, wait_freed: bool) -> bool:
	if wait_freed:
		return not is_instance_valid(customer)
	return is_instance_valid(customer) and (customer as Customer).get_state() == wanted


func _wait_for(customers: Array[Customer], wanted: StringName, wait_freed: bool = false) -> bool:
	for _attempt: int in range(600):
		if customers.all(func(v: Variant) -> bool: return _ready(v, wanted, wait_freed)):
			return true
		await physics_frame
	return false


func _prompt_for(total: float) -> String:
	return "Accept payment - $%.2f" % total


func _finish() -> void:
	print("checks: %d, failures: %d" % [_checks, _failures.size()])
	if _failures.is_empty():
		print("ALL TESTS PASSED")
		quit(0)
	else:
		printerr("TESTS FAILED: " + ", ".join(_failures))
		quit(1)
