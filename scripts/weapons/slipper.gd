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


# --- Lightning Slipper (Philas's ultimate) --------------------------------------
# An electrified slipper floats straight for a moment, crackles, and calls down lightning on the first
# fighter it hits, or where it lands if it misses. After that it is an ordinary slipper again.

signal struck(at: Vector2, target: Fighter)

const ZAP := Color("fff27a")
const FLOAT_TIME := 0.3
const STRIKE_DAMAGE := 14.0
const BOLT_PROP_RADIUS := 40.0   # props this close to where the bolt lands take a heavy hit
const STRIKE_KNOCKBACK := Vector2(220, -640)
const CHAIN_RADIUS := 60.0      # the bolt jumps to anyone this close to the target ...
const MISS_RADIUS := 40.0       # ... or this close to where the slipper landed
const CHAIN_DAMAGE := 7.0
const CHAIN_KNOCKBACK := Vector2(260, -420)
const BOLT_HEIGHT := 280.0

var electrified := false
## Who called the lightning (gets the meter and KO credit, and is never struck).
var zap_owner: Fighter = null
var _float_time := 0.0
var _spark_t := 0.0
var _crackle: Node2D


## Charge the slipper (call again right after the throw: it floats straight for a moment).
func electrify() -> void:
	electrified = true
	_float_time = FLOAT_TIME
	gravity_scale = 0.0
	throw_damage = 10.0
	hit_word = "ZAP!"
	if _crackle == null:
		_crackle = Node2D.new()
		_crackle.z_index = 4
		_crackle.draw.connect(_paint_crackle)
		add_child(_crackle)


func _physics_process(delta: float) -> void:
	super(delta)
	if not electrified:
		return
	if holder:
		_float_time = FLOAT_TIME
	_float_time -= delta
	if _float_time <= 0.0:
		gravity_scale = 1.0
	_spark_t -= delta
	if _spark_t <= 0.0:
		_spark_t = 0.03
		Vfx.sparks(get_parent(), global_position, ZAP, 2, 90.0)
	if _crackle:
		_crackle.queue_redraw()
	# Thrown out of steam without hitting anything: strike where it is.
	if _thrown_time <= 0.0 and holder == null:
		_strike(global_position, null)


func _on_throw_hit(other: Fighter) -> void:
	if electrified:
		_strike(other.torso.global_position, other)


## Blocking the electrified slipper stops the bolt: the charge fizzles out.
func _on_throw_blocked(_other: Fighter) -> void:
	if not electrified:
		return
	electrified = false
	gravity_scale = 1.0
	hit_word = "THWACK!"
	if _crackle:
		_crackle.queue_free()
		_crackle = null
	Vfx.sparks(get_parent(), global_position, ZAP, 10, 150.0)
	Audio.play_at("hiss", global_position, -4.0)


func _on_throw_landed() -> void:
	if electrified:
		_strike(global_position, null)


func _strike(at: Vector2, target: Fighter) -> void:
	electrified = false
	gravity_scale = 1.0
	hit_word = "THWACK!"
	if _crackle:
		_crackle.queue_free()
		_crackle = null
	var caster: Fighter = zap_owner if is_instance_valid(zap_owner) else null
	var parent := get_parent()
	Vfx.lightning(parent, at + Vector2(randf_range(-30, 30), -BOLT_HEIGHT), at, ZAP, 1.4)
	Audio.play_at("thunder", at)
	Audio.play_at("zap", at, -2.0)
	hit_landed.emit(4.0, at, ZAP)
	var level: Level = parent.get("level")
	if level:
		level.blast(at, BOLT_PROP_RADIUS, STRIKE_DAMAGE * 3.0, caster)
	var side := signf(_flight_velocity.x) if absf(_flight_velocity.x) > 1.0 else 1.0
	if target and target.alive and not target.invulnerable:
		target.take_hit(STRIKE_DAMAGE, Vector2(side * STRIKE_KNOCKBACK.x, STRIKE_KNOCKBACK.y), target.torso, true, caster,
				Fighter.Guard.NONE)
		target.xray()
		target.daze(1.4)   # (the throw hit already popped a "ZAP!")
	else:
		Vfx.shockwave(parent, at, 1.5)
		Vfx.comic_word(parent, at + Vector2(0, -14), "KRAKOOM!", ZAP, true)
	# The bolt jumps to anyone standing too close.
	var radius := CHAIN_RADIUS if target else MISS_RADIUS
	for node in get_tree().get_nodes_in_group("fighters"):
		var f := node as Fighter
		if f == null or f == target or f == caster or not f.alive or f.invulnerable or (caster and caster.spares(f)):
			continue
		var d := f.torso.global_position - at
		if d.length() > radius:
			continue
		Vfx.lightning(parent, at, f.torso.global_position, ZAP, 0.6)
		var away := signf(d.x) if absf(d.x) > 1.0 else side
		f.take_hit(CHAIN_DAMAGE, Vector2(away * CHAIN_KNOCKBACK.x, CHAIN_KNOCKBACK.y), f.torso, true, caster,
				Fighter.Guard.NONE)
		f.xray()
		f.daze(1.0)
	struck.emit(at, target)


## Little lightning arcs jumping around the slipper.
func _paint_crackle() -> void:
	for i in 3:
		var a := randf() * TAU
		var from := Vector2(0, 8) + Vector2.from_angle(a) * 3.0
		var pts := PackedVector2Array([from])
		var p := from
		for j in 3:
			p += Vector2.from_angle(a + randf_range(-0.9, 0.9)) * randf_range(2.5, 4.5)
			pts.append(p)
		_crackle.draw_polyline(pts, Color(ZAP, 0.9), 1.0)
	_crackle.draw_circle(Vector2(0, 8), 6.0, Color(ZAP, 0.18))
