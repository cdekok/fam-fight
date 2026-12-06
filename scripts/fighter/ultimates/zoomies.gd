class_name ZoomiesUltimate
extends Ultimate
## Snowball: 3 AM ZOOMIES. A crazed hiss, then a few seconds as an orange-streaked pinball: she ricochets off
## floors, platforms and the edges of the screen, loosely steered with the stick. Every fighter she touches is
## scratched and flung (a fixed knockback: her tiny mass doesn't matter). She is NOT invulnerable: a heavy hit
## (a weapon, a combo finisher) knocks her out of it. Afterwards she flops into a loaf for a second.

const DURATION := 3.5
const SPEED := 400.0
const STEER := 5.0            # radians per second the stick can turn her
const BOUNDS := Rect2(-310, -175, 620, 320)   # bounce off the screen edges instead of flying out
const HIT_RADIUS := 17.0
const HIT_COOLDOWN := 0.5     # per target
const DAMAGE := 6.0
const KNOCKBACK := 520.0
const LIFT := 280.0
const STREAK_INTERVAL := 0.03
const SCRAMBLE_INTERVAL := 0.35

var _v := Vector2.RIGHT * SPEED
var _cooldowns := {}           # Fighter -> seconds until she can hit them again
var _streak_t := 0.0
var _ghost_t := 0.0
var _scramble_t := 0.0


func _init() -> void:
	title = "3 AM ZOOMIES"
	wind_down = 1.0
	invulnerable_while_active = false


func _on_begin() -> void:
	_cooldowns.clear()
	_v = Vector2(fighter.facing, -0.6).normalized() * SPEED
	Audio.play_at("hiss", torso_pos(), 0.0, 0.9)
	Vfx.comic_word(arena(), torso_pos() + Vector2(0, -16), "ZOOM!", fighter.stats.vfx_color, true)
	Vfx.dust(arena(), fighter._feet(), 8, 1.4)


func _active(delta: float, move: float, vertical: float) -> bool:
	# Steer: turn the velocity toward the stick, a little at a time.
	var stick := Vector2(move, vertical)
	if stick.length() > 0.3:
		var turn := wrapf(stick.angle() - _v.angle(), -PI, PI)
		_v = _v.rotated(clampf(turn, -STEER * delta, STEER * delta))
	_bounce(delta)
	fighter.set_velocity(_v)
	if absf(_v.x) > 20.0:
		fighter.facing = 1 if _v.x > 0.0 else -1
	# Face where she's going.
	fighter._drive(fighter.torso, fighter.facing * clampf(_v.y / SPEED, -0.8, 0.8), 30.0, 1.0)
	_streak_t -= delta
	if _streak_t <= 0.0:
		_streak_t = STREAK_INTERVAL
		Vfx.streak(arena(), torso_pos(), _v * 2.0, fighter.stats.vfx_color)
	_ghost_t -= delta
	if _ghost_t <= 0.0:
		_ghost_t = 0.06
		Vfx.afterimage(arena(), fighter, fighter.stats.vfx_color)
	_scramble_t -= delta
	if _scramble_t <= 0.0:
		_scramble_t = SCRAMBLE_INTERVAL
		Audio.play_at("zoomies", torso_pos(), -4.0)
	fighter._set_face("shout", 0.1)
	_scratch_everyone(delta)
	return t >= DURATION


## Bounce off whatever is ahead (the level), and off the edges of the screen.
func _bounce(delta: float) -> void:
	var from := torso_pos()
	var ahead := _v.normalized() * (SPEED * delta + 10.0 * fighter._s)
	var query := PhysicsRayQueryParameters2D.create(from, from + ahead, Fighter.WORLD_LAYER, fighter._rids)
	var hit := fighter.get_world_2d().direct_space_state.intersect_ray(query)
	if hit:
		_v = _v.bounce(hit.normal)
		_thud(hit.position)
	var p := torso_pos()
	if (p.x < BOUNDS.position.x and _v.x < 0.0) or (p.x > BOUNDS.end.x and _v.x > 0.0):
		_v.x = -_v.x
		_thud(p)
	if (p.y < BOUNDS.position.y and _v.y < 0.0) or (p.y > BOUNDS.end.y and _v.y > 0.0):
		_v.y = -_v.y
		_thud(p)
	# Always on a diagonal: never skim flat along a floor, never bounce straight up and down forever.
	if absf(_v.y) < SPEED * 0.2:
		_v.y = SPEED * 0.2 * (signf(_v.y) if _v.y != 0.0 else -1.0)
	if absf(_v.x) < SPEED * 0.3:
		_v.x = SPEED * 0.3 * (signf(_v.x) if _v.x != 0.0 else float(fighter.facing))
	_v = _v.normalized() * SPEED


func _thud(at: Vector2) -> void:
	Vfx.dust(arena(), at, 3, 0.8)
	Audio.play_at("land", at, -8.0, 1.6)


func _scratch_everyone(delta: float) -> void:
	for e: Fighter in _cooldowns.keys():
		_cooldowns[e] -= delta
	for e in enemies():
		if _cooldowns.get(e, 0.0) > 0.0:
			continue
		if e.torso.global_position.distance_to(torso_pos()) > HIT_RADIUS + 8.0 * e._s:
			continue
		_cooldowns[e] = HIT_COOLDOWN
		var dir := _v.normalized()
		hit(e, DAMAGE, Vector2(dir.x, minf(dir.y, 0.0)).normalized() * KNOCKBACK + Vector2(0, -LIFT), 2.0,
				CatFighter.SCRATCH_WORDS.pick_random())
		Vfx.claws(arena(), e.torso.global_position, fighter.stats.vfx_color, dir)
		Audio.play_at("scratch", e.torso.global_position)


## The loaf: settle down, paws tucked under, eyes half shut.
func _wind_down_step(_delta: float) -> void:
	var v := fighter.torso.linear_velocity
	if fighter.grounded:
		fighter.set_velocity(Vector2(v.x * 0.85, v.y))
	fighter._set_face("blink", 0.1)


func _on_wind_down() -> void:
	fighter.set_velocity(_v * 0.3)
	Vfx.comic_word(arena(), torso_pos() + Vector2(0, -16), "mrrp.", Color("f6efe8"), false)


func pose_overrides() -> Dictionary:
	if phase == Phase.ACTIVE:
		# Stretched out flying: front paws reaching ahead, hind legs kicked back.
		return {"UpperArmL": [1.5, 40.0], "LowerArmL": [0.0, 40.0], "UpperArmR": [1.3, 40.0], "LowerArmR": [0.0, 40.0],
				"UpperLegL": [-1.2, 40.0], "LowerLegL": [0.0, 40.0], "UpperLegR": [-1.0, 40.0], "LowerLegR": [0.0, 40.0]}
	if phase == Phase.WIND_DOWN:
		return {"UpperArmL": [0.9, 30.0], "LowerArmL": [-1.8, 30.0], "UpperArmR": [0.9, 30.0], "LowerArmR": [-1.8, 30.0],
				"UpperLegL": [1.0, 30.0], "LowerLegL": [-1.9, 30.0], "UpperLegR": [1.0, 30.0], "LowerLegR": [-1.9, 30.0]}
	return {}
