class_name ScenarioRunner
extends RefCounted

## Seeded scenario runner for the stocking leg.
##
## Empties every Shelf in the shop, then uses an OracleBot on the real
## player path to stock each StockBox a number of times chosen by a
## RandomNumberGenerator seeded with the caller's seed. The same seed
## always produces the same action log and final stock counts.
## Returns a Dictionary with keys "seed" (int), "log" (Array[String])
## and "final_stock" (Dictionary: shelf name -> Array[int] per bay).

var _player: Player
var _shop: Node


func _init(p_player: Player, p_shop: Node) -> void:
	_player = p_player
	_shop = p_shop


func get_stock_boxes() -> Array[StockBox]:
	var boxes: Array[StockBox] = []
	for child: Node in _shop.get_children():
		if child is StockBox:
			boxes.append(child as StockBox)
	boxes.sort_custom(func(a: StockBox, b: StockBox) -> bool: return a.name < b.name)
	return boxes


func get_shelves() -> Array[Shelf]:
	var shelves: Array[Shelf] = []
	for child: Node in _shop.get_children():
		if child is Shelf:
			shelves.append(child as Shelf)
	shelves.sort_custom(func(a: Shelf, b: Shelf) -> bool: return a.name < b.name)
	return shelves


func run(seed_value: int) -> Dictionary:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value
	var bot: OracleBot = OracleBot.new(_player)
	var log: Array[String] = []
	for shelf: Shelf in get_shelves():
		for bay_index: int in shelf.get_bay_count():
			shelf.set_stock(bay_index, 0)
			log.append("empty %s bay %d" % [shelf.name, bay_index])
	for stock_box: StockBox in get_stock_boxes():
		var shelf: Shelf = stock_box.get_target_shelf()
		if shelf == null:
			log.append("skip %s: no target shelf" % stock_box.name)
			continue
		var attempts: int = rng.randi_range(2, 5)
		for attempt: int in attempts:
			var before: int = shelf.get_total_stock()
			var ok: bool = await bot.stock_one(stock_box)
			(
				log
				. append(
					(
						"stock %s attempt %d: %s total %d -> %d"
						% [
							stock_box.name,
							attempt,
							"ok" if ok else "no-change",
							before,
							shelf.get_total_stock(),
						]
					)
				)
			)
	var final_stock: Dictionary = {}
	for shelf: Shelf in get_shelves():
		var counts: Array[int] = []
		for bay_index: int in shelf.get_bay_count():
			counts.append(shelf.get_stock(bay_index))
		final_stock[shelf.name] = counts
	return {"seed": seed_value, "log": log, "final_stock": final_stock}
