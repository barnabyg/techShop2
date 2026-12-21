class_name ArrivalSchedule
extends RefCounted

## Pure, deterministic customer-arrival schedule for issue #13.
##
## `generate()` turns a seed and the list of product_ids whose shelves
## currently have stock into an arrival list. Each arrival is a
## Dictionary with keys "delay" (float seconds since the previous
## arrival, or since day start for the first) and "product_id"
## (String). Product selection only ever picks from the supplied
## stocked list, and the list is sorted before picking so generation
## depends only on the seed and the stocked set, not on scene child
## order. The same seed and stocked set always produce the identical
## list; a different seed produces a different list (delays are
## continuous, so the lists differ in practice as well as in the
## product picks). No scene, stock, or engine state is touched here:
## callers decide which shelves are stocked at generation time and
## re-check stock when an arrival actually fires.

const ARRIVAL_COUNT: int = 10
const MIN_DELAY_SECONDS: float = 1.0
const MAX_DELAY_SECONDS: float = 3.0


static func generate(
	seed_value: int, stocked_product_ids: Array[String], arrival_count: int = ARRIVAL_COUNT
) -> Array[Dictionary]:
	var arrivals: Array[Dictionary] = []
	if stocked_product_ids.is_empty() or arrival_count <= 0:
		return arrivals
	var stocked: Array[String] = stocked_product_ids.duplicate()
	stocked.sort()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value
	for _index: int in arrival_count:
		var delay: float = rng.randf_range(MIN_DELAY_SECONDS, MAX_DELAY_SECONDS)
		var product_id: String = stocked[rng.randi_range(0, stocked.size() - 1)]
		arrivals.append({"delay": delay, "product_id": product_id})
	return arrivals
