class_name Till
extends Interactable

## Till counter (scenes/till.tscn). One-click payment only: when a
## customer is waiting at the front of the queue, the prompt shows
## that customer's total and interact() plays the register ding, adds
## the total to the Shop's money, sends that customer leaving, and
## advances the next waiting customer to the front. With no waiting
## customer, interact() does nothing but emit the inherited signal.
## No scanning and no change calculation exist.
##
## Queue (issue #12): `_queue` is an ordered Array of Dictionaries
## {customer: Customer, total: float, arrived: bool}. A customer
## reserves a spot when its pick succeeds (reserve_queue_spot),
## then registers on arrival (register_arrival). Only the front
## entry sets the prompt, and only once it has arrived; interact()
## pays the front only. Spots are 0.8 m north of the till, then
## 0.8 m further north per rear spot.
##
## Patience (issue #14): a WAITING customer that runs out of
## patience calls customer_gave_up() (via Customer._give_up) and
## leaves unpaid - no ding, no money. customer_gave_up() removes
## the entry, records a lost customer on the Shop, advances the
## next arrived customer to the front when the front gave up, and
## closes the ranks when a rear customer gave up.
##
## Shop wiring: `shop` is resolved in _ready() from the parent when
## the parent is the Shop root (the scenes/shop.tscn layout), and
## re-resolved lazily in interact() if it is still unset, so the
## till works whether it is instanced under Shop or added later
## with `shop` assigned by hand.

const DING_FREQUENCY: float = 1567.981
const DING_DURATION: float = 0.35
const DING_MIX_RATE: int = 22050
const QUEUE_SPACING: float = 0.8

var shop: Shop = null

var _queue: Array[Dictionary] = []
var _ding_player: AudioStreamPlayer3D = null


func _ready() -> void:
	super._ready()
	prompt_text = ""
	_resolve_shop()
	_ding_player = get_node_or_null("DingPlayer") as AudioStreamPlayer3D
	if _ding_player != null and _ding_player.stream == null:
		_ding_player.stream = _make_ding_stream()


## Reserves a queue spot for `customer` (called when its pick
## succeeds) and returns the spot index (0 = front). The entry is
## not `arrived` yet, so the prompt does not change until
## register_arrival(). Re-reserving an already-queued customer
## returns its existing index.
func reserve_queue_spot(customer: Customer, total: float) -> int:
	var existing: int = _queue_index_of(customer)
	if existing >= 0:
		return existing
	_queue.append({"customer": customer, "total": total, "arrived": false})
	return _queue.size() - 1


## Marks `customer` as arrived at its queue spot and refreshes the
## prompt. A customer not yet queued is enqueued as arrived.
func register_arrival(customer: Customer) -> void:
	var index: int = _queue_index_of(customer)
	if index >= 0:
		_queue[index]["arrived"] = true
	else:
		_queue.append({"customer": customer, "total": 0.0, "arrived": true})
	_refresh_prompt()


## Compatibility shim for the pre-queue single-waiter API: enqueues
## `customer` as arrived (updating its total if already queued) and
## refreshes the prompt. New code should use reserve_queue_spot()
## followed by register_arrival().
func set_waiting_customer(customer: Customer, total: float) -> void:
	var index: int = _queue_index_of(customer)
	if index >= 0:
		_queue[index]["total"] = total
		_queue[index]["arrived"] = true
	else:
		_queue.append({"customer": customer, "total": total, "arrived": true})
	_refresh_prompt()


func clear_waiting() -> void:
	_queue.clear()
	prompt_text = ""


## Removes `customer` from the queue because it gave up waiting
## (issue #14). Returns true only when the customer was queued and
## removed; a duplicate call for an already-removed or paid customer
## returns false and counts nothing, so a customer is never
## double-counted. No ding is played and no money is added here:
## the caller (Customer._give_up) starts the normal leaving walk.
## When the front customer gave up, the next arrived customer is
## advanced physically to the front spot and the prompt refreshes
## to its total; when a rear customer gave up, the front customer
## and prompt stay unchanged and the remaining customers behind the
## removed spot close ranks to their new spots.
func customer_gave_up(customer: Customer) -> bool:
	_resolve_shop()
	_prune_invalid()
	var index: int = _queue_index_of(customer)
	if index < 0:
		return false
	var was_front: bool = index == 0
	_queue.remove_at(index)
	if shop != null:
		shop.record_lost_customer()
	if was_front:
		_advance_new_front()
	else:
		_close_ranks(index)
		_refresh_prompt()
	return true


## Alias for customer_gave_up() - the same removal, counting and
## queue-advance behaviour.
func remove_from_queue(customer: Customer) -> bool:
	return customer_gave_up(customer)


## The front customer, or null when the queue is empty or the front
## customer has not arrived yet.
func get_waiting_customer() -> Customer:
	if _queue.is_empty() or not bool(_queue[0].get("arrived", false)):
		return null
	var customer: Variant = _queue[0].get("customer")
	if customer is Customer and is_instance_valid(customer):
		return customer as Customer
	return null


## The front customer's total, or 0.0 when no customer is waiting.
func get_waiting_total() -> float:
	if get_waiting_customer() == null:
		return 0.0
	return float(_queue[0].get("total", 0.0))


## Number of queued customers, including spots reserved by
## customers still walking to the till.
func get_queue_size() -> int:
	return _queue.size()


## Queued customers in queue order (front first), skipping freed
## instances.
func get_queue_customers() -> Array[Customer]:
	var customers: Array[Customer] = []
	for entry: Dictionary in _queue:
		var customer: Variant = entry.get("customer")
		if customer is Customer and is_instance_valid(customer):
			customers.append(customer as Customer)
	return customers


func is_in_queue(customer: Customer) -> bool:
	return _queue_index_of(customer) >= 0


## Queue index of `customer` (0 = front), or -1 when not queued.
func get_queue_index(customer: Customer) -> int:
	return _queue_index_of(customer)


## Queue spot for `index`: 0.8 m north of the till for the front,
## 0.8 m further north per successive rear spot. Negative indices
## clamp to the front spot.
func get_queue_position_for_index(index: int) -> Vector3:
	var spot: int = maxi(index, 0)
	return Vector3(global_position.x, 0.1, global_position.z - QUEUE_SPACING * float(spot + 1))


## Queue spot directly in front of the till (0.8 m north of it).
func get_queue_position() -> Vector3:
	return get_queue_position_for_index(0)


## Where a player should stand to face this till: 1.4 m north of it,
## facing south (+Z, yaw PI).
func get_approach_position(distance: float = 1.4) -> Vector3:
	return Vector3(global_position.x, 0.1, global_position.z - distance)


func get_approach_yaw() -> float:
	return PI


func interact() -> void:
	_resolve_shop()
	_prune_invalid()
	if _queue.is_empty() or not bool(_queue[0].get("arrived", false)):
		super.interact()
		return
	var total: float = float(_queue[0].get("total", 0.0))
	var customer: Variant = _queue[0].get("customer")
	if not (customer is Customer) or not is_instance_valid(customer) or total <= 0.0:
		super.interact()
		return
	_queue.pop_front()
	_play_ding()
	if shop != null:
		shop.add_money(total)
		shop.record_served_customer()
	(customer as Customer).begin_leaving()
	_advance_new_front()
	super.interact()


func _resolve_shop() -> void:
	if shop == null and get_parent() is Shop:
		shop = get_parent() as Shop


func _play_ding() -> void:
	if _ding_player != null:
		_ding_player.play()


## Sends the new front customer, when already waiting at a rear
## spot, physically to the front spot, and refreshes the prompt.
func _advance_new_front() -> void:
	if not _queue.is_empty() and bool(_queue[0].get("arrived", false)):
		var customer: Variant = _queue[0].get("customer")
		if customer is Customer and is_instance_valid(customer):
			(customer as Customer).advance_to_front()
	_refresh_prompt()


## Moves every customer from `removed_index` onward (they shifted
## down one spot when the entry ahead of them was removed) to the
## queue spot now matching their new index.
func _close_ranks(removed_index: int) -> void:
	for index: int in range(removed_index, _queue.size()):
		var customer: Variant = _queue[index].get("customer")
		if customer is Customer and is_instance_valid(customer):
			(customer as Customer).set_queue_spot(index, get_queue_position_for_index(index))


func _refresh_prompt() -> void:
	if _queue.is_empty() or not bool(_queue[0].get("arrived", false)):
		prompt_text = ""
		return
	var total: float = float(_queue[0].get("total", 0.0))
	if total <= 0.0:
		prompt_text = ""
		return
	prompt_text = "Accept payment - $%.2f" % total


func _queue_index_of(customer: Customer) -> int:
	for index: int in _queue.size():
		if _queue[index].get("customer") == customer:
			return index
	return -1


func _prune_invalid() -> void:
	for index: int in range(_queue.size() - 1, -1, -1):
		var customer: Variant = _queue[index].get("customer")
		if not (customer is Customer) or not is_instance_valid(customer):
			_queue.remove_at(index)


func _make_ding_stream() -> AudioStreamWAV:
	var stream: AudioStreamWAV = AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = DING_MIX_RATE
	stream.stereo = false
	var sample_count: int = int(DING_DURATION * float(DING_MIX_RATE))
	var data: PackedByteArray = PackedByteArray()
	data.resize(sample_count * 2)
	for i: int in sample_count:
		var t: float = float(i) / float(DING_MIX_RATE)
		var envelope: float = exp(-6.0 * t)
		var sample: float = sin(TAU * DING_FREQUENCY * t) * envelope * 0.6
		var value: int = int(clampf(sample, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, value)
	stream.data = data
	return stream
