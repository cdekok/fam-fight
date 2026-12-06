class_name SpeedrunUltimate
extends Ultimate
## Kai: SPEEDRUN. The light-up sneakers blaze and Kai dash-kicks the nearest enemy, then the next nearest,
## up to three hits, leaving afterimages. Each hop locks on for a moment (a reticle flashes on the target),
## then dashes in a straight line at where the target was: jump or drop out of the way and the chain breaks.

const HOPS := 3
const FIRST_HOP := 300.0      # how far away the first target may be
const MAX_HOP := 220.0        # ... and every next one, from where Kai is
const LOCK_TIME := 0.15
const DASH_SPEED := 950.0
const HIT_RADIUS := 20.0
const DAMAGE := 8.0
const KNOCKBACK := 620.0
const LIFT := 260.0
const FINISHER := 1.35        # the last kick of the chain launches much harder
const GHOST_INTERVAL := 0.025

enum Step { LOCK, DASH }

var _step := Step.LOCK
var _step_t := 0.0
var _target: Fighter = null
var _hit: Array[Fighter] = []
var _dir := Vector2.RIGHT
var _dist_left := 0.0
var _ghost_t := 0.0
var _reticle: Reticle


func _init() -> void:
	title = "SPEEDRUN!"
	wind_down = 0.6
	invulnerable_while_active = true


func _on_begin() -> void:
	_hit.clear()
	Vfx.air_ring(arena(), fighter._feet(), fighter.stats.vfx_color)
	Vfx.sparks(arena(), fighter._feet(), fighter.stats.vfx_color, 12, 200.0)
	_reticle = Reticle.new()
	_reticle.color = fighter.stats.vfx_color
	arena().add_child(_reticle)
	_next_target(FIRST_HOP)


func _active(delta: float, _move: float, _vertical: float) -> bool:
	_step_t += delta
	if _target == null:
		return true
	match _step:
		Step.LOCK:
			fighter.set_velocity(Vector2.ZERO)
			if not _target.alive:
				return not _next_target(MAX_HOP)
			var to := _target.torso.global_position - torso_pos()
			fighter.facing = 1 if to.x >= 0.0 else -1
			_reticle.visible = true
			_reticle.global_position = _target.torso.global_position
			_reticle.k = _step_t / LOCK_TIME
			if _step_t >= LOCK_TIME:
				# Dash at where the target is now (plus a hair of lead): moving out of the way dodges it.
				var goal := _target.torso.global_position + _target.torso.linear_velocity * 0.05
				_dir = (goal - torso_pos()).normalized()
				_dist_left = torso_pos().distance_to(goal) + 14.0
				_step = Step.DASH
				_step_t = 0.0
				_reticle.visible = false
				Audio.play_at("whoosh_big", torso_pos(), -2.0, 1.3)
		Step.DASH:
			fighter.set_velocity(_dir * DASH_SPEED)
			_dist_left -= DASH_SPEED * delta
			_ghost_t -= delta
			if _ghost_t <= 0.0:
				_ghost_t = GHOST_INTERVAL
				Vfx.afterimage(arena(), fighter, fighter.stats.vfx_color.lightened(0.2))
			var foot: Vector2 = (fighter.parts["LowerLegR"] as RigidBody2D).global_position
			for e in enemies():
				if e in _hit:
					continue
				if e.torso.global_position.distance_to(torso_pos()) <= HIT_RADIUS \
						or e.torso.global_position.distance_to(foot) <= HIT_RADIUS:
					return _land(e)
			# Ran out of dash (the target dodged) or ran into a wall: the chain is broken.
			var blocked := _step_t > 0.06 and fighter.torso.linear_velocity.length() < DASH_SPEED * 0.3
			if _dist_left <= 0.0 or blocked:
				fighter.set_velocity(_dir * 120.0)
				return true
	return false


func _land(e: Fighter) -> bool:
	_hit.append(e)
	var more := _hit.size() < HOPS and _next_target(MAX_HOP)
	var k := 1.0 if more else FINISHER
	var push := Vector2(signf(_dir.x) if absf(_dir.x) > 0.1 else float(fighter.facing), minf(_dir.y, 0.0) - 0.35)
	hit(e, DAMAGE, push.normalized() * KNOCKBACK * k + Vector2(0, -LIFT * k), 3.0 * k, "")
	Audio.play_at("kick" if more else "punch_heavy", e.torso.global_position, 0.0, 1.2)
	Vfx.comic_word(arena(), e.torso.global_position, ("COMBO x%d!" % _hit.size()) if more else "NEW RECORD!",
			fighter.stats.vfx_color, true)
	if not more:
		fighter.set_velocity(Vector2(-_dir.x * 120.0, -160.0))   # bounce off the last one
		return true
	return false


## Lock onto the nearest enemy not yet hit, within `reach` and with a clear line (no platform in between).
## False if there's nobody.
func _next_target(reach: float) -> bool:
	_target = null
	var best := reach
	for e in enemies():
		if e in _hit or e.invulnerable:
			continue
		var d := e.torso.global_position.distance_to(torso_pos())
		if d <= best and _clear_line(e.torso.global_position):
			best = d
			_target = e
	_step = Step.LOCK
	_step_t = 0.0
	if _target:
		Audio.play_at("ult_lock", _target.torso.global_position, -4.0, 1.0, 0.0)
	return _target != null


func _clear_line(to: Vector2) -> bool:
	var query := PhysicsRayQueryParameters2D.create(torso_pos(), to, Fighter.WORLD_LAYER)
	return fighter.get_world_2d().direct_space_state.intersect_ray(query).is_empty()


func _wind_down_step(_delta: float) -> void:
	fighter._set_face("hurt", 0.1)   # out of breath


func pose_overrides() -> Dictionary:
	if phase != Phase.ACTIVE:
		return {}
	if _step == Step.DASH:   # a flying kick: front leg straight out, back leg tucked, arms swept back
		var aim := atan2(-_dir.y, absf(_dir.x))
		return {"UpperLegR": [PI / 2.0 + aim, 50.0], "LowerLegR": [0.0, 50.0],
				"UpperLegL": [0.9, 35.0], "LowerLegL": [-1.8, 35.0],
				"UpperArmL": [-0.9, 30.0], "LowerArmL": [0.3, 30.0],
				"UpperArmR": [-1.1, 30.0], "LowerArmR": [0.3, 30.0]}
	return {"UpperLegR": [1.5, 40.0], "LowerLegR": [-2.1, 40.0],   # chambered, ready to spring
			"UpperLegL": [0.4, 30.0], "LowerLegL": [-1.2, 30.0]}


func _on_end() -> void:
	if _reticle:
		_reticle.queue_free()
		_reticle = null
	_target = null


## A lock-on reticle that snaps shut on the target.
class Reticle extends Node2D:
	var color := Color.WHITE
	var k := 0.0

	func _ready() -> void:
		z_index = 33
		visible = false

	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var r := lerpf(26.0, 12.0, clampf(k, 0.0, 1.0))
		var spin := k * 1.5
		for i in 4:
			var a := spin + TAU * i / 4.0
			var p := Vector2.from_angle(a) * r
			var side := Vector2.from_angle(a + PI / 2.0) * 4.0
			draw_polyline(PackedVector2Array([p + side, p, p - Vector2.from_angle(a) * 4.0]), Color("1e1820"), 3.0)
			draw_polyline(PackedVector2Array([p + side, p, p - Vector2.from_angle(a) * 4.0]), color.lightened(0.4), 1.5)
		draw_circle(Vector2.ZERO, 2.0, Color(1, 0.3, 0.3))
