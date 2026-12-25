class_name Guitar
extends Weapon
## An acoustic guitar, swung overhead by the neck. Every hit strums a chord (the guitar plays C, G, Am, F in
## turn) and the target goes stiff as a board and wobbles like a plucked string while music notes fly off them
## (Fighter.strum). It cracks a little more with every hit, and the third smashes it over the target's head:
## a big launch, a crash of snapping strings, and they wear the broken body round their neck for a while
## (Fighter.guitar_collar). A thrown guitar strums too.

const WINDUP := 0.16
const STRIKE_END := 0.3
const DAMAGE := 9.0
const KNOCKBACK := 140.0       # a strum only pushes the target back a little: the wobble is the point
const LIFT := 40.0
const SMASH_DAMAGE := 16.0
const SMASH_KNOCKBACK := 470.0
const SMASH_LIFT := 170.0
const HITS := 3                # the last one smashes it
const BODY_CENTER := Vector2(0, 21)
const WOOD := Color("d0782e")
const WOOD_LIGHT := Color("f2b552")
const NECK := Color("5a3a22")
const STRING := Color("e8e4dc")
## The chord progression a guitar plays, one chord per hit (the smash gets its own crash).
const PROGRESSION := ["chord_c", "chord_g", "chord_am", "chord_f"]

var hits_left := HITS
var _chord := 0
var _cracks: Node2D


func _init() -> void:
	weapon_name = "Guitar"
	throw_damage = 9.0
	throw_knockback = 260.0
	throw_lift = 110.0
	throw_speed = 440.0
	throw_spin = 12.0
	mass = 0.9
	z_index = 3
	swing_sound = "pan_swing"
	land_sound = "guitar_thud"
	hit_word = "STRUM!"
	tip = Vector2(0, 28)


func _build() -> void:
	var neck := RectangleShape2D.new()
	neck.size = Vector2(2.5, 16)
	_add_shape(neck, Vector2(0, 5))
	var lower := CircleShape2D.new()
	lower.radius = 6.5
	_add_shape(lower, Vector2(0, 23))
	var upper := CircleShape2D.new()
	upper.radius = 5.0
	_add_shape(upper, Vector2(0, 15.5))
	# Headstock and pegs, the neck with a few frets, then the body (a figure eight) with its sound hole.
	_add_poly(rect_points(Vector2(-2, -4), Vector2(2, 0)), NECK.darkened(0.25))
	for y in [-3.0, -1.5]:
		_add_poly(rect_points(Vector2(-3, y), Vector2(-2, y + 0.8)), Color("d8d0b8"), 0, false)
		_add_poly(rect_points(Vector2(2, y), Vector2(3, y + 0.8)), Color("d8d0b8"), 0, false)
	_add_poly(rect_points(Vector2(-1.2, 0), Vector2(1.2, 13)), NECK)
	for y in [3.0, 6.0, 8.5, 10.5]:
		_add_poly(rect_points(Vector2(-1.2, y), Vector2(1.2, y + 0.4)), Color("c9ced8"), 0, false)
	_add_poly(_body_points(), WOOD, 1)
	_add_poly(circle_points(Vector2(0, 22.5), 4.2, 16), WOOD_LIGHT, 1, false)   # the sunburst's light middle
	_add_poly(circle_points(Vector2(0, 17.5), 2.0, 12), Color("2a1a12"), 1)      # sound hole
	_add_poly(rect_points(Vector2(-2.5, 25), Vector2(2.5, 26.2)), NECK.darkened(0.3), 1, false)   # bridge
	var strings := Line2D.new()
	strings.points = PackedVector2Array([Vector2(-0.5, -0.5), Vector2(-0.5, 25.5)])
	strings.width = 0.35
	strings.default_color = STRING
	strings.z_index = 2
	add_child(strings)
	var strings2 := strings.duplicate() as Line2D
	strings2.points = PackedVector2Array([Vector2(0.5, -0.5), Vector2(0.5, 25.5)])
	add_child(strings2)
	_cracks = Node2D.new()
	_cracks.z_index = 2
	_cracks.draw.connect(_paint_cracks)
	add_child(_cracks)


## The body's outline: a narrow upper bout, a waist and a wide lower bout.
static func _body_points() -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 13:   # upper bout, from the waist on the left over the top to the waist on the right
		var a := PI * 0.8 + PI * 1.4 * i / 12.0
		pts.append(Vector2(0, 15.5) + Vector2.from_angle(a) * 5.0)
	for i in 15:   # lower bout, around the bottom
		var a := -PI * 0.3 + PI * 1.6 * i / 14.0
		pts.append(Vector2(0, 23) + Vector2.from_angle(a) * 6.5)
	return pts


func attack_time() -> float:
	return 0.48


func arm_pose() -> Vector3:
	if _attack_t >= 0.0 and _attack_t < WINDUP:
		return Vector3(3.3, 0.3, 30.0)    # raised high behind the head, rock-star style
	if _attack_t >= WINDUP and _attack_t < STRIKE_END:
		return Vector3(1.0, 0.0, 55.0)    # bring it down
	return HOLD_POSE


func _attack_step() -> void:
	if _attack_t >= WINDUP and _attack_t <= STRIKE_END:
		_hit_circle(to_global(BODY_CENTER), 8.0, DAMAGE, KNOCKBACK, LIFT)
		_hit_circle(to_global(Vector2(0, 10)), 4.0, DAMAGE, KNOCKBACK, LIFT)


func grab_point() -> Vector2:
	return to_global(Vector2(0, 12))


## A strum (or, with the last hit left, the smash) instead of the usual hit.
func _try_hit(body: Node, damage: float, knockback: float, lift: float) -> void:
	if holder == null or not body.has_meta("fighter") or hits_left <= 0:
		return
	var other: Fighter = body.get_meta("fighter")
	if other == holder or not other.alive or other in _hit_this_attack or holder.spares(other) or other.dodges(holder):
		return
	_hit_this_attack.append(other)
	var dir := Vector2(holder.aim_dir().x, minf(holder.aim_dir().y, 0.0)).normalized()
	var at := (body as Node2D).global_position
	var col := holder.stats.vfx_color
	if hits_left == 1:
		if other.take_hit(SMASH_DAMAGE, dir * SMASH_KNOCKBACK + Vector2(0, -SMASH_LIFT), body, true, holder):
			_blocked(other)
			return
		_smash(other, at, col)
		return
	if other.take_hit(damage, dir * knockback + Vector2(0, -lift), body, false, holder):
		_blocked(other)
		return
	hits_left -= 1
	_strum_on(other, at, col, dir.x)
	_cracks.queue_redraw()


## A guard turns the strum into a muffled clunk of dead strings.
func _blocked(_other: Fighter) -> void:
	Audio.play_at("guitar_thud", global_position, -2.0)


func _strum_on(other: Fighter, at: Vector2, col: Color, dir_x: float) -> void:
	Audio.play_at(PROGRESSION[_chord % PROGRESSION.size()], at, 0.0, 1.0, 0.0)
	_chord += 1
	other.strum(dir_x)
	hit_landed.emit(DAMAGE / 5.0, at, col)
	Vfx.comic_word(get_parent(), at + Vector2(0, -8), ["STRUM!", "TWANGG!", "BRRANG!", "DIDDLY-DING!"].pick_random(),
			col, true)


## Over the head it goes: a crash of wood and snapping strings, splinters, and the target wears what's left.
func _smash(other: Fighter, at: Vector2, col: Color) -> void:
	var parent := get_parent()
	var head := other.face_point()
	Audio.play_at("guitar_smash", head, 1.0, 1.0, 0.03)
	hit_landed.emit(SMASH_DAMAGE / 4.0, head, col)
	Vfx.comic_word(parent, head + Vector2(0, -16), ["KRRANNNG!", "SMASH!", "ROCK ON!"].pick_random(), col, true)
	Vfx.splinters(parent, head, WOOD, 14)
	Vfx.notes(parent, head, 6)
	other.guitar_collar()
	other.daze(2.6)
	var who := holder
	if who:
		who.weapon = null
	holder = null
	hits_left = 0
	Replay.retire(self)


# --- Thrown -----------------------------------------------------------------

func _on_throw_hit(other: Fighter) -> void:
	_strum_on(other, global_position, _thrower.stats.vfx_color if _thrower else Color.WHITE, _flight_velocity.x)


func _on_throw_blocked(other: Fighter) -> void:
	_blocked(other)


# --- Cracks -----------------------------------------------------------------

## Cracks across the body, one more set for every hit it has taken.
func _paint_cracks() -> void:
	var col := Color("3a2416")
	if hits_left <= HITS - 1:
		_cracks.draw_polyline(PackedVector2Array([Vector2(-5.5, 21), Vector2(-3.5, 22), Vector2(-4, 24),
				Vector2(-1.5, 25.5)]), col, 0.6)
	if hits_left <= HITS - 2:
		_cracks.draw_polyline(PackedVector2Array([Vector2(4.5, 14), Vector2(2.5, 16), Vector2(3.5, 18),
				Vector2(1.5, 20.5), Vector2(3, 22)]), col, 0.6)
		_cracks.draw_polyline(PackedVector2Array([Vector2(5.5, 26), Vector2(3.5, 25), Vector2(3, 27)]), col, 0.6)
