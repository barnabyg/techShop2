class_name Till
extends Interactable

## Till counter (scenes/till.tscn). One-click payment only: when a
## customer is waiting, the prompt shows the total and interact()
## plays the register ding, adds the total to the Shop's money,
## sends the customer leaving, and clears the waiting state. With
## no waiting customer, interact() does nothing but emit the
## inherited signal. No scanning and no change calculation exist.
##
## Shop wiring: `shop` is resolved in _ready() from the parent when
## the parent is the Shop root (the scenes/shop.tscn layout), and
## re-resolved lazily in interact() if it is still unset, so the
## till works whether it is instanced under Shop or added later
## with `shop` assigned by hand.

const DING_FREQUENCY: float = 1567.981
const DING_DURATION: float = 0.35
const DING_MIX_RATE: int = 22050

var shop: Shop = null
var waiting_customer: Customer = null
var waiting_total: float = 0.0

var _ding_player: AudioStreamPlayer3D = null


func _ready() -> void:
	super._ready()
	prompt_text = ""
	_resolve_shop()
	_ding_player = get_node_or_null("DingPlayer") as AudioStreamPlayer3D
	if _ding_player != null and _ding_player.stream == null:
		_ding_player.stream = _make_ding_stream()


func set_waiting_customer(customer: Customer, total: float) -> void:
	waiting_customer = customer
	waiting_total = total
	prompt_text = "Accept payment - $%.2f" % total


func clear_waiting() -> void:
	waiting_customer = null
	waiting_total = 0.0
	prompt_text = ""


func get_waiting_customer() -> Customer:
	return waiting_customer


func get_waiting_total() -> float:
	return waiting_total


## Queue spot directly in front of the till (0.8 m north of it).
func get_queue_position() -> Vector3:
	return Vector3(global_position.x, 0.1, global_position.z - 0.8)


## Where a player should stand to face this till: 1.4 m north of it,
## facing south (+Z, yaw PI).
func get_approach_position(distance: float = 1.4) -> Vector3:
	return Vector3(global_position.x, 0.1, global_position.z - distance)


func get_approach_yaw() -> float:
	return PI


func interact() -> void:
	_resolve_shop()
	if waiting_customer != null and is_instance_valid(waiting_customer) and waiting_total > 0.0:
		var total: float = waiting_total
		var customer: Customer = waiting_customer
		_play_ding()
		if shop != null:
			shop.add_money(total)
		clear_waiting()
		customer.begin_leaving()
	super.interact()


func _resolve_shop() -> void:
	if shop == null and get_parent() is Shop:
		shop = get_parent() as Shop


func _play_ding() -> void:
	if _ding_player != null:
		_ding_player.play()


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
