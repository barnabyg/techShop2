class_name Shop
extends Node3D

## Root of the empty shop. Room dimensions are the source of truth for
## issue #1; the geometry in scenes/shop.tscn is built to match them
## exactly (9 m along X, 6 m along Z, 3 m ceiling height).

const ROOM_WIDTH_X: float = 9.0
const ROOM_DEPTH_Z: float = 6.0
const ROOM_HEIGHT: float = 3.0
const WALL_THICKNESS: float = 0.2
const CUSTOMER_SCENE_PATH: String = "res://scenes/customer.tscn"
const CUSTOMER_SPAWN_POSITION: Vector3 = Vector3(0.0, 0.1, -2.4)

var money: float = 0.0


func _ready() -> void:
	if OS.get_cmdline_user_args().has("--spawn-customer"):
		call_deferred("_spawn_manual_customer")


func get_money() -> float:
	return money


func add_money(amount: float) -> void:
	money += amount


## Instantiates a customer for `product_id`, aiming it at the shelf
## carrying that product and at the Till, and starts its journey.
## Returns null when the scene or a matching shelf is missing.
func spawn_customer(product_id: String) -> Customer:
	var packed: PackedScene = load(CUSTOMER_SCENE_PATH) as PackedScene
	if packed == null:
		return null
	var shelf: Shelf = _find_shelf_by_product(product_id)
	if shelf == null:
		return null
	var customer: Customer = packed.instantiate() as Customer
	if customer == null:
		return null
	customer.product_id = product_id
	customer.target_shelf = shelf
	customer.target_till = get_node_or_null("Till") as Till
	customer.position = CUSTOMER_SPAWN_POSITION
	add_child(customer)
	customer.start_journey()
	return customer


func _spawn_manual_customer() -> void:
	for child: Node in get_children():
		if child is Shelf and not (child as Shelf).product_id.is_empty():
			spawn_customer((child as Shelf).product_id)
			return


func _find_shelf_by_product(product_id: String) -> Shelf:
	for child: Node in get_children():
		if child is Shelf and (child as Shelf).product_id == product_id:
			return child as Shelf
	return null
