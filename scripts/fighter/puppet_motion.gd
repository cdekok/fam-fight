class_name PuppetMotion
extends RefCounted
## The acting on top of the ragdoll. The physics body (Fighter) stands, fights and falls, and is stiff about it; this
## layer turns where its parts are into where the 3D puppet's parts are drawn. It never touches the physics, so
## reach, timing and balance stay exactly the same.
##
## What it adds, all fading out as the body goes limp (a knocked-out fighter is pure ragdoll):
## - feet planted on the ground (two-bone IK, on slopes too) and a walk of their own for every fighter (GAIT): a dad's
##   strut, a waddle, a ninja run... with legs that whirl on the spot at the start and heels that dig in to stop
## - floppy arms: every arm pose goes through loose springs, so they lag, flap and swing on like a rag doll's
## - hips and shoulders twisting against each other in the run, and into every punch and kick
## - weight: springs that dip the body on a landing, lean it into speeding up and braking, overshoot after a strike
## - squash and stretch from the feet, a somersault on the double jump, turning round through the camera
## - hits, the cartoon way: a snap into the pain during the hit-stop, a different reaction for each place that got hit
##   with a gag picked on top (the head spinning round, shooting up on its neck, squashed into the shoulders...), a body
##   wobbling like jelly on noodle knees, rubber limbs stretching out in flight and going flat against whatever stops it
## - breathing, each fighter's own stance and bounce, eyes on the nearest rival, a cheer for the last one (or team) standing
##
## It works in a frame that faces the way the fighter faces: x forward, y up, z toward the camera, in game units from
## the torso. Angles are radians about z: a limb's 0 hangs straight down and PI/2 points straight ahead, and a body
## leans back with + and forward with -.

const HIP := 8.0            # below the torso's centre (all of these at body scale 1)
const NECK := 9.0
const SHOULDER := 7.0
const UPPER_ARM := 9.0
const FOREARM := 9.0        # elbow -> the middle of the fist (Fighter.hand_offset)
const THIGH := 10.0
const SHIN := 9.0           # knee -> ankle
const ANKLE := 3.5          # the ankle's height over the sole
const TOE := 4.6            # the ball of the foot, ahead of the ankle
const PELVIS_HEIGHT := Fighter.RIDE_HEIGHT - HIP
const CAT_ROOTS := {"Arm": Vector2(6.0, -1.5), "Leg": Vector2(-6.0, -1.0)}   # shoulders and hips on the lying torso

const TURN_TIME := 0.13
const FLIP_TIME := 0.42     # the somersault
const CHEER_DELAY := 0.5
const REEL_TIME := 0.6      # how long a light hit is acted out (they can already fight back sooner)
const SHIVER_TIME := 0.13   # real seconds: the shudder during the hit-stop
const SHAKE_OFF_TIME := 0.7 # back on their feet: shaking the stars out

## How each fighter carries themselves. bounce: how high they hop on their toes, and how often a second; sway: the
## weight shifting from foot to foot; guard: [upper arm, forearm] of the far arm, then of the near one; stance: how
## wide the feet stand; lean: forward (-) or back (+).
const STYLE := {
	"kai": {"bounce": 1.1, "hz": 2.3, "sway": 0.5, "guard": [0.55, 2.0, 0.75, 1.9], "stance": 3.4, "lean": -0.08},
	"chris": {"bounce": 0.35, "hz": 1.5, "sway": 0.8, "guard": [0.45, 2.1, 0.6, 2.05], "stance": 4.2, "lean": 0.02},
	"philas": {"bounce": 0.6, "hz": 1.8, "sway": 1.0, "guard": [0.7, 1.9, 0.95, 1.75], "stance": 3.6, "lean": -0.03},
	"grandma": {"bounce": 0.15, "hz": 1.1, "sway": 0.9, "guard": [0.25, 1.7, 0.4, 1.8], "stance": 3.0, "lean": -0.12},
	"jan": {"bounce": 0.12, "hz": 1.0, "sway": 1.1, "guard": [0.3, 1.8, 0.45, 1.75], "stance": 4.4, "lean": 0.06},
	"ivar": {"bounce": 1.3, "hz": 2.6, "sway": 0.4, "guard": [0.6, 2.1, 0.85, 2.0], "stance": 3.8, "lean": -0.1},
	"janna": {"bounce": 0.8, "hz": 2.0, "sway": 0.9, "guard": [0.65, 2.0, 0.9, 1.9], "stance": 3.2, "lean": -0.02},
	"johan": {"bounce": 0.4, "hz": 1.6, "sway": 0.7, "guard": [0.5, 2.0, 0.7, 1.95], "stance": 4.2, "lean": 0.0},
}
## How each fighter gets about.
## stride: the length of a step (shorter: quicker little steps); down: the share of the cycle a foot is on the ground;
## lift: how high the feet come up; kick: when they are highest (< 1 behind, a heel kick; > 1 in front, a high knee);
## toes: how much the feet flap; rise: how tall they walk; bob: how far the body bounces with each step; air: it is
## highest between the steps (a run, a skip) and not over the standing leg (a walk); lean: back (+) or forward (-);
## rock: the trunk swinging to and fro with the legs; roll: ... and from side to side; twist, hips: the shoulders and
## hips turning; turn: the chest open to the camera; head: how loosely the head nods along; peck: ... and jabs forward;
## arm: [upper arm, its swing, elbow, its swing, out to the side]; flop: how stiff the arms are (Hz, lower = floppier).
const GAIT := {
	# A ninja run: nose first, arms streaming out behind like two scarves.
	"kai": {"stride": 0.95, "down": 0.36, "lift": 8.5, "kick": 0.8, "toes": 1.0, "rise": 0.4, "bob": 1.5, "air": true,
		"lean": -0.36, "rock": 0.05, "roll": 0.1, "twist": 0.18, "hips": 0.3, "turn": 0.1, "head": 0.1, "peck": 0.3,
		"arm": [-1.35, 0.22, 0.05, 0.3, 0.35], "flop": 3.2},
	# The dad strut: chest out, leaning back, high knees, arms swinging like he owns the street.
	"chris": {"stride": 1.0, "down": 0.44, "lift": 7.5, "kick": 1.25, "toes": 1.5, "rise": 1.8, "bob": 1.9, "air": false,
		"lean": 0.17, "rock": 0.07, "roll": 0.16, "twist": 0.42, "hips": 0.25, "turn": 0.2, "head": 0.13, "peck": 1.0,
		"arm": [0.05, 1.15, 0.55, 0.45, 0.25], "flop": 3.6},
	# A catwalk sashay, all hips, the hands flicking.
	"philas": {"stride": 1.05, "down": 0.42, "lift": 5.5, "kick": 1.1, "toes": 1.1, "rise": 1.9, "bob": 1.5, "air": false,
		"lean": 0.08, "rock": 0.08, "roll": 0.26, "twist": 0.55, "hips": 0.7, "turn": 0.25, "head": 0.08, "peck": 0.4,
		"arm": [-0.1, 0.8, 0.9, 0.8, 0.45], "flop": 3.4},
	# A furious little shuffle: bent over, elbows in, hands dangling in front.
	"grandma": {"stride": 0.62, "down": 0.5, "lift": 3.6, "kick": 1.0, "toes": 0.8, "rise": -0.6, "bob": 0.9, "air": false,
		"lean": -0.3, "rock": 0.05, "roll": 0.2, "twist": 0.3, "hips": 0.35, "turn": 0.1, "head": 0.16, "peck": 0.9,
		"arm": [0.35, 0.3, 1.5, 0.35, 0.2], "flop": 4.2},
	# A penguin: belly first on stiff legs, tipping from side to side with the arms sticking out.
	"jan": {"stride": 0.85, "down": 0.5, "lift": 4.2, "kick": 1.2, "toes": 1.4, "rise": 2.4, "bob": 1.4, "air": false,
		"lean": 0.2, "rock": 0.13, "roll": 0.38, "twist": 0.3, "hips": 0.4, "turn": 0.35, "head": 0.1, "peck": 0.2,
		"arm": [-0.35, 0.45, 0.5, 0.2, 0.75], "flop": 3.0},
	# A kid let loose: arms flailing over his head.
	"ivar": {"stride": 0.8, "down": 0.36, "lift": 9.0, "kick": 0.85, "toes": 1.3, "rise": 0.8, "bob": 2.2, "air": true,
		"lean": -0.12, "rock": 0.12, "roll": 0.2, "twist": 0.35, "hips": 0.35, "turn": 0.2, "head": 0.18, "peck": 0.3,
		"arm": [2.55, 0.75, 0.35, 0.8, 0.45], "flop": 3.0},
	# Skipping along, light as a feather, big loose arms.
	"janna": {"stride": 1.15, "down": 0.32, "lift": 8.0, "kick": 1.3, "toes": 1.4, "rise": 1.4, "bob": 3.0, "air": true,
		"lean": 0.05, "rock": 0.08, "roll": 0.16, "twist": 0.45, "hips": 0.35, "turn": 0.2, "head": 0.12, "peck": 0.3,
		"arm": [0.1, 1.45, 0.25, 0.35, 0.4], "flop": 3.4},
	# A lanky lope: slouching, head pecking, arms hanging like wet spaghetti.
	"johan": {"stride": 1.25, "down": 0.4, "lift": 6.5, "kick": 0.95, "toes": 1.6, "rise": 0.9, "bob": 2.3, "air": false,
		"lean": -0.2, "rock": 0.1, "roll": 0.14, "twist": 0.4, "hips": 0.3, "turn": 0.1, "head": 0.2, "peck": 1.8,
		"arm": [0.3, 0.7, 0.12, 0.25, 0.15], "flop": 2.4},
}

const DEFAULT_STYLE := {"bounce": 0.5, "hz": 1.7, "sway": 0.7, "guard": [0.5, 2.1, 0.7, 2.0], "stance": 3.8, "lean": 0.0}


## A damped spring: chases `target`, and overshoots it a little when `damping` is under 1.
class Spring:
	var x := 0.0
	var v := 0.0
	var hz: float
	var damping: float

	func _init(frequency: float, damping_ratio: float) -> void:
		hz = frequency
		damping = damping_ratio

	## Straight to `at`, and standing still there.
	func snap(at: float) -> void:
		x = at
		v = 0.0

	func to(target: float, delta: float) -> float:
		if absf(target - x) < 0.0005 and absf(v) < 0.005:   # settled
			x = target
			v = 0.0
			return x
		var w := hz * TAU
		var steps := clampi(ceili(delta * w / 0.5), 1, 8)   # small enough steps to stay stable at any frame rate
		var dt := delta / steps
		for i in steps:
			v += (w * w * (target - x) - 2.0 * damping * w * v) * dt
			x += v * dt
		return x


## Where each part is drawn: part name -> Transform3D, in the facing frame.
var pose := {}
## Which way the puppet is drawn facing: lags behind the fighter's while it turns round.
var side := 1
## Each foot's turn at the ankle (radians), and each limb's stretch.
var ankles := {"L": 0.0, "R": 0.0}
var stretch := {"ArmL": 1.0, "ArmR": 1.0, "LegL": 1.0, "LegR": 1.0}
## Which fists are swinging (0..1): they are drawn a bit bigger.
var fists := {"L": 0.0, "R": 0.0}
## The head's velocity in the facing frame, for hair and clothes to trail behind.
var head_velocity := Vector2.ZERO
var body_velocity := Vector2.ZERO

## The last hit, for the face: counts up with every hit; where it landed ("head", "gut", "back", "leg") and which gag.
var hit_count := 0
var hit_kind := ""
var gag := ""

var _f: Fighter
var _cat := false
var _s := 1.0
var _style := {}
var _walk := {}               # this fighter's line of GAIT
var _t := 0.0
var _w := 0.0                 # how much of this layer shows: 1 in control, 0 limp
var _own_legs := 0.0          # how much the feet are placed here (1) or by the physics pose (0)
var _own_arms := {"L": 0.0, "R": 0.0}
var _gait := 0.0
var _phase := 0.0             # the walk cycle: PI is one step (the left foot lands at PI/2)
var _step_count := 0
var _still_time := 0.0
var _scramble := 0.0          # setting off: the legs whirl before they get a grip
var _brake := 0.0             # stopping: heels in, leaning back
var _brake_time := 0.0
var _slowing := 0.0
var _tick_speed := 0.0
var _speed_tick := 0
var _flops := {}              # each arm's two loose springs: the upper arm (from the spine) and the elbow
var _run_dir := 1.0
var _was_grounded := true
var _was_attacking := ""
var _was_facing := 1
var _turn := -1.0             # >= 0: turning round (0..1)
var _flip := -1.0             # >= 0: somersaulting (0..1)
var _tuck := 0.0
var _aloft := 0.0             # 0 on the ground, 1 in the air: eases between the two poses
var _jumps := 0
var _air_time := 0.0
var _air_speed := 0.0         # the fastest fall since leaving the ground
var _idle := 0.0              # seconds standing about
var _cheer := 0.0
var _taunt := 0.0             # how much of the taunt shows (0..1)
var _act := {}                # where that taunt has the body (Taunts.pose)
var _bars_at := Vector3.ZERO   # where Grandpa Jan let go of his handlebars
var _dance := 0.0             # ... and how many beats into it they are
var _alone := 0.0
var _last_vx := 0.0
var _accel := 0.0
var _look := 0.0
var _rival: Fighter = null
var _rival_timer := 0.0
var _heights := {}            # the ground under each foot
var _last_head := Vector2.INF

var _dip := Spring.new(3.4, 0.5)        # the body sinking on a landing (game units, down is -)
var _squash := Spring.new(4.2, 0.38)    # height scale - 1
var _lean := Spring.new(3.2, 0.6)
var _twist := Spring.new(9.0, 0.55)     # shoulders (radians, + turns the chest to the camera)
var _hips := Spring.new(7.0, 0.6)
var _push := Spring.new(9.0, 0.6)       # the body going forward into a strike
var _nod := Spring.new(4.5, 0.4)
var _bobble := Spring.new(1.7, 0.1)      # a silly round's big head, nodding on its neck like a dashboard dog
var _jolt := Spring.new(5.0, 0.35)      # a hit rocking the body

# Being hit.
var _reel := -1.0             # >= 0: acting out a hit (seconds since)
var _reel_kind := ""          # "head", "gut", "back", "leg" or "balance" (thrown off balance, nothing hurts)
var _rng := RandomNumberGenerator.new()   # its own, so the show never changes what the game rolls
var _reel_in := 0.0           # snaps to 1 in real time, so the pose already shows while the hit-stop holds
var _reel_power := 1.0
var _reel_foot := "R"         # the foot that steps back, or the leg that hurts
var _hits := 0                # in quick succession: each looks a bit worse than the one before
var _last_hit := -10.0
var _shiver := 0.0
var _shake_off := 0.0
var _was_down := false
var _last_velocity := Vector2.ZERO
var _splat_axis := Vector3.UP
var _smear := Vector2.ZERO    # which way, and how much, a flying body is stretched
var _whip := Spring.new(3.0, 0.28)      # the head turning on its neck (yaw)
var _whirl := 0.0                       # ... and spinning all the way round
var _neck := Spring.new(3.8, 0.16)      # the neck shooting out (game units)
var _dent_down := false                 # squashed from above instead of from the front
var _swell := Spring.new(2.6, 0.3)      # the head blown up by the blow
var _jelly := Spring.new(2.7, 0.13)     # the body swaying over its feet like a pudding
var _rubber := Spring.new(3.2, 0.22)    # the limbs stretched out in flight, snapping back
var _noodle := 0.0                      # knees like cooked spaghetti
var _dent := Spring.new(6.5, 0.2)       # the head squashed flat by the blow, then wobbling like a jelly
var _splat := Spring.new(3.4, 0.24)      # the whole body squashed against the ground or a wall


func _init(fighter: Fighter) -> void:
	_f = fighter
	_cat = fighter is CatFighter
	_style = STYLE.get(fighter.fighter_id(), DEFAULT_STYLE)
	_walk = GAIT.get(fighter.fighter_id(), GAIT.chris)
	_t = fighter.player_index * 1.7   # nobody breathes in step
	_rng.randomize()
	for hand: String in ["L", "R"]:
		_flops[hand] = [Spring.new(9.0, 0.5), Spring.new(9.0, 0.5)]
	fighter.own_steps = not _cat
	side = fighter.facing
	_was_facing = side
	fighter.took_hit.connect(_on_hit)


func _on_hit(_fighter: Fighter, damage: float, knockback: Vector2, part: RigidBody2D, heavy: bool) -> void:
	if damage <= 0.0 and knockback == Vector2.ZERO:
		return
	var from_front := signf(knockback.x) != float(_f.facing) if absf(knockback.x) > 1.0 else true
	_hits = _hits + 1 if _t - _last_hit < 0.9 else 0
	_last_hit = _t
	var k := clampf(damage / 11.0, 0.5, 1.2) * (1.35 if heavy else 1.0) * (1.0 + 0.12 * mini(_hits, 3))
	var where := String(part.name)
	for part_name: String in _f.parts:
		if _f.parts[part_name] == part:
			where = part_name
	if not from_front:
		_reel_kind = "back"
	elif where == "Head":
		_reel_kind = "head"
	elif where.contains("Leg"):
		_reel_kind = "leg"
	elif where.contains("Arm"):   # it went through the arms: into the face or the belly in turn
		_reel_kind = "gut" if _hits % 2 else "head"
	else:
		_reel_kind = "gut"
	hit_count += 1
	hit_kind = _reel_kind
	gag = _pick_gag(_reel_kind)
	_reel_foot = where.right(1) if _reel_kind == "leg" else ("L" if _hits % 2 else "R")
	_reel = 0.0
	_reel_in = 0.0
	_reel_power = minf(k, 1.5)
	_shiver = SHIVER_TIME * minf(k, 1.6)
	_flip = -1.0
	_shake_off = 0.0
	# The springs jump straight to the worst of it: the hit-stop holds on that, and then they swing back.
	var face := 1.0 if _reel_kind == "head" else 0.45
	var back := -1.0 if from_front else 1.0       # which way the blow sends them
	var turn := 1.0 if _hits % 2 else -1.0
	_dent_down = gag == "pancake"
	_dent.snap(minf(0.36 * k * face, 0.5))
	_neck.snap(minf(3.2 * k * face, 4.0))
	_whip.snap(clampf(1.0 * k * face * turn, -1.3, 1.3))
	_swell.snap(minf(0.2 * k, 0.32))
	_jelly.snap(clampf(0.26 * k * back, -0.4, 0.4))
	_noodle = maxf(_noodle, minf(0.75 * k, 1.0))
	_whirl = 0.0
	match gag:
		"spin":       # right round, twice
			_whirl = TAU * 2.0 * turn
			_whip.snap(0.0)
		"boing":      # a jack-in-the-box
			_neck.snap(minf(9.0 * k, 11.0))
		"pancake":    # hammered down between the shoulders
			_dent.snap(minf(0.5 * k, 0.55))
			_neck.snap(-3.0)
		"accordion":  # the whole body folded up, and out again
			_squash.snap(-0.32 * minf(k, 1.1))
	if heavy and _reel_kind == "head":   # there goes a tooth
		Vfx.teeth(_f.get_parent(), _f.face_point(), knockback)
	match _reel_kind:
		"head":
			_nod.x = minf(0.75 * k, 0.9)
			_jolt.x = minf(0.2 * k, 0.32)
		"gut":
			_nod.x = -0.35 * k
			_jolt.x = -0.2 * k
		"back":
			_nod.x = 0.6 * k
			_jolt.x = 0.15 * k
		"leg":
			_nod.x = -0.3 * k
			_jolt.x = -0.12 * k
	_nod.v = 0.0
	_jolt.v = 0.0
	_bobble.v -= 9.0 * k * back
	_twist.v += k * 12.0 * (1.0 if _hits % 2 else -1.0)
	if gag != "accordion":
		_squash.v += (2.2 if _reel_kind == "gut" else -1.6) * k


## A gag to go with a hit there, never the same one twice running.
func _pick_gag(kind: String) -> String:
	var all: Array = {"head": ["snap", "spin", "boing", "pancake"], "gut": ["fold", "accordion", "hiccup"]}.get(kind, [kind])
	var fresh := all.filter(func(other: String) -> bool: return other != gag)
	return kind if fresh.is_empty() else fresh[_rng.randi() % fresh.size()]


## Still acting out a hit: the face stays with it.
func is_reeling() -> bool:
	return _reeling() > 0.15


## How far the neck is stretched (game units at body scale 1).
func neck_out() -> float:
	return _neck.x


## How much of the taunt shows, whichever it is.
func taunting() -> float:
	return _taunt * _w


## How much of the loser dance shows.
func _dancing() -> float:
	return _taunt * _w if _f.stats.taunt == "loser" else 0.0


## How much of the nap in mid-air shows.
func _napping() -> float:
	return smoothstep(0.0, 1.0, _taunt) * _w if _f.stats.taunt == "float" else 0.0


func _act_time() -> float:
	return fposmod(_dance, float(Taunts.beats(_f.stats.taunt)))


## Whether the slipper, the brush, the handlebars, the ball or the gleam is out.
func prop_shown() -> bool:
	if taunting() < 0.5 or not pose.has("Prop"):
		return false
	var t := _act_time()
	match _f.stats.taunt:
		"slipper":
			return t > 1.2 and t < 11.8
		"paint":
			return t > 0.7 and t < 15.6
		"goal":
			return t < 4.2
		"moto":
			return t > 0.6 and t < 14.0
		"shine":
			return t > 6.0 and t < 8.6
	return true


## One value of the taunt's pose, blended in over what it is now.
func _acted(key: String, now: float) -> float:
	return lerpf(now, _act[key], taunting()) if _act.has(key) else now


func is_shaking_off() -> bool:
	return _shake_off > 0.0


func is_running() -> bool:
	return _w > 0.6 and _gait > 0.6 and _reel < 0.0


# --- Every frame ----------------------------------------------------------------

func update(delta: float) -> void:
	_t += delta
	_s = _f._s
	var vel := _f.torso.linear_velocity
	var facing := float(_f.facing)
	body_velocity = Vector2(vel.x * facing, -vel.y)
	var ult := _f.ultimate != null and _f.ultimate.is_running()
	var acting := _f.ride != null or ult or _f._sting_time > 0.0 or _f._strum_time > 0.0 or _f._nut_time > 0.0
	# Limp, or mid-way through somebody else's performance: only follow the physics.
	var control := 0.0
	if _f.alive and not ult and _f.ride == null:
		control = smoothstep(0.4, 0.9, _f.stiffness)
		if _f._stun_floor > 0.0:   # only flinching: still on their feet
			control = smoothstep(0.2, 0.42, _f.stiffness)
		if _f._collar_time > 0.0 or _f._paint_time > 0.0:
			control *= 0.35   # things drawn on the physics body (the guitar, the paint) have to stay on it
	_w = move_toward(_w, control, delta * (14.0 if control < _w else 7.0))
	_update_turn(delta)
	_update_hurt(delta)
	if not _cat:
		_update_gait(delta)
	_update_springs(delta, acting)
	_update_awareness(delta)
	if _taunt == 0.0:
		_dance = 0.0
	if _f.is_taunting():
		_dance += delta / Taunts.BEAT
	_act = {}
	if _taunt > 0.0 and not _cat:
		_act = Taunts.pose(_f.stats.taunt, _act_time())
	_taunt = move_toward(_taunt, 1.0 if _f.is_taunting() else 0.0, delta * (8.0 if _f.stats.taunt == "loser" else 3.5))
	if _cat:
		_pose_cat(delta, acting)
	else:
		_pose_human(delta, acting)
	_whole_body()
	var head: Vector3 = (pose["Head"] as Transform3D).origin
	var at := Vector2(head.x, head.y)
	if _last_head != Vector2.INF and delta > 0.0:
		var v := body_velocity + ((at - _last_head) / delta).limit_length(400.0)
		head_velocity = head_velocity.lerp(v, 1.0 - exp(-delta * 30.0))
	_last_head = at


## How much of the reeling shows right now.
func _reeling() -> float:
	if _reel < 0.0:
		return 0.0
	return _reel_in * (1.0 - smoothstep(0.45, 1.0, _reel / REEL_TIME))


## The hit reactions. These also run on a limp body: that is when the best ones happen.
func _update_hurt(delta: float) -> void:
	var real := delta / maxf(Engine.time_scale, 0.05)
	_shiver = maxf(_shiver - real, 0.0)
	_reel_in = move_toward(_reel_in, 1.0, real * 28.0)
	if _reel >= 0.0:
		# Hitting back, blocking or jumping away cuts it short.
		var cut := _busy() or _f.blocking or not _f.grounded or _reel > 0.2 and absf(body_velocity.x) > 70.0
		_reel += delta * (4.0 if _f.stun_time <= 0.0 and cut else 1.0)
		if _reel >= REEL_TIME:
			_reel = -1.0
	elif _f._recoil_time > 0.0:   # thrown off balance without being hurt: a parried attack
		_reel = 0.0
		_reel_in = 0.0
		_reel_kind = "balance"
		_reel_power = 1.0
	_whip.to(0.0, delta)
	_whirl *= exp(-delta * 9.0)
	if absf(_whirl) < 0.03:
		_whirl = 0.0
	_neck.to(maxf(_rubber.x, 0.0) * 7.0, delta)
	_dent.to(0.0, delta)
	_dent.x = clampf(_dent.x, -0.28, 0.55)
	_swell.to(0.0, delta)
	_jelly.to(0.0, delta)
	_noodle = move_toward(_noodle, 0.0, delta * (3.5 if _busy() or absf(body_velocity.x) > 70.0 else 0.9))

	# Back up after a knockdown: a good shake of the head.
	if _f._knocked_down:
		_was_down = true
	elif _was_down and _w > 0.85 and _f.grounded:
		_was_down = false
		_shake_off = SHAKE_OFF_TIME
	_shake_off = maxf(_shake_off - delta, 0.0)

	# Out of control: stretched along the flight, flat against whatever ends it.
	var limp := (_f._knocked_down or not _f.alive) and _f.ride == null and _w < 0.6
	var lost := body_velocity - _last_velocity
	_last_velocity = body_velocity
	if limp and _shiver <= 0.0 and lost.length() > 110.0 and _splat.x < 0.12:
		_splat_axis = Vector3(lost.x, lost.y, 0.0).normalized()   # away from what they hit
		_splat.x = clampf(lost.length() / 650.0, 0.18, 0.52)
		_splat.v = 0.0
	_splat.to(0.0, delta)
	_splat.x = clampf(_splat.x, -0.24, 0.52)
	_rubber.to(clampf((body_velocity.length() - 200.0) / 1500.0, 0.0, 0.42) if limp else 0.0, delta)
	_rubber.x = clampf(_rubber.x, -0.18, 0.5)
	var smear := Vector2.ZERO
	if limp and body_velocity.length() > 160.0:
		smear = body_velocity.normalized() * clampf((body_velocity.length() - 160.0) / 2200.0, 0.0, 0.3)
	_smear = _smear.lerp(smear, 1.0 - exp(-delta * 22.0))


## The walk cycle: runs with the ground covered, so the planted foot stays put; and the way they set off and stop.
func _update_gait(delta: float) -> void:
	var on := _f.grounded and _f.posture == Fighter.Posture.STAND and _w > 0.3
	var vx := body_velocity.x - _f.floor_speed() * _f.facing   # (standing on a conveyor belt is not walking)
	var speed := absf(vx)
	var calm := _f.stun_time <= 0.0 and _reel < 0.0
	if on and calm and speed > 35.0 and _still_time > 0.12:
		_scramble = 1.0
		Vfx.dust(_f.get_parent(), _f.torso.global_position + Vector2(-_f.facing * 4.0, maxf(_f._ground_dist, 0.0)), 3, 0.8)
	_still_time = _still_time + delta if speed < 15.0 and _f.grounded else 0.0
	_scramble = move_toward(_scramble, 0.0, delta / 0.32)
	# How hard they are slowing down, from one physics step to the next (the screen may well be faster than those).
	var ticks := Engine.get_physics_frames() - _speed_tick
	if ticks > 0:
		_slowing = (_tick_speed - speed) * Engine.physics_ticks_per_second / ticks
		_tick_speed = speed
		_speed_tick = Engine.get_physics_frames()
	if on and calm and _slowing > 600.0 and speed > 20.0 and not _busy():
		_brake_time = 0.2
	_brake_time -= delta
	_brake = move_toward(_brake, 1.0 if _brake_time > 0.0 and on and calm else 0.0, delta * (16.0 if _brake_time > 0.0 else 6.0))
	if on and speed > 12.0:
		var amount := clampf(speed / 120.0, 0.35, 1.2)
		var stride := 2.0 * Fighter.WALK_LEG * _s * sin(Fighter.WALK_HIP * amount) * float(_walk.stride)
		_phase += delta * (speed * PI / stride + 24.0 * _scramble)
	var step := floori((_phase - PI / 2.0) / PI)
	if step != _step_count:
		_step_count = step
		if speed > 60.0 and _scramble < 0.5:
			var at := _f.torso.global_position + Vector2(0, maxf(_f._ground_dist, 0.0))
			Audio.play_at("step", at, -15.0, 1.0, 0.12)


func _busy() -> bool:
	return _f._move_name != "" or (_f.weapon != null and _f.weapon.is_attacking())


func _update_turn(delta: float) -> void:
	if _f.facing != _was_facing:
		_was_facing = _f.facing
		_turn = 0.0
		_last_head = Vector2.INF
	if _turn >= 0.0:
		_turn += delta / TURN_TIME
		if _turn >= 1.0 or _w < 0.3 or _busy() or _f.weapon:
			_turn = -1.0   # a strike or a held weapon has to be on the right side straight away
	side = -_f.facing if _turn >= 0.0 and _turn < 0.5 else _f.facing


func _update_springs(delta: float, acting: bool) -> void:
	var grounded := _f.grounded
	var vx := body_velocity.x
	if delta > 0.0:
		_accel = lerpf(_accel, clampf((vx - _last_vx) / delta, -1600.0, 1600.0), 1.0 - exp(-delta * 14.0))
	_last_vx = vx
	if grounded and not _was_grounded:
		var hard := clampf(_air_speed / 520.0, 0.0, 1.3)
		_dip.v -= (30.0 + 110.0 * hard) * _s if hard > 0.15 else 0.0
		_squash.v -= 5.5 * hard
		_nod.v -= 5.0 * hard
		_bobble.v -= 5.0 * hard
		_flip = -1.0
	elif not grounded and _was_grounded and body_velocity.y > 60.0:
		_squash.v += 4.5   # pushing off
		_dip.v = maxf(_dip.v, 0.0)
	if not grounded and _f._jumps_used > _jumps and _f._jumps_used >= 2 and _w > 0.5 and not acting:
		_squash.v += 3.0
		if _f.weapon == null and not _busy():
			_flip = 0.0
	_jumps = _f._jumps_used
	_air_time = 0.0 if grounded else _air_time + delta
	_air_speed = 0.0 if grounded else maxf(_air_speed, -body_velocity.y)
	_was_grounded = grounded
	if _flip >= 0.0:
		_flip += delta / (FLIP_TIME * (0.3 if _busy() else 1.0))   # a strike cuts it short
		if _flip >= 1.0 or _w < 0.3:
			_flip = -1.0
	_tuck = move_toward(_tuck, 1.0 if _flip >= 0.0 and _flip < 0.68 else 0.0, delta * 9.0)
	_aloft = move_toward(_aloft, 0.0 if grounded else 1.0, delta * (18.0 if grounded else 11.0))
	_dip.to(0.0, delta)
	_dip.x = clampf(_dip.x, -9.0 * _s, 3.0 * _s)
	# In the air the body stretches along with its speed.
	var stretched := 0.0 if grounded else clampf(absf(body_velocity.y) / 5200.0, 0.0, 0.09)
	_squash.to(stretched, delta)
	_squash.x = clampf(_squash.x, -0.34 if gag == "accordion" and _reel >= 0.0 else -0.2, 0.22)

	# Strikes: wind the shoulders and hips up, then throw them in, and let the springs settle back.
	var twist := 0.0
	var hips := 0.0
	var push := 0.0
	var lean := 0.0
	var move := _f._move_name
	if move != "" and not _cat:
		var data := _f._move_data(move)
		var t := _f._attack_elapsed
		var big := 1.35 if _f._combo_count == Fighter.COMBO_FINISHER - 1 and _f._combo_timer > 0.0 else 1.0
		if move == "punch":
			# + turns the chest to the camera, which brings the far shoulder forward.
			var far := 1.0 if _f._attack_limb == "ArmL" else -1.0
			if t < data.windup:
				twist = -0.55 * far
				hips = -0.25 * far
				push = -1.6
				lean = 0.1
			elif t < data.hold_end:
				twist = 0.8 * far * big
				hips = 0.45 * far * big
				push = 3.4 * big
				lean = -0.2 * big
			elif t < data.total:
				twist = 0.2 * far
				push = 1.0
		else:
			if t < data.windup:
				twist = 0.4
				hips = 0.3
				push = -1.2
			elif t < data.hold_end:
				twist = 0.7
				hips = -0.75
				push = 1.6
	elif _f.weapon and _f.weapon.is_attacking() and not _cat:
		# Follow the weapon: the shoulders open as the arm goes up behind and close as it comes through.
		var arm := _phys_angle("UpperArmR")
		twist = clampf((arm - 1.4) * 0.45, -0.7, 0.6)
		hips = twist * 0.4
		push = 2.2 * clampf(1.6 - absf(arm - 1.4), 0.0, 1.0)
	_twist.to(twist, delta)
	_hips.to(hips, delta)
	_push.to(push * _s, delta)
	var running := clampf(absf(vx) / 130.0, 0.0, 1.0) if grounded else 0.0
	_lean.to(lean - clampf(_accel / 5200.0, -0.24, 0.2) * float(grounded) - 0.04 * running * signf(vx), delta)
	_nod.to(0.0, delta)
	_nod.x = clampf(_nod.x, -0.9, 0.9)
	if _f.head_boost > 1.0:   # it lags behind every start and stop, and never quite comes to rest
		_bobble.to(clampf(_accel / 1600.0, -1.0, 1.0) * 0.4 + 0.09 * sin(_t * 3.1), delta)
		_bobble.x = clampf(_bobble.x, -0.75, 0.75)
	_jolt.to(0.0, delta)
	_jolt.x = clampf(_jolt.x, -0.5, 0.5)


## Who to look at, how long they've stood about, and whether there's anybody left to fight.
func _update_awareness(delta: float) -> void:
	_rival_timer -= delta
	if _rival_timer <= 0.0:
		_rival_timer = 0.25
		_rival = null
		var others := 0
		var best := 420.0
		for node in _f.get_tree().get_nodes_in_group("fighters"):
			var other := node as Fighter
			if other == null or other == _f or not is_instance_valid(other.torso) or _f.is_ally(other):
				continue
			others += 1
			var d := other.torso.global_position.distance_to(_f.torso.global_position)
			if other.alive and d < best:
				best = d
				_rival = other
		var won := others > 0 and _f.alive
		if won:
			for node in _f.get_tree().get_nodes_in_group("fighters"):
				if node != _f and (node as Fighter).alive and not _f.is_ally(node as Fighter):
					won = false
		_alone = _alone + 0.25 if won else 0.0
	var still := _f.grounded and body_velocity.length() < 20.0 and not _busy() and not _f.blocking \
			and _f.posture == Fighter.Posture.STAND and _f._recoil_time <= 0.0
	_idle = _idle + delta if still else 0.0
	_cheer = move_toward(_cheer, 1.0 if _alone > CHEER_DELAY and still and _f.weapon == null else 0.0, delta * 5.0)
	var look := 0.0
	if is_instance_valid(_rival) and is_instance_valid(_rival.torso) and _rival.alive:
		var to := (_rival.parts["Head"] as RigidBody2D).global_position - (_f.parts["Head"] as RigidBody2D).global_position
		if to.x * _f.facing > 0.0:   # in front of them
			look = clampf(atan2(-to.y, absf(to.x) + 20.0), -0.5, 0.55)
	_look = lerpf(_look, look, 1.0 - exp(-delta * 7.0))


## How far a big head is off balance.
func _wobble() -> float:
	return _bobble.x if _f.head_boost > 1.0 else 0.0


# --- Reading the physics --------------------------------------------------------

## A body part's angle in the facing frame.
func _phys_angle(part_name: String) -> float:
	return wrapf(-(_f.parts[part_name] as RigidBody2D).global_rotation * _f.facing, -PI, PI)


## A global point in the facing frame.
func _local(at: Vector2) -> Vector3:
	var o := at - _f.torso.global_position
	return Vector3(o.x * _f.facing, -o.y, 0.0)


## How the art is scaled right now (the body scale, and the squash of a hit).
func _art_scale(part_name: String) -> Vector3:
	var art := (_f.parts[part_name] as RigidBody2D).get_node("Art") as Node2D
	var k: float = art.get_meta("art_scale")
	return Vector3(absf(art.scale.x), absf(art.scale.y), k)


## Which way a limb at this angle points, leaning `out` radians toward the camera.
static func _down(angle: float, out := 0.0) -> Vector3:
	return Vector3(sin(angle) * cos(out), -cos(angle) * cos(out), sin(out))


## A basis whose -y runs along `dir`, turned `yaw` to the camera about its own length.
static func _bone(dir: Vector3, yaw: float) -> Basis:
	var y := -dir
	var x := y.cross(Vector3.BACK).normalized()
	return Basis(x, y, x.cross(y)) * Basis(Vector3.UP, -yaw)


## Puts a two-bone limb between `root` and `target`: the joint bends toward `hint`. Returns the joint and the end;
## out of reach it stretches a little (`give`) and then falls short.
static func _reach(root: Vector3, target: Vector3, a: float, b: float, hint: Vector3, give: float) -> Array[Vector3]:
	var to := target - root
	var d := maxf(to.length(), 0.01)
	var dir := to / d
	var full := a + b
	if d >= full * 0.999:
		var end := root + dir * minf(d, full * give)
		return [root.lerp(end, a / full), end]
	d = maxf(d, absf(a - b) + 0.1)
	var along := (a * a + d * d - b * b) / (2.0 * d)
	var out := sqrt(maxf(a * a - along * along, 0.0))
	var bend := hint - dir * hint.dot(dir)
	bend = bend.normalized() if bend.length() > 0.001 else Vector3.RIGHT
	return [root + dir * along + bend * out, root + dir * d]


## The ground under a point of the facing frame, as a height in it. `usual` where there is none near that height.
func _ground_at(x: float, usual: float, key: String) -> float:
	var from := _f.torso.global_position + Vector2(x * _f.facing, HIP * _s * 0.5)
	var query := PhysicsRayQueryParameters2D.create(from, from + Vector2(0, 40.0 * _s), Fighter.WORLD_LAYER, _f._rids)
	var hit := _f.get_world_2d().direct_space_state.intersect_ray(query)
	var y := usual
	if hit:
		y = -(hit.position.y - _f.torso.global_position.y)
		if absf(y - usual) > 8.0 * _s:
			y = usual
	_heights[key] = lerpf(_heights.get(key, y), y, 0.4)
	return _heights[key]


# --- The humans -----------------------------------------------------------------

func _pose_human(delta: float, acting: bool) -> void:
	var s := _s
	var w := _w
	var grounded := _f.grounded
	var standing := grounded and _f.posture == Fighter.Posture.STAND
	var speed := absf(body_velocity.x - _f.floor_speed() * _f.facing)
	_gait = lerpf(_gait, clampf(speed / 120.0, 0.0, 1.15) if standing else 0.0, 1.0 - exp(-delta * 16.0))
	if speed > 12.0:
		_run_dir = signf(body_velocity.x)
	var g := _gait * (1.0 - _reeling())   # shoved back by a hit is not running
	var run := smoothstep(0.35, 1.0, g)
	var phase := _phase
	var calm := (1.0 - clampf(g * 3.0, 0.0, 1.0)) * float(standing)     # 1 standing still
	var guarding := _f.blocking
	var hurt := _reeling() * _reel_power
	var u := maxf(_reel, 0.0) / REEL_TIME
	var sick := _f.sickness() * float(standing)
	var woozy := maxf(clampf(_f._dizzy_time * 2.0, 0.0, 1.0), sick * 0.6) * calm * (1.0 - minf(hurt, 1.0))

	# The trunk. Breathing and the bounce on the toes when standing; when running, the lean and the counter-twist.
	var beat := _t * float(_style.hz) * PI
	var bounce := absf(sin(beat)) * float(_style.bounce) * calm * (0.4 if guarding else 1.0)
	var sway := sin(_t * 1.3) * float(_style.sway) * calm
	var breath := sin(_t * 2.6)
	var dance := _dancing()
	var cheer := _cheer * calm * (1.0 - taunting())
	bounce = lerpf(bounce, absf(sin(_t * 7.0)) * 3.2, cheer)
	var pelvis := _local(_f.torso.to_global(Vector2(0, HIP) * s))
	# Walking, the hips ride where this fighter's walk has them, over the ground (and not where the physics bobs).
	var gw := clampf(g, 0.0, 1.0)
	var hop := cos(2.0 * (phase - PI / 2.0 - PI * float(_walk.down) - (PI / 2.0 if _walk.air else 0.0)))
	if standing and _f._ground_dist > 0.0:
		var ride := -_f._ground_dist + (PELVIS_HEIGHT + (float(_walk.rise) + float(_walk.bob) * hop) * gw) * s
		pelvis.y = lerpf(pelvis.y, ride, clampf(g * 2.0, 0.0, 1.0) * w)
	pelvis += Vector3(_push.x + sway * 0.6 * s, _dip.x + (bounce - 0.3 * calm) * s, 0.0) * w
	pelvis += Vector3(-2.5 * _brake - 2.0 * _scramble * gw, -1.8 * _brake - 1.6 * _noodle * (1.0 - gw) * float(standing), 0) * s * w
	var lean_add := _lean.x + _jolt.x + float(_style.lean) * (0.4 + 0.6 * calm) + 0.012 * breath * calm - sway * 0.02 + 0.1 * cheer
	lean_add += (float(_walk.lean) * _run_dir + float(_walk.rock) * sin(phase + 0.5)) * gw + 0.34 * _brake + 0.22 * _scramble * gw
	if not grounded:
		lean_add += clampf(body_velocity.y / 2600.0, -0.16, 0.12)   # chest up on the rise, over the feet coming down
	# Sick from Mom's soup: hunched over the tummy, swaying, and doubling over with every burp.
	lean_add -= sick * (0.3 + 0.06 * sin(_t * 2.4)) + 0.4 * _f.heave() * float(standing)
	pelvis += Vector3(-1.2, -0.8, 0) * s * (sick + _f.heave()) * w
	# Hurt: folded over the fist, arched away from it, or thrown back. (The ragdoll itself leans back or forward too.)
	match _reel_kind:
		"head":
			lean_add += 0.12 * hurt
			pelvis += Vector3(1.6, -0.8, 0) * s * hurt * w
		"gut":
			lean_add -= 1.2 * hurt
			pelvis += Vector3(-4.2, 2.6 * _hop(u) - 1.4 * u, 0) * s * hurt * w
		"back":
			lean_add += 0.55 * hurt
			pelvis += Vector3(3.6, 0.6, 0) * s * hurt * w
		"leg":
			lean_add -= 0.75 * hurt
			pelvis += Vector3(-1.0, 1.6 * absf(sin(u * TAU)), 0) * s * hurt * w
		"balance":
			lean_add += 0.2 * sin(_t * 17.0) * hurt
			pelvis += Vector3(1.4 * sin(_t * 17.0 + 1.0), -1.0, 0) * s * hurt * w
	if woozy > 0.0:   # stars round the head: the hips go one way, the head the other
		lean_add += 0.13 * sin(_t * 3.6) * woozy
		pelvis += Vector3(-2.2 * sin(_t * 3.6), -1.2 - 0.6 * cos(_t * 7.2), 0) * s * woozy * w
	if dance > 0.0:   # hopping from one foot to the other, away from the leg that kicks
		pelvis += Vector3(-2.2 * _kick_side(), 2.6 * absf(_kick_side()) - 0.8, 0) * s * dance
	if _act.has("pelvis"):
		pelvis += (_act.pelvis as Vector3) * s * taunting()
	var stride := sin(phase)                                              # + : the far leg is in front
	var twist := Puppet3D.TURN + (_twist.x + (float(_walk.turn) - float(_walk.twist) * stride) * gw + 0.05 * sway) * w
	var hips := Puppet3D.TURN * 0.8 + (_hips.x + float(_walk.hips) * stride * gw) * w
	var roll := float(_walk.roll) * sin(phase - 0.4) * gw * w
	var turn_yaw := _turn_yaw()
	twist += turn_yaw
	hips += turn_yaw
	twist = lerpf(twist, PI / 2.0, dance)   # square to the camera
	hips = lerpf(hips, PI / 2.0, dance)
	twist = _acted("yaw", twist)
	hips = _acted("yaw", hips)
	var spine := _phys_angle("Torso") + lean_add * w
	spine = lerpf(spine, 0.13 * _kick_side(), dance)
	spine = _acted("spine", spine)
	var chest := Basis(Vector3.BACK, spine) * Basis(Vector3.UP, -twist) * Basis(Vector3.RIGHT, roll)
	var center := pelvis + Basis(Vector3.BACK, spine) * Vector3(0, HIP * s, 0)
	var size := _art_scale("Torso")
	var air := 1.0 + 0.014 * breath * w
	pose["Torso"] = Transform3D(chest * Basis.from_scale(size * Vector3(air, 1.0, air)), center)

	# The head: rides the neck, looks at the rival, and lags behind a jolt.
	# (On the ragdoll the neck whips about with every change of speed: tame that while they are in control.)
	var head := _phys_angle("Head")
	head = lerpf(head, clampf(head * 0.5, -0.4, 0.4), w)
	head += (_nod.x + _look * (1.0 - 0.5 * run) + 0.5 * lean_add + float(_walk.head) * sin(2.0 * phase + 0.9) * gw + 0.03 * sin(beat * 2.0) * calm) * w
	var head_yaw := Puppet3D.HEAD_TURN + (0.45 * (Puppet3D.TURN - twist + turn_yaw) + _glance()) * w + turn_yaw
	head_yaw += _head_shake()
	if _reel_kind == "gut" or _reel_kind == "leg":   # the head hangs over what hurts
		head -= 0.4 * hurt * w
	head += 0.2 * sin(_t * 3.6 + 1.8) * woozy * w
	spine = lerpf(spine, 0.0, _napping())
	head = lerpf(head, -0.3, _napping())   # propped up on the hands
	head_yaw = lerpf(head_yaw, 1.15, _napping())
	head = lerpf(head, -0.16 * _kick_side(), dance)
	head_yaw = lerpf(head_yaw, PI / 2.0, dance)
	head = _acted("head", head)
	head += _wobble()
	head_yaw = _acted("head_yaw", head_yaw)
	var head_size := _art_scale("Head") * (1.0 + clampf(_swell.x, -0.08, 0.34))
	var shoulders := center + Basis(Vector3.BACK, spine) * Vector3(0.0, NECK * s, 0.0)
	var peck := Vector3(float(_walk.peck) * sin(2.0 * phase) * gw * w, 0.0, 0.0)   # like a pigeon
	var neck := shoulders + (Basis(Vector3.BACK, lerpf(spine, head, 0.5)) * Vector3(0.0, _neck.x, 0.0) + peck) * s
	var skull := _dented() * Basis(Vector3.BACK, head)
	pose["Head"] = Transform3D(skull * Basis(Vector3.UP, -head_yaw) * Basis(Vector3.RIGHT, -roll * 0.8) * Basis.from_scale(head_size),
			neck + skull * Vector3(0, 6.0 * _f._hs * _f.head_boost, 0))
	# The neck shows once it stretches: from between the shoulders to inside the head.
	var up := neck + skull * Vector3(0, 3.0 * _f._hs, 0) - (shoulders - Vector3(0, 2.0 * s, 0))
	pose["Neck"] = Transform3D(_bone(-up.normalized(), 0.0) * Basis.from_scale(Vector3(s, up.length(), s)), shoulders - Vector3(0, 2.0 * s, 0) + up * 0.5)

	# Who has the arms and legs: this layer, or the physics pose (a strike, a weapon, a guard, somebody's ultimate)?
	var kicking := _f._move_name == "kick"
	var free := 0.0 if acting or _f._flail_time > 0.0 else 1.0
	_own_legs = move_toward(_own_legs, 0.0 if _f.posture == Fighter.Posture.LIE else free, delta * 12.0)
	for hand: String in ["L", "R"]:
		var own := free
		if (guarding and hurt < 0.05) or (kicking and hand == "L") or _f._attack_limb == "Arm" + hand and _f._move_name != "" or _f.posture != Fighter.Posture.STAND or (hand == "R" and _f.weapon) or _f.carrying:
			own = 0.0
		_own_arms[hand] = move_toward(_own_arms[hand], own, delta * (30.0 if own == 0.0 else 8.0))

	for hand: String in ["L", "R"]:
		_pose_arm(hand, delta, center, chest, spine, twist, stride, run, g, calm, cheer, breath)
	for foot: String in ["L", "R"]:
		_pose_leg(foot, pelvis, hips, phase, g, calm, cheer, woozy, kicking and _f._attack_limb == "Leg" + foot)


func _pose_arm(hand: String, delta: float, center: Vector3, chest: Basis, spine: float, twist: float, stride: float, run: float,
		g: float, calm: float, cheer: float, breath: float) -> void:
	var s := _s
	var far := hand == "L"
	var z := -4.4 if far else 4.4
	var limb := "Arm" + hand
	var root := center + chest * Vector3(0, SHOULDER * s, z * s)
	var upper := _phys_angle("Upper" + limb)
	var lower := _phys_angle("Lower" + limb)
	var own: float = _own_arms[hand] * _w
	var out := 0.1
	var inward := -0.12
	if own > 0.001:
		var guard: Array = _style.guard
		var i := 0 if far else 2
		var a: float = guard[i] + 0.05 * breath + 0.04 * sin(_t * 1.7 + i)
		var b: float = guard[i + 1] - 0.06 * breath
		# Walking: this fighter's way of carrying the arms, swinging against the legs.
		var swing := -stride if far else stride
		var carry: Array = _walk.arm
		var walking := clampf(g * 1.6, 0.0, 1.0)
		a = lerpf(a, float(carry[0]) + float(carry[1]) * swing, walking)
		b = lerpf(b, float(carry[2]) + float(carry[3]) * swing, walking)
		out = lerpf(out, float(carry[4]), walking)
		# Setting off they are left behind; braking they fly out in front.
		a = lerpf(a, -0.9 + 0.3 * sin(_t * 30.0 + z), _scramble * walking)
		a = lerpf(a, 1.75 + 0.25 * sin(_t * 24.0 + z), _brake)
		b = lerpf(b, 0.25, _brake)
		# The shoulders turning takes this one forward or back: the hand stays up in front of the chin.
		a += (twist - Puppet3D.TURN) * (-0.45 if far else 0.6) * (1.0 - clampf(g * 1.6, 0.0, 1.0))
		if _aloft > 0.0:
			# Up on the push-off, out for balance at the top, floating up on the way down.
			var fall := clampf(0.5 - body_velocity.y / 520.0, 0.0, 1.0)
			var flap := sin(_t * 15.0 + (0.0 if far else 1.4)) * 0.14 * fall
			var up := lerpf(lerpf(2.3 if far else -0.5, 1.9 if far else 1.35, fall) + flap, 0.9, _tuck)   # tucked: hugging the knees
			a = lerpf(a, up, _aloft)
			b = lerpf(b, lerpf(lerpf(0.7, 0.55, fall) + flap, 1.3, _tuck), _aloft)
			out = lerpf(out, lerpf(lerpf(0.25, 0.6, fall), 0.0, _tuck), _aloft)
		if _f._move_name == "kick" and not far:   # the near hand stays up in front of the chin
			a = 1.25 - spine * 0.5
			b = 1.55
		var ow := _reeling()
		if ow > 0.0:
			var flung := _hurt_arm(far)
			a = lerpf(a, flung.x, ow)
			b = lerpf(b, flung.y, ow)
			out = lerpf(out, flung.z, ow)
		if cheer > 0.0:   # both fists in the air, pumping
			var pump := sin(_t * 14.0 + (0.0 if far else 0.5))
			a = lerpf(a, 2.75 + 0.15 * pump, cheer)
			b = lerpf(b, 0.35 + 0.35 * pump, cheer)
			out = lerpf(out, 0.35, cheer)
		# Rag-doll arms: the pose is only where they would like to be.
		var loose: Array = _flops[hand]
		var stiff := lerpf(7.5, float(_walk.flop) * 1.5, walking)
		stiff = lerpf(stiff, 4.5, maxf(_aloft, ow))
		(loose[0] as Spring).hz = stiff
		(loose[0] as Spring).damping = 0.42
		(loose[1] as Spring).hz = stiff * 0.85
		(loose[1] as Spring).damping = 0.3
		if _reel >= 0.0 and _reel < 0.03 or own < 0.05:   # the hit-stop has to hold on the pose itself
			(loose[0] as Spring).snap(a)
			(loose[1] as Spring).snap(b)
		else:
			for i_ in 2:   # the short way round (after a windmill)
				(loose[i_] as Spring).x = (a if i_ == 0 else b) + wrapf((loose[i_] as Spring).x - (a if i_ == 0 else b), -PI, PI)
			a = (loose[0] as Spring).to(a, delta)
			# The forearm is thrown out by the upper arm's swing.
			(loose[1] as Spring).v -= clampf((loose[0] as Spring).v, -20.0, 20.0) * 3.0 * delta
			b = maxf((loose[1] as Spring).to(b, delta), -0.45)
		a += spine
		upper += wrapf(a - upper, -PI, PI) * own
		lower += wrapf(a + b - lower, -PI, PI) * own
		out *= own
		inward = lerpf(inward, 0.12 + 0.2 * run, own * maxf(g, 1.0 - calm))
	var depth := signf(z)
	var rubber := 1.0 + _rubber.x
	var elbow := root + _down(upper, out * depth) * UPPER_ARM * s * rubber
	var fist := elbow + _down(lower, inward * depth) * FOREARM * s * rubber
	# A striking fist and a held weapon are where the physics has them, whatever the shoulders do: stretch to it.
	var striking := _f._move_name == "punch" and _f._attack_limb == limb
	var hold := 1.0 if hand == "R" and _f.weapon else 0.0
	if striking:
		var data := _f._move_data("punch")
		var on: bool = _f._attack_elapsed >= data.windup and _f._attack_elapsed < data.hold_end
		fists[hand] = move_toward(fists[hand], 1.0 if on else 0.0, 0.34)
		hold = maxf(hold, 1.0 if on else 0.5)
	else:
		fists[hand] = move_toward(fists[hand], 0.0, 0.12)
	if hold > 0.0:
		var real := _local((_f.parts["Lower" + limb] as RigidBody2D).to_global(Vector2(0, 4.5) * s))
		if striking:   # the shoulder comes forward with the punch, and the fist goes that much further
			var shoulder := _local((_f.parts["Upper" + limb] as RigidBody2D).to_global(Vector2(0, -4.5) * s))
			real.x += maxf(root.x - shoulder.x, 0.0) * 0.9
		real.z = lerpf(fist.z, z * 0.35 * s, 0.7 if striking else 0.0)
		var solved := _reach(root, fist.lerp(real, hold), UPPER_ARM * s, FOREARM * s,
				(elbow - root) + Vector3(-0.2, -1.0, 0.4 * depth) * s, 1.3)
		elbow = solved[0]
		fist = solved[1]
	var dance := _dancing()
	if dance > 0.0:
		var out_x := 1.0 if far else -1.0   # facing the camera, the far arm is the one ahead
		var target := root + Vector3(out_x * 5.0 + 5.0 * _kick_side(), -10.0 + 3.0 * absf(_kick_side()), 5.0) * s
		if hand == _loser_hand():
			var brow: Transform3D = (pose["Head"] as Transform3D).orthonormalized()
			# On the forehead: the head faces the camera, so its own x points there and its z to the side.
			target = brow * (Vector3(7.6, 5.2, 0.0) * _f._hs) + Vector3(-2.4 * side, 0, 0) * s
		var solved := _reach(root, fist.lerp(target, dance), UPPER_ARM * s, FOREARM * s, Vector3(out_x, -0.5, 0.3), 1.3)
		elbow = solved[0]
		fist = solved[1]
		if hand == _loser_hand():   # it has to read as an L whichever way they face: the thumb to the right of the screen
			pose["Loser"] = Transform3D(Basis.from_scale(Vector3(side, 1, 1) * s), fist + Vector3(0, 0, 1.2) * s)
	var nap := _napping()
	if nap > 0.0:   # hands behind the head (a held weapon hangs in the air by itself: magic)
		var skull: Transform3D = pose["Head"]
		var behind := skull.origin + Basis(Vector3.BACK, -0.3) * Vector3(-5.6, -0.5, 2.6 * depth) * _f._hs
		var solved := _reach(root, fist.lerp(behind, nap), UPPER_ARM * s, FOREARM * s, Vector3(-0.7, 0.3, depth), 1.2)
		elbow = solved[0]
		fist = solved[1]
	# The rest of the taunts. Holding something, the free (far) hand does what the near one would have done.
	var part := hand if _f.weapon == null else ("R" if far else "")
	if _act.has(part):
		var flip := 1.0 if part == hand else -1.0
		var to: Array = _act[part]
		var where := (to[1] as Vector3) * Vector3(1, 1, flip)
		var aim := center + Basis(Vector3.BACK, spine) * Vector3(0, SHOULDER * s, 0) + where * s
		if to[0] == "head":
			var skull: Transform3D = pose["Head"]
			aim = skull.origin + where * _f._hs
		elif to[0] == "torso":
			aim = where * s
		var solved := _reach(root, fist.lerp(aim, taunting()), UPPER_ARM * s, FOREARM * s, (to[2] as Vector3) * Vector3(1, 1, flip), 1.15)
		elbow = solved[0]
		fist = solved[1]
		if part == "R":
			_pose_prop(fist)
	_place_limb(limb, root, elbow, fist, UPPER_ARM * s, FOREARM * s, 4.5, 4.5, twist)


## The loser dance: which leg is out, and how far (+1 the far one, all the way; -1 the near one).
func _kick_side() -> float:
	return sin(_dance * PI)


func _pose_prop(fist: Vector3) -> void:
	match _f.stats.taunt:
		"slipper":
			pose["Prop"] = Transform3D(Basis(Vector3.BACK, _act.prop).scaled(Vector3.ONE * _s), fist)
		"moto":   # in both hands, until he lets go: then it drops to the floor and lies there
			var fall: float = _act.fall
			var at := fist + Taunts.BAR * (1.0 if _f.weapon == null else -1.0) * _s if fall <= 0.0 else _bars_at
			if fall <= 0.0:
				_bars_at = at
			else:
				var floor_y := -_f._ground_dist + 5.0 * _s
				var drop := sqrt(maxf(at.y - floor_y, 0.0) / (22.0 * _s))   # beats until it lands; then one bounce
				var bounce := clampf((fall - drop) / 0.9, 0.0, 1.0)
				at.y = maxf(at.y - 22.0 * fall * fall * _s, floor_y) + 5.0 * sin(PI * bounce) * _s
				at.x += 9.0 * minf(fall / (drop + 0.9), 1.0) * _s
			var tip := 0.9 * minf(fall / 1.5, 1.0)
			pose["Prop"] = Transform3D(Basis(Vector3.BACK, _act.prop - tip).scaled(Vector3.ONE * _s), at)
		"goal":
			pose["Prop"] = Transform3D(Basis(Vector3.BACK, -_act.prop).scaled(Vector3.ONE * _s), (_act.ball as Vector3) * _s)
		"paint":   # the bristles stay on the stroke, however far the arm gets
			var to := (_act.tip as Vector3) * _s - fist
			var turn := lerp_angle(_act.prop, atan2(to.y, to.x), _act.painting)
			pose["Prop"] = Transform3D(Basis(Vector3.BACK, turn).scaled(Vector3.ONE * _s), fist)
		"shine":   # it pops out, turns a little and shrinks away
			var u := clampf((_act_time() - 6.0) / 2.6, 0.0, 1.0)
			var skull: Transform3D = pose["Head"]
			var big := maxf(sin(PI * pow(u, 0.6)), 0.01) * 1.3 * _s
			pose["Prop"] = Transform3D(Basis(Vector3.BACK, 0.8 * u) * Basis.from_scale(Vector3.ONE * big),
					skull.origin + Vector3(2.4, 5.2, 7.0) * _f._hs)


## The hand that makes the L: the one on the left of the screen, unless it is holding something.
func _loser_hand() -> String:
	return "R" if side > 0 and _f.weapon == null else "L"


## Where a hit throws an arm: x = the upper arm from the spine, y = the elbow, z = out to the side.
func _hurt_arm(far: bool) -> Vector3:
	var u := maxf(_reel, 0.0) / REEL_TIME
	var late := smoothstep(0.2, 0.6, u)
	var flap := sin(_t * 26.0 + (0.0 if far else 2.0)) * 0.25 * (1.0 - u)
	match _reel_kind:
		"head":   # left behind in front as the body goes, then flapping for balance
			return Vector3(lerpf(1.75 if far else 1.2, 0.9 if far else -0.4, late) + flap, lerpf(0.25, 0.8, late) + flap, 0.45)
		"gut":    # straight out over the fist, then both hands on the belly
			return Vector3(lerpf(1.95 if far else 1.7, 0.75, late), lerpf(0.1, 1.75, late), lerpf(0.2, -0.1, late))
		"back":   # flung up behind
			return Vector3(lerpf(-1.5 if far else -1.9, -0.4, late) + flap, lerpf(0.5, 1.0, late), 0.5)
		"leg":    # grabbing at the shin
			return Vector3(1.0 if far else 0.85, 0.55 + flap, 0.05)
	# Off balance: windmills.
	return Vector3(_t * 19.0 + (0.0 if far else PI), 0.25, 0.4)


## Both feet off the ground for the first moments of a punch in the belly.
static func _hop(u: float) -> float:
	return sin(PI * clampf(u / 0.4, 0.0, 1.0))


## The head's extra turn: whipped round by a hit, or shaking the stars out after getting up.
func _head_shake() -> float:
	var k := _shake_off / SHAKE_OFF_TIME
	return _whip.x + _whirl + 0.75 * sin(_shake_off * 34.0) * sin(PI * k)


## The head flattened along the blow (or from above), and bulging out the other ways.
func _dented() -> Basis:
	var d := _dent.x
	if _dent_down:
		return Basis.from_scale(Vector3(1.0 + 0.5 * d, 1.0 - d, 1.0 + 0.5 * d))
	return Basis.from_scale(Vector3(1.0 - d, 1.0 + 0.55 * d, 1.0 + 0.4 * d))


func _pose_leg(foot: String, pelvis: Vector3, hips: float, phase: float, g: float, calm: float,
		cheer: float, woozy: float, kicking: bool) -> void:
	var s := _s
	var far := foot == "L"
	var z := -2.3 if far else 2.3
	var limb := "Leg" + foot
	var root := pelvis + Basis(Vector3.UP, -hips) * Vector3(0, 0, z * s)
	var thigh := _phys_angle("Upper" + limb)
	var shin := _phys_angle("Lower" + limb)
	var rubber := 1.0 + _rubber.x * 0.8
	var knee := root + _down(thigh) * THIGH * s * rubber
	var ankle := knee + _down(shin) * SHIN * s * rubber
	var own := 0.0 if kicking else _own_legs * _w
	var tilt := shin       # the foot's own angle: at first square to the shin
	if own > 0.001:
		var goal := Vector3.ZERO
		var sole := 0.0
		if _aloft < 1.0:
			var step := _step(phase + (0.0 if far else PI), g)
			var stance: float = 1.2 * _style.stance * (1.0 if far else -1.0) * s
			if _f.posture == Fighter.Posture.DUCK or _f.blocking or _reel >= 0.0:
				stance *= 1.35
			if _f._move_name == "punch":   # step into it
				stance *= 1.5
			var walk := clampf(g * 2.6, 0.0, 1.0)
			var x := lerpf(stance, step.x * _run_dir * s, walk)
			var ground := _ground_at(x, -_f._ground_dist if _f._ground_dist > 0.0 else pelvis.y - PELVIS_HEIGHT * s, foot)
			# Standing still, the heels come up with the bounce.
			var toes := calm * absf(sin(_t * float(_style.hz) * PI)) * 0.14 * float(_style.bounce)
			sole = lerpf(-toes, step.z * _run_dir, walk) - 0.25 * cheer * absf(sin(_t * 7.0))
			var lift: float = step.y * walk * s + TOE * s * sin(maxf(-sole, 0.0)) * 0.9
			lift += cheer * maxf(0.0, absf(sin(_t * 7.0)) * 3.2 - 1.2) * s
			if _brake > 0.0:   # heels in
				x = lerpf(x, (8.0 if far else 5.0) * s, _brake)
				lift *= 1.0 - _brake
				sole = lerpf(sole, 0.6, _brake)
			goal = Vector3(x, ground + ANKLE * s + lift, z * s)
			if not far:
				goal.z += 0.6 * s
			var ow := _reeling() * (1.0 - walk)
			if ow > 0.0:
				var u := _reel / REEL_TIME
				var mine := foot == _reel_foot
				var move := Vector3.ZERO
				match _reel_kind:
					"head":   # a stumble back on one foot, the other's toes coming up
						move = Vector3(-6.5 if mine else 1.0, 4.0 * _hop(u) if mine else 0.0, 0)
						sole += (-0.5 * _hop(u) if mine else 0.55 * _hop(u)) * ow
					"gut":
						move = Vector3(1.5, 3.4 * _hop(u), 0)
						sole -= 0.5 * _hop(u) * ow
					"back":   # tripping forward
						move = Vector3(7.0 if mine else -1.5, 3.5 * _hop(u) if mine else 0.0, 0)
						sole -= 0.0 if mine else 0.6 * _hop(u) * ow
					"leg":    # the sore one up, hopping on the other
						move = Vector3(4.5, 7.5, 0) if mine else Vector3(-1.5, 2.2 * absf(sin(u * TAU)), 0)
						sole += (0.4 if mine else 0.0) * ow
				goal += move * s * ow * minf(_reel_power, 1.2)
		if _aloft > 0.0:
			# Rising: one knee driven up and the other leg trailing. Falling: both reach down for the ground.
			var fall := clampf(0.45 - body_velocity.y / 420.0, 0.0, 1.0)
			var paddle := sin(_t * 11.0 + (0.0 if far else PI)) * 0.12 * fall
			var a := lerpf(1.25 if far else -0.35, 0.55 if far else 0.1, fall) + paddle
			var b := lerpf(-1.9 if far else -0.75, -0.75 if far else -0.55, fall)
			a = lerpf(a, 1.75 if far else 1.6, _tuck)
			b = lerpf(b, -2.3, _tuck)
			var lean := _phys_angle("Torso")
			var held := root + _down(a + lean) * THIGH * s + _down(a + b + lean) * SHIN * s
			goal = goal.lerp(held, _aloft)
			sole = lerpf(sole, a + b * 0.6 - 0.35 * (1.0 - fall), _aloft)
		# Noodle knees: they swing round every which way instead of bending forward.
		var wobble := maxf(_noodle, woozy * 0.6) * (1.0 - _aloft) * calm
		var round_ := _t * 17.0 + (0.0 if far else 2.2)
		var hint := Vector3(1.0, 0.25, 0.12 * signf(z)).lerp(Vector3(0.25 + 0.9 * cos(round_), 0.2, 0.9 * sin(round_)), wobble)
		var solved := _reach(root, ankle.lerp(goal, own), THIGH * s, SHIN * s, hint, 1.1)
		knee = solved[0]
		ankle = solved[1]
		var drawn := atan2((ankle - knee).x, -(ankle - knee).y)
		tilt = lerpf(drawn, sole, own)
		shin = drawn
	elif _f.grounded and _w > 0.0 and _f._ground_dist > 0.0:
		# A kicking foot swings over the floor, not through it.
		var floor_y := -_f._ground_dist + (ANKLE + 0.6) * s
		if ankle.y < floor_y:
			ankle.y = lerpf(ankle.y, floor_y, _w)
			var solved := _reach(root, ankle, THIGH * s, SHIN * s, Vector3(1.0, 0.25, 0.0), 1.0)
			knee = solved[0]
			ankle = solved[1]
	var dance := _dancing()
	if dance > 0.0:
		var dir := 1.0 if far else -1.0
		var kick := maxf(_kick_side() * dir, 0.0)
		var ground := -_f._ground_dist if _f._ground_dist > 0.0 else pelvis.y - PELVIS_HEIGHT * s
		var goal := Vector3(dir * (2.6 + 11.5 * kick), ground / s + ANKLE + 7.5 * kick, 1.0) * s
		var solved := _reach(root, ankle.lerp(goal, dance), THIGH * s, SHIN * s, Vector3(dir * 0.5, 0.2, 1.0), 1.1)
		knee = solved[0]
		ankle = solved[1]
		tilt = lerpf(tilt, shin, dance)
	var nap := _napping()
	if nap > 0.0:   # stretched out, the near leg crossed over the far one, its foot wagging
		var goal := root + Vector3(1.0 if far else 6.0, -18.5 if far else -16.5, 0.0) * s
		var solved := _reach(root, ankle.lerp(goal, nap), THIGH * s, SHIN * s, Vector3(1.0, 0.0, 0.0), 1.1)
		knee = solved[0]
		ankle = solved[1]
		tilt = lerpf(tilt, shin + (0.0 if far else 0.3 * sin(_t * 5.0)), nap)
	if _act.has("foot_" + foot):
		var at: Vector3 = _act["foot_" + foot]
		var ground := -_f._ground_dist if _f._ground_dist > 0.0 else pelvis.y - PELVIS_HEIGHT * s
		var goal := Vector3(at.x, ground / s + ANKLE + at.y, at.z) * s
		var solved := _reach(root, ankle.lerp(goal, taunting()), THIGH * s, SHIN * s, Vector3(1.0, 0.1, 0.1 * signf(z)), 1.1)
		knee = solved[0]
		ankle = solved[1]
		var drawn := atan2((ankle - knee).x, -(ankle - knee).y)
		shin = drawn
		tilt = lerpf(tilt, minf(drawn * 0.6, 0.0), taunting())   # flat on the floor, or the toes trailing
	ankles[foot] = clampf(wrapf(tilt - shin, -PI, PI), -1.2, 1.4)
	_place_limb(limb, root, knee, ankle, THIGH * s, SHIN * s, 5.0, 5.0, hips)


## One foot through the walk cycle, at this phase: x = how far ahead of the hips it is, y = how high it is lifted and
## z = the sole's angle (+ toes up), at body scale 1. On the ground the foot moves back exactly as fast as the body
## moves forward, so it stays where it was put down. The rest is the fighter's own walk (GAIT).
func _step(phase: float, g: float) -> Vector3:
	var half := Fighter.WALK_LEG * sin(Fighter.WALK_HIP * maxf(g, 0.35)) * float(_walk.stride)   # half of one step
	var down := minf(float(_walk.down), 11.5 / (2.0 * half))   # (no further than the legs can reach)
	var v := fposmod(phase - PI / 2.0, TAU) / TAU
	var ahead := 2.0 * half * down
	var flap := float(_walk.toes) * minf(g * 1.3, 1.0)
	if v < down:
		var u := v / down
		# The heel lands, the toes slap down after it, and it peels off again from the heel.
		var sole := lerpf(0.42, 0.0, smoothstep(0.0, 0.26, u)) - 0.7 * smoothstep(0.6, 1.0, u)
		return Vector3(lerpf(ahead, -ahead, u), 0.0, sole * flap)
	var t := (v - down) / (1.0 - down)
	var e := t * t * (3.0 - 2.0 * t)
	var up := sin(PI * pow(t, float(_walk.kick)))
	# In the air the toes hang, then flick up as the leg swings through.
	var sole := lerpf(-0.7, 0.42, smoothstep(0.3, 0.9, t)) - 0.35 * up * (1.0 - t) + 0.2 * sin(TAU * t)
	return Vector3(lerpf(-ahead, ahead, e), up * float(_walk.lift) * clampf(g, 0.3, 1.0), sole * flap)


## The two bones of a limb from its three joints. `mid_a` and `mid_b`: how far down each bone its part's centre is.
func _place_limb(limb: String, root: Vector3, joint: Vector3, end: Vector3, a: float, b: float, mid_a: float, mid_b: float,
		yaw: float) -> void:
	var along_a := joint - root
	var along_b := end - joint
	var ka := along_a.length() / a
	var kb := along_b.length() / b
	stretch[limb] = kb
	var size := _art_scale("Upper" + limb)
	var da := along_a.normalized()
	var db := along_b.normalized()
	pose["Upper" + limb] = Transform3D(_bone(da, yaw) * Basis.from_scale(size * Vector3(1.0, ka, 1.0)), root + da * mid_a * _s * ka)
	pose["Lower" + limb] = Transform3D(_bone(db, yaw) * Basis.from_scale(size * Vector3(1.0, kb, 1.0)), joint + db * mid_b * _s * kb)


# --- The cat --------------------------------------------------------------------

func _pose_cat(delta: float, acting: bool) -> void:
	var s := _s
	var w := _w
	var standing := _f.grounded and _f.posture == Fighter.Posture.STAND
	var speed := absf(body_velocity.x)
	_gait = lerpf(_gait, clampf(speed / 130.0, 0.0, 1.15) if standing else 0.0, 1.0 - exp(-delta * 14.0))
	if speed > 12.0:
		_run_dir = signf(body_velocity.x)
	var g := _gait * (1.0 - _reeling())   # shoved back by a hit is not running
	var run := smoothstep(0.45, 1.0, g)
	var calm := (1.0 - clampf(g * 3.0, 0.0, 1.0)) * float(standing)
	var stride_length := 11.0 * s
	# Her own rhythm: a bounding gallop, the back arching as the paws gather and stretching as they reach.
	if standing and speed > 8.0:
		_cat_phase += delta * speed * PI / (stride_length * lerpf(1.0, 1.7, run))
	var bound := sin(_cat_phase)
	var breath := sin(_t * 3.0)
	# Her taunt: her bum to the nearest opponent (and a little to the camera), tail up, looking back over her shoulder.
	var show := {"away": 0.0, "hop": 0.0, "tail": 0.0, "wiggle": 0.0, "lively": 0.0, "bump": 0.0}
	if _taunt > 0.0:
		show = Taunts.flaunt(_act_time())
		for key: String in show:
			show[key] *= taunting()
		_aim_bum(delta)
	var away: float = show.away
	var wiggle: float = show.wiggle
	var about := -(2.17 + 0.82 * _bum_side) * away + 0.3 * wiggle
	var round_ := Basis(Vector3.UP, -about)
	var yaw := Puppet3D.TURN + _turn_yaw() + _twist.x * 0.3 * w + about
	var pitch := _phys_angle("Torso") + (_lean.x * 0.5 + _jolt.x * 0.6 + 0.24 * bound * run + 0.05 * bound * g) * w + _bum_side * (0.17 * away + 0.07 * wiggle + 0.12 * float(show.bump))   # the rump up in the air
	var center := Vector3(_push.x, _dip.x * 0.6 + (0.25 * breath * calm + 2.0 * absf(cos(_cat_phase)) * run + 1.1 * absf(sin(_cat_phase)) * clampf(g * 2.0, 0.0, 1.0) * (1.0 - run)) * s, 0.0) * w
	# Hit: straight up in the air with a round back, all four legs stiff and the tail like a bottle brush.
	var hurt := _reeling() * _reel_power * w
	var leap := hurt * _hop(maxf(_reel, 0.0) / REEL_TIME) if _f.grounded else 0.0
	center += Vector3(-1.5 * hurt, 5.5 * leap, 0) * s
	center += Vector3(4.5 * float(show.bump) * _bum_side, 2.2 * away + 4.5 * float(show.hop) + 0.9 * absf(wiggle) * float(show.lively), 0) * s
	var trunk := Basis(Vector3.BACK, pitch) * Basis(Vector3.RIGHT, -0.15 * away)
	var size := _art_scale("Torso")
	var long := 1.0 + 0.11 * bound * run * w - 0.14 * minf(hurt, 1.3)
	pose["Torso"] = Transform3D(trunk * Basis(Vector3.UP, -yaw) * Basis.from_scale(size * Vector3(long, (1.0 + 0.02 * breath * calm) / long, 1.0)), center)
	var neck := center + trunk * Basis(Vector3.UP, -(yaw - Puppet3D.TURN)) * Vector3(8.0 * long + _neck.x * 0.5 * w, 2.5 + 3.5 * away, 0) * s
	neck.x -= 1.5 * _bum_side * away * s
	var head := _phys_angle("Head") * lerpf(1.0, 0.7 if standing and _f._move_name == "" else 1.0, w) + (_nod.x * 0.8 + _look * 0.8 - 0.16 * bound * run + 0.1 * sin(_cat_phase * 2.0) * g) * w + _wobble()
	var skull := _dented() * Basis(Vector3.BACK, head)
	pose["Head"] = Transform3D(skull * Basis(Vector3.UP, -(Puppet3D.HEAD_TURN + _turn_yaw() + (PI / 2.0 - 0.45 * _bum_side - Puppet3D.HEAD_TURN) * away + (_glance() + _head_shake() * 0.8) * w)) * Basis.from_scale(_art_scale("Head") * (1.0 + clampf(_swell.x, -0.08, 0.34))),
			neck + skull * (Vector3(3.0, 1.5, 0) + Vector3(2.1, 4.2, 0) * (_f.head_boost - 1.0)) * s)
	var free := 0.0 if acting or _f._flail_time > 0.0 or _f.posture != Fighter.Posture.STAND or _f._move_name != "" \
			or _f.blocking or not _f.grounded or _f.get("_maul_victim") != null else 1.0
	_own_legs = move_toward(_own_legs, free, delta * (30.0 if free == 0.0 else 9.0))
	for limb: String in ["ArmL", "ArmR", "LegL", "LegR"]:
		var front := limb.begins_with("Arm")
		var far := limb.ends_with("L")
		var z := (-2.7 if far else 2.7) * s
		var at: Vector2 = CAT_ROOTS[limb.left(3)] * s
		var a := 6.0 * s if front else 7.0 * s
		var b := 5.6 * s
		var root := center + trunk * (round_ * Vector3(at.x * long, at.y, 0.0) + Basis(Vector3.UP, -yaw) * Vector3(0, 0, z))
		var upper := _phys_angle("Upper" + limb)
		var lower := _phys_angle("Lower" + limb)
		var joint := root + _down(upper) * a
		var end := joint + _down(lower) * b
		var own := _own_legs * w
		if limb == "ArmR" and _f.weapon:
			own = 0.0
		if own > 0.001:
			# Trotting, the diagonal pairs move together; galloping, the front pair and the hind pair, just apart.
			var trot := (0.0 if far == front else PI)
			var gallop := (0.0 if front else PI * 0.8) + (0.0 if far else 0.6)
			var v := fposmod(_cat_phase + lerpf(trot, gallop, run), TAU) / TAU
			var down := lerpf(0.55, 0.4, run)
			var reach := stride_length * lerpf(1.0, 1.7, run) * down * clampf(g * 2.0, 0.0, 1.0)
			var x := 0.0
			var lift := 0.0
			if v < down:
				x = lerpf(reach, -reach, v / down)
			else:
				var t := (v - down) / (1.0 - down)
				x = lerpf(-reach, reach, t * t * (3.0 - 2.0 * t))
				lift = sin(PI * t) * lerpf(3.4, 5.2, run) * s * clampf(g * 2.5, 0.0, 1.0)
			x = root.x + x * _run_dir + (1.0 if far else -0.6) * calm * s
			var ground := _ground_at(x, -_f._ground_dist if _f._ground_dist > 0.0 else -CatFighter.CAT_RIDE * s, limb)
			lift += 4.5 * float(show.hop) * s
			if not front:   # treading with the wiggle
				lift += 2.2 * maxf(wiggle * (1.0 if far else -1.0), 0.0) * float(show.lively) * s
			var goal := Vector3(x, ground + 1.7 * s + lift + 5.0 * leap * s, lerpf(z, root.z, away))
			goal.x += (2.5 if front else -2.5) * leap * s
			var solved := _reach(root, end.lerp(goal, own), a, b, round_ * Vector3(-0.6 if front else 1.0, 0.1, 0), 1.12)
			joint = solved[0]
			end = solved[1]
		_place_limb(limb, root, joint, end, a, b, 3.2 if front else 3.5, 2.6, yaw)
	# The tail hangs off the rump, wherever that is now.
	var tail := center + trunk * Basis(Vector3.UP, -(yaw - Puppet3D.TURN)) * Vector3(-8.5 * long, 2.0, 0) * s
	for i in 2:
		var dir := _down(_phys_angle("Tail%d" % (i + 1)) + (_lean.x * 0.6 + 0.12 * sin(_t * 2.2 - i)) * w)
		var tail_up: float = show.tail
		if tail_up > 0.0:   # straight up, the tip curling and swishing
			var swish := (0.12 + 0.3 * i) * sin(_t * (6.0 + 5.0 * float(show.lively)) - i * 1.3) - 0.1 * _bum_side
			dir = dir.lerp(Vector3(swish, 1.0, 0.0), tail_up).normalized()
		var puff := 1.0 + 0.8 * minf(hurt, 1.0)
		pose["Tail%d" % (i + 1)] = Transform3D(_bone(dir, yaw) * Basis.from_scale(_art_scale("Tail%d" % (i + 1)) * Vector3(puff, 1.0, puff)), tail + dir * 4.0 * s)
		tail += dir * 8.0 * s


var _cat_phase := 0.0
var _bum_side := 1.0          # where the nearest opponent is: 1 in front of her, -1 behind


## Finds who to point it at, and follows them when they get past her.
func _aim_bum(delta: float) -> void:
	var gap := INF
	for node in _f.get_tree().get_nodes_in_group("fighters"):
		var other := node as Fighter
		if other == null or other == _f or not other.alive or not is_instance_valid(other.torso) or _f.is_ally(other):
			continue
		var x := (other.torso.global_position.x - _f.torso.global_position.x) * _f.facing
		if absf(x) < absf(gap):
			gap = x
	if absf(gap) == INF or absf(gap) < 6.0:   # nobody left, or right on top of her: as it was
		return
	_bum_side = signf(gap) if _dance < 0.3 else move_toward(_bum_side, signf(gap), delta * 6.0)


# --- The whole figure ---------------------------------------------------------------

## The extra turn to the camera while turning round: through the front, and out the other side.
func _turn_yaw() -> float:
	if _turn < 0.0:
		return 0.0
	var k := _turn * 2.0 if _turn < 0.5 else 2.0 - _turn * 2.0
	return (PI / 2.0 - Puppet3D.TURN) * sin(k * PI / 2.0)


## Left standing for a while, they look about: a slow glance at the camera and back.
func _glance() -> float:
	if _idle < 3.0:
		return 0.0
	var k := fposmod(_idle - 3.0, 5.5)
	return 0.45 * smoothstep(0.0, 0.35, k) * (1.0 - smoothstep(1.3, 1.7, k))


## Squash and stretch (from the feet on the ground, from the middle in the air) and the somersault.
func _whole_body() -> void:
	var tall := 1.0 + _squash.x * _w
	if not _cat:   # squashed on every step, stretched over it
		tall += 0.035 * clampf(_gait, 0.0, 1.0) * _w * float(_f.grounded) \
				* cos(2.0 * (_phase - PI / 2.0 - PI * float(_walk.down) - (PI / 2.0 if _walk.air else 0.0)))
	var wide := 1.0 / sqrt(tall)
	var foot := -_f._ground_dist if _f.grounded and _f._ground_dist > 0.0 else 0.0
	var k := Basis.from_scale(Vector3(wide, tall, wide))
	var all := Transform3D(k, Vector3(0, foot, 0) - k * Vector3(0, foot, 0))
	if absf(_jelly.x) > 0.004:   # swaying over the feet: the higher up, the further
		var shear := Basis(Vector3.RIGHT, Vector3(_jelly.x, 1.0, 0.0), Vector3.BACK)
		all = Transform3D(shear, Vector3(-_jelly.x * foot, 0, 0)) * all
	var nap := _napping()
	if nap > 0.0:   # flat on his back in mid-air, bobbing
		var turn := Basis(Vector3.BACK, (PI / 2.0 - 0.12 + 0.05 * sin(_t * 1.7)) * nap)
		all = Transform3D(turn, Vector3(0, (3.0 + 1.6 * sin(_t * 2.4)) * nap * _s, 0)) * all
	if _flip >= 0.0:
		var e := _flip * _flip * (3.0 - 2.0 * _flip)
		var pivot := Vector3(0, -2.0 * _s, 0)
		var spin := Basis(Vector3.BACK, -TAU * e)
		all = Transform3D(spin, pivot - spin * pivot) * all
	if absf(_splat.x) > 0.004:   # flat against the ground or the wall, from that side
		var against := -_splat_axis * 9.0 * _s
		var flat := _along(_splat_axis, 1.0 - _splat.x, 1.0 + 0.6 * _splat.x)
		all = Transform3D(flat, against - flat * against) * all
	if _smear.length() > 0.004:
		var amount := _smear.length()
		all = Transform3D(_along(Vector3(_smear.x, _smear.y, 0.0) / amount, 1.0 + amount, 1.0 - 0.45 * amount), Vector3.ZERO) * all
	if _shiver > 0.0:   # shuddering through the hit-stop
		var now := Time.get_ticks_msec() / 1000.0
		all.origin += Vector3(signf(sin(now * 170.0)) * 1.5 * _s * minf(_shiver / SHIVER_TIME, 1.0), 0, 0)
	if all.is_equal_approx(Transform3D.IDENTITY):
		return
	for part_name: String in pose:
		pose[part_name] = all * (pose[part_name] as Transform3D)


## Scales by `k` along a direction in the picture, and by `across` square to it.
static func _along(dir: Vector3, k: float, across: float) -> Basis:
	var turn := Basis(Vector3.BACK, atan2(dir.y, dir.x))
	return turn * Basis.from_scale(Vector3(k, across, across)) * turn.inverse()
