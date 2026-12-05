class_name Slipper
extends Weapon
## A throwing weapon: the attack button throws it. It flies fast and knocks the target down,
## then lies on the floor for anyone to pick up again.

const WINDUP := 0.1


func _init() -> void:
	weapon_name = "Slipper"
	throw_damage = 9.0
	throw_knockback = 300.0
	throw_lift = 110.0
	throw_speed = 620.0
	throw_spin = 26.0
	mass = 0.3
	z_index = 3
	swing_sound = "whoosh"
	throw_hit_sound = "slap"
	land_sound = "slap"
	hit_word = "THWACK!"
	tip = Vector2(0, 12)


func _build() -> void:
	var capsule := CapsuleShape2D.new()
	capsule.radius = 3.0
	capsule.height = 14.0
	_add_shape(capsule, Vector2(0, 7.5))
	var sole := PackedVector2Array()
	for i in 7:   # rounded toe
		var a := PI + PI * i / 6.0
		sole.append(Vector2(cos(a) * 3.0, 3.5 + sin(a) * 3.0))
	for i in 7:   # rounded heel
		var a := PI * i / 6.0
		sole.append(Vector2(cos(a) * 3.0, 11.5 + sin(a) * 3.0))
	_add_poly(sole, Color("e86a92"))
	_add_poly(rect_points(Vector2(-3.5, 4), Vector2(3.5, 6.5)), Color("f2f2f2"), 1)   # strap


func attack_time() -> float:
	return 0.3


func arm_pose() -> Vector3:
	if _attack_t >= 0.0 and _attack_t < WINDUP:
		return Vector3(3.0, 0.5, 40.0)    # wind up behind the head
	return HOLD_POSE


func _attack_step() -> void:
	if _attack_t >= WINDUP and holder:
		holder.throw_weapon()
