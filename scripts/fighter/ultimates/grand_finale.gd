class_name GrandFinaleUltimate
extends Ultimate
## Johan: GRAND FINALE. He pulls a magic wand out of his jacket and twirls it ("Abracadabra!"). A glowing
## magic circle appears on the floor in front of him, and the shadow of something big grows inside it. He
## steers the circle left and right with the stick while the shadow grows. Then a grand piano crashes out of
## the sky onto the circle: "KLANG!" Anyone under it is flattened and sent flying with a terrible chord.
## Anyone near the landing is knocked off their feet by the shockwave. The piano then falls apart in a shower
## of keys and splinters.
## Counterplay: the circle and the growing shadow show exactly where it lands, and the circle locks in place
## (it flashes) for the last moment before the drop, so you can run or jump out. The piano and its shockwave only
## hurt fighters on the ground: be in the air when it comes down and it misses you. Johan isn't invulnerable: a
## heavy hit while he is conjuring makes the wand fizzle ("poof"). Once the piano is falling it can't be stopped,
## but a guard (facing either way) halves the launch. Afterwards he takes a bow, wide open.

const CONJURE := 0.35           # the wand comes out and twirls
const AIM_TIME := 0.95          # the circle can be steered; the shadow grows
const AIM_SPEED := 300.0        # px/s the circle moves with the stick
const AIM_START := 110.0        # where the circle starts, in front of him
const AIM_RANGE := 340.0        # how far from him it may go
const LOCK_TIME := 0.35         # the circle stops following the stick for the end of the aim: the escape window
const BOW := 0.9

enum Step { CONJURE, AIM, DROP }

var _step := Step.CONJURE
var _wand: Wand
var _circle: MagicCircle
var _piano: Piano
var _target_x := 0.0
var _bowed := false


func _init() -> void:
	title = "GRAND FINALE"
	wind_down = BOW
	invulnerable_while_active = false   # the conjuring can be punched: the wand fizzles


func _on_freeze() -> void:
	_step = Step.CONJURE
	_wand = Wand.new()
	_wand.fighter = fighter
	arena().add_child(_wand)


func _on_begin() -> void:
	_step = Step.CONJURE
	_bowed = false
	_target_x = torso_pos().x + fighter.facing * AIM_START * fighter._s
	Audio.play_at("sparkle", torso_pos(), -2.0, 1.1)


func _active(delta: float, move: float, _vertical: float) -> bool:
	if fighter.grounded:   # feet planted while he conjures
		fighter.set_velocity(Vector2(0.0, fighter.torso.linear_velocity.y))
	match _step:
		Step.CONJURE:
			if absf(move) > 0.3:
				fighter.facing = 1 if move > 0.0 else -1
				_target_x = torso_pos().x + fighter.facing * AIM_START * fighter._s
			fighter._set_face("shout", 0.1)
			if randf() < 0.5:
				Vfx.sparks(arena(), _wand.tip(), _sparkle_color(), 1, 50.0)
			if t >= CONJURE:
				_next(Step.AIM)
				_circle = MagicCircle.new()
				_circle.color = fighter.stats.vfx_color
				arena().add_child(_circle)
				_place_circle(delta, 0.0)
				Audio.play_at("sparkle", _circle.global_position, -4.0, 0.8)
		Step.AIM:
			if t < AIM_TIME - LOCK_TIME:
				_place_circle(delta, move)
			elif not _circle.locked:
				_circle.locked = true
				Audio.play_at("tick", _circle.global_position, -2.0, 1.4)
			var k := clampf(t / AIM_TIME, 0.0, 1.0)
			_circle.k = k
			fighter.facing = 1 if _target_x >= torso_pos().x else -1
			fighter._set_face("angry" if k > 0.6 else "", 0.1)
			# A trail of sparkles from the wand to the circle.
			if randf() < 0.6:
				var p := _wand.tip().lerp(_circle.global_position + Vector2(0, -8), randf())
				Vfx.sparks(arena(), p, _sparkle_color(), 1, 30.0)
			if t >= AIM_TIME:
				_drop()
				return true
	return false


func _next(s: Step) -> void:
	_step = s
	t = 0.0


## Moves the circle with the stick and settles it on whatever is under it.
func _place_circle(delta: float, move: float) -> void:
	var me := torso_pos()
	_target_x += move * AIM_SPEED * delta
	_target_x = clampf(_target_x, me.x - AIM_RANGE, me.x + AIM_RANGE)
	var from := Vector2(_target_x, me.y - 50.0)
	var hit := _ray_hit(from, from + Vector2(0, 420))
	var ground := (hit.position as Vector2) if hit else Vector2(_target_x, me.y + 30.0 * fighter._s)
	_circle.global_position = ground


func _drop() -> void:
	_step = Step.DROP
	_piano = Piano.new()
	_piano.caster = fighter
	_piano.circle = _circle
	_circle = null
	arena().add_child(_piano)
	_piano.drop(_piano.circle.global_position)
	fighter._set_face("shout", 0.5)
	Vfx.sparks(arena(), _wand.tip(), Color.WHITE, 10, 160.0)
	Vfx.comic_word(arena(), _wand.tip() + Vector2(0, -14), "TA-DA!", fighter.stats.vfx_color, true)


func _wind_down_step(_delta: float) -> void:
	if fighter.grounded:
		var v := fighter.torso.linear_velocity
		fighter.set_velocity(Vector2(v.x * 0.85, v.y))
	if not _bowed and t > 0.35:
		_bowed = true
		if _wand and is_instance_valid(_wand):
			_wand.put_away()
	fighter._set_face("" if t < 0.35 else "blink", 0.1)


func pose_overrides() -> Dictionary:
	if phase == Phase.FREEZE or (phase == Phase.ACTIVE and _step == Step.CONJURE):
		# The wand drawn from the jacket and twirled high.
		var k := clampf(t / CONJURE, 0.0, 1.0) if phase == Phase.ACTIVE else 0.0
		var twirl := sin(t * 22.0) * 0.25
		return {"UpperArmR": [lerpf(0.4, 2.4, k) + twirl, 34.0], "LowerArmR": [lerpf(0.6, 0.2, k), 34.0],
				"UpperArmL": [0.5, 22.0], "LowerArmL": [0.9, 22.0]}
	if phase == Phase.ACTIVE and _step == Step.AIM:
		# Pointing the wand down at the circle, waving it in little loops; the other hand theatrically raised.
		var wave := sin(t * 14.0) * 0.18
		return {"UpperArmR": [1.5 + wave, 34.0], "LowerArmR": [0.15 - wave, 34.0],
				"UpperArmL": [2.3, 26.0], "LowerArmL": [0.6, 26.0]}
	if phase == Phase.WIND_DOWN:
		if t < 0.3:   # the wand flourished high
			return {"UpperArmR": [2.7, 36.0], "LowerArmR": [0.0, 36.0]}
		# The bow: bent forward at the waist, one hand across the belly, the other swept out behind.
		fighter._drive(fighter.torso, fighter.facing * 0.7, 24.0, 0.6)
		return {"UpperArmR": [0.4, 28.0], "LowerArmR": [1.8, 28.0],
				"UpperArmL": [-1.0, 28.0], "LowerArmL": [-0.2, 28.0]}
	return {}


func _on_end() -> void:
	# Knocked out of the conjuring: the wand fizzles and the circle fades.
	var fizzled := _step != Step.DROP
	if _circle and is_instance_valid(_circle):
		_circle.fade()
	_circle = null
	if _wand and is_instance_valid(_wand):
		if fizzled and fighter.alive and fighter.is_inside_tree() and not fighter.is_queued_for_deletion():
			Vfx.smoke(arena(), _wand.tip(), 4, Color("d8d0e8"))
			Vfx.comic_word(arena(), _wand.tip() + Vector2(0, -12), "poof", Color("c8c4d0"), false)
		_wand.put_away()
	_wand = null
	_piano = null


func _sparkle_color() -> Color:
	return [Color.WHITE, Color("ffe27a"), fighter.stats.vfx_color].pick_random()


func _ray_hit(from: Vector2, to: Vector2) -> Dictionary:
	var query := PhysicsRayQueryParameters2D.create(from, to, Fighter.WORLD_LAYER)
	return fighter.get_world_2d().direct_space_state.intersect_ray(query)


## The magic wand: black with a white tip and a twinkle, held in the front hand.
class Wand extends Node2D:
	const LENGTH := 16.0
	var fighter: Fighter
	var _away := -1.0

	func _ready() -> void:
		top_level = true
		z_index = 5
		_follow()

	func tip() -> Vector2:
		return to_global(Vector2(0, LENGTH))

	func put_away() -> void:
		if _away < 0.0:
			_away = 0.0

	func _process(delta: float) -> void:
		if _away >= 0.0:
			_away += delta
			modulate.a = 1.0 - _away / 0.3
			if _away >= 0.3:
				queue_free()
				return
		if fighter == null or not is_instance_valid(fighter) or not fighter.alive:
			put_away()
			if fighter == null or not is_instance_valid(fighter):
				return
		_follow()
		queue_redraw()

	func _follow() -> void:
		var arm := fighter.parts["LowerArmR"] as RigidBody2D
		global_position = arm.to_global(fighter.hand_offset())
		global_rotation = arm.global_rotation
		scale = Vector2.ONE * fighter._s

	func _draw() -> void:
		var ink := Color("1e1820")
		draw_rect(Rect2(-1.6, -3.0, 3.2, LENGTH + 1.6), ink)
		draw_rect(Rect2(-0.9, -2.3, 1.8, LENGTH - 3.0), Color("2a2630"))
		draw_rect(Rect2(-0.9, -2.3, 0.6, LENGTH - 3.0), Color("5a5464"))     # a glint along it
		draw_rect(Rect2(-0.9, LENGTH - 5.3, 1.8, 4.6), Color("f4f2ee"))      # the white tip
		var tw := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 70.0)
		Vfx.draw_star(self, Vector2(0, LENGTH + 0.6), 2.4 + tw * 1.4, Color(1.0, 0.95, 0.6, 0.6 + 0.4 * tw))


## The glowing target on the floor: a ring of runes that spins, with the piano's shadow growing in it.
class MagicCircle extends Node2D:
	var color := Color("36d6c3")
	var k := 0.0            # 0..1: how close the piano is (the shadow grows, the ring speeds up)
	var locked := false     # it no longer moves: the ring flashes white
	var _fade := -1.0
	var _t := 0.0

	func _ready() -> void:
		z_index = 3

	func fade() -> void:
		if _fade < 0.0:
			_fade = 0.0

	func _process(delta: float) -> void:
		_t += delta
		if _fade >= 0.0:
			_fade += delta
			modulate.a = 1.0 - _fade / 0.25
			if _fade >= 0.25:
				queue_free()
		queue_redraw()

	func _draw() -> void:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.3))
		var w := Piano.HALF_WIDTH
		# The shadow of what's coming: a dark oval that grows and darkens.
		draw_circle(Vector2.ZERO, w * (0.25 + 0.85 * k), Color(0.1, 0.05, 0.15, 0.2 + 0.4 * k))
		var spin := _t * (2.0 + 6.0 * k)
		var pulse := 0.75 + 0.25 * sin(_t * 18.0)
		var ring := color
		if locked:   # locked in: a fast white flash
			ring = color.lerp(Color.WHITE, 0.5 + 0.5 * sin(_t * 40.0))
		draw_arc(Vector2.ZERO, w + 4.0, 0.0, TAU, 40, Color(ring, 0.8 * pulse), 2.0 if not locked else 3.0)
		draw_arc(Vector2.ZERO, w - 3.0, 0.0, TAU, 40, Color(color, 0.5 * pulse), 1.0)
		for i in 8:   # runes around the ring
			var a := spin + i * TAU / 8.0
			var p := Vector2.from_angle(a) * (w + 0.5)
			draw_rect(Rect2(p - Vector2(1.2, 1.2), Vector2(2.4, 2.4)), Color(Color.WHITE, 0.8 * pulse))
		draw_set_transform(Vector2.ZERO)
		# Light rising from the ring.
		for i in 4:
			var x := sin(_t * 3.0 + i * 1.7) * w * 0.8
			var h := 10.0 + 8.0 * k + 4.0 * sin(_t * 9.0 + i)
			draw_line(Vector2(x, 0), Vector2(x, -h), Color(color, 0.35), 1.5)


## The grand piano. It falls out of the sky onto a spot, flattening anyone it passes through, lands with a
## crash and a shockwave, sits there for a moment, then falls apart. It isn't a physics body.
class Piano extends Node2D:
	const HALF_WIDTH := 40.0
	const HEIGHT := 40.0
	const ART_SCALE := HALF_WIDTH / 30.0   # the drawing is made 60 wide
	const DROP_HEIGHT := 380.0
	const FALL_SPEED := 260.0       # starting speed ...
	const GRAVITY := 2400.0         # ... speeding up fast
	const CRUSH_DAMAGE := 22.0
	const CRUSH_KNOCKBACK := 1000.0
	const WAVE_RADIUS := 95.0
	const WAVE_DAMAGE := 7.0
	const WAVE_KNOCKBACK := 520.0
	const PROP_DAMAGE := 60.0
	const SIT_TIME := 0.75
	## A fighter whose middle is higher than this above the floor under them (or with no floor in reach) is in
	## the air: the piano and the shockwave miss them. Standing is about 22-27, lying down less.
	const AIR_CLEARANCE := 36.0
	const BREAK_TIME := 0.5

	var caster: Fighter = null
	var circle: MagicCircle = null
	var _ground := Vector2.ZERO
	var _vy := 0.0
	var _landed := false
	var _timer := 0.0
	var _squash := 0.0
	var _hit: Array[Fighter] = []

	func _ready() -> void:
		z_index = 8

	func drop(ground: Vector2) -> void:
		_ground = ground
		global_position = ground + Vector2(0, -DROP_HEIGHT)
		_vy = FALL_SPEED
		Audio.play_at("weapon_fall", ground, 2.0, 0.6, 0.0)

	func _physics_process(delta: float) -> void:
		_timer += delta
		if not _landed:
			_vy += GRAVITY * delta
			var from := global_position
			var to := from + Vector2(0, _vy * delta)
			if to.y >= _ground.y:
				to.y = _ground.y
			global_position = to
			_crush_column(from.y - HEIGHT, to.y)
			if circle and is_instance_valid(circle):
				circle.k = clampf(1.0 - (_ground.y - to.y) / DROP_HEIGHT, 0.0, 1.0) * 0.5 + 0.5
			if to.y >= _ground.y:
				_land()
		else:
			_squash = maxf(0.0, _squash - delta * 4.0)
			if _timer > SIT_TIME:
				var k := (_timer - SIT_TIME) / BREAK_TIME
				modulate.a = clampf(1.0 - k, 0.0, 1.0)
				if k >= 1.0:
					queue_free()
		queue_redraw()

	## Anyone in the piano's path between `top` and `bottom` this step is crushed.
	func _crush_column(top: float, bottom: float) -> void:
		var x := global_position.x
		for node in get_tree().get_nodes_in_group("fighters"):
			var f := node as Fighter
			if f == null or f == caster or not f.alive or f.torso == null or f in _hit or _airborne(f):
				continue
			for part: RigidBody2D in f.parts.values():
				var p := part.global_position
				if absf(p.x - x) <= HALF_WIDTH + 4.0 and p.y >= top and p.y <= bottom + 2.0:
					_hit.append(f)
					_crush(f, part)
					break

	func _crush(other: Fighter, part: RigidBody2D) -> void:
		if other.invulnerable:
			return
		var by := _by()
		var dx := other.torso.global_position.x - global_position.x
		var side := signf(dx) if absf(dx) > 2.0 else (1.0 if randf() < 0.5 else -1.0)
		var kb := Vector2(side * 0.75, -0.65).normalized() * CRUSH_KNOCKBACK
		if by:
			by.ignore_collisions_with(other, 0.5)
		if other.take_hit(CRUSH_DAMAGE, _guarded(other, kb), part, true, by, Fighter.Guard.NONE):
			return
		other.daze(1.6)
		var at := other.torso.global_position
		var arena := get_parent()
		if arena and arena.has_method("_on_hit_landed"):
			arena._on_hit_landed(4.5, at, by.stats.vfx_color if by else Color.WHITE)
		Vfx.burst(arena, at, Color("ffe27a"), 1.8)
		Vfx.notes(arena, at + Vector2(0, -10), 5)

	func _land() -> void:
		_landed = true
		_timer = 0.0
		_squash = 1.0
		var at := _ground
		var arena := get_parent()
		if circle and is_instance_valid(circle):
			circle.fade()
		circle = null
		# The crash: a horrible chord, wood splintering, dust and a shockwave along the floor.
		Audio.play_at("piano_crash", at, 4.0, 1.0, 0.03)
		Audio.play_at("land_heavy", at, 2.0, 0.6)
		if arena and arena.has_method("_on_hit_landed"):
			arena._on_hit_landed(5.0, at + Vector2(0, -10), Color("ffe27a"))
		Vfx.shockwave(arena, at, 2.2)
		Vfx.dust(arena, at + Vector2(-HALF_WIDTH * 0.7, 0), 6, 1.6)
		Vfx.dust(arena, at + Vector2(HALF_WIDTH * 0.7, 0), 6, 1.6)
		Vfx.splinters(arena, at + Vector2(0, -HEIGHT * 0.5), Color("3a2a30"), 10)
		Vfx.notes(arena, at + Vector2(0, -HEIGHT), 6)
		Vfx.comic_word(arena, at + Vector2(0, -HEIGHT - 16), "KLANG!", Color("ffe27a"), true)
		_shockwave(at)
		_smash_props(at)

	## Everyone close to the landing (but not under it) is knocked off their feet.
	func _shockwave(at: Vector2) -> void:
		var by := _by()
		for node in get_tree().get_nodes_in_group("fighters"):
			var f := node as Fighter
			if f == null or f == caster or not f.alive or f.torso == null or f in _hit or _airborne(f):
				continue
			var d := f.torso.global_position - (at + Vector2(0, -12))
			if d.length() > WAVE_RADIUS + HALF_WIDTH:
				continue
			_hit.append(f)
			var falloff := 1.0 - clampf((d.length() - HALF_WIDTH) / WAVE_RADIUS, 0.0, 1.0) * 0.5
			var kb := Vector2(signf(d.x) if absf(d.x) > 1.0 else 1.0, -0.8).normalized() * WAVE_KNOCKBACK * falloff
			if by:
				by.ignore_collisions_with(f, 0.4)
			if not f.take_hit(WAVE_DAMAGE, _guarded(f, kb), f.torso, true, by, Fighter.Guard.NONE):
				f.daze(0.8)

	func _smash_props(at: Vector2) -> void:
		var shape := RectangleShape2D.new()
		shape.size = Vector2(HALF_WIDTH * 2.0 + 20.0, HEIGHT + 10.0)
		var query := PhysicsShapeQueryParameters2D.new()
		query.shape = shape
		query.transform = Transform2D(0.0, at + Vector2(0, -HEIGHT * 0.5))
		query.collision_mask = Destructible.PROP_LAYER
		query.collide_with_bodies = true
		for result in get_world_2d().direct_space_state.intersect_shape(query, 8):
			var box := result.collider as Destructible.Hurtbox
			if box:
				box.damage(PROP_DAMAGE, Vector2.DOWN, _by())

	func _by() -> Fighter:
		return caster if is_instance_valid(caster) else null

	## It comes from above, so a raised guard halves the launch whichever way the fighter faces (the usual
	## guard check wants them facing the hit).
	static func _guarded(f: Fighter, kb: Vector2) -> Vector2:
		return kb * Fighter.BLOCK_KNOCKBACK if f.blocking else kb

	## Jumping clear: the piano comes down past them (or under them) and misses.
	static func _airborne(f: Fighter) -> bool:
		return f._ground_dist < 0.0 or f._ground_dist > AIR_CLEARANCE * f._s

	func _draw() -> void:
		# Drawn standing on its feet at the origin, side on: a grand piano, lid propped open, keys facing us.
		var ink := Color("1e1820")
		var body := Color("221c26")
		var shine := Color("4a4252")
		var sq := 1.0 + _squash * 0.25
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(sq, 1.0 / sq) * ART_SCALE)
		var w := 30.0
		var h := 30.0
		# Legs and the pedals.
		for x in [-w + 5.0, w - 6.0]:
			draw_rect(Rect2(x - 2.5, -12.0, 5.0, 12.0), ink)
			draw_rect(Rect2(x - 1.5, -11.0, 3.0, 10.0), body)
			draw_rect(Rect2(x - 2.5, -2.0, 5.0, 2.0), Color("c9a646"))      # brass castors
		draw_rect(Rect2(-3.0, -9.0, 6.0, 9.0), ink)                         # the pedal lyre
		draw_rect(Rect2(-2.0, -1.5, 4.0, 1.5), Color("c9a646"))
		# The case: a long curved body.
		var case := PackedVector2Array([Vector2(-w, -24.0), Vector2(w - 14.0, -24.0), Vector2(w - 4.0, -22.0),
				Vector2(w, -18.0), Vector2(w, -12.0), Vector2(-w, -12.0)])
		draw_colored_polygon(case, body)
		var line := case.duplicate()
		line.append(case[0])
		draw_polyline(line, ink, 1.2)
		draw_line(Vector2(-w + 2.0, -22.0), Vector2(w - 12.0, -22.0), shine, 1.0)   # gloss along the rim
		# The keyboard at the front (left end), white keys with black ones.
		draw_rect(Rect2(-w - 4.0, -18.0, 12.0, 5.0), ink)
		draw_rect(Rect2(-w - 3.2, -17.2, 10.4, 3.6), Color("f4f2ea"))
		for i in 4:
			draw_rect(Rect2(-w - 2.4 + i * 2.6, -17.2, 1.2, 2.0), ink)
		# The lid, propped open on its stick.
		var lid := PackedVector2Array([Vector2(-w + 8.0, -24.0), Vector2(w - 2.0, -23.0), Vector2(w - 8.0, -h - 12.0)])
		draw_colored_polygon(lid, body)
		var lid_line := lid.duplicate()
		lid_line.append(lid[0])
		draw_polyline(lid_line, ink, 1.2)
		draw_line(Vector2(-w + 12.0, -25.0), Vector2(w - 9.0, -h - 9.0), shine, 1.0)
		draw_line(Vector2(w - 12.0, -24.0), Vector2(w - 11.0, -h - 6.0), Color("c9a646"), 1.0)   # the prop stick
		if not _landed:
			# Speed lines above it as it plummets.
			for i in 4:
				var x := -w + 8.0 + i * (w * 2.0 - 16.0) / 3.0
				draw_line(Vector2(x, -h - 16.0), Vector2(x, -h - 16.0 - minf(_vy * 0.04, 30.0)),
						Color(1, 1, 1, 0.7), 1.0)
		draw_set_transform(Vector2.ZERO)
