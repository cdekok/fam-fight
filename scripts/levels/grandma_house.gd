class_name GrandmaHouse
extends Level
## Grandma's house in Hem (from the photos), in winter: the old brick house with its green wooden upper storey
## and wide white gable boards, the red van under the pergola on the driveway, a garden with a cherry tree and a
## mosaic garden ball, a tall hedge at the back, and the narrow ditch along the garden running out into the flat
## polder past the iron farm gate. Everything under snow, the ditch frozen over, the windows lit and a candle
## arch in the upstairs window. Snow falling.
##   The frozen ditch: it lies in a dip between snowy banks, and its ice has a "traction" meta like the rink at
##   IJsbaan Venhuizen: you skid in, glide across and struggle out.
##   The sled: an old wooden sled stands on top of the snow heap in the meadow (see Sled). Pick it up to sit on it,
##   ride it down the heap, across the meadow, swoop through the ditch and up the other bank into the garden,
##   flattening whoever's in the way. The ditch is a half-pipe: a sled that dips into it swings back and forth.
##   Snowballs: the snow piles in the garden and the meadow keep making snowballs; the snowmen burst into them.
##   Droppie: grandma's black cat lives here (see Droppie). She sits about, naps and hops between her spots; rush
##   at her and she hisses and runs off, walk up calmly and Pick up to pet her for a few HP.
##   Platforms: the van's roof and the pergola over it, the flower box under the upstairs window, the dormer and
##   the ridge of the roof, a branch of the cherry tree, the top bar of the farm gate.
## Past the van and past the end of the snow heap is a ring-out.

const GROUND_Y := 110.0
const BOTTOM := 210.0
const ICE_Y := 140.0
## The surface, left to right: the garden, down the bank into the ditch, up the far bank, the meadow, up the
## snow heap and along its top.
const LEFT_TOP := [Vector2(-524, 110), Vector2(-112, 110), Vector2(-92, 118), Vector2(-66, 140)]
const ICE := Rect2(-66, 140, 132, 70)
const RIGHT_TOP := [Vector2(66, 140), Vector2(92, 118), Vector2(112, 110), Vector2(296, 110), Vector2(330, 98),
		Vector2(372, 68), Vector2(406, 50), Vector2(524, 50)]

const VAN := Rect2(-514, 74, 70, 36)
const PERGOLA := Rect2(-522, 32, 92, 6)
const FLOWER_BOX := Rect2(-392, 18, 66, 5)
const DORMER := Rect2(-290, -44, 40, 6)
const RIDGE := Rect2(-364, -106, 28, 5)
const BRANCH := Rect2(-206, 4, 56, 5)
const GATE := Rect2(148, 80, 96, 4)

const HOUSE_L := -432.0
const HOUSE_R := -270.0
const SIDE_R := -224.0
const BRICK_TOP := 50.0
const EAVE := -18.0
const PEAK := Vector2(-351, -100)
const TREE_X := -176.0

const ICE_TRACTION := 0.15
const SLED_HOME := Vector2(452, 50)
const PILE_REFILL := 1.4
const PILES := [Vector2(-362, 110), Vector2(262, 110)]

const SNOW := Color("f4f7fb")
const SNOW_SHADE := Color("c8d6e4")
const SNOW_BLUE := Color("dbe5ef")
const ICE_COL := Color("b8cad6")
const ICE_LIGHT := Color("d6e4ee")
const ICE_DARK := Color("8aa2b4")
const BRICK := Color("8e4a3a")
const BRICK_DARK := Color("6e382c")
const MORTAR := Color("b48a78")
const GREEN := Color("2f5e48")
const GREEN_DARK := Color("234838")
const WHITE_TRIM := Color("f2f0ea")
const WARM := Color("f2c46a")
const WARM_LIT := Color("f8dc96")
const VAN_RED := Color("c8302a")
const WOOD := Color("7a5a3e")
const BARK := Color("5a4a42")
const HEDGE := Color("2a4a34")
const INK := Color("241a18")

var _t := 0.0
var _sled: Sled
var _droppie: Droppie
var _pile_balls: Array = [null, null]
var _pile_timers: Array[float] = [0.0, 0.0]
var _snow_art: Node2D
var _live_art: Array[Node2D] = []


func build() -> void:
	spawns = [Vector2(-200, 70), Vector2(282, 70), Vector2(-320, 70), Vector2(120, 70)]
	drop_range = Vector2(-430, 440)
	light_dir = Vector2(0.4, -0.9)   # the low winter sun on the right
	rim_color = Color(1.0, 0.9, 0.82)
	rim_strength = 0.3
	ambient = Color(0.92, 0.94, 1.0)
	_build_backdrop()
	add_art(_draw_neighbour, -9)
	add_art(_draw_hedge, -8)
	_live_art.append(add_art(_draw_house, -7))
	add_art(_draw_tree, -7)
	add_art(_draw_gate, -6)
	_live_art.append(add_art(_draw_garden, -3))
	_add_ground(LEFT_TOP, -1)
	var ice := add_platform(ICE, _paint_ice)
	ice.set_meta("traction", ICE_TRACTION)
	var slick := PhysicsMaterial.new()
	slick.friction = 0.02   # ragdolls and dropped things slide too
	ice.physics_material_override = slick
	_add_ground(RIGHT_TOP, 1)
	add_platform(VAN, _paint_van)
	add_platform(PERGOLA, _paint_pergola, -4, true)
	add_platform(FLOWER_BOX, _paint_flower_box, -4, true)
	add_platform(DORMER, _paint_dormer, -4, true)
	add_platform(RIDGE, _paint_ridge, -4, true)
	add_platform(BRANCH, _paint_branch, -4, true)
	add_platform(GATE, _paint_gate_bar, -4, true)
	add_art(_draw_piles, -3)
	# (keep the spawn points clear: a fighter dropped onto a prop's edge gets flung off it)
	add_destructible(Destructible.Kind.CRATE, Vector2(-410, GROUND_Y))       # grandma's firewood
	add_destructible(Destructible.Kind.BIN, Vector2(-276, GROUND_Y))        # the green bin by the side wall
	add_destructible(Destructible.Kind.SNOWMAN, Vector2(-140, GROUND_Y))
	add_destructible(Destructible.Kind.SNOWMAN, Vector2(498, 50))
	add_destructible(Destructible.Kind.CONE, Vector2(-20, ICE_Y))           # someone left a cone on the ice
	_sled = Sled.new()
	_sled.level = self
	_sled.position = SLED_HOME
	add_child(_sled)
	_droppie = Droppie.new()
	_droppie.level = self
	# Her spots: [left end, right end, a high safe spot to flee to].
	_droppie.perches = [
		[Vector2(FLOWER_BOX.position.x + 4, FLOWER_BOX.position.y), Vector2(FLOWER_BOX.end.x - 4, FLOWER_BOX.position.y), false],
		[Vector2(VAN.position.x + 4, VAN.position.y), Vector2(VAN.end.x - 22, VAN.position.y), false],
		[Vector2(PERGOLA.position.x + 6, PERGOLA.position.y), Vector2(PERGOLA.end.x - 6, PERGOLA.position.y), true],
		[Vector2(DORMER.position.x + 4, DORMER.position.y), Vector2(DORMER.end.x - 4, DORMER.position.y), true],
		[Vector2(RIDGE.position.x + 6, RIDGE.position.y), Vector2(RIDGE.end.x - 6, RIDGE.position.y), true],
		[Vector2(BRANCH.position.x + 6, BRANCH.position.y + 1), Vector2(BRANCH.end.x - 10, BRANCH.position.y + 1), true],
		[Vector2(-226, 52), Vector2(20, 52), true],                              # the top of the hedge
		[Vector2(-400, GROUND_Y), Vector2(-196, GROUND_Y), false],               # the garden
		[Vector2(GATE.position.x + 4, GATE.position.y), Vector2(GATE.end.x - 4, GATE.position.y), false],
	]
	add_child(_droppie)
	_droppie.reset(0)
	_snow_art = add_art(_draw_snowfall, 7)


func reset_round() -> void:
	super.reset_round()
	_sled.reset()
	_droppie.reset(0)
	_pile_balls = [null, null]
	for i in _pile_timers.size():
		_pile_timers[i] = 0.3 + i * 0.2


func _process(delta: float) -> void:
	_t += delta
	_snow_art.queue_redraw()
	for art in _live_art:   # the twinkling lights and the candle arch
		art.queue_redraw()


func _physics_process(delta: float) -> void:
	_refill_piles(delta)


## A solid stretch of ground along `top` (left to right) down to BOTTOM. Slopes work: the fighters' and the sled's
## ground rays follow them.
func _add_ground(top: Array, seed_value: int) -> void:
	var body := StaticBody2D.new()
	body.collision_layer = Fighter.WORLD_LAYER
	body.collision_mask = 0
	var pts := PackedVector2Array(top)
	pts.append(Vector2(top[-1].x, BOTTOM))
	pts.append(Vector2(top[0].x, BOTTOM))
	var shape := CollisionPolygon2D.new()
	shape.polygon = pts
	body.add_child(shape)
	var art := Node2D.new()
	art.z_index = -4
	art.draw.connect(_paint_ground.bind(art, PackedVector2Array(top), pts, seed_value))
	body.add_child(art)
	add_child(body)


# --- Snow piles -------------------------------------------------------------------

## Each pile keeps one snowball ready on top. Once it's taken (or knocked away), a new one appears shortly after.
func _refill_piles(delta: float) -> void:
	if arena == null:
		return
	for i in PILES.size():
		var ball: SnowballWeapon = _pile_balls[i] if is_instance_valid(_pile_balls[i]) else null
		var at: Vector2 = PILES[i] + Vector2(0, -6)
		if ball and ball.holder == null and ball.global_position.distance_to(at) < 14.0:
			continue
		_pile_balls[i] = null
		_pile_timers[i] -= delta
		if _pile_timers[i] > 0.0:
			continue
		_pile_timers[i] = PILE_REFILL
		var w := SnowballWeapon.new()
		w.melts = false
		w.position = at
		arena.add_child(w)
		if arena.has_method("_on_hit_landed"):
			w.hit_landed.connect(arena._on_hit_landed)
		_pile_balls[i] = w
		Vfx.sparks(self, at, SNOW, 3, 50.0, Vector2(0, -1))


func _draw_piles(ci: CanvasItem) -> void:
	for p: Vector2 in PILES:
		var mound := PackedVector2Array([p + Vector2(-16, 0), p + Vector2(-12, -5), p + Vector2(-5, -8),
				p + Vector2(4, -7), p + Vector2(11, -4), p + Vector2(16, 0)])
		SuburbArt.poly(ci, mound, SNOW)
		ci.draw_rect(Rect2(p + Vector2(-10, -3), Vector2(18, 2)), SNOW_SHADE)
		for k in 3:   # spare snowballs packed into the side of the pile
			ci.draw_circle(p + Vector2(-11 + k * 9, -2), 3.0, SuburbArt.OUTLINE)
			ci.draw_circle(p + Vector2(-11 + k * 9, -2), 2.4, Color.WHITE)


# --- Backdrop -----------------------------------------------------------------------

func _build_backdrop() -> void:
	_layer(0.0, -30, _draw_sky)
	_layer(0.15, -29, _draw_far_polder, SuburbArt.haze_material(Color("e6e4e6"), 0.45, 0.2, -60.0, 100.0, 0.35))
	_layer(0.4, -28, _draw_farms, SuburbArt.haze_material(Color("e6e4e6"), 0.3, 0.1, -60.0, 100.0, 0.25))
	_layer(0.7, -27, _draw_near_field)


func _layer(scroll: float, z: int, painter: Callable, mat: Material = null) -> Node2D:
	var layer := Parallax2D.new()
	layer.scroll_scale = Vector2(scroll, scroll)
	layer.z_index = z
	add_child(layer)
	var canvas := Node2D.new()
	canvas.material = mat
	canvas.draw.connect(painter.bind(canvas))
	layer.add_child(canvas)
	return canvas


## A pale winter afternoon: high grey-blue overcast warming to peach at the horizon, the low sun behind thin cloud.
func _draw_sky(ci: CanvasItem) -> void:
	SuburbArt.sky(ci, Color("8f9cb2"), Color("c4cad6"), Color("f0dcd0"), 90.0)
	SuburbArt.glow(ci, Vector2(380, 20), 220, Color(1.0, 0.88, 0.74, 0.5), 12)
	ci.draw_circle(Vector2(380, 20), 13, Color(1.0, 0.96, 0.88, 0.8))
	# Big soft heaps of cloud like in the photos, greyer now and heavy with snow.
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	for i in 18:
		var at := Vector2(rng.randf_range(-1200, 1200), rng.randf_range(-340, -40))
		var s := rng.randf_range(0.8, 1.8)
		var light := clampf((at.y + 340.0) / 300.0, 0.0, 1.0)
		SuburbArt.cloud(ci, at, s, Color("9aa4b4").lerp(Color("d8d4d8"), light), Color("c8ccd6").lerp(Color("f4ece6"), light))


## The flat snowy polder of the photos, all the way to a low horizon: rows of trees, farms and greenhouses far off.
func _draw_far_polder(ci: CanvasItem) -> void:
	SuburbArt.gradient(ci, Rect2(-1600, 92, 3200, 140), [[0.0, Color("e0e4ea")], [1.0, Color("eff2f6")]])
	ci.draw_rect(Rect2(-1600, 232, 3200, 500), Color("eff2f6"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 14
	var x := -1500.0
	while x < 1500.0:   # the tree line along the horizon: bare crowns, grey-brown
		var w := rng.randf_range(30, 90)
		var h := rng.randf_range(6, 16)
		ci.draw_rect(Rect2(x, 92 - h, w, h), Color("8a8486"))
		for k in int(w / 6.0):
			ci.draw_circle(Vector2(x + k * 6.0 + 3.0, 92 - h), rng.randf_range(2.5, 5.0), Color("8a8486"))
		x += w + rng.randf_range(10, 120)
	for k in 9:   # farms: a barn, a house with a red roof (the one on the horizon in the photo), greenhouses
		var fx := -1300.0 + k * 300.0 + rng.randf_range(-60, 60)
		ci.draw_rect(Rect2(fx, 82, 34, 10), Color("6a6e74"))
		ci.draw_rect(Rect2(fx - 2, 80, 38, 3), SNOW)
		ci.draw_rect(Rect2(fx + 44, 84, 12, 8), Color("a06048"))
		SuburbArt.poly(ci, PackedVector2Array([Vector2(fx + 42, 84), Vector2(fx + 50, 78), Vector2(fx + 58, 84)]), SNOW,
				Color("8a7a7a"))
		ci.draw_rect(Rect2(fx + 70, 86, 50, 6), Color("c8d2da"))
	for k in 6:   # frozen ditches running across the fields, wider closer by
		var dy := 98.0 + k * k * 2.6
		ci.draw_rect(Rect2(-1600, roundf(dy), 3200, 1 + k / 3), Color("b4c2d0"))
		ci.draw_rect(Rect2(-1600, roundf(dy) + 1 + k / 3, 3200, 1), Color.WHITE)


## Closer: the farm sheds with snowy roofs on the right, a row of bare poplars, the greenhouse from the photo.
func _draw_farms(ci: CanvasItem) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 6
	for i in 16:
		var tx := -700.0 + i * 96.0 + rng.randf_range(-30, 30)
		_bare_tree(ci, Vector2(tx, 104), rng.randf_range(60, 110), rng, Color("7a6e6a"))
	# The long shed with a corrugated snowy roof.
	var shed := Rect2(140, 70, 180, 34)
	ci.draw_rect(shed, Color("5a6a62"))
	SuburbArt.poly(ci, PackedVector2Array([Vector2(shed.position.x - 6, 72), Vector2(shed.position.x + 10, 56),
			Vector2(shed.end.x - 10, 56), Vector2(shed.end.x + 6, 72)]), SNOW, Color("9aa8b4"))
	for k in 6:
		ci.draw_rect(Rect2(shed.position.x + 12 + k * 28, 80, 16, 16), Color("48564e"))
	# The little greenhouse peeking over the hedge.
	var gh := Rect2(-90, 84, 60, 20)
	ci.draw_rect(gh, Color("c8d4dc"))
	SuburbArt.poly(ci, PackedVector2Array([Vector2(gh.position.x, gh.position.y), Vector2(gh.get_center().x, gh.position.y - 10),
			Vector2(gh.end.x, gh.position.y)]), Color("e4ecf2"), Color("9aa8b4"))
	for k in 6:
		ci.draw_rect(Rect2(gh.position.x + k * 10, gh.position.y, 1, gh.size.y), Color("9aa8b4"))
	SuburbArt.gradient(ci, Rect2(-1000, 100, 2000, 80), [[0.0, Color("e6eaf0")], [1.0, Color("f0f3f6")]])
	ci.draw_rect(Rect2(-1000, 180, 2000, 400), Color("f0f3f6"))


## The near edge of the meadow behind the gate: a barbed-wire fence along a frozen ditch and pollard willows.
func _draw_near_field(ci: CanvasItem) -> void:
	ci.draw_rect(Rect2(-1000, 96, 2000, 3), Color("b4c2d0"))   # a frozen ditch far behind
	ci.draw_rect(Rect2(-1000, 99, 2000, 1), Color.WHITE)
	var x := -900.0
	while x < 900.0:
		ci.draw_line(Vector2(x, 102), Vector2(x, 88), Color("6a5a4c"), 2.0)
		ci.draw_rect(Rect2(x - 1, 87, 2, 1), SNOW)
		x += 42.0
	for y in [91.0, 96.0]:
		ci.draw_line(Vector2(-900, y), Vector2(900, y), Color(0.3, 0.28, 0.26, 0.6), 1.0)
	for wx in [-620.0, 210.0, 560.0]:   # knotwilgen: stubby trunks with a fist of thin shoots
		ci.draw_rect(Rect2(wx - 4, 66, 8, 36), Color("5a4e46"))
		ci.draw_circle(Vector2(wx, 66), 7, Color("5a4e46"))
		ci.draw_rect(Rect2(wx - 6, 60, 12, 3), SNOW)
		for k in 9:
			var a := -PI / 2.0 + (k - 4) * 0.18
			ci.draw_line(Vector2(wx, 62), Vector2(wx, 62) + Vector2(cos(a), sin(a)) * (26.0 + (k % 3) * 6.0), Color("6a5a4c"), 1.0)
	ci.draw_rect(Rect2(-1000, 102, 2000, 400), Color("f2f5f8"))


func _bare_tree(ci: CanvasItem, base: Vector2, h: float, rng: RandomNumberGenerator, bark := BARK) -> void:
	ci.draw_line(base, base + Vector2(0, -h), bark, 3.0)
	for k in 7:
		var y := base.y - h * rng.randf_range(0.35, 0.95)
		var side := 1.0 if k % 2 else -1.0
		var len := rng.randf_range(12, 26) * (1.0 - (base.y - y) / h * 0.4)
		var tip := Vector2(base.x + side * len, y - len * 0.9)
		ci.draw_line(Vector2(base.x, y), tip, bark, 1.5)
		ci.draw_line(tip.lerp(Vector2(base.x, y), 0.5), tip.lerp(Vector2(base.x, y), 0.5) + Vector2(side * 6, -8), bark, 1.0)
		ci.draw_line(Vector2(base.x, y) + Vector2(side * 2, -1), tip + Vector2(0, -1), Color(SNOW, 0.7), 1.0)


# --- The house and the garden ----------------------------------------------------

## The neighbours' house behind on the left (in the first photo): brick, a tiled roof under snow, a smoking chimney.
func _draw_neighbour(ci: CanvasItem) -> void:
	var r := Rect2(-600, 20, 190, 90)
	ci.draw_rect(r, BRICK_DARK)
	for y in range(int(r.position.y) + 4, int(r.end.y), 5):
		ci.draw_rect(Rect2(r.position.x, y, r.size.x, 1), Color(0, 0, 0, 0.12))
	var roof := PackedVector2Array([Vector2(r.position.x - 8, r.position.y), Vector2(r.position.x + 30, -40),
			Vector2(r.end.x - 20, -40), Vector2(r.end.x + 8, r.position.y)])
	SuburbArt.poly(ci, roof, Color("5a4a46"))
	ci.draw_colored_polygon(PackedVector2Array([Vector2(r.position.x - 6, r.position.y - 3), Vector2(r.position.x + 31, -42),
			Vector2(r.end.x - 21, -42), Vector2(r.end.x + 6, r.position.y - 3), Vector2(r.end.x - 30, r.position.y - 8),
			Vector2(r.position.x + 30, r.position.y - 6)]), SNOW_BLUE)
	SuburbArt.box(ci, Rect2(r.position.x + 60, -62, 16, 24), BRICK)   # the chimney
	ci.draw_rect(Rect2(r.position.x + 58, -64, 20, 3), SNOW)
	for k in 4:   # wood smoke curling away
		var rise := fmod(_t * 12.0 + k * 14.0, 56.0)
		ci.draw_circle(Vector2(r.position.x + 68 + rise * 0.6 + sin(_t + k) * 3.0, -66 - rise), 4.0 + rise * 0.12,
				Color(0.85, 0.85, 0.88, 0.5 * (1.0 - rise / 56.0)))
	SuburbArt.window(ci, Rect2(r.position.x + 20, 50, 26, 22), WHITE_TRIM)
	ci.draw_rect(Rect2(r.position.x + 22, 52, 22, 18), Color(WARM, 0.8))


## The tall conifer hedge at the back of the garden, along the ditch (the second photo), with snow on top.
func _draw_hedge(ci: CanvasItem) -> void:
	var x0 := -236.0
	var x1 := 40.0
	var top := 54.0
	ci.draw_rect(Rect2(x0, top, x1 - x0, GROUND_Y - top + 30), HEDGE)
	var x := x0
	var k := 0
	while x < x1:   # the clipped top, a little uneven, under a fat layer of snow
		var bump := 2.0 + (k * 7 % 4)
		ci.draw_circle(Vector2(x + 6, top + 2), 7.0 + bump * 0.5, HEDGE)
		ci.draw_circle(Vector2(x + 6, top - 1), 6.0 + bump * 0.5, SNOW)
		x += 12.0
		k += 1
	ci.draw_rect(Rect2(x0, top - 1, x1 - x0, 6), SNOW)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 220:   # the texture of needles, and snow caught in it
		var p := Vector2(rng.randf_range(x0, x1), rng.randf_range(top + 4, GROUND_Y + 20)).floor()
		ci.draw_rect(Rect2(p, Vector2(2, 1)), HEDGE.lightened(0.15) if i % 3 else Color(SNOW, 0.6))
	for end_x in [x0, x1]:   # the rounded ends
		ci.draw_circle(Vector2(end_x, top + 30), 30, HEDGE)
		ci.draw_circle(Vector2(end_x, top + 4), 8, SNOW)


## Grandma's house, the gable end toward us: red-brown brick downstairs, dark green boards upstairs and in the
## gable, wide white boards along the roof. On the right we see a strip of the long side: the snow-covered roof
## with the dormer on it, the drainpipe. Big lit windows with the blinds half down, a candle arch upstairs and
## a string of lights under the gutter.
func _draw_house(ci: CanvasItem) -> void:
	# The long side, in shade: brick, green boards, the snowy roof plane rising back to the ridge.
	var side_top := EAVE - 4.0
	ci.draw_rect(Rect2(HOUSE_R, BRICK_TOP, SIDE_R - HOUSE_R, GROUND_Y - BRICK_TOP), BRICK_DARK)
	ci.draw_rect(Rect2(HOUSE_R, side_top, SIDE_R - HOUSE_R, BRICK_TOP - side_top), GREEN_DARK)
	for y in range(int(side_top) + 4, int(BRICK_TOP), 5):
		ci.draw_rect(Rect2(HOUSE_R, y, SIDE_R - HOUSE_R, 1), Color(0, 0, 0, 0.18))
	var roof := PackedVector2Array([PEAK + Vector2(0, -4), PEAK + Vector2(48, -8), Vector2(SIDE_R + 6, side_top - 2),
			Vector2(HOUSE_R + 4, EAVE)])
	SuburbArt.poly(ci, roof, SNOW)
	ci.draw_colored_polygon(PackedVector2Array([PEAK + Vector2(10, 4), PEAK + Vector2(46, -2), Vector2(SIDE_R, side_top - 4),
			Vector2(HOUSE_R + 14, EAVE - 6)]), SNOW_BLUE)
	ci.draw_rect(Rect2(HOUSE_R + 2, side_top - 2, SIDE_R - HOUSE_R + 4, 3), WHITE_TRIM)   # the gutter
	_icicles(ci, HOUSE_R + 4, SIDE_R + 4, side_top + 1)
	SuburbArt.window(ci, Rect2(HOUSE_R + 12, 64, 14, 34), WHITE_TRIM)
	ci.draw_rect(Rect2(HOUSE_R + 14, 66, 10, 30), Color(WARM, 0.75))
	# The dormer's cheek and window (its flat top is a platform: _paint_dormer).
	var dormer := Rect2(DORMER.position.x + 2, DORMER.end.y, DORMER.size.x - 6, 20)
	SuburbArt.box(ci, dormer, GREEN_DARK)
	SuburbArt.box(ci, Rect2(dormer.position.x + 6, dormer.position.y + 4, dormer.size.x - 12, dormer.size.y - 8), WHITE_TRIM)
	ci.draw_rect(Rect2(dormer.position.x + 8, dormer.position.y + 6, dormer.size.x - 16, dormer.size.y - 12), Color(WARM, 0.7))
	ci.draw_rect(Rect2(dormer.position.x - 2, dormer.end.y - 2, dormer.size.x + 4, 3), SNOW)

	# The gable end: brick downstairs.
	var brick := Rect2(HOUSE_L, BRICK_TOP, HOUSE_R - HOUSE_L, GROUND_Y - BRICK_TOP)
	ci.draw_rect(brick, BRICK)
	var row := 0
	for y in range(int(BRICK_TOP), int(GROUND_Y), 4):
		ci.draw_rect(Rect2(brick.position.x, y, brick.size.x, 1), MORTAR)
		var x := brick.position.x + (5.0 if row % 2 else 0.0)
		while x < brick.end.x:
			ci.draw_rect(Rect2(x, y + 1, 1, 3), Color(MORTAR, 0.6))
			x += 10.0
		row += 1
	# The green boards upstairs and in the gable: overlapping planks, a light edge on each.
	var gable := PackedVector2Array([Vector2(HOUSE_L, BRICK_TOP), Vector2(HOUSE_L, EAVE), PEAK, Vector2(HOUSE_R, EAVE),
			Vector2(HOUSE_R, BRICK_TOP)])
	ci.draw_colored_polygon(gable, GREEN)
	for y in range(int(PEAK.y) + 6, int(BRICK_TOP), 5):
		var half := (HOUSE_R - HOUSE_L) / 2.0
		if y < EAVE:
			half *= (y - PEAK.y) / (EAVE - PEAK.y)
		ci.draw_rect(Rect2(PEAK.x - half, y, half * 2.0, 1), GREEN.lightened(0.12))
		ci.draw_rect(Rect2(PEAK.x - half, y + 3, half * 2.0, 1), GREEN_DARK)
	ci.draw_rect(Rect2(HOUSE_L, BRICK_TOP, HOUSE_R - HOUSE_L, 2), GREEN_DARK)   # the boards' shadow on the brick
	ci.draw_polyline(gable, SuburbArt.OUTLINE, 1.0)
	# The wide white gable boards, snow piled on top of them.
	for side: float in [-1.0, 1.0]:
		var eave := Vector2(HOUSE_L - 8 if side < 0.0 else HOUSE_R + 8, EAVE + 6)
		var top := PEAK + Vector2(0, -6)
		var n := (top - eave).orthogonal().normalized() * side * -1.0
		SuburbArt.poly(ci, PackedVector2Array([eave, top, top + n * 7.0, eave + n * 7.0]), WHITE_TRIM)
		ci.draw_line(eave + n * 8.0, top + n * 8.0, SNOW, 3.0)
	# The big window downstairs with the blinds half down, warm light behind.
	var win := Rect2(HOUSE_L + 26, 64, 74, 34)
	SuburbArt.box(ci, win.grow(3), WHITE_TRIM)
	ci.draw_rect(win, WARM)
	ci.draw_rect(Rect2(win.position.x, win.position.y, win.size.x, 14), Color("e4e0d4"))
	for y in range(int(win.position.y) + 2, int(win.position.y) + 14, 2):
		ci.draw_rect(Rect2(win.position.x, y, win.size.x, 1), Color("c4c0b4"))
	for x in [win.position.x + 18, win.position.x + 52]:
		ci.draw_rect(Rect2(x, win.position.y, 3, win.size.y), WHITE_TRIM)
	ci.draw_rect(Rect2(win.position.x + 4, win.position.y + 20, 8, 12), Color("3f7a32"))   # a plant on the sill
	ci.draw_rect(Rect2(win.position.x - 4, win.end.y + 3, win.size.x + 8, 3), BRICK_DARK)  # the brick sill
	ci.draw_rect(Rect2(win.position.x - 4, win.end.y + 2, win.size.x + 8, 1), SNOW)
	# The window upstairs, with an electric candle arch in it.
	var up := Rect2(FLOWER_BOX.position.x + 6, -8, 52, 24)
	SuburbArt.box(ci, up.grow(3), WHITE_TRIM)
	ci.draw_rect(up, Color("4a5a6a"))
	ci.draw_rect(Rect2(up.get_center().x - 1, up.position.y, 3, up.size.y), WHITE_TRIM)
	var arch := Vector2(up.get_center().x, up.end.y - 2)
	for k in 7:
		var a := PI + k * PI / 6.0
		var c := arch + Vector2(cos(a) * 20.0, sin(a) * 14.0)
		ci.draw_line(c, c + Vector2(0, 4), Color("f4f1e6"), 2.0)
		var flick := 0.8 + 0.2 * sin(_t * 9.0 + k * 1.7)
		ci.draw_circle(c + Vector2(0, -1), 3.0, Color(1.0, 0.85, 0.5, 0.25 * flick))
		ci.draw_circle(c + Vector2(0, -1), 1.2, Color(1.0, 0.92, 0.6, flick))
	# The drainpipe down the corner, and the bare climbers on their trellises either side of the window.
	SuburbArt.box(ci, Rect2(HOUSE_R - 5, EAVE + 2, 3, GROUND_Y - EAVE - 2), WHITE_TRIM)
	for tx in [win.position.x - 16, win.end.x + 8]:
		SuburbArt.box(ci, Rect2(tx, 60, 8, 50), Color(0, 0, 0, 0), Color("8a6a4a"))
		var rng := RandomNumberGenerator.new()
		rng.seed = int(tx)
		for k in 8:
			var p := Vector2(tx + rng.randf_range(0, 8), rng.randf_range(62, 108))
			ci.draw_line(p, p + Vector2(rng.randf_range(-5, 5), rng.randf_range(-8, 2)), Color("6a5442"), 1.0)
	# A string of lights under the gable boards.
	_string_lights(ci, Vector2(HOUSE_L + 2, EAVE + 4), PEAK + Vector2(0, 8), 7.0, 0, 2.0)
	_string_lights(ci, PEAK + Vector2(0, 8), Vector2(HOUSE_R - 2, EAVE + 4), 7.0, 2, 2.0)


func _icicles(ci: CanvasItem, x0: float, x1: float, y: float) -> void:
	var x := x0
	var k := 0
	while x < x1:
		var len := 3.0 + (k * 7 % 5)
		ci.draw_colored_polygon(PackedVector2Array([Vector2(x, y), Vector2(x + 2, y), Vector2(x + 1, y + len)]), Color("dff0fa"))
		x += 7.0
		k += 1


## A sagging string of warm-white and coloured bulbs from `a` to `b`, `gap` px apart; they twinkle.
func _string_lights(ci: CanvasItem, a: Vector2, b: Vector2, gap: float, offset: int, sag := 4.0) -> void:
	var count := maxi(2, int(a.distance_to(b) / gap))
	var pts := PackedVector2Array()
	for i in count + 1:
		var k := float(i) / count
		pts.append(a.lerp(b, k) + Vector2(0, sin(k * PI) * sag))
	ci.draw_polyline(pts, Color("2a2a30"), 1.0)
	var cols := [Color("fff2c8"), Color("ffd34a"), Color("ff6a4a"), Color("fff2c8")]
	for i in pts.size():
		var col: Color = cols[(i + offset) % cols.size()]
		var on := 0.6 + 0.4 * sin(_t * 2.5 + i * 1.3)
		ci.draw_circle(pts[i] + Vector2(0, 1.5), 3.0, Color(col, 0.2 * on))
		ci.draw_circle(pts[i] + Vector2(0, 1.5), 1.2, col.darkened(0.4 * (1.0 - on)))


## The cherry tree (pink in spring in the photo), now bare with snow along its branches, a bird feeder hanging
## from it. Its lowest big branch is a platform (_paint_branch).
func _draw_tree(ci: CanvasItem) -> void:
	var base := Vector2(TREE_X, GROUND_Y)
	SuburbArt.poly(ci, PackedVector2Array([base + Vector2(-7, 0), base + Vector2(-4, -60), base + Vector2(4, -60),
			base + Vector2(8, 0)]), BARK)
	var limbs := [[Vector2(-2, -56), Vector2(-40, -110)], [Vector2(2, -60), Vector2(34, -120)],
			[Vector2(0, -60), Vector2(4, -140)], [Vector2(-20, -84), Vector2(-62, -96)], [Vector2(18, -90), Vector2(58, -100)],
			[Vector2(-30, -98), Vector2(-36, -134)], [Vector2(24, -104), Vector2(16, -146)]]
	for l in limbs:
		var a: Vector2 = base + l[0]
		var b: Vector2 = base + l[1]
		ci.draw_line(a, b, SuburbArt.OUTLINE, 5.0)
		ci.draw_line(a, b, BARK, 3.0)
		ci.draw_line(a + Vector2(0, -2), b + Vector2(0, -2), SNOW, 1.5)
		for k in 4:   # twigs
			var p := a.lerp(b, 0.3 + k * 0.18)
			var side := 1.0 if k % 2 else -1.0
			ci.draw_line(p, p + Vector2(side * 9, -10), BARK, 1.0)
			ci.draw_line(p + Vector2(0, -1), p + Vector2(side * 6, -8), Color(SNOW, 0.8), 1.0)
	# The bird feeder: a little wooden house on a string, a robin on it.
	var hang := base + Vector2(18, -90)
	var sway := sin(_t * 1.3) * 2.0
	var feeder := hang + Vector2(sway, 22)
	ci.draw_line(hang, feeder, INK, 1.0)
	SuburbArt.box(ci, Rect2(feeder.x - 5, feeder.y, 10, 8), WOOD)
	SuburbArt.poly(ci, PackedVector2Array([feeder + Vector2(-7, 1), feeder + Vector2(0, -4), feeder + Vector2(7, 1)]), SNOW)
	ci.draw_circle(feeder + Vector2(6, 10), 2.4, Color("6a4a3a"))
	ci.draw_circle(feeder + Vector2(7, 11), 1.4, Color("e05a2a"))   # the robin's red breast


## The garden in front: the mosaic garden ball on its stump, snow-covered shrubs, the bench, and the bank of the
## ditch with frozen reeds sticking up out of the ice.
func _draw_garden(ci: CanvasItem) -> void:
	# The mosaic ball (from the first photo), glinting.
	var ball := Vector2(-322, 98)
	SuburbArt.box(ci, Rect2(ball.x - 6, ball.y + 4, 12, 8), Color("8a6a4a"))
	ci.draw_circle(ball, 7.5, SuburbArt.OUTLINE)
	var tiles := [Color("3a6ac8"), Color("e8c23a"), Color("c83a4a"), Color("3aa86a"), Color("f4f1e6")]
	for k in 14:
		var a := k * 2.4
		var r := 2.0 + (k % 3) * 1.6
		ci.draw_circle(ball + Vector2(cos(a), sin(a)) * r, 1.8, tiles[k % tiles.size()])
	ci.draw_arc(ball, 6.5, PI * 1.1, PI * 1.6, 6, Color.WHITE, 1.0)
	ci.draw_rect(Rect2(ball.x - 5, ball.y - 7, 10, 2), SNOW)
	# Shrubs under snow along the house.
	for sx in [-308.0, -228.0]:
		ci.draw_circle(Vector2(sx, GROUND_Y - 4), 9, HEDGE)
		ci.draw_circle(Vector2(sx + 8, GROUND_Y - 3), 7, HEDGE)
		ci.draw_circle(Vector2(sx + 1, GROUND_Y - 9), 7, SNOW)
		ci.draw_circle(Vector2(sx + 9, GROUND_Y - 7), 5, SNOW)
	# Reeds frozen into the edges of the ditch.
	for rx in [-72.0, -62.0, -56.0, 54.0, 60.0, 70.0]:
		var by := ICE_Y if absf(rx) < 66.0 else ICE_Y - 4.0
		for k in 3:
			var tip := Vector2(rx + (k - 1) * 3.0 + sin(_t * 1.5 + rx + k) * 0.8, by - 16.0 - k * 4.0)
			ci.draw_line(Vector2(rx + (k - 1) * 1.5, by), tip, Color("a89668"), 1.0)
		ci.draw_rect(Rect2(rx - 1, by - 22, 2, 5), Color("6a4a2e"))   # a bulrush head
		ci.draw_rect(Rect2(rx - 1, by - 23, 2, 1), SNOW)


## The galvanised farm gate between the garden and the meadow (the second photo), with its wooden posts.
func _draw_gate(ci: CanvasItem) -> void:
	for px in [GATE.position.x - 2, GATE.end.x + 2]:
		SuburbArt.box(ci, Rect2(px - 4, GATE.position.y - 6, 8, GROUND_Y - GATE.position.y + 6), Color("8a7458"))
		ci.draw_rect(Rect2(px - 4, GATE.position.y - 8, 8, 3), SNOW)
	var bars := Color("a8b0b8")
	for k in 4:
		var y := GATE.position.y + 7.0 + k * 6.0
		ci.draw_line(Vector2(GATE.position.x, y), Vector2(GATE.end.x, y), bars, 1.5)
		ci.draw_line(Vector2(GATE.position.x, y - 1), Vector2(GATE.end.x, y - 1), Color(SNOW, 0.6), 1.0)
	for x in [GATE.position.x + 30, GATE.position.x + 62]:
		ci.draw_line(Vector2(x, GATE.position.y), Vector2(x, GATE.position.y + 26), bars, 1.5)


## Snow drifting down over everything, a little sideways.
func _draw_snowfall(ci: CanvasItem) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 91
	var area := view_rect.grow(40)
	for i in 150:
		var fall := rng.randf_range(16, 38)
		var x0 := rng.randf_range(area.position.x, area.end.x)
		var y0 := rng.randf_range(0, area.size.y)
		var y := area.position.y + fmod(y0 + _t * fall, area.size.y)
		var x := wrapf(x0 + sin(_t * 0.8 + i) * 8.0 - _t * 5.0, area.position.x, area.end.x)
		var big := i % 5 == 0
		ci.draw_rect(Rect2(Vector2(x, y).floor(), Vector2(2, 2) if big else Vector2(1, 1)), Color(1, 1, 1, 0.85 if big else 0.6))


# --- Platforms ----------------------------------------------------------------------

## Snowy ground along `top`: frozen earth below, a thick layer of snow following the surface.
func _paint_ground(ci: CanvasItem, top: PackedVector2Array, body: PackedVector2Array, seed_value: int) -> void:
	ci.draw_colored_polygon(body, Color("5e5048"))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 40
	var x0 := top[0].x
	var x1 := top[top.size() - 1].x
	for i in 60:   # stones and roots in the frozen earth
		var p := Vector2(rng.randf_range(x0, x1), rng.randf_range(GROUND_Y + 14, BOTTOM))
		if Geometry2D.is_point_in_polygon(p, body):
			ci.draw_rect(Rect2(p.floor(), Vector2(rng.randi_range(2, 4), 1)), Color("4a3e38") if i % 2 else Color("766860"))
	# The snow: a band 10 deep along the surface, a blue shade at its bottom edge.
	var snow := PackedVector2Array(top)
	for i in range(top.size() - 1, -1, -1):
		snow.append(top[i] + Vector2(0, 10))
	ci.draw_colored_polygon(snow, SNOW)
	var shade := PackedVector2Array()
	for p in top:
		shade.append(p + Vector2(0, 7))
	ci.draw_polyline(shade, SNOW_SHADE, 2.0)
	for i in top.size() - 1:   # footprints and lumps
		var a := top[i]
		var b := top[i + 1]
		for k in int(a.distance_to(b) / 14.0):
			var p := a.lerp(b, rng.randf()) + Vector2(0, rng.randi_range(2, 5))
			ci.draw_rect(Rect2(p.floor(), Vector2(3, 1)), SNOW_SHADE)
	var edge := PackedVector2Array()
	for p in top:
		edge.append(p + Vector2(0, 10))
	ci.draw_polyline(edge, SuburbArt.OUTLINE, 1.0)
	ci.draw_polyline(top, Color.WHITE, 1.0)


## The frozen ditch: pale ice criss-crossed with scratches and cracks, dark water and weeds under it.
func _paint_ice(ci: CanvasItem, r: Rect2) -> void:
	SuburbArt.gradient(ci, r, [[0.0, Color("5a7a8c")], [0.35, Color("34505e")], [1.0, Color("16242e")]])
	var wrng := RandomNumberGenerator.new()
	wrng.seed = 22
	for i in 10:   # weeds frozen at the bottom of the ditch
		var wx := wrng.randf_range(r.position.x + 4, r.end.x - 4)
		var wh := wrng.randf_range(8, 22)
		ci.draw_line(Vector2(wx, r.end.y - 1), Vector2(wx + wrng.randf_range(-3, 3), r.end.y - wh), Color("2a4a3a"), 1.0)
	for i in 3:   # a couple of fish down there, keeping still
		var f := Vector2(wrng.randf_range(r.position.x + 12, r.end.x - 20), r.position.y + wrng.randf_range(28, 50))
		ci.draw_rect(Rect2(f.floor(), Vector2(6, 2)), Color(0.5, 0.6, 0.62, 0.4))
	var top := Rect2(r.position.x, r.position.y, r.size.x, 10)
	ci.draw_rect(top, ICE_COL)
	ci.draw_rect(Rect2(top.position.x, top.position.y, top.size.x, 1), Color.WHITE)
	ci.draw_rect(Rect2(top.position.x, top.position.y + 1, top.size.x, 2), ICE_LIGHT)
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	for i in 18:   # skate and sled scratches
		var a := Vector2(rng.randf_range(top.position.x, top.end.x - 20), top.position.y + rng.randf_range(2, 9))
		ci.draw_line(a, a + Vector2(rng.randf_range(8, 26), rng.randf_range(-1.5, 1.5)), Color(1, 1, 1, rng.randf_range(0.25, 0.6)), 1.0)
	for i in 3:
		ci.draw_rect(Rect2(rng.randf_range(top.position.x + 6, top.end.x - 40), top.position.y + 3, rng.randf_range(16, 30), 2),
				Color(1, 1, 1, 0.55))
	# A white crack branching across.
	var c := Vector2(top.position.x + 40, top.position.y + 2)
	for k in 5:
		var n := c + Vector2(rng.randf_range(6, 12), rng.randf_range(-1.5, 2.5))
		ci.draw_line(c, n, Color(1, 1, 1, 0.7), 1.0)
		if k % 2 == 0:
			ci.draw_line(c, c + Vector2(rng.randf_range(-3, 3), 5), Color(1, 1, 1, 0.5), 1.0)
		c = n
	ci.draw_rect(Rect2(r.position.x, r.position.y + 10, r.size.x, 6), ICE_DARK)
	ci.draw_rect(Rect2(r.position.x, r.position.y + 16, r.size.x, 1), SuburbArt.OUTLINE)
	ci.draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 1), SuburbArt.OUTLINE)


## The red van on the drive, snow on its roof and bonnet (its roof is the platform).
func _paint_van(ci: CanvasItem, r: Rect2) -> void:
	var body := Rect2(r.position.x, r.position.y + 2, r.size.x, r.size.y - 9)
	SuburbArt.poly(ci, PackedVector2Array([body.position, Vector2(body.end.x - 18, body.position.y),
			Vector2(body.end.x - 4, body.position.y + 14), Vector2(body.end.x, body.position.y + 16), body.end,
			Vector2(body.position.x, body.end.y)]), VAN_RED)
	ci.draw_rect(Rect2(body.position.x + 1, body.position.y + 1, body.size.x - 22, 2), VAN_RED.lightened(0.25))
	# Windows: the long side window and the windscreen.
	SuburbArt.box(ci, Rect2(body.position.x + 6, body.position.y + 4, 26, 10), Color("2e3a48"))
	SuburbArt.poly(ci, PackedVector2Array([Vector2(body.end.x - 32, body.position.y + 4), Vector2(body.end.x - 19, body.position.y + 4),
			Vector2(body.end.x - 8, body.position.y + 14), Vector2(body.end.x - 32, body.position.y + 14)]), Color("3a4a5a"))
	ci.draw_line(Vector2(body.end.x - 30, body.position.y + 6), Vector2(body.end.x - 24, body.position.y + 12),
			Color(1, 1, 1, 0.35), 1.0)
	ci.draw_rect(Rect2(body.position.x + 36, body.position.y + 4, 1, body.size.y - 6), VAN_RED.darkened(0.3))   # the sliding door
	ci.draw_rect(Rect2(body.position.x + 2, body.end.y - 6, body.size.x - 2, 4), Color("3a3a40"))   # the bumper strip
	ci.draw_rect(Rect2(body.end.x - 4, body.position.y + 18, 3, 3), Color("fff2c8"))   # a headlight
	for wx in [body.position.x + 14, body.end.x - 14]:
		ci.draw_circle(Vector2(wx, body.end.y), 7, SuburbArt.OUTLINE)
		ci.draw_circle(Vector2(wx, body.end.y), 6, Color("2a2a30"))
		ci.draw_circle(Vector2(wx, body.end.y), 3, Color("9aa3ad"))
	# Snow on the roof and the bonnet.
	ci.draw_colored_polygon(PackedVector2Array([Vector2(r.position.x - 1, r.position.y + 3), Vector2(r.position.x + 3, r.position.y - 1),
			Vector2(r.end.x - 20, r.position.y - 1), Vector2(r.end.x - 17, r.position.y + 3)]), SNOW)
	ci.draw_line(Vector2(body.end.x - 7, body.position.y + 13), Vector2(body.end.x, body.position.y + 16), SNOW, 2.0)


## The wooden pergola over the drive: two beams on posts, a bare grape vine on it, snow along the top.
func _paint_pergola(ci: CanvasItem, r: Rect2) -> void:
	for px in [r.position.x + 6, r.end.x - 14]:   # the posts, down to the drive
		SuburbArt.box(ci, Rect2(px, r.end.y, 4, GROUND_Y - PERGOLA.end.y), WOOD)
	SuburbArt.box(ci, r, WOOD.lightened(0.1))
	var x := r.position.x + 4
	while x < r.end.x - 4:
		ci.draw_rect(Rect2(x, r.position.y + 1, 1, r.size.y - 2), WOOD.darkened(0.3))
		x += 10.0
	ci.draw_rect(Rect2(r.position.x + 1, r.position.y - 2, r.size.x - 2, 3), SNOW)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for k in 10:   # the vine's bare tendrils hanging down
		var p := Vector2(rng.randf_range(r.position.x + 4, r.end.x - 4), r.end.y)
		ci.draw_line(p, p + Vector2(rng.randf_range(-4, 4), rng.randf_range(6, 14)), Color("6a5442"), 1.0)


## The white sill under the upstairs window with a box of fir sprigs and a red bow.
func _paint_flower_box(ci: CanvasItem, r: Rect2) -> void:
	SuburbArt.box(ci, r, WHITE_TRIM)
	var box := Rect2(r.position.x + 6, r.position.y - 5, r.size.x - 12, 5)
	SuburbArt.box(ci, box, Color("8a5a3a"))
	for k in 9:
		var x := box.position.x + 2 + k * 6
		SuburbArt.poly(ci, PackedVector2Array([Vector2(x - 3, box.position.y), Vector2(x, box.position.y - 6), Vector2(x + 3, box.position.y)]),
				Color("2f6a3a"), Color(0, 0, 0, 0))
	ci.draw_circle(Vector2(box.get_center().x, box.position.y - 1), 2.0, Color("d83a34"))
	ci.draw_rect(Rect2(r.position.x + 1, r.position.y - 1, r.size.x - 2, 1), SNOW)


## The dormer's flat white top, deep in snow.
func _paint_dormer(ci: CanvasItem, r: Rect2) -> void:
	SuburbArt.box(ci, r, WHITE_TRIM)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(r.position.x - 1, r.position.y + 1), Vector2(r.position.x + 3, r.position.y - 4),
			Vector2(r.end.x - 4, r.position.y - 4), Vector2(r.end.x + 1, r.position.y + 1)]), SNOW)
	_icicles(ci, r.position.x + 3, r.end.x - 3, r.end.y)


## The top of the gable: the white boards meet under a cap of snow.
func _paint_ridge(ci: CanvasItem, r: Rect2) -> void:
	ci.draw_colored_polygon(PackedVector2Array([Vector2(r.position.x, r.end.y), Vector2(r.position.x + 4, r.position.y),
			Vector2(r.end.x - 4, r.position.y), Vector2(r.end.x, r.end.y)]), SNOW)
	ci.draw_line(Vector2(r.position.x + 4, r.position.y), Vector2(r.end.x - 4, r.position.y), Color.WHITE, 1.0)


## The cherry tree's lowest big branch, reaching out over the garden.
func _paint_branch(ci: CanvasItem, r: Rect2) -> void:
	var a := Vector2(r.end.x + 2, r.end.y + 4)
	var b := Vector2(r.position.x, r.position.y + 2)
	ci.draw_line(a, b, SuburbArt.OUTLINE, 6.0)
	ci.draw_line(a, b, BARK, 4.0)
	ci.draw_line(a + Vector2(0, -2), b + Vector2(0, -2), SNOW, 2.0)
	for k in 3:
		var p := a.lerp(b, 0.3 + k * 0.25)
		ci.draw_line(p, p + Vector2(-6, -9), BARK, 1.0)


## The gate's top bar: a galvanised tube with a line of snow on it.
func _paint_gate_bar(ci: CanvasItem, r: Rect2) -> void:
	ci.draw_line(Vector2(r.position.x, r.position.y + 2), Vector2(r.end.x, r.position.y + 2), Color("6a7078"), 3.0)
	ci.draw_line(Vector2(r.position.x, r.position.y + 1.5), Vector2(r.end.x, r.position.y + 1.5), Color("c4ccd4"), 1.5)
	ci.draw_line(Vector2(r.position.x + 2, r.position.y), Vector2(r.end.x - 2, r.position.y), SNOW, 1.5)
