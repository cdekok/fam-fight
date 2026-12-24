class_name Playground
extends Level
## De speeltuin: a Dutch neighbourhood playground on a sunny summer day (from the photos). Rows of brick terraced
## houses with dark tiled roofs and solar panels behind tall hedges, a church spire over the trees, a tall poplar,
## white lamp posts (one with party balloons tied to it), a bench and a green bin, a paved path with the white
## lines of a traffic-training track, bark under the swings and a red rubber floor under the climbing wall.
##   The zipline (see Zipline): from the blue tower on the left a cable runs down across the whole playground to an
##   end post on the right. Grab the handle and whizz down it; kick whoever is in the way or let go into a
##   Superman punch.
##   The swings (see PlaySwing): sit on one and pump it high, then jump off it flying, kick, or Superman punch. A
##   punched empty swing comes back to bonk you.
##   The draaischijf: the big blue-and-yellow spinning disc. Stand on it and it carries you round; punch or kick
##   its rim to spin it faster. Spun hard it gets dizzying, and then it flings off whoever is standing on it.
##   The climbing wall (see ClimbingWall): climb up the holds to its frame's top bar, mule-kick whoever chases you
##   up, or push off it into a Superman punch.
## Off either end of the playground is a ring-out.

const GROUND_Y := 110.0
const GROUND := Rect2(-524, 110, 1048, 100)

const ZIP_TOP := Vector2(-436, -56)
const ZIP_BOTTOM := Vector2(340, 26)
const TOWER_DECK := Rect2(-474, 24, 66, 6)
const TOWER_STEP := Rect2(-402, 68, 28, 5)
const END_POST_X := 350.0

const SWING_BAR := Rect2(-328, -6, 136, 5)
const SWING_PIVOTS := [Vector2(-292, -1), Vector2(-228, -1)]
const SWING_LENGTH := 68.0

const WHEEL_X := -40.0
const WHEEL_R := 58.0
const WHEEL_TOP := 88.0
const WHEEL_SPIN_START := 0.9      # rad/s at the start of a round
const WHEEL_MAX_SPIN := 9.0
const WHEEL_FRICTION := 0.1        # share of the spin lost per second
const WHEEL_PUNCH_SPIN := 1.1      # rad/s a punch on the rim adds (a kick: x1.7)
const WHEEL_SURFACE := 0.32        # px/s the floor moves per rad/s and px of radius (it carries you round)
const WHEEL_DIZZY_SPIN := 2.8      # faster than this, standing on it makes you dizzy ...
const WHEEL_FLING_SPIN := 4.0      # ... and faster than this it flings you off after a moment
const WHEEL_FLING_TIME := 0.7

const BENCH := Rect2(134, 92, 46, 4)
const LAMP_X := -150.0
const WALL_LOW := Vector2(394, 84)  # the climbing wall: the climber's torso path
const WALL_HIGH := Vector2(412, 2)
const WALL_BAR := Rect2(404, -20, 62, 5)

const SKY_TOP := Color("3f86d8")
const SKY_MID := Color("78b2ec")
const SKY_LOW := Color("c8e2f6")
const GRASS := Color("5fa040")
const GRASS_DARK := Color("4a8432")
const GRASS_LIT := Color("7cbc52")
const PAVING := Color("b0aaa2")
const PAVING_DARK := Color("8e8880")
const BARK_CHIPS := Color("8a6448")
const RUBBER_RED := Color("c06450")
const BLUE := Color("2a4cc0")
const BLUE_DARK := Color("1c3488")
const BLUE_LIT := Color("4a72e0")
const YELLOW := Color("f2d22a")
const YELLOW_DARK := Color("c8a818")
const GALV := Color("a8b0b8")
const GALV_DARK := Color("6a7078")
const WOOD_PALE := Color("d8b88a")
const BRICK := Color("9a5a42")
const BRICK_LIGHT := Color("c4a888")
const ROOF := Color("4a4a50")
const HEDGE := Color("3e7a34")
const INK := Color("1e1820")

var _t := 0.0
var _zip: Zipline
var _swings: Array[PlaySwing] = []
var _wall: ClimbingWall
var _wheel: StaticBody2D
var _wheel_art: Node2D
var _wheel_angle := 0.0
var _wheel_spin := WHEEL_SPIN_START
var _wheel_spinner: Fighter = null   # who spun it last (gets the credit for a fling)
var _on_wheel := {}                  # Fighter -> seconds standing on it while it's spinning hard
var _live_art: Array[Node2D] = []


## What punches, kicks and thrown things touch on the disc's rim: they spin it.
class WheelRim extends StaticBody2D:
	var playground: Playground

	func struck(by: Fighter, dir: Vector2, move: Dictionary) -> void:
		playground.spin_wheel(by, dir.x, WHEEL_PUNCH_SPIN * (1.7 if float(move.get("damage", 1.0)) > 1.0 else 1.0))

	func damage(amount: float, dir: Vector2, by: Node = null) -> void:
		playground.spin_wheel(by as Fighter, dir.x, clampf(amount * 0.15, 0.5, 3.0))


func build() -> void:
	spawns = [Vector2(-150, 60), Vector2(200, 60), Vector2(-446, -10), Vector2(270, 60)]
	drop_range = Vector2(-440, 470)
	light_dir = Vector2(-0.5, -0.86)   # the summer sun high on the left
	rim_color = Color(1.0, 0.97, 0.86)
	rim_strength = 0.4
	ambient = Color(1.0, 1.0, 0.98)
	_build_backdrop()
	var sun := SunLight.new()
	sun.origin = Vector2(-580, -430)
	sun.direction = Vector2(0.55, 1.0)
	sun.color = Color(1.0, 0.97, 0.83)
	sun.strength = 0.07
	sun.shafts = 5
	add_child(sun)
	add_art(_draw_hedges, -9)
	add_art(_draw_park, -8)
	_live_art.append(add_art(_draw_fronds, -8))
	add_art(_draw_tower, -6)
	add_art(_draw_swing_frame, -6)
	add_art(_draw_end_post, -6)
	add_art(_draw_climbing_frame, -6)
	add_art(_draw_bench, -5)
	add_platform(GROUND, _paint_ground)
	add_platform(TOWER_DECK, _paint_steel_deck, -4, true)
	add_platform(TOWER_STEP, _paint_steel_deck, -4, true)
	add_platform(SWING_BAR, _paint_swing_bar, -4, true)
	add_platform(WALL_BAR, _paint_wall_bar, -4, true)
	add_platform(BENCH, func(_ci, _r: Rect2) -> void: pass, -4, true)
	_build_wheel()
	add_art(_draw_climbing_wall, -5)
	# (keep the spawn points clear: a fighter dropped onto a prop's edge gets flung off it)
	add_destructible(Destructible.Kind.BIN, Vector2(234, GROUND_Y))
	add_destructible(Destructible.Kind.SCHOOLBAG, Vector2(66, GROUND_Y))
	add_destructible(Destructible.Kind.CONE, Vector2(272, GROUND_Y))
	add_destructible(Destructible.Kind.CONE, Vector2(318, GROUND_Y))
	add_destructible(Destructible.Kind.CRATE, Vector2(-500, GROUND_Y))   # the toy box by the tower
	_zip = Zipline.new()
	_zip.level = self
	_zip.setup(ZIP_TOP, ZIP_BOTTOM)
	add_child(_zip)
	for i in SWING_PIVOTS.size():
		var swing := PlaySwing.new()
		swing.level = self
		swing.pivot = SWING_PIVOTS[i]
		swing.length = SWING_LENGTH
		add_child(swing)
		swing.reset(0.25 if i == 0 else -0.15)
		_swings.append(swing)
	_wall = ClimbingWall.new()
	_wall.level = self
	_wall.low = WALL_LOW
	_wall.high = WALL_HIGH
	_wall.side = 1
	add_child(_wall)
	_live_art.append(add_art(_draw_balloons, -7))


func reset_round() -> void:
	super.reset_round()
	_zip.reset()
	for i in _swings.size():
		_swings[i].reset(0.25 if i == 0 else -0.15)
	_wall.reset()
	_wheel_spin = WHEEL_SPIN_START
	_wheel_spinner = null
	_on_wheel.clear()


func _process(delta: float) -> void:
	_t += delta
	_wheel_art.queue_redraw()
	redraw_ambient(_live_art)


func _physics_process(delta: float) -> void:
	_update_wheel(delta)


# --- The draaischijf ------------------------------------------------------------------

func _build_wheel() -> void:
	_wheel = add_platform(Rect2(WHEEL_X - WHEEL_R, WHEEL_TOP, WHEEL_R * 2.0, 6), func(_ci, _r: Rect2) -> void: pass,
			-4, true)
	_wheel_art = add_art(_paint_wheel, -3)
	var rim := WheelRim.new()
	rim.playground = self
	rim.collision_layer = Destructible.PROP_LAYER
	rim.collision_mask = 0
	for side: float in [-1.0, 1.0]:   # the two ends of the disc, where you can reach the rim
		var shape := CollisionShape2D.new()
		var box := RectangleShape2D.new()
		box.size = Vector2(22, 18)
		shape.shape = box
		shape.position = Vector2(WHEEL_X + side * (WHEEL_R - 6.0), WHEEL_TOP + 4.0)
		rim.add_child(shape)
	add_child(rim)


## A hit on the rim spins the disc that way (as seen from the front, its near edge moves along the hit).
func spin_wheel(by: Fighter, dir_x: float, amount: float) -> void:
	if absf(dir_x) < 0.05:
		return
	_wheel_spin = clampf(_wheel_spin + signf(dir_x) * amount, -WHEEL_MAX_SPIN, WHEEL_MAX_SPIN)
	if by:
		_wheel_spinner = by
	Audio.play_at("clunk", Vector2(WHEEL_X, WHEEL_TOP), -6.0, 0.8)
	Vfx.sparks(self, Vector2(WHEEL_X + signf(dir_x) * -WHEEL_R, WHEEL_TOP + 2.0), YELLOW, 3, 80.0, Vector2(signf(dir_x), -0.5))


func _wheel_surface() -> float:
	return _wheel_spin * WHEEL_R * WHEEL_SURFACE


func _update_wheel(delta: float) -> void:
	_wheel_spin -= _wheel_spin * WHEEL_FRICTION * delta
	_wheel_angle = wrapf(_wheel_angle + _wheel_spin * delta, 0.0, TAU)
	var surface := _wheel_surface()
	_wheel.set_meta("conveyor", surface)               # standing fighters are carried along (Fighter.floor_speed)
	_wheel.constant_linear_velocity = Vector2(surface, 0)   # ragdolls and weapons by friction
	var spin := absf(_wheel_spin)
	for f: Fighter in fighters():
		if not is_instance_valid(f) or f.torso == null or not f.alive:
			continue
		var on := f.grounded and f.ground_body == _wheel and f.ride == null
		if not on or spin < WHEEL_DIZZY_SPIN:
			_on_wheel.erase(f)
			continue
		_on_wheel[f] = float(_on_wheel.get(f, 0.0)) + delta
		f.daze(0.4)
		# Spinning hard, it flings you off after a moment, or as soon as it has carried you to its edge.
		var at_edge := (f.torso.global_position.x - WHEEL_X) * signf(_wheel_spin) > WHEEL_R - 18.0
		if spin >= WHEEL_FLING_SPIN and (_on_wheel[f] > WHEEL_FLING_TIME or at_edge):
			_on_wheel.erase(f)
			_fling(f)


## Spun right off the disc, dizzy.
func _fling(f: Fighter) -> void:
	var side := signf(_wheel_spin)
	var power := absf(_wheel_spin) / WHEEL_MAX_SPIN
	var by: Fighter = _wheel_spinner if is_instance_valid(_wheel_spinner) and _wheel_spinner != f else null
	if by and by.spares(f):
		by = null   # a teammate at the wheel doesn't make it any less of a disc
	var knock := Vector2(side * (260.0 + 320.0 * power), -260.0 - 120.0 * power)
	if f.take_hit(3.0, knock, f.torso, true, by, Fighter.Guard.NONE):
		return
	f.daze(1.4)
	Vfx.comic_word(self, f.torso.global_position + Vector2(0, -26), ["WHEEE!", "DUIZELIG!", "WOEHOE!"].pick_random(),
			YELLOW, true)
	Audio.play_at("whoosh_big", f.torso.global_position, -2.0, 0.8)
	impact(1.5, f.torso.global_position, YELLOW)


## The disc seen from a little above: a squashed ellipse, blue with two yellow swirls turning with it, a thick
## steel rim and the short post under it.
func _paint_wheel(ci) -> void:
	var c := Vector2(WHEEL_X, WHEEL_TOP + 2.0)
	var rx := WHEEL_R
	var ry := 9.0
	# The shadow on the grass and the post.
	ci.draw_colored_polygon(_ellipse(Vector2(WHEEL_X + 4, GROUND_Y + 1), rx * 0.8, 3.0), Color(0.1, 0.2, 0.1, 0.3))
	SuburbArt.box(ci, Rect2(WHEEL_X - 4, c.y + 4, 8, GROUND_Y - c.y - 3), Color("3a3a40"))
	ci.draw_rect(Rect2(WHEEL_X - 3, c.y + 5, 2, GROUND_Y - c.y - 5), Color("5a5a62"))
	# The rim: the edge of the disc seen below the top.
	var rim := _ellipse(c + Vector2(0, 3), rx, ry)
	ci.draw_colored_polygon(rim, Color("c8ccd2"))
	ci.draw_polyline(_closed(rim), INK, 1.0)
	var top := _ellipse(c, rx, ry)
	ci.draw_colored_polygon(top, BLUE)
	# Two yellow swirls: each a curved wedge from the middle out to the rim, turning with the disc.
	for k in 2:
		var a0 := -_wheel_angle + k * PI
		var pts := PackedVector2Array()
		for i in 9:   # out along the leading curve
			var r := 0.12 + 0.88 * i / 8.0
			pts.append(_on_disc(c, rx, ry, r, a0 + r * 1.3))
		for i in 7:   # round the rim
			pts.append(_on_disc(c, rx, ry, 1.0, a0 + 1.3 + i / 6.0 * 1.15))
		for i in 9:   # back in along the trailing curve
			var r := 1.0 - 0.88 * i / 8.0
			pts.append(_on_disc(c, rx, ry, r, a0 + 2.45 - (1.0 - r) * 1.6))
		ci.draw_colored_polygon(pts, YELLOW)
	ci.draw_colored_polygon(_ellipse(c, rx * 0.14, ry * 0.14), YELLOW)
	# A shine on the far half, and the outline.
	var shine := PackedVector2Array()
	for i in 9:
		shine.append(_on_disc(c, rx * 0.82, ry * 0.7, 1.0, PI + 0.5 + i / 8.0 * 1.4))
	ci.draw_polyline(shine, Color(1, 1, 1, 0.35), 1.0)
	ci.draw_polyline(_closed(top), INK, 1.0)
	# Spin lines when it's going fast.
	var spin := absf(_wheel_spin)
	if spin > 2.5:
		var a := clampf((spin - 2.5) / 5.0, 0.0, 1.0)
		for k in 3:
			var start := -_wheel_angle * 1.0 + k * TAU / 3.0
			var arc := PackedVector2Array()
			for i in 6:
				arc.append(_on_disc(c + Vector2(0, -1), rx + 4.0, ry + 3.0, 1.0, start + i * 0.12 * signf(_wheel_spin)))
			ci.draw_polyline(arc, Color(1, 1, 1, 0.6 * a), 1.0)


func _on_disc(c: Vector2, rx: float, ry: float, r: float, a: float) -> Vector2:
	return c + Vector2(cos(a) * rx, sin(a) * ry) * r


func _ellipse(c: Vector2, rx: float, ry: float, n := 32) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * i / n
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return pts


func _closed(pts: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array(pts)
	out.append(pts[0])
	return out


# --- Backdrop -----------------------------------------------------------------------

func _build_backdrop() -> void:
	_layer(0.0, -30, _draw_sky)
	_layer(0.15, -29, _draw_far_town, SuburbArt.haze_material(Color("cfe2f2"), 0.5, 0.25, -60.0, 100.0, 0.3))
	_layer(0.4, -28, _draw_terraces, SuburbArt.haze_material(Color("cfe2f2"), 0.25, 0.08, -60.0, 100.0, 0.2))
	_layer(0.7, -27, _draw_street)


func _layer(scroll: float, z: int, painter: Callable, mat: Material = null) -> Node2D:
	var layer := Parallax2D.new()
	layer.scroll_scale = Vector2(scroll, scroll)
	layer.z_index = z
	add_child(layer)
	var canvas := Node2D.new()
	canvas.material = mat
	BakedArt.connect_painter(canvas, painter)
	layer.add_child(canvas)
	return canvas


## A bright summer sky: deep blue overhead, paler at the horizon, the sun high on the left, fat cumulus and a few
## wisps.
func _draw_sky(ci) -> void:
	SuburbArt.sky(ci, SKY_TOP, SKY_MID, SKY_LOW, 90.0)
	SuburbArt.glow(ci, Vector2(-330, -230), 200, Color(1.0, 0.98, 0.85, 0.55), 12)
	ci.draw_circle(Vector2(-330, -230), 14, Color(1.0, 1.0, 0.94))
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	for i in 9:   # fat ones up high, spread evenly so there are always some in view
		var at := Vector2(-1100.0 + i * 270.0 + rng.randf_range(-50, 50), -240.0 + (i % 3) * 46.0 + rng.randf_range(-12, 12))
		SuburbArt.cloud(ci, at, rng.randf_range(2.2, 3.4), Color("a9c8ea"), Color.WHITE)
	for i in 12:   # smaller toward the horizon
		var at := Vector2(-1100.0 + i * 190.0 + rng.randf_range(-40, 40), -100.0 + (i * 5 % 4) * 34.0 + rng.randf_range(-8, 8))
		SuburbArt.cloud(ci, at, rng.randf_range(0.8, 1.4), Color("c0daf2"), Color.WHITE)
	for i in 7:   # high wisps, like in the photo
		var at := Vector2(rng.randf_range(-1100, 1100), rng.randf_range(-360, -200))
		for k in 5:
			var p := at + Vector2(k * 22.0, -k * 3.0 + sin(k) * 2.0)
			ci.draw_rect(Rect2(p, Vector2(rng.randf_range(20, 40), 2)), Color(1, 1, 1, 0.35))


## Far off over the trees: rooftops of the village, a church spire and a water tower.
func _draw_far_town(ci) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var x := -1300.0
	while x < 1300.0:   # tree crowns along the horizon
		ci.draw_circle(Vector2(x, 74 + rng.randf_range(-4, 4)), rng.randf_range(10, 22), Color("5a8a5a"))
		x += rng.randf_range(14, 30)
	for k in 14:   # roofs poking out between them
		var rx := -1200.0 + k * 180.0 + rng.randf_range(-40, 40)
		var w := rng.randf_range(40, 80)
		SuburbArt.poly(ci, PackedVector2Array([Vector2(rx, 72), Vector2(rx + w * 0.5, 50), Vector2(rx + w, 72)]),
				Color("6a6a74"), Color(0, 0, 0, 0))
	# The church: a slim spire with a little cross.
	var c := Vector2(150, 74)
	ci.draw_rect(Rect2(c.x - 9, c.y - 40, 18, 40), Color("8a7a70"))
	SuburbArt.poly(ci, PackedVector2Array([c + Vector2(-10, -40), c + Vector2(0, -98), c + Vector2(10, -40)]),
			Color("5a5a64"), Color(0, 0, 0, 0))
	ci.draw_rect(Rect2(c.x - 0.5, c.y - 106, 1, 9), Color("4a4a54"))
	ci.draw_rect(Rect2(c.x - 3, c.y - 103, 6, 1), Color("4a4a54"))
	ci.draw_rect(Rect2(c.x - 3, c.y - 30, 6, 8), Color("4a4a54"))   # the clock-face window
	# A water tower further on.
	ci.draw_rect(Rect2(-560, 30, 10, 44), Color("9a9aa4"))
	ci.draw_rect(Rect2(-570, 18, 30, 14), Color("aaaab4"))
	ci.draw_rect(Rect2(-1600, 68, 3200, 12), Color("5a8a5a"))   # (no sky between the lowest crowns)
	SuburbArt.meadow(ci, Rect2(-1600, 78, 3200, 600), Color("7cae68"), 11, false)


## Closer: the rows of Dutch terraced houses from the photos, brick and cream, dark tiled roofs with dormers and
## solar panels, white window frames, a gable end with a tall roof.
func _draw_terraces(ci) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	for row in 3:
		var x0 := -900.0 + row * 640.0
		var n := 6
		var w := 46.0
		var base := 92.0
		var wall_h := 40.0
		var roof_h := 34.0
		var wall := BRICK if row != 1 else BRICK_LIGHT
		# The roof of the whole row: one long slope seen from the front.
		var roof := PackedVector2Array([Vector2(x0 - 4, base - wall_h), Vector2(x0 + 14, base - wall_h - roof_h),
				Vector2(x0 + n * w - 14, base - wall_h - roof_h), Vector2(x0 + n * w + 4, base - wall_h)])
		SuburbArt.poly(ci, roof, ROOF)
		for k in int(roof_h / 4.0):   # tile rows
			var y := base - wall_h - 3.0 - k * 4.0
			var up := (3.0 + k * 4.0) / roof_h   # following the slanted ends
			ci.draw_rect(Rect2(x0 - 3 + 18 * up, y, n * w + 6 - 36 * up, 1), ROOF.darkened(0.2))
		SuburbArt.shade_roof(ci, PackedVector2Array([roof[1], roof[2], roof[3], roof[0]]))
		ci.draw_rect(Rect2(x0 - 4, base - wall_h, n * w + 8, wall_h), wall)
		for k in int(wall_h / 3.0):   # brick courses
			ci.draw_rect(Rect2(x0 - 4, base - wall_h + 2 + k * 3, n * w + 8, 1), wall.darkened(0.12))
		SuburbArt.shade_wall(ci, Rect2(x0 - 4, base - wall_h, n * w + 8, wall_h), -1.0)
		ci.draw_rect(Rect2(x0 - 5, base - wall_h - 1, n * w + 10, 2), SuburbArt.TRIM)   # the gutter
		for i in n:
			var hx := x0 + i * w
			ci.draw_rect(Rect2(hx, base - wall_h, 1, wall_h), wall.darkened(0.3))   # party walls
			SuburbArt.window(ci, Rect2(hx + 6, base - wall_h + 6, 16, 11), SuburbArt.TRIM)
			SuburbArt.window(ci, Rect2(hx + 26, base - wall_h + 6, 14, 11), SuburbArt.TRIM)
			SuburbArt.window(ci, Rect2(hx + 6, base - 20, 18, 14), SuburbArt.TRIM)
			var door: Color = [Color("c83a34"), Color("2a5a8a"), Color("3a7a4a"), Color("e8e0d0")][(i + row) % 4]
			SuburbArt.box(ci, Rect2(hx + 30, base - 20, 10, 20), door)
			# Dormers and solar panels on the roof.
			var ry := base - wall_h - roof_h
			if rng.randf() < 0.6:
				SuburbArt.box(ci, Rect2(hx + 12, ry + 12, 20, 12), Color("e8e4dc"))
				ci.draw_rect(Rect2(hx + 15, ry + 15, 14, 7), SuburbArt.GLASS)
			else:
				for k in 3:
					if (i == 0 and k == 0) or (i == n - 1 and k == 2):
						continue   # the roof slants away here
					SuburbArt.box(ci, Rect2(hx + 6 + k * 12, ry + 10, 11, 14), Color("23304a"), Color("aab4c4"))
					ci.draw_rect(Rect2(hx + 7 + k * 12, ry + 16, 9, 1), Color("3a4a6a"))
		# The tall gable end at one side of each row (a steep roof like in the first photo).
		var gx := x0 + n * w + 4
		ci.draw_rect(Rect2(gx, base - wall_h - 6, 40, wall_h + 6), BRICK_LIGHT.darkened(0.08))
		SuburbArt.shade_wall(ci, Rect2(gx, base - wall_h - 6, 40, wall_h + 6), -1.0)
		SuburbArt.poly(ci, PackedVector2Array([Vector2(gx - 2, base - wall_h - 6), Vector2(gx + 20, base - wall_h - 50),
				Vector2(gx + 42, base - wall_h - 6)]), ROOF)
		SuburbArt.window(ci, Rect2(gx + 14, base - wall_h - 24, 12, 12), SuburbArt.TRIM)
		SuburbArt.window(ci, Rect2(gx + 10, base - wall_h + 8, 20, 12), SuburbArt.TRIM)
	for i in 10:   # trees between the rows
		var tx := -1000.0 + i * 220.0 + rng.randf_range(-40, 40)
		SuburbArt.tree(ci, tx, 96, rng.randf_range(26, 36), Color("4f8a3e"), i)
	SuburbArt.meadow(ci, Rect2(-1200, 92, 2400, 400), Color("65a04c"), 4)


## The street along the playground (the second photo): parked cars, the white curved lamp posts, the green
## wheelie bins, the long low hedge.
func _draw_street(ci) -> void:
	ci.draw_rect(Rect2(-1000, 92, 2000, 12), Color("8a8a90"))   # the road
	ci.draw_rect(Rect2(-1000, 91, 2000, 1), Color("b4b4ba"))
	SuburbArt.gradient(ci, Rect2(-1000, 94, 2000, 10), [[0.0, Color(0.1, 0.05, 0.2, 0.0)], [1.0, Color(0.1, 0.05, 0.2, 0.45)]])
	var paints := [Color("c83a34"), Color("d8d8dc"), Color("2a2a30"), Color("4a5a7a"), Color("9aa2ac"), Color("3a5a4a")]
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var x := -900.0
	var k := 0
	while x < 900.0:
		var w := rng.randf_range(58, 72)
		SuburbArt.car(ci, Rect2(x, 70, w, 30), paints[k % paints.size()], 1.0 if k % 3 else -1.0)
		x += w + rng.randf_range(12, 70)
		k += 1
	for lx in [-620.0, -240.0, 180.0, 560.0]:   # the lamp posts: a white pole curving over to a lamp
		ci.draw_line(Vector2(lx, 104), Vector2(lx, 30), Color("e8eaec"), 3.0)
		ci.draw_arc(Vector2(lx + 8, 30), 8, PI, TAU, 8, Color("e8eaec"), 3.0)
		SuburbArt.poly(ci, PackedVector2Array([Vector2(lx + 12, 30), Vector2(lx + 20, 30), Vector2(lx + 22, 36),
				Vector2(lx + 10, 36)]), Color("6a7078"))
	for bx in [-410.0, 330.0]:   # wheelie bins by the kerb
		SuburbArt.box(ci, Rect2(bx, 86, 12, 18), Color("3a7a3a"))
		SuburbArt.box(ci, Rect2(bx + 14, 86, 12, 18), Color("3a7a3a"))
	SuburbArt.meadow(ci, Rect2(-1000, 102, 2000, 400), Color("5f9f42"), 6)
	_hedge_row(ci, 108.0, Color("4f8f3c"))


## A low leafy hedge running across the whole backdrop with its foot at `y`: dark behind, sunlit on top.
func _hedge_row(ci, y: float, col: Color) -> void:
	for pass_i in 3:
		for i in 250:
			var c := Vector2(-1000.0 + i * 8.0, y - 5.0 - (i * 7 % 5) * 0.6)
			match pass_i:
				0: ci.draw_circle(c, 6.6, col.darkened(0.5))
				1: ci.draw_circle(c + Vector2(0, 0.6), 5.6, col.darkened(0.12))
				2: ci.draw_circle(c + Vector2(-1.2, -2.0), 2.8, col.lightened(0.16))
	SuburbArt.gradient(ci, Rect2(-1000, y - 5, 2000, 16), [[0.0, Color(0.05, 0.05, 0.12, 0.0)], [0.4, Color(0.05, 0.05, 0.12, 0.35)],
			[1.0, Color(0.05, 0.05, 0.12, 0.0)]])   # its shaded foot and its shadow on the grass


# --- The playground around the toys ------------------------------------------------

## The tall clipped hedges at the back of the playground.
func _draw_hedges(ci) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 17
	for seg: Vector3 in [Vector3(-560, -120, 74), Vector3(-80, 330, 80), Vector3(380, 580, 72)]:
		var top := seg.z
		ci.draw_rect(Rect2(seg.x, top, seg.y - seg.x, GROUND_Y - top + 4), HEDGE)
		SuburbArt.gradient(ci, Rect2(seg.x, top, seg.y - seg.x, GROUND_Y - top + 4),
				[[0.0, HEDGE.lightened(0.12)], [0.35, HEDGE], [1.0, HEDGE.darkened(0.45)]])
		var edge := PackedVector2Array()   # leafy all round: up one end, along the top, down the other
		var y := GROUND_Y - 2.0
		while y > top + 3.0:
			edge.append(Vector2(seg.x + 1.0, y))
			edge.append(Vector2(seg.y - 1.0, y))
			y -= 4.0
		var x := seg.x + 2.5
		while x <= seg.y - 2.0:
			edge.append(Vector2(x, top + 1.0 + (int(x) * 5 % 3) * 0.5))
			x += 4.0
		for c in edge:
			ci.draw_circle(c, 3.8, HEDGE.darkened(0.6))
		for c in edge:
			var low := clampf((c.y - top) / (GROUND_Y - top), 0.0, 1.0)
			ci.draw_circle(c + Vector2(0, 0.8), 3.1, HEDGE.lightened(0.08).lerp(HEDGE.darkened(0.42), low))
		for c in edge:
			if c.y < top + 3.0:
				ci.draw_circle(c + Vector2(-0.6, -0.6), 1.8, HEDGE.lightened(0.28))
		for i in int((seg.y - seg.x) * 1.2):   # leaves, lit near the top and dark lower down
			var p := Vector2(rng.randf_range(seg.x, seg.y - 2), rng.randf_range(top + 5, GROUND_Y)).floor()
			var low := (p.y - top) / (GROUND_Y - top)
			ci.draw_rect(Rect2(p, Vector2(2, 1)), HEDGE.darkened(0.25 + 0.3 * low) if i % 2 else HEDGE.lightened(0.24 * (1.0 - low)))


## What stands on the grass casts a soft shadow. Then the tall poplar and the willow (its fronds sway: _draw_fronds), the white lamp post (with the party balloons), and the bench's backrest.
func _draw_park(ci) -> void:
	for span: Vector2 in [Vector2(-480, -370), Vector2(-350, -170), Vector2(-104, 24), Vector2(86, 154), Vector2(390, 480)]:
		SuburbArt.ground_shadow(ci, span.x, span.y, GROUND_Y, 0.4)
	# The poplar behind the disc: boughs stacked up into a flame shape, from the bottom to the tip.
	var px := 120.0
	SuburbArt.trunk(ci, Vector2(px, GROUND_Y), 130, 9)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var crown: Array[Vector3] = []   # (x, y, radius)
	for i in 15:
		var k := i / 14.0
		crown.append(Vector3(px + rng.randf_range(-2.5, 2.5), 12.0 - k * 186.0, 25.0 * sin(PI * (0.3 + 0.66 * k)) + 3.0))
	for c in crown:
		_leaves(ci, Vector2(c.x, c.y), c.z + 1.2, Color("17361c"))
	for c in crown:
		_leaves(ci, Vector2(c.x, c.y), c.z, Color("2a5f2c"))
	for i in 900:   # upswept leaves, sunlit on the left and toward the top
		var c := crown[rng.randi_range(0, 14)]
		var off := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * c.z
		var sun := clampf(0.46 - off.x / 80.0 - (c.y + 80.0) / 420.0 + rng.randf_range(-0.28, 0.28), 0.0, 1.0)
		var at := Vector2(c.x, c.y) + off
		var tip := at + Vector2(signf(off.x) * 0.8, -rng.randf_range(4.5, 7.5))
		ci.draw_line(at, tip, Color("1f4a24").lerp(Color("6cb04a"), sun), rng.randf_range(1.6, 2.6))
	# The weeping willow on the left behind the swings.
	SuburbArt.trunk(ci, Vector2(-560, GROUND_Y), 160, 13)
	SuburbArt.canopy(ci, Vector2(-550, -66), 60, Color("6a9a3a"), 8)
	# The lamp post by the path (the balloons are tied to it: _draw_balloons).
	var lx := LAMP_X
	ci.draw_line(Vector2(lx, GROUND_Y), Vector2(lx, -40), Color("9aa2ac"), 3.0)
	ci.draw_line(Vector2(lx - 1, GROUND_Y), Vector2(lx - 1, -40), Color("d8dce0"), 1.0)
	SuburbArt.box(ci, Rect2(lx - 7, -50, 14, 10), Color("e8eaec"))
	ci.draw_rect(Rect2(lx - 5, -42, 10, 3), Color("fff8d0"))
	SuburbArt.poly(ci, PackedVector2Array([Vector2(lx - 9, -50), Vector2(lx, -56), Vector2(lx + 9, -50)]), Color("6a7078"))


## A round clump with a ragged, leafy edge.
func _leaves(ci, at: Vector2, r: float, col: Color) -> void:
	ci.draw_circle(at, r, col)
	for k in 14:
		var out := Vector2.from_angle(k * TAU / 14.0 + at.y) * r
		ci.draw_line(at + out * 0.9, at + out + Vector2(0, -3.0), col, 2.6)


## The willow's hanging fronds, swaying. Plain lines, so they are one batch.
func _draw_fronds(ci) -> void:
	for k in 32:
		var x := -616.0 + k * 4.2
		var top := -62.0 + 34.0 * (1.0 - pow((k - 15.5) / 16.0, 2.0))
		var length := 62.0 + (k * 17 % 28)
		var sway := sin(_t * 1.2 + k * 0.4) * 2.6
		var col: Color = [Color("56822e"), Color("76a640"), Color("94c254")][k % 3]
		var bend := Vector2(x + sway * 0.3, top + length * 0.5)
		ci.draw_line(Vector2(x, top), bend, col.darkened(0.12), 2.2)
		ci.draw_line(bend, Vector2(x + sway, top + length), col, 1.6)


## Party balloons tied to the lamp post (blue, white and green, like in the photo), bobbing in the breeze.
func _draw_balloons(ci) -> void:
	var knot := Vector2(LAMP_X + 1, -6)
	var cols := [Color("4a9ae8"), Color("f4f4f4"), Color("3ab84a"), Color("4a9ae8"), Color("3ab84a")]
	for i in cols.size():
		var sway := sin(_t * 1.6 + i * 1.3) * 3.0
		var b := knot + Vector2(-10 + i * 5 + sway, -22 - (i % 3) * 7)
		ci.draw_line(knot, b + Vector2(0, 6), Color(0.3, 0.3, 0.3, 0.6), 1.0)
		ci.draw_circle(b, 6.0, INK)
		ci.draw_circle(b, 5.2, cols[i])
		ci.draw_circle(b + Vector2(-2, -2), 1.5, Color(1, 1, 1, 0.6))
	# A green paper flower under them.
	for k in 5:
		var a := k * TAU / 5.0 + 0.3
		ci.draw_circle(knot + Vector2(cos(a), sin(a)) * 3.5 + Vector2(0, 4), 3.0, Color("3ab84a"))


## The start tower of the zipline (the blue posts in the photo): the tall post the cable hangs from, the deck
## with its rails and the step up to it.
func _draw_tower(ci) -> void:
	var post := Rect2(ZIP_TOP.x - 4, ZIP_TOP.y - 8, 8, GROUND_Y - ZIP_TOP.y + 8)
	SuburbArt.box(ci, post, BLUE)
	ci.draw_rect(Rect2(post.position.x + 1, post.position.y + 1, 2, post.size.y - 2), BLUE_LIT)
	SuburbArt.box(ci, Rect2(post.position.x - 2, post.position.y - 3, 12, 4), BLUE_DARK)   # the cap
	ci.draw_circle(ZIP_TOP, 2.5, GALV_DARK)   # the cable's anchor eye
	for x in [TOWER_DECK.position.x + 4, TOWER_DECK.end.x - 8]:
		SuburbArt.box(ci, Rect2(x, TOWER_DECK.end.y, 5, GROUND_Y - TOWER_DECK.end.y), BLUE)
	SuburbArt.box(ci, Rect2(TOWER_STEP.end.x - 7, TOWER_STEP.end.y, 5, GROUND_Y - TOWER_STEP.end.y), BLUE)
	# The safety rail round the back of the deck.
	var rail_y := TOWER_DECK.position.y - 16.0
	ci.draw_line(Vector2(TOWER_DECK.position.x + 2, rail_y), Vector2(TOWER_DECK.position.x + 28, rail_y), BLUE_DARK, 3.0)
	ci.draw_line(Vector2(TOWER_DECK.position.x + 3, rail_y), Vector2(TOWER_DECK.position.x + 3, TOWER_DECK.position.y),
			BLUE_DARK, 3.0)
	# A sign: "kabelbaan" with a little stick figure.
	var sign := Rect2(ZIP_TOP.x + 6, 34, 26, 16)
	SuburbArt.box(ci, sign, Color("f4f1e6"))
	ci.draw_line(Vector2(sign.position.x + 3, sign.position.y + 4), Vector2(sign.end.x - 3, sign.position.y + 8), INK, 1.0)
	ci.draw_circle(Vector2(sign.position.x + 12, sign.position.y + 9), 1.5, INK)
	ci.draw_line(Vector2(sign.position.x + 12, sign.position.y + 10), Vector2(sign.position.x + 12, sign.position.y + 14), INK, 1.0)


func _draw_end_post(ci) -> void:
	var top := Vector2(END_POST_X, ZIP_BOTTOM.y - 6.0)
	SuburbArt.box(ci, Rect2(top.x - 3, top.y, 6, GROUND_Y - top.y), GALV)
	ci.draw_rect(Rect2(top.x - 2, top.y + 1, 1, GROUND_Y - top.y - 2), Color.WHITE)
	ci.draw_line(ZIP_BOTTOM, Vector2(top.x, top.y + 4), GALV_DARK, 2.0)
	# A guy wire down to the ground behind it.
	ci.draw_line(Vector2(top.x, top.y + 2), Vector2(top.x + 30, GROUND_Y), Color(0.3, 0.32, 0.36, 0.7), 1.0)


## The swing set: light wooden A-frames at both ends and the blue top bar (the bar is a platform: _paint_swing_bar).
func _draw_swing_frame(ci) -> void:
	for x in [SWING_BAR.position.x + 4, SWING_BAR.end.x - 4]:
		for spread: float in [-20.0, 20.0]:
			var a := Vector2(x, SWING_BAR.position.y + 2)
			var b := Vector2(x + spread, GROUND_Y)
			ci.draw_line(a, b, INK, 6.0)
			ci.draw_line(a, b, WOOD_PALE if spread > 0.0 else WOOD_PALE.darkened(0.2), 4.0)
		ci.draw_line(Vector2(x - 12, 64), Vector2(x + 12, 64), BLUE_DARK, 3.0)   # the cross brace
		SuburbArt.box(ci, Rect2(x - 5, SWING_BAR.position.y - 2, 10, 9), BLUE)  # the blue corner bracket


## The little climbing wall's galvanised frame (the wall panel itself is drawn in front: _draw_climbing_wall) and
## the nest swing hanging from it.
func _draw_climbing_frame(ci) -> void:
	for x in [WALL_BAR.position.x + 4, WALL_BAR.end.x - 4]:
		SuburbArt.box(ci, Rect2(x - 3, WALL_BAR.position.y, 6, GROUND_Y - WALL_BAR.position.y), GALV)
		ci.draw_rect(Rect2(x - 2, WALL_BAR.position.y + 1, 1, GROUND_Y - WALL_BAR.position.y - 2), Color.WHITE)
		for k in 5:   # the bolt-on clamps
			SuburbArt.box(ci, Rect2(x - 4, WALL_BAR.position.y + 14 + k * 24, 8, 4), Color("3a3a40"))
	# The brace from the top of the wall down to the ground in front of it.
	ci.draw_line(Vector2(WALL_LOW.x - 20, GROUND_Y), Vector2(WALL_HIGH.x + 4, WALL_BAR.position.y + 8), GALV_DARK, 2.0)
	# The bird's-nest swing on its ropes, swaying slowly.
	var sway := sin(_t * 0.9) * 2.0
	var hang := Vector2(WALL_BAR.end.x - 16, WALL_BAR.end.y)
	var nest := hang + Vector2(sway, 64)
	for k: float in [-8.0, 8.0]:
		ci.draw_line(hang + Vector2(k * 0.5, 0), nest + Vector2(k, 0), Color("3a3a40"), 1.0)
	ci.draw_colored_polygon(_ellipse(nest, 14.0, 3.5), Color("3a3a40"))
	ci.draw_polyline(_closed(_ellipse(nest, 14.0, 3.5)), Color("c84a34"), 1.0)


## The blue shield-shaped wall panel with its colourful holds.
func _draw_climbing_wall(ci) -> void:
	var low := WALL_LOW + Vector2(12, 26)    # the panel's foot, a little off the ground
	var high := WALL_HIGH + Vector2(10, -16)
	var pts := PackedVector2Array([low + Vector2(-4, -8), high + Vector2(-4, 0), high + Vector2(24, -4),
			high + Vector2(30, 16), low + Vector2(18, -30), low + Vector2(8, -4)])
	SuburbArt.poly(ci, pts, Color("2a3a7a"))
	ci.draw_line(pts[0], pts[1], Color("4a5aa0"), 2.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var holds := [Color("3a3a40"), Color("e8c23a"), Color("3a3a40"), Color("e04a3a"), Color("3a3a40")]
	for i in 12:
		var k := (i + 0.5) / 12.0
		var p := low.lerp(high, k) + Vector2(rng.randf_range(0, 14), 0)
		ci.draw_circle(p, 2.6, INK)
		ci.draw_circle(p, 2.0, holds[i % holds.size()])
	# Coloured rope ends tied to the top bar (like the green and orange ones in the photo).
	for c: Array in [[Color("3ab84a"), 0.0], [Color("f0862a"), 30.0]]:
		var at := Vector2(WALL_BAR.position.x + 12 + c[1], WALL_BAR.end.y)
		ci.draw_rect(Rect2(at, Vector2(4, 6)), c[0])


func _draw_bench(ci) -> void:
	var r := BENCH
	for x in [r.position.x + 4, r.end.x - 7]:
		SuburbArt.box(ci, Rect2(x, r.end.y, 3, GROUND_Y - r.end.y), Color("3a3a40"))
	SuburbArt.box(ci, Rect2(r.position.x, r.position.y - 1, r.size.x, 4), Color("8a6a4a"))
	ci.draw_rect(Rect2(r.position.x + 1, r.position.y, r.size.x - 2, 1), Color("aa8a64"))
	for k in 2:   # the backrest slats
		SuburbArt.box(ci, Rect2(r.position.x + 2, r.position.y - 13 + k * 5, r.size.x - 4, 3), Color("8a6a4a"))
	ci.draw_line(Vector2(r.position.x + 6, r.position.y), Vector2(r.position.x + 6, r.position.y - 14), Color("3a3a40"), 2.0)
	ci.draw_line(Vector2(r.end.x - 6, r.position.y), Vector2(r.end.x - 6, r.position.y - 14), Color("3a3a40"), 2.0)


# --- Platforms ----------------------------------------------------------------------

## The playground floor, left to right: brick paving at the tower, bark chips under the swings, grass around the
## disc, the paved path with the traffic-training line, more grass, and red rubber under the climbing wall.
func _paint_ground(ci, r: Rect2) -> void:
	var x0 := r.position.x
	var top := r.position.y
	SuburbArt.soil(ci, Rect2(x0, top + 6, r.size.x, r.size.y - 6), 7, Color("7a5a3e"))
	var segs := [[-524.0, -360.0, "paving"], [-360.0, -170.0, "bark"], [-170.0, 104.0, "grass"],
			[104.0, 244.0, "paving"], [244.0, 360.0, "grass"], [360.0, 524.0, "rubber"]]
	var rng := RandomNumberGenerator.new()
	rng.seed = 2
	for seg: Array in segs:
		var a: float = seg[0]   # (the ground's centre is at x = 0, so local x = world x)
		var b: float = seg[1]
		var band := Rect2(a, top, b - a, 7)
		match seg[2]:
			"paving":
				ci.draw_rect(band, PAVING)
				for row in 2:
					var bx := a + (3.0 if row else 0.0)
					while bx < b:
						ci.draw_rect(Rect2(bx, top + 1 + row * 3, 1, 3), PAVING_DARK)
						bx += 6.0
					ci.draw_rect(Rect2(a, top + 3 + row * 3, b - a, 1), PAVING_DARK)
				ci.draw_rect(Rect2(a, top, b - a, 1), PAVING.lightened(0.2))
			"bark":
				ci.draw_rect(band, BARK_CHIPS)
				for i in int((b - a) / 2.0):
					var p := Vector2(rng.randf_range(a, b - 3), top + rng.randf_range(0, 6)).floor()
					ci.draw_rect(Rect2(p, Vector2(rng.randi_range(2, 3), 1)), BARK_CHIPS.lightened(0.2) if i % 2 else BARK_CHIPS.darkened(0.25))
			"grass":
				ci.draw_rect(band, GRASS)
				ci.draw_rect(Rect2(a, top + 5, b - a, 2), GRASS_DARK)
				var gx := a
				while gx < b:   # tufts sticking up
					var h := rng.randi_range(1, 3)
					ci.draw_rect(Rect2(gx, top - h, 1, h), GRASS_LIT if rng.randf() < 0.5 else GRASS)
					gx += rng.randf_range(2, 5)
			"rubber":
				ci.draw_rect(band, RUBBER_RED)
				for i in int((b - a) / 3.0):
					var p := Vector2(rng.randf_range(a, b - 1), top + rng.randf_range(0, 6)).floor()
					ci.draw_rect(Rect2(p, Vector2(1, 1)), RUBBER_RED.darkened(0.2) if i % 2 else RUBBER_RED.lightened(0.15))
		ci.draw_rect(Rect2(a, top + 6, b - a, 1), SuburbArt.OUTLINE.lerp(Color.BLACK, 0.2))
	# The traffic-training track: a white line painted along the path, with dashes.
	ci.draw_rect(Rect2(110, top + 2, 128, 1), Color.WHITE)
	var dx := 112.0
	while dx < 236.0:
		ci.draw_rect(Rect2(dx, top + 4, 6, 1), Color(1, 1, 1, 0.8))
		dx += 12.0
	# Kerbs where the paving meets the grass.
	for kx in [-360.0, 104.0, 244.0]:
		ci.draw_rect(Rect2(kx - 1, top - 1, 3, 7), Color("d4d0c8"))
	ci.draw_rect(Rect2(x0, top - 1, r.size.x, 1), Color(1, 1, 1, 0.15))


## The anti-slip steel plate of the tower's deck and step, with its blue edge beam.
func _paint_steel_deck(ci, r: Rect2) -> void:
	SuburbArt.box(ci, r, GALV)
	for x in range(int(r.position.x) + 2, int(r.end.x) - 1, 4):
		ci.draw_rect(Rect2(x, r.position.y + 1, 2, 1), GALV_DARK)
	ci.draw_rect(Rect2(r.position.x, r.end.y - 2, r.size.x, 2), BLUE)


func _paint_swing_bar(ci, r: Rect2) -> void:
	SuburbArt.box(ci, r, BLUE)
	ci.draw_rect(Rect2(r.position.x + 1, r.position.y + 1, r.size.x - 2, 1), BLUE_LIT)
	for p: Vector2 in SWING_PIVOTS:   # the swing hooks
		for k: float in [-4.0, 4.0]:
			ci.draw_rect(Rect2(p.x + k - 1, r.end.y - 1, 2, 3), GALV_DARK)


func _paint_wall_bar(ci, r: Rect2) -> void:
	ci.draw_line(Vector2(r.position.x, r.position.y + 2.5), Vector2(r.end.x, r.position.y + 2.5), INK, 5.0)
	ci.draw_line(Vector2(r.position.x, r.position.y + 2.5), Vector2(r.end.x, r.position.y + 2.5), GALV, 3.0)
	ci.draw_line(Vector2(r.position.x + 1, r.position.y + 1.5), Vector2(r.end.x - 1, r.position.y + 1.5), Color.WHITE, 1.0)
