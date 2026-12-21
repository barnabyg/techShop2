class_name Catalog
extends RefCounted

## Data-driven product catalog loaded from res://data/catalog.json.
##
## The JSON file is keyed by product_id; each entry must contain:
##   product_id: String (must equal its key)
##   name: String
##   cost: float (greater than 0)
##   tier: String (e.g. "hero")
##   signature_feature: String (the feature that identifies the product
##       at a glance, without a label)
##   kind: String ("keyboard" or "mouse"; selects the display model)
##   initial_stock_per_bay: int (optional, defaults to
##       DEFAULT_INITIAL_STOCK_PER_BAY)
## This loader defines the schema only; product data lives in the JSON
## file and is never hard-coded in scenes or scripts.

const CATALOG_PATH: String = "res://data/catalog.json"
const DEFAULT_INITIAL_STOCK_PER_BAY: int = 1
const VALID_KINDS: Array[String] = ["keyboard", "mouse"]

var entries: Dictionary = {}


func _init(data: Dictionary = {}) -> void:
	entries = data


static func load_default() -> Catalog:
	return load_from(CATALOG_PATH)


static func load_from(path: String) -> Catalog:
	if not FileAccess.file_exists(path):
		return Catalog.new()
	var text: String = FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		return Catalog.new()
	return Catalog.new(parsed as Dictionary)


func has_product(product_id: String) -> bool:
	return entries.has(product_id)


func get_entry(product_id: String) -> Dictionary:
	var entry: Variant = entries.get(product_id, {})
	if entry is Dictionary:
		return entry as Dictionary
	return {}


func get_all_ids() -> Array[String]:
	var ids: Array[String] = []
	for key: Variant in entries.keys():
		if key is String:
			ids.append(key as String)
	ids.sort()
	return ids


func is_valid_entry(product_id: String, entry: Dictionary) -> bool:
	var cost: Variant = entry.get("cost", -1.0)
	return (
		String(entry.get("product_id", "")) == product_id
		and not String(entry.get("name", "")).is_empty()
		and (cost is float or cost is int)
		and float(cost) > 0.0
		and not String(entry.get("tier", "")).is_empty()
		and not String(entry.get("signature_feature", "")).is_empty()
		and VALID_KINDS.has(String(entry.get("kind", "")))
	)


func is_valid(product_id: String) -> bool:
	if not has_product(product_id):
		return false
	return is_valid_entry(product_id, get_entry(product_id))


func get_name(product_id: String) -> String:
	return String(get_entry(product_id).get("name", ""))


func get_cost(product_id: String) -> float:
	return float(get_entry(product_id).get("cost", 0.0))


func get_tier(product_id: String) -> String:
	return String(get_entry(product_id).get("tier", ""))


func get_signature_feature(product_id: String) -> String:
	return String(get_entry(product_id).get("signature_feature", ""))


func get_kind(product_id: String) -> String:
	return String(get_entry(product_id).get("kind", ""))


func get_initial_stock_per_bay(product_id: String) -> int:
	var value: Variant = get_entry(product_id).get(
		"initial_stock_per_bay", DEFAULT_INITIAL_STOCK_PER_BAY
	)
	if value is int:
		return maxi(int(value), 0)
	if value is float:
		return maxi(int(value), 0)
	return DEFAULT_INITIAL_STOCK_PER_BAY
