class_name Shop
extends Node3D

## Root of the empty shop. Room dimensions are the source of truth for
## issue #1; the geometry in scenes/shop.tscn is built to match them
## exactly (9 m along X, 6 m along Z, 3 m ceiling height).
##
## Seeded arrivals (issue #13): a normal (windowed) run auto-starts a
## day on _ready() using DEFAULT_SEED unless --seed=<int> overrides it
## (or the manual --spawn-customer path is used, which suppresses
## arrivals). start_day() generates the day's arrival schedule from
## the shelves stocked at that moment (see ArrivalSchedule) and
## _process() fires one arrival per frame once its delay elapses.
## Firing re-checks the target shelf: an arrival whose shelf has
## emptied since generation is skipped instead of spawning a customer
## doomed to leave; a customer that still finds the shelf empty at
## pick time (a stock race) leaves without queueing, as before.
## Headless runs do not auto-start (tests and the verify smoke test
## drive start_day() explicitly, or pass --seed= to force it), so
## headless checks stay deterministic and unpolluted.

const ROOM_WIDTH_X: float = 9.0
const ROOM_DEPTH_Z: float = 6.0
const ROOM_HEIGHT: float = 3.0
const WALL_THICKNESS: float = 0.2
const CUSTOMER_SCENE_PATH: String = "res://scenes/customer.tscn"
const CUSTOMER_SPAWN_POSITION: Vector3 = Vector3(0.0, 0.1, -2.4)
const DEFAULT_SEED: int = 12345

var money: float = 0.0
## Customers who gave up waiting at the till and left unpaid
## (issue #14). Incremented only via record_lost_customer(), called
## by Till.customer_gave_up(); read via get_lost_count().
var lost_customers: int = 0
## Customers paid at the till (issue #15). Incremented only via
## record_served_customer(), called by Till.interact(); read via
## get_served_count(). Mirrors the lost-counter pattern.
var served_customers: int = 0

var _arrivals: Array[Dictionary] = []
var _arrival_index: int = 0
var _arrival_timer: float = 0.0
var _day_active: bool = false
var _day_paused: bool = false
var _day_started: bool = false
var _current_seed: int = DEFAULT_SEED


func _ready() -> void:
	var player: Player = get_node_or_null("Player") as Player
	if player != null and player.hud != null:
		player.hud.bind_shop(self)
	if OS.get_cmdline_user_args().has("--spawn-customer"):
		call_deferred("_spawn_manual_customer")
		return
	var seed_argument: int = parse_seed_argument(OS.get_cmdline_user_args())
	if seed_argument >= 0 or DisplayServer.get_name() != "headless":
		start_day(seed_argument if seed_argument >= 0 else DEFAULT_SEED)


func _process(delta: float) -> void:
	advance_arrivals(delta)


## Pressing R while the end-of-day summary is showing starts a new
## day (issue #15). The summary is shown by the HUD when
## is_end_of_day_ready() is true, so this uses the same condition;
## R is ignored at every other time.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		if (
			key_event.pressed
			and not key_event.echo
			and (key_event.keycode == KEY_R or key_event.physical_keycode == KEY_R)
			and is_end_of_day_ready()
		):
			restart_day()


func get_money() -> float:
	return money


func add_money(amount: float) -> void:
	money += amount


## Parses `--seed=<int>` from user args (e.g. OS.get_cmdline_user_args()).
## Returns -1 when absent or not a non-negative integer.
static func parse_seed_argument(args: PackedStringArray) -> int:
	for arg: String in args:
		if arg.begins_with("--seed="):
			var text: String = arg.trim_prefix("--seed=")
			if not text.is_valid_int():
				return -1
			var parsed: int = int(text)
			return parsed if parsed >= 0 else -1
	return -1


## Starts a new day: generates the arrival schedule from the shelves
## stocked right now, resets the firing state, and returns the
## schedule (a duplicate; the live copy stays in the shop). The same
## seed and day-start stock reproduce the identical schedule.
func start_day(seed_value: int = DEFAULT_SEED) -> Array[Dictionary]:
	_current_seed = seed_value
	_arrivals = generate_schedule(seed_value, get_stocked_product_ids())
	_arrival_index = 0
	_day_paused = false
	_day_started = true
	_day_active = not _arrivals.is_empty()
	_arrival_timer = float(_arrivals[0].get("delay", 0.0)) if _day_active else 0.0
	return _arrivals.duplicate(true)


## Resets the shop to its opening state and starts a fresh day
## (issue #15): money, served and lost counts reset, the till queue
## is cleared, remaining Customer children are removed, and every
## shelf returns to Catalog.get_initial_stock_per_bay() per bay
## before start_day() generates the schedule, so generation sees
## the opening stock. Returns the new day's schedule.
func restart_day(seed_value: int = DEFAULT_SEED) -> Array[Dictionary]:
	money = 0.0
	served_customers = 0
	lost_customers = 0
	var till: Till = _get_till()
	if till != null:
		till.clear_waiting()
	for child: Node in get_children().duplicate():
		if child is Customer:
			remove_child(child)
			child.free()
	var catalog: Catalog = Catalog.load_default()
	for child: Node in get_children():
		if child is Shelf:
			var shelf: Shelf = child as Shelf
			if not shelf.product_id.is_empty() and catalog.is_valid(shelf.product_id):
				var opening: int = catalog.get_initial_stock_per_bay(shelf.product_id)
				for bay_index: int in shelf.get_bay_count():
					shelf.set_stock(bay_index, opening)
			else:
				for bay_index: int in shelf.get_bay_count():
					shelf.set_stock(bay_index, 0)
	return start_day(seed_value)


## Stops firing arrivals. The generated schedule stays readable via
## get_schedule() until the next start_day().
func stop_day() -> void:
	_day_active = false


func is_day_active() -> bool:
	return _day_active


func _is_day_paused() -> bool:
	return _day_paused


## Pausing freezes the arrival timer (customers already spawned keep
## walking). Manual fast-forward via spawn_next_arrival() still works.
func set_day_paused(paused: bool) -> void:
	_day_paused = paused


func _get_current_seed() -> int:
	return _current_seed


func get_schedule() -> Array[Dictionary]:
	return _arrivals.duplicate(true)


func get_arrival_index() -> int:
	return _arrival_index


func _get_remaining_arrival_count() -> int:
	return maxi(_arrivals.size() - _arrival_index, 0)


## Pure schedule generation for `seed_value` restricted to
## `stocked_product_ids`. Does not change the running day.
func generate_schedule(seed_value: int, stocked_product_ids: Array[String]) -> Array[Dictionary]:
	return ArrivalSchedule.generate(seed_value, stocked_product_ids)


## Product_ids of shelves with total stock > 0, sorted. Empty shelves
## are never targeted by a generated schedule.
func get_stocked_product_ids() -> Array[String]:
	var stocked: Array[String] = []
	for child: Node in get_children():
		if child is Shelf:
			var shelf: Shelf = child as Shelf
			if not shelf.product_id.is_empty() and shelf.get_total_stock() > 0:
				stocked.append(shelf.product_id)
	stocked.sort()
	return stocked


## Fires at most one due arrival (frame-capped): decrements the
## timer and, when it elapses, spawns the next scheduled customer.
## Returns how many arrivals fired (0 or 1). Shop._process() calls
## this with the frame delta; tests may step it directly.
func advance_arrivals(delta: float) -> int:
	if not _day_active or _day_paused or _arrival_index >= _arrivals.size():
		return 0
	_arrival_timer -= delta
	if _arrival_timer > 0.0:
		return 0
	_fire_next_arrival()
	return 1


## Fast-forward: fires the next scheduled arrival immediately,
## ignoring the timer. Requires an active schedule (call start_day()
## first). Returns null when the schedule is exhausted or the
## target shelf has emptied since generation.
func spawn_next_arrival() -> Customer:
	if not _day_active or _arrival_index >= _arrivals.size():
		return null
	return _fire_next_arrival()


## Number of customers who gave up waiting and left unpaid
## (issue #14). The HUD (#15) reads this; it is not updated by
## payment, pick failure, or leaving for any other reason.
func get_lost_count() -> int:
	return lost_customers


## Records one lost customer. Called by Till.customer_gave_up()
## only when a queued customer is actually removed, so a duplicate
## call for the same customer cannot double-count.
func record_lost_customer() -> void:
	lost_customers += 1


## Number of customers paid at the till (issue #15). The HUD reads
## this; it is not updated by pick failure, giving up, or leaving
## for any other reason.
func get_served_count() -> int:
	return served_customers


## Records one served customer. Called by Till.interact() only
## after a front customer has been paid, exactly once per payment.
func record_served_customer() -> void:
	served_customers += 1


## True once a day has been started (start_day()/restart_day()) and
## every scheduled arrival has fired, whether or not the day is
## still active. False for a fresh shop that has never started a
## day, and while arrivals remain.
func _is_day_complete() -> bool:
	return _day_started and not _day_active and _arrival_index >= _arrivals.size()


## True when the end-of-day summary should show (issue #15): the
## day is complete, the till queue is empty, and no Customer
## children remain (all served/lost customers have walked out and
## been freed). The HUD polls this to show/hide the summary and
## _unhandled_input uses it to gate the R restart.
func is_end_of_day_ready() -> bool:
	if not _is_day_complete():
		return false
	var till: Till = _get_till()
	if till != null and till.get_queue_size() != 0:
		return false
	return _get_customer_count() == 0


func _get_till() -> Till:
	return get_node_or_null("Till") as Till


func _get_customer_count() -> int:
	var count: int = 0
	for child: Node in get_children():
		if child is Customer:
			count += 1
	return count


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


## Fires the next scheduled arrival via spawn_customer(). Skips
## (returns null) when the target shelf is missing or empty now.
## Arms the timer for the following arrival, or ends the day.
func _fire_next_arrival() -> Customer:
	var arrival: Dictionary = _arrivals[_arrival_index]
	_arrival_index += 1
	var product_id: String = String(arrival.get("product_id", ""))
	var customer: Customer = null
	var shelf: Shelf = _find_shelf_by_product(product_id)
	if shelf != null and shelf.get_total_stock() > 0:
		customer = spawn_customer(product_id)
	if _arrival_index < _arrivals.size():
		_arrival_timer = float(_arrivals[_arrival_index].get("delay", 0.0))
	else:
		_day_active = false
	return customer
