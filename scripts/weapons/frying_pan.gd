class_name FryingPan
extends Weapon
## Heavy overhead swing. BONK: a big ragdoll launch.

const WINDUP := 0.12
const STRIKE_END := 0.26
const DAMAGE := 18.0
const KNOCKBACK := 520.0
const LIFT := 160.0
const HEAD_CENTER := Vector2(0, 15)


func _init() -> void:
	weapon_name = "Frying Pan"
	throw_damage = 12.0
	throw_knockback = 380.0
	throw_lift = 130.0
	throw_speed = 480.0
	throw_spin = 18.0
	mass = 1.0
	z_index = 3
	swing_sound = "pan_swing"
	hit_sound = "bonk"
	throw_hit_sound = "bonk"
	land_sound = "clatter"
	hit_word = "BONK!"
	tip = Vector2(0, 18)


func _build() -> void:
	_add_shape(_rect_shape(Vector2(2, 10)), Vector2(0, 4.5))
	_add_shape(_circle_shape(6.0), Vector2(0, 15))
	_add_poly(rect_points(Vector2(-1.5, -1), Vector2(1.5, 7)), Color("5a3a22"))         # wooden grip
	_add_poly(rect_points(Vector2(-1, 7), Vector2(1, 10)), Color("8a8f99"))             # metal neck
	_add_poly(circle_points(Vector2(0, 15), 6.5, 16), Color("2e3138"))
	_add_poly(circle_points(Vector2(0, 15), 4.5, 16), Color("4d525c"), 0, false)
	_add_poly(rect_points(Vector2(-3, 12), Vector2(-1, 13)), Color("c9ced8"), 0, false)   # shine


func attack_time() -> float:
	return 0.42


func arm_pose() -> Vector3:
	if _attack_t >= 0.0 and _attack_t < WINDUP:
		return Vector3(3.3, 0.3, 30.0)    # raise it behind the head
	if _attack_t >= WINDUP and _attack_t < STRIKE_END:
		return Vector3(1.0, 0.0, 55.0)    # slam down and forward
	return HOLD_POSE


func _attack_step() -> void:
	if _attack_t >= WINDUP and _attack_t <= STRIKE_END:
		_hit_circle(to_global(HEAD_CENTER), 7.0, DAMAGE, KNOCKBACK, LIFT)
		_hit_circle(to_global(Vector2(0, 6)), 5.0, DAMAGE, KNOCKBACK, LIFT)   # the handle end counts too


func grab_point() -> Vector2:
	return to_global(Vector2(0, 10))


static func _rect_shape(size: Vector2) -> RectangleShape2D:
	var shape := RectangleShape2D.new()
	shape.size = size
	return shape


static func _circle_shape(radius: float) -> CircleShape2D:
	var shape := CircleShape2D.new()
	shape.radius = radius
	return shape
