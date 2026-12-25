class_name Droppie
extends Node2D
## Droppie, grandma's black cat (a red collar with a little gold bell, yellow-green eyes). She lives on Grandma's
## House: she sits on her favourite spots (the flower box, the van roof, the dormer, the top of the gable, the
## cherry tree's branch, the hedge, the gate), washes, curls up for a nap, strolls about and hops from one spot
## to another. She's not part of the fight:
##   - Anyone (or the sled) rushing up to her, or flying past, startles her: she arches her back, hisses and
##     leaps away to a high spot as far from the trouble as she can find.
##   - Walk up to her calmly and press Pick up (empty-handed) to pet her: she purrs, and you get a few HP back.
##     Then she's had enough cuddles for a while.
## Not physical: her spots are fixed lines (`perches`, set by the level), and she leaps between them on an arc.

const PET_HEAL := 6.0
const PET_COOLDOWN := 10.0        # before she lets anyone pet her again
const PET_RANGE := 30.0
const SCARE_SPEED := 220.0        # anything faster than walking (jumping, flying, sliding) near her startles her ...
const SCARE_RANGE := 42.0         # ... within this distance
const PET_SPEED := 80.0           # to pet her, stand (nearly) still next to her
const WALK_SPEED := 28.0
const ARCH_TIME := 0.65
const PURR_TIME := 1.6

const FUR := Color("1c1a22")
const FUR_LIT := Color("4a4658")  # the sheen along her back
const EYE := Color("d4e44a")
const INK := Color("0c0a10")
const COLLAR := Color("d8303a")
const BELL := Color("f2c94c")
const NOSE := Color("c87a8a")

enum State { SIT, GROOM, NAP, WALK, LEAP, ARCH, PURR }

## Her spots: [left end, right end] of a level surface she can sit on (feet y = the line's y), and whether it's
## a high, safe spot she flees to.
var perches: Array = []
var level: Level

var state := State.SIT
var dir := 1
var _t := 0.0
var _state_t := 0.0
var _until := 2.0                 # how long the current state lasts
var _perch := 0
var _walk_to := 0.0
var _leap_from := Vector2.ZERO
var _leap_to := Vector2.ZERO
var _leap_top := Vector2.ZERO
var _leap_time := 0.6
var _next_perch := 0
var _pet_cooldown := 0.0
var _blink := 0.0
var _spooked := false            # from the scare until she has calmed down on her new spot
var _threat_at := Vector2.ZERO   # where the trouble that startled her came from


func _ready() -> void:
	add_to_group("usables")
	z_index = -2


## A new round: back on the flower box, sitting.
func reset(perch: int) -> void:
	_perch = perch
	var p: Array = perches[perch]
	position = Vector2((p[0].x + p[1].x) / 2.0, p[0].y)
	_pet_cooldown = 0.0
	_spooked = false
	_enter(State.SIT, randf_range(2.0, 4.0))


func _enter(s: State, time: float) -> void:
	state = s
	_state_t = 0.0
	_until = time


func _process(delta: float) -> void:
	_t += delta
	_state_t += delta
	_pet_cooldown -= delta
	_blink -= delta
	if _blink < -randf_range(2.5, 5.0):
		_blink = 0.12
	match state:
		State.SIT, State.GROOM, State.NAP:
			if _state_t > 0.3 and _threat() != Vector2.INF:
				_startle(_threat())
			elif _state_t >= _until:
				_decide()
		State.WALK:
			if _threat() != Vector2.INF:
				_startle(_threat())
			else:
				position.x = move_toward(position.x, _walk_to, WALK_SPEED * delta)
				if is_equal_approx(position.x, _walk_to):
					_enter(State.SIT, randf_range(2.0, 5.0))
		State.LEAP:
			var k := clampf(_state_t / _leap_time, 0.0, 1.0)
			position = _leap_from.lerp(_leap_top, k).lerp(_leap_top.lerp(_leap_to, k), k)   # a quadratic arc
			if k >= 1.0:
				_perch = _next_perch
				Vfx.sparks(get_parent(), position, Color("f4f7fb"), 2, 40.0, Vector2.UP)
				_enter(State.SIT, randf_range(2.5, 5.0))
		State.ARCH:
			if _state_t >= ARCH_TIME:
				_flee()
		State.PURR:
			if _state_t >= _until:
				_enter(State.SIT, randf_range(1.5, 3.0))
	queue_redraw()


## What to do next after sitting a while: wash, nap, stroll along the spot, or hop to another one.
func _decide() -> void:
	_spooked = false
	var roll := randf()
	if state == State.SIT and roll < 0.25:
		_enter(State.GROOM, randf_range(1.5, 3.0))
	elif state == State.SIT and roll < 0.4:
		_enter(State.NAP, randf_range(4.0, 8.0))
	elif roll < 0.65:
		var p: Array = perches[_perch]
		_walk_to = randf_range(p[0].x + 4.0, p[1].x - 4.0)
		dir = 1 if _walk_to > position.x else -1
		_enter(State.WALK, 99.0)
	else:
		var choices := range(perches.size()).filter(func(i: int) -> bool:
				return i != _perch and _spot_on(i).distance_to(position) < 260.0)
		if choices.is_empty():
			_enter(State.SIT, 2.0)
		else:
			_leap(choices.pick_random())


func _spot_on(i: int) -> Vector2:
	var p: Array = perches[i]
	return Vector2(randf_range(p[0].x + 4.0, p[1].x - 4.0), p[0].y)


func _leap(i: int) -> void:
	_next_perch = i
	_leap_from = position
	_leap_to = _spot_on(i)
	var rise := 26.0 + absf(_leap_to.x - _leap_from.x) * 0.15
	_leap_top = Vector2((_leap_from.x + _leap_to.x) / 2.0, minf(_leap_from.y, _leap_to.y) - rise)
	_leap_time = clampf(_leap_from.distance_to(_leap_to) / 260.0, 0.35, 0.9)
	dir = 1 if _leap_to.x > _leap_from.x else -1
	_enter(State.LEAP, _leap_time)


## Where trouble is coming from (a fighter rushing or flying at her, the sled racing past), or INF.
func _threat() -> Vector2:
	for f: Fighter in level.fighters():
		if not is_instance_valid(f) or f.torso == null or not f.alive:
			continue
		var at := f.torso.global_position + Vector2(0, 14)
		if at.distance_to(global_position) < SCARE_RANGE and f.torso.linear_velocity.length() > SCARE_SPEED:
			return at
	for ride in get_tree().get_nodes_in_group("usables"):
		if ride is Sled and ride.global_position.distance_to(global_position) < SCARE_RANGE + 20.0 \
				and absf(ride.speed) > SCARE_SPEED * 0.5:
			return ride.global_position
	return Vector2.INF


func _startle(from: Vector2) -> void:
	dir = 1 if from.x > position.x else -1   # face the trouble, back up
	_spooked = true
	_enter(State.ARCH, ARCH_TIME)
	Vfx.comic_word(get_parent(), global_position + Vector2(0, -36), ["SSSS!", "MRAUW!", "PFFT!"].pick_random(),
			Color("d4e44a"), false)
	Audio.play_at("hiss", global_position, -8.0, 1.5)
	Audio.play_at("meow", global_position, -6.0, 0.8)
	_threat_at = from


## Off to the high spot furthest from the trouble.
func _flee() -> void:
	var best := -1
	var best_d := -1.0
	for i in perches.size():
		if i == _perch or not perches[i][2]:
			continue
		var p: Array = perches[i]
		var spot := Vector2((p[0].x + p[1].x) / 2.0, p[0].y)
		var d := spot.distance_to(_threat_at)
		if d > best_d and spot.distance_to(position) < 320.0:
			best = i
			best_d = d
	if best < 0:
		_enter(State.SIT, 1.0)
		return
	_leap(best)
	_leap_time *= 0.75   # in a hurry
	_until = _leap_time


# --- Petting (Fighter's Pick up, via the "usables" group) ------------------------------

func can_use(f: Fighter) -> bool:
	if _pet_cooldown > 0.0 or not f.alive or f.weapon != null or f.ride != null:
		return false
	if not state in [State.SIT, State.GROOM, State.NAP, State.WALK]:
		return false
	var at := f.torso.global_position + Vector2(0, 14)
	return absf(at.x - global_position.x) < PET_RANGE and absf(at.y - global_position.y) < PET_RANGE \
			and f.torso.linear_velocity.length() < PET_SPEED


func use(f: Fighter) -> void:
	_pet_cooldown = PET_COOLDOWN
	_spooked = false
	dir = 1 if f.torso.global_position.x > position.x else -1
	_enter(State.PURR, PURR_TIME)
	var healed := f.heal(PET_HEAL)
	KittyAttackUltimate.Hearts.burst(get_parent(), global_position + Vector2(0, -16), 6)
	Vfx.comic_word(get_parent(), global_position + Vector2(0, -30), "Droppie! prrr..." if healed > 0.0 else "prrr...",
			Color("ffc2d4"), false)
	Audio.play_at("meow", global_position, -6.0, 1.1)


# --- Drawing (side on, facing +x, flipped with `dir`; the origin is between her feet) ---------------------------

func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(dir, 1))
	match state:
		State.WALK:
			_draw_walking(sin(_t * 9.0))
		State.LEAP:
			var k := _state_t / maxf(_leap_time, 0.01)
			if _spooked:
				_draw_fleeing()
			elif k < 0.15 or k > 0.85:
				_draw_walking(0.0)   # crouched to spring / landing
			else:
				_draw_leaping()
		State.ARCH:
			_draw_arched()
		State.NAP:
			_draw_napping()
		_:
			_draw_sitting()
	draw_set_transform(Vector2.ZERO)


func _ell(c: Vector2, rx: float, ry: float, col: Color, outline := true) -> void:
	var pts := PackedVector2Array()
	for i in 18:
		var a := TAU * i / 18.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	if outline:
		var ring := PackedVector2Array()
		for p in pts:
			ring.append(c + (p - c) * Vector2((rx + 0.9) / rx, (ry + 0.9) / ry))
		draw_colored_polygon(ring, INK)
	draw_colored_polygon(pts, col)


## The head, looking forward (`down` tilts it, `eyes_shut` for a nap or a purr, `hiss` opens the mouth).
func _draw_head(at: Vector2, down := 0.0, eyes_shut := false, hiss := false) -> void:
	var tilt := Vector2(0, down)
	for ear in [[Vector2(-2.6, -2.2), Vector2(-1.8, -7.0), Vector2(0.4, -3.4)],
			[Vector2(0.6, -3.4), Vector2(2.6, -6.6), Vector2(3.2, -1.8)]]:
		var tri := PackedVector2Array([at + ear[0] + tilt, at + ear[1] + tilt, at + ear[2] + tilt])
		draw_colored_polygon(tri, FUR)
		draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2]]), INK, 1.0)
	draw_line(at + Vector2(-1.4, -3.4) + tilt, at + Vector2(-1.4, -5.4) + tilt, Color(NOSE, 0.6), 1.0)   # pink inside an ear
	_ell(at + tilt, 4.0, 3.6, FUR)
	_ell(at + Vector2(3.4, 1.0) + tilt, 2.0, 1.6, FUR, false)   # the muzzle
	draw_rect(Rect2(at + Vector2(5.0, 0.2) + tilt, Vector2(1, 1)), NOSE)
	var eye := at + Vector2(1.8, -0.8) + tilt
	if eyes_shut or _blink > 0.0:
		draw_line(eye + Vector2(-1.2, 0.3), eye + Vector2(1.2, 0.3), EYE.darkened(0.3), 1.0)
	else:
		draw_colored_polygon(PackedVector2Array([eye + Vector2(-1.4, 0), eye + Vector2(0, -1.1), eye + Vector2(1.4, 0),
				eye + Vector2(0, 1.1)]), EYE)
		draw_line(eye + Vector2(0.2, -0.9), eye + Vector2(0.2, 0.9), INK, 0.8)   # the slit pupil
	if hiss:
		draw_colored_polygon(PackedVector2Array([at + Vector2(3.0, 2.0), at + Vector2(5.6, 1.6), at + Vector2(4.4, 3.8)]),
				Color("8a2a3a"))
		draw_line(at + Vector2(4.6, 1.6), at + Vector2(4.6, 2.6), Color.WHITE, 0.6)   # a fang
	for k in 2:   # whiskers
		draw_line(at + Vector2(4.4, 1.2 + k) + tilt, at + Vector2(9.0, 0.2 + k * 2.0) + tilt, Color(1, 1, 1, 0.45), 0.6)


func _draw_collar(at: Vector2) -> void:
	draw_line(at + Vector2(-2.4, -0.6), at + Vector2(2.4, 0.6), COLLAR, 1.5)
	var swing := sin(_t * 3.0) * 0.4
	draw_circle(at + Vector2(1.8 + swing, 1.8), 1.2, INK)
	draw_circle(at + Vector2(1.8 + swing, 1.8), 0.8, BELL)


## Sitting up, tail curled round her feet; washing a paw (GROOM), or purring with her eyes shut.
func _draw_sitting() -> void:
	var swish := sin(_t * 2.2) * 1.5 if state != State.PURR else sin(_t * 6.0) * 0.6
	draw_polyline(PackedVector2Array([Vector2(-5, -1.5), Vector2(-3, 0), Vector2(2, 0.2), Vector2(6, -1.0),
			Vector2(8, -3.0 + swish)]), INK, 3.2, true)
	draw_polyline(PackedVector2Array([Vector2(-5, -1.5), Vector2(-3, 0), Vector2(2, 0.2), Vector2(6, -1.0),
			Vector2(8, -3.0 + swish)]), FUR, 1.8, true)
	_ell(Vector2(-1.5, -5.5), 5.0, 5.5, FUR)                 # the haunch
	draw_arc(Vector2(-1.5, -5.5), 4.0, PI * 1.15, PI * 1.6, 6, FUR_LIT, 1.0)
	_ell(Vector2(2.0, -7.0), 3.2, 5.0, FUR)                  # the chest
	var purr := sin(_t * 30.0) * 0.3 if state == State.PURR else 0.0
	if state == State.GROOM:
		var lick := sin(_t * 8.0)
		draw_line(Vector2(3.0, -4.0), Vector2(5.0, -10.0 + lick), INK, 2.6)   # a paw raised to the mouth
		draw_line(Vector2(3.0, -4.0), Vector2(5.0, -10.0 + lick), FUR, 1.4)
		draw_line(Vector2(2.2, -4.0), Vector2(2.2, 0), FUR, 1.8)
		_draw_head(Vector2(4.0, -13.5), 1.6, true)
	else:
		for x in [1.6, 3.4]:   # the front legs
			draw_line(Vector2(x, -5.0), Vector2(x, 0), INK, 2.6)
			draw_line(Vector2(x, -5.0), Vector2(x, -0.4), FUR, 1.4)
		if _spooked:   # safe up here, but still wide-eyed
			_draw_scared_head(Vector2(3.2, -14.0), false)
		else:
			_draw_head(Vector2(3.2 + purr, -14.0), 0.0, state == State.PURR)
	_draw_collar(Vector2(3.0, -10.2))


## Curled up in a ball, nose under the tail, breathing slowly. A little "z" now and then.
func _draw_napping() -> void:
	var breathe := sin(_t * 2.0) * 0.4
	_ell(Vector2(0, -3.2), 6.5, 3.4 + breathe, FUR)
	draw_arc(Vector2(0, -3.2), 5.0, PI * 1.1, PI * 1.8, 6, FUR_LIT, 1.0)
	_draw_head(Vector2(4.5, -4.0), 1.0, true)
	draw_polyline(PackedVector2Array([Vector2(-6, -2), Vector2(-3, 0), Vector2(3, 0.2), Vector2(7, -1.5)]), FUR, 1.8, true)
	var z := fmod(_t, 2.4)
	if z < 1.6:
		var at := Vector2(5 + z * 3.0, -10 - z * 6.0)
		var c := Color(1, 1, 1, 0.8 * (1.0 - z / 1.6))
		draw_polyline(PackedVector2Array([at, at + Vector2(3, 0), at + Vector2(0, 3), at + Vector2(3, 3)]), c, 0.8)


## On four legs, tail up with a curl at the tip; `step` swings the legs.
func _draw_walking(step: float) -> void:
	var low := 0.0 if state == State.WALK else 2.0   # crouched (springing or landing)
	draw_polyline(PackedVector2Array([Vector2(-6, -8 + low), Vector2(-9, -12), Vector2(-9.5, -16), Vector2(-8, -17.5)]),
			INK, 3.0, true)
	draw_polyline(PackedVector2Array([Vector2(-6, -8 + low), Vector2(-9, -12), Vector2(-9.5, -16), Vector2(-8, -17.5)]),
			FUR, 1.6, true)
	for leg in [[-4.0, step], [4.0, -step]]:   # far legs, then near legs (a little ahead)
		for k in 2:
			var hip := Vector2(leg[0] + k * 1.0, -6 + low)
			var foot := Vector2(leg[0] + k * 1.0 + leg[1] * 2.0 * (1 if k == 0 else -1), 0)
			draw_line(hip, foot, INK, 2.4)
			draw_line(hip, foot, FUR if k else FUR.lightened(0.04), 1.3)
	_ell(Vector2(0, -7.5 + low), 6.5, 3.4, FUR)
	draw_line(Vector2(-4, -10.6 + low), Vector2(3, -10.6 + low), FUR_LIT, 1.0)
	_draw_head(Vector2(7.0, -11.0 + low))
	_draw_collar(Vector2(5.0, -8.5 + low))


## Mid-leap: stretched long, front paws reaching, back legs kicked out, tail streaming behind.
func _draw_leaping() -> void:
	draw_line(Vector2(-7, -7), Vector2(-14, -9), INK, 3.0)
	draw_line(Vector2(-7, -7), Vector2(-14, -9), FUR, 1.6)
	draw_line(Vector2(-4, -6), Vector2(-9, -2), INK, 2.4)   # back legs
	draw_line(Vector2(-4, -6), Vector2(-9, -2), FUR, 1.3)
	draw_line(Vector2(5, -7), Vector2(11, -6), INK, 2.4)    # front paws
	draw_line(Vector2(5, -7), Vector2(11, -6), FUR, 1.3)
	_ell(Vector2(0, -7), 7.5, 3.0, FUR)
	draw_line(Vector2(-5, -9.6), Vector2(4, -9.6), FUR_LIT, 1.0)
	_draw_head(Vector2(8.0, -10.0))


# --- Scared: everything puffed up, on a silhouette of its own ---

## A smooth curve through `path`.
func _smooth(path: Array[Vector3]) -> Array[Vector3]:
	var pts: Array[Vector3] = []
	for i in path.size() - 1:
		var before := path[maxi(i - 1, 0)]
		var after := path[mini(i + 2, path.size() - 1)]
		for k in 6:
			pts.append(path[i].cubic_interpolate(path[i + 1], before, after, k / 6.0))
	pts.append(path[-1])
	return pts


## A furry tube through `path` (a smooth curve; each point's z is the radius there). `spike` is how far the fur
## stands on end, on the sides in `sides` (-1 = left of the direction of travel, which is up for a tube going +x).
## Draw all of a pose's tubes with `ink` first and then without, so together they get one clean outline.
func _tube(path: Array[Vector3], ink: bool, spike := 0.0, sides: Array = [-1.0], col := FUR) -> void:
	var pts := _smooth(path)
	var grow := 0.9 if ink else 0.0
	var c := INK if ink else col
	for i in pts.size():
		var p := Vector2(pts[i].x, pts[i].y)
		draw_circle(p, pts[i].z + grow, c)
		if spike <= 0.0 or i % 2 == 1:
			continue
		var from := pts[maxi(i - 1, 0)]
		var to := pts[mini(i + 1, pts.size() - 1)]
		var along := Vector2(to.x - from.x, to.y - from.y).normalized()
		for side: float in sides:
			var out := along.orthogonal() * -side
			var tuft := spike * (1.0 if i % 4 == 0 else 0.6) + sin(_t * 47.0 + i * 2.1) * 0.25
			var root := p + out * (pts[i].z - 0.5)
			draw_colored_polygon(PackedVector2Array([root - along * (1.1 + grow), root + along * (1.1 + grow),
					root + out * (tuft + 0.5 + grow * 1.6) - along * 0.5]), c)


## Terrified: ears flat, eyes like saucers with huge pupils, whiskers bristling; `hiss` bares her fangs.
func _draw_scared_head(at: Vector2, hiss: bool) -> void:
	for ink: bool in [true, false]:
		var g := 0.9 if ink else 0.0
		var c := INK if ink else FUR
		for ear in [[Vector2(-3.6, -0.6), Vector2(-7.8, -4.6), Vector2(-0.8, -3.8)],
				[Vector2(0.8, -3.8), Vector2(3.0, -7.0), Vector2(3.8, -2.4)]]:
			var mid: Vector2 = (ear[0] + ear[1] + ear[2]) / 3.0
			var tri := PackedVector2Array()
			for p: Vector2 in ear:
				tri.append(at + p + (p - mid).normalized() * g * 1.4)
			draw_colored_polygon(tri, c)
		for k in 3:   # the ruff on her cheek
			var root := at + Vector2(-2.6 + k * 1.3, 2.0 + k * 0.6)
			draw_colored_polygon(PackedVector2Array([root + Vector2(-0.6 - g, -1.6), root + Vector2(1.4 + g, 0.0),
					root + Vector2(-2.2 + k * 0.6, 2.4) + Vector2(-g, g)]), c)
		_ell(at, 4.6 + g, 4.1 + g, c, false)
		_ell(at + Vector2(3.4, 1.3), 2.3 + g, 1.8 + g, c, false)   # the muzzle
	draw_colored_polygon(PackedVector2Array([at + Vector2(-3.6, -2.0), at + Vector2(-6.4, -4.0), at + Vector2(-2.0, -3.4)]),
			Color(NOSE, 0.65))
	draw_arc(at, 3.7, PI * 1.2, PI * 1.6, 8, FUR_LIT, 0.8)
	if hiss:
		_ell(at + Vector2(3.8, 3.5), 1.9, 2.3, Color("7a1f30"))
		_ell(at + Vector2(3.6, 4.7), 1.2, 0.8, Color("e8788a"), false)   # the tongue
		for x: float in [2.6, 4.6]:   # fangs
			draw_colored_polygon(PackedVector2Array([at + Vector2(x - 0.5, 1.7), at + Vector2(x + 0.6, 1.7),
					at + Vector2(x + 0.1, 3.6)]), Color.WHITE)
	draw_colored_polygon(PackedVector2Array([at + Vector2(4.5, -0.1), at + Vector2(6.1, -0.1), at + Vector2(5.3, 0.9)]), NOSE)
	var jitter := Vector2(sin(_t * 41.0), cos(_t * 37.0)) * 0.15
	for eye in [[Vector2(0.2, -1.1), 2.0], [Vector2(4.1, -1.3), 1.6]]:
		var e: Vector2 = at + eye[0]
		draw_circle(e, eye[1] + 0.5, INK)
		draw_circle(e, eye[1], EYE)
		draw_circle(e + Vector2(0.2, 0) + jitter, eye[1] * 0.62, INK)
		draw_circle(e + Vector2(-0.4, -0.6), 0.4, Color.WHITE)
	for k in 3:
		var from := at + Vector2(3.6, 1.2 + k * 0.5)
		draw_line(from, from + Vector2(6.0, -2.6 + k * 2.0 + jitter.y * 2.0), Color(1, 1, 1, 0.6), 0.5)


## Startled: she shoots up off the ground, then stands on tiptoe with her back in a high arch, all her fur on end
## and her tail a bottle brush, trembling and hissing.
func _draw_arched() -> void:
	var up := sin(clampf(_state_t / 0.2, 0.0, 1.0) * PI)
	var puff := clampf(_state_t / 0.1, 0.0, 1.0)
	var shake := sin(_t * 55.0) * 0.35
	draw_set_transform(Vector2(shake, -7.0 * up), 0.0, Vector2(dir * (1.0 - 0.14 * up), 1.0 + 0.16 * up))
	var h := 4.0 * puff   # the arch rises as she puffs up
	var sway := sin(_t * 18.0) * 0.8
	var tail: Array[Vector3] = [Vector3(-6.5, -10, 1.4), Vector3(-11, -13, 2.0), Vector3(-12 + sway * 0.4, -20, 2.7),
			Vector3(-9.5 + sway, -26, 1.9), Vector3(-10.5 + sway * 1.4, -29, 0.7)]
	var back: Array[Vector3] = [Vector3(-6, -8.5, 3.2), Vector3(-4, -11.5 - h * 0.7, 3.5), Vector3(0, -12.5 - h, 3.4),
			Vector3(4, -11.5 - h * 0.6, 3.2), Vector3(7, -10.5, 2.5)]
	for ink: bool in [true, false]:
		for x: float in [-3.6, 4.6]:   # the far legs, a shade lighter
			_tube([Vector3(x * 0.9, -9, 1.7), Vector3(x, -4, 1.1), Vector3(x + 0.6, -0.9, 0.9)], ink, 0.0, [], FUR.lightened(0.07))
		_tube(tail, ink, 2.6 * puff, [-1.0, 1.0])
		_tube(back, ink, 2.8 * puff)
		for x: float in [-6.8, 7.4]:   # the near legs, braced wide
			_tube([Vector3(x * 0.8, -9, 2.1), Vector3(x, -4, 1.2), Vector3(x + 0.7, -0.9, 1.1)], ink)
	var sheen := PackedVector2Array()
	for p in _smooth(back):
		sheen.append(Vector2(p.x, p.y - p.z + 1.3))
	draw_polyline(sheen, FUR_LIT, 1.0)
	for x: float in [-6.1, 8.1]:   # claws out
		for k in 3:
			draw_line(Vector2(x + k * 0.7, -0.7), Vector2(x + 0.4 + k * 0.7, 0.3), Color("e8e4f0"), 0.4)
	_draw_scared_head(Vector2(10.0, -13.5), true)
	_draw_collar(Vector2(7.6, -7.9))
	var fright := 1.0 - _state_t / 0.4
	if fright > 0.0:   # a jolt of surprise over her head
		for a: float in [-0.7, 0.0, 0.7]:
			var ray := Vector2(sin(a), -cos(a))
			draw_line(Vector2(10, -13) + ray * (10.5 - fright), Vector2(10, -13) + ray * (15.0 - 2.5 * fright),
					Color(1.0, 0.95, 0.6, fright), 1.2)


## Running for it: stretched flat out along the arc, tail still a bottle brush, eyes wide.
func _draw_fleeing() -> void:
	var k := clampf(_state_t / maxf(_leap_time, 0.01), 0.0, 1.0)
	draw_set_transform(Vector2(0, -3), dir * lerpf(-0.45, 0.4, k), Vector2(dir, 1))
	var flap := sin(_t * 26.0) * 1.2
	for i in 3:   # speed lines
		draw_line(Vector2(-17 - i * 2, -11 + i * 4), Vector2(-25 - i * 3, -11 + i * 4), Color(1, 1, 1, 0.4 * (1.0 - k)), 0.8)
	for ink: bool in [true, false]:
		_tube([Vector3(-7, -7.5, 1.3), Vector3(-12, -9 + flap * 0.5, 2.3), Vector3(-17, -8 + flap, 2.0),
				Vector3(-20, -9 + flap * 1.5, 0.7)], ink, 2.2, [-1.0, 1.0])
		_tube([Vector3(-5, -6, 1.9), Vector3(-9, -3.5, 1.2), Vector3(-12.5, -2.5 - flap * 0.4, 0.9)], ink)
		_tube([Vector3(5, -6, 1.7), Vector3(10, -4.5, 1.1), Vector3(13.5, -5 + flap * 0.4, 0.9)], ink)
		_tube([Vector3(-6, -7.5, 2.9), Vector3(0, -8.2, 2.9), Vector3(6, -8.5, 2.5)], ink, 1.7)
	draw_line(Vector2(-5, -9.6), Vector2(4, -10.2), FUR_LIT, 0.9)
	_draw_scared_head(Vector2(9.5, -11.5), false)
	_draw_collar(Vector2(6.8, -6.3))
