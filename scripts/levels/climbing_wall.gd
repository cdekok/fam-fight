class_name ClimbingWall
extends PlaygroundRide
## The little climbing wall from the photo: a blue shield-shaped panel full of climbing holds, leaning back in a
## galvanised frame, its top bar something to stand on. Walk up to it (or jump at it) and press Pick up to
## grab the holds.
##   Up (or Jump) climbs, down climbs down; at the top you pull yourself up onto the frame's top bar.
##   Jump while holding away from the wall leaps off it. Kick: a mule kick out behind you, at whoever is chasing
##   you up. Punch: push off the wall into a Superman punch (see PlaygroundRide). Pick up lets go.

const CLIMB_SPEED := 62.0
const GRAB_X := 18.0
const LEAP := Vector2(210.0, -320.0)
const TOP_HOP := Vector2(60.0, -390.0)

## The path the climber's torso follows, bottom to top (global; set by the level). The climber faces `side`
## (the wall is on that side of them).
var low := Vector2.ZERO
var high := Vector2.ZERO
var side := 1

var p := 0.0                      # how far up, 0..1
var _phase := 0.0                 # the hand-over-hand rhythm


func reset() -> void:
	if rider:
		_get_off(Vector2.ZERO)


func _point(at: float) -> Vector2:
	return low.lerp(high, at)


func _in_reach(f: Fighter) -> bool:
	var t := f.torso.global_position
	if t.y < high.y - 6.0 or t.y > low.y + 14.0:
		return false
	var k := clampf((t.y - low.y) / (high.y - low.y), 0.0, 1.0)
	var dx := t.x - _point(k).x
	return absf(dx) < GRAB_X and dx * side < 8.0   # on the climbing side, not behind the wall


func use(f: Fighter) -> void:
	_mount(f)
	p = clampf((f.torso.global_position.y - low.y) / (high.y - low.y), 0.0, 1.0)
	f.facing = side
	Audio.play_at("clunk", f.torso.global_position, -10.0, 1.5)


func steer(f: Fighter, move: float, vertical: float, delta: float) -> void:
	var away := move * side < -0.3
	if Input.is_action_just_pressed(f._act("jump")) and away:
		_get_off(Vector2(-side * LEAP.x, LEAP.y))
		f.facing = -side
		f._jumps_used = 1
		Audio.play_at("jump", f._feet(), -6.0)
		return
	f.facing = side
	if Input.is_action_just_pressed(f._act("attack")) and _kick_t < 0.0:
		f.facing = -side   # push off the wall, fist first, away from it
		_superman(f, Vector2(-side * 120.0, -160.0))
		return
	if _common_buttons(f, Vector2.ZERO, -side):
		return
	var climb := 0.0
	if vertical < -0.4 or Input.is_action_pressed(f._act("jump")):
		climb = 1.0
	elif vertical > 0.4:
		climb = -1.0
	if _kick_t >= 0.0:
		climb = 0.0
	var length := low.distance_to(high)
	p = clampf(p + climb * CLIMB_SPEED * delta / length, 0.0, 1.0)
	if climb != 0.0:
		_phase += delta * 9.0 * climb
		if fmod(_phase, PI) < 9.0 * delta:
			Audio.play_at("step", f.torso.global_position, -12.0, 1.3)
	if p >= 1.0 and climb > 0.0:   # over the top, onto the frame's bar
		_get_off(Vector2(side * TOP_HOP.x, TOP_HOP.y))
		Vfx.dust(level, high + Vector2(side * 10.0, -24.0), 2, 0.4)
	elif p <= 0.0 and climb < 0.0:  # back down on the floor
		_get_off(Vector2(-side * 30.0, 0.0))


func carry(f: Fighter, delta: float) -> void:
	var lean := atan2(high.x - low.x, low.y - high.y)   # the wall leans back: so does the climber
	_hold_at(f, _point(p), lean, delta)
	_update_kick(f, 0.0, delta)


## Hand over hand: one arm reaches up while the other pulls, the knees step up in turn. Kicking: both legs
## shoot out backwards (a mule kick).
func pose_overrides(_f: Fighter) -> Dictionary:
	var a := sin(_phase)
	var pose := {"UpperArmL": [2.55 + 0.35 * a, 30.0], "LowerArmL": [0.5 - 0.4 * a, 30.0],
			"UpperArmR": [2.55 - 0.35 * a, 30.0], "LowerArmR": [0.5 + 0.4 * a, 30.0],
			"UpperLegL": [1.0 + 0.45 * a, 28.0], "LowerLegL": [-1.6, 28.0],
			"UpperLegR": [1.0 - 0.45 * a, 28.0], "LowerLegR": [-1.6, 28.0]}
	var kick := _kick_pose(true)
	if not kick.is_empty():
		pose.merge(kick, true)
	return pose
