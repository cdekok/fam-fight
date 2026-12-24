class_name ComebackGift
extends RigidBody2D
## Grandma's present for whoever keeps losing: it falls next to them, and only they can open it, by walking into it.
## The golden weapon in it goes straight into their hand. After that it is a weapon like any other: knock it out of
## their hands and it's yours. See `_player_to_help` in the arena for who gets one.

const SIZE := 18.0
const DROP_HEIGHT := 130.0
const ASIDE := 44.0             # how far next to them it lands
const REACH := Vector2(20, 36)
const PATIENCE := 7.0           # seconds; not fetched by then, it drops next to them again
const RIBBON := Color("ffcf3d")
const INK := Color("1e1820")

## Who it is for, what is in it, and the arena it falls in. Set these before adding it.
var fighter: Fighter
var type: GDScript
var arena: Node

var _t := 0.0
var _waited := 0.0


func _ready() -> void:
	add_to_group("gifts")
	collision_layer = 0
	collision_mask = Fighter.WORLD_LAYER
	continuous_cd = RigidBody2D.CCD_MODE_CAST_SHAPE
	lock_rotation = true
	z_index = 4
	var box := RectangleShape2D.new()
	box.size = Vector2(SIZE, SIZE)
	var collision := CollisionShape2D.new()
	collision.shape = box
	add_child(collision)
	global_position = _drop_point()
	Audio.play_at("weapon_fall", global_position, -6.0)


## Above a floor next to them (in front if there is one, or else behind them or right on top), under any ceiling.
func _drop_point() -> Vector2:
	var me := fighter.torso.global_position
	for aside: float in [ASIDE * fighter.facing, -ASIDE * fighter.facing, 0.0]:
		var at := me + Vector2(aside, 0)
		if aside != 0.0 and (_clear(me, Vector2(aside, 0)) < absf(aside) or _clear(at, Vector2(0, 70)) >= 70.0):
			continue
		return at - Vector2(0, maxf(_clear(at, Vector2(0, -DROP_HEIGHT - SIZE)) - SIZE, 0.0))
	return me


## How far the present can go from `from` along `way` before it bumps into the level (all of `way` if it doesn't).
## It feels its whole width, so it can't end up on the edge of a shelf or a lamp over their head.
func _clear(from: Vector2, way: Vector2) -> float:
	var space := get_world_2d().direct_space_state
	var across := way.normalized().orthogonal() * (SIZE / 2.0 + 2.0)
	var free := way.length()
	for side: float in ([-1.0, 0.0, 1.0] if way.x == 0.0 else [0.0]):
		var start := from + across * side
		var hit := space.intersect_ray(PhysicsRayQueryParameters2D.create(start, start + way, Fighter.WORLD_LAYER))
		if not hit.is_empty():
			free = minf(free, start.distance_to(hit.position))
	return free


func _physics_process(delta: float) -> void:
	_t += delta
	queue_redraw()
	if not is_instance_valid(fighter) or not fighter.alive:
		Vfx.smoke(get_parent(), global_position, 6)
		queue_free()
		return
	_waited += delta
	if _waited > PATIENCE or not arena.level.kill_rect.has_point(global_position):   # out of reach: another try
		_waited = 0.0
		Vfx.smoke(get_parent(), global_position, 4)
		global_position = _drop_point()
		linear_velocity = Vector2.ZERO
		return
	var to := fighter.torso.global_position - global_position
	if absf(to.x) < REACH.x and absf(to.y) < REACH.y and fighter.can_take():
		_open()


func _open() -> void:
	var w: Weapon = arena.spawn_weapon(type, global_position)
	fighter.take(w)
	Vfx.sparks(get_parent(), global_position, RIBBON, 18, 220.0)
	Vfx.shockwave(get_parent(), global_position, 1.0)
	Vfx.comic_word(get_parent(), global_position + Vector2(0, -26), w.weapon_name.to_upper() + "!", RIBBON, true)
	Audio.play("ult_ready")
	queue_free()


func _draw() -> void:
	var h := SIZE / 2.0
	var pulse := 0.5 + 0.5 * sin(_t * 6.0)
	for i in 4:
		draw_circle(Vector2.ZERO, 24.0 - i * 4.0 + pulse * 2.0, Color(RIBBON, 0.1))
	var wrap := fighter.color if is_instance_valid(fighter) else Color.WHITE
	draw_rect(Rect2(-h - 1, -h - 1, SIZE + 2, SIZE + 2), INK)
	draw_rect(Rect2(-h, -h, SIZE, SIZE), wrap)
	draw_rect(Rect2(-h, h - 4, SIZE, 4), wrap.darkened(0.2))
	draw_rect(Rect2(-2, -h, 4, SIZE), RIBBON)
	draw_rect(Rect2(-h, -2, SIZE, 4), RIBBON)
	for side: float in [-1.0, 1.0]:   # the bow
		var loop := PackedVector2Array([Vector2(0, -h), Vector2(side * 7, -h - 7), Vector2(side * 8, -h - 1)])
		draw_colored_polygon(loop, RIBBON)
		loop.append(loop[0])
		draw_polyline(loop, INK, 1.0)
	# An arrow in their colour, bobbing over it.
	var y := -h - 16.0 - pulse * 4.0
	var arrow := PackedVector2Array([Vector2(-6, y - 7), Vector2(6, y - 7), Vector2(0, y)])
	draw_colored_polygon(arrow, wrap.lightened(0.2))
	arrow.append(arrow[0])
	draw_polyline(arrow, INK, 1.0)
