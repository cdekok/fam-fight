class_name PlaygroundRide
extends Node2D
## What the playground's rides share (the Zipline, the swings and the climbing wall, see Playground). A ride is one
## of the level's "usables": empty-handed, Pick up next to it grabs on. Like the Sled it then gets the stick
## (steer()), carries the body along each frame (carry()) and poses it (pose_overrides()); a heavy hit or a KO
## knocks the rider off (unseat()).
## While on a ride the body doesn't touch the level, and it passes through the other fighters. On every ride:
##   Kick: a two-footed kick out in front (on the climbing wall: a mule kick behind you). It's a heavy hit that
##   gets harder the faster you're going.
##   Punch: the SUPERMAN PUNCH. You let go and fly off fist first, with the ride's speed plus a push (a little
##   downward; hold down to dive steeply, up to fly higher). The first fighter the fist reaches is launched;
##   faster is harder.
##   Pick up lets go, Special lets go and fires the ultimate.

const MOUNT_COOLDOWN := 0.5       # after getting off (or being knocked off), before anyone can grab on
const KICK_TIME := 0.36
const KICK_WINDUP := 0.08         # the knees come up ...
const KICK_HOLD := 0.24           # ... and the feet are out until here (when they hit)
const KICK_REACH := 17.0          # a fighter's torso or head this close to the feet is kicked
const KICK_DAMAGE := Vector2(7.0, 16.0)        # at rest ... at KICK_FULL_SPEED
const KICK_KNOCK := Vector2(240.0, 560.0)
const KICK_FULL_SPEED := 450.0
const SUPER_BOOST := 230.0        # added along the facing when you let go for a Superman punch ...
const SUPER_AIM := [-170.0, 120.0, 260.0]   # ... and up/down: holding up, no direction, holding down (a dive)

var rider: Fighter = null
var level: Level

var _masks := {}                  # the rider's part -> collision_mask, while riding
var _mount_cooldown := 0.0
var _kick_t := -1.0               # >= 0: kicking, seconds since it started
var _kick_dir := 1.0              # which way it goes (x)
var _kicked: Array = []           # who this kick already hit (fighters and props)


func _ready() -> void:
	add_to_group("usables")


## Pick up next to it (Fighter, via the "usables" group) grabs on.
func can_use(f: Fighter) -> bool:
	return rider == null and _mount_cooldown <= 0.0 and f.alive and f.ride == null and f.weapon == null \
			and f.torso != null and not (f.ultimate and f.ultimate.is_running()) and _in_reach(f)


## Override: true if the fighter is close enough to grab it.
func _in_reach(_f: Fighter) -> bool:
	return false


func use(f: Fighter) -> void:
	_mount(f)


## The rider holds on: their body stops touching the level and the other fighters.
func _mount(f: Fighter) -> void:
	rider = f
	f.ride = self
	f.posture = Fighter.Posture.STAND
	_kick_t = -1.0
	_masks.clear()
	for part: RigidBody2D in f.parts.values():
		_masks[part] = part.collision_mask
		part.collision_mask = 0
	for other in _others(f):
		for a: RigidBody2D in f.parts.values():
			for b: RigidBody2D in other.parts.values():
				a.add_collision_exception_with(b)
	Audio.play_at("pickup", f.torso.global_position, -4.0, 0.8)


## Knocked off by a heavy hit or a KO (the hit then sends the body flying from where it was).
func unseat(f: Fighter) -> void:
	if f == rider:
		_get_off(Vector2.ZERO)


## A light hit on the rider (override to rock the ride).
func shove(_push: float) -> void:
	pass


func _get_off(push: Vector2) -> void:
	var f := rider
	rider = null
	_kick_t = -1.0
	_mount_cooldown = MOUNT_COOLDOWN
	if not is_instance_valid(f):
		_masks.clear()
		return
	f.ride = null
	for part: RigidBody2D in _masks:
		if is_instance_valid(part):
			part.collision_mask = _masks[part]
	_masks.clear()
	for other in _others(f):
		if f.spares(other):
			continue   # they pass through each other anyway
		for a: RigidBody2D in f.parts.values():
			for b: RigidBody2D in other.parts.values():
				if is_instance_valid(b):
					a.remove_collision_exception_with(b)
	if push != Vector2.ZERO:
		f.set_velocity(push)


func _others(f: Fighter) -> Array:
	return level.fighters().filter(func(o: Fighter) -> bool:
			return is_instance_valid(o) and o != f and o.torso != null)


func _physics_process(delta: float) -> void:
	if rider and not is_instance_valid(rider):
		rider = null
		_masks.clear()
	_mount_cooldown -= delta


## The buttons every ride shares. Returns true if the rider let go (the ride's own steering then stops).
## `velocity` is how fast the rider is moving right now (it carries over when they let go).
func _common_buttons(f: Fighter, velocity: Vector2, kick_dir: float) -> bool:
	if Input.is_action_just_pressed(f._act("special")) and f.ultimate and f.ultimate.can_start():
		_get_off(velocity * 0.5)
		f._start_ultimate()
		return true
	if Input.is_action_just_pressed(f._act("pickup")):
		_get_off(velocity)
		return true
	if Input.is_action_just_pressed(f._act("attack")) and _kick_t < 0.0:
		_superman(f, velocity)
		return true
	if Input.is_action_just_pressed(f._act("kick")) and _kick_t < 0.0:
		_kick_t = 0.0
		_kick_dir = kick_dir
		_kicked.clear()
		f._set_face("shout")
		Audio.play_at("whoosh_big", f.torso.global_position, -6.0)
	return false


## Let go and fly off fist first (see SupermanFlight).
func _superman(f: Fighter, velocity: Vector2) -> void:
	var dir := float(f.facing)
	var vertical := Input.get_axis(f._act("up"), f._act("down"))
	var aim: float = SUPER_AIM[0] if vertical < -0.5 else (SUPER_AIM[2] if vertical > 0.5 else SUPER_AIM[1])
	_get_off(Vector2.ZERO)
	var flight := SupermanFlight.new()
	flight.level = level
	flight.from = self
	level.add_child(flight)
	flight.start(f, velocity + Vector2(dir * SUPER_BOOST, aim))


## Holds the rider's torso at `at`, turned to `angle` (called after their pose, so it wins). Every part gets the
## same correction, so the limbs keep their swing relative to the torso (the pose).
func _hold_at(f: Fighter, at: Vector2, angle: float, delta: float) -> void:
	var fix: Vector2 = (at - f.torso.global_position) / maxf(delta, 0.001) - f.torso.linear_velocity
	for part: RigidBody2D in f.parts.values():
		part.linear_velocity += fix
	f._drive(f.torso, angle, 24.0, 0.7)


## Runs the kick: once the feet are out, whoever is near them takes it. `speed` is how fast the rider is going.
func _update_kick(f: Fighter, speed: float, delta: float) -> void:
	if _kick_t < 0.0:
		return
	_kick_t += delta
	if _kick_t >= KICK_TIME:
		_kick_t = -1.0
		return
	if _kick_t < KICK_WINDUP or _kick_t > KICK_HOLD:
		return
	var feet := _feet(f)
	var k := clampf(speed / KICK_FULL_SPEED, 0.0, 1.0)
	for other: Fighter in _others(f):
		if not other.alive or other in _kicked or other.ride is SupermanFlight or f.spares(other):
			continue
		var head: Vector2 = other.parts["Head"].global_position
		var reach := KICK_REACH * f._s
		if feet.distance_to(other.torso.global_position) > reach + 4.0 and feet.distance_to(head) > reach:
			continue
		_kicked.append(other)
		var knock := Vector2(_kick_dir * lerpf(KICK_KNOCK.x, KICK_KNOCK.y, k), -180.0 - 200.0 * k)
		if other.take_hit(lerpf(KICK_DAMAGE.x, KICK_DAMAGE.y, k), knock, other.torso, true, f, Fighter.Guard.HALF):
			continue
		other.daze(0.6 + 0.6 * k)
		Vfx.comic_word(level, feet + Vector2(0, -10), ["WHAM!", "BAF!", "TJAKKA!", "BOEM!"].pick_random(),
				f.stats.vfx_color, k > 0.5)
		Vfx.burst(level, feet, f.stats.vfx_color, 0.6 + k)
		Audio.play_at("punch_heavy", feet, -2.0)
		level.impact(1.0 + 2.0 * k, feet, f.stats.vfx_color)
	for prop in level.props:
		if prop.broken or prop in _kicked or not prop.rect().grow(6.0).has_point(feet):
			continue
		_kicked.append(prop)
		prop.damage(12.0 + 20.0 * k, Vector2(_kick_dir, -0.3), f)


## Where the rider's feet are (between the two shins' tips).
func _feet(f: Fighter) -> Vector2:
	var l: Vector2 = f.parts["LowerLegL"].to_global(Vector2(0, 5) * f._s)
	var r: Vector2 = f.parts["LowerLegR"].to_global(Vector2(0, 5) * f._s)
	return (l + r) / 2.0


## Both legs while kicking (pose angles: 0 = hanging down, PI/2 = straight ahead), or {} when not kicking.
## `back` kicks out behind instead (the mule kick off the climbing wall).
func _kick_pose(back := false) -> Dictionary:
	if _kick_t < 0.0:
		return {}
	var side := -1.0 if back else 1.0
	if _kick_t < KICK_WINDUP:   # knees up to the chest
		return {"UpperLegL": [side * 1.7, 40.0], "LowerLegL": [-side * 2.2, 40.0],
				"UpperLegR": [side * 1.8, 40.0], "LowerLegR": [-side * 2.2, 40.0]}
	if _kick_t < KICK_HOLD:     # both feet out
		return {"UpperLegL": [side * 1.45, 55.0], "LowerLegL": [0.0, 55.0],
				"UpperLegR": [side * 1.55, 55.0], "LowerLegR": [0.0, 55.0]}
	return {"UpperLegL": [side * 1.0, 30.0], "LowerLegL": [-side * 1.2, 30.0],
			"UpperLegR": [side * 1.1, 30.0], "LowerLegR": [-side * 1.2, 30.0]}


## The Superman punch: let go of a ride and fly fist first, arm straight out ahead, the body flat out and the
## legs trailing behind. It's a short "ride" of its own (Fighter.ride): no control while flying. The first
## fighter the fist (or the head) reaches is launched, harder the faster it's going; a prop is smashed. It ends
## on a hit, on landing, against a wall or after TIME.
class SupermanFlight extends Node2D:
	const TIME := 0.75
	const GLIDE := 0.45            # share of gravity it cancels: it flies flat for a bit
	const REACH := 18.0
	const DAMAGE := Vector2(9.0, 18.0)
	const KNOCK := Vector2(320.0, 760.0)
	const FULL_SPEED := 650.0
	const TRAIL := 0.03

	var level: Level
	var from: Node                  # the ride it left (no re-grabbing it mid-flight)
	var rider: Fighter
	var _t := 0.0
	var _trail := 0.0
	var _speed := 0.0

	func start(f: Fighter, velocity: Vector2) -> void:
		rider = f
		f.ride = self
		f.posture = Fighter.Posture.STAND
		if absf(velocity.x) > 1.0:
			f.facing = 1 if velocity.x > 0.0 else -1
		f.set_velocity(velocity)
		_speed = velocity.length()
		f._set_face("shout", 0.8)
		Vfx.comic_word(level, f.torso.global_position + Vector2(0, -26), ["SUPERMAN!", "HUP!", "JAAA!"].pick_random(),
				f.stats.vfx_color, false)
		Audio.play_at("whoosh_big", f.torso.global_position, -2.0, 0.8)

	func steer(_f: Fighter, _move: float, _vertical: float, _delta: float) -> void:
		pass

	func unseat(f: Fighter) -> void:
		if f == rider:
			_end()

	func shove(_push: float) -> void:
		pass

	func carry(f: Fighter, delta: float) -> void:
		_t += delta
		var v := f.torso.linear_velocity
		_speed = v.length()
		for part: RigidBody2D in f.parts.values():
			part.linear_velocity.y -= 980.0 * GLIDE * delta
		# Flat out: head first along the way it's flying (tilting down as it falls).
		var tilt := clampf(atan2(v.y, absf(v.x)), -0.6, 0.9) if absf(v.x) > 20.0 else 0.0
		f._drive(f.torso, f.facing * (PI / 2.0 + tilt), 30.0, 0.8)
		_trail -= delta
		if _trail <= 0.0 and _speed > 200.0:
			_trail = TRAIL
			Vfx.streak(level, f.torso.global_position, v, f.stats.vfx_color)
		if _check_hit(f):
			return
		if _t > TIME or (_t > 0.12 and f.grounded) or (_t > 0.08 and _speed < 60.0):
			for part: RigidBody2D in f.parts.values():   # a belly flop: it skids to a stop
				part.linear_velocity.x *= 0.4
			_end()

	func _fist(f: Fighter) -> Vector2:
		return f.parts["LowerArmR"].to_global(Vector2(0, 5) * f._s)

	func _check_hit(f: Fighter) -> bool:
		var fist := _fist(f)
		var head: Vector2 = f.parts["Head"].global_position
		var k := clampf(_speed / FULL_SPEED, 0.0, 1.0)
		for other: Fighter in level.fighters():
			if not is_instance_valid(other) or other == f or not other.alive or other.torso == null or f.spares(other):
				continue
			var near := INF
			for p: Vector2 in [fist, head, f.torso.global_position]:
				near = minf(near, minf(p.distance_to(other.torso.global_position), p.distance_to(other.parts["Head"].global_position)))
			if near > REACH * f._s:
				continue
			var dir := f.torso.linear_velocity.normalized() if _speed > 1.0 else Vector2(f.facing, 0)
			var knock := Vector2(signf(dir.x) if absf(dir.x) > 0.1 else float(f.facing), 0) * lerpf(KNOCK.x, KNOCK.y, k) \
					+ Vector2(0, -220.0 - 220.0 * k)
			var blocked := other.take_hit(lerpf(DAMAGE.x, DAMAGE.y, k), knock, other.torso, true, f, Fighter.Guard.HALF)
			if not blocked:
				other.daze(0.8 + 0.6 * k)
				Vfx.comic_word(level, fist + Vector2(0, -12), ["POW!", "KAPOW!", "SUPER!", "BAM!"].pick_random(), f.stats.vfx_color,
						true)
				Vfx.burst(level, fist, f.stats.vfx_color, 1.0 + k)
				Audio.play_at("punch_heavy", fist, 0.0, 0.9)
				level.impact(1.5 + 2.5 * k, fist, f.stats.vfx_color)
			for part: RigidBody2D in f.parts.values():   # the puncher stops dead and drops
				part.linear_velocity *= 0.25
			_end()
			return true
		for prop in level.props:
			if not prop.broken and prop.rect().grow(4.0).has_point(fist):
				prop.damage(20.0 + 30.0 * k, Vector2(f.facing, -0.2), f)
		return false

	## Superman pose: the punching arm straight out past the head, the other along the side, legs straight back.
	## (Pose angles are relative to the torso, and the torso is flat out: PI points the arm ahead of the head.)
	func pose_overrides(_f: Fighter) -> Dictionary:
		return {"UpperArmR": [PI, 50.0], "LowerArmR": [0.0, 50.0],
				"UpperArmL": [0.3, 30.0], "LowerArmL": [0.2, 30.0],
				"UpperLegL": [-0.12, 30.0], "LowerLegL": [-0.1, 30.0],
				"UpperLegR": [0.08, 30.0], "LowerLegR": [-0.2, 30.0]}

	func _end() -> void:
		if is_instance_valid(rider) and rider.ride == self:
			rider.ride = null
		rider = null
		queue_free()

	func _physics_process(_delta: float) -> void:
		if rider == null or not is_instance_valid(rider) or not rider.alive:
			_end()
