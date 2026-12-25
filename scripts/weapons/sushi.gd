class_name Sushi
extends Weapon
## A piece of salmon nigiri that now and then drops from the sky. Two ways to use it:
##   attack button: eat it (a short munch, then some HP back). A hit while munching knocks it out of your hand.
##   pick-up button: throw it like any weapon, for a little damage. It falls apart on whoever it hits.

const EAT_TIME := 0.45
const HEAL := 10.0
const RICE := Color("f7f3e8")
const RICE_SHADE := Color("ddd5c0")
const SALMON := Color("f58a5c")
const SALMON_STRIPE := Color("ffc7a6")
const NORI := Color("2a3a2c")
const HEAL_COLOR := Color("7ee08a")

var _eaten := false


func _init() -> void:
	weapon_name = "Sushi"
	counts_as_drop = false   # a snack on the side: it doesn't take up one of the weapon drop slots
	throw_damage = 4.0
	throw_knockback = 160.0
	throw_lift = 60.0
	throw_speed = 560.0
	throw_spin = 12.0
	mass = 0.2
	z_index = 3
	swing_sound = "whoosh"
	throw_hit_sound = "slap"
	land_sound = "slap"
	hit_word = "SPLAT!"
	tip = Vector2(0, 5)


func _build() -> void:
	var capsule := CapsuleShape2D.new()
	capsule.radius = 3.0
	capsule.height = 11.0
	_add_shape(capsule, Vector2(0, 5))
	# Lengthwise along +Y like every weapon: a rice block with the fish draped over its "top" (+X) side.
	_add_poly(PackedVector2Array([Vector2(-3, 0.5), Vector2(-1, -0.5), Vector2(1, -0.5), Vector2(2.5, 0.5),
			Vector2(2.5, 9.5), Vector2(1, 10.5), Vector2(-1, 10.5), Vector2(-3, 9.5)]), RICE)
	_add_poly(rect_points(Vector2(-2.5, 2), Vector2(-1.5, 3)), RICE_SHADE, 1, false)
	_add_poly(rect_points(Vector2(-2, 7), Vector2(-1, 8)), RICE_SHADE, 1, false)
	_add_poly(PackedVector2Array([Vector2(1, -1.5), Vector2(3.5, -1), Vector2(4.5, 1), Vector2(4.5, 9),
			Vector2(3.5, 11), Vector2(1, 11.5)]), SALMON, 2)
	for y in [1.5, 4.5, 7.5]:   # the fat stripes
		_add_poly(PackedVector2Array([Vector2(1.5, y), Vector2(4, y + 0.6), Vector2(4, y + 1.4),
				Vector2(1.5, y + 0.8)]), SALMON_STRIPE, 3, false)
	_add_poly(rect_points(Vector2(-3.4, 4), Vector2(4.8, 6)), NORI, 4)   # the seaweed band


func grab_point() -> Vector2:
	return to_global(Vector2(0, 5))


func attack_time() -> float:
	return EAT_TIME + 0.05


## Bring it up to the mouth and bob it while munching.
func arm_pose() -> Vector3:
	if _attack_t >= 0.0:
		var bob := sin(_attack_t * 40.0) * 0.15
		return Vector3(1.0 + bob, 2.1, 40.0)
	return HOLD_POSE


func _on_attack_start() -> void:
	if holder:
		Audio.play_at("bite", global_position, -3.0, 1.2)


func _attack_step() -> void:
	if _eaten or holder == null or _attack_t < EAT_TIME:
		return
	_eaten = true
	var eater := holder
	holder = null
	_attack_t = -1.0
	eater.weapon = null
	var at := eater.face_point()
	eater.heal(HEAL)
	eater.did.emit("sushi")
	Audio.play_at("bite", at, 0.0, 0.9)
	Audio.play_at("sparkle", at, -6.0)
	Vfx.sparks(get_parent(), at, HEAL_COLOR, 10, 110.0, Vector2.UP)
	Vfx.comic_word(get_parent(), at + Vector2(0, -12), "NOM!", HEAL_COLOR, false)
	remove_from_group("weapons")
	Replay.retire(self)


## It falls apart on whoever it hits.
func _on_throw_hit(_other: Fighter) -> void:
	Vfx.sparks(get_parent(), global_position, RICE, 8, 120.0)
	Vfx.sparks(get_parent(), global_position, SALMON, 3, 90.0)
	Replay.retire(self)
