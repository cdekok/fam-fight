class_name SuperSoaker
extends Weapon
## A pump-action water gun. Hold attack to spray: a steady stream (WaterStream) that hardly hurts but shoves whoever
## it hits along, and soaks them after a second or so (Fighter.spray). Up and down keep aiming while it sprays, and
## you can walk but not turn. Sprayed straight down in the air it holds you up for a moment, at twice the water.
## The see-through tank shows what's left. Empty, attack only dribbles once, and the next press throws it.
## In a level's water (Level.ponds), held or lying, it fills up again. An empty one left on dry land poofs away.

const REFILL_TIME := 1.5
const HOVER_DRAIN := 2.0        # spraying yourself up in the air empties it this much faster
const HOVER_FORCE := 1500.0     # px/s² up (gravity is 980)
const HOVER_RISE := 50.0        # ... until rising this fast
const RAISE := 0.08             # the arm comes up before the water does
const MIN_SQUIRT := 0.16        # a quick tap still squirts this long
const DRIBBLE_TIME := 0.4
const SPEED := 460.0
const DRIBBLE_SPEED := 70.0
const WAVER := 0.025            # radians the stream wavers up and down
const AIM_SPEED := 7.0          # radians per second the stream sweeps when you aim up or down
const AIM_LEVEL := 0.12
const AIM_UP := 0.8
const AIM_LOW := 0.08           # down on the ground is a duck, so the gun is low already: along the floor, at a cat
const AIM_DOWN := -1.4          # in the air: straight at the floor
const HISS_EVERY := 0.17
const EMPTY_LIFETIME := 4.0
const MUZZLE := Vector2(2.5, 20)
const GLASS := Color("e4f6ee")
const INK := Color("1e1820")

## Seconds of spray in a full tank.
var tank_time := 3.0
## How hard the stream pushes (1 = normal).
var push := 1.0
var tank := Rect2(5.5, -3, 5, 12)   # local, x is up
var body_color := Color("ffd23f")
var body_dark := Color("d99a1e")
var accent := Color("e8413c")

## What's in the tank, 0..1.
var water := 1.0

var _art: Node2D
var _stream: WaterStream
var _spraying := false
var _dribbling := false
var _dribbled := false          # already tried it empty: the next press throws it
var _flowing := false           # the last step sent a droplet, so the next one joins on to it
var _aim := AIM_LEVEL
var _hiss_t := 0.0
var _empty_t := 0.0
var _drawn_water := 1.0


func _init() -> void:
	weapon_name = "Super Soaker"
	throw_damage = 7.0
	throw_knockback = 300.0
	throw_lift = 100.0
	throw_speed = 500.0
	throw_spin = 14.0
	mass = 0.6
	z_index = 3
	throw_hit_sound = "clunk"
	land_sound = "clunk"
	hit_word = "CLONK!"
	tip = MUZZLE


func _build() -> void:
	var box := RectangleShape2D.new()
	box.size = Vector2(12, 24)
	_add_shape(box, Vector2(3, 7))
	_art = Node2D.new()
	_art.draw.connect(_paint)
	add_child(_art)
	_stream = WaterStream.new()
	_stream.push = push
	add_child(_stream)


func grab_point() -> Vector2:
	return to_global(Vector2(0, 5))


## Keep the grip pointing at the floor whichever way the holder faces (local +X is "up" facing right).
func follow_hand(forearm: RigidBody2D) -> void:
	super(forearm)
	if holder and _art.scale.x != holder.facing:
		_art.scale.x = holder.facing


func muzzle_point() -> Vector2:
	return to_global(Vector2(MUZZLE.x * _art.scale.x, MUZZLE.y))


# --- Spraying -----------------------------------------------------------------

func try_attack() -> void:
	if _attack_t >= 0.0 or holder == null:
		return
	if water <= 0.0:
		if _dribbled:
			holder.throw_weapon()   # nothing left: chuck the whole thing
			return
		_dribbled = true
		_dribbling = true
		Audio.play_at("soaker_empty", global_position, -3.0)
		Vfx.comic_word(get_parent(), muzzle_point() + Vector2(0, -8), "pfrt.", Color("c9e8f4"))
	else:
		_dribbling = false
	_attack_t = 0.0
	_spraying = true
	_flowing = false
	_hiss_t = 0.0
	_aim = _wanted_aim()
	holder.aim_at(_aim)


## It goes on for as long as it sprays, not for a set time.
func attack_time() -> float:
	return INF if _spraying else 0.0


func _attack_step() -> void:
	if holder == null or not _spraying:
		return
	var delta := get_physics_process_delta_time()
	_aim = move_toward(_aim, _wanted_aim(), AIM_SPEED * delta)
	holder.aim_at(_aim)
	if not _keeps_spraying():
		_spraying = false
		return
	if _attack_t < RAISE:
		return
	var dir := holder.aim_dir().rotated(sin(_attack_t * 9.0) * sin(_attack_t * 5.3) * WAVER)
	var speed := randf_range(0.6, 1.0) * DRIBBLE_SPEED if _dribbling else SPEED
	_stream.add(muzzle_point(), dir * speed + holder.torso.linear_velocity * 0.4, _flowing and not _dribbling, holder,
			holder.torso.global_position)
	_flowing = true
	if _dribbling:
		return
	var hovering := _aim < -1.0 and not holder.grounded
	if hovering:
		_hover(delta)
	water = maxf(0.0, water - delta / tank_time * (HOVER_DRAIN if hovering else 1.0))
	_hiss_t -= delta
	if _hiss_t <= 0.0:
		_hiss_t = HISS_EVERY
		Audio.play_at("soaker_spray", global_position, -9.0, lerpf(0.88, 1.0, water), 0.04)


func _keeps_spraying() -> bool:
	if holder.stun_time > 0.0 or not holder.alive or (holder.ultimate and holder.ultimate.is_running()):
		return false
	if _dribbling:
		return _attack_t < DRIBBLE_TIME
	return water > 0.0 and (_attack_t < RAISE + MIN_SQUIRT or holder.holds("attack"))


func _wanted_aim() -> float:
	var vertical := holder.stick_vertical()
	if vertical < -0.5:
		return AIM_UP
	if vertical > 0.5:
		return AIM_LOW if holder.grounded else AIM_DOWN
	return AIM_LEVEL


## The stream pushes back: pointed at the floor it holds the shooter up.
func _hover(delta: float) -> void:
	for part: RigidBody2D in holder.parts.values():
		if part.linear_velocity.y > -HOVER_RISE:
			part.linear_velocity.y = maxf(part.linear_velocity.y - HOVER_FORCE * delta, -HOVER_RISE)


func _physics_process(delta: float) -> void:
	super(delta)
	if _trail:
		_trail.emitting = _thrown_time > 0.0   # spraying isn't a swing: no trail
	if water < 1.0 and not _spraying and _in_pond():
		_refill(delta)
	if holder == null and water <= 0.0 and _thrown_time <= 0.0:
		_empty_t += delta
		if _empty_t > EMPTY_LIFETIME:
			Vfx.smoke(get_parent(), global_position, 4)
			queue_free()
	else:
		_empty_t = 0.0
	if absf(water - _drawn_water) > 0.03 or (water != _drawn_water and (water <= 0.0 or water >= 1.0)):
		_drawn_water = water
		_art.queue_redraw()


func _in_pond() -> bool:
	var level: Level = get_parent().get("level") if get_parent() else null
	if level == null:
		return false
	for pond in level.ponds:
		if pond.has_point(global_position) or (holder and pond.has_point(holder.torso.global_position)):
			return true
	return false


func _refill(delta: float) -> void:
	_dribbled = false
	water = minf(1.0, water + delta / REFILL_TIME)
	_hiss_t -= delta
	if _hiss_t <= 0.0:
		_hiss_t = 0.3
		Audio.play_at("soaker_fill", global_position, -7.0, lerpf(0.85, 1.25, water), 0.03)   # rising, like a bottle
	if water >= 1.0:
		Vfx.comic_word(get_parent(), global_position + Vector2(0, -14), "VOL!", WaterStream.WATER_LIGHT)


## Held low and ready; raised along the aim to spray.
func arm_pose() -> Vector3:
	if holder == null or not is_attacking():
		return Vector3(PI / 2.0 - 0.55, 0.15, 28.0)
	var angle := _aim
	if holder.posture == Fighter.Posture.DUCK:
		angle += Fighter.DUCK_LEAN   # (the aim is from the world's level, so undo a duck's hunch)
	return Vector3(PI / 2.0 + angle, 0.0, 45.0)


func _on_picked_up() -> void:
	_dribbled = false
	_spraying = false


func _on_released() -> void:
	_spraying = false


# --- Art --------------------------------------------------------------------------
# Local space with the holder facing right: +Y runs down the barrel (forward), +X is up.

func _paint() -> void:
	# Grip, raked back, and the pump under the barrel.
	_poly(PackedVector2Array([Vector2(0, -4), Vector2(0, 1), Vector2(-7, -1), Vector2(-7, -6)]), accent)
	_art.draw_polyline(PackedVector2Array([Vector2(0, 2), Vector2(-3, 2.5), Vector2(-3, 5), Vector2(0, 6)]), INK, 1.0)
	_poly(rect_points(Vector2(-2.5, 9), Vector2(0.5, 15)), accent)
	# The tank on top, with the water in it.
	_poly(rect_points(tank.position, tank.end), GLASS)
	if water > 0.0:
		var height := tank.size.x * water
		_art.draw_rect(Rect2(tank.position.x, tank.position.y + 0.5, height, tank.size.y - 1.0), WaterStream.WATER)
		_art.draw_rect(Rect2(tank.position.x + height - 0.8, tank.position.y + 0.5, 0.8, tank.size.y - 1.0),
				WaterStream.WATER_LIGHT)
	_poly(rect_points(Vector2(7, 9), Vector2(9.5, 11)), accent)   # the filler cap
	# Body, barrel and nozzle.
	_poly(rect_points(Vector2(0, -6), Vector2(5, 13)), body_color)
	_art.draw_rect(Rect2(0.5, -5.5, 1.5, 18), body_dark)
	_poly(rect_points(Vector2(1, 13), Vector2(4, 18)), body_color)
	_poly(rect_points(Vector2(0.5, 17.5), Vector2(4.5, 20)), accent)


func _poly(points: PackedVector2Array, col: Color) -> void:
	_art.draw_colored_polygon(points, col)
	var closed := points.duplicate()
	closed.append(points[0])
	_art.draw_polyline(closed, INK, 1.0)
