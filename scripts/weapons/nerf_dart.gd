class_name NerfDart
extends Node2D
## A foam dart fired by the NerfGun. It flies fast and almost straight. A fighter it hits flinches (a light
## hit, no launch) and the dart sticks to them by its suction cup for a moment; a head hit stings a bit more.
## On a wall or the floor it sticks too, then drops off and fades. A raised guard swats it away.
## It isn't a physics body: it raycasts its own path each step.

const SPEED := 640.0
const GRAVITY := 120.0          # a slight droop in flight
const FALL_GRAVITY := 700.0     # once it has come unstuck
const MAX_FLIGHT := 1.2
const DAMAGE := 3.0
const HEAD_DAMAGE := 5.0
const KNOCKBACK := 110.0
const PROP_DAMAGE := 2.0
const STICK_FIGHTER := 2.5      # seconds it hangs on a fighter
const STICK_WORLD := 3.0        # ... or a wall
const FADE := 0.6
const LENGTH := 8.0

const FOAM := Color("2f6fd6")
const FOAM_DARK := Color("1f4a99")
const CUP := Color("ff7a1a")
const INK := Color("1e1820")

enum State { FLYING, STUCK, FALLING, RESTING }

var velocity := Vector2.ZERO
var shooter: Fighter = null

var _state := State.FLYING
var _timer := 0.0
var _stuck_to: Node2D = null
var _stuck_xform := Transform2D.IDENTITY   # the dart's transform in the stuck-to body's space
var _wobble := 0.0
var _exclude: Array[RID] = []


func _ready() -> void:
	z_index = 6
	rotation = velocity.angle()
	if shooter:
		for part: RigidBody2D in shooter.parts.values():
			_exclude.append(part.get_rid())


func _physics_process(delta: float) -> void:
	match _state:
		State.FLYING:
			_fly(delta)
		State.STUCK:
			_timer -= delta
			_wobble = maxf(0.0, _wobble - delta * 4.0)
			if _stuck_to == null or not is_instance_valid(_stuck_to):
				_unstick(Vector2(randf_range(-40, 40), -60))
			else:
				global_transform = _stuck_to.global_transform * _stuck_xform
				rotation += sin(_timer * 50.0) * 0.3 * _wobble
				if _timer <= 0.0:
					_unstick(Vector2(randf_range(-40, 40), -80))
		State.FALLING:
			_fall(delta)
		State.RESTING:
			_timer -= delta
			modulate.a = clampf(_timer / FADE, 0.0, 1.0)
			if _timer <= 0.0:
				queue_free()


func _fly(delta: float) -> void:
	_timer += delta
	velocity.y += GRAVITY * delta
	var from := global_position
	var to := from + velocity * delta
	var query := PhysicsRayQueryParameters2D.create(from, to + velocity.normalized() * LENGTH * 0.5,
			Fighter.WORLD_LAYER | Fighter.FIGHTER_LAYER | Destructible.PROP_LAYER, _exclude)
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		global_position = to
		rotation = velocity.angle()
		if _timer > MAX_FLIGHT:
			_unstick(velocity * 0.3)
		return
	var body: Node = hit.collider
	var at: Vector2 = hit.position
	if body is Destructible.Hurtbox:
		(body as Destructible.Hurtbox).damage(PROP_DAMAGE, velocity.normalized(), shooter)
		_bounce(at)
	elif body.has_meta("fighter"):
		_hit_fighter(body.get_meta("fighter"), body as RigidBody2D, at)
	else:
		_stick(body as Node2D, at, STICK_WORLD)
	Audio.play_at("dart_hit", at, -6.0)


func _hit_fighter(other: Fighter, part: RigidBody2D, at: Vector2) -> void:
	if not other.alive or other.invulnerable:
		_bounce(at)
		return
	var head: bool = part == other.parts.get("Head")
	var dir := velocity.normalized()
	var by: Fighter = shooter if is_instance_valid(shooter) else null
	if other.take_hit(HEAD_DAMAGE if head else DAMAGE, Vector2(signf(dir.x), -0.15) * KNOCKBACK, part, false, by):
		_bounce(at)   # blocked
		return
	var col: Color = by.stats.vfx_color if by else CUP
	var arena := get_parent()
	if arena and arena.has_method("_on_hit_landed"):
		arena._on_hit_landed(0.5 if head else 0.3, at, col)
	if not head and other.groin_hit(at, at.x - dir.x * 20.0):
		other.nutshot(dir.x)
	elif head:
		Vfx.comic_word(arena, at + Vector2(0, -10), ["BOOP!", "THWIP!", "HEADSHOT!"].pick_random(), col)
	elif randf() < 0.3:
		Vfx.comic_word(arena, at, ["THWIP!", "FWIP!", "PAP!"].pick_random(), col)
	_stick(part, at, STICK_FIGHTER)


## Plant the suction cup at `at` and ride along with `body` for `time` seconds.
func _stick(body: Node2D, at: Vector2, time: float) -> void:
	_state = State.STUCK
	_timer = time
	_wobble = 1.0
	global_position = at - velocity.normalized() * (LENGTH - 1.0)   # the cup (the front end) touches the surface
	rotation = velocity.angle()
	if body:
		_stuck_to = body
		_stuck_xform = body.global_transform.affine_inverse() * global_transform
	else:
		_stuck_to = null
		_state = State.FALLING


func _bounce(at: Vector2) -> void:
	global_position = at - velocity.normalized() * 2.0
	_unstick(Vector2(-velocity.x * 0.15, -120.0))


func _unstick(new_velocity: Vector2) -> void:
	_state = State.FALLING
	_stuck_to = null
	velocity = new_velocity
	_timer = 0.0


func _fall(delta: float) -> void:
	_timer += delta
	velocity.y += FALL_GRAVITY * delta
	var to := global_position + velocity * delta
	var query := PhysicsRayQueryParameters2D.create(global_position, to, Fighter.WORLD_LAYER)
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or velocity.y < 0.0:
		global_position = to
		rotation += signf(velocity.x + 0.01) * 12.0 * delta
		if _timer > 3.0:
			queue_free()   # fell off the stage
		return
	# Lying on the floor: flat, then it fades away.
	global_position = hit.position + Vector2(0, -1)
	rotation = 0.0 if randf() < 0.5 else PI
	_state = State.RESTING
	_timer = 1.5 + FADE


func _draw() -> void:
	# Along +X, the suction cup at the front (LENGTH).
	draw_rect(Rect2(0, -1.5, LENGTH - 2.0, 3.0), INK)
	draw_rect(Rect2(0.5, -1.0, LENGTH - 3.0, 2.0), FOAM)
	draw_rect(Rect2(0.5, 0.0, LENGTH - 3.0, 1.0), FOAM_DARK)
	draw_rect(Rect2(LENGTH - 2.5, -2.0, 2.5, 4.0), INK)
	draw_rect(Rect2(LENGTH - 2.0, -1.5, 1.5, 3.0), CUP)
