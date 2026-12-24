class_name Towel
extends Weapon
## A twisted-up beach towel. Held, it is a floppy rope (verlet simulation) hanging from the hand:
## the hand grips the first bit, the rest swings with gravity, drag and a little cloth stiffness.
## The whip attack swings the arm back, then unrolls the towel along the aim from the hand outward,
## so a loop runs down it and the tip cracks: long reach, a sharp pop.
## Thrown, it flaps behind the roll; at rest it settles back into a straight roll.

const POINTS := 11
const SEGMENT := 2.8
const SUBSTEPS := 3
const ITERATIONS := 8
const GRAVITY := 900.0
const DRAG := 0.992            # velocity kept per substep (air drag on cloth)
const BEND := 0.82             # i and i+2 stay at least this fraction of 2 segments apart (no sharp kinks)
const WINDUP := 0.15
const STRIKE_END := 0.3
const CRACK_PEAK := 0.23       # the towel is fully unrolled and the tip cracks
const CRACK_FROM := 0.18
const CRACK_TO := 0.32
const DAMAGE := 10.0
const KNOCKBACK := 360.0
const LIFT := 120.0
const TIP_RADIUS := 6.0

const INK := Color("1e1820")
const BASE := Color("3fb8af")
const STRIPE := Color("f4f1e8")
const HEM := Color("ff7a59")
const ROOT_WIDTH := 4.2
const TIP_WIDTH := 2.4
const STRIPE_GAP := 6.5

var _points: Array[Vector2] = []
var _previous: Array[Vector2] = []
var _art: Node2D
var _ci   # what _paint draws on: the art node, or a BakedArt while the towel lies still
var _last_anchor := Vector2.ZERO
var _cracked := false
var _crack_flash := 0.0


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
	tip = Vector2(0, SEGMENT * (POINTS - 1))


func _build() -> void:
	var capsule := CapsuleShape2D.new()
	capsule.radius = 3.0
	capsule.height = SEGMENT * (POINTS - 1)
	_add_shape(capsule, Vector2(0, capsule.height * 0.5))
	_art = Node2D.new()
	BakedArt.connect_painter(_art, _paint)   # baked while it lies still
	add_child(_art)
	_reset_rope()


func _rest_point(i: int) -> Vector2:
	return to_global(Vector2(0, SEGMENT * i)) if is_inside_tree() else Vector2(0, SEGMENT * i)


func _reset_rope() -> void:
	_points.clear()
	_previous.clear()
	for i in POINTS:
		var p := _rest_point(i)
		_points.append(p)
		_previous.append(p)
	_last_anchor = _points[0]
	_art.queue_redraw()


func _on_picked_up() -> void:
	# Keep the rope where it is (no pop): the hand just takes the first point.
	_last_anchor = _points[0]


func _on_released() -> void:
	_last_anchor = _points[0]


func trail_point() -> Vector2:
	return _points[-1] if holder and not _points.is_empty() else to_global(tip)


func grab_point() -> Vector2:
	return to_global(tip * 0.5)


func attack_time() -> float:
	return 0.45


func arm_pose() -> Vector3:
	if _attack_t >= 0.0 and _attack_t < WINDUP:
		return Vector3(3.4, 0.4, 30.0)    # swing back over the shoulder
	if _attack_t >= WINDUP and _attack_t < STRIKE_END:
		return Vector3(1.5, 0.0, 60.0)    # snap forward
	return Vector3(0.5, 0.9, 25.0)        # let it dangle


func _on_attack_start() -> void:
	_cracked = false


func _attack_step() -> void:
	if not _cracked and _attack_t >= CRACK_PEAK:
		_cracked = true
		_crack_flash = 0.09
		var dir := holder.aim_dir()
		Audio.play_at("crack", _points[-1], -12.0, 1.25)
		Vfx.sparks(get_parent(), _points[-1], Color(1, 1, 0.9), 5, 140.0, dir)
	if _attack_t >= CRACK_FROM and _attack_t <= CRACK_TO:
		for i in range(POINTS * 2 / 5, POINTS):   # the outer part of the towel lands the hit
			_hit_circle(_points[i], TIP_RADIUS, DAMAGE, KNOCKBACK, LIFT)


## A towel always finds the soft spot: the butt when the target has its back turned, else the groin.
## Butt: the victim yelps and hops up with its legs pedalling. Groin: a short shove and it doubles over.
func _try_hit(body: Node, damage: float, _knockback: float, _lift: float) -> void:
	if holder == null or not body.has_meta("fighter"):
		return
	var other: Fighter = body.get_meta("fighter")
	if other == holder or not other.alive or other in _hit_this_attack or holder.spares(other):
		return
	_hit_this_attack.append(other)
	var from_behind := (other.torso.global_position.x - holder.torso.global_position.x) * other.facing > 0.0
	var front := not from_behind
	var at := other.pelvis_point(front)
	var dir := Vector2(signf(holder.aim_dir().x) if holder.aim_dir().x != 0.0 else float(holder.facing), 0.0)
	var push := dir * KNOCKBACK * 0.5 + Vector2(0, -LIFT * 0.6) if front \
			else dir * KNOCKBACK * 0.45 + Vector2(0, -LIFT)
	other.hush_voice(0.9)   # the towel yelp replaces the usual hurt grunt
	if other.take_hit(damage, push, other.torso, false, holder):
		return   # blocked
	other.sting(front)
	if from_behind:
		Achievements.unlock("towel_butt", holder)
	Audio.play_at("towel_snap", at, 0.0, 1.0, 0.1)
	other.towel_yelp()
	hit_landed.emit(1.0, at, holder.stats.vfx_color)
	Vfx.towel_snap(other.get_parent(), other, dir, front)
	# The towel recoils off the hit.
	for i in range(POINTS / 2, POINTS):
		_previous[i] = _points[i] + dir * float(i) * 0.6


func _physics_process(delta: float) -> void:
	super(delta)
	_crack_flash -= delta
	if holder:
		_simulate(delta, true)
	elif _thrown_time > 0.0 or linear_velocity.length() > 80.0 or absf(angular_velocity) > 4.0:
		_simulate(delta, false)    # flying: flaps behind the roll
	else:
		# At rest: settle back into a straight roll along the body.
		var moved := 0.0
		for i in POINTS:
			var settled := _points[i].lerp(_rest_point(i), 0.25)
			moved = maxf(moved, settled.distance_squared_to(_points[i]))
			_points[i] = settled
			_previous[i] = _points[i]
		_last_anchor = _points[0]
		if moved < 0.0001 and _crack_flash < -0.05:
			return   # lying still: the drawing hasn't changed (it moves along with the towel)
	# Just dangling from a hand it is drawn every other frame; it moves along with the hand anyway.
	if not holder or is_attacking() or _crack_flash > -0.05 or Engine.get_process_frames() % 2 == 0:
		_art.queue_redraw()


func _simulate(delta: float, gripped: bool) -> void:
	var anchor := global_position
	var grip := global_transform.y.normalized()
	var h := delta / SUBSTEPS
	var gravity := Vector2(0, GRAVITY) * h * h
	var striking := gripped and _attack_t >= WINDUP and _attack_t <= CRACK_PEAK + 0.02
	var winding := gripped and _attack_t >= 0.0 and _attack_t < WINDUP
	var aim := holder.aim_dir() if gripped else Vector2.ZERO
	var first_free := 2 if gripped else 1
	for s in SUBSTEPS:
		var a := _last_anchor.lerp(anchor, float(s + 1) / SUBSTEPS)
		_points[0] = a
		_previous[0] = a
		if gripped:
			# The fist holds the first bit of towel in line with the forearm.
			_points[1] = a + grip * SEGMENT
			_previous[1] = _points[1]
		for i in range(first_free, POINTS):
			var velocity := (_points[i] - _previous[i]) * DRAG
			_previous[i] = _points[i]
			_points[i] += velocity + gravity
		if winding:
			# Let the towel stream out behind the hand as the arm swings back.
			var back := (-aim + Vector2(0, -0.6)).normalized() * 1400.0 * h * h
			for i in range(2, POINTS):
				_points[i] += back * float(i) / POINTS
		if striking:
			# Unroll from the hand outward: the part already "thrown" snaps onto the aim line,
			# the rest lags behind as a travelling loop until the tip whips straight.
			var progress := clampf((_attack_t - WINDUP) / (CRACK_PEAK - WINDUP), 0.0, 1.0)
			progress = progress * progress * (3.0 - 2.0 * progress)
			for i in range(2, POINTS):
				var f := float(i) / (POINTS - 1)
				if f <= progress + 0.08:
					var target := a + aim * SEGMENT * i
					_points[i] = _points[i].lerp(target, 0.35)
		_constrain(gripped)
	_last_anchor = anchor


func _constrain(gripped: bool) -> void:
	var pinned := 2 if gripped else 1
	for _iteration in ITERATIONS:
		for i in range(1, POINTS):
			_satisfy(i - 1, i, SEGMENT, pinned, false)
		for i in range(2, POINTS):
			_satisfy(i - 2, i, SEGMENT * 2.0 * BEND, pinned, true)


## Move points a and b to `length` apart (or at least that far apart if `at_least`); points below `pinned` stay put.
func _satisfy(a: int, b: int, length: float, pinned: int, at_least: bool) -> void:
	var d := _points[b] - _points[a]
	var l := d.length()
	if l < 0.0001 or (at_least and l >= length):
		return
	var stiffness := 0.5 if at_least else 1.0
	var correction := d * ((l - length) / l) * stiffness
	var wa := 0.0 if a < pinned else 0.5
	var wb := 0.0 if b < pinned else 0.5
	if wa + wb == 0.0:
		return
	_points[a] += correction * (wa / (wa + wb))
	_points[b] -= correction * (wb / (wa + wb))


# --- Art --------------------------------------------------------------------

## A Catmull-Rom pass through the rope points, so the towel bends in smooth curves.
func _smooth(points: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := points.size()
	for i in n - 1:
		var p0 := points[maxi(i - 1, 0)]
		var p1 := points[i]
		var p2 := points[i + 1]
		var p3 := points[mini(i + 2, n - 1)]
		for k in 3:
			var t := k / 3.0
			var t2 := t * t
			var t3 := t2 * t
			out.append(0.5 * (2.0 * p1 + (p2 - p0) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
					+ (3.0 * p1 - p0 - 3.0 * p2 + p3) * t3))
	out.append(points[n - 1])
	return out


func _paint(ci) -> void:
	_ci = ci
	var raw := PackedVector2Array()
	for p in _points:
		raw.append(to_local(p) if is_inside_tree() else p)
	var pts := _smooth(raw)
	var n := pts.size()
	# Arc length and width at each point (the twisted roll thins toward the tip).
	var dist := PackedFloat32Array([0.0])
	for i in range(1, n):
		dist.append(dist[i - 1] + pts[i].distance_to(pts[i - 1]))
	var total := maxf(dist[n - 1], 0.001)
	var widths := PackedFloat32Array()
	var normals := PackedVector2Array()
	for i in n:
		widths.append(lerpf(ROOT_WIDTH, TIP_WIDTH, dist[i] / total))
		var tangent := (pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]).normalized()
		normals.append(tangent.orthogonal())
	var tip_dir := (pts[n - 1] - pts[n - 2]).normalized()

	# Fringe at the tip, under the outline so it pokes out of the end.
	var fringe_end := pts[n - 1] + tip_dir * 0.5
	for k in 4:
		var side := (k - 1.5) / 1.5
		var from := fringe_end + normals[n - 1] * side * TIP_WIDTH * 0.4
		var to := from + tip_dir.rotated(side * 0.45) * 3.5
		_ci.draw_line(from, to, INK, 2.2)
	for k in 4:
		var side := (k - 1.5) / 1.5
		var from := fringe_end + normals[n - 1] * side * TIP_WIDTH * 0.4
		var to := from + tip_dir.rotated(side * 0.45) * 3.0
		_ci.draw_line(from, to, STRIPE, 1.0)

	# Ink outline, then the cloth body.
	_stroke(pts, widths, 1.6, INK)
	_stroke(pts, widths, 0.0, BASE)
	# Thin cream stripes along the roll, and a coral hem band near the end.
	var at := 3.5
	while at < total - 4.0:
		_band(pts, dist, widths, at, at + 1.0, STRIPE)
		at += STRIPE_GAP
	_band(pts, dist, widths, total - 3.2, total - 1.6, HEM)
	# Roundness: a darker underside and a light sheen along the top.
	var shade := PackedVector2Array()
	var shine := PackedVector2Array()
	for i in n:
		shade.append(pts[i] + normals[i] * widths[i] * 0.3)
		shine.append(pts[i] - normals[i] * widths[i] * 0.22)
	_ci.draw_polyline(shade, Color(0, 0, 0, 0.18), 1.4)
	_ci.draw_polyline(shine, Color(1, 1, 1, 0.35), 0.8)
	# The twist: short diagonal creases running across the roll.
	at = 2.5
	while at < total - 1.0:
		var i := _index_at(dist, at)
		var j := _index_at(dist, minf(at + 2.2, total))
		var a := pts[i] - normals[i] * widths[i] * 0.45
		var b := pts[j] + normals[j] * widths[j] * 0.45
		_ci.draw_line(a, b, Color(INK, 0.2), 0.6)
		at += 3.2
	# A pop of light at the tip when it cracks.
	if _crack_flash > 0.0:
		var k := _crack_flash / 0.09
		var c := pts[n - 1] + tip_dir * 2.0
		for r in 6:
			var d := Vector2.from_angle(TAU * r / 6.0 + 0.3)
			_ci.draw_line(c + d * 2.0, c + d * (4.0 + 5.0 * (1.0 - k)), Color(1, 1, 0.9, k), 1.2)
		_ci.draw_circle(c, 2.5 * k, Color(1, 1, 1, k))


## Draw the rope as round-jointed segments `extra` wider than its width.
func _stroke(pts: PackedVector2Array, widths: PackedFloat32Array, extra: float, col: Color) -> void:
	for i in pts.size():
		var w := widths[i] + extra
		_ci.draw_circle(pts[i], w * 0.5, col)
		if i > 0:
			_ci.draw_line(pts[i - 1], pts[i], col, (widths[i - 1] + widths[i]) * 0.5 + extra)


## A band of colour across the towel between two arc lengths.
func _band(pts: PackedVector2Array, dist: PackedFloat32Array, widths: PackedFloat32Array,
		from: float, to: float, col: Color) -> void:
	var a := _point_at(pts, dist, from)
	var b := _point_at(pts, dist, to)
	var i := _index_at(dist, (from + to) * 0.5)
	_ci.draw_line(a, b, col, widths[i])


func _index_at(dist: PackedFloat32Array, at: float) -> int:
	for i in range(1, dist.size()):
		if dist[i] >= at:
			return i
	return dist.size() - 1


func _point_at(pts: PackedVector2Array, dist: PackedFloat32Array, at: float) -> Vector2:
	var i := _index_at(dist, at)
	var span := maxf(dist[i] - dist[i - 1], 0.0001)
	return pts[i - 1].lerp(pts[i], clampf((at - dist[i - 1]) / span, 0.0, 1.0))
