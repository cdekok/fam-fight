class_name PlaySwing
extends PlaygroundRide
## One swing of the playground's swing set: a black rubber seat on two chains under the frame's top bar.
## Walk up to it and press Pick up to sit on it. Rock the stick left and right in time to swing higher and higher.
##   Jump at the top of a swing launches you off it, flying (the double jump is still left). Kick: both feet
##   kicked out at whoever is in front. Punch: the Superman punch off the seat (see PlaygroundRide).
##   Pick up gets off.
## An empty swing keeps swinging, and a punch or a kick sends it off: a seat coming back fast bonks whoever it hits.

const GRAVITY := 980.0
const DAMP := 0.12                # share of the swing lost per second, ridden ...
const EMPTY_DAMP := 0.35          # ... and empty
const PUMP := 2.6                 # rad/s^2 from the stick
const MAX_ANGLE := 1.35
const SIT := 9.0                  # seat -> torso centre, sat on it (at body_scale 1)
const GRAB := 24.0                # the torso this close to the seat can sit on it
const HIT_PUSH := 2.6             # rad/s an empty seat gets from a punch (a kick: x1.6)
const BONK_SPEED := 150.0         # an empty seat faster than this hurts
const BONK_REHIT := 0.7
const JUMP_LIFT := 220.0

const RUBBER := Color("26262c")
const CHAIN := Color("8a929c")
const INK := Color("1e1820")

var pivot := Vector2.ZERO         # where the chains hang from (global)
var length := 60.0
var angle := 0.0                  # 0 = hanging straight down, + = swung toward +x
var angular := 0.0

var _bonked := {}                 # Fighter -> time it was last bonked
var _last_pusher: Fighter = null
var _creak := 0.0
var _art: Node2D
var _hurtbox: Hurtbox


## What punches and thrown things touch: an empty seat is sent swinging.
class Hurtbox extends StaticBody2D:
	var swing: PlaySwing

	func struck(by: Fighter, dir: Vector2, move: Dictionary) -> void:
		swing.push(by, dir, HIT_PUSH * (1.6 if float(move.get("damage", 1.0)) > 1.0 else 1.0))

	func damage(amount: float, dir: Vector2, by: Node = null) -> void:
		swing.push(by as Fighter, dir, clampf(amount * 0.2, 1.0, 4.0))


func _ready() -> void:
	super._ready()
	z_index = -2
	_art = Node2D.new()
	_art.draw.connect(_paint)
	add_child(_art)
	_hurtbox = Hurtbox.new()
	_hurtbox.swing = self
	_hurtbox.collision_layer = Destructible.PROP_LAYER
	_hurtbox.collision_mask = 0
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2(18, 10)
	shape.shape = box
	_hurtbox.add_child(shape)
	add_child(_hurtbox)


func reset(start_angle := 0.0) -> void:
	if rider:
		_get_off(Vector2.ZERO)
	angle = start_angle
	angular = 0.0
	_bonked.clear()
	_last_pusher = null


func seat() -> Vector2:
	return pivot + Vector2(sin(angle), cos(angle)) * length


## For the replay (see Replay): what the drawing needs.
func replay_state() -> Array:
	return [angle]


func show_replay(state: Array) -> void:
	angle = state[0]
	_art.queue_redraw()


## How fast the seat is moving.
func seat_velocity() -> Vector2:
	return Vector2(cos(angle), -sin(angle)) * angular * length


func push(by: Fighter, dir: Vector2, amount: float) -> void:
	if rider:
		return
	angular += signf(dir.x) * amount if absf(dir.x) > 0.05 else 0.0
	_last_pusher = by
	Audio.play_at("clunk", seat(), -8.0, 1.3)


# --- Getting on and off ------------------------------------------------------------

func _in_reach(f: Fighter) -> bool:
	var d := f.torso.global_position - seat()   # (standing under it, a kid or the cat can still reach it)
	return absf(d.x) < GRAB * 0.7 and d.y > -GRAB and d.y < GRAB * 1.8


func use(f: Fighter) -> void:
	_mount(f)
	_bonked[f] = _now() + 0.4
	angular += clampf(f.torso.linear_velocity.x / length * 0.3, -1.0, 1.0)


func _get_off(push: Vector2) -> void:
	if is_instance_valid(rider):
		_bonked[rider] = _now() + 0.5   # the seat doesn't bonk whoever just got off it
		_last_pusher = rider
	super._get_off(push)


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


# --- Riding --------------------------------------------------------------------------

func steer(f: Fighter, move: float, _vertical: float, delta: float) -> void:
	var v := seat_velocity()
	if Input.is_action_just_pressed(f._act("jump")):
		_get_off(v * 1.15 + Vector2(0, -JUMP_LIFT))
		f._jumps_used = 1
		Vfx.air_ring(level, f._feet(), f.stats.vfx_color)
		Audio.play_at("jump", f._feet(), -6.0)
		if v.length() > 250.0:
			Vfx.comic_word(level, f.torso.global_position + Vector2(0, -24), ["WHEEE!", "JIHAA!"].pick_random(),
					f.stats.vfx_color, false)
		return
	if _common_buttons(f, v, float(f.facing)):
		return
	if absf(move) > 0.3:
		angular += move * PUMP * delta
		if absf(angular) < 0.6 and absf(angle) < 0.15:
			f.facing = 1 if move > 0.0 else -1


func carry(f: Fighter, delta: float) -> void:
	var up := Vector2(-sin(angle), -cos(angle))   # from the seat toward the pivot
	_hold_at(f, seat() + up * SIT * f._s, -angle, delta)
	_update_kick(f, seat_velocity().length(), delta)


## Sat on the seat, hands up on the chains. The legs pump: out in front swinging forward, tucked under going back.
func pose_overrides(f: Fighter) -> Dictionary:
	var pose := {"UpperArmL": [2.75, 30.0], "LowerArmL": [0.25, 30.0],
			"UpperArmR": [2.85, 30.0], "LowerArmR": [0.2, 30.0]}
	var kick := _kick_pose()
	if not kick.is_empty():
		pose.merge(kick, true)
		return pose
	var forward := clampf(angular * f.facing * 0.6, -1.0, 1.0)
	var knee := lerpf(-1.7, -0.25, (forward + 1.0) / 2.0)
	pose["UpperLegL"] = [1.45 + 0.1 * forward, 30.0]
	pose["LowerLegL"] = [knee, 30.0]
	pose["UpperLegR"] = [1.5 + 0.1 * forward, 30.0]
	pose["LowerLegR"] = [knee - 0.1, 30.0]
	return pose


func shove(push_x: float) -> void:
	angular += push_x / length * 0.02


# --- Physics -----------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	var was := angular
	angular += -GRAVITY / length * sin(angle) * delta
	angular -= angular * (DAMP if rider else EMPTY_DAMP) * delta
	angle += angular * delta
	if absf(angle) > MAX_ANGLE:   # (over the top it would wrap round the bar: the chains go slack and it drops)
		angle = signf(angle) * MAX_ANGLE
		angular *= -0.2
		Audio.play_at("clatter", seat(), -10.0, 1.4)
	_creak -= delta
	if signf(was) != signf(angular) and absf(angle) > 0.5 and _creak <= 0.0:
		_creak = 0.4
		Audio.play_at("chain_creak", pivot, -10.0)
	if rider == null:
		_bonk()
	_hurtbox.position = seat() - global_position + Vector2(0, -2)
	_art.queue_redraw()


## An empty seat swinging fast into someone bonks them.
func _bonk() -> void:
	var v := seat_velocity()
	var fast := v.length()
	if fast < BONK_SPEED:
		return
	var at := seat()
	var now := _now()
	for f: Fighter in level.fighters():
		if not is_instance_valid(f) or not f.alive or f.torso == null or f.ride != null:
			continue
		if now - float(_bonked.get(f, -10.0)) < BONK_REHIT:
			continue
		var head: Vector2 = f.parts["Head"].global_position
		if at.distance_to(f.torso.global_position) > 14.0 and at.distance_to(head) > 10.0:
			continue
		_bonked[f] = now
		var heavy := fast > 260.0
		var knock := Vector2(signf(v.x) * (200.0 + fast * 0.8), -160.0 - fast * 0.3)
		var by: Fighter = _last_pusher if is_instance_valid(_last_pusher) and _last_pusher != f else null
		if f.take_hit(clampf(fast * 0.03, 4.0, 12.0), knock, f.torso, heavy, by, Fighter.Guard.HALF):
			continue
		Vfx.comic_word(level, at + Vector2(0, -12), ["BONK!", "TOK!", "AU!"].pick_random(), Color("e8c23a"), heavy)
		Audio.play_at("bonk", at, -2.0)
		level.impact(1.0 + fast / 300.0, at, Color("e8c23a"))
		angular *= -0.4


# --- Art ---------------------------------------------------------------------------

func _paint() -> void:
	var ci := _art
	ci.draw_set_transform(-global_position)   # drawn in level space
	var at := seat()
	var across := Vector2(cos(angle), -sin(angle))
	# Two chains (front and back), the far one a little darker.
	for k: float in [-1.0, 1.0]:
		var top := pivot + Vector2(k * 4.0, 0)
		var bottom := at + across * k * 7.0
		ci.draw_line(top, bottom, INK, 2.0)
		var col := CHAIN if k > 0.0 else CHAIN.darkened(0.3)
		var n := int(length / 4.0)
		for i in n:
			var p := top.lerp(bottom, (i + 0.5) / n)
			ci.draw_rect(Rect2(p - Vector2(0.5, 1), Vector2(1, 2)), col)
	# The rubber seat: a flat strap, curved down a little in the middle.
	var pts := PackedVector2Array()
	for i in 7:
		var k := (i / 6.0) * 2.0 - 1.0
		pts.append(at + across * k * 9.0 + Vector2(sin(angle), cos(angle)) * (1.0 - k * k) * 2.0)
	ci.draw_polyline(pts, INK, 5.0)
	ci.draw_polyline(pts, RUBBER, 3.4)
	ci.draw_line(pts[1] + Vector2(0, -1), pts[5] + Vector2(0, -1), Color(1, 1, 1, 0.12), 1.0)
	ci.draw_set_transform(Vector2.ZERO)
