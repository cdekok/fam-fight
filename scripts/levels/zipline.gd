class_name Zipline
extends PlaygroundRide
## The playground's kabelbaan (from the photo): a steel cable from the top of a tall blue post down across the
## whole playground to a low end post, with a little trolley on it and a T-handle hanging from the trolley.
## Jump up to the handle (from the start tower, or anywhere under the cable) and press Pick up to grab it. You
## hang by your hands and whizz down the cable, faster and faster, swinging under it. At the end the trolley
## slams into the rubber buffer and you swing up; it rolls back a little and stops.
##   Stick: swing your legs (pump the swing), or turned toward the top while slow, pull yourself back up the
##   cable hand over hand. Jump lets go with a hop (the double jump is still left). Kick: a two-footed kick into
##   whoever is ahead. Punch: the Superman punch (see PlaygroundRide). Pick up lets go.
## An empty trolley is pulled back up to the top by its rope (like the kids do), a moment after it's let go.

const GRAVITY := 980.0
const ZIP := 1.7                  # gravity along the cable is multiplied by this: it's a fast cable
const DRAG := 0.12                # share of the speed lost per second rolling
const MAX_SPEED := 560.0
const PULL_SPEED := 70.0          # hand over hand back up the cable
const PULL_ACCEL := 260.0
const RETURN_SPEED := 120.0       # an empty trolley pulled back to the top
const RETURN_DELAY := 1.2
const BUFFER := 16.0              # the trolley stops this far from the end anchor
const BOUNCE := 0.22              # share of the speed it bounces back off the buffer with
const HANG := 15.0                # trolley -> handle
const ARMS := 27.0                # handle -> torso centre, hanging (at body_scale 1)
const SWING_DAMP := 1.4
const PUMP := 7.0                 # rad/s^2 from the stick
const MAX_SWING := 1.25
const GRAB_X := 18.0              # how close (sideways) the torso has to be to grab the handle
const GRAB_Y := Vector2(8.0, 52.0) # how far below the handle the torso can be

const STEEL := Color("4a4e56")
const STEEL_LIT := Color("9aa2ac")
const BLUE := Color("2a4cc0")
const BLUE_DARK := Color("1c3488")
const BLUE_LIT := Color("4a72e0")
const RUBBER := Color("26262c")
const ROPE := Color("d8c8a0")
const INK := Color("1e1820")

var top := Vector2.ZERO           # the cable's anchors
var bottom := Vector2.ZERO
var s := 0.0                      # how far the trolley is along the cable from the top
var speed := 0.0                  # along the cable (+ = downhill)
var swing := 0.0                  # the hanger's angle (0 = straight down, + = swung toward +x)
var swing_speed := 0.0

var _dir := Vector2.RIGHT         # down the cable
var _len := 0.0
var _idle := 0.0
var _whirr := 0.0
var _prev_vel := Vector2.ZERO
var _rattle := 0.0
var _art: Node2D
var _hurtbox: Hurtbox


## What punches and thrown things touch: an empty handle swings away from them.
class Hurtbox extends StaticBody2D:
	var zip: Zipline

	func struck(_by: Fighter, dir: Vector2, _move: Dictionary) -> void:
		zip.swing_speed += signf(dir.x) * 4.0

	func damage(_amount: float, dir: Vector2, _by: Node = null) -> void:
		zip.swing_speed += signf(dir.x) * 4.0


func setup(from: Vector2, to: Vector2) -> void:
	top = from
	bottom = to
	_len = top.distance_to(bottom)
	_dir = (bottom - top) / _len


func _ready() -> void:
	super._ready()
	z_index = -2
	_art = Node2D.new()
	_art.draw.connect(_paint)
	add_child(_art)
	_hurtbox = Hurtbox.new()
	_hurtbox.zip = self
	_hurtbox.collision_layer = Destructible.PROP_LAYER
	_hurtbox.collision_mask = 0
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2(16, 10)
	shape.shape = box
	_hurtbox.add_child(shape)
	add_child(_hurtbox)
	reset()


func reset() -> void:
	if rider:
		_get_off(Vector2.ZERO)
	s = 0.0
	speed = 0.0
	swing = 0.0
	swing_speed = 0.0
	_idle = 0.0


## For the replay (see Replay): what the drawing needs.
func replay_state() -> Array:
	return [s, swing, rider]


func show_replay(state: Array) -> void:
	s = state[0]
	swing = state[1]
	rider = state[2] if is_instance_valid(state[2]) else null
	_art.queue_redraw()


func trolley() -> Vector2:
	return top + _dir * s


func handle() -> Vector2:
	return trolley() + Vector2(sin(swing), cos(swing)) * HANG


func velocity() -> Vector2:
	return _dir * speed


# --- Grabbing on and letting go ----------------------------------------------------

func _in_reach(f: Fighter) -> bool:
	var d := f.torso.global_position - handle()
	return absf(d.x) < GRAB_X * f._s + 4.0 and d.y > GRAB_Y.x and d.y < GRAB_Y.y * f._s + 6.0


func use(f: Fighter) -> void:
	_mount(f)
	_idle = 0.0
	if speed < 0.0:
		speed = 0.0   # (it was being pulled back up)
	# Grabbing on mid-jump swings you on: the body's sideways speed goes into the swing.
	var arm := (HANG + ARMS * f._s)
	swing = clampf(atan2(f.torso.global_position.x - trolley().x, f.torso.global_position.y - trolley().y), -0.6, 0.6)
	swing_speed = clampf((f.torso.linear_velocity.x - velocity().x) / arm, -3.0, 3.0)
	speed = maxf(speed, f.torso.linear_velocity.dot(_dir) * 0.5)
	f.facing = 1 if _dir.x > 0.0 else -1
	Audio.play_at("clunk", trolley(), -8.0, 1.4)


## The hanger's speed right now: the trolley's plus the swing's.
func _rider_velocity() -> Vector2:
	var arm := HANG + ARMS * (rider._s if rider else 1.0)
	return velocity() + Vector2(cos(swing), -sin(swing)) * swing_speed * arm


func _get_off(push: Vector2) -> void:
	_idle = 0.0
	super._get_off(push)


# --- Riding --------------------------------------------------------------------------

func steer(f: Fighter, move: float, _vertical: float, delta: float) -> void:
	var v := _rider_velocity()
	if Input.is_action_just_pressed(f._act("jump")):
		_get_off(v + Vector2(0, -260.0))
		f._jumps_used = 1
		Vfx.air_ring(level, f._feet(), f.stats.vfx_color)
		Audio.play_at("jump", f._feet(), -6.0)
		return
	if _common_buttons(f, v, float(f.facing)):
		return
	if absf(move) > 0.3:
		swing_speed += move * PUMP * delta
		var uphill := -signf(_dir.x)
		if signf(move) == uphill and speed < PULL_SPEED * 0.5:
			speed = move_toward(speed, -PULL_SPEED, PULL_ACCEL * delta)   # hand over hand back up
			if s > 1.0 and Engine.get_physics_frames() % 20 == 0:
				Audio.play_at("step", trolley(), -14.0, 1.6)
		if speed < 20.0 and _kick_t < 0.0:
			f.facing = 1 if move > 0.0 else -1


func carry(f: Fighter, delta: float) -> void:
	var arm := HANG + ARMS * f._s
	var at := trolley() + Vector2(sin(swing), cos(swing)) * arm
	_hold_at(f, at, -swing, delta)
	_update_kick(f, _rider_velocity().length(), delta)


## Hanging by both hands from the handle; the legs trail behind the faster it goes, and kick out in front.
func pose_overrides(f: Fighter) -> Dictionary:
	var pose := {"UpperArmL": [PI - 0.08, 40.0], "LowerArmL": [0.05, 40.0],
			"UpperArmR": [PI + 0.08, 40.0], "LowerArmR": [-0.05, 40.0]}
	var kick := _kick_pose()
	if not kick.is_empty():
		pose.merge(kick, true)
		return pose
	var fast := clampf(absf(speed) / 400.0, 0.0, 1.0) * (1.0 if signf(speed * _dir.x) == float(f.facing) else -1.0)
	var pump := clampf(swing_speed * 0.25, -0.6, 0.6) * f.facing
	pose["UpperLegL"] = [-0.25 * fast + pump + 0.15, 25.0]
	pose["LowerLegL"] = [-0.5, 25.0]
	pose["UpperLegR"] = [-0.35 * fast + pump - 0.05, 25.0]
	pose["LowerLegR"] = [-0.25, 25.0]
	return pose


func shove(push: float) -> void:
	swing_speed += push * 0.01


# --- Physics -----------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	_rattle = maxf(0.0, _rattle - delta * 3.0)
	if rider == null:
		# Empty, it's too light to run on its own: it coasts to a stop, then gets pulled back up to the top.
		_idle += delta
		if _idle > RETURN_DELAY and s > 0.0:
			speed = move_toward(speed, -RETURN_SPEED, 400.0 * delta)
		else:
			speed = move_toward(speed, 0.0, 300.0 * delta)
	else:
		speed += GRAVITY * ZIP * _dir.y * delta
	speed -= speed * DRAG * delta
	speed = clampf(speed, -MAX_SPEED, MAX_SPEED)
	s += speed * delta
	if s >= _len - BUFFER:
		s = _len - BUFFER
		if speed > 60.0:
			Audio.play_at("clunk", trolley(), -2.0 + minf(speed / 100.0, 4.0), 0.7)
			Vfx.dust(level, trolley(), 3, 0.5)
			_rattle = 1.0   # (the hanger swings up as it stops dead: see _swing)
		speed = -speed * BOUNCE if speed > 30.0 else 0.0
	if s <= 0.0:
		s = 0.0
		if speed < -40.0:
			Audio.play_at("clunk", trolley(), -8.0, 1.2)
		speed = maxf(speed, 0.0)
	_swing(delta)
	_whirr -= delta
	if absf(speed) > 120.0 and _whirr <= 0.0:
		_whirr = 0.32
		Audio.play_at("zip_whirr", trolley(), -14.0 + minf(absf(speed) / 60.0, 8.0), 0.7 + absf(speed) / 700.0)
	_hurtbox.position = handle() + Vector2(0, 4)
	_art.queue_redraw()


## The hanger is a pendulum under the trolley: the trolley speeding up or slowing down swings it.
func _swing(delta: float) -> void:
	var arm := HANG + (ARMS * rider._s if rider else 6.0)
	var vel := velocity()
	var accel := (vel - _prev_vel) / maxf(delta, 0.001)
	_prev_vel = vel
	var acc := (-accel.x * cos(swing) - (GRAVITY - accel.y) * sin(swing)) / arm
	swing_speed = clampf(swing_speed + acc * delta, -7.0, 7.0)
	swing_speed -= swing_speed * SWING_DAMP * delta
	swing += swing_speed * delta
	if absf(swing) > MAX_SWING:
		swing = signf(swing) * MAX_SWING
		swing_speed *= -0.3


# --- Art ---------------------------------------------------------------------------

func _paint() -> void:
	var ci := _art
	var t := trolley()
	# The cable: pulled down a little where the trolley is.
	var sag := 3.0 if rider else 1.0
	var mid := t + Vector2(0, sag)
	for pts: Array in [[top, mid], [mid, bottom]]:
		ci.draw_line(pts[0], pts[1], INK, 2.6)
		ci.draw_line(pts[0], pts[1], STEEL, 1.6)
	ci.draw_line(top + Vector2(0, -0.5), mid + Vector2(0, -0.5), Color(STEEL_LIT, 0.5), 1.0)
	# The rubber buffer near the end.
	var buf := top + _dir * (_len - BUFFER + 7.0)
	var ang := _dir.angle()
	ci.draw_set_transform(buf, ang, Vector2.ONE)
	SuburbArt.box(ci, Rect2(-5, -4, 10, 8), RUBBER)
	ci.draw_rect(Rect2(-4, -3, 8, 1), Color(1, 1, 1, 0.15))
	# The trolley: a steel box with two pulleys riding on the cable.
	var shake := sin(Time.get_ticks_msec() * 0.07) * _rattle
	ci.draw_set_transform(t + Vector2(0, shake), ang, Vector2.ONE)
	SuburbArt.box(ci, Rect2(-8, -3, 16, 8), BLUE)
	ci.draw_rect(Rect2(-7, -2, 14, 1), BLUE_LIT)
	var spin := s * 0.4
	for x in [-5.0, 5.0]:
		ci.draw_circle(Vector2(x, -1), 3.0, INK)
		ci.draw_circle(Vector2(x, -1), 2.2, STEEL_LIT)
		ci.draw_line(Vector2(x, -1), Vector2(x, -1) + Vector2(cos(spin), sin(spin)) * 2.0, INK, 1.0)
	ci.draw_set_transform(Vector2.ZERO)
	# The chain down to the T-handle.
	var h := handle()
	var down := (h - t).normalized()
	ci.draw_line(t + Vector2(0, 3), h, INK, 2.0)
	var links := 5
	for i in links:
		var p := (t + Vector2(0, 3)).lerp(h, (i + 0.5) / links)
		ci.draw_rect(Rect2(p - Vector2(1, 1), Vector2(2, 2)), STEEL_LIT)
	var across := Vector2(-down.y, down.x)
	ci.draw_line(h - across * 9.0, h + across * 9.0, INK, 4.0)
	ci.draw_line(h - across * 8.0, h + across * 8.0, Color("e8c23a"), 2.4)   # yellow grips
	ci.draw_line(h - across * 3.0, h + across * 3.0, STEEL, 2.4)
	# The pull-back rope dangling from the trolley.
	if rider == null:
		var sway := sin(Time.get_ticks_msec() * 0.002) * 3.0
		ci.draw_polyline(PackedVector2Array([t + Vector2(-4, 3), t + Vector2(-8 + sway, 18), t + Vector2(-6 + sway * 1.5, 34)]),
				ROPE, 1.0)
