class_name Customer
extends CharacterBody3D

## A shop customer who walks to a stocked shelf, browses, picks one
## unit, and queues at the till.
##
## States (StringName): SPAWN -> TO_SHELF -> BROWSING -> PICKING ->
## TO_TILL -> WAITING -> LEAVING, then freed. Picking uses the real
## Shelf.take_one_from_first_stocked(); if the shelf is empty the
## customer leaves without queueing. Movement uses move_and_slide()
## along waypoints kept inside x in [-3.2, 3.2] and z in [-2.4, 2.4]:
## down the x=0 centre corridor, then out to the shelf approach
## (1.4 m toward the room centre from the shelf, z = shelf z), and on
## to its own till queue spot (reserved from the Till on pick, so
## waiting customers never share a spot). No waypoint comes within 0.8 m of a wall
## or shelf, so the capsule does not clip.
##
## Patience (issue #14): while WAITING at the till the customer counts
## down from `patience` (DEFAULT_PATIENCE, 20.0 s by default; use
## set_patience() to change it, e.g. a short value in tests). The
## countdown runs only in WAITING and is reset when the customer
## enters WAITING. On expiry the customer is removed from the Till
## queue via Till.customer_gave_up() and leaves unpaid - no money is
## added and no ding is played - then begins the normal LEAVING walk.

const STATE_SPAWN: StringName = &"SPAWN"
const STATE_TO_SHELF: StringName = &"TO_SHELF"
const STATE_BROWSING: StringName = &"BROWSING"
const STATE_PICKING: StringName = &"PICKING"
const STATE_TO_TILL: StringName = &"TO_TILL"
const STATE_WAITING: StringName = &"WAITING"
const STATE_LEAVING: StringName = &"LEAVING"

const GRAVITY: float = 9.8
const BROWSE_TIME: float = 0.6
const PICK_TIME: float = 0.2
const ARRIVAL_RADIUS: float = 0.15
const SPEED: float = 2.0
const EXIT_POSITION: Vector3 = Vector3(0.0, 0.1, -2.4)
const DEFAULT_PATIENCE: float = 20.0

var product_id: String = ""
var target_shelf: Shelf = null
var target_till: Till = null
var state: StringName = STATE_SPAWN
## Seconds of waiting at the till before giving up (issue #14). Use
## set_patience() to change it; direct assignment only takes effect
## on the next entry into WAITING.
var patience: float = DEFAULT_PATIENCE

var _waypoints: Array[Vector3] = []
var _waypoint_index: int = 0
var _browse_timer: float = 0.0
var _pick_timer: float = 0.0
var _carried_product_id: String = ""
var _total: float = 0.0
var _catalog: Catalog = Catalog.new()
var _queue_index: int = 0
var _queue_position: Vector3 = Vector3.ZERO
var _is_advancing: bool = false
var _patience_remaining: float = DEFAULT_PATIENCE


func _ready() -> void:
	_catalog = Catalog.load_default()
	# Customers live on layer 4 and collide only with layer 1 (floor,
	# walls, player). Customer-customer collision is disabled so
	# several customers spawned at the same position walk independently
	# instead of depenetrating through each other; queue spots keep
	# waiting customers distinct.
	collision_layer = 4
	collision_mask = 1
	velocity = Vector3.ZERO


func get_state() -> StringName:
	return state


func get_carried_product_id() -> String:
	return _carried_product_id


func get_total() -> float:
	return _total


func get_target_shelf() -> Shelf:
	return target_shelf


func get_target_till() -> Till:
	return target_till


## Queue spot index reserved from the Till (0 = front).
func get_queue_index() -> int:
	return _queue_index


## The Till queue spot this customer is walking to / waiting at.
func get_queue_position() -> Vector3:
	return _queue_position


## Waiting patience in seconds (issue #14).
func get_patience() -> float:
	return patience


## Sets waiting patience in seconds, clamped to >= 0. When called
## while WAITING the countdown restarts from the new value; when
## called earlier it takes effect when the customer next enters
## WAITING.
func set_patience(value: float) -> void:
	patience = maxf(value, 0.0)
	if state == STATE_WAITING:
		_patience_remaining = patience


## Seconds of patience left before giving up (issue #14).
func get_patience_remaining() -> float:
	return _patience_remaining


func start_journey() -> void:
	if target_shelf == null or not is_instance_valid(target_shelf):
		_begin_leaving()
		return
	_waypoints = [
		Vector3(0.0, 0.1, 0.0),
		_shelf_approach_position(),
	]
	_waypoint_index = 0
	state = STATE_TO_SHELF


func begin_leaving() -> void:
	_begin_leaving()


## Walks from a rear queue spot to the front spot after the front
## customer was paid. Already registered with the Till, so arrival
## only re-enters WAITING without re-registering.
func advance_to_front() -> void:
	if state != STATE_WAITING:
		return
	if target_till == null or not is_instance_valid(target_till):
		return
	_queue_index = 0
	_queue_position = target_till.get_queue_position()
	_move_to_queue_spot()


## Updates this customer's queue spot after another customer ahead of
## it left the queue (issue #14, queue closing ranks). A WAITING (or
## already advancing) customer walks to the new spot; a customer
## still walking to the till has its final waypoint moved instead.
func set_queue_spot(queue_index: int, queue_position: Vector3) -> void:
	_queue_index = queue_index
	_queue_position = queue_position
	if state == STATE_WAITING or (state == STATE_TO_TILL and _is_advancing):
		_move_to_queue_spot()
	elif state == STATE_TO_TILL and not _waypoints.is_empty():
		_waypoints[_waypoints.size() - 1] = queue_position


func _move_to_queue_spot() -> void:
	_waypoints = [_queue_position]
	_waypoint_index = 0
	_is_advancing = true
	state = STATE_TO_TILL


## Gives up while WAITING (issue #14): removes this customer from
## the Till queue (which counts it as lost and advances / closes the
## queue) and leaves unpaid. Guarded by the WAITING check so a
## customer paid in the same frame, already leaving, or already
## removed is never handled twice.
func _give_up() -> void:
	if state != STATE_WAITING:
		return
	if target_till != null and is_instance_valid(target_till):
		target_till.customer_gave_up(self)
	_begin_leaving()


func _begin_leaving() -> void:
	_waypoints = [
		Vector3(0.0, 0.1, 1.9),
		EXIT_POSITION,
	]
	_waypoint_index = 0
	velocity.x = 0.0
	velocity.z = 0.0
	state = STATE_LEAVING


func _physics_process(delta: float) -> void:
	match state:
		STATE_TO_SHELF, STATE_TO_TILL, STATE_LEAVING:
			if _advance_waypoints(delta):
				_on_waypoints_done()
		STATE_WAITING:
			_apply_idle(delta)
			_patience_remaining -= delta
			if _patience_remaining <= 0.0:
				_give_up()
		STATE_BROWSING:
			_apply_idle(delta)
			_browse_timer -= delta
			if _browse_timer <= 0.0:
				state = STATE_PICKING
				_pick_timer = PICK_TIME
		STATE_PICKING:
			_apply_idle(delta)
			_pick_timer -= delta
			if _pick_timer <= 0.0:
				_finish_pick()
		_:
			_apply_idle(delta)


func _apply_idle(delta: float) -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	_apply_gravity(delta)
	move_and_slide()


func _apply_gravity(delta: float) -> void:
	if is_on_floor():
		velocity.y = -0.1
	else:
		velocity.y -= GRAVITY * delta


func _advance_waypoints(delta: float) -> bool:
	if _waypoint_index >= _waypoints.size():
		return true
	var target: Vector3 = _waypoints[_waypoint_index]
	var offset: Vector3 = target - global_position
	offset.y = 0.0
	var distance: float = offset.length()
	if distance <= ARRIVAL_RADIUS:
		_waypoint_index += 1
		return _waypoint_index >= _waypoints.size()
	var direction: Vector3 = offset / distance
	rotation.y = lerp_angle(rotation.y, atan2(-direction.x, -direction.z), 0.35)
	velocity.x = direction.x * SPEED
	velocity.z = direction.z * SPEED
	_apply_gravity(delta)
	move_and_slide()
	return false


func _on_waypoints_done() -> void:
	match state:
		STATE_TO_SHELF:
			_face_shelf()
			_browse_timer = BROWSE_TIME
			state = STATE_BROWSING
		STATE_TO_TILL:
			_face_till()
			if _is_advancing:
				_is_advancing = false
			elif target_till != null and is_instance_valid(target_till):
				target_till.register_arrival(self)
			_patience_remaining = patience
			state = STATE_WAITING
		STATE_LEAVING:
			queue_free()


func _finish_pick() -> void:
	if (
		target_shelf != null
		and is_instance_valid(target_shelf)
		and target_shelf.take_one_from_first_stocked()
	):
		var picked_id: String = product_id if not product_id.is_empty() else target_shelf.product_id
		_carried_product_id = picked_id
		_total = _catalog.get_cost(picked_id) if _catalog.is_valid(picked_id) else 0.0
		if target_till != null and is_instance_valid(target_till):
			_queue_index = target_till.reserve_queue_spot(self, _total)
			_queue_position = target_till.get_queue_position_for_index(_queue_index)
			_waypoints = [
				Vector3(0.0, 0.1, 0.0),
				Vector3(0.0, 0.1, 1.9),
				_queue_position,
			]
			_waypoint_index = 0
			state = STATE_TO_TILL
			return
	_begin_leaving()


func _shelf_approach_position() -> Vector3:
	var shelf_x: float = target_shelf.global_position.x
	var offset_x: float = 1.4 if shelf_x < 0.0 else -1.4
	return Vector3(shelf_x + offset_x, 0.1, target_shelf.global_position.z)


func _face_shelf() -> void:
	rotation.y = PI * 0.5 if target_shelf.global_position.x < 0.0 else -PI * 0.5


func _face_till() -> void:
	rotation.y = PI
