class_name SnowballWeapon
extends Weapon
## A snowball (not to be confused with Snowball the kitten). The ice rink's snow piles keep making new ones:
## pick one up, and the attack button throws it. It flies fast and bursts on whatever it hits: a fighter only
## flinches and is pushed back (no knockdown), but on the ice a push keeps you sliding, so a few snowballs in a
## row can slide someone right off the rink. Dropped or missed snowballs melt away after a while.

const WINDUP := 0.08
const HIT_DAMAGE := 4.0
const HIT_PUSH := 130.0
const HIT_LIFT := 25.0
const PROP_DAMAGE := 3.0
const MELT_TIME := 7.0           # lying around this long (not held) and it's gone
const RADIUS := 4.0
const SNOW := Color("f6faff")
const SNOW_SHADE := Color("c4dcef")

## False while it waits on a snow pile; once someone has picked it up it melts when left lying around.
var melts := true
var _lying := 0.0


func _init() -> void:
	weapon_name = "Snowball"
	counts_as_drop = false
	throw_damage = HIT_DAMAGE
	throw_speed = 580.0
	throw_spin = 10.0
	mass = 0.2
	z_index = 3
	swing_sound = "whoosh"
	throw_hit_sound = "frost_poof"
	land_sound = "frost_poof"
	hit_word = "SPLAT!"
	tip = Vector2(0, 4)


func _build() -> void:
	var circle := CircleShape2D.new()
	circle.radius = RADIUS
	_add_shape(circle, Vector2(0, 4))
	_add_poly(circle_points(Vector2(0, 4), RADIUS, 10), SNOW)
	_add_poly(PackedVector2Array([Vector2(-1, 6.5), Vector2(2.5, 5), Vector2(3.2, 6.6), Vector2(0.5, 7.6)]),
			SNOW_SHADE, 1, false)
	_add_poly(rect_points(Vector2(-2, 1.5), Vector2(-0.5, 3)), Color.WHITE, 1, false)


func grab_point() -> Vector2:
	return to_global(Vector2(0, 4))


func _on_picked_up() -> void:
	melts = true


func attack_time() -> float:
	return 0.25


func arm_pose() -> Vector3:
	if _attack_t >= 0.0 and _attack_t < WINDUP:
		return Vector3(3.0, 0.5, 40.0)    # wind up behind the head
	return HOLD_POSE


func _attack_step() -> void:
	if _attack_t >= WINDUP and holder:
		holder.throw_weapon()


func _physics_process(delta: float) -> void:
	super(delta)
	if holder or _thrown_time > 0.0 or not melts:
		_lying = 0.0
		scale = Vector2.ONE
		return
	_lying += delta
	if _lying > MELT_TIME - 1.0:
		scale = Vector2.ONE * clampf(MELT_TIME - _lying, 0.05, 1.0)
	if _lying >= MELT_TIME:
		queue_free()


## A thrown snowball bursts on the first thing it touches.
func _on_body_entered(body: Node) -> void:
	if _thrown_time <= 0.0 or is_queued_for_deletion():
		return
	var dir_x := signf(_flight_velocity.x) if absf(_flight_velocity.x) > 1.0 else 1.0
	if body.has_meta("fighter"):
		var other: Fighter = body.get_meta("fighter")
		if not other.alive:
			return
		if not other.take_hit(HIT_DAMAGE, Vector2(dir_x * HIT_PUSH, -HIT_LIFT), body, false, _thrower):
			var col: Color = _thrower.stats.vfx_color if is_instance_valid(_thrower) else Color.WHITE
			hit_landed.emit(1.0, global_position, col)
			if is_instance_valid(_thrower) and _thrower != other and body == other.parts.get("Head"):
				Achievements.unlock("snowball_face", _thrower)
			Vfx.comic_word(get_parent(), global_position + Vector2(0, -8), ["SPLAT!", "PLOF!", "POEF!"].pick_random(),
					SNOW, false)
	elif body is Destructible:
		(body as Destructible).damage(PROP_DAMAGE, _flight_velocity, _thrower)
	_burst(dir_x)


func _burst(dir_x: float) -> void:
	var parent := get_parent()
	Vfx.sparks(parent, global_position, SNOW, 9, 150.0, Vector2(-dir_x * 0.6, -0.8))
	Vfx.smoke(parent, global_position, 2, Color(SNOW, 0.8))
	Audio.play_at("frost_poof", global_position, -6.0, 1.3)
	_end_throw()
	set_deferred("collision_layer", 0)
	set_deferred("collision_mask", 0)
	visible = false
	Replay.retire(self)
