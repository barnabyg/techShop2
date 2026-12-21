class_name OracleBot
extends RefCounted

## Drives the real player path to stock shelves: position and aim the
## Player, call update_focus(), verify the stock box is focused, then
## call Player.try_interact(). No direct Shelf.restock() calls - stock
## changes only through StockBox.interact(), exactly as for a human.

var _player: Player


func _init(p_player: Player) -> void:
	_player = p_player


func get_player() -> Player:
	return _player


## Teleports the player to the stock box's approach position, aims at
## it, and returns true only when the box becomes the focused
## interactable.
func aim_at(stock_box: StockBox) -> bool:
	_player.global_position = stock_box.get_approach_position()
	_player.rotation = Vector3(0.0, stock_box.get_approach_yaw(), 0.0)
	_player.head.rotation = Vector3.ZERO
	await _player.get_tree().physics_frame
	_player.update_focus()
	return _player.get_focused_interactable() == stock_box


## Stocks one unit through the player path. Returns true only when the
## interact succeeded and the target shelf's total stock rose by one.
func stock_one(stock_box: StockBox) -> bool:
	if not await aim_at(stock_box):
		return false
	var shelf: Shelf = stock_box.get_target_shelf()
	if shelf == null:
		return false
	var before: int = shelf.get_total_stock()
	if not _player.try_interact():
		return false
	await _player.get_tree().process_frame
	await _player.get_tree().physics_frame
	return shelf.get_total_stock() == before + 1


## Attempts `count` stockings through the player path and returns how
## many actually increased stock (full shelves stop increasing).
func stock_shelf(stock_box: StockBox, count: int) -> int:
	var stocked: int = 0
	for _attempt: int in maxi(count, 0):
		if await stock_one(stock_box):
			stocked += 1
	return stocked
