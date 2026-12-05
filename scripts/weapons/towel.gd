class_name Towel
extends Weapon
## A rolled-up towel. Held, it is a floppy rope (verlet simulation) hanging from the hand.
## The whip attack swings the arm back and snaps it forward, and the tip cracks: long reach, solid launch.

const POINTS := 7
const SEGMENT := 5.0
const WINDUP := 0.15
const STRIKE_END := 0.3
const CRACK_FROM := 0.17
const CRACK_TO := 0.33
const DAMAGE := 10.0
const KNOCKBACK := 360.0
const LIFT := 120.0
const TIP_RADIUS := 6.0

var _points: Array[Vector2] = []
var _previous: Array[Vector2] = []
var _line: Line2D


func _init() -> void:
	weapon_name = "Towel"
	throw_damage = 5.0
	throw_knockback = 220.0
	throw_lift = 80.0
	throw_speed = 420.0
	throw_spin = 10.0
	mass = 0.4
	z_index = 3
	swing_sound = "towel_swing"
	throw_hit_sound = "slap"
	land_sound = "step"
	hit_word = "FWAP!"
	tip = Vector2(0, 26)


func _build() -> void:
	var capsule := CapsuleShape2D.new()
	capsule.radius = 3.0
	capsule.height = 26.0
	_add_shape(capsule, Vector2(0, 13))
	_line = Line2D.new()
	_line.width = 4.0
	_line.default_color = Color("3fb8af")
	_line.joint_mode = Line2D.LINE_JOINT_ROUND
	_line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_line.end_cap_mode = Line2D.LINE_CAP_ROUND
	var stripes := Gradient.new()
	stripes.set_color(0, Color("3fb8af"))
	stripes.set_color(1, Color("e8f6f5"))
	_line.gradient = stripes
	add_child(_line)
	_reset_rope()


func _reset_rope() -> void:
	_points.clear()
	_previous.clear()
	for i in POINTS:
		var p := to_global(Vector2(0, SEGMENT * i)) if is_inside_tree() else Vector2(0, SEGMENT * i)
		_points.append(p)
		_previous.append(p)
	_draw_rope()


func _on_picked_up() -> void:
	_reset_rope()


func _on_released() -> void:
	_reset_rope()


func trail_point() -> Vector2:
	return _points[-1] if holder and not _points.is_empty() else to_global(tip)


func grab_point() -> Vector2:
	return to_global(Vector2(0, 13))


func attack_time() -> float:
	return 0.45


func arm_pose() -> Vector3:
	if _attack_t >= 0.0 and _attack_t < WINDUP:
		return Vector3(3.4, 0.4, 30.0)    # swing back over the shoulder
	if _attack_t >= WINDUP and _attack_t < STRIKE_END:
		return Vector3(1.5, 0.0, 60.0)    # snap forward
	return Vector3(0.5, 0.9, 25.0)        # let it dangle


func _attack_step() -> void:
	# The crack: fling the rope outward along the aim direction as the strike starts.
	if _attack_t >= WINDUP and _attack_t - get_physics_process_delta_time() < WINDUP:
		var dir := holder.aim_dir()
		for i in POINTS:
			_previous[i] = _points[i] - dir * (i * 2.2)
	if _attack_t >= CRACK_FROM and _attack_t <= CRACK_TO:
		for i in range(POINTS / 2, POINTS):   # the outer half of the towel lands the hit
			_hit_circle(_points[i], TIP_RADIUS, DAMAGE, KNOCKBACK, LIFT)


## A towel always finds the soft spot: the butt when the target has its back turned, else the groin.
func _try_hit(body: Node, damage: float, knockback: float, lift: float) -> void:
	if holder == null or not body.has_meta("fighter"):
		return
	var other: Fighter = body.get_meta("fighter")
	if other == holder or not other.alive or other in _hit_this_attack:
		return
	_hit_this_attack.append(other)
	var from_behind := (other.torso.global_position.x - holder.torso.global_position.x) * other.facing > 0.0
	var front := not from_behind
	var at := other.pelvis_point(front)
	var dir := Vector2(holder.aim_dir().x, minf(holder.aim_dir().y, 0.0)).normalized()
	other.take_hit(damage, dir * knockback + Vector2(0, -lift), body, true)
	other.sting(front)
	Audio.play_at("crack", at)
	if front:
		Audio.play_at("oof", at, -3.0, 1.0 if other.stats.display_name != "Chris" else 0.6)
	hit_landed.emit(damage / 5.0, at, holder.stats.vfx_color)
	Vfx.towel_snap(other.get_parent(), other, dir, front)


func _physics_process(delta: float) -> void:
	super(delta)
	if holder:
		_simulate(delta)
	else:
		# Lying around or flying: the towel is a stiff roll.
		for i in POINTS:
			_points[i] = to_global(Vector2(0, SEGMENT * i))
			_previous[i] = _points[i]
	_draw_rope()


func _simulate(delta: float) -> void:
	_points[0] = global_position
	_previous[0] = global_position
	var gravity := Vector2(0, 700) * delta * delta
	for i in range(1, POINTS):
		var velocity := (_points[i] - _previous[i]) * 0.97
		_previous[i] = _points[i]
		_points[i] += velocity + gravity
	for _iteration in 8:
		for i in range(1, POINTS):
			var d := _points[i] - _points[i - 1]
			var length := d.length()
			if length < 0.001:
				continue
			var correction := d * ((length - SEGMENT) / length)
			if i == 1:
				_points[i] -= correction
			else:
				_points[i - 1] += correction * 0.5
				_points[i] -= correction * 0.5


func _draw_rope() -> void:
	if _line == null:
		return
	var local := PackedVector2Array()
	for p in _points:
		local.append(to_local(p) if is_inside_tree() else p)
	_line.points = local
