class_name Sled
extends Node2D
## A wooden sled (an old Dutch "slee": steamed-wood runners shod with iron, slatted seat, a red tow rope) that
## any fighter can ride. Stand next to it and press Pick up (empty-handed) to sit on it.
## It runs its own little physics along the level's floor: gravity pulls it down slopes, snow slows it a bit and
## ice hardly at all, and when the floor drops away faster than it falls (the top of a ramp) it takes off.
## Riding: the stick pushes off with your hands (slowly, and only up to a walking pace) and turns it round when
## it's nearly stopped; down digs your heels in to brake; jump hops the sled (in the air, jump bails out);
## attack still punches; Pick up gets off; Special gets off and fires the ultimate.
## Going fast, it rams whoever is in front: a heavy hit that gets harder with speed. It smashes props too.
## A heavy hit knocks the rider off and the sled slides on alone. An empty sled can be punched or kicked along,
## into someone. It goes back to where it started at the start of each round, or when it's lost off the stage.

const GRAVITY := 980.0
const SNOW_FRICTION := 0.07       # share of gravity that slows it on snow ...
const ICE_FRICTION := 0.012       # ... and on ice (a floor with a "traction" meta below 1)
const BRAKE_FRICTION := 0.6       # heels dug in
const PUSH_ACCEL := 220.0         # pushing off with the hands ...
const PUSH_SPEED := 110.0         # ... up to this speed
const TURN_SPEED := 40.0          # slower than this, the stick turns the sled round
const MAX_SPEED := 620.0
const HOP_SPEED := 300.0
const BAIL_SPEED := 280.0
const MOUNT_RANGE := 26.0
const MOUNT_COOLDOWN := 0.5       # after getting off (or being knocked off), before anyone can get on
const RAM_SPEED := 130.0          # faster than this, it hurts whoever it runs into
const RAM_REHIT := 0.6
const RAM_KEEP := 0.7             # share of the speed it keeps after ramming someone
const PROP_KEEP := 0.6
const PUNCH_SHOVE := 170.0        # an empty sled punched along ...
const KICK_SHOVE := 300.0         # ... or kicked
const LOST_TIME := 1.5            # off the stage this long: it comes back to its start
const HALF := 17.0                # half the length of the runners
const SEAT := Vector2(-2.0, -17.0) # where the rider's torso sits, relative to the ground point (facing right)

const WOOD := Color("a8703e")
const WOOD_LIT := Color("cf9558")
const WOOD_DARK := Color("6e4424")
const IRON := Color("3a3e46")
const ROPE := Color("c8323a")
const SNOW := Color("f6faff")
const INK := Color("241a18")

## What a ride built on the sled (the Kliko) can change.
var push_accel := PUSH_ACCEL
var push_speed := PUSH_SPEED
var roll_friction := SNOW_FRICTION   # on its usual floor (ice still uses ICE_FRICTION)
var seat_offset := SEAT
var spray := SNOW                 # the bits it kicks up
var ram_words: Array = ["WHAM!", "SLEE!", "BOINK!", "SCHUIF!"]
var ram_color := Color("bfe6ff")

var dir := 1                      # which way the front points
var speed := 0.0                  # along the floor (signed, + = right), while grounded
var velocity := Vector2.ZERO      # while in the air
var grounded := true
var rider: Fighter = null
var home := Vector2.ZERO
var level: Level

var _normal := Vector2.UP
var _floor: Object = null
var _masks := {}                  # the rider's part -> collision_mask, while riding
var _rammed := {}                 # Fighter or Destructible -> time it was last hit
var _mount_cooldown := 0.0
var _lost := 0.0
var _last_pusher: Fighter = null  # who sent an empty sled off (gets the credit if it hits someone)
var _spray := 0.0
var _rattle := 0.0                # shakes the art after a ram
var _art: Node2D
var _hurtbox: Hurtbox


## What attacks and thrown things touch: an empty sled is shoved along by them.
class Hurtbox extends StaticBody2D:
	var sled: Sled

	func struck(by: Fighter, dir: Vector2, move: Dictionary) -> void:
		sled.shove_by(by, dir, KICK_SHOVE if float(move.get("damage", 1.0)) > 1.0 else PUNCH_SHOVE)

	func damage(amount: float, dir: Vector2, by: Node = null) -> void:
		sled.shove_by(by as Fighter, dir, clampf(amount * 18.0, 80.0, 320.0))


func _ready() -> void:
	add_to_group("usables")
	z_index = -2
	home = position
	_art = Node2D.new()
	_art.draw.connect(_paint)
	add_child(_art)
	_hurtbox = Hurtbox.new()
	_hurtbox.sled = self
	_hurtbox.collision_layer = Destructible.PROP_LAYER
	_hurtbox.collision_mask = 0
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2(HALF * 2.0 + 6.0, 16.0)
	shape.shape = box
	shape.position = Vector2(0, -7)
	_hurtbox.add_child(shape)
	add_child(_hurtbox)


## A new round: back at the start, empty.
func reset() -> void:
	if rider:
		_get_off(Vector2.ZERO)
	position = home
	speed = 0.0
	velocity = Vector2.ZERO
	grounded = false
	rotation = 0.0
	_lost = 0.0
	_last_pusher = null
	_rammed.clear()


# --- Getting on and off ------------------------------------------------------------

## Pick up next to it (Fighter, via the "usables" group) climbs on.
func can_use(f: Fighter) -> bool:
	return rider == null and _mount_cooldown <= 0.0 and f.alive and f.ride == null and f.weapon == null \
			and not (f.ultimate and f.ultimate.is_running()) \
			and f._feet().distance_to(global_position) < MOUNT_RANGE + 8.0 and absf(f._feet().y - global_position.y) < 20.0


func use(f: Fighter) -> void:
	rider = f
	f.ride = self
	f.posture = Fighter.Posture.STAND
	if absf(speed) < TURN_SPEED:
		dir = f.facing
	f.facing = dir
	# The sled touches the level for them, and they pass through the others (the sled rams them instead).
	# They can still be hit.
	_masks.clear()
	for part: RigidBody2D in f.parts.values():
		_masks[part] = part.collision_mask
		part.collision_mask = 0
	for other in _others(f):
		for a: RigidBody2D in f.parts.values():
			for b: RigidBody2D in other.parts.values():
				a.add_collision_exception_with(b)
	Vfx.sparks(level, global_position + Vector2(0, -4), spray, 5, 80.0, Vector2.UP)
	Audio.play_at("pickup", global_position, -4.0, 0.8)


## Knocked off by a heavy hit or a KO (the hit then sends the body flying from where it sat).
func unseat(f: Fighter) -> void:
	if f == rider:
		_get_off(Vector2.ZERO)


func _get_off(push: Vector2) -> void:
	var f := rider
	rider = null
	_mount_cooldown = MOUNT_COOLDOWN
	_rammed[f] = Time.get_ticks_msec() / 1000.0 + 0.4   # it doesn't run over whoever just got off it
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


# --- Riding --------------------------------------------------------------------------

## The rider's stick and buttons (called by the rider while they can act).
func steer(f: Fighter, move: float, vertical: float, delta: float) -> void:
	if Input.is_action_just_pressed(f._act("special")) and f.ultimate and f.ultimate.can_start():
		_get_off(Vector2(speed, -120.0))
		f._start_ultimate()
		return
	if Input.is_action_just_pressed(f._act("pickup")):
		_get_off(Vector2(speed * 0.8, -160.0))
		Audio.play_at("jump", f._feet(), -8.0)
		return
	if Input.is_action_just_pressed(f._act("jump")):
		if grounded:
			grounded = false
			velocity = _tangent() * speed + Vector2(0, -HOP_SPEED)
			Vfx.dust(level, global_position, 4, 0.8)
			Audio.play_at("jump", global_position, -6.0, 0.9)
		else:   # bail out mid-air: the sled flies on without you
			_get_off(Vector2(velocity.x * 0.5, -BAIL_SPEED))
			f._jumps_used = 1
			Vfx.air_ring(level, f._feet(), f.stats.vfx_color)
			Audio.play_at("double_jump", f._feet(), -6.0)
			return
	if Input.is_action_just_pressed(f._act("attack")):
		f._start_move("punch", vertical)
	if not grounded:
		return
	if absf(move) > 0.3:
		var want := 1 if move > 0.0 else -1
		if want != dir and absf(speed) < TURN_SPEED:
			dir = want
		# Pushing off with the hands: it only helps up to a walking pace.
		if speed * want < push_speed:
			speed = move_toward(speed, want * push_speed, push_accel * absf(move) * delta)
	if vertical > 0.5 and absf(speed) > 1.0:
		speed = move_toward(speed, 0.0, GRAVITY * BRAKE_FRICTION * delta)
		_spray -= delta
		if _spray <= 0.0 and absf(speed) > 40.0:
			_spray = 0.06
			Vfx.sparks(level, global_position + Vector2(-signf(speed) * HALF, -2), spray, 2, 90.0,
					Vector2(signf(speed), -0.6))
	f.facing = dir


## Carries the rider's body along on the seat (called after their pose, so it wins).
func carry(f: Fighter, delta: float) -> void:
	var seat := global_position + (seat_offset * Vector2(dir, 1) * f._s).rotated(rotation)
	# Every part gets the same correction, so the limbs keep their swing relative to the torso (the pose).
	var fix: Vector2 = (seat - f.torso.global_position) / maxf(delta, 0.001) - f.torso.linear_velocity
	for part: RigidBody2D in f.parts.values():
		part.linear_velocity += fix
	f._drive(f.torso, rotation - dir * 0.15, 20.0, 0.6)   # sat up, leaning back a little, tilting with the slope


## Sat on the sled, legs out in front, hands on the rope.
## (Angles: 0 = hanging down, PI/2 = straight ahead, PI = straight up; a forearm's is relative to its upper arm.)
func pose_overrides(f: Fighter) -> Dictionary:
	var pose := {"UpperLegL": [1.55, 40.0], "LowerLegL": [-0.25, 40.0],
			"UpperLegR": [1.45, 40.0], "LowerLegR": [-0.35, 40.0]}
	if not f.is_attacking():
		var fast := clampf(absf(speed) / 400.0, 0.0, 1.0)
		pose["UpperArmL"] = [1.0 + fast * 0.3, 30.0]
		pose["LowerArmL"] = [0.5, 30.0]
		if f.weapon == null:
			pose["UpperArmR"] = [0.9 + fast * 2.0, 30.0]   # one arm goes up in the air when it's going fast
			pose["LowerArmR"] = [0.4 - fast * 0.3, 30.0]
	return pose


# --- The replay (see Replay) ----------------------------------------------------------

## What the drawing needs besides the place.
func replay_state() -> Array:
	return [dir, speed, grounded, rider]


func show_replay(state: Array) -> void:
	dir = state[0]
	speed = state[1]
	grounded = state[2]
	rider = state[3] if is_instance_valid(state[3]) else null
	_art.queue_redraw()


# --- Physics -----------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if rider and not is_instance_valid(rider):
		rider = null
		_masks.clear()
	_mount_cooldown -= delta
	_rattle = maxf(0.0, _rattle - delta * 4.0)
	if grounded:
		_slide(delta)
	else:
		_fly(delta)
	_ram()
	_check_lost(delta)
	_hurtbox.position = Vector2.ZERO
	_art.queue_redraw()


func _slide(delta: float) -> void:
	var t := _tangent()
	var icy := is_instance_valid(_floor) and _floor.has_meta("traction") and float(_floor.get_meta("traction")) < 1.0
	speed += GRAVITY * t.y * delta   # downhill pulls it along
	var friction := GRAVITY * absf(_normal.y) * (ICE_FRICTION if icy else roll_friction)
	speed = move_toward(speed, 0.0, friction * delta)
	speed = clampf(speed, -MAX_SPEED, MAX_SPEED)
	if absf(speed) > TURN_SPEED and rider == null:
		dir = 1 if speed > 0.0 else -1
	# Bump into a wall (or the van): a thud and a bounce back.
	if absf(speed) > 1.0 and _wall(signf(speed)):
		if absf(speed) > 120.0:
			Audio.play_at("clunk", global_position, -4.0)
			_rattle = 1.0
		speed = -speed * 0.35
	var step := t * speed * delta
	var ahead := global_position + step
	var hit := _ground(ahead, 12.0, 14.0)
	if hit.is_empty() or hit.position.y > ahead.y + 3.0:
		# The floor drops away faster than it follows it: off the edge or off the lip of a ramp.
		grounded = false
		velocity = t * speed
		global_position = ahead
		return
	global_position = hit.position
	_set_floor(hit, delta)
	if absf(speed) > 160.0 and Engine.get_physics_frames() % 3 == 0:
		Vfx.sparks(level, global_position + Vector2(-signf(speed) * HALF, -1), spray if not icy else Color("e8f6ff"),
				1, 60.0, Vector2(-signf(speed), -0.8))


func _fly(delta: float) -> void:
	velocity.y += GRAVITY * delta
	var to := global_position + velocity * delta
	var hit := _ground(to, maxf(4.0, -velocity.y * delta + 6.0), 2.0)
	if velocity.y >= 0.0 and not hit.is_empty():
		global_position = hit.position
		grounded = true
		var n: Vector2 = hit.normal
		var t := Vector2(-n.y, n.x)
		speed = velocity.dot(t)
		if velocity.y > 260.0:
			Vfx.dust(level, global_position, 3 + int(velocity.y / 150.0), 0.8)
			Audio.play_at("land", global_position, -6.0, 0.8)
			_rattle = 0.6
		_set_floor(hit, delta)
		return
	global_position = to
	var tilt := clampf(atan2(velocity.y, absf(velocity.x)) * (1.0 if velocity.x >= 0.0 else -1.0), -0.5, 0.5)
	rotation = lerp_angle(rotation, tilt * 0.5, minf(1.0, delta * 6.0))   # nose down as it falls


func _set_floor(hit: Dictionary, delta: float) -> void:
	_normal = hit.normal
	_floor = hit.collider
	rotation = lerp_angle(rotation, _normal.angle() + PI / 2.0, minf(1.0, delta * 18.0))


## Along the floor, pointing right.
func _tangent() -> Vector2:
	return Vector2(-_normal.y, _normal.x)


## The level's floor under `at` (from `up` above it to `down` below it). Props and one-way platforms don't count:
## it runs into props (smashing them) and under platforms.
func _ground(at: Vector2, up: float, down: float) -> Dictionary:
	var query := PhysicsRayQueryParameters2D.create(at + Vector2(0, -up), at + Vector2(0, down), Fighter.WORLD_LAYER,
			_skip())
	return get_world_2d().direct_space_state.intersect_ray(query)


func _wall(side: float) -> bool:
	var from := global_position + Vector2(0, -6).rotated(rotation)
	var query := PhysicsRayQueryParameters2D.create(from, from + Vector2(side * (HALF + 3.0), 0), Fighter.WORLD_LAYER,
			_skip())
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	return not hit.is_empty() and absf(hit.normal.x) > 0.7


func _skip() -> Array[RID]:
	var rids: Array[RID] = []
	for p in level.one_way_platforms:
		rids.append(p.get_rid())
	for prop in level.props:
		rids.append(prop.get_rid())
	return rids


## Lost off the stage (or someone rode it off): it turns up back at its start.
func _check_lost(delta: float) -> void:
	if level.kill_rect.grow(-20.0).has_point(global_position):
		_lost = 0.0
		return
	if rider:
		return   # (the rider is rung out first)
	_lost += delta
	if _lost > LOST_TIME:
		reset()
		Vfx.sparks(level, global_position + Vector2(0, -8), spray, 8, 120.0, Vector2.UP)


# --- Ramming -----------------------------------------------------------------------

func _moving() -> Vector2:
	return _tangent() * speed if grounded else velocity


func _ram() -> void:
	var v := _moving()
	var fast := v.length()
	if fast < RAM_SPEED:
		return
	var side := signf(v.x) if absf(v.x) > 1.0 else float(dir)
	var now := Time.get_ticks_msec() / 1000.0
	var by: Fighter = rider if rider else (_last_pusher if is_instance_valid(_last_pusher) else null)
	for f: Fighter in level.fighters():
		if not is_instance_valid(f) or f == rider or not f.alive or f.torso == null or f.ride != null:
			continue
		if now - float(_rammed.get(f, -10.0)) < RAM_REHIT:
			continue
		var d := f.torso.global_position - global_position
		if d.x * side < -HALF * 0.6 or d.x * side > HALF + 14.0 or d.y < -46.0 or d.y > 10.0:
			continue
		_rammed[f] = now
		var damage := clampf(fast * 0.045, 6.0, 20.0)
		var knock := Vector2(side * (220.0 + fast * 0.7), -240.0 - fast * 0.35)
		if f.take_hit(damage, knock, f.torso, true, by, Fighter.Guard.HALF):
			continue
		Vfx.comic_word(level, f.torso.global_position + Vector2(0, -24), ram_words.pick_random(),
				ram_color, fast > 300.0)
		Vfx.sparks(level, f.torso.global_position, spray, 8, 200.0, Vector2(side, -0.6))
		Audio.play_at("punch_heavy", f.torso.global_position, -2.0, 0.9)
		level.impact(clampf(fast / 200.0, 1.0, 3.0), f.torso.global_position, spray)
		_slow(RAM_KEEP)
	var front := Rect2(global_position + Vector2(-HALF - 4.0, -18.0), Vector2(HALF * 2.0 + 8.0, 18.0))
	for prop in level.props:
		if prop.broken or now - float(_rammed.get(prop, -10.0)) < RAM_REHIT:
			continue
		if front.intersects(prop.rect()):
			_rammed[prop] = now
			prop.damage(fast * 0.12, Vector2(side, -0.3), by)
			_slow(PROP_KEEP if prop.max_hp > 10.0 else 0.92)   # a cone or a pot hardly slows it


func _slow(keep: float) -> void:
	speed *= keep
	velocity.x *= keep
	_rattle = 1.0


## An empty sled punched, kicked or hit by something thrown slides off that way.
func shove_by(by: Fighter, blow: Vector2, amount: float) -> void:
	if rider:
		return
	var side := signf(blow.x) if absf(blow.x) > 0.01 else float(dir)
	if grounded:
		speed = side * maxf(absf(speed), amount) if signf(speed) == side else side * amount
	else:
		velocity.x = side * amount
	dir = int(side)
	_last_pusher = by
	_rattle = 1.0
	Audio.play_at("clunk", global_position, -4.0, 1.1)
	Vfx.sparks(level, global_position + Vector2(-side * HALF, -6), spray, 4, 120.0, Vector2(side, -0.5))


## A light hit on the rider shoves the sled instead of knocking them off.
func shove(push: float) -> void:
	if grounded:
		speed += push * 0.6
	else:
		velocity.x += push * 0.6
	_rattle = 0.6


# --- Art ---------------------------------------------------------------------------

## Drawn facing +x and flipped with `dir`; the ground point is (0, 0).
func _paint() -> void:
	var ci := _art
	var shake := sin(Time.get_ticks_msec() * 0.08) * _rattle * 1.2
	ci.draw_set_transform(Vector2(0, shake * 0.5), 0.0, Vector2(dir, 1))
	# The contact shadow (only on the floor).
	if grounded:
		ci.draw_rect(Rect2(-HALF - 1, -1, HALF * 2.0 + 2.0, 2), Color(0.3, 0.4, 0.55, 0.25))
	# The runners: wood curling up at the front, shod with iron underneath.
	for side in [0.0, -2.0]:   # (the far runner, a little higher and darker, then the near one)
		var col: Color = WOOD_DARK if side < 0.0 else WOOD
		var pts := PackedVector2Array()
		pts.append(Vector2(-HALF, -2 + side))
		pts.append(Vector2(HALF - 4, -2 + side))
		for k in 6:   # the curl at the front
			var a := -PI / 2.0 + k * PI / 5.0
			pts.append(Vector2(HALF - 4 + cos(a) * 5.0, -7 + side - sin(a) * 5.0))
		ci.draw_polyline(pts, INK, 3.4)
		ci.draw_polyline(pts, col, 2.0)
		ci.draw_line(Vector2(-HALF, -1 + side), Vector2(HALF - 4, -1 + side), IRON, 1.0)
	# The posts from runners to the seat.
	for x in [-12.0, -2.0, 8.0]:
		SuburbArt.box(ci, Rect2(x, -9, 3, 7), WOOD_DARK)
	# The slatted seat.
	SuburbArt.box(ci, Rect2(-HALF - 1, -12, HALF * 2.0 - 2.0, 4), WOOD)
	for x in [-11.0, -3.0, 5.0]:
		ci.draw_rect(Rect2(x, -12, 1, 4), WOOD_DARK)
	ci.draw_rect(Rect2(-HALF, -12, HALF * 2.0 - 4.0, 1), WOOD_LIT)
	# A crust of snow on the seat when nobody's on it.
	if rider == null:
		ci.draw_rect(Rect2(-HALF + 2, -13, 12, 1), SNOW)
		ci.draw_rect(Rect2(-2, -13, 8, 1), SNOW)
	# The red tow rope from the front curl, hanging down (held by the rider, see pose_overrides).
	var front := Vector2(HALF - 1, -9)
	if rider:
		var hand: Vector2 = ci.to_local(rider.parts["LowerArmL"].global_position) - Vector2(0, shake * 0.5)
		hand.x *= dir   # (into the flipped drawing space)
		ci.draw_line(front, hand, ROPE, 1.2)
	else:
		var sway := sin(Time.get_ticks_msec() * 0.003) * 1.5
		ci.draw_polyline(PackedVector2Array([front, front + Vector2(5 + sway, 4), front + Vector2(3 + sway, 9),
				front + Vector2(6 + sway, 10)]), ROPE, 1.2)
	ci.draw_set_transform(Vector2.ZERO)
