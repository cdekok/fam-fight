class_name ChristmasHats
extends Node2D
## Everybody gets a Christmas hat (a red Santa hat with a white fur band and a pompom) at the start of each
## round. A heavy hit, any hit on the head or a KO sends it flying; it tumbles, lands and slides about (on the
## ice, a long way). Anyone hatless who walks over a loose hat puts it on. A level adds one of these as a child.

const HEAVY_CHANCE := 1.0       # a heavy hit always knocks it off ...
const HEAD_CHANCE := 1.0        # ... and so does anything that hits the head ...
const BODY_CHANCE := 0.2        # ... and a light hit elsewhere sometimes does
const PICKUP_DELAY := 0.7       # a hat that just came off can't be picked up again this soon
const PICKUP_RANGE := 16.0
const CROWN := Vector3(-0.8, 4.7, 0.0)      # where the band sits, in the 3D head's own space
const TURN_AT := 0.25           # the hat turns round once the face points this far the other way
const RED := Color("d42c30")
const RED_LIGHT := Color("f0605a")
const RED_DARK := Color("98202a")
const FUR := Color("f6f4ee")
const FUR_SHADE := Color("cfd6de")
const INK := Color("1e1820")
# The floppy tip is a damped pendulum hanging off the top of the cone (in the hat's own space, facing +x):
# it lags behind when the head moves, swings when it turns and settles back to hanging down behind.
const KNEE := Vector2(-1.6, -8.8)           # where the tip bends off the cone
const TIP_REST := Vector2(-7.4, 3.6)        # knee -> pompom at rest
const TIP_K := 260.0                        # spring back to rest (1/s²)
const TIP_DAMP := 9.0
const TIP_GRAVITY := 320.0                  # pulls the tip down when the head is tipped over
const TIP_MIN := -0.5                       # radians: how far it can swing down toward the band ...
const TIP_MAX := 1.5                        # ... and up over the top
const MAX_ACCEL := 9000.0                   # a hit can't fling it harder than this
const MAX_SPIN_ACCEL := 400.0
const SMOOTHING := 0.3                      # share of each tick's raw movement let through

var level: Level
var _worn := {}                 # fighter -> its hat (a Node2D under the fighter, drawn on its head)
var _known := {}                # fighters already handed a hat this round (and hooked up)
var _loose: Array[RigidBody2D] = []
var _tips := {}                 # hat art node -> TipState
var _band_mesh: ArrayMesh   # the fur band and the pompom, baked once (see _paint_hat)
var _pompom_mesh: ArrayMesh


## The tip pendulum of one hat: its angle off rest (local, + = up and over), and how the hat moved last tick.
class TipState:
	var angle := 0.0
	var spin := 0.0
	var pivot := Vector2.ZERO
	var vel := Vector2.ZERO
	var rot := 0.0
	var rot_vel := 0.0
	var flip := 1.0
	var fresh := true


func _init(owner_level: Level) -> void:
	level = owner_level
	process_priority = 10   # after the fighters: their 3D heads have moved for this frame


## A new round: the loose hats are swept away, and the new fighters get fresh ones.
func reset_round() -> void:
	for hat in _loose:
		if is_instance_valid(hat):
			hat.queue_free()
	_loose.clear()
	_worn.clear()
	_known.clear()
	_tips.clear()


func _physics_process(delta: float) -> void:
	for f: Fighter in level.fighters():
		if not is_instance_valid(f) or _known.has(f) or f.torso == null:
			continue
		_known[f] = true
		if not f.took_hit.is_connected(_on_hit):   # still the same fighters after a mid-round reset
			f.took_hit.connect(_on_hit)
			f.died.connect(_on_died)
		_put_on(f)
	_prune()
	_update_loose(delta)
	for f in _worn.keys():
		_place(f, _worn[f])   # (where the head was after the last step: the tip sees a steady tick)
	for art in _tips.keys():
		if art.is_inside_tree():
			_step_tip(art, _tips[art], delta)


## Draw time: the hat sits where the head is now (after this frame's physics step, so it never trails it).
func _process(_delta: float) -> void:
	_prune()
	for f in _worn.keys():
		_place(f, _worn[f])
	for art in _tips.keys():
		art.queue_redraw()


## Drops the fighters and hats that are gone (freed at the end of a round, or a hat knocked off).
func _prune() -> void:
	for f in _worn.keys():
		if not is_instance_valid(f) or not is_instance_valid(_worn[f]):
			_worn.erase(f)
	for art in _tips.keys():
		if not is_instance_valid(art) or art.is_queued_for_deletion():
			_tips.erase(art)


## Swings the tip with the hat's movement: the pivot's acceleration and the hat's spin push it the other way.
## The movement is smoothed first, so the ragdoll's tiny tick-to-tick wobble doesn't shake it.
func _step_tip(art: Node2D, st: TipState, dt: float) -> void:
	var xf := art.global_transform
	var flip := signf(xf.determinant())   # -1 when the hat is mirrored (facing left)
	var pivot := xf * KNEE
	var rot := xf.get_rotation()
	if st.fresh or flip != st.flip:
		if not st.fresh:
			st.spin += 6.0   # turning round whips the tip up and over
		st.fresh = false
		st.flip = flip
		st.pivot = pivot
		st.vel = Vector2.ZERO
		st.rot = rot
		st.rot_vel = 0.0
		return
	var vel := st.vel.lerp((pivot - st.pivot) / dt, SMOOTHING)
	var accel := ((vel - st.vel) / dt).limit_length(MAX_ACCEL)
	var rot_vel := lerpf(st.rot_vel, wrapf(rot - st.rot, -PI, PI) / dt, SMOOTHING)
	var rot_accel := clampf((rot_vel - st.rot_vel) / dt, -MAX_SPIN_ACCEL, MAX_SPIN_ACCEL)
	st.pivot = pivot
	st.vel = vel
	st.rot = rot
	st.rot_vel = rot_vel
	# A pendulum: what pushes the pompom along the way the angle grows turns it (gravity, and the hat
	# accelerating away from under it), and so does the hat spinning under it.
	var dir := xf.basis_xform(TIP_REST.rotated(st.angle))
	var tangent := (xf.basis_xform(TIP_REST.rotated(st.angle + 0.01)) - dir).normalized()
	var force := Vector2(0, TIP_GRAVITY) - accel
	var turn := force.dot(tangent) / dir.length() - rot_accel * flip
	st.spin += (turn - TIP_K * st.angle - TIP_DAMP * st.spin) * dt
	st.angle += st.spin * dt
	if st.angle < TIP_MIN or st.angle > TIP_MAX:
		st.angle = clampf(st.angle, TIP_MIN, TIP_MAX)
		st.spin *= -0.3   # a soft bump off the cone or the band


# --- On the head ------------------------------------------------------------------

func _put_on(f: Fighter) -> void:
	var hat := Node2D.new()
	hat.top_level = true
	hat.z_index = 4   # over the head (and the cat's ears)
	hat.draw.connect(func() -> void: _paint_hat(hat))
	f.add_child(hat)
	_worn[f] = hat
	_place(f, hat)
	_tips[hat] = TipState.new()


## Sits the hat on the crown of the head, tilted with it and flipped with the facing. The 3D puppet's head is not
## where the ragdoll's is (it nods, bobs, stretches and turns by itself), so there the hat follows the drawn one.
func _place(f: Fighter, hat: Node2D) -> void:
	if f.puppet:
		var axes := f.puppet.head_axes()
		var front: float = axes[2]
		var flip := signf(front) if absf(front) > TURN_AT else signf(hat.global_transform.determinant())
		hat.global_transform = Transform2D(axes[0] * flip, axes[1], f.puppet.head_point(CROWN))
		return
	var head: RigidBody2D = f.parts["Head"]
	var r := f.face_radius()
	hat.global_rotation = head.global_rotation
	hat.global_position = head.global_position + Vector2(0, -r * 0.62).rotated(head.global_rotation)
	hat.scale = Vector2(f.facing, 1.0) * (r / 7.5)


func _on_hit(f: Fighter, _damage: float, knockback: Vector2, part: RigidBody2D, heavy: bool) -> void:
	if not _worn.has(f):
		return
	var chance := HEAVY_CHANCE if heavy else (HEAD_CHANCE if part == f.parts["Head"] else BODY_CHANCE)
	if randf() < chance:
		_knock_off(f, knockback)


func _on_died(f: Fighter) -> void:
	if _worn.has(f):
		_knock_off(f, Vector2(randf_range(-80, 80), -200))


func _knock_off(f: Fighter, knockback: Vector2) -> void:
	var hat: Node2D = _worn[f]
	_worn.erase(f)
	var at := hat.global_position
	var xf := hat.global_transform   # (a mirrored one reads back as upside down through scale and rotation)
	var flip := signf(xf.determinant())
	var k := f.face_radius() / 7.5
	var rot := xf.y.angle() - PI * 0.5
	hat.queue_free()
	var push := knockback.normalized() if knockback.length() > 1.0 else Vector2(-f.facing, 0)
	var speed := clampf(knockback.length() * 0.9, 160.0, 520.0)
	_spawn_loose(hat, at, rot, flip, k, push * speed + Vector2(0, -170), randf_range(8.0, 16.0) * signf(push.x + 0.01))
	Vfx.sparks(level, at, FUR, 4, 90.0, Vector2(0, -1))
	Audio.play_at("boing", at, -10.0, 1.5)


# --- Loose hats -------------------------------------------------------------------

func _spawn_loose(old_art: Node2D, at: Vector2, rot: float, flip: float, k: float, velocity: Vector2,
		spin: float) -> void:
	var body := RigidBody2D.new()
	body.collision_layer = 0
	body.collision_mask = Fighter.WORLD_LAYER
	body.mass = 0.1
	body.global_position = at
	body.rotation = rot
	body.linear_velocity = velocity
	body.angular_velocity = spin
	body.angular_damp = 1.5
	var mat := PhysicsMaterial.new()
	mat.friction = 0.6
	mat.bounce = 0.25
	body.physics_material_override = mat
	var shape := RectangleShape2D.new()
	shape.size = Vector2(14, 6) * k
	var col := CollisionShape2D.new()
	col.shape = shape
	col.position = Vector2(0, -2) * k
	body.add_child(col)
	var art := Node2D.new()
	art.scale = Vector2(flip, 1.0) * k
	art.draw.connect(func() -> void: _paint_hat(art))
	body.add_child(art)
	var st := TipState.new()
	if _tips.has(old_art):   # the tip keeps swinging as it flies off
		st.angle = _tips[old_art].angle
		st.spin = _tips[old_art].spin
	_tips[art] = st
	body.set_meta("age", 0.0)
	# Deferred: a hit can come from a collision callback (a thrown snowball), when bodies can't be added.
	level.add_child.call_deferred(body)
	_loose.append(body)


func _update_loose(delta: float) -> void:
	for i in range(_loose.size() - 1, -1, -1):
		var hat := _loose[i]
		if not is_instance_valid(hat):
			_loose.remove_at(i)
			continue
		if not level.kill_rect.has_point(hat.global_position):
			hat.queue_free()
			_loose.remove_at(i)
			continue
		var age: float = hat.get_meta("age") + delta
		hat.set_meta("age", age)
		if age < PICKUP_DELAY:
			continue
		for f: Fighter in level.fighters():
			if not is_instance_valid(f) or not f.alive or _worn.has(f) or not _known.has(f):
				continue
			var head: Vector2 = f.parts["Head"].global_position
			if hat.global_position.distance_to(head) < PICKUP_RANGE * 1.5 \
					or hat.global_position.distance_to(f.torso.global_position) < PICKUP_RANGE:
				_put_on(f)
				Audio.play_at("sparkle", hat.global_position, -12.0)
				hat.queue_free()
				_loose.remove_at(i)
				break


# --- Art --------------------------------------------------------------------------

## A Santa hat drawn facing +x, the middle of its fur band at (0, 0): a red cone that bends over at the top
## into a floppy tip (swung by its TipState) with a pompom, and a fluffy fur band round the bottom.
## Everything gets an ink outline first and the colours over it, so the parts join without seams.
func _paint_hat(ci) -> void:
	var st: TipState = _tips.get(ci)
	var angle := st.angle if st else 0.0
	var tip := KNEE + TIP_REST.rotated(angle)
	# The cone: up the front, round the top into the knee, down the back.
	var cone := PackedVector2Array()
	cone.append_array(_bezier(Vector2(6.4, -1.0), Vector2(4.6, -7.4), Vector2(0.6, -10.4)))
	cone.append_array(_bezier(Vector2(0.6, -10.4), Vector2(-1.6, -11.4), Vector2(-4.2, -8.0)).slice(1))
	cone.append_array(_bezier(Vector2(-4.2, -8.0), Vector2(-6.4, -5.0), Vector2(-7.2, -1.0)).slice(1))
	# The floppy part: a tapering tube along a curve from the knee out to the pompom.
	var bend := KNEE + Vector2(-3.6, -2.2).rotated(angle * 0.55)
	var spine := _bezier(KNEE + Vector2(0.4, 0.2), bend, tip, 10)
	var tube_l := PackedVector2Array()
	var tube_r := PackedVector2Array()
	for i in spine.size():
		var u := i / float(spine.size() - 1)
		var along := (spine[mini(i + 1, spine.size() - 1)] - spine[maxi(i - 1, 0)]).normalized()
		var side := along.orthogonal() * lerpf(2.6, 0.7, u)
		tube_l.append(spine[i] + side)
		tube_r.append(spine[i] - side)
	tube_r.reverse()
	var tube := tube_l + tube_r
	# Ink first ...
	for grown in Geometry2D.offset_polygon(cone, 0.75, Geometry2D.JOIN_ROUND):
		ci.draw_colored_polygon(grown, INK)
	ci.draw_polyline(spine, INK, 1.5, true)
	for grown in Geometry2D.offset_polygon(tube, 0.75, Geometry2D.JOIN_ROUND):
		ci.draw_colored_polygon(grown, INK)
	# ... then the red, lit from the front and shaded at the back and under the fold.
	ci.draw_colored_polygon(cone, RED)
	ci.draw_colored_polygon(tube, RED)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(-7.2, -1.0), Vector2(-5.6, -5.6), Vector2(-3.6, -7.6),
			Vector2(-3.4, -5.0), Vector2(-4.4, -1.0)]), RED_DARK)
	ci.draw_polyline(tube_r.slice(0, tube_r.size() - 2), RED_DARK, 1.0, true)
	ci.draw_polyline(_bezier(Vector2(4.6, -1.6), Vector2(3.4, -6.6), Vector2(0.4, -9.2), 6), RED_LIGHT, 1.1, true)
	ci.draw_polyline(tube_l.slice(1, 5), RED_LIGHT.lerp(RED, 0.4), 0.8, true)
	# The fur band and the pompom: dozens of little circles, each its own draw call if drawn one by one, so
	# they're baked into a mesh once (the same triangles) and drawn in one go. The pompom rides on the tip.
	if _band_mesh == null:
		_band_mesh = BakedArt.mesh_of(_paint_band)
		_pompom_mesh = BakedArt.mesh_of(_paint_pompom)
	ci.draw_mesh(_band_mesh, null)
	ci.draw_set_transform(tip)
	ci.draw_mesh(_pompom_mesh, null)
	ci.draw_set_transform(Vector2.ZERO)


## The fur band: a row of puffs, outlined, with a shade along the bottom.
func _paint_band(ci) -> void:
	var puffs: Array[Vector2] = []
	for i in 7:
		var x := lerpf(-7.2, 7.2, i / 6.0)
		puffs.append(Vector2(x, -0.6 + (0.5 if i % 2 else 0.0)))
	for p in puffs:
		ci.draw_circle(p, 2.5, INK)
	for p in puffs:
		ci.draw_circle(p, 1.8, FUR_SHADE)
	for p in puffs:
		ci.draw_circle(p + Vector2(-0.2, -0.45), 1.45, FUR)


## The pompom: a fluffy ball of puffs, around (0, 0).
func _paint_pompom(ci) -> void:
	var fluff := [Vector2(0, 0), Vector2(1.2, -0.7), Vector2(-1.1, -0.8), Vector2(-0.9, 1.0), Vector2(1.1, 0.9)]
	for o: Vector2 in fluff:
		ci.draw_circle(o, 2.0, INK)
	for o: Vector2 in fluff:
		ci.draw_circle(o, 1.35, FUR_SHADE)
	for o: Vector2 in fluff:
		ci.draw_circle(o * 0.8 + Vector2(-0.3, -0.4), 1.15, FUR)


## A quadratic Bézier from a through control point c to b, as `steps` + 1 points.
static func _bezier(a: Vector2, c: Vector2, b: Vector2, steps := 8) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in steps + 1:
		var u := i / float(steps)
		pts.append(a.lerp(c, u).lerp(c.lerp(b, u), u))
	return pts
