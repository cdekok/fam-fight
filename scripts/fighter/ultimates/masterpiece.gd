class_name MasterpieceUltimate
extends Ultimate
## Grandma: MASTERPIECE. The family painter pulls out a paintbrush as long as she is tall and raises it high
## while the bristles soak up every colour. She can still turn to aim. Then she sweeps it down in one huge
## rainbow stroke and flings the paint off the end. Anyone the stroke catches is launched with a face full of
## paint. The flung blobs fly further, in an arc, and splat anyone they hit. Paint in the eyes leaves a fighter
## stumbling about blind (see Fighter.paint_blind): the stick wanders and sometimes swaps sides, and they can't
## see the weapons to pick them up. Mashing buttons wipes the paint off sooner.
## Counterplay: the raised brush telegraphs the stroke, the stroke reaches only so far, a guard halves the
## launch and the blinding and stops a blob outright, and she spends a moment admiring her work afterwards.

const WINDUP := 0.55
const SWING := 0.26
const REACH := 120.0            # how far in front of her the stroke catches people
const REACH_UP := 95.0          # ... above her middle
const REACH_DOWN := 45.0        # ... and below it
const SWEEP_DAMAGE := 13.0
const SWEEP_KNOCKBACK := 640.0
const SWEEP_LIFT := 0.75        # how steeply the stroke launches people
const SWEEP_BLIND := 4.0        # seconds of paint in the eyes
const BLOBS := 9                # flung off the brush at the end of the stroke
const BLOB_SPEED := Vector2(380.0, 600.0)
const BLOB_DAMAGE := 4.0
const BLOB_KNOCKBACK := 160.0
const BLOB_BLIND := 3.0
const PROP_DAMAGE := 30.0
## The palette: the brush cycles through it and every splat picks from it.
const PAINT := [Color("e8413c"), Color("f29b30"), Color("f5d63d"), Color("5cc461"), Color("3f8fe8"),
		Color("a05ce0"), Color("ff6fb0")]

var _brush: Paintbrush
var _stroke: PaintStroke
var _swung := false
var _flung := false
var _done: Array[Node] = []


func _init() -> void:
	title = "MASTERPIECE"
	wind_down = 0.8
	invulnerable_while_active = true   # only the short wind-up and stroke; the opening is the admiring after


func _on_freeze() -> void:
	_brush = Paintbrush.new()
	_brush.fighter = fighter
	arena().add_child(_brush)


func _on_begin() -> void:
	_swung = false
	_flung = false
	_done.clear()
	Audio.play_at("paint_dip", torso_pos(), -4.0)
	Vfx.comic_word(arena(), _head() + Vector2(0, -24), "Hmm...", Color("e9d8ff"), false)


func _active(_delta: float, move: float, _vertical: float) -> bool:
	if not _swung:
		# Brush up, soaking up the colours: she can still turn round to aim.
		if absf(move) > 0.3:
			fighter.facing = 1 if move > 0.0 else -1
		_plant()
		_brush.load_k = clampf(t / WINDUP, 0.0, 1.0)
		if randf() < 0.35:   # drips falling off the loaded bristles
			Vfx.sparks(arena(), _brush.tip(), PAINT.pick_random(), 1, 40.0, Vector2.DOWN)
		if t >= WINDUP:
			_start_swing()
		return false
	_plant()
	var k := (t - WINDUP) / SWING
	if _stroke:
		_stroke.add_point(_brush.tip())
	if k > 0.25:
		_sweep()
	if k >= 0.7 and not _flung:
		_fling()
	return k >= 1.0


func _start_swing() -> void:
	_swung = true
	fighter._set_face("shout", 0.5)
	_stroke = PaintStroke.new()
	arena().add_child(_stroke)
	_stroke.add_point(_brush.tip())
	Audio.play_at("brush_swish", torso_pos(), 0.0)
	fighter.set_velocity(Vector2(fighter.facing * 90.0, fighter.torso.linear_velocity.y))   # a step into it


func _plant() -> void:
	if fighter.grounded:
		fighter.set_velocity(Vector2(fighter.torso.linear_velocity.x * 0.7, fighter.torso.linear_velocity.y))


## Everyone in reach in front of her gets the stroke: a big launch and a face full of paint.
func _sweep() -> void:
	var origin := torso_pos()
	for e in enemies():
		if e in _done:
			continue
		var d := e.torso.global_position - origin
		var ahead := d.x * fighter.facing
		if ahead < -12.0 or ahead > REACH or d.y < -REACH_UP or d.y > REACH_DOWN:
			continue
		_done.append(e)
		var guarded := e.blocking and signf(-d.x) == float(e.facing)
		var dir := Vector2(fighter.facing, -SWEEP_LIFT).normalized()
		hit(e, SWEEP_DAMAGE, dir * SWEEP_KNOCKBACK, 3.0, ["SPLAT!", "SPLOSH!"].pick_random())
		e.paint_blind(SWEEP_BLIND * (0.5 if guarded else 1.0), PAINT)
		_splash(e.face_point(), 10)
		Audio.play_at("paint_splat", e.face_point(), 0.0)
	# Crates, bins and fences in the stroke get a bash too.
	var level: Level = arena().get("level")
	if level == null:
		return
	for prop in level.props:
		if prop.broken or prop in _done:
			continue
		var d := prop.global_position - origin
		var ahead := d.x * fighter.facing
		if ahead < -12.0 or ahead > REACH or d.y < -REACH_UP or d.y > REACH_DOWN:
			continue
		_done.append(prop)
		prop.damage(PROP_DAMAGE, d, fighter)
		_splash(prop.global_position, 6)


## The paint flies off the end of the brush in a fan of blobs.
func _fling() -> void:
	_flung = true
	var from := _brush.tip()
	for i in BLOBS:
		var blob := PaintBlob.new()
		blob.caster = fighter
		blob.color = PAINT[i % PAINT.size()]
		var up := lerpf(0.05, 0.75, float(i) / (BLOBS - 1)) + randf_range(-0.06, 0.06)
		var speed := randf_range(BLOB_SPEED.x, BLOB_SPEED.y)
		blob.velocity = Vector2(fighter.facing * cos(up), -sin(up)) * speed
		arena().add_child(blob)
		blob.global_position = from
	_brush.load_k = 0.0
	Audio.play_at("paint_splat", from, -4.0, 1.2)


func _splash(at: Vector2, count: int) -> void:
	for i in 3:
		Vfx.sparks(arena(), at, PAINT.pick_random(), int(count / 3.0) + 1, 220.0, Vector2(fighter.facing, -0.5))


func _on_wind_down() -> void:
	Vfx.comic_word(arena(), _head() + Vector2(0, -24), ["Magnifique!", "Perfect.", "A masterpiece!"].pick_random(),
			Color("ffd1f0"), false)


func _wind_down_step(_delta: float) -> void:
	fighter._set_face("blink" if t < 0.6 else "", 0.1)   # eyes closed, savouring it
	if fighter.grounded:
		var v := fighter.torso.linear_velocity
		fighter.set_velocity(Vector2(v.x * 0.85, v.y))


func pose_overrides() -> Dictionary:
	# Pose angles: 0 = hanging down, PI/2 = straight ahead, PI = straight up; a forearm's is relative to its upper arm.
	if phase == Phase.FREEZE or (phase == Phase.ACTIVE and not _swung):
		# The brush raised high over her head, tipped back a little, the other arm out for balance, feet set wide.
		return {"UpperArmR": [3.0, 35.0], "LowerArmR": [0.45, 35.0],
				"UpperArmL": [1.3, 30.0], "LowerArmL": [0.9, 30.0],
				"UpperLegL": [0.35, 30.0], "LowerLegL": [-0.15, 30.0],
				"UpperLegR": [-0.3, 30.0], "LowerLegR": [-0.1, 30.0]}
	if phase == Phase.ACTIVE:
		# The stroke: the brush arm sweeps over the top and down through to the front, the other arm flung back.
		return {"UpperArmR": [0.85, 70.0], "LowerArmR": [-0.15, 70.0],
				"UpperArmL": [-0.8, 40.0], "LowerArmL": [0.4, 40.0],
				"UpperLegL": [0.55, 40.0], "LowerLegL": [-0.15, 40.0],
				"UpperLegR": [-0.5, 40.0], "LowerLegR": [-0.1, 40.0]}
	if phase == Phase.WIND_DOWN:
		# Holding the brush up at arm's length to judge her work, the other hand on her hip.
		return {"UpperArmR": [2.1, 30.0], "LowerArmR": [0.35, 30.0],
				"UpperArmL": [-0.6, 30.0], "LowerArmL": [1.6, 30.0]}
	return {}


func _on_end() -> void:
	_done.clear()
	if _brush and is_instance_valid(_brush):
		_brush.put_away()
	_brush = null
	if _stroke and is_instance_valid(_stroke):
		_stroke.finish()
	_stroke = null


func _head() -> Vector2:
	return (fighter.parts["Head"] as RigidBody2D).global_position


## The giant paintbrush in her hand: a long wooden handle, a brass ferrule and fat bristles whose tip soaks up
## every colour while she winds up. Follows the right forearm. It spins away and fades when put away.
class Paintbrush extends Node2D:
	const LENGTH := 34.0
	var fighter: Fighter
	var load_k := 0.0        # 0..1: how loaded with paint the bristles are
	var _away := -1.0        # >= 0: being put away (seconds since)

	func _ready() -> void:
		top_level = true
		z_index = 5
		_follow()

	func tip() -> Vector2:
		return to_global(Vector2(0, LENGTH))

	func put_away() -> void:
		_away = 0.0

	func _process(delta: float) -> void:
		if _away >= 0.0:
			_away += delta
			modulate.a = 1.0 - _away / 0.3
			scale *= 1.0 - delta * 3.0
			if _away >= 0.3:
				queue_free()
			return
		if fighter == null or not is_instance_valid(fighter) or not fighter.alive:
			put_away()
			return
		_follow()
		queue_redraw()

	func _follow() -> void:
		var arm := fighter.parts["LowerArmR"] as RigidBody2D
		global_position = arm.to_global(fighter.hand_offset())
		global_rotation = arm.global_rotation
		scale = Vector2.ONE * fighter._s

	func _draw() -> void:
		# Along +y from the hand: a bit of handle behind the fist, most of it in front, then the bristles.
		var ink := Color("1e1820")
		draw_rect(Rect2(-2.0, -7.0, 4.0, 24.0), ink)
		draw_rect(Rect2(-1.2, -6.2, 2.4, 22.4), Color("c4783a"))     # the handle
		draw_rect(Rect2(-1.2, -6.2, 0.8, 22.4), Color("e39a55"))
		draw_circle(Vector2(0, -6.6), 1.6, Color("c4783a"))
		draw_rect(Rect2(-2.6, 16.0, 5.2, 5.0), ink)
		draw_rect(Rect2(-2.0, 16.6, 4.0, 3.8), Color("c9a646"))     # the ferrule
		draw_rect(Rect2(-2.0, 17.4, 4.0, 0.8), Color("8a6d22"))
		var bristles := PackedVector2Array([Vector2(-3.0, 21.0), Vector2(3.0, 21.0), Vector2(3.6, 27.0),
				Vector2(1.6, LENGTH + 1.0), Vector2(-1.6, LENGTH + 1.0),
				Vector2(-3.6, 27.0)])
		draw_colored_polygon(bristles, Color("f0e2c0"))
		var outline := bristles.duplicate()
		outline.append(bristles[0])
		draw_polyline(outline, ink, 1.0)
		# The loaded tip: bands of colour creeping up the bristles, cycling while it soaks.
		var n := 3 + int(load_k * 3.0)
		var t := Time.get_ticks_msec() / 1000.0
		for i in n:
			var y0 := LENGTH + 0.5 - (i + 1) * (11.0 / 6.0)
			var col: Color = MasterpieceUltimate.PAINT[(i + int(t * 6.0)) % MasterpieceUltimate.PAINT.size()]
			var w := 3.2 if y0 < 27.0 else lerpf(3.4, 1.8, (y0 - 27.0) / 7.0)
			draw_rect(Rect2(-w, y0, w * 2.0, 11.0 / 6.0 + 0.2), col)
		if load_k > 0.0:
			draw_circle(Vector2(0, LENGTH + 1.5), 1.2 + load_k, MasterpieceUltimate.PAINT[int(t * 6.0) % 7])


## The rainbow stroke the brush leaves in the air: bands of colour along the path of the tip, fading out.
class PaintStroke extends Node2D:
	const BAND := 2.6
	var _points := PackedVector2Array()
	var _fade := -1.0

	func _ready() -> void:
		top_level = true
		z_index = 17

	func add_point(p: Vector2) -> void:
		_points.append(p)
		queue_redraw()

	func finish() -> void:
		if _fade < 0.0:
			_fade = 0.0

	func _process(delta: float) -> void:
		if _fade >= 0.0:
			_fade += delta
			modulate.a = clampf(1.0 - _fade / 0.7, 0.0, 1.0)
			if _fade >= 0.7:
				queue_free()

	func _draw() -> void:
		if _points.size() < 2:
			return
		var bands: int = MasterpieceUltimate.PAINT.size()
		draw_polyline(_points, Color("1e1820"), BAND * bands + 2.0, true)
		for i in bands:
			var off := (i - (bands - 1) / 2.0) * BAND
			var line := PackedVector2Array()
			for j in _points.size():
				var a := _points[maxi(j - 1, 0)]
				var b := _points[mini(j + 1, _points.size() - 1)]
				var n := (b - a).orthogonal().normalized()
				line.append(_points[j] + n * off)
			draw_polyline(line, MasterpieceUltimate.PAINT[i], BAND + 0.4, true)


## A blob of paint flung off the brush: it arcs through the air and splats on whatever it hits. A fighter
## gets a small knock and paint in the eyes (a guard stops it). It isn't a physics body: it raycasts its path.
class PaintBlob extends Node2D:
	const GRAVITY := 900.0
	const RADIUS := 3.2
	var caster: Fighter
	var color := Color.WHITE
	var velocity := Vector2.ZERO
	var _t := 0.0
	var _exclude: Array[RID] = []

	func _ready() -> void:
		z_index = 16
		if caster:
			for part: RigidBody2D in caster.parts.values():
				_exclude.append(part.get_rid())

	func _physics_process(delta: float) -> void:
		_t += delta
		velocity.y += GRAVITY * delta
		var from := global_position
		var to := from + velocity * delta
		var query := PhysicsRayQueryParameters2D.create(from, to + velocity.normalized() * RADIUS,
				Fighter.WORLD_LAYER | Fighter.FIGHTER_LAYER | Destructible.PROP_LAYER, _exclude)
		var hit := get_world_2d().direct_space_state.intersect_ray(query)
		if hit.is_empty():
			global_position = to
			rotation = velocity.angle()
			queue_redraw()
			if _t > 3.0:
				queue_free()   # off the stage
			return
		var body: Node = hit.collider
		var at: Vector2 = hit.position
		if body is Destructible.Hurtbox:
			(body as Destructible.Hurtbox).damage(MasterpieceUltimate.BLOB_DAMAGE, velocity.normalized(), _by())
		elif body.has_meta("fighter"):
			_hit_fighter(body.get_meta("fighter"), body as RigidBody2D, at)
		else:
			_splat_on(at, hit.normal)
		Vfx.sparks(get_parent(), at, color, 5, 150.0, -velocity.normalized())
		Audio.play_at("paint_splat", at, -6.0, randf_range(0.9, 1.25))
		queue_free()

	func _by() -> Fighter:
		return caster if caster and is_instance_valid(caster) else null

	func _hit_fighter(other: Fighter, part: RigidBody2D, at: Vector2) -> void:
		if not other.alive or other.invulnerable:
			return
		var dir := Vector2(signf(velocity.x), -0.3)
		if other.take_hit(MasterpieceUltimate.BLOB_DAMAGE, dir * MasterpieceUltimate.BLOB_KNOCKBACK, part, false, _by()):
			return   # caught on the guard
		other.paint_blind(MasterpieceUltimate.BLOB_BLIND, MasterpieceUltimate.PAINT)
		var arena := get_parent()
		if arena and arena.has_method("_on_hit_landed"):
			arena._on_hit_landed(0.6, at, color)
		Vfx.comic_word(arena, at + Vector2(0, -12), ["SPLAT!", "SPLOT!", "BLORP!"].pick_random(), color)

	func _splat_on(at: Vector2, normal: Vector2) -> void:
		var splat := PaintSplat.new()
		splat.color = color
		get_parent().add_child(splat)
		splat.global_position = at
		splat.rotation = normal.angle() + PI / 2.0

	func _draw() -> void:
		# A stretched drop along its flight, with a little shine.
		var stretch := clampf(velocity.length() / 400.0, 1.0, 1.8)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(stretch, 1.0 / sqrt(stretch)))
		draw_circle(Vector2.ZERO, RADIUS + 0.8, Color("1e1820"))
		draw_circle(Vector2.ZERO, RADIUS, color)
		draw_circle(Vector2(1.0, -1.0), RADIUS * 0.35, Color(1, 1, 1, 0.6))


## Paint splattered on the floor or a wall: a flat puddle with droplets around it, fading after a while.
class PaintSplat extends Node2D:
	const LIFE := 5.0
	var color := Color.WHITE
	var _t := 0.0
	var _drops: Array[Vector3] = []   # x offset, y offset, radius

	func _ready() -> void:
		z_index = 1
		for i in 6:
			_drops.append(Vector3(randf_range(-12, 12), randf_range(-2.5, 0.5), randf_range(0.8, 1.8)))

	func _process(delta: float) -> void:
		_t += delta
		if _t >= LIFE:
			queue_free()
			return
		modulate.a = clampf((LIFE - _t) / 1.0, 0.0, 1.0)
		if _t < 0.2:
			queue_redraw()

	func _draw() -> void:
		var grow := clampf(_t / 0.12, 0.3, 1.0)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(grow, 1.0))
		var puddle := PackedVector2Array()
		for i in 12:
			var a := PI + PI * i / 11.0
			puddle.append(Vector2(cos(a) * 7.5, sin(a) * 2.2 + 0.6))
		draw_colored_polygon(puddle, color.darkened(0.2))
		draw_colored_polygon(PackedVector2Array([Vector2(-7.5, 0.6), Vector2(-4.0, -1.6), Vector2(4.0, -1.6),
				Vector2(7.5, 0.6)]), color)
		for d in _drops:
			draw_circle(Vector2(d.x, d.y), d.z, color)
