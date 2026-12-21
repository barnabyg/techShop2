class_name SaleBot
extends RefCounted

## Full-sale oracle: stock, pick and pay through the real interact
## APIs. Stocking goes through OracleBot (Player.try_interact() on
## the stock box), the pick is the customer's own
## Shelf.take_one_from_first_stocked(), and payment goes through
## Player.try_interact() on a focused Till. run_sale() returns a
## result dictionary with "success", "money_before", "money_after",
## "product_id" and a "log" of Array[String].


## Stocks one unit from `stock_box`, spawns a customer for its
## product, waits for the customer to queue at the till, aims the
## player at the till, accepts payment, and reports whether the
## money rose by exactly the catalog cost.
func run_sale(p_shop: Shop, p_player: Player, stock_box: StockBox) -> Dictionary:
	var log: Array[String] = []
	var money_before: float = p_shop.get_money()
	var shelf: Shelf = stock_box.get_target_shelf() if stock_box != null else null
	var product_id: String = stock_box.get_product_id() if stock_box != null else ""
	var ok: bool = true
	var customer: Customer = null
	var till: Till = null
	if shelf == null:
		log.append("no target shelf for stock box")
		ok = false
	if ok:
		for bay_index: int in shelf.get_bay_count():
			shelf.set_stock(bay_index, 0)
		log.append("emptied %s" % shelf.name)
		var oracle: OracleBot = OracleBot.new(p_player)
		if await oracle.stock_one(stock_box):
			log.append("stocked one %s" % product_id)
		else:
			log.append("stocking failed for %s" % stock_box.name)
			ok = false
	if ok:
		customer = p_shop.spawn_customer(product_id)
		if customer == null:
			log.append("spawn_customer returned null for %s" % product_id)
			ok = false
	if ok:
		if not await _wait_until_waiting(customer, p_player, log):
			ok = false
	if ok:
		till = p_shop.get_node_or_null("Till") as Till
		if till == null:
			log.append("no Till in shop")
			ok = false
		elif till.get_waiting_customer() != customer:
			log.append("till is not waiting on the spawned customer")
			ok = false
		else:
			log.append("customer waiting at till, prompt: %s" % till.get_prompt_text())
	if ok:
		if not await _aim_at_till(till, p_player):
			log.append("player did not focus the till")
			ok = false
	if ok:
		if not p_player.try_interact():
			log.append("try_interact failed on the till")
			ok = false
	var leaving_or_freed: bool = false
	if ok:
		await p_player.get_tree().process_frame
		await p_player.get_tree().physics_frame
		leaving_or_freed = await _wait_for_leaving_or_freed(customer, p_player)
	var money_after: float = p_shop.get_money()
	var expected: float = Catalog.load_default().get_cost(product_id)
	var success: bool = (
		ok and is_equal_approx(money_after, money_before + expected) and leaving_or_freed
	)
	log.append(
		(
			"paid $%.2f, money $%.2f -> $%.2f, leaving_or_freed=%s"
			% [expected, money_before, money_after, str(leaving_or_freed)]
		)
	)
	return _result(success, money_before, p_shop, product_id, log)


func _result(
	success: bool, money_before: float, p_shop: Shop, product_id: String, log: Array[String]
) -> Dictionary:
	return {
		"success": success,
		"money_before": money_before,
		"money_after": p_shop.get_money(),
		"product_id": product_id,
		"log": log,
	}


func _wait_until_waiting(customer: Customer, p_player: Player, log: Array[String]) -> bool:
	for _attempt: int in 600:
		if not is_instance_valid(customer):
			log.append("customer freed before WAITING")
			return false
		if customer.get_state() == Customer.STATE_WAITING:
			return true
		await p_player.get_tree().physics_frame
	log.append("customer did not reach WAITING within frame cap")
	return false


func _aim_at_till(till: Till, p_player: Player) -> bool:
	p_player.global_position = till.get_approach_position()
	p_player.rotation = Vector3(0.0, till.get_approach_yaw(), 0.0)
	p_player.head.rotation = Vector3.ZERO
	await p_player.get_tree().physics_frame
	p_player.update_focus()
	return p_player.get_focused_interactable() == till


func _wait_for_leaving_or_freed(customer: Customer, p_player: Player) -> bool:
	for _attempt: int in 600:
		if not is_instance_valid(customer):
			return true
		await p_player.get_tree().physics_frame
	return false
