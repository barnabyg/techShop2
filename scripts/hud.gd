class_name HUD
extends CanvasLayer

## Crosshair, E-interact prompt, money/stock/served-lost status
## (issue #15), and the hidden end-of-day summary.
##
## The status polls the bound Shop in _process() (refresh() can be
## called directly by tests); it reads money via Shop.get_money(),
## per-shelf totals via Shelf.get_total_stock(), and served/lost
## via Shop.get_served_count()/get_lost_count(). Product names
## come from Catalog, never hard-coded. The summary shows only
## when Shop.is_end_of_day_ready() (day complete, till queue
## empty, no Customer children remain); Shop handles the R
## restart when it is showing.

var _shop: Shop = null
var _catalog: Catalog = null

@onready var crosshair: Label = $Crosshair
@onready var prompt: Label = $Prompt
@onready var status: Label = $Status
@onready var summary: Label = $Summary


func _ready() -> void:
	crosshair.visible = true
	prompt.visible = false
	status.visible = true
	summary.visible = false
	_catalog = Catalog.load_default()


func _process(_delta: float) -> void:
	refresh()


## Binds this HUD to `shop`; refresh() then polls it every frame.
## Shop._ready() calls this. set_shop() is an alias.
func bind_shop(shop: Shop) -> void:
	_shop = shop
	refresh()


func set_shop(shop: Shop) -> void:
	bind_shop(shop)


func get_shop() -> Shop:
	return _shop


## Rebuilds the status text from the bound Shop and shows or hides
## the end-of-day summary from Shop.is_end_of_day_ready(). Both
## are built from the same Shop state in one call, so the summary
## always matches the status at that moment.
func refresh() -> void:
	if status == null or summary == null:
		return
	if _shop == null or not is_instance_valid(_shop):
		status.text = ""
		summary.visible = false
		return
	if _catalog == null:
		_catalog = Catalog.load_default()
	status.text = _build_status_text()
	if _shop.is_end_of_day_ready():
		summary.text = _build_summary_text()
		summary.visible = true
	else:
		summary.visible = false


func get_status_text() -> String:
	return status.text if status != null else ""


func get_summary_text() -> String:
	return summary.text if summary != null else ""


func is_summary_visible() -> bool:
	return summary != null and summary.visible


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


func _build_status_text() -> String:
	var lines: Array[String] = ["Money: $%.2f" % _shop.get_money()]
	for child: Node in _shop.get_children():
		if child is Shelf and not (child as Shelf).product_id.is_empty():
			var shelf: Shelf = child as Shelf
			var display_name: String = (
				_catalog.get_name(shelf.product_id)
				if _catalog.is_valid(shelf.product_id)
				else shelf.product_id
			)
			lines.append("%s: %d" % [display_name, shelf.get_total_stock()])
	lines.append("Served: %d  Lost: %d" % [_shop.get_served_count(), _shop.get_lost_count()])
	return "\n".join(lines)


func _build_summary_text() -> String:
	return (
		"End of day\nMoney: $%.2f\nServed: %d\nLost: %d\nPress R to start a new day"
		% [_shop.get_money(), _shop.get_served_count(), _shop.get_lost_count()]
	)
