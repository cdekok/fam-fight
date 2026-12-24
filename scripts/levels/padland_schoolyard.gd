class_name PadlandSchoolyard
extends Level
## 't Padland, the primary school in Venhuizen, outside on a sunny day (from the photos).
## On the left the low school: red-brown brick with a dark navy cladding band under the flat roof, a long strip of
## white-framed classroom windows, and the tall navy gable over the entrance. The door has coloured puzzle pieces
## stuck on it, red bike racks stand out front and blue downpipes run down the brick. The grey tiled schoolyard
## turns into the sand playground on the right, with the old brick ruins (a wall with an arch and the
## cone-topped brick kiln tower), the blue somersault bars and the climbing frame (dark posts, red and yellow
## panels, a rope net and a slide). Big trees all round.
##   Recess football: the school bell rings ("PAUZE!") and a moment later a football comes bouncing across the
##   whole yard from one end. It knocks over anyone in its way (and smashes the props it hits); duck or jump it.
##   The ruins crumble: brick piles that rain bricks on whoever stands close when they break.
## Past either end of the yard is a ring-out.

const FLOOR := Rect2(-500, 110, 1000, 70)
const SAND_X := -130.0                           # the schoolyard tiles stop here: sand from here on
const WING := Rect2(-500, 30, 190, 80)           # the low classroom wing
const LOW_ROOF := Rect2(-500, 34, 190, 8)        # its flat roof: one jump from the yard
const GABLE := Rect2(-310, -40, 110, 150)        # the tall navy entrance block
const GABLE_ROOF := Rect2(-306, -36, 100, 8)     # one jump from the low roof
const CANOPY := Rect2(-300, 52, 92, 5)           # the flat canopy over the door
const DOOR := Rect2(-282, 64, 36, 46)
const BARS := Rect2(-104, 80, 64, 4)             # the blue somersault bars
const ARCH := Rect2(-16, 46, 80, 8)              # the top of the ruined wall with the arch, one jump from the sand
const LOW_DECK := Rect2(110, 60, 64, 6)          # the climbing frame's red deck
const HIGH_DECK := Rect2(186, -4, 58, 6)         # its tower, one jump from either deck
const NET_DECK := Rect2(258, 60, 60, 6)          # over the rope net, where the slide starts
const KILN_RING := Rect2(380, 76, 96, 34)        # the round brick wall around the kiln tower
const KILN_TOP := Rect2(414, 10, 28, 6)          # the tip of the cone: one jump from the ring

const BALL_SPEED := 360.0
const BALL_R := 6.0
const BALL_BOUNCE := 300.0      # every bounce kicks it this fast back up (~45 px hops: knee to head height)
const BALL_DAMAGE := 8.0
const BALL_KNOCK := Vector2(300, -340)
const BALL_WARN := 1.4

const SKY_TOP := Color("2f7fd8")
const SKY_LOW := Color("bfe0f6")
const BRICK := Color("a4553c")
const BRICK_DARK := Color("7e3e2c")
const NAVY := Color("1f2a48")
const NAVY_LIT := Color("3a4a72")
const TILE := Color("b4b6b8")
const SAND := Color("d8c8a4")
const GRASS := Color("5e9e44")
const PIPE_BLUE := Color("2f5fb8")
const BAR_BLUE := Color("2f6ad8")
const POST := Color("3a3e44")
const INK := Color("241a18")

enum Ball { IDLE, WARN, ROLL }

var _ball := Ball.IDLE
var _ball_timer := 9.0
var _ball_pos := Vector2.ZERO
var _ball_vel := Vector2.ZERO
var _ball_spin := 0.0
var _ball_hit := {}             # Fighter or Destructible -> already hit this run
var _ball_art: Node2D
var _t := 0.0


func build() -> void:
	spawns = [Vector2(-400, 60), Vector2(220, -40), Vector2(-60, 60), Vector2(330, 60)]
	drop_range = Vector2(-460, 460)
	light_dir = Vector2(-0.5, -0.85)
	rim_color = Color(1.0, 0.97, 0.86)
	rim_strength = 0.4
	ambient = Color(1.0, 1.0, 0.97)
	_build_backdrop()
	add_art(_draw_school, -8)
	add_art(_draw_playground_back, -7)
	add_platform(FLOOR, _paint_floor)
	add_platform(LOW_ROOF, _paint_roof_edge, -4, true)
	add_platform(GABLE_ROOF, _paint_roof_edge, -4, true)
	add_platform(CANOPY, _paint_canopy, -4, true)
	add_platform(BARS, _paint_bars, -4, true)
	add_platform(ARCH, _paint_arch, -4, true)
	add_art(_draw_climbing_frame, -5)
	add_platform(LOW_DECK, _paint_deck.bind(Color("d83a34")), -4, true)
	add_platform(HIGH_DECK, _paint_deck.bind(Color("f2c23a")), -4, true)
	add_platform(NET_DECK, _paint_deck.bind(Color("d83a34")), -4, true)
	add_platform(KILN_RING, _paint_kiln_ring, -4)
	add_platform(KILN_TOP, _paint_kiln_top, -5, true)
	add_art(_draw_front, -2)
	# Props: a bin and a school bag by the bikes, chunks of the ruins on the sand (they crumble onto whoever is
	# near), and a lost-property box someone left by the climbing frame.
	add_destructible(Destructible.Kind.BIN, Vector2(-480, FLOOR.position.y))
	add_destructible(Destructible.Kind.SCHOOLBAG, Vector2(-160, FLOOR.position.y))
	add_destructible(Destructible.Kind.BRICKS, Vector2(-30, FLOOR.position.y))
	add_destructible(Destructible.Kind.BRICKS, Vector2(346, FLOOR.position.y))
	add_destructible(Destructible.Kind.LOST_BOX, Vector2(84, FLOOR.position.y))
	_ball_art = add_art(_paint_ball, 6)
	var sun := SunLight.new()
	sun.origin = Vector2(-700, -420)
	sun.direction = Vector2(0.5, 1.0)
	sun.color = Color(1.0, 0.97, 0.85)
	sun.strength = 0.07
	sun.shafts = 5
	add_child(sun)


func reset_round() -> void:
	super.reset_round()
	_ball = Ball.IDLE
	_ball_timer = randf_range(8.0, 12.0)
	_ball_art.queue_redraw()


func _process(delta: float) -> void:
	_t += delta
	if _ball != Ball.IDLE:
		_ball_art.queue_redraw()


func _physics_process(delta: float) -> void:
	_update_ball(delta)


# --- Recess football --------------------------------------------------------------

func _update_ball(delta: float) -> void:
	_ball_timer -= delta
	match _ball:
		Ball.IDLE:
			if _ball_timer <= 0.0:
				_ball = Ball.WARN
				_ball_timer = BALL_WARN
				var from_left := randf() < 0.5
				_ball_vel = Vector2(BALL_SPEED if from_left else -BALL_SPEED, -BALL_BOUNCE * 0.6)
				_ball_pos = Vector2(-560.0 if from_left else 560.0, FLOOR.position.y - 40.0)
				Audio.play_at("bell", Vector2(DOOR.get_center().x, CANOPY.position.y), -2.0)
				Vfx.comic_word(self, Vector2(DOOR.get_center().x, GABLE.position.y + 30), "PAUZE!", Color("ffd34a"), true)
		Ball.WARN:
			if _ball_timer <= 0.0:
				_ball = Ball.ROLL
				_ball_hit.clear()
				Audio.play_at("kick", Vector2(clampf(_ball_pos.x, -480, 480), _ball_pos.y), 0.0, 0.8)
		Ball.ROLL:
			_ball_vel.y += 980.0 * delta
			_ball_pos += _ball_vel * delta
			_ball_spin += _ball_vel.x * delta / BALL_R
			var floor_y := _ground_under(_ball_pos.x) - BALL_R
			if _ball_pos.y > floor_y and _ball_vel.y > 0.0:
				_ball_pos.y = floor_y
				_ball_vel.y = -BALL_BOUNCE
				if absf(_ball_pos.x) < 500.0:
					Audio.play_at("boing", _ball_pos, -10.0, 1.5)
					Vfx.dust(self, _ball_pos + Vector2(0, BALL_R), 2, 0.6)
			_ball_contacts()
			if absf(_ball_pos.x) > 600.0:
				_ball = Ball.IDLE
				_ball_timer = randf_range(14.0, 20.0)
				_ball_art.queue_redraw()


## The ball bounces off the yard, and hops over the kiln's ring wall.
func _ground_under(x: float) -> float:
	if x > KILN_RING.position.x and x < KILN_RING.end.x:
		return KILN_RING.position.y
	return FLOOR.position.y


func _ball_contacts() -> void:
	var dir := signf(_ball_vel.x)
	for f: Fighter in fighters():
		if not is_instance_valid(f) or f.torso == null or not f.alive or _ball_hit.has(f):
			continue
		for part: RigidBody2D in f.parts.values():
			if part.global_position.distance_to(_ball_pos) > BALL_R + 11.0 * f._s:
				continue
			_ball_hit[f] = true
			f.take_hit(BALL_DAMAGE, Vector2(BALL_KNOCK.x * dir, BALL_KNOCK.y), part, true, null)
			Vfx.comic_word(self, part.global_position + Vector2(0, -20), "GOAL!" if randf() < 0.3 else "BONK!",
					Color("f4f1e6"), true)
			Audio.play_at("bonk", _ball_pos, 0.0, 0.9)
			impact(1.4, _ball_pos, Color.WHITE)
			break
	for prop in props:
		if prop.broken or _ball_hit.has(prop):
			continue
		if prop.rect().grow(BALL_R).has_point(_ball_pos):
			_ball_hit[prop] = true
			prop.damage(18.0, Vector2(dir * 300.0, -100.0))
			_ball_vel.y = -BALL_BOUNCE


func _paint_ball(ci) -> void:
	if _ball == Ball.IDLE:
		return
	if _ball == Ball.WARN:
		# A warning arrow at the edge of the yard it's coming from.
		var side := signf(_ball_pos.x)
		var blink := int(_t * 8.0) % 2 == 0
		if blink:
			var tip := Vector2(side * 470.0, FLOOR.position.y - 30.0)
			SuburbArt.poly(ci, PackedVector2Array([tip, tip + Vector2(side * 16, -10), tip + Vector2(side * 16, 10)]),
					Color("ffd34a"))
		return
	ci.draw_circle(Vector2(_ball_pos.x, _ground_under(_ball_pos.x) - 1), BALL_R * 0.9, Color(0.1, 0.08, 0.2, 0.2))
	ci.draw_circle(_ball_pos, BALL_R + 1, SuburbArt.OUTLINE)
	ci.draw_circle(_ball_pos, BALL_R, Color("f4f1e6"))
	for k in 3:   # black patches, spinning
		var p := _ball_pos + Vector2.from_angle(_ball_spin + k * TAU / 3.0) * BALL_R * 0.55
		ci.draw_circle(p, 1.8, INK)
	ci.draw_circle(_ball_pos, 1.6, INK)


# --- Backdrop -------------------------------------------------------------------

func _build_backdrop() -> void:
	_layer(0.0, -30, _draw_sky)
	_layer(0.1, -29, _draw_clouds)
	_layer(0.35, -28, _draw_village, SuburbArt.haze_material(SKY_LOW, 0.3, 0.1, -60.0, 100.0, 0.3))
	_layer(0.7, -27, _draw_far_trees)


func _layer(scroll: float, z: int, painter: Callable, mat: Material = null) -> void:
	var layer := Parallax2D.new()
	layer.scroll_scale = Vector2(scroll, scroll)
	layer.z_index = z
	add_child(layer)
	var canvas := Node2D.new()
	canvas.material = mat
	BakedArt.connect_painter(canvas, painter)
	layer.add_child(canvas)


func _draw_sky(ci) -> void:
	SuburbArt.sky(ci, SKY_TOP.darkened(0.08), Color("6fb0ea"), SKY_LOW, 80.0)
	SuburbArt.glow(ci, Vector2(-380, -300), 160, Color(1.0, 0.98, 0.85, 0.5), 10)   # the sun, off to the upper left
	ci.draw_circle(Vector2(-380, -300), 16, Color("fffbe8"))


func _draw_clouds(ci) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 33
	for i in 8:   # a thin far bank low down, hazed into the sky
		SuburbArt.cloud(ci, Vector2(-1000 + i * 260 + rng.randf_range(-40, 40), rng.randf_range(-30, 0)).floor(),
				rng.randf_range(1.4, 2.0), Color("b8d6ee"), Color("e6f2fb"), Color("d4e8f6"))
	for i in 14:   # the big puffy cumulus from the photo
		SuburbArt.cloud(ci, Vector2(rng.randf_range(-900, 900), rng.randf_range(-360, -100)).floor(), rng.randf_range(1.0, 2.0),
				Color("bcd6ec"))


## Venhuizen behind the school: low brick houses with dark tiled roofs.
func _draw_village(ci) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	var base := 120.0
	var x := -1000.0
	while x < 1000.0:
		var w := rng.randf_range(50, 80)
		var h := rng.randf_range(36, 54)
		var top := base - h
		var wall: Color = [Color("8a5a48"), Color("9a6a52"), Color("a8a49a")][rng.randi() % 3]
		ci.draw_rect(Rect2(x, top, w, h + 100), wall)
		for by in range(int(top) + 3, int(base) + 40, 4):   # brick courses
			ci.draw_rect(Rect2(x, by, w, 1), wall.darkened(0.08))
		ci.draw_rect(Rect2(x + w - 6, top, 6, h + 100), wall.darkened(0.12))   # the shaded side
		var roof := Color("3a4258") if rng.randf() < 0.6 else Color("a8503a")
		var peak := Vector2(x + w / 2.0, top - w * 0.45)
		if rng.randf() < 0.5:   # a chimney
			SuburbArt.box(ci, Rect2(roundf(x + w * 0.68), roundf(top - w * 0.36), 7, 16), Color("7e3e2c"))
		SuburbArt.poly(ci, PackedVector2Array([Vector2(x - 2, top), peak, Vector2(x + w + 2, top)]), roof)
		SuburbArt.poly(ci, PackedVector2Array([Vector2(x - 1, top - 1), peak + Vector2(0, 1), Vector2(peak.x, top - 1)]),
				roof.lightened(0.15), Color(0, 0, 0, 0))   # the sunlit slope
		for k in int(w / 8.0):   # tile rows
			var ty := top - 3.0 - k * 4.0
			var half := (ty - peak.y) / (top - peak.y) * (w / 2.0 + 2.0)
			if half > 2.0:
				ci.draw_rect(Rect2(roundf(peak.x - half), roundf(ty), roundf(half * 2.0), 1), roof.darkened(0.15))
		ci.draw_rect(Rect2(x - 2, top, w + 4, 2), roof.darkened(0.4))   # eaves shadow
		SuburbArt.window(ci, Rect2(roundf(x + 10), roundf(top + 12), 12, 14))
		SuburbArt.window(ci, Rect2(roundf(x + w - 22), roundf(top + 12), 12, 14))
		SuburbArt.window(ci, Rect2(roundf(x + 8), roundf(top + 40), 18, 16))
		SuburbArt.box(ci, Rect2(roundf(x + w - 21), roundf(top + 40), 11, 24), roof.darkened(0.2))
		SuburbArt.shade_wall(ci, Rect2(x, top, w, h + 90), -1.0, 0.8)
		if rng.randf() < 0.6:   # a dormer or a round attic window
			ci.draw_circle(peak + Vector2(0, w * 0.22), 3, Color("e8e4d8"))
			ci.draw_circle(peak + Vector2(0, w * 0.22), 2, SuburbArt.GLASS)
		x += w + rng.randf_range(10, 40)


## The tall trees around the playground (the photos are framed by them).
func _draw_far_trees(ci) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 16:
		var tx := -900.0 + i * 120.0 + rng.randf_range(-30, 30)
		var s := rng.randf_range(34, 52)
		SuburbArt.trunk(ci, Vector2(tx, 120), 112, 7, Color("5a4a3a"))
		SuburbArt.canopy(ci, Vector2(tx, 10 - s * 0.3), s, Color("4f8a3c"), rng)
	# The playing field behind the school, mown in stripes, running down out of sight behind the yard.
	SuburbArt.meadow(ci, Rect2(-1100, 108, 2200, 500), Color("62a048"), 5)
	for i in 30:
		SuburbArt.bush(ci, Vector2(-900 + i * 62, 112), 70, Color("3f7a32"))
	# The green mesh fence around the school grounds.
	var fy := 150.0
	SuburbArt.gradient(ci, Rect2(-1100, fy - 2, 2200, 12), [[0.0, Color(0.05, 0.1, 0.1, 0.4)], [1.0, Color(0.05, 0.1, 0.1, 0.0)]])
	ci.draw_rect(Rect2(-1100, fy - 26, 2200, 26), Color(0.16, 0.36, 0.24, 0.22))
	var px := -1100.0
	while px < 1100.0:
		ci.draw_rect(Rect2(px, fy - 28, 2, 28), Color("2d5a3a"))
		px += 40.0
	for yy in range(int(fy) - 26, int(fy), 5):
		ci.draw_rect(Rect2(-1100, yy, 2200, 1), Color(0.18, 0.4, 0.26, 0.55))
	ci.draw_rect(Rect2(-1100, fy - 28, 2200, 2), Color("2d5a3a"))


# --- The school -------------------------------------------------------------------

func _draw_school(ci) -> void:
	# The low wing: brick, the navy band under the roof, and the long window strip.
	var w := WING
	_brick_wall(ci, Rect2(w.position.x, w.position.y + 12, w.size.x, w.size.y - 12))
	_cladding(ci, Rect2(w.position.x, w.position.y + 4, w.size.x, 14))
	SuburbArt.shade_wall(ci, Rect2(w.position.x, w.position.y + 18, w.size.x, w.size.y - 18), -1.0)
	var dusk := Color(0.08, 0.02, 0.18, 0.34)   # the corner against the tall block
	ci.draw_polygon(PackedVector2Array([Vector2(w.end.x - 30, w.position.y + 18), Vector2(w.end.x, w.position.y + 18),
			Vector2(w.end.x, FLOOR.position.y), Vector2(w.end.x - 8, FLOOR.position.y)]),
			PackedColorArray([Color(dusk, 0.0), dusk, dusk, Color(dusk, 0.0)]))
	var strip := Rect2(w.position.x + 22, w.position.y + 26, 118, 48)
	SuburbArt.box(ci, strip, Color("f4f6f8"))
	for k in 5:
		var pane := Rect2(strip.position.x + 3 + k * 23, strip.position.y + 3, 20, 30)
		ci.draw_rect(pane, Color("3a4a5a"))
		ci.draw_rect(Rect2(pane.position, Vector2(pane.size.x, 10)), Color("6a8aa0"))
		ci.draw_rect(Rect2(pane.position.x + 2, pane.position.y + 1, 1, 8), Color(1, 1, 1, 0.5))
		# Kids' drawings stuck on the glass.
		ci.draw_rect(Rect2(pane.position.x + 5, pane.position.y + 14, 9, 10), Color("f4f1e6"))
		ci.draw_circle(pane.position + Vector2(9.5, 19), 2.5, [Color("e04040"), Color("3fbf5f"), Color("f2c94c"),
				Color("3f7fe0"), Color("ff9ad0")][k])
		ci.draw_rect(Rect2(pane.position.x, pane.position.y + 34, pane.size.x, 10), Color("e8ecf0"))   # lower panels
	# A blue downpipe at the corner of the wing.
	_downpipe(ci, w.end.x - 8, w.position.y + 18)
	# The tall entrance block: brick below, the navy cladding up to a slanted top.
	var g := GABLE
	_brick_wall(ci, Rect2(g.position.x, CANOPY.position.y - 6, g.size.x, FLOOR.position.y - CANOPY.position.y + 6))
	var clad := PackedVector2Array([Vector2(g.position.x, CANOPY.position.y - 6), Vector2(g.position.x, g.position.y + 8),
			Vector2(g.position.x + 30, g.position.y), Vector2(g.end.x, g.position.y + 14), Vector2(g.end.x, CANOPY.position.y - 6)])
	SuburbArt.poly(ci, clad, NAVY)
	var y := g.position.y + 4.0
	while y < CANOPY.position.y - 6:
		# The lowest rows run right across; near the slanted top they stop at the roof's edge.
		var from := g.position.x + 1.0 + maxf(0.0, (g.position.y + 9.0 - y) / 8.0 * 30.0)
		var to := minf(g.end.x - 1.0, g.position.x + 30.0 + (y - g.position.y - 1.0) / 14.0 * (g.size.x - 30.0))
		ci.draw_rect(Rect2(from, y, to - from, 1), NAVY_LIT)
		y += 4.0
	ci.draw_rect(Rect2(g.position.x + 30, g.position.y - 1, 2, 4), Color("c4cad0"))
	SuburbArt.box(ci, Rect2(g.end.x - 22, g.position.y + 30, 10, 8), Color("e8ecf0"))   # the security light
	# The door: dark glass with coloured puzzle pieces.
	SuburbArt.box(ci, DOOR.grow(2), Color("2a2a30"))
	ci.draw_rect(DOOR, Color("1a1e26"))
	ci.draw_rect(Rect2(DOOR.get_center().x, DOOR.position.y, 1, DOOR.size.y), Color("4a4e56"))
	var pieces := [[Vector2(6, 8), Color("e04040")], [Vector2(14, 12), Color("f2c94c")], [Vector2(8, 18), Color("3f7fe0")],
			[Vector2(24, 9), Color("e8c23a")], [Vector2(28, 17), Color("e04040")], [Vector2(22, 22), Color("3f7fe0")]]
	for entry: Array in pieces:
		_puzzle_piece(ci, DOOR.position + entry[0], entry[1])
	SuburbArt.box(ci, Rect2(DOOR.end.x + 6, DOOR.position.y + 6, 8, 12), Color("d83a34"))   # the red sign by the door
	_downpipe(ci, g.position.x + 4, CANOPY.position.y)
	SuburbArt.shade_wall(ci, Rect2(g.position.x, g.position.y + 14, g.size.x, CANOPY.position.y - g.position.y - 20), -1.0, 0.9)
	SuburbArt.gradient(ci, Rect2(g.position.x, CANOPY.end.y - 4, g.size.x, 20), [[0.0, Color(0.08, 0.02, 0.16, 0.6)],
			[1.0, Color(0.08, 0.02, 0.16, 0.0)]])   # the canopy's shadow
	SuburbArt.soft(ci, Vector2(DOOR.get_center().x, CANOPY.end.y + 6), Vector2(34, 22), Color(1.0, 0.92, 0.66, 0.4))   # its lamp
	ci.draw_line(DOOR.position + Vector2(3, 40), DOOR.position + Vector2(14, 4), Color(1, 1, 1, 0.14), 5.0)   # reflections in the glass
	ci.draw_line(DOOR.position + Vector2(24, 42), DOOR.position + Vector2(34, 6), Color(1, 1, 1, 0.1), 3.0)
	# A second, lower block behind the entrance with the round teal school sign.
	var back := Rect2(g.end.x, -6, 70, FLOOR.position.y + 6)
	_brick_wall(ci, back)
	_cladding(ci, Rect2(back.position.x, back.position.y, back.size.x, 12))
	SuburbArt.shade_wall(ci, Rect2(back.position.x, back.position.y + 12, back.size.x, back.size.y - 12), -1.0)
	var sign_c := Vector2(back.get_center().x + 6, 24)
	ci.draw_circle(sign_c, 15, SuburbArt.OUTLINE)
	ci.draw_circle(sign_c, 14, Color("2fa8a0"))
	SuburbArt.sign_text(ci, Rect2(sign_c - Vector2(13, 7), Vector2(26, 14)), PackedStringArray(["'t Padland"]), Color.WHITE, 6)
	SuburbArt.window(ci, Rect2(back.position.x + 14, 62, 20, 26), Color("f4f6f8"))
	SuburbArt.window(ci, Rect2(back.position.x + 40, 62, 20, 26), Color("f4f6f8"))
	# A hedge along the front of the wing.
	for k in 6:
		SuburbArt.bush(ci, Vector2(w.position.x + 16 + k * 26, FLOOR.position.y), 30, Color("3f7a32"))


func _brick_wall(ci, r: Rect2) -> void:
	ci.draw_rect(r, BRICK)
	var y := r.position.y + 3
	var row := 0
	while y < r.end.y:
		ci.draw_rect(Rect2(r.position.x, y, r.size.x, 1), BRICK_DARK)
		var x := r.position.x + (0.0 if row % 2 else 4.0)
		while x < r.end.x:
			ci.draw_rect(Rect2(x, y - 3, 1, 3), BRICK_DARK)
			x += 8.0
		y += 4.0
		row += 1
	SuburbArt.frame(ci, r, SuburbArt.OUTLINE)


func _cladding(ci, r: Rect2) -> void:
	ci.draw_rect(r, NAVY)
	var y := r.position.y + 3
	while y < r.end.y:
		ci.draw_rect(Rect2(r.position.x, y, r.size.x, 1), NAVY_LIT)
		y += 4.0
	SuburbArt.frame(ci, r, SuburbArt.OUTLINE)


func _downpipe(ci, x: float, top: float) -> void:
	SuburbArt.box(ci, Rect2(x - 2, top, 5, FLOOR.position.y - top), PIPE_BLUE)
	ci.draw_rect(Rect2(x - 1, top + 1, 1, FLOOR.position.y - top - 2), PIPE_BLUE.lightened(0.3))


func _puzzle_piece(ci, at: Vector2, col: Color) -> void:
	ci.draw_rect(Rect2(at, Vector2(6, 6)), col)
	ci.draw_circle(at + Vector2(3, -1), 1.6, col)
	ci.draw_circle(at + Vector2(7, 3), 1.6, col)


# --- The playground ---------------------------------------------------------------

## Behind the play area: the arch's wall, the kiln tower's cone, the yellow-roofed playhouse.
func _draw_playground_back(ci) -> void:
	# The ruined wall: two stubby piers and the arch between them (its top is the ARCH platform).
	for pier: Rect2 in [Rect2(ARCH.position.x, ARCH.end.y, 18, FLOOR.position.y - ARCH.end.y),
			Rect2(ARCH.end.x - 18, ARCH.end.y, 18, FLOOR.position.y - ARCH.end.y)]:
		_ruin_bricks(ci, pier, 3)
	var arch_c := Vector2(ARCH.get_center().x, ARCH.end.y + 26)
	ci.draw_arc(arch_c, 24, PI, TAU, 16, BRICK_DARK, 6.0)
	ci.draw_arc(arch_c, 24, PI, TAU, 16, BRICK, 4.0)
	for px: float in [ARCH.position.x, ARCH.end.x - 18]:
		SuburbArt.shade_wall(ci, Rect2(px, ARCH.end.y, 18, FLOOR.position.y - ARCH.end.y), -1.0, 1.1)
		for k in 5:   # tufts at its foot
			ci.draw_line(Vector2(px + 1 + k * 4, FLOOR.position.y), Vector2(px + k * 4.4, FLOOR.position.y - 5 - (k * 3) % 4),
					GRASS.darkened(0.1), 1.2)
	# The kiln tower: a brick cylinder and a tall stepped cone (its tip is the KILN_TOP platform).
	var kx := KILN_TOP.get_center().x
	var cyl := Rect2(kx - 26, 40, 52, KILN_RING.position.y - 40 + 4)
	_ruin_bricks(ci, cyl, 4)
	var cone := PackedVector2Array([Vector2(kx - 28, 42), Vector2(kx - 22, 30), Vector2(kx - 8, KILN_TOP.end.y),
			Vector2(kx + 8, KILN_TOP.end.y), Vector2(kx + 22, 30), Vector2(kx + 28, 42)])
	SuburbArt.poly(ci, cone, Color("9a7462"))
	var y := KILN_TOP.end.y + 3.0
	while y < 42.0:   # rough courses of brick on the cone
		var k := (y - KILN_TOP.end.y) / (42.0 - KILN_TOP.end.y)
		var half := lerpf(8.0, 27.0, k)
		ci.draw_rect(Rect2(kx - half + 1, y, half * 2.0 - 2, 1), Color("6a4a3e"))
		y += 3.0
	for side: float in [-1.0, 1.0]:   # rounded: lit on the left, dark on the right
		var tint := Color(1.0, 0.9, 0.7, 0.22) if side < 0.0 else Color(0.1, 0.02, 0.18, 0.5)
		ci.draw_polygon(PackedVector2Array([Vector2(kx, KILN_TOP.end.y), Vector2(kx + side * 8, KILN_TOP.end.y),
				Vector2(kx + side * 27, 41), Vector2(kx, 41)]), PackedColorArray([Color(tint, 0.0), tint, tint, Color(tint, 0.0)]))
	SuburbArt.shade_wall(ci, cyl, -1.0, 1.4)
	ci.draw_rect(Rect2(kx - 3, 24, 4, 5), INK)   # the little window slot
	ci.draw_rect(Rect2(kx - 27, 40, 54, 3), Color("c4b4a4"))   # the ledge between cylinder and cone
	# The yellow-roofed playhouse in the background, left of the kiln.
	var ph := Rect2(318, 78, 22, 32)
	SuburbArt.box(ci, ph, Color("f2c94c"))
	SuburbArt.poly(ci, PackedVector2Array([Vector2(ph.position.x - 4, ph.position.y), Vector2(ph.get_center().x, ph.position.y - 12),
			Vector2(ph.end.x + 4, ph.position.y)]), Color("5a8ad8"))
	ci.draw_rect(Rect2(ph.position.x + 6, ph.position.y + 10, 10, 22), Color("3a2a22"))


func _ruin_bricks(ci, r: Rect2, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	ci.draw_rect(r, Color("8a7466"))
	var y := r.position.y + 1
	var row := 0
	while y < r.end.y - 1:
		var x := r.position.x + (0.0 if row % 2 else -3.0)
		while x < r.end.x:
			var b := Rect2(x + 0.5, y, 6, 3).intersection(r.grow(-1))
			if b.size.x > 1.0:
				ci.draw_rect(b, BRICK.darkened(rng.randf_range(-0.1, 0.3)))
			x += 7.0
		y += 4.0
		row += 1
	SuburbArt.frame(ci, r, SuburbArt.OUTLINE)


## The climbing frame from the photo: dark round posts, the slide, the rope net and a fireman's pole.
func _draw_climbing_frame(ci) -> void:
	var base := FLOOR.position.y
	var posts := [LOW_DECK.position.x + 2, LOW_DECK.end.x - 4, HIGH_DECK.position.x + 2, HIGH_DECK.end.x - 4,
			NET_DECK.end.x - 4]
	for i in posts.size():
		var top := (HIGH_DECK.position.y - 12) if i in [2, 3] else (LOW_DECK.position.y - 12)
		SuburbArt.box(ci, Rect2(posts[i], top, 4, base - top), POST)
		ci.draw_rect(Rect2(posts[i] + 1, top + 1, 1, base - top - 2), POST.lightened(0.3))
		ci.draw_circle(Vector2(posts[i] + 2, top), 2.5, POST.lightened(0.15))
	# Red panels under the low deck, the "window" panel at the top of the tower.
	SuburbArt.box(ci, Rect2(LOW_DECK.position.x + 6, LOW_DECK.end.y, LOW_DECK.size.x - 12, 26), Color("d83a34"))
	for k in 3:
		ci.draw_rect(Rect2(LOW_DECK.position.x + 6, LOW_DECK.end.y + 8 + k * 6, LOW_DECK.size.x - 12, 1), Color("a82a24"))
	SuburbArt.box(ci, Rect2(HIGH_DECK.position.x + 6, HIGH_DECK.position.y - 14, HIGH_DECK.size.x - 12, 12), Color("f2c23a"))
	# The blue rail over the tower.
	ci.draw_line(Vector2(HIGH_DECK.position.x + 4, HIGH_DECK.position.y - 18), Vector2(HIGH_DECK.end.x - 4, HIGH_DECK.position.y - 18),
			BAR_BLUE, 2.0)
	# Grey beams from the low deck up to the tower and from the tower down to the net deck.
	ci.draw_line(Vector2(LOW_DECK.end.x, LOW_DECK.position.y - 10), Vector2(HIGH_DECK.position.x, HIGH_DECK.position.y - 10), POST, 5.0)
	ci.draw_line(Vector2(HIGH_DECK.end.x, HIGH_DECK.position.y - 10), Vector2(NET_DECK.position.x + 3, NET_DECK.position.y + 2), POST, 5.0)
	# The rope net under the tower, between the decks.
	var net := Rect2(LOW_DECK.end.x + 4, HIGH_DECK.end.y + 6, NET_DECK.position.x - LOW_DECK.end.x - 8, base - HIGH_DECK.end.y - 20)
	var rope := Color("c8644a")
	var x := net.position.x
	while x <= net.end.x:
		ci.draw_line(Vector2(x, net.position.y), Vector2(x + 6, net.end.y), rope, 1.0)
		x += 10.0
	var y := net.position.y
	while y <= net.end.y:
		ci.draw_line(Vector2(net.position.x, y), Vector2(net.end.x, y + 3), rope, 1.0)
		y += 10.0
	# The blue fireman's pole off the tower.
	ci.draw_line(Vector2(HIGH_DECK.get_center().x, HIGH_DECK.position.y - 18), Vector2(HIGH_DECK.get_center().x, base), BAR_BLUE, 2.0)
	# The slide off the net deck, down onto the sand.
	var s0 := Vector2(NET_DECK.end.x, NET_DECK.position.y + 2)
	var s1 := Vector2(NET_DECK.end.x + 46, base - 4)
	ci.draw_line(s0, s1, SuburbArt.OUTLINE, 8.0)
	ci.draw_line(s0, s1, Color("4a4e56"), 6.0)
	ci.draw_line(s0 + Vector2(0, -3), s1 + Vector2(0, -3), Color("f2c23a"), 2.0)
	ci.draw_line(s1, s1 + Vector2(10, 2), Color("4a4e56"), 6.0)


## In front of the fighters: the red bike racks with bikes, and the big tree's leaves at the top-left.
func _draw_front(ci) -> void:
	var base := FLOOR.position.y
	for k in 4:
		var bx := -232.0 + k * 20.0
		ci.draw_arc(Vector2(bx, base - 8), 7, PI, TAU, 8, Color("d83a34"), 2.0)
		_bike(ci, Vector2(bx + 4, base), [Color("2a2a30"), Color("e04040"), Color("3a4a72"), Color("f4f1e6")][k])
	SuburbArt.trunk(ci, Vector2(-548, 180), 300, 20, Color("5a4a3a"))
	SuburbArt.canopy(ci, Vector2(-520, -150), 70, Color("4f8a3c"), 3)


func _bike(ci, at: Vector2, frame_col: Color) -> void:
	var rear := at + Vector2(-7, -6)
	var front := at + Vector2(7, -6)
	ci.draw_arc(rear, 5.5, 0, TAU, 12, INK, 1.0)
	ci.draw_arc(front, 5.5, 0, TAU, 12, INK, 1.0)
	var seat := at + Vector2(-3, -14)
	var bars := at + Vector2(5, -16)
	ci.draw_polyline(PackedVector2Array([rear, seat + Vector2(0, 2), front, at + Vector2(-1, -6), rear]), frame_col, 1.5)
	ci.draw_line(at + Vector2(-1, -6), seat, frame_col, 1.5)
	ci.draw_line(front, bars, frame_col, 1.5)
	ci.draw_rect(Rect2(seat + Vector2(-2, -1), Vector2(5, 2)), INK)
	ci.draw_rect(Rect2(bars + Vector2(-2, -1), Vector2(4, 1)), INK)


# --- Platforms ----------------------------------------------------------------------

## Grey square schoolyard tiles on the left, sand on the right with a grassy edge, earth below.
func _paint_floor(ci, r: Rect2) -> void:
	SuburbArt.soil(ci, Rect2(r.position.x, r.position.y + 8, r.size.x, r.size.y - 8), 17, Color("7a5e44"))
	# The tiles sit on a bed of sand under the schoolyard.
	var bed_cut := SAND_X - r.get_center().x
	ci.draw_rect(Rect2(r.position.x, r.position.y + 9, bed_cut - r.position.x, 4), Color("b8a684"))
	ci.draw_rect(Rect2(r.position.x, r.position.y + 13, bed_cut - r.position.x, 1), Color("8a7a5c"))
	var cut := SAND_X - r.get_center().x
	var tiles := Rect2(r.position.x, r.position.y, cut - r.position.x, 8)
	ci.draw_rect(tiles, TILE)
	var x := tiles.position.x
	while x < tiles.end.x:
		ci.draw_rect(Rect2(x, tiles.position.y + 1, 1, 7), TILE.darkened(0.2))
		x += 14.0
	ci.draw_rect(Rect2(tiles.position.x, tiles.position.y + 4, tiles.size.x, 1), TILE.darkened(0.15))
	ci.draw_rect(Rect2(tiles.position.x, tiles.position.y, tiles.size.x, 1), TILE.lightened(0.2))
	var sand := Rect2(cut, r.position.y, r.end.x - cut, 8)
	ci.draw_rect(sand, SAND)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	for i in 120:
		var p := Vector2(rng.randf_range(sand.position.x, sand.end.x - 2), sand.position.y + rng.randi_range(1, 6)).floor()
		ci.draw_rect(Rect2(p, Vector2(2, 1)), SAND.darkened(0.12) if i % 2 else SAND.lightened(0.1))
	for i in 24:   # tufts of grass poking through
		var gx := rng.randf_range(sand.position.x, sand.end.x - 4)
		ci.draw_rect(Rect2(gx, sand.position.y - 2, 1, 3), GRASS)
		ci.draw_rect(Rect2(gx + 2, sand.position.y - 1, 1, 2), GRASS.lightened(0.15))
	ci.draw_rect(Rect2(cut - 2, r.position.y, 4, 8), Color("8a8c8e"))   # the kerb between tiles and sand
	ci.draw_rect(Rect2(r.position.x, r.position.y + 8, r.size.x, 1), SuburbArt.OUTLINE)
	SuburbArt.frame(ci, r, SuburbArt.OUTLINE)


func _paint_roof_edge(ci, r: Rect2) -> void:
	SuburbArt.box(ci, r, Color("e8ecf0"))
	ci.draw_rect(Rect2(r.position.x + 1, r.end.y - 2, r.size.x - 2, 1), Color("9aa3ad"))


func _paint_canopy(ci, r: Rect2) -> void:
	SuburbArt.box(ci, r, NAVY)
	ci.draw_rect(Rect2(r.position.x + 1, r.position.y + 1, r.size.x - 2, 1), NAVY_LIT)
	ci.draw_rect(Rect2(r.get_center().x - 3, r.end.y, 6, 2), Color("f4f1c8"))   # the lamp under it


func _paint_bars(ci, r: Rect2) -> void:
	# Three blue bars at falling heights; the top one is the platform.
	var down := FLOOR.position.y - BARS.get_center().y
	for k in 3:
		var x := r.position.x + k * r.size.x / 2.0
		SuburbArt.box(ci, Rect2(x - 1.5, -1, 3, down + 1), BAR_BLUE)
	SuburbArt.box(ci, Rect2(r.position.x, -2, r.size.x, 3), BAR_BLUE)
	ci.draw_rect(Rect2(r.position.x + 1, -2, r.size.x - 2, 1), BAR_BLUE.lightened(0.35))
	SuburbArt.box(ci, Rect2(r.position.x + r.size.x / 2.0, 12, r.size.x / 2.0, 3), BAR_BLUE)


func _paint_arch(ci, r: Rect2) -> void:
	_ruin_bricks(ci, r.grow_individual(0, 2, 0, 0), 7)
	# A ragged, broken top edge.
	for k in 6:
		ci.draw_rect(Rect2(r.position.x + 4 + k * 13, r.position.y - 4 + (k % 2) * 2, 7, 3), BRICK.darkened(0.1))


func _paint_deck(ci, r: Rect2, col: Color) -> void:
	SuburbArt.box(ci, r, Color("4a4e56"))
	ci.draw_rect(Rect2(r.position.x + 1, r.position.y + 1, r.size.x - 2, 1), Color("7a7e86"))
	ci.draw_rect(Rect2(r.position.x + 4, r.end.y, r.size.x - 8, 2), col.darkened(0.2))


func _paint_kiln_ring(ci, r: Rect2) -> void:
	_ruin_bricks(ci, r, 11)
	ci.draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 3), Color("9a8476"))
	SuburbArt.shade_wall(ci, r, -1.0, 1.5)
	for side: float in [r.position.x - 1.0, r.end.x + 1.0]:   # tufts growing against it
		for k in 6:
			ci.draw_line(Vector2(side - 5 + k * 2, r.end.y), Vector2(side - 8 + k * 3.2, r.end.y - 5 - (k * 5) % 6),
					GRASS.darkened(0.12 * (k % 3)), 1.3)


func _paint_kiln_top(ci, r: Rect2) -> void:
	SuburbArt.box(ci, r, Color("7a5a4a"))
	ci.draw_rect(Rect2(r.position.x + 2, r.position.y - 3, r.size.x - 4, 3), Color("6a4a3e"))
