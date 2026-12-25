class_name Carry
extends Node
## Somebody picked up and held overhead, until they are thrown, wriggle free or are dropped. Pick up (with empty hands)
## next to a fighter who is seeing stars starts one (Fighter.can_be_grabbed); a teammate can be picked up any time, and so can
## somebody who is knocked out: they don't wriggle, so they can be lugged about for as long as you like.
## To the one being carried it is a ride (Fighter.ride), so a heavy hit on them, a KO or a maul ends it too; anything
## that stuns the carrier makes them drop it. After the throw it stays around until the landing: whoever they are
## thrown into is bowled over.

const RANGE := 38.0             # torso to torso
const HOLD_TIME := 2.8          # seconds until they are loose, if nobody does anything (and the weights are equal) ...
const WRIGGLE := 0.17           # ... and what every button press of theirs takes off
const ALLY_WRIGGLE := 1.0       # a teammate gets off with a few
const SNATCH := 0.12            # the way up into the hands
const LOST := 34.0              # further from the hands than this (a low ceiling, a wall): they slip out
const THROW_SPEED := 520.0
const IMMUNITY := 2.5           # no second go this soon after getting away or being thrown
const FLIGHT := 1.6             # the longest a throw counts
const REACH := 21.0             # how close (at body scale 1) a flying fighter has to come to bowl somebody over
const LAND_DAMAGE := 7.0
const BOWL_DAMAGE := 10.0
const APART := 0.35             # after letting go, the two still pass through each other this long
const BUTTONS := ["left", "right", "up", "down", "jump", "attack", "kick", "block", "pickup"]

enum { HELD, FLYING, DONE }

var carrier: Fighter
var victim: Fighter
var _state := HELD
var _t := 0.0                   # seconds since the pick-up, the throw or the end
var _left := HOLD_TIME
var _wriggle := 0.0             # > 0: thrashing about
var _velocity := Vector2.ZERO   # in flight: how fast they went a frame ago


## `by` picks up `who`. The arena keeps the node, as it outlives the hold.
static func start(by: Fighter, who: Fighter) -> Carry:
	var c := Carry.new()
	c.carrier = by
	c.victim = who
	c._left = HOLD_TIME * clampf(by.stats.weight / who.stats.weight, 0.7, 1.35)
	who.drop_weapon()
	who.break_off_attack()
	who.blocking = false
	who.posture = Fighter.Posture.STAND
	who._sting_time = 0.0
	who._nut_time = 0.0
	who._strum_time = 0.0
	who.ride = c
	by.carrying = c
	by.did.emit("lifts")
	who.did.emit("carried")
	by.get_parent().add_child(c)
	c._pass_through(true)
	Audio.play_at("pickup", who.torso.global_position, -2.0, 0.7)
	if who.alive:
		Audio.voice(who.fighter_id(), who.torso.global_position, false, -4.0, 1.15 * who.voice_pitch)
	Vfx.comic_word(by.get_parent(), who.torso.global_position + Vector2(0, -16),
			(["HUP!", "HEY!", "PUT ME DOWN!", "HOPPA!"] if who.alive else ["HUP!", "OOF!", "HOPPA!", "HEAVY!"]).pick_random(), by.stats.vfx_color, false)
	return c


func _physics_process(delta: float) -> void:
	_t += delta
	match _state:
		HELD:
			if not _both_there() or victim.ride != self:
				_let_go()
			elif not carrier.alive or carrier.stun_time > 0.0 or (carrier.ride and is_instance_valid(carrier.ride)):
				drop()
			else:
				_hold(delta)
		FLYING:
			_fly(delta)
		DONE:
			if _t > APART:
				_pass_through(false)
				queue_free()


func _exit_tree() -> void:
	if _state == HELD:
		_let_go()


func _both_there() -> bool:
	return is_instance_valid(carrier) and is_instance_valid(victim) and carrier.torso != null and victim.torso != null


func _hold(delta: float) -> void:
	if not victim.alive:
		_left = HOLD_TIME
	else:
		_left -= delta
	_wriggle -= delta
	for action: String in BUTTONS:
		if victim.alive and Input.is_action_just_pressed(victim._act(action)):
			_left -= ALLY_WRIGGLE if carrier.is_ally(victim) else WRIGGLE
			_wriggle = 0.3
	if _left <= 0.0:
		_wriggle_free()
	elif _t > SNATCH * 3.0 and _spot().distance_to(victim.torso.global_position) > LOST:
		drop()   # snagged on something


## Where the carried torso goes: across the hands, over the carrier's head.
func _spot() -> Vector2:
	return carrier.torso.global_position + carrier.carry_offset() - Vector2(0, 5.0 * victim._s)


## Loose for whatever reason: both are themselves again.
func _let_go() -> void:
	if is_instance_valid(victim) and victim.ride == self:
		victim.ride = null
		victim._grab_immune = IMMUNITY if victim.alive else 0.6
	if is_instance_valid(carrier) and carrier.carrying == self:
		carrier.carrying = null
	_state = DONE
	_t = 0.0


## The carrier lets go without a throw (hit, stunned, busy with an ultimate): they fall where they are.
func drop() -> void:
	if _state != HELD:
		return
	_let_go()
	if is_instance_valid(victim) and victim.alive:
		victim.stun_time = minf(victim.stun_time, 0.15)


## Enough of that: they kick themselves loose, and the carrier stumbles.
func _wriggle_free() -> void:
	var back := -float(carrier.facing)
	_let_go()
	victim.stun_time = 0.0
	victim.stiffness = 0.7
	victim._flail_time = 0.0
	victim._jumps_used = 1
	victim.set_velocity(Vector2(back * 110.0, -240.0))
	victim._set_face("angry", 0.6)
	Audio.play_at("boing", victim.torso.global_position, -8.0, 1.2)
	if carrier.is_ally(victim):
		return
	Vfx.comic_word(carrier.get_parent(), victim.torso.global_position + Vector2(0, -14),
			["LET GO!", "HA!", "LOS!"].pick_random(), victim.stats.vfx_color, true)
	carrier.stagger(0.55, Vector2(-back * 90.0, 0.0))


## Throw them: straight ahead in an arc, up high (stick up), or flat and low (stick down).
func toss(vertical: float) -> void:
	if _state != HELD or _t < SNATCH:
		return
	var dir := Vector2(1.0, -0.3)
	if vertical < -0.5:
		dir = Vector2(0.5, -1.1)
	elif vertical > 0.5:
		dir = Vector2(1.05, 0.15)
	dir.x *= carrier.facing
	_let_go()
	_state = FLYING
	_velocity = dir * THROW_SPEED * clampf(1.0 / sqrt(victim.stats.weight), 0.85, 1.25) \
			+ Vector2(carrier.torso.linear_velocity.x * 0.4, 0.0)
	victim.facing = carrier.facing
	victim.set_velocity(_velocity)
	victim.torso.angular_velocity = carrier.facing * 9.0
	victim.stun_time = 0.95
	victim._stun_floor = 0.0
	victim.stiffness = 0.0
	victim._launch_free = victim.stun_time   # (not a jump, so not holding the button doesn't cut it short)
	victim._knocked_down = true
	victim._flail_time = victim.stun_time
	if not carrier.is_ally(victim):   # flying off the stage counts for the thrower
		victim._last_attacker = carrier
		victim._last_hit_time = Time.get_ticks_msec() / 1000.0
	carrier.did.emit("throws_family")
	carrier._attack_cooldown = 0.35
	carrier._set_face("shout", 0.4)
	var at := victim.torso.global_position
	Audio.play_at("throw", at, 0.0, 0.8)
	Audio.play_at("whoosh_big", at, -3.0)
	if victim.alive:
		Audio.voice(victim.fighter_id(), at, true, -3.0, victim.voice_pitch)
	Vfx.comic_word(carrier.get_parent(), at + Vector2(0, -16), ["YEET!", "WHEEE!", "DAAG!", "BYE!"].pick_random(),
			carrier.stats.vfx_color, true)


func _fly(_delta: float) -> void:
	if not is_instance_valid(victim) or victim.torso == null or _t > FLIGHT:
		_end_flight()
		return
	if _bowl():
		return
	var v := victim.torso.linear_velocity
	# Down on the floor, or stopped short by a wall.
	if _t > 0.08 and ((victim._ground_dist >= 0.0 and victim._ground_dist < 14.0 * victim._s and _velocity.y >= 0.0)
			or _velocity.length() - v.length() > 170.0):
		_crash()
		return
	_velocity = v


func _end_flight() -> void:
	_state = DONE
	_t = 0.0


## Thrown into somebody: both go down. (The thrower's teammates are safe, unless friendly fire is on.)
func _bowl() -> bool:
	if not is_instance_valid(carrier):
		return false
	for node in get_tree().get_nodes_in_group("fighters"):
		var other := node as Fighter
		if other == victim or other == carrier or not other.alive or other.torso == null or other.invulnerable \
				or carrier.spares(other):
			continue
		var reach := REACH * maxf((victim._s + other._s) / 2.0, 0.7)
		var at := victim.torso.global_position
		if minf(at.distance_to(other.torso.global_position), at.distance_to((other.parts["Head"] as RigidBody2D).global_position)) > reach:
			continue
		var knock := Vector2(_velocity.x * 0.8, minf(_velocity.y * 0.5, 0.0) - 170.0)
		if not other.take_hit(BOWL_DAMAGE, knock, other.torso, true, carrier):
			other.daze(1.2)
		Vfx.comic_word(carrier.get_parent(), at + Vector2(0, -14), ["STRIKE!", "BONK!", "FAMILY HUG!"].pick_random(),
				carrier.stats.vfx_color, true)
		_hurt(LAND_DAMAGE, Vector2(-_velocity.x * 0.3, -120.0), 1.6)
		_end_flight()
		return true
	return false


## The landing. A cat always lands on her feet.
func _crash() -> void:
	if victim is CatFighter and victim.alive:
		victim.stun_time = 0.0
		victim._flail_time = 0.0
		victim._knocked_down = false
		Audio.play_at("meow", victim.torso.global_position, -4.0, 1.2)
	else:
		_hurt(LAND_DAMAGE, Vector2(0, -90.0), 0.9)
		Vfx.dust(victim.get_parent(), victim._feet(), 8, 1.4)
	_end_flight()


func _hurt(damage: float, knock: Vector2, strength: float) -> void:
	var at := victim.torso.global_position
	var by: Fighter = carrier if is_instance_valid(carrier) else null
	if by and by.is_ally(victim):
		damage = 0.0   # thrown by their own side: only their pride is hurt
		knock = Vector2.ZERO
	else:
		victim.take_hit(damage, knock, victim.torso, false, by, Fighter.Guard.NONE)
	Audio.play_at("land_heavy", at)
	if by:
		by.hit_landed.emit(strength, at, by.stats.vfx_color)


## The carrier and the carried go through each other while they are this close.
func _pass_through(on: bool) -> void:
	if not _both_there() or carrier.spares(victim):   # (teammates always do)
		return
	for a: RigidBody2D in carrier.parts.values():
		for b: RigidBody2D in victim.parts.values():
			if on:
				a.add_collision_exception_with(b)
			else:
				a.remove_collision_exception_with(b)


# --- The carried fighter's ride (see Fighter.ride) ------------------------------------

func steer(_f: Fighter, _move: float, _vertical: float, _delta: float) -> void:
	pass


func shove(_push: float) -> void:
	pass


func unseat(_f: Fighter) -> void:
	drop()


func pose_overrides(_f: Fighter) -> Dictionary:
	return {}


## Limp across the carrier's hands (after its own balance and pose, so this wins), arms and legs going when wriggling.
func carry(f: Fighter, delta: float) -> void:
	if _state != HELD or not _both_there():
		return
	f.stun_time = maxf(f.stun_time, 0.1)
	f._stun_floor = 0.0
	f.stiffness = 0.0
	f._recoil_time = 0.0
	f._flail_time = 0.1 if _wriggle > 0.0 or _t < 0.4 else 0.0
	if f.alive:
		f._set_face("launch" if _wriggle > 0.0 else "dizzy", 0.1)
	var pull := (_spot() - f.torso.global_position) / maxf(delta, SNATCH - _t)
	f.set_velocity(carrier.torso.linear_velocity + pull.limit_length(900.0))
	var rock := sin(_t * 26.0) * 0.3 if _wriggle > 0.0 else sin(_t * 5.0) * 0.06
	f._drive(f.torso, -f.facing * f.carried_angle() + rock, 22.0, 0.7)
