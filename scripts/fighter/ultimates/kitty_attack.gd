class_name KittyAttackUltimate
extends Ultimate
## Janna: KITTY ATTACK. She throws her arms up and, in a puff of pink smoke and hearts, a big white kitty with a
## red bow pops out beside her. The kitty goes hunting on its own: it picks the nearest opponent (a pink paw
## print marks them), wiggles its bum, and pounces. Whoever it lands on gets clawed three times and then sent
## flying ("MEOW!"). It pounces three times, going for someone new each time when it can, then waves bye-bye
## and vanishes in a burst of hearts. Janna keeps her normal controls while it hunts, so she can fight along.
## Counterplay: the paw print and the crouch telegraph every pounce, and it leaps to where the target was, so
## moving or jumping away makes it miss. A heavy hit on Janna (a combo finisher) makes the kitty vanish. The same
## fighter is mauled at most twice, the second time for half; a guard halves the launch.

const SUMMON_TIME := 0.6        # arms up, the kitty pops out
const MAX_POUNCES := 3
const CROUCH_TIME := 0.42       # the telegraph: the paw print shows and the kitty wiggles
const LEAP_SPEED := 620.0
const LEAP_MIN := 0.28
const LEAP_MAX := 0.55
const LEAP_RANGE := 460.0       # it can't jump further than this in one go
const LEAD := 0.1               # seconds it leads a moving target by (not much: moving still dodges it)
const CATCH_RADIUS := 15.0
const SWIPES := 3
const SWIPE_GAP := 0.13
const SWIPE_DAMAGE := 2.0
const FINISH_DAMAGE := 10.0
const FINISH_KNOCKBACK := Vector2(620.0, -540.0)
const MAX_MAULS := 2            # per fighter; the second one does half
const MISS_PAUSE := 0.4         # a miss: it looks round, confused
const BYE_TIME := 0.55
const KITTY_SCALE := 1.1        # times Janna's body scale

enum Step { SUMMON, HUNT, BYE }

var _step := Step.SUMMON
var _step_t := 0.0
var _kitty: Kitty
var _pounces := 0
var _mauls := {}                # Fighter -> times mauled
var _target: Fighter
var _swipes := 0
var _swipe_t := 0.0


func _init() -> void:
	title = "KITTY ATTACK"
	wind_down = 0.6
	invulnerable_while_active = false   # hit Janna and the kitty goes away


## Locked during the summon; once the kitty is out hunting, Janna plays normally.
func blocks_input() -> bool:
	return is_running() and not (phase == Phase.ACTIVE and _step != Step.SUMMON)


func _on_begin() -> void:
	_step = Step.SUMMON
	_step_t = 0.0
	_pounces = 0
	_mauls.clear()
	_target = null
	_kitty = Kitty.new()
	_kitty.size = KITTY_SCALE * fighter._s
	_kitty.dir = fighter.facing
	arena().add_child(_kitty)
	_kitty.global_position = _beside_janna()
	_kitty.land()
	_kitty.set_state("pop")
	var at := _kitty.global_position
	Vfx.smoke(arena(), at, 8, Color("ffc2d4"))
	Hearts.burst(arena(), at + Vector2(0, -10), 9)
	Vfx.comic_word(arena(), at + Vector2(0, -44) * _kitty.size, "NYA~!", fighter.stats.vfx_color, true)
	Audio.play_at("sparkle", at, -2.0)
	Audio.play_at("meow", at, 0.0, 1.0, 0.05)
	fighter._set_face("shout", 0.4)


func _active(delta: float, move: float, _vertical: float) -> bool:
	if not is_instance_valid(_kitty):
		return true
	_step_t += delta
	if _kitty.global_position.y > 2000.0:   # fell off the world
		return true
	match _step:
		Step.SUMMON:
			if fighter.grounded:   # planted while she calls it
				fighter.set_velocity(Vector2(0.0, fighter.torso.linear_velocity.y))
			if absf(move) > 0.3:
				fighter.facing = 1 if move > 0.0 else -1
				_kitty.dir = fighter.facing
				_kitty.global_position.x = _beside_janna().x
			_kitty.fall(delta)
			if _step_t >= SUMMON_TIME:
				_step = Step.HUNT
				_step_t = 0.0
				_next_pounce()
		Step.HUNT:
			_hunt(delta)
		Step.BYE:
			_kitty.fall(delta)
			if _step_t >= BYE_TIME:
				_kitty.poof()
				return true
	return false


func _hunt(delta: float) -> void:
	var k := _kitty
	match k.state:
		"crouch":
			k.fall(delta)
			if not _valid(_target):
				_next_pounce()
				return
			k.dir = 1 if _target.torso.global_position.x >= k.global_position.x else -1
			k.marker = _target.face_point() + Vector2(0, -16) * _target._s
			if k.state_t >= CROUCH_TIME:
				_leap()
		"leap":
			var t_k := clampf(k.state_t / k.leap_time, 0.0, 1.0)
			var arc := 4.0 * t_k * (1.0 - t_k) * k.leap_height
			k.global_position = k.leap_from.lerp(k.leap_to, t_k) + Vector2(0, -arc)
			var caught := _caught()
			if caught:
				_maul(caught)
			elif t_k >= 1.0:
				k.set_state("miss")
				k.vel = Vector2(k.dir * 40.0, 0.0)
				Vfx.comic_word(arena(), k.global_position + Vector2(0, -30) * k.size, "?", Color("ffd1e0"), false)
				Audio.play_at("land", k.global_position, -8.0, 1.4)
		"miss":
			k.fall(delta)
			if k.state_t >= MISS_PAUSE and k.grounded:
				_next_pounce()
		"maul":
			if not _valid(_target):
				_hop_off()
				return
			k.global_position = _target.torso.global_position + Vector2(-k.dir * 5.0, -2.0) * _target._s
			_swipe_t -= delta
			if _swipe_t <= 0.0:
				if _swipes < SWIPES:
					_swipe()
				else:
					_finish()
		"hop_off":
			k.fall(delta)
			if k.state_t >= 0.3 and k.grounded:
				_next_pounce()
		_:
			k.fall(delta)


## Pick the next victim: the nearest opponent, someone it hasn't mauled yet if it can.
func _next_pounce() -> void:
	_target = null
	if _pounces >= MAX_POUNCES:
		_bye()
		return
	var best_score := INF
	for e in enemies():
		var mauled: int = _mauls.get(e, 0)
		if mauled >= MAX_MAULS or fighter.is_ally(e):
			continue
		var score := e.torso.global_position.distance_to(_kitty.global_position) + mauled * 500.0
		if score < best_score:
			best_score = score
			_target = e
	if _target == null:
		_bye()
		return
	_pounces += 1
	_kitty.set_state("crouch")
	_kitty.marker = _target.face_point()
	Audio.play_at("meow", _kitty.global_position, -6.0, 1.15, 0.08)


func _leap() -> void:
	var k := _kitty
	var from := k.global_position
	var to := _target.torso.global_position + _target.torso.linear_velocity * LEAD
	var offset := to - from
	if offset.length() > LEAP_RANGE:
		to = from + offset.normalized() * LEAP_RANGE
	var dist := from.distance_to(to)
	k.leap_from = from
	k.leap_to = to
	k.leap_time = clampf(dist / LEAP_SPEED, LEAP_MIN, LEAP_MAX)
	k.leap_height = 26.0 + dist * 0.16
	k.dir = 1 if to.x >= from.x else -1
	k.marker = Vector2.INF
	k.set_state("leap")
	Audio.play_at("whoosh", from, -4.0, 1.3)
	Vfx.dust(arena(), from + Vector2(0, 12) * k.size, 3, 0.7)


## Anyone the leaping kitty touches (not only its target) gets pounced on.
func _caught() -> Fighter:
	var at := _kitty.global_position
	for e in enemies():
		if e.invulnerable or _mauls.get(e, 0) >= MAX_MAULS:
			continue
		for part: RigidBody2D in e.parts.values():
			if part.global_position.distance_to(at) < CATCH_RADIUS * _kitty.size + 6.0 * e._s:
				return e
	return null


func _maul(e: Fighter) -> void:
	_target = e
	_mauls[e] = _mauls.get(e, 0) + 1
	_swipes = 0
	_swipe_t = 0.04
	_kitty.dir = 1 if e.torso.global_position.x >= _kitty.global_position.x else -1
	_kitty.set_state("maul")
	Hearts.burst(arena(), _kitty.global_position, 4)
	Audio.play_at("meow", _kitty.global_position, -2.0, 0.85, 0.05)


## Half damage the second time it gets the same fighter.
func _maul_scale() -> float:
	return 1.0 if _mauls.get(_target, 1) <= 1 else 0.5


func _swipe() -> void:
	_swipes += 1
	_swipe_t = SWIPE_GAP
	_kitty.paw = _swipes % 2
	var dir := float(_kitty.dir)
	var at := _target.torso.global_position
	_target.take_hit(SWIPE_DAMAGE * _maul_scale(), Vector2(dir * 70.0, -20.0), _target.torso, false, fighter,
			Fighter.Guard.HALF)
	Vfx.claws(arena(), at + Vector2(0, -4), fighter.stats.vfx_color, Vector2(dir, 0))
	Audio.play_at("scratch", at, -3.0, 1.15)


func _finish() -> void:
	var dir := float(_kitty.dir)
	var victim := _target
	_kitty.paw = 2   # both paws: a big double bop
	hit(victim, FINISH_DAMAGE * _maul_scale(), Vector2(dir * FINISH_KNOCKBACK.x, FINISH_KNOCKBACK.y), 3.0, "MEOW!")
	Hearts.burst(arena(), victim.torso.global_position, 6)
	Audio.play_at("punch_heavy", victim.torso.global_position, -2.0)
	Audio.play_at("meow", _kitty.global_position, 0.0, 0.8, 0.04)
	_hop_off()


## Spring back off the victim and drop to the floor.
func _hop_off() -> void:
	_kitty.set_state("hop_off")
	_kitty.vel = Vector2(-_kitty.dir * 130.0, -240.0)
	_kitty.grounded = false
	_target = null


func _bye() -> void:
	_step = Step.BYE
	_step_t = 0.0
	_kitty.marker = Vector2.INF
	_kitty.set_state("wave")
	_kitty.dir = 1 if fighter.torso.global_position.x >= _kitty.global_position.x else -1


func _on_wind_down() -> void:
	fighter._set_face("blink", 0.3)


func pose_overrides() -> Dictionary:
	if phase == Phase.ACTIVE and _step == Step.SUMMON:
		# Both arms flung up: "ta-da!"
		var k := clampf(_step_t / 0.2, 0.0, 1.0)
		return {"UpperArmL": [-2.5 * k, 40.0], "LowerArmL": [0.0, 40.0],
				"UpperArmR": [2.5 * k, 40.0], "LowerArmR": [0.0, 40.0]}
	if phase == Phase.WIND_DOWN:
		# Waving bye-bye to the kitty.
		return {"UpperArmR": [2.4, 34.0], "LowerArmR": [0.5 + 0.6 * sin(t * 22.0), 34.0]}
	return {}


func _on_end() -> void:
	if is_instance_valid(_kitty):
		_kitty.poof()
	_kitty = null
	_target = null


func _valid(f: Fighter) -> bool:
	return f != null and is_instance_valid(f) and f.alive and f.torso != null


func _beside_janna() -> Vector2:
	return fighter._feet() + Vector2(fighter.facing * 22.0 * fighter._s, -12.0 * KITTY_SCALE * fighter._s)


## The kitty. Its origin is the middle of its body (the feet are 12 units below, times `size`). It isn't a
## physics body: the ultimate moves it, and `fall` drops it onto the ground with a ray.
class Kitty extends Node2D:
	const GRAVITY := 900.0
	const FEET := 12.0
	const INK := Color("1e1820")
	const FUR := Color("fbfaf8")
	const FUR_SHADE := Color("e4e0e8")
	const BOW := Color("e8203a")
	const DRESS := Color("ff8fb1")
	const NOSE := Color("f5c518")

	var size := 1.0
	var dir := 1
	var state := "idle"
	var state_t := 0.0
	var vel := Vector2.ZERO
	var grounded := false
	var paw := 0                  # which paw is swiping (2 = both)
	var marker := Vector2.INF     # the paw print over the target (INF = none)
	var leap_from := Vector2.ZERO
	var leap_to := Vector2.ZERO
	var leap_time := 0.4
	var leap_height := 40.0
	var _poof_t := -1.0
	var _t := 0.0

	func _ready() -> void:
		z_index = 8

	func set_state(s: String) -> void:
		state = s
		state_t = 0.0

	func _process(delta: float) -> void:
		_t += delta
		state_t += delta
		if _poof_t >= 0.0:
			_poof_t += delta
			modulate.a = clampf(1.0 - _poof_t / 0.25, 0.0, 1.0)
			if _poof_t >= 0.25:
				queue_free()
		queue_redraw()

	## Snap down onto the ground below.
	func land() -> void:
		var hit := _ray(global_position + Vector2(0, -20), global_position + Vector2(0, 80))
		if not hit.is_empty():
			global_position.y = hit.position.y - FEET * size
			grounded = true

	## Gravity, and landing on whatever is below.
	func fall(delta: float) -> void:
		vel.y += GRAVITY * delta
		vel.x = move_toward(vel.x, 0.0, (600.0 if grounded else 120.0) * delta)
		var next := global_position + vel * delta
		if vel.y >= 0.0:
			var feet := FEET * size
			var hit := _ray(Vector2(next.x, global_position.y - 4.0), Vector2(next.x, next.y + feet + 2.0))
			if not hit.is_empty():
				if not grounded and vel.y > 250.0:
					Vfx.dust(get_parent(), hit.position, 3, 0.7)
				next.y = hit.position.y - feet
				vel.y = 0.0
				grounded = true
			else:
				grounded = false
		else:
			grounded = false
		global_position = next

	## Vanish in a puff of hearts.
	func poof() -> void:
		if _poof_t >= 0.0:
			return
		_poof_t = 0.0
		marker = Vector2.INF
		_poof_fx.call_deferred()   # deferred: this can happen while the arena is being torn down

	func _poof_fx() -> void:
		var parent := get_parent()
		if parent and is_inside_tree() and not parent.is_queued_for_deletion():
			KittyAttackUltimate.Hearts.burst(parent, global_position, 10)
			Vfx.smoke(parent, global_position, 6, Color("ffc2d4"))
			Audio.play_at("sparkle", global_position, -4.0, 1.2)

	func _ray(from: Vector2, to: Vector2) -> Dictionary:
		var query := PhysicsRayQueryParameters2D.create(from, to, Fighter.WORLD_LAYER)
		return get_world_2d().direct_space_state.intersect_ray(query)

	# --- Drawing -------------------------------------------------------------------

	func _draw() -> void:
		if marker != Vector2.INF:
			_draw_marker(marker - global_position)
		var sx := 1.0
		var sy := 1.0
		var rot := 0.0
		var lift := 0.0
		match state:
			"pop":
				var k := clampf(state_t / 0.3, 0.0, 1.0)
				var pop := 1.0 + sin(k * PI) * 0.25
				sx = k * pop
				sy = k * pop
			"crouch":
				sx = 1.14
				sy = 0.82
				rot = sin(_t * 32.0) * 0.07   # the bum wiggle
				lift = 2.5
			"leap":
				sx = 0.9
				sy = 1.12
				rot = -0.35 + clampf(state_t / maxf(leap_time, 0.01), 0.0, 1.0) * 0.7
			"maul":
				rot = sin(_t * 40.0) * 0.12
			"miss":
				rot = sin(_t * 9.0) * 0.15
			"wave":
				lift = absf(sin(_t * 10.0)) * -2.0
		draw_set_transform(Vector2(0, lift * size), rot * dir, Vector2(dir * sx, sy) * size)
		_draw_kitty()
		draw_set_transform(Vector2.ZERO)

	func _draw_kitty() -> void:
		var swing := sin(_t * 12.0)
		# The tail, curling up behind.
		draw_polyline(PackedVector2Array([Vector2(-6, 6), Vector2(-11, 4), Vector2(-13, -1 + swing),
				Vector2(-11, -4 + swing)]), INK, 3.6, true)
		draw_polyline(PackedVector2Array([Vector2(-6, 6), Vector2(-11, 4), Vector2(-13, -1 + swing),
				Vector2(-11, -4 + swing)]), FUR, 1.8, true)
		# Feet, then the body in a little pink dress.
		var step := sin(_t * 18.0) * 1.5 if state == "leap" else 0.0
		_oval(Vector2(-3.5 - step, 11), 3.2, 2.0, FUR)
		_oval(Vector2(3.5 + step, 11), 3.2, 2.0, FUR)
		_oval(Vector2(0, 4), 7.0, 7.0, DRESS)
		draw_colored_polygon(_ellipse(Vector2(0, 1.5), 5.4, 1.2), DRESS.darkened(0.15))   # the waistline
		_oval(Vector2(-2, 7), 0.9, 0.9, Color.WHITE)    # polka dots
		_oval(Vector2(3, 5), 0.9, 0.9, Color.WHITE)
		# The back paw.
		_draw_paw(-1, Vector2(-5, 1))
		# The head: wide and round, ears, the bow, eyes and a little yellow nose. No mouth.
		for side in [-1.0, 1.0]:
			var ear := PackedVector2Array([Vector2(side * 11.5, -11), Vector2(side * 9.5, -22),
					Vector2(side * 2.5, -17)])
			_poly_ink(ear, FUR)
			draw_colored_polygon(PackedVector2Array([Vector2(side * 9.6, -14), Vector2(side * 9.0, -19),
					Vector2(side * 5.5, -16.5)]), FUR_SHADE)
		_oval(Vector2(0, -9), 13.0, 10.0, FUR)
		draw_colored_polygon(_ellipse(Vector2(1.5, -5.5), 10.0, 5.5), Color(FUR_SHADE, 0.35))
		var look := 1.0 if state != "miss" else sin(_t * 9.0) * 2.0
		var blink := state == "wave" and fmod(_t, 1.2) < 0.12
		for ex in [-5.0, 5.0]:
			if blink:
				draw_line(Vector2(ex + look - 1.4, -8), Vector2(ex + look + 1.4, -8), INK, 1.0)
			else:
				draw_colored_polygon(_ellipse(Vector2(ex + look, -8), 1.4, 2.0), INK)
				draw_circle(Vector2(ex + look + 0.4, -8.8), 0.45, Color.WHITE)
		_oval(Vector2(look, -4.6), 1.9, 1.3, NOSE)
		for k in 3:   # whiskers
			var y := -6.5 + k * 2.0
			draw_line(Vector2(-10, y + 0.4), Vector2(-16, y - 1.0 + k), INK, 0.8)
			draw_line(Vector2(10, y + 0.4), Vector2(16, y - 1.0 + k), INK, 0.8)
		# The bow, on the ear facing out.
		var bow := Vector2(8.5, -16.5)
		_oval(bow + Vector2(-4.2, -0.8), 3.6, 3.0, BOW)
		_oval(bow + Vector2(4.2, 0.8), 3.6, 3.0, BOW)
		_oval(bow, 2.0, 2.0, BOW.lightened(0.15))
		draw_circle(bow + Vector2(-5.2, -2.0), 0.8, BOW.lightened(0.45))
		# The front paw, over the body.
		_draw_paw(1, Vector2(5, 1))

	## A paw: resting at the side, swiping, raised to wave or stretched out in a leap.
	func _draw_paw(which: int, at: Vector2) -> void:
		var tip := at + Vector2(1.5, 4.0)
		match state:
			"leap":
				tip = at + Vector2(8, -2)
			"maul":
				var up := (paw == 2) or (paw == (1 if which > 0 else 0))
				tip = at + (Vector2(10, -7) if up else Vector2(7, 4))
			"wave":
				if which > 0:
					tip = at + Vector2(3 + sin(_t * 14.0) * 3.0, -11)
		draw_line(at, tip, INK, 5.4, true)
		draw_line(at, tip, FUR, 3.4, true)
		_oval(tip, 2.3, 2.3, FUR)

	## The pink paw print over the kitty's next target, pulsing.
	func _draw_marker(at: Vector2) -> void:
		var pulse := 1.0 + 0.15 * sin(_t * 18.0)
		var col := Color("ff5c80")
		var r := 4.5 * pulse * size
		draw_circle(at, r + 1.2, INK)
		draw_circle(at, r, col)
		for k in 3:
			var toe := at + Vector2((k - 1) * 4.2, -5.6 - (2.0 if k == 1 else 0.0)) * pulse * size
			draw_circle(toe, 2.1 * pulse * size, INK)
			draw_circle(toe, 1.5 * pulse * size, col)
		draw_colored_polygon(PackedVector2Array([at + Vector2(-3, 9) * size, at + Vector2(3, 9) * size,
				at + Vector2(0, 13) * size]), col)

	func _oval(c: Vector2, rx: float, ry: float, col: Color) -> void:
		draw_colored_polygon(_ellipse(c, rx + 1.1, ry + 1.1), INK)
		draw_colored_polygon(_ellipse(c, rx, ry), col)

	func _poly_ink(pts: PackedVector2Array, col: Color) -> void:
		var closed := pts.duplicate()
		closed.append(pts[0])
		draw_colored_polygon(pts, col)
		draw_polyline(closed, INK, 1.2, true)

	static func _ellipse(c: Vector2, rx: float, ry: float) -> PackedVector2Array:
		var pts := PackedVector2Array()
		for i in 20:
			var a := TAU * i / 20.0
			pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
		return pts


## A little burst of pink hearts that float up, sway and fade.
class Hearts extends Node2D:
	const LIFE := 0.9
	var _hearts: Array[Dictionary] = []
	var _t := 0.0

	static func burst(parent: Node, at: Vector2, count: int) -> void:
		var h := KittyAttackUltimate.Hearts.new()
		h.z_index = 9
		for i in count:
			var a := randf_range(-PI, 0.0)
			h._hearts.append({"p": Vector2.ZERO, "v": Vector2.from_angle(a) * randf_range(50.0, 130.0),
					"size": randf_range(2.2, 3.6), "phase": randf() * TAU,
					"col": [Color("ff5c80"), Color("ff8fb1"), Color("e8203a")].pick_random()})
		parent.add_child(h)
		h.global_position = at

	func _process(delta: float) -> void:
		_t += delta
		for h in _hearts:
			h.v = h.v * (1.0 - 2.5 * delta) + Vector2(0, -40.0) * delta
			h.p += h.v * delta + Vector2(sin(_t * 8.0 + h.phase) * 12.0 * delta, 0)
		if _t >= LIFE:
			queue_free()
		queue_redraw()

	func _draw() -> void:
		var fade := clampf(1.0 - (_t - LIFE * 0.5) / (LIFE * 0.5), 0.0, 1.0)
		for h in _hearts:
			_heart(h.p, h.size, Color(h.col, fade))

	func _heart(at: Vector2, s: float, col: Color) -> void:
		var ink := Color(Color("1e1820"), col.a)
		var pts := PackedVector2Array()
		for i in 24:
			var a := TAU * i / 24.0
			# The classic heart curve, scaled down.
			var x := 16.0 * pow(sin(a), 3)
			var y := -(13.0 * cos(a) - 5.0 * cos(2 * a) - 2.0 * cos(3 * a) - cos(4 * a))
			pts.append(at + Vector2(x, y) * s / 16.0)
		var outline := pts.duplicate()
		outline.append(pts[0])
		draw_colored_polygon(pts, col)
		draw_polyline(outline, ink, 0.8, true)
