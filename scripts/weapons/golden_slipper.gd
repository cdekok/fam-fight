class_name GoldenSlipper
extends Slipper
## From a ComebackGift: a slipper that flies back to whoever threw it, for a few throws, and bends toward whoever
## it is thrown at. If they can't catch it (dazed,
## or their hands are full) it drops, and anybody can take it.

const THROWS := 3
const RETURN_SPEED := 640.0
const CATCH_RANGE := 20.0
const HOMING := 7.0             # radians per second it can bend toward somebody ...
const HOMING_RANGE := 260.0     # ... this close, in front of it
const RETURN_LIMIT := 1.5       # seconds; then it gives up and drops

var _throws_left := THROWS
var _back_to: Fighter = null    # flying back to them
var _back_time := 0.0


func _init() -> void:
	super()
	weapon_name = "Golden Slipper"
	golden = true
	counts_as_drop = false
	throw_damage = 13.0
	throw_knockback = 420.0
	throw_lift = 150.0
	throw_speed = 700.0


func can_pick_up() -> bool:
	return super() and _back_to == null


func _on_throw_landed() -> void:
	if _thrown_time < 0.95:   # (not on something it already touched when it left the hand)
		_end_throw()


func _end_throw() -> void:
	var by := _thrower
	super()
	_throws_left -= 1
	if _throws_left <= 0:
		shatter.call_deferred()
	elif is_instance_valid(by) and by.alive:
		_back_to = by
		_back_time = 0.0
		gravity_scale = 0.0
		collision_layer = 0
		collision_mask = 0


func _physics_process(delta: float) -> void:
	super(delta)
	if _thrown_time > 0.0:
		_home_in(delta)
	if _back_to == null:
		return
	_back_time += delta
	if not is_instance_valid(_back_to) or not _back_to.alive or _back_time > RETURN_LIMIT:
		_drop()
		return
	var to := _back_to.torso.global_position - global_position
	linear_velocity = to.normalized() * minf(RETURN_SPEED, to.length() / delta)
	angular_velocity = throw_spin
	if to.length() > CATCH_RANGE:
		return
	if _back_to.weapon or _back_to.stun_time > 0.0:
		_drop()
	elif _back_to.can_take():   # (halfway through a kick: it waits)
		var by := _back_to
		_back_to = null
		gravity_scale = 1.0
		by.take(self)


## Bend toward the nearest opponent ahead, so it doesn't sail over the small ones.
func _home_in(delta: float) -> void:
	if not is_instance_valid(_thrower):
		return
	var best := Vector2.ZERO
	for node in get_tree().get_nodes_in_group("fighters"):
		var f := node as Fighter
		if f == null or f == _thrower or not f.alive or f.torso == null or _thrower.spares(f):
			continue
		var to := f.torso.global_position - global_position
		if to.length() < HOMING_RANGE and to.dot(linear_velocity) > 0.0 and (best == Vector2.ZERO or to.length() < best.length()):
			best = to
	if best != Vector2.ZERO:
		var turn := HOMING * delta
		linear_velocity = linear_velocity.rotated(clampf(linear_velocity.angle_to(best), -turn, turn))


func _drop() -> void:
	_back_to = null
	gravity_scale = 1.0
	collision_layer = WEAPON_LAYER
	collision_mask = Fighter.WORLD_LAYER
	linear_velocity = Vector2(0, -120)
