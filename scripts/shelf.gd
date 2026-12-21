class_name Shelf
extends Interactable

## 3-bay hero shelf (scenes/shelf.tscn), rooted at Interactable.
##
## Stocking is data-driven: `product_id` is looked up in the catalog
## (scripts/catalog.gd, data/catalog.json). The display model for each
## stocked bay is built from the entry's `kind` ("keyboard" or "mouse")
## and geometry only - cost, tier and signature feature live in the
## catalog, never here. Each bay displays one hero unit while its stock
## is greater than zero and is empty when its stock is zero.
##
## Stock API for follow-up tickets (see docs/interact-api.md):
## - `stock_counts` is per-bay; when left empty in the scene it is
##   initialised from the entry's `initial_stock_per_bay`.
## - `get_stock(bay_index)` / `get_total_stock()` read stock.
## - `set_stock(bay_index, count)` clamps to [0, bay_capacity] and
##   refreshes the bay display. `take_one(bay_index)` decrements one
##   stocked bay (returns false when empty); `restock(bay_index,
##   amount)` adds units up to capacity and returns the new count.
## `interact()` currently only emits the inherited `interacted`
## signal and does NOT mutate stock; purchase handling belongs to the
## follow-up ticket that owns payment.

const BAY_COUNT: int = 3
const BAY_NAMES: Array[String] = ["Bay1", "Bay2", "Bay3"]
const KEYBOARD_PLATE_SIZE: Vector3 = Vector3(0.44, 0.025, 0.16)
const KEY_ROWS: int = 5
const KEY_COLS: int = 12
const KEY_PITCH: Vector2 = Vector2(0.036, 0.03)
const KEY_SIZE: Vector3 = Vector3(0.032, 0.012, 0.028)
const MOUSE_BODY_SCALE: Vector3 = Vector3(0.07, 0.022, 0.11)
const CABLE_RADIUS: float = 0.006
const CABLE_POINTS: Array[Vector3] = [
	Vector3(0.15, 0.02, -0.08),
	Vector3(0.16, 0.015, -0.14),
	Vector3(0.14, 0.01, -0.20),
	Vector3(0.12, 0.02, -0.25),
	Vector3(0.10, 0.05, -0.28),
	Vector3(0.08, 0.09, -0.29),
	Vector3(0.06, 0.13, -0.29),
]

@export var product_id: String = ""
@export var stock_counts: Array[int] = []
@export var bay_capacity: int = 3

var catalog: Catalog = Catalog.new()

var _stock: Array[int] = []


func _ready() -> void:
	super._ready()
	catalog = Catalog.load_default()
	_stock = _initial_stock()
	_update_prompt()
	for index: int in BAY_COUNT:
		_refresh_bay(index)


func get_bay_count() -> int:
	return BAY_COUNT


func get_bay(bay_index: int) -> Node3D:
	if bay_index < 0 or bay_index >= BAY_COUNT:
		return null
	return get_node_or_null(BAY_NAMES[bay_index]) as Node3D


func get_stock(bay_index: int) -> int:
	if bay_index < 0 or bay_index >= _stock.size():
		return -1
	return _stock[bay_index]


func get_total_stock() -> int:
	var total: int = 0
	for count: int in _stock:
		total += count
	return total


func set_stock(bay_index: int, count: int) -> void:
	if bay_index < 0 or bay_index >= _stock.size():
		return
	_stock[bay_index] = clampi(count, 0, maxi(bay_capacity, 0))
	_refresh_bay(bay_index)


func take_one(bay_index: int) -> bool:
	if get_stock(bay_index) <= 0:
		return false
	_stock[bay_index] -= 1
	_refresh_bay(bay_index)
	return true


func take_one_from_first_stocked() -> bool:
	for index: int in _stock.size():
		if _stock[index] > 0:
			return take_one(index)
	return false


func restock(bay_index: int, amount: int) -> int:
	if amount <= 0 or bay_index < 0 or bay_index >= _stock.size():
		return get_stock(bay_index)
	set_stock(bay_index, _stock[bay_index] + amount)
	return _stock[bay_index]


func get_entry() -> Dictionary:
	return catalog.get_entry(product_id)


func interact() -> void:
	super.interact()


func _initial_stock() -> Array[int]:
	var counts: Array[int] = []
	for index: int in BAY_COUNT:
		var count: int = 0
		if not stock_counts.is_empty():
			count = stock_counts[index] if index < stock_counts.size() else 0
		elif catalog.is_valid(product_id):
			count = catalog.get_initial_stock_per_bay(product_id)
		counts.append(clampi(count, 0, maxi(bay_capacity, 0)))
	return counts


func _update_prompt() -> void:
	if product_id.is_empty():
		prompt_text = ""
	elif catalog.is_valid(product_id):
		prompt_text = (
			"%s - $%.2f (%s tier)"
			% [
				catalog.get_name(product_id),
				catalog.get_cost(product_id),
				catalog.get_tier(product_id),
			]
		)
	else:
		prompt_text = "Unknown product"


func _refresh_bay(bay_index: int) -> void:
	var bay: Node3D = get_bay(bay_index)
	if bay == null:
		return
	var products: Node3D = bay.get_node_or_null("Products") as Node3D
	if products == null:
		return
	for child: Node in products.get_children():
		products.remove_child(child)
		child.free()
	if bay_index >= _stock.size() or _stock[bay_index] <= 0:
		return
	if not catalog.is_valid(product_id):
		return
	match catalog.get_kind(product_id):
		"keyboard":
			var keyboard: Node3D = _build_keyboard()
			keyboard.position = Vector3(0.0, 0.0125, 0.0)
			products.add_child(keyboard)
		"mouse":
			var mouse: Node3D = _build_mouse()
			mouse.position = Vector3(0.0, MOUSE_BODY_SCALE.y, 0.0)
			products.add_child(mouse)


func _build_keyboard() -> Node3D:
	var keyboard: Node3D = Node3D.new()
	keyboard.name = "HeroKeyboard"
	var plate_mat: StandardMaterial3D = _make_material(Color(0.12, 0.12, 0.14), 0.55)
	_make_box("Base", KEYBOARD_PLATE_SIZE, plate_mat, Vector3.ZERO, keyboard)
	var key_grid: Node3D = Node3D.new()
	key_grid.name = "KeyGrid"
	keyboard.add_child(key_grid)
	var key_mat_a: StandardMaterial3D = _make_material(Color(0.78, 0.78, 0.8), 0.7)
	var key_mat_b: StandardMaterial3D = _make_material(Color(0.66, 0.66, 0.7), 0.7)
	var key_mesh: BoxMesh = BoxMesh.new()
	key_mesh.size = KEY_SIZE
	var space_mesh: BoxMesh = BoxMesh.new()
	space_mesh.size = Vector3(0.2, KEY_SIZE.y, KEY_SIZE.z)
	var offset: Vector2 = Vector2(
		-(KEY_COLS - 1) * KEY_PITCH.x * 0.5, -(KEY_ROWS - 1) * KEY_PITCH.y * 0.5
	)
	for row: int in KEY_ROWS:
		for col: int in KEY_COLS:
			var key_pos: Vector3 = Vector3(
				offset.x + col * KEY_PITCH.x,
				KEYBOARD_PLATE_SIZE.y + KEY_SIZE.y * 0.5,
				offset.y + row * KEY_PITCH.y
			)
			if row == KEY_ROWS - 1 and col == 3:
				var spacebar: MeshInstance3D = MeshInstance3D.new()
				spacebar.name = "Spacebar"
				spacebar.mesh = space_mesh
				spacebar.material_override = key_mat_a
				spacebar.position = key_pos + Vector3(KEY_PITCH.x * 2.5, 0.0, 0.0)
				key_grid.add_child(spacebar)
			elif row == KEY_ROWS - 1 and col > 3 and col < 9:
				continue
			else:
				var key: MeshInstance3D = MeshInstance3D.new()
				key.name = "Key%d_%d" % [row, col]
				key.mesh = key_mesh
				key.material_override = key_mat_a if (row + col) % 2 == 0 else key_mat_b
				key.position = key_pos
				key_grid.add_child(key)
	var cable: Node3D = _build_cable()
	keyboard.add_child(cable)
	return keyboard


func _build_cable() -> Node3D:
	var cable: Node3D = Node3D.new()
	cable.name = "Cable"
	var cable_mat: StandardMaterial3D = _make_material(Color(0.05, 0.05, 0.06), 0.8)
	for i: int in CABLE_POINTS.size() - 1:
		var start: Vector3 = CABLE_POINTS[i]
		var end: Vector3 = CABLE_POINTS[i + 1]
		var direction: Vector3 = end - start
		var segment: MeshInstance3D = MeshInstance3D.new()
		segment.name = "CableSegment%d" % i
		var mesh: CylinderMesh = CylinderMesh.new()
		mesh.top_radius = CABLE_RADIUS
		mesh.bottom_radius = CABLE_RADIUS
		mesh.height = direction.length()
		segment.mesh = mesh
		segment.material_override = cable_mat
		var basis: Basis = (
			Basis(Vector3(1.0, 0.0, 0.0), PI * 0.5) * Basis.looking_at(direction.normalized())
		)
		segment.transform = Transform3D(basis, (start + end) * 0.5)
		cable.add_child(segment)
	return cable


func _build_mouse() -> Node3D:
	var mouse: Node3D = Node3D.new()
	mouse.name = "HeroMouse"
	var body: MeshInstance3D = MeshInstance3D.new()
	body.name = "Body"
	var sphere: SphereMesh = SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1.0
	sphere.radial_segments = 24
	sphere.rings = 12
	body.mesh = sphere
	body.material_override = _make_material(Color(0.85, 0.85, 0.88), 0.4)
	body.scale = MOUSE_BODY_SCALE
	mouse.add_child(body)
	var wheel: MeshInstance3D = MeshInstance3D.new()
	wheel.name = "ScrollWheel"
	var wheel_mesh: CylinderMesh = CylinderMesh.new()
	wheel_mesh.top_radius = 0.008
	wheel_mesh.bottom_radius = 0.008
	wheel_mesh.height = 0.022
	wheel.mesh = wheel_mesh
	wheel.material_override = _make_material(Color(0.05, 0.05, 0.06), 0.5)
	wheel.rotation = Vector3(0.0, 0.0, PI * 0.5)
	wheel.position = Vector3(0.0, 0.018, -0.015)
	mouse.add_child(wheel)
	return mouse


func _make_box(
	node_name: String, size: Vector3, material: StandardMaterial3D, position: Vector3, parent: Node
) -> MeshInstance3D:
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.name = node_name
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	instance.mesh = mesh
	instance.material_override = material
	instance.position = position
	parent.add_child(instance)
	return instance


func _make_material(color: Color, roughness: float) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	return material
