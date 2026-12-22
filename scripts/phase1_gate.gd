extends SceneTree

## Phase 1 gate (issue #16): multi-customer automated sale proof.
## Run headless by tools/verify.py after the automated tests:
##
##   godot --headless -s scripts/phase1_gate.gd
##
## Deterministic and frame-capped (no real-time waits): loads
## scenes/shop.tscn, restarts a fixed-seed day paused so no timer
## arrivals interfere, stocks one keyboard and one mouse through the
## real Player.try_interact() stock-box path (OracleBot), spawns a
## keyboard then a mouse customer, pays both through the real player
## path at the till (queued second customer included), and proves a
## lost outcome via a short patience. Exits 0 only when every check
## passes; prints PASS/FAIL per check and a final summary line.

const SHOP_SCENE: String = "res://scenes/shop.tscn"
const GATE_SEED: int = 12345
const FRAME_CAP: int = 600

var _failures: Array[String] = []
var _checks: int = 0


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS: " + label)
	else:
		_failures.append(label)
		printerr("FAIL: " + label)


func _initialize() -> void:
	var packed: PackedScene = load(SHOP_SCENE) as PackedScene
	_check(packed != null, "shop.tscn loads")
	if packed == null:
		_finish()
		return
	var shop: Shop = packed.instantiate() as Shop
	if shop == null:
		_check(false, "shop root uses Shop script")
		_finish()
		return
	root.add_child(shop)
	await process_frame
	await physics_frame
	_check(is_instance_valid(shop), "shop instance ready")
	await _run_gate(shop)
	_finish()


func _run_gate(shop: Shop) -> void:
	shop.restart_day(GATE_SEED)
	shop.set_day_paused(true)
	_check(is_equal_approx(shop.get_money(), 0.0), "restart_day resets money to zero")
	_check(shop.get_served_count() == 0 and shop.get_lost_count() == 0, "restart_day resets counts")
	_check(shop.is_day_active(), "restart_day starts a day")
	var player: Player = shop.get_node_or_null("Player") as Player
	var till: Till = shop.get_node_or_null("Till") as Till
	var keyboard_box: StockBox = shop.get_node_or_null("KeyboardStockBox") as StockBox
	var mouse_box: StockBox = shop.get_node_or_null("MouseStockBox") as StockBox
	var keyboard_shelf: Shelf = shop.get_node_or_null("HeroKeyboardShelf") as Shelf
	var mouse_shelf: Shelf = shop.get_node_or_null("HeroMouseShelf") as Shelf
	_check(
		(
			player != null
			and till != null
			and keyboard_box != null
			and mouse_box != null
			and keyboard_shelf != null
			and mouse_shelf != null
		),
		"player, till, stock boxes and shelves present",
	)
	if (
		player == null
		or till == null
		or keyboard_box == null
		or mouse_box == null
		or keyboard_shelf == null
		or mouse_shelf == null
	):
		return
	var catalog: Catalog = Catalog.load_default()
	var keyboard_cost: float = catalog.get_cost("hero_keyboard")
	var mouse_cost: float = catalog.get_cost("hero_mouse")
	# restart_day leaves the mouse bays at capacity (3 per bay), so
	# empty both shelves first (as SaleBot and the queue tests do) to
	# leave room for exactly one OracleBot stocking of each product.
	_empty_shelves([keyboard_shelf, mouse_shelf])
	var oracle: OracleBot = OracleBot.new(player)
	_check(await oracle.stock_one(keyboard_box), "oracle stocks one keyboard via player path")
	_check(await oracle.stock_one(mouse_box), "oracle stocks one mouse via player path")
	_check(keyboard_shelf.get_total_stock() == 1, "keyboard shelf holds exactly one unit")
	_check(mouse_shelf.get_total_stock() == 1, "mouse shelf holds exactly one unit")
	var money_before: float = shop.get_money()
	# Move the player clear of the till queue spots (as the queue tests
	# do) so its capsule does not block customers walking to the till.
	player.global_position = Vector3(-3.0, 0.1, -2.0)
	var first_customer: Customer = shop.spawn_customer("hero_keyboard")
	var second_customer: Customer = shop.spawn_customer("hero_mouse")
	_check(
		first_customer != null and second_customer != null, "spawned keyboard and mouse customers"
	)
	if first_customer == null or second_customer == null:
		return
	var both_waiting: bool = await _wait_for(
		[first_customer, second_customer], Customer.STATE_WAITING
	)
	_check(both_waiting, "both customers reach WAITING at the till")
	if not both_waiting:
		return
	if not is_instance_valid(first_customer) or not is_instance_valid(second_customer):
		_check(false, "both customers still valid while waiting")
		return
	var first_total: float = first_customer.get_total()
	var second_total: float = second_customer.get_total()
	_check(
		is_equal_approx(first_total, keyboard_cost),
		"first customer total is the keyboard catalog cost"
	)
	_check(
		is_equal_approx(second_total, mouse_cost), "second customer total is the mouse catalog cost"
	)
	var queued: Array[Customer] = till.get_queue_customers()
	_check(till.get_queue_size() == 2 and queued.size() == 2, "till queue holds two customers")
	_check(
		queued.size() == 2 and queued[0] == first_customer and queued[1] == second_customer,
		"queue order is first, then second",
	)
	_check(till.get_waiting_customer() == first_customer, "front customer is the first customer")
	_check(
		is_equal_approx(till.get_waiting_total(), first_total), "waiting total is the first total"
	)
	_check(till.get_prompt_text() == _prompt_for(first_total), "front prompt shows the first total")
	_check(await _pay_front(till, player), "paying the front customer through the player path")
	await process_frame
	await physics_frame
	_check(
		is_equal_approx(shop.get_money(), money_before + keyboard_cost),
		"money rises by exactly the keyboard catalog total",
	)
	_check(till.get_queue_size() == 1, "queue shrinks to one after paying the front")
	_check(till.get_waiting_customer() == second_customer, "second customer becomes front")
	_check(
		is_equal_approx(till.get_waiting_total(), second_total), "waiting total is the second total"
	)
	_check(till.get_prompt_text() == _prompt_for(second_total), "prompt shows the second total")
	_check(shop.get_served_count() == 1, "served count is one after the first payment")
	_check(
		await _wait_for([second_customer], Customer.STATE_WAITING),
		"second customer advances to the front"
	)
	_check(await _pay_front(till, player), "paying the second customer through the player path")
	await process_frame
	await physics_frame
	_check(
		is_equal_approx(shop.get_money(), money_before + keyboard_cost + mouse_cost),
		"money equals the sum of both catalog totals",
	)
	_check(till.get_queue_size() == 0, "queue empty after paying both")
	_check(
		till.get_waiting_customer() == null and till.get_prompt_text() == "",
		"no waiting customer or prompt after paying both"
	)
	_check(shop.get_served_count() == 2, "served count is two after paying both")
	_check(
		await _wait_for([first_customer, second_customer], &"", true),
		"both paid customers leave and are freed",
	)
	_check(
		not is_instance_valid(first_customer) and not is_instance_valid(second_customer),
		"both customer instances are freed",
	)
	# Lost outcome: one more keyboard, short patience once WAITING.
	var money_before_lost: float = shop.get_money()
	_check(await oracle.stock_one(keyboard_box), "oracle stocks one more keyboard via player path")
	player.global_position = Vector3(-3.0, 0.1, -2.0)
	var lost_customer: Customer = shop.spawn_customer("hero_keyboard")
	_check(lost_customer != null, "spawned a keyboard customer for the lost outcome")
	if lost_customer == null:
		return
	_check(
		await _wait_for([lost_customer], Customer.STATE_WAITING),
		"lost-candidate customer reaches WAITING"
	)
	if not is_instance_valid(lost_customer) or lost_customer.get_state() != Customer.STATE_WAITING:
		_check(false, "lost-candidate customer is WAITING before patience is shortened")
		return
	lost_customer.set_patience(0.5)
	_check(
		await _wait_for([lost_customer], Customer.STATE_LEAVING),
		"lost-candidate customer gives up and leaves"
	)
	_check(is_equal_approx(shop.get_money(), money_before_lost), "lost customer adds no money")
	_check(shop.get_lost_count() == 1, "lost count is one")
	_check(shop.get_served_count() == 2, "served count still two after the lost customer")
	_check(await _wait_for([lost_customer], &"", true), "lost customer is freed")
	_check(not is_instance_valid(lost_customer), "lost customer instance is freed")
	_check(till.get_queue_size() == 0, "queue empty after the lost customer leaves")


func _pay_front(till: Till, player: Player) -> bool:
	player.global_position = till.get_approach_position()
	player.rotation = Vector3(0.0, till.get_approach_yaw(), 0.0)
	player.head.rotation = Vector3.ZERO
	await player.get_tree().physics_frame
	player.update_focus()
	if player.get_focused_interactable() != till:
		return false
	return player.try_interact()


func _prompt_for(total: float) -> String:
	return "Accept payment - $%.2f" % total


func _empty_shelves(shelves: Array[Shelf]) -> void:
	for shelf: Shelf in shelves:
		for bay_index: int in shelf.get_bay_count():
			shelf.set_stock(bay_index, 0)


func _matches_wait(customer: Variant, wanted: StringName, wait_freed: bool) -> bool:
	if wait_freed:
		return not is_instance_valid(customer)
	return is_instance_valid(customer) and (customer as Customer).get_state() == wanted


func _wait_for(customers: Array[Customer], wanted: StringName, wait_freed: bool = false) -> bool:
	for _attempt: int in range(FRAME_CAP):
		if customers.all(func(v: Variant) -> bool: return _matches_wait(v, wanted, wait_freed)):
			return true
		await physics_frame
	return false


func _finish() -> void:
	print("phase1-gate: checks: %d, failures: %d" % [_checks, _failures.size()])
	if _failures.is_empty():
		print("PHASE 1 GATE PASSED")
		quit(0)
	else:
		printerr("PHASE 1 GATE FAILED: " + ", ".join(_failures))
		quit(1)
