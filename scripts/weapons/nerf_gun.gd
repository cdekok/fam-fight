class_name NerfGun
extends Weapon
## A foam dart blaster: the only ranged weapon. Each press of attack raises it along the aim and fires
## a NerfDart: a light, fast hit that makes the target flinch (never a launch) and leaves the dart stuck
## to them for a moment. It holds a few darts, shown as orange pips along the top.
## Empty, attack dry-fires once ("click"), and the next press throws the blaster at them instead.
## An empty blaster lying on the floor poofs away after a while.

const AMMO := 6
const RAISE := 0.06          # firing from the hip: the arm comes up before the dart leaves
const COOLDOWN := 0.24
const RECOIL := 0.08
const READY_TIME := 0.7      # stays raised this long after a shot, so follow-ups fire at once
const SPREAD := 0.04
const EMPTY_LIFETIME := 4.0
const MUZZLE := Vector2(2.5, 18)

const BODY := Color("2f6fd6")
const BODY_DARK := Color("1f4a99")
const ACCENT := Color("ff7a1a")
const TRIM := Color("ffd23f")
const INK := Color("1e1820")

var ammo := AMMO

var _art: Node2D
var _fire_at := 0.0
var _fired := false
var _dry_fired := false
var _ready_t := 0.0          # > 0: held up and aimed
var _empty_t := 0.0


func _init() -> void:
	weapon_name = "Nerf Blaster"
	throw_damage = 7.0
	throw_knockback = 300.0
	throw_lift = 100.0
	throw_speed = 520.0
	throw_spin = 16.0
	mass = 0.5
	z_index = 3
	swing_sound = "nerf_shot"
	hit_sound = "dart_hit"
	throw_hit_sound = "clunk"
	land_sound = "clunk"
	hit_word = "CLONK!"
	tip = MUZZLE


func _build() -> void:
	var box := RectangleShape2D.new()
	box.size = Vector2(9, 22)
	_add_shape(box, Vector2(0.5, 7))
	_art = Node2D.new()
	_art.draw.connect(_paint)
	add_child(_art)


func grab_point() -> Vector2:
	return to_global(Vector2(0, 5))


## Keep the grip pointing at the floor whichever way the holder faces (local +X is "up" facing right).
func follow_hand(forearm: RigidBody2D) -> void:
	super(forearm)
	if holder and _art.scale.x != holder.facing:
		_art.scale.x = holder.facing


func muzzle_point() -> Vector2:
	return to_global(Vector2(MUZZLE.x * _art.scale.x, MUZZLE.y))


# --- Shooting -----------------------------------------------------------------

func try_attack() -> void:
	if _attack_t >= 0.0 or holder == null:
		return
	if ammo <= 0:
		if _dry_fired:
			holder.throw_weapon()   # out of darts: chuck the whole thing
			return
		_dry_fired = true
		_attack_t = 0.0
		_fired = true
		Audio.play_at("tick", global_position, -2.0, 0.7)
		Vfx.comic_word(get_parent(), muzzle_point() + Vector2(0, -8), "click.", Color("c9ced8"))
		return
	_attack_t = 0.0
	_fired = false
	_fire_at = 0.0 if _ready_t > 0.0 else RAISE
	_ready_t = READY_TIME


func attack_time() -> float:
	return COOLDOWN


func _attack_step() -> void:
	if _fired or _attack_t < _fire_at or holder == null:
		return
	_fired = true
	ammo -= 1
	_art.queue_redraw()
	var dart := NerfDart.new()
	var dir := holder.aim_dir().rotated(randf_range(-SPREAD, SPREAD))
	dart.velocity = dir * NerfDart.SPEED + holder.torso.linear_velocity * 0.3
	dart.shooter = holder
	dart.position = muzzle_point()
	get_parent().add_child(dart)
	Audio.play_at(swing_sound, dart.position, -3.0)
	Vfx.sparks(get_parent(), dart.position, Color("fff6e0"), 3, 90.0, dir)   # a puff of air
	holder.torso.apply_central_impulse(-dir * 12.0 * holder.torso.mass)   # a little kick back


func _physics_process(delta: float) -> void:
	super(delta)
	if _trail:
		_trail.emitting = _thrown_time > 0.0   # shooting isn't a swing: no trail
	if holder:
		_ready_t = maxf(0.0, _ready_t - delta)
		_empty_t = 0.0
	elif ammo <= 0 and _thrown_time <= 0.0:
		_empty_t += delta
		if _empty_t > EMPTY_LIFETIME:
			Vfx.smoke(get_parent(), global_position, 4)
			queue_free()


## Held low and ready; raised along the aim to shoot, with a little kick up as each dart leaves.
func arm_pose() -> Vector3:
	if holder == null or (_ready_t <= 0.0 and not is_attacking()):
		return Vector3(PI / 2.0 - 0.55, 0.15, 28.0)
	var aim := holder.aim_dir()
	var angle := atan2(-aim.y, absf(aim.x))
	if holder.posture == Fighter.Posture.DUCK:
		angle += Fighter.DUCK_LEAN   # (the aim is from the world's level, so undo a duck's hunch)
	if _fired and _attack_t >= 0.0 and _attack_t - _fire_at < RECOIL:
		angle += 0.35
	return Vector3(PI / 2.0 + angle, 0.0, 45.0)


func _on_picked_up() -> void:
	_dry_fired = false
	_ready_t = 0.0


# --- Art --------------------------------------------------------------------------
# Local space with the holder facing right: +Y runs down the barrel (forward), +X is up.

func _paint() -> void:
	# Grip, raked back, with a trigger guard.
	_poly(PackedVector2Array([Vector2(0, -4), Vector2(0, 1), Vector2(-7, -1), Vector2(-7, -6)]), ACCENT)
	_art.draw_polyline(PackedVector2Array([Vector2(0, 2), Vector2(-3, 2.5), Vector2(-3, 5), Vector2(0, 6)]), INK, 1.0)
	# Body and priming slide.
	_poly(rect_points(Vector2(0, -6), Vector2(5, 12)), BODY)
	_art.draw_rect(Rect2(0.5, 6, 4, 1), BODY_DARK)
	_poly(rect_points(Vector2(-1.5, 7), Vector2(1, 12)), TRIM)
	# Barrel and the orange muzzle.
	_poly(rect_points(Vector2(1, 12), Vector2(4, 17)), BODY_DARK)
	_poly(rect_points(Vector2(0.5, 16.5), Vector2(4.5, 19)), ACCENT)
	# Darts left: a row of pips along the top.
	for i in AMMO:
		var col := ACCENT if i < ammo else Color(BODY_DARK, 0.9)
		_art.draw_rect(Rect2(5.5, -4.5 + i * 2.5, 1.5, 1.5), col)


func _poly(points: PackedVector2Array, col: Color) -> void:
	_art.draw_colored_polygon(points, col)
	var closed := points.duplicate()
	closed.append(points[0])
	_art.draw_polyline(closed, INK, 1.0)
