class_name StockBox
extends Interactable

## Stock box for one hero shelf (scenes/stock_box.tscn).
##
## One stock box per shelf, placed beside (not in front of) the shelf so
## the player's interact ray can reach it without the shelf occluding it.
## The target shelf is unambiguous: an exported NodePath to a Shelf.
## Interacting stocks one unit into the first bay below capacity via
## Shelf.restock(); the bay display refreshes through the shelf, so an
## empty bay shows nothing and a stocked bay shows its hero unit.
## Shelf.interact() stays read-only - the stock box is the actor.

@export var target_shelf: NodePath = NodePath("")
@export var product_id: String = ""

var catalog: Catalog = Catalog.new()


func _ready() -> void:
	super._ready()
	catalog = Catalog.load_default()
	_update_prompt()


func get_target_shelf() -> Shelf:
	if target_shelf.is_empty():
		return null
	var target: Node = get_node_or_null(target_shelf)
	if target is Shelf:
		return target as Shelf
	return null


func get_product_id() -> String:
	var shelf: Shelf = get_target_shelf()
	if shelf != null and not shelf.product_id.is_empty():
		return shelf.product_id
	return product_id


## Stocks one unit into the first bay below capacity. Returns false when
## there is no valid target shelf or every bay is already full.
func stock_one() -> bool:
	var shelf: Shelf = get_target_shelf()
	if shelf == null:
		return false
	for bay_index: int in shelf.get_bay_count():
		if shelf.get_stock(bay_index) < shelf.bay_capacity:
			shelf.restock(bay_index, 1)
			return true
	return false


func interact() -> void:
	stock_one()
	super.interact()


## Where a player should stand to face this box: 1.4 m toward the room
## centre along X (east of a west-side box, west of an east-side box).
func get_approach_position(distance: float = 1.4) -> Vector3:
	var offset_x: float = distance if global_position.x <= 0.0 else -distance
	return Vector3(global_position.x + offset_x, 0.1, global_position.z)


func get_approach_yaw() -> float:
	return PI * 0.5 if global_position.x <= 0.0 else -PI * 0.5


func _update_prompt() -> void:
	var id: String = get_product_id()
	if id.is_empty() or not catalog.is_valid(id):
		prompt_text = ""
	else:
		prompt_text = "Stock " + catalog.get_name(id)
