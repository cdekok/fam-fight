class_name IjsbaanVenhuizen
extends Level
## The ice rink of the IJsvereniging Venhuizen at Christmas (from the photo): a big flooded field frozen over
## under a grey winter sky, snowy banks on both sides, white flags on tall poles and floodlights, bare trees all
## round, the church spire over the village roofs on the left and the long greenhouses on the right. Orange cones
## on the ice, benches with bags and sledges along the bank.
## Christmas: string lights everywhere, a big tree in the middle of the rink with a star on top, presents under
## it, a "koek en zopie" stand (hot chocolate and pea soup) on the right bank, a snowman on each bank, and snow
## falling.
##   Slippery ice: the rink's floor has a "traction" meta (Fighter.traction()), so on the ice you speed up and
##   slow down slowly, glide on when you let go, slide a long way when you're hit, and turning hard at speed can
##   put you on your bum. The banks and the snow ridge in the middle have normal grip.
##   Snowballs: the snow piles on the banks and on the ridge keep making snowballs (pick one up, attack throws
##   it). A snowball only pushes you back, but on the ice a push is a long slide... The snowmen burst into
##   snowballs when smashed.
##   Christmas hats: everybody wears one; a heavy hit, a hit on the head or a KO knocks it off (ChristmasHats).
##   Smash it up: the Christmas tree takes a real beating, then topples over onto the ice ("TIMBER!"), flattening
##   whoever is skating where it lands and taking the star platform down with it. There are also fire baskets
##   that go up in embers, a sledge full of presents (a weapon inside), the snowmen, the presents and the cones.
## Past either bank is a ring-out (the ditch).

const LEFT_BANK := Rect2(-500, 110, 180, 70)
const ICE := Rect2(-320, 110, 650, 70)
const RIGHT_BANK := Rect2(330, 110, 170, 70)
const RIDGE := Rect2(-56, 98, 112, 12)           # the ploughed snow ridge in the middle of the rink
const CLUBHOUSE := Rect2(-492, 46, 144, 64)      # the ice club's wooden clubhouse
const CLUB_ROOF := Rect2(-498, 42, 156, 8)       # its snowy roof: one jump from the bank
const STAND := Rect2(354, 48, 126, 62)           # the koek-en-zopie stand
const STAND_ROOF := Rect2(350, 44, 134, 7)       # its striped canopy
const BANNER_L := Rect2(-252, -4, 172, 6)        # banners strung between the flagpoles, a double jump off the ice
const BANNER_R := Rect2(80, -4, 172, 6)
const LAMP_L := Rect2(-284, -64, 44, 6)          # the floodlight heads: one jump from the banners
const LAMP_R := Rect2(240, -64, 44, 6)
const STAR := Rect2(-14, -70, 28, 6)             # the star on top of the Christmas tree

const ICE_TRACTION := 0.15
const PILE_REFILL := 1.4                         # a fresh snowball sits on a pile this long after one is taken
const PILES := [Vector2(-346, 110), Vector2(344, 110), Vector2(30, 98)]
const CONES := [-200.0, -100.0, 120.0, 230.0]

const TREE_HALF := 54.0                          # half the width of the tree's bottom tier
const TREE_FALL_TIME := 0.8                      # how long it takes to topple
const TREE_DOWN := PI / 2.0 + 0.33 + 0.07        # radians: a cone on its side (+ its slope), tip down on the ice
const TREE_LENGTH := 236.0                       # how far along the ice it reaches from the trunk once down
const TREE_SLAM_DAMAGE := 16.0
const TREE_SLAM_KNOCK := Vector2(260, -420)

const SKY_TOP := Color("9aa6b4")
const SKY_LOW := Color("dfe3e8")
const SNOW := Color("f4f7fb")
const SNOW_SHADE := Color("c8d6e4")
const ICE_COL := Color("b8cad6")
const ICE_LIGHT := Color("d6e4ee")
const ICE_DARK := Color("8aa2b4")
const WOOD := Color("5a3e2c")
const WOOD_LIT := Color("72523a")
const POLE := Color("e8ecf0")
const INK := Color("241a18")
const LIGHTS := [Color("ff4a4a"), Color("ffd34a"), Color("4ad06a"), Color("4aa8ff"), Color("ff8ad8")]

var _t := 0.0
var _pile_balls: Array = [null, null, null]      # the snowball waiting on each pile
var _pile_timers: Array[float] = [0.0, 0.0, 0.0]
var _lights_art: Array[Node2D] = []
var _far_art: Node2D
var _snow_art: Node2D
var _hats: ChristmasHats
var _tree: Destructible
var _star: StaticBody2D
var _tree_art: Node2D
var _moving_art: Array[Node2D] = []
var _lights_step := -1
var _tree_state := []
var _tree_angle := 0.0                           # 0 upright, +- tipped over to the right / left
var _tree_dir := 1.0
var _tree_fall := -1.0                           # seconds into the fall; -1 when not falling
var _tree_feller: Node


func build() -> void:
	spawns = [Vector2(-420, 10), Vector2(420, 10), Vector2(-160, 70), Vector2(160, 70)]
	drop_range = Vector2(-440, 440)
	light_dir = Vector2(-0.3, -0.95)
	rim_color = Color(0.86, 0.93, 1.0)
	rim_strength = 0.3
	mood = "winter"
	ambient = Color(0.93, 0.95, 1.0)
	_build_backdrop()
	add_art(_draw_bank_back, -8)
	# The lights on these only change three times a second (and the tree when it's hit), so they're redrawn
	# then and baked in between (see _process); what moves all the time (steam, flags) is drawn on its own.
	add_art(_draw_clubhouse, -7)
	add_art(_draw_stand, -7)
	_lights_art.append(add_art(_draw_hut_lights, -7))
	_tree_art = add_art(_draw_tree, -7)
	_lights_art.append(_tree_art)
	_lights_art.append(add_art(_draw_poles, -6))
	_moving_art.append(add_art(_draw_steam, -7))
	_moving_art.append(add_art(_draw_flags, -6))
	add_platform(LEFT_BANK, _paint_bank)
	var ice := add_platform(ICE, _paint_ice)
	ice.set_meta("traction", ICE_TRACTION)
	var slick := PhysicsMaterial.new()
	slick.friction = 0.02   # ragdolls and dropped snowballs slide too
	ice.physics_material_override = slick
	add_platform(RIGHT_BANK, _paint_bank)
	add_platform(RIDGE, _paint_ridge, -4, true)
	add_platform(CLUB_ROOF, _paint_snow_roof, -4, true)
	add_platform(STAND_ROOF, _paint_canopy, -4, true)
	add_platform(BANNER_L, _paint_banner.bind("IJSVERENIGING VENHUIZEN", Color("2f5fb8")), -4, true)
	add_platform(BANNER_R, _paint_banner.bind("PRETTIGE KERSTDAGEN!", Color("c8323a")), -4, true)
	add_platform(LAMP_L, _paint_lamp, -4, true)
	add_platform(LAMP_R, _paint_lamp, -4, true)
	_star = add_platform(STAR, _paint_star_top, -4, true)
	add_art(_draw_light_pools, -3)
	add_art(_draw_piles, -3)
	_tree = add_destructible(Destructible.Kind.TREE, Vector2(STAR.get_center().x, RIDGE.position.y))
	_tree.smashed.connect(_on_tree_smashed)
	_tree.restored.connect(_on_tree_restored)
	# (keep the bank spawns at x = -420 / 420 clear: a fighter dropped onto a prop's edge gets flung off it)
	add_destructible(Destructible.Kind.FIRE_BASKET, Vector2(-486, LEFT_BANK.position.y))
	add_destructible(Destructible.Kind.SNOWMAN, Vector2(-456, LEFT_BANK.position.y))
	add_destructible(Destructible.Kind.BIN, Vector2(-388, LEFT_BANK.position.y))
	add_destructible(Destructible.Kind.SLEDGE, Vector2(380, RIGHT_BANK.position.y))
	add_destructible(Destructible.Kind.FIRE_BASKET, Vector2(448, RIGHT_BANK.position.y))
	add_destructible(Destructible.Kind.SNOWMAN, Vector2(474, RIGHT_BANK.position.y))
	add_destructible(Destructible.Kind.PRESENT, Vector2(-34, RIDGE.position.y))
	add_destructible(Destructible.Kind.PRESENT, Vector2(-6, RIDGE.position.y))
	for cx: float in CONES:
		add_destructible(Destructible.Kind.CONE, Vector2(cx, ICE.position.y))
	var sun := SunLight.new()   # the low sun, raking in from the right
	sun.origin = Vector2(640, -430)
	sun.direction = Vector2(-0.55, 1.0)
	sun.color = Color(1.0, 0.86, 0.74)
	sun.strength = 0.06
	sun.shafts = 6
	add_child(sun)
	_snow_art = add_art(_draw_snowfall, 7)
	_hats = ChristmasHats.new(self)
	add_child(_hats)


func reset_round() -> void:
	super.reset_round()
	_hats.reset_round()
	_pile_balls = [null, null, null]
	for i in _pile_timers.size():
		_pile_timers[i] = 0.3 + i * 0.2


func _process(delta: float) -> void:
	_t += delta
	_snow_art.queue_redraw()
	redraw_ambient([_far_art] + _moving_art)   # skaters far away, steam, waving flags
	var step := int(_t * 3.0)   # the lights chase in steps
	var tree_state := [_tree_angle, _tree.hp, _tree.broken, _tree.flashing(), _tree.wobble()]
	if step != _lights_step or tree_state[2] != _tree_state[2]:
		for art in _lights_art:
			art.queue_redraw()
	elif tree_state != _tree_state:   # shaking, flashing, losing baubles, falling over
		_tree_art.queue_redraw()
	_lights_step = step
	_tree_state = tree_state


func _physics_process(delta: float) -> void:
	_refill_piles(delta)
	_topple_tree(delta)


# --- The Christmas tree -----------------------------------------------------------------

## Smashed: it starts to topple away from the blow. The star goes with it, so whoever stands up there drops.
func _on_tree_smashed(dir: Vector2, by: Node) -> void:
	_tree_dir = signf(dir.x) if absf(dir.x) > 0.01 else (1.0 if randf() < 0.5 else -1.0)
	_tree_fall = 0.0
	_tree_feller = by
	_star.get_child(0).set_deferred("disabled", true)
	_star.visible = false
	Audio.play_at("whoosh_big", _tree.global_position, -2.0, 0.6)


## A new round: the tree stands again, star and all.
func _on_tree_restored() -> void:
	_tree_angle = 0.0
	_tree_fall = -1.0
	_tree_feller = null
	_star.get_child(0).set_deferred("disabled", false)
	_star.visible = true


## The fall speeds up like a real one, and ends with a slam along the ice.
func _topple_tree(delta: float) -> void:
	if _tree_fall < 0.0:
		return
	_tree_fall += delta
	var k := minf(_tree_fall / TREE_FALL_TIME, 1.0)
	_tree_angle = _tree_dir * TREE_DOWN * k * k
	if k >= 1.0:
		_tree_fall = -1.0
		_tree_slam()


## Everybody under the tree where it comes down is flattened and sent sliding (whoever felled it is spared), and
## props there take the hit too.
func _tree_slam() -> void:
	var trunk := Vector2(STAR.get_center().x, RIDGE.position.y)
	var near := trunk.x + _tree_dir * TREE_HALF * 0.6
	var far := trunk.x + _tree_dir * TREE_LENGTH
	var zone := Rect2(minf(near, far), ICE.position.y - 60.0, absf(far - near), 64.0)
	var by := _tree_feller as Fighter
	for f: Fighter in fighters():
		if not is_instance_valid(f) or f.torso == null or not f.alive or f == by or (by and by.spares(f)):
			continue
		if not zone.has_point(f.torso.global_position):
			continue
		f.take_hit(TREE_SLAM_DAMAGE, Vector2(_tree_dir * TREE_SLAM_KNOCK.x, TREE_SLAM_KNOCK.y), f.torso, true, by,
				Fighter.Guard.HALF)
		Vfx.sparks(self, f.torso.global_position, SNOW, 10, 220.0, Vector2(_tree_dir, -0.6))
	for i in 6:   # snow bursting off the branches all along it
		var at := Vector2(lerpf(near, far, (i + 0.5) / 6.0), ICE.position.y - 4.0)
		Vfx.dust(self, at, 4, 1.6)
		Vfx.sparks(self, at + Vector2(0, -10), SNOW, 5, 180.0, Vector2.UP)
	var mid := zone.get_center()
	blast(mid, zone.size.x * 0.5, 30.0, by)
	Vfx.comic_word(self, Vector2(far - _tree_dir * 40.0, ICE.position.y - 50.0), "KRAAK!", Color("f4f7fb"), true)
	Audio.play_at("land_heavy", mid, 0.0, 0.7)
	Audio.play_at("crack", mid, -3.0, 0.8)
	Audio.play_at("frost_poof", mid, -2.0)
	impact(3.0, mid, SNOW)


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


func _draw_piles(ci) -> void:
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
	_layer(0.15, -29, _draw_village, SuburbArt.haze_material(SKY_LOW, 0.45, 0.2, -60.0, 100.0, 0.35))
	_layer(0.4, -28, _draw_far_ice, SuburbArt.haze_material(SKY_LOW, 0.3, 0.1, -60.0, 100.0, 0.25))
	_far_art = _layer(0.4, -28, _draw_far_rink, SuburbArt.haze_material(SKY_LOW, 0.3, 0.1, -60.0, 100.0, 0.25))
	_layer(0.7, -27, _draw_far_trees)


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


## A flat, grey winter sky, a little brighter near the horizon.
func _draw_sky(ci) -> void:
	SuburbArt.sky(ci, Color("7d8aa0"), Color("b4bccb"), Color("ece2dc"), 90.0)
	# The low winter sun, a pale disc behind the overcast.
	SuburbArt.soft(ci, Vector2(470, 60), Vector2(900, 90), Color(1.0, 0.84, 0.72, 0.45))   # the glow along the horizon
	SuburbArt.glow(ci, Vector2(470, -10), 200, Color(1.0, 0.93, 0.82, 0.55), 12)
	ci.draw_circle(Vector2(470, -10), 14, Color(1.0, 0.97, 0.9, 0.7))
	# Soft layers of stratus: long flat bands of cloud, lit underneath by the sun.
	var rng := RandomNumberGenerator.new()
	rng.seed = 19
	for i in 26:
		var c := Vector2(rng.randf_range(-1200, 1200), rng.randf_range(-360, 20))
		var w := rng.randf_range(160, 380)
		var h := rng.randf_range(10, 22)
		var light := 0.5 + (c.y + 360.0) / 380.0 * 0.5
		var col := Color("8a96a8").lerp(Color("e8e2e0"), light)
		for k in 4:
			var shrink := k * 0.18
			ci.draw_rect(Rect2(c.x - w * (0.5 - shrink * 0.5), c.y - h * (0.5 - shrink * 0.3), w * (1.0 - shrink),
					h * (1.0 - shrink * 0.6)).abs(), Color(col, 0.16))
		ci.draw_rect(Rect2(c.x - w * 0.35, c.y + h * 0.3, w * 0.7, 2), Color(1.0, 0.95, 0.9, 0.18))


## Venhuizen: brick houses with snowy roofs and the church spire on the left; the long greenhouses and the farm
## sheds on the right; flat snowy polder in between.
func _draw_village(ci) -> void:
	# The flat snowy polder: lighter far off, with frozen ditches, rows of pollard willows and fence posts.
	SuburbArt.snowfield(ci, Rect2(-1600, 96, 3200, 640), 21)
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	for k in 7:   # ditches, getting wider (closer) lower down
		var dy := 104.0 + k * k * 2.2
		ci.draw_rect(Rect2(-1600, roundf(dy), 3200, 1 + k / 3), Color("b4c2d0"))
		ci.draw_rect(Rect2(-1600, roundf(dy) + 1 + k / 3, 3200, 1), Color("ffffff"))
	for k in 70:   # little willows along the ditches
		var wy := 104.0 + (k % 4) * (k % 4) * 2.2 * 2.0
		var wx := rng.randf_range(-1500, 1500)
		var wh := 3.0 + (k % 4) * 1.2
		ci.draw_rect(Rect2(roundf(wx), roundf(wy - wh), 1, wh), Color("8a807a"))
		ci.draw_circle(Vector2(wx, wy - wh), wh * 0.6, Color(0.55, 0.5, 0.48, 0.5))
	var base := 100.0
	var x := -440.0   # (this layer's x is offset: the middle of the screen is about x = 270 here)
	while x < -10.0:
		var w := rng.randf_range(46, 72)
		var h := rng.randf_range(30, 46)
		var top := base - h
		ci.draw_rect(Rect2(x, top, w, h), [Color("8a5a48"), Color("9a6a52"), Color("7a4a3a")][rng.randi() % 3])
		SuburbArt.shade_wall(ci, Rect2(x, top, w, h), 1.0)
		var roof := PackedVector2Array([Vector2(x - 3, top), Vector2(x + w / 2.0, top - w * 0.5), Vector2(x + w + 3, top)])
		SuburbArt.poly(ci, roof, Color("4a4e5a"))
		var snow := PackedVector2Array([Vector2(x - 1, top - 2), Vector2(x + w / 2.0, top - w * 0.5),
				Vector2(x + w + 1, top - 2), Vector2(x + w * 0.75, top - w * 0.22), Vector2(x + w * 0.25, top - w * 0.24)])
		ci.draw_colored_polygon(snow, SNOW)
		SuburbArt.window(ci, Rect2(roundf(x + 8), roundf(top + 10), 10, 12), Color("f4f1e6"))
		ci.draw_rect(Rect2(roundf(x + 9), roundf(top + 11), 8, 10), Color("f2c46a"))   # warm lit windows
		SuburbArt.window(ci, Rect2(roundf(x + w - 18), roundf(top + 10), 10, 12), Color("f4f1e6"))
		ci.draw_rect(Rect2(roundf(x + w * 0.5 - 4), base - 15, 8, 15), Color("3a4a42"))   # the front door
		x += w + rng.randf_range(6, 24)
	# The church: a brick nave and the tall square tower with its needle spire.
	var cx := -170.0
	ci.draw_rect(Rect2(cx - 50, 40, 90, 60), Color("8a5040"))
	for k in 3:   # tall arched windows, lit from inside
		var wx := cx - 40 + k * 22
		ci.draw_circle(Vector2(wx + 4, 60), 4, Color("f2c46a"))
		ci.draw_rect(Rect2(wx, 60, 8, 24), Color("f2c46a"))
		ci.draw_rect(Rect2(wx + 3.5, 57, 1, 27), Color("6a4030"))
	SuburbArt.shade_wall(ci, Rect2(cx - 50, 40, 90, 60), 1.0)
	SuburbArt.poly(ci, PackedVector2Array([Vector2(cx - 54, 40), Vector2(cx - 5, 6), Vector2(cx + 44, 40)]), Color("3a3e4a"))
	ci.draw_colored_polygon(PackedVector2Array([Vector2(cx - 51, 38), Vector2(cx - 5, 6), Vector2(cx + 41, 38), Vector2(cx + 20, 28),
			Vector2(cx - 5, 26), Vector2(cx - 28, 30)]), SNOW)
	SuburbArt.box(ci, Rect2(cx + 30, -30, 30, 130), Color("7a4a3a"))
	SuburbArt.shade_wall(ci, Rect2(cx + 30, -30, 30, 130), 1.0, 1.1)
	SuburbArt.box(ci, Rect2(cx + 38, -10, 14, 18), Color("f2f0e6"))   # the clock
	ci.draw_line(Vector2(cx + 45, -1), Vector2(cx + 45, -6), INK, 1.0)
	ci.draw_line(Vector2(cx + 45, -1), Vector2(cx + 48, -1), INK, 1.0)
	SuburbArt.poly(ci, PackedVector2Array([Vector2(cx + 28, -30), Vector2(cx + 45, -140), Vector2(cx + 62, -30)]),
			Color("3a3e4a"))
	ci.draw_colored_polygon(PackedVector2Array([Vector2(cx + 45, -138), Vector2(cx + 30, -32), Vector2(cx + 38, -32)]), Color(SNOW, 0.8))
	ci.draw_line(Vector2(cx + 45, -140), Vector2(cx + 45, -154), INK, 1.5)
	ci.draw_line(Vector2(cx + 40, -149), Vector2(cx + 50, -149), INK, 1.5)
	# The greenhouses and long sheds on the right.
	x = 200.0
	for k in 6:
		var w := 110.0
		var gh := Rect2(x, 70, w, 30)
		ci.draw_rect(gh, Color("c8d4dc"))
		var ridge := 0.0
		while ridge < w:
			SuburbArt.poly(ci, PackedVector2Array([Vector2(x + ridge, 70), Vector2(x + ridge + 7, 62),
					Vector2(x + ridge + 14, 70)]), Color("dce6ec"), Color("9aa8b4"))
			ridge += 14.0
		for k2 in 8:
			ci.draw_rect(Rect2(x + k2 * 14, 70, 1, 30), Color("9aa8b4"))
		x += w + 8.0
		if k == 1:   # the green farm shed with a snowy roof
			ci.draw_rect(Rect2(x, 60, 120, 40), Color("4a6a5a"))
			ci.draw_rect(Rect2(x - 4, 56, 128, 6), SNOW)
			for k2 in 6:
				ci.draw_rect(Rect2(x + 6 + k2 * 20, 70, 12, 18), Color("3a5246"))
			x += 128.0


## The far end of the rink: shining ice between two snowy edges.
func _draw_far_ice(ci) -> void:
	SuburbArt.gradient(ci, Rect2(-1400, 100, 2800, 34), [[0.0, Color("dfe8f0")], [0.5, Color("bccfde")], [1.0, Color("a9c0d4")]])
	ci.draw_rect(Rect2(-1400, 97, 2800, 4), SNOW)
	ci.draw_rect(Rect2(-1400, 101, 2800, 1), Color("9fb4c8"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	for i in 90:   # scratches and long gleams
		var p := Vector2(rng.randf_range(-1400, 1400), rng.randf_range(104, 128)).floor()
		ci.draw_rect(Rect2(p, Vector2(rng.randf_range(10, 50), 1)), Color(1, 1, 1, rng.randf_range(0.2, 0.6)))
	ci.draw_rect(Rect2(-1400, 131, 2800, 500), SNOW)


## Little skaters gliding along the far end of the rink (from the photo), and the white flags.
func _draw_far_rink(ci) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	for i in 26:
		var speed := rng.randf_range(14, 34) * (1.0 if i % 2 else -1.0)
		var x := wrapf(rng.randf_range(-900, 900) + _t * speed, -900.0, 900.0)
		var y := rng.randf_range(104, 122)
		var coat: Color = [Color("2f5fb8"), Color("c8323a"), Color("2a2a30"), Color("3f9a5a"), Color("e8c23a"),
				Color("4aa8e8")][rng.randi() % 6]
		var h := rng.randf_range(7, 10)
		var lean := 1.0 if speed > 0.0 else -1.0
		var stride := sin(_t * 3.0 + i) * 1.5
		ci.draw_rect(Rect2(x - 1.5 + lean, y - h, 3, h * 0.55), coat)
		ci.draw_circle(Vector2(x + lean * 1.5, y - h - 1.2), 1.4, Color("e8c4a8"))
		ci.draw_line(Vector2(x, y - h * 0.45), Vector2(x - lean * (1.0 + stride), y), Color("2a2a30"), 1.0)
		ci.draw_line(Vector2(x, y - h * 0.45), Vector2(x + lean * (1.0 + stride), y), Color("2a2a30"), 1.0)
	for i in 8:
		var fx := -700.0 + i * 200.0
		ci.draw_line(Vector2(fx, 98), Vector2(fx, 30), POLE, 1.5)
		var wave := sin(_t * 2.5 + i) * 2.0
		ci.draw_colored_polygon(PackedVector2Array([Vector2(fx + 1, 31), Vector2(fx + 14, 34 + wave), Vector2(fx + 13, 44 + wave),
				Vector2(fx + 1, 42)]), Color("f4f6f8"))


## Rows of bare trees (birches and poplars) with snow on the branches.
func _draw_far_trees(ci) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	SuburbArt.snowfield(ci, Rect2(-1000, 108, 2000, 420), 8)
	var spots: Array[float] = []
	for i in 22:   # their long blue shadows first, all together, so the textured quads batch
		spots.append(-900.0 + i * 84.0 + rng.randf_range(-24, 24))
		SuburbArt.soft(ci, Vector2(spots[i] - 30, 114), Vector2(44, 3.5), Color(0.4, 0.5, 0.78, 0.5))
	for tx in spots:
		SuburbArt.bare_tree(ci, Vector2(tx, 113), rng.randf_range(90, 150), rng, Color("5e5258"), Color(SNOW, 0.85))


# --- Scenery in the playing field --------------------------------------------------

## Behind the fighters on the banks: benches with bags and sledges, the grey bin and the snowy edge of the field.
func _draw_bank_back(ci) -> void:
	for bank: Rect2 in [LEFT_BANK, RIGHT_BANK]:
		SuburbArt.poly(ci, PackedVector2Array([Vector2(bank.position.x, bank.position.y), Vector2(bank.position.x, 92),
				Vector2(bank.position.x + 30, 86), Vector2(bank.end.x - 30, 88), Vector2(bank.end.x, 96),
				Vector2(bank.end.x, bank.position.y)]), SNOW, SNOW_SHADE)
	# A bench along the left bank with bags, and a wooden sledge leaning on it.
	_bench(ci, Rect2(-344, 98, 36, 12))
	ci.draw_rect(Rect2(-338, 92, 8, 6), Color("e04a8a"))
	ci.draw_rect(Rect2(-327, 93, 9, 5), Color("3a8a5a"))
	var sled := Vector2(-312, 110)
	ci.draw_line(sled, sled + Vector2(14, -12), WOOD, 2.0)
	ci.draw_line(sled + Vector2(5, 0), sled + Vector2(19, -12), WOOD, 2.0)
	ci.draw_line(sled + Vector2(-1, 1), sled + Vector2(8, 1), Color("c83a2a"), 1.5)
	_bench(ci, Rect2(304, 98, 36, 12))
	ci.draw_rect(Rect2(310, 93, 10, 5), Color("2f5fb8"))


func _bench(ci, r: Rect2) -> void:
	SuburbArt.box(ci, Rect2(r.position.x, r.position.y, r.size.x, 3), WOOD_LIT)
	ci.draw_rect(Rect2(r.position.x + 1, r.position.y - 1, r.size.x - 2, 1), SNOW)
	SuburbArt.box(ci, Rect2(r.position.x + 3, r.position.y + 3, 3, r.size.y - 3), WOOD)
	SuburbArt.box(ci, Rect2(r.end.x - 6, r.position.y + 3, 3, r.size.y - 3), WOOD)


## The ice club's clubhouse: dark wooden boards, a warm window, a wreath on the door, the club sign, lights.
func _draw_clubhouse(ci) -> void:
	var r := CLUBHOUSE
	SuburbArt.box(ci, r, WOOD)
	var x := r.position.x + 4
	while x < r.end.x:
		ci.draw_rect(Rect2(x, r.position.y + 1, 1, r.size.y - 2), WOOD.darkened(0.25))
		x += 6.0
	for k in 40:   # the grain of the boards
		var gx := r.position.x + 5 + (k * 29) % int(r.size.x - 8)
		ci.draw_rect(Rect2(gx, r.position.y + 4 + (k * 17) % 50, 1, 6), WOOD_LIT if k % 2 else WOOD.darkened(0.15))
	SuburbArt.shade_wall(ci, r, 1.0, 1.2)
	var win := Rect2(r.position.x + 12, r.position.y + 25, 40, 20)
	SuburbArt.soft(ci, win.get_center(), Vector2(44, 28), Color(1.0, 0.76, 0.36, 0.5))
	SuburbArt.box(ci, win.grow(2), Color("f4f1e6"))
	ci.draw_rect(win, Color("f2c46a"))
	ci.draw_rect(Rect2(win.position.x, win.position.y, win.size.x, 6), Color("f8dc96"))
	ci.draw_rect(Rect2(win.get_center().x, win.position.y, 1, win.size.y), Color("f4f1e6"))
	# Someone inside with a mug.
	ci.draw_circle(win.position + Vector2(10, 14), 4, Color("5a4a40"))
	ci.draw_rect(Rect2(win.position.x + 6, win.position.y + 17, 9, 5), Color("c8323a"))
	ci.draw_rect(Rect2(win.position.x + 26, win.position.y + 6, 2, 14), Color("3f7a32"))   # a little tree
	SuburbArt.poly(ci, PackedVector2Array([win.position + Vector2(21, 20), win.position + Vector2(27, 8),
			win.position + Vector2(33, 20)]), Color("3f8a3c"))
	ci.draw_rect(Rect2(win.position.x - 3, win.end.y + 2, win.size.x + 6, 2), SNOW)   # snow on the sill
	# The door with a Christmas wreath.
	var door := Rect2(r.end.x - 40, r.position.y + 18, 22, r.size.y - 18)
	SuburbArt.box(ci, door, Color("2f5a3e"))
	ci.draw_arc(door.position + Vector2(11, 12), 5, 0, TAU, 12, Color("2f7a32"), 3.0)
	ci.draw_circle(door.position + Vector2(11, 17), 1.5, Color("d83a34"))
	ci.draw_circle(door.position + Vector2(18, 26), 1.2, Color("f2c94c"))
	# The club sign over the window.
	var sign := Rect2(r.position.x + 8, r.position.y + 10, 92, 11)
	SuburbArt.box(ci, sign, Color("f4f6f8"))
	SuburbArt.sign_text(ci, sign.grow(-1), PackedStringArray(["IJSCLUB VENHUIZEN"]), Color("2f5fb8"), 7)
	# Skates hung on a nail by the door.
	ci.draw_line(Vector2(door.end.x + 6, door.position.y + 6), Vector2(door.end.x + 6, door.position.y + 14), INK, 1.0)
	ci.draw_rect(Rect2(door.end.x + 3, door.position.y + 14, 6, 3), Color("2a2a30"))
	ci.draw_line(Vector2(door.end.x + 2, door.position.y + 18), Vector2(door.end.x + 10, door.position.y + 18), Color("c4cad0"), 1.0)


## The koek-en-zopie stand: a wooden hut with a red-and-white canopy, steaming mugs, the price board, lights.
func _draw_stand(ci) -> void:
	var r := STAND
	SuburbArt.box(ci, r, Color("8a5a3a"))
	for y in range(int(r.position.y) + 5, int(r.end.y), 5):   # overlapping boards
		ci.draw_rect(Rect2(r.position.x + 1, y, r.size.x - 2, 1), Color("6a4228"))
		ci.draw_rect(Rect2(r.position.x + 1, y + 1, r.size.x - 2, 1), Color("a06c46"))
	SuburbArt.shade_wall(ci, r, -1.0)
	var hatch := Rect2(r.position.x + 8, r.position.y + 10, r.size.x - 16, 26)
	SuburbArt.gradient(ci, hatch, [[0.0, Color("9a6438")], [1.0, Color("3a2a22")]])
	SuburbArt.soft(ci, hatch.get_center() + Vector2(0, -8), Vector2(52, 22), Color(1.0, 0.76, 0.36, 0.55))
	for k in 9:   # tins and bottles on the shelf at the back
		ci.draw_rect(Rect2(hatch.position.x + 42 + k * 7, hatch.position.y + 9, 4, 6), [Color("c8323a"), Color("e8c23a"), Color("4a7a5a")][k % 3])
	ci.draw_rect(Rect2(hatch.position.x + 39, hatch.position.y + 15, hatch.size.x - 41, 1), Color("c8935a"))
	SuburbArt.frame(ci, hatch, SuburbArt.OUTLINE)
	ci.draw_rect(Rect2(hatch.position.x, hatch.position.y, hatch.size.x, 4), Color("f2c46a"))
	# The stall keeper in a Santa hat.
	var keeper := Vector2(hatch.position.x + 30, hatch.end.y - 4)
	ci.draw_rect(Rect2(keeper.x - 7, keeper.y - 8, 14, 12), Color("2f5fb8"))
	ci.draw_circle(keeper + Vector2(0, -12), 5, Color("f0c8a8"))
	SuburbArt.poly(ci, PackedVector2Array([keeper + Vector2(-6, -15), keeper + Vector2(5, -15), keeper + Vector2(8, -24)]),
			Color("d83a34"))
	ci.draw_rect(Rect2(keeper.x - 6, keeper.y - 16, 12, 2), Color.WHITE)
	ci.draw_circle(keeper + Vector2(8, -24), 1.6, Color.WHITE)
	# A big pan of pea soup steaming.
	var pan := Vector2(hatch.end.x - 26, hatch.end.y - 2)
	SuburbArt.box(ci, Rect2(pan.x - 10, pan.y - 8, 20, 8), Color("9aa3ad"))
	# The counter with mugs of hot chocolate.
	var counter := Rect2(r.position.x + 2, hatch.end.y, r.size.x - 4, 6)
	SuburbArt.box(ci, counter, Color("c8935a"))
	ci.draw_rect(Rect2(counter.position.x + 1, counter.position.y - 1, counter.size.x - 2, 1), SNOW)
	for k in 4:
		var mug := Vector2(counter.position.x + 14 + k * 12, counter.position.y)
		SuburbArt.box(ci, Rect2(mug.x - 3, mug.y - 6, 6, 6), [Color("d83a34"), Color.WHITE, Color("3f8a3c"), Color.WHITE][k])
	# The sign board on the front.
	var board := Rect2(r.position.x + 14, counter.end.y + 3, r.size.x - 28, 14)
	SuburbArt.box(ci, board, Color("2a3a2e"))
	SuburbArt.sign_text(ci, board.grow(-1), PackedStringArray(["KOEK & ZOPIE", "SNERT  CHOCOMEL"]), Color("f4f1e6"), 6)


## The chasing lights along the clubhouse's and the stand's roof (kept apart, so the huts themselves stay baked).
func _draw_hut_lights(ci) -> void:
	_string_lights(ci, Vector2(CLUBHOUSE.position.x - 2, CLUB_ROOF.end.y + 1), Vector2(CLUBHOUSE.end.x + 2, CLUB_ROOF.end.y + 1), 6.0, 0, 1.0)
	_string_lights(ci, Vector2(STAND_ROOF.position.x, STAND_ROOF.end.y + 1), Vector2(STAND_ROOF.end.x, STAND_ROOF.end.y + 1),
			6.0, 2, 1.0)


## The warm light the clubhouse, the stand and the tree throw on the snow and ice, and the shadows under the huts.
func _draw_light_pools(ci) -> void:
	SuburbArt.ground_shadow(ci, CLUBHOUSE.position.x, CLUBHOUSE.end.x, LEFT_BANK.position.y + 1, 0.3)
	SuburbArt.ground_shadow(ci, STAND.position.x, STAND.end.x, RIGHT_BANK.position.y + 1, 0.3)
	SuburbArt.soft(ci, Vector2(CLUBHOUSE.position.x + 32, LEFT_BANK.position.y + 4), Vector2(46, 6), Color(1.0, 0.74, 0.36, 0.7))
	SuburbArt.soft(ci, Vector2(STAND.get_center().x, RIGHT_BANK.position.y + 4), Vector2(54, 6), Color(1.0, 0.74, 0.36, 0.6))
	SuburbArt.soft(ci, Vector2(0, ICE.position.y + 5), Vector2(130, 6), Color(1.0, 0.86, 0.6, 0.4))


## The steam off the pea soup and the mugs on the stand (drawn over it, every frame).
func _draw_steam(ci) -> void:
	var r := STAND
	var hatch := Rect2(r.position.x + 8, r.position.y + 10, r.size.x - 16, 26)
	var pan := Vector2(hatch.end.x - 26, hatch.end.y - 2)
	for k in 3:
		var sway := sin(_t * 2.0 + k) * 2.0
		ci.draw_line(pan + Vector2(-5 + k * 5, -10), pan + Vector2(-5 + k * 5 + sway, -20), Color(1, 1, 1, 0.5), 1.5)
	var counter := Rect2(r.position.x + 2, hatch.end.y, r.size.x - 4, 6)
	for k in 4:
		var mug := Vector2(counter.position.x + 14 + k * 12, counter.position.y)
		ci.draw_line(mug + Vector2(0, -8), mug + Vector2(sin(_t * 3.0 + k) * 1.5, -13), Color(1, 1, 1, 0.45), 1.0)


## The Christmas tree in the middle of the rink, frozen into the snow ridge: snowy layers and blinking lights.
## It shakes when it's hit and loses baubles as it takes a beating; smashed, it tips over about the corner of its
## bottom tier on the side it falls to, and its lights go out.
func _draw_tree(ci) -> void:
	var cx := STAR.get_center().x
	var foot := RIDGE.position.y
	var down := _tree.broken
	var pivot := Vector2(cx + _tree_dir * TREE_HALF, foot)
	ci.draw_set_transform_matrix(Transform2D(_tree_angle, pivot + Vector2(_tree.wobble(), 0)) * Transform2D(0.0, -pivot))
	SuburbArt.box(ci, Rect2(cx - 5, foot - 16, 10, 16), Color("5a3e2c"))
	var tiers := [[foot - 14, 54.0], [foot - 50, 44.0], [foot - 84, 34.0], [foot - 114, 22.0]]
	var top := STAR.end.y - 2   # tucked in under the star's ledge
	for i in tiers.size():
		var y: float = tiers[i][0]
		var half: float = tiers[i][1]
		var peak: float = top if i == tiers.size() - 1 else tiers[i + 1][0] - 18
		var tri := PackedVector2Array([Vector2(cx - half, y), Vector2(cx, peak), Vector2(cx + half, y)])
		tri = PackedVector2Array([Vector2(cx, peak)])
		for k in 11:   # a ragged hem of drooping branches
			tri.append(Vector2(cx + half - half * 2.0 * k / 10.0, y - (0.0 if k % 2 == 0 else 5.0) + (1.0 if k in [2, 4, 6, 8] else -1.0)))
		SuburbArt.poly(ci, tri, Color("2f6a3a"))
		for k in 16:   # sprays of needles
			var v := 0.25 + 0.65 * fmod(k * 0.37, 1.0)
			var nx := cx + half * v * 0.85 * (fmod(k * 0.618, 1.0) * 2.0 - 1.0)
			var ny := lerpf(peak, y, v)
			ci.draw_line(Vector2(nx, ny), Vector2(nx + signf(nx - cx) * 3.0, ny + 3.5), Color("4a8f4e") if nx > cx else Color("3a7a44"), 1.1)
		for k in 5:   # snow lying on the branches in clumps
			var v := 0.45 + 0.11 * k
			var sx: float = cx + half * v * [-0.7, 0.55, -0.15, 0.75, -0.5][k]
			var sy := lerpf(peak, y, v) + 1.0
			var w := half * 0.17 + 2.0
			ci.draw_colored_polygon(PackedVector2Array([Vector2(sx - w, sy + 2), Vector2(sx - w * 0.5, sy - 1.5), Vector2(sx + w * 0.4, sy - 2),
					Vector2(sx + w, sy + 2), Vector2(sx + w * 0.3, sy + 3.5), Vector2(sx - w * 0.3, sy + 2.5)]), SNOW)
	# Shade on the side away from the sun, so the tree reads as a cone.
	for i in tiers.size():
		var y: float = tiers[i][0]
		var half: float = tiers[i][1]
		var peak: float = top if i == tiers.size() - 1 else tiers[i + 1][0] - 18
		ci.draw_colored_polygon(PackedVector2Array([Vector2(cx - 1, peak + 4), Vector2(cx - half * 0.2, y - 4),
				Vector2(cx - half + 3, y - 4)]), Color(0.03, 0.08, 0.14, 0.3))
	# A garland of lights wound round the tree.
	var blink := int(_t * 3.0)
	for i in 24:
		var k := float(i) / 23.0
		var y := lerpf(foot - 20, top + 10, k)
		var half := lerpf(46.0, 6.0, k)
		var x := cx + sin(i * 1.9) * half * 0.8
		var col: Color = LIGHTS[(i + blink) % LIGHTS.size()]
		if down:
			ci.draw_circle(Vector2(x, y), 1.4, col.darkened(0.6))
			continue
		ci.draw_circle(Vector2(x, y), 3.2, Color(col, 0.3))
		ci.draw_circle(Vector2(x, y), 1.5, col.lightened(0.15))
	# Baubles: they come off one by one as it's hit (and all at once when it goes over).
	var lost := 6 if down else int((1.0 - _tree.hp / _tree.max_hp) * 6.0)
	var baubles := [[Vector2(-20, -30), Color("d83a34")], [Vector2(16, -44), Color("f2c94c")],
			[Vector2(-8, -66), Color("4aa8ff")], [Vector2(24, -22), Color("c8c8d8")], [Vector2(6, -90), Color("d83a34")]]
	for i in range(lost, baubles.size()):
		var at: Vector2 = Vector2(cx, foot) + baubles[i][0]
		ci.draw_circle(at, 3.0, INK)
		ci.draw_circle(at, 2.4, baubles[i][1])
		ci.draw_rect(Rect2(at.x - 1, at.y - 1.5, 1, 1), Color.WHITE)
	if down:   # the star came down with it (its platform is gone)
		SuburbArt.box(ci, Rect2(STAR.position.x + 4, STAR.position.y, STAR.size.x - 8, STAR.size.y), Color("2f6a3a"))
		Vfx.draw_star(ci, STAR.get_center() + Vector2(0, -12), 8.0, Color("c8a83a"), true)
	if _tree.flashing():
		ci.draw_colored_polygon(PackedVector2Array([Vector2(cx - TREE_HALF, foot - 14), Vector2(cx, top),
				Vector2(cx + TREE_HALF, foot - 14)]), Color(1, 1, 1, 0.45))
	ci.draw_set_transform(Vector2.ZERO)


## The flagpoles carrying the banners, and the floodlight masts at the outer ends with fairy lights strung down.
func _draw_poles(ci) -> void:
	var foot := ICE.position.y
	for x: float in [BANNER_L.end.x + 2, BANNER_R.position.x - 2]:   # (the outer ends tie to the floodlight masts)
		SuburbArt.box(ci, Rect2(x - 1.5, BANNER_L.position.y - 40, 3, foot - BANNER_L.position.y + 40), POLE)
	for lamp: Rect2 in [LAMP_L, LAMP_R]:
		var mx := lamp.get_center().x
		SuburbArt.box(ci, Rect2(mx - 2, lamp.end.y, 4, foot - lamp.end.y), Color("5a5e66"))
		var side := -1.0 if mx < 0.0 else 1.0
		var bottom := Vector2(mx + side * 60.0, foot)
		_string_lights(ci, Vector2(mx, lamp.end.y + 6), bottom, 9.0, 4, 10.0)
	# The fairy lights draped between the tree's star and the banners (they snap when the tree goes over).
	if _tree.broken:
		return
	_string_lights(ci, Vector2(STAR.position.x, STAR.end.y + 6), Vector2(BANNER_L.end.x, BANNER_L.position.y + 2), 6.0, 1, 12.0)
	_string_lights(ci, Vector2(STAR.end.x, STAR.end.y + 6), Vector2(BANNER_R.position.x, BANNER_R.position.y + 2), 6.0, 3, 12.0)


## The white flags waving on the flagpoles (drawn over them, every frame).
func _draw_flags(ci) -> void:
	for x: float in [BANNER_L.end.x + 2, BANNER_R.position.x - 2]:
		var wave := sin(_t * 3.0 + x) * 2.5
		SuburbArt.poly(ci, PackedVector2Array([Vector2(x + 1.5, BANNER_L.position.y - 40), Vector2(x + 18, BANNER_L.position.y - 37 + wave),
				Vector2(x + 17, BANNER_L.position.y - 26 + wave), Vector2(x + 1.5, BANNER_L.position.y - 28)]), Color("f4f6f8"))


## A sagging string of coloured bulbs from `a` to `b`, `gap` px apart. They chase along in steps.
func _string_lights(ci, a: Vector2, b: Vector2, gap: float, offset: int, sag := 4.0) -> void:
	var count := maxi(2, int(a.distance_to(b) / gap))
	var pts := PackedVector2Array()
	for i in count + 1:
		var k := float(i) / count
		pts.append(a.lerp(b, k) + Vector2(0, sin(k * PI) * sag))
	ci.draw_polyline(pts, Color("2a2a30"), 1.0)
	var blink := int(_t * 3.0)
	for i in pts.size():
		var col: Color = LIGHTS[(i + offset + blink) % LIGHTS.size()]
		var on := (i + blink) % 4 != 0
		if on:
			ci.draw_circle(pts[i] + Vector2(0, 1.5), 3.0, Color(col, 0.22))
		ci.draw_circle(pts[i] + Vector2(0, 1.5), 1.3, col if on else col.darkened(0.5))


## Snow drifting down over everything, a little sideways.
func _draw_snowfall(ci) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var area := view_rect.grow(40)
	for i in 160:
		var fall := rng.randf_range(18, 40)
		var x0 := rng.randf_range(area.position.x, area.end.x)
		var y0 := rng.randf_range(0, area.size.y)
		var y := area.position.y + fmod(y0 + _t * fall, area.size.y)
		var x := wrapf(x0 + sin(_t * 0.8 + i) * 8.0 + _t * 6.0, area.position.x, area.end.x)
		var big := i % 5 == 0
		ci.draw_rect(Rect2(Vector2(x, y).floor(), Vector2(2, 2) if big else Vector2(1, 1)), Color(1, 1, 1, 0.85 if big else 0.6))


# --- Platforms ----------------------------------------------------------------------

## A snowy bank: deep snow on top, frozen earth below.
func _paint_bank(ci, r: Rect2) -> void:
	SuburbArt.soil(ci, r, int(r.position.x), Color("6a5e56"), true)
	# Frost creeping down into the top of the frozen earth.
	SuburbArt.gradient(ci, Rect2(r.position.x, r.position.y + 9, r.size.x, 14), [[0.0, Color(0.85, 0.9, 0.96, 0.6)],
			[1.0, Color(0.85, 0.9, 0.96, 0.0)]])
	ci.draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 9), SNOW)
	ci.draw_rect(Rect2(r.position.x, r.position.y + 7, r.size.x, 2), SNOW_SHADE)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(r.position.x)
	for i in 30:   # footprints and lumps in the snow
		var p := Vector2(rng.randf_range(r.position.x + 2, r.end.x - 4), r.position.y + rng.randi_range(2, 5)).floor()
		ci.draw_rect(Rect2(p, Vector2(3, 1)), SNOW_SHADE)
	ci.draw_rect(Rect2(r.position.x, r.position.y + 9, r.size.x, 1), SuburbArt.OUTLINE)
	SuburbArt.frame(ci, r, SuburbArt.OUTLINE)


## The rink: pale blue-grey ice criss-crossed with skate scratches, a few shiny patches, and a dark edge of
## frozen water below.
func _paint_ice(ci, r: Rect2) -> void:
	# Deep, dark water under the ice, lit greenish-blue near the top, with the tree's lights glimmering in it.
	SuburbArt.gradient(ci, r, [[0.0, Color("5a7a8c")], [0.35, Color("34505e")], [1.0, Color("16242e")]])
	var cx := STAR.get_center().x - r.get_center().x
	var wrng := RandomNumberGenerator.new()
	wrng.seed = 12
	for i in 18:
		var col: Color = LIGHTS[i % LIGHTS.size()]
		var p := Vector2(cx + wrng.randf_range(-50, 50), r.position.y + wrng.randf_range(20, 44))
		ci.draw_rect(Rect2(p.floor(), Vector2(wrng.randi_range(2, 5), 1)), Color(col, 0.35))
	for i in 30:   # light rippling through the water
		var p := Vector2(wrng.randf_range(r.position.x, r.end.x - 20), r.position.y + wrng.randf_range(18, r.size.y - 6))
		ci.draw_rect(Rect2(p.floor(), Vector2(wrng.randf_range(6, 18), 1)), Color(0.6, 0.8, 0.9, 0.12))
	for i in 14:   # weeds frozen at the bottom of the ditch
		var wx := wrng.randf_range(r.position.x + 4, r.end.x - 4)
		var wh := wrng.randf_range(6, 16)
		ci.draw_line(Vector2(wx, r.end.y - 1), Vector2(wx + wrng.randf_range(-3, 3), r.end.y - wh), Color("2a4a3a"), 1.0)
	var top := Rect2(r.position.x, r.position.y, r.size.x, 10)
	ci.draw_rect(top, ICE_COL)
	ci.draw_rect(Rect2(top.position.x, top.position.y, top.size.x, 1), Color.WHITE)
	ci.draw_rect(Rect2(top.position.x, top.position.y + 1, top.size.x, 2), ICE_LIGHT)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in 70:   # skate scratches: shallow curves
		var a := Vector2(rng.randf_range(top.position.x, top.end.x - 30), top.position.y + rng.randf_range(2, 9))
		var len := rng.randf_range(10, 36)
		ci.draw_line(a, a + Vector2(len, rng.randf_range(-1.5, 1.5)), Color(Color.WHITE, rng.randf_range(0.25, 0.6)), 1.0)
	for i in 8:   # the shiny wet patches that catch the light
		var x := rng.randf_range(top.position.x + 10, top.end.x - 50)
		ci.draw_rect(Rect2(x, top.position.y + 3, rng.randf_range(20, 50), 2), Color(1, 1, 1, 0.55))
	for i in 12:   # snow dust blown onto the ice
		var x := rng.randf_range(top.position.x, top.end.x - 12)
		ci.draw_rect(Rect2(x, top.position.y, rng.randf_range(6, 16), 1), SNOW)
	# The tree's lights reflected in the ice right under it.
	for i in 10:
		var col: Color = LIGHTS[i % LIGHTS.size()]
		var rx := cx - 40.0 + i * 9.0 + sin(i * 2.3) * 3.0
		ci.draw_rect(Rect2(roundf(rx), top.position.y + 4 + (i % 3) * 2, 2, 1), Color(col, 0.6))
	ci.draw_rect(Rect2(r.position.x, r.position.y + 10, r.size.x, 6), ICE_DARK)   # the ice slab's edge
	for i in 10:   # cracks running into the slab
		var a := Vector2(rng.randf_range(r.position.x + 4, r.end.x - 10), r.position.y + 10)
		ci.draw_line(a, a + Vector2(rng.randf_range(-4, 4), 5), Color(1, 1, 1, 0.35), 1.0)
	for i in 20:   # bubbles frozen in it
		ci.draw_rect(Rect2(rng.randf_range(r.position.x, r.end.x - 2), r.position.y + rng.randf_range(11, 15), 1, 1),
				Color(1, 1, 1, 0.4))
	ci.draw_rect(Rect2(r.position.x, r.position.y + 16, r.size.x, 1), SuburbArt.OUTLINE)
	SuburbArt.frame(ci, r, SuburbArt.OUTLINE)


## The ploughed snow ridge: a lumpy white hump.
func _paint_ridge(ci, r: Rect2) -> void:
	var hump := PackedVector2Array([Vector2(r.position.x - 6, r.end.y), Vector2(r.position.x + 4, r.position.y + 3),
			Vector2(r.position.x + 20, r.position.y), Vector2(r.end.x - 24, r.position.y + 1),
			Vector2(r.end.x - 6, r.position.y + 3), Vector2(r.end.x + 6, r.end.y)])
	SuburbArt.poly(ci, hump, SNOW)
	ci.draw_rect(Rect2(r.position.x + 4, r.end.y - 4, r.size.x - 8, 2), SNOW_SHADE)


## The clubhouse's flat roof under a thick layer of snow with icicles hanging off the edge.
func _paint_snow_roof(ci, r: Rect2) -> void:
	SuburbArt.box(ci, Rect2(r.position.x, r.position.y + 3, r.size.x, r.size.y - 3), Color("3a2a22"))
	var cap := PackedVector2Array([Vector2(r.position.x - 2, r.position.y + 4), Vector2(r.position.x + 4, r.position.y - 2),
			Vector2(r.end.x - 6, r.position.y - 2), Vector2(r.end.x + 2, r.position.y + 4)])
	SuburbArt.poly(ci, cap, SNOW)
	var x := r.position.x + 6
	var k := 0
	while x < r.end.x - 4:
		var len := 3.0 + (k * 7 % 5)
		ci.draw_colored_polygon(PackedVector2Array([Vector2(x, r.end.y), Vector2(x + 2, r.end.y), Vector2(x + 1, r.end.y + len)]),
				Color("dff0fa"))
		x += 9.0
		k += 1


## The koek-en-zopie stand's red-and-white striped canopy with snow on top.
func _paint_canopy(ci, r: Rect2) -> void:
	var x := r.position.x
	var k := 0
	while x < r.end.x:
		var w := minf(10.0, r.end.x - x)
		ci.draw_rect(Rect2(x, r.position.y, w, r.size.y), Color("d83a34") if k % 2 == 0 else Color("f4f1e6"))
		ci.draw_colored_polygon(PackedVector2Array([Vector2(x, r.end.y), Vector2(x + w, r.end.y), Vector2(x + w / 2.0, r.end.y + 3)]),
				Color("d83a34") if k % 2 == 0 else Color("f4f1e6"))
		x += 10.0
		k += 1
	SuburbArt.frame(ci, r, SuburbArt.OUTLINE)
	ci.draw_rect(Rect2(r.position.x + 1, r.position.y - 2, r.size.x - 2, 3), SNOW)


## A cloth banner on a wire between two flagpoles; the wire on top is what you stand on.
func _paint_banner(ci, r: Rect2, text: String, col: Color) -> void:
	ci.draw_line(Vector2(r.position.x, r.position.y + 1), Vector2(r.end.x, r.position.y + 1), Color("3a3e44"), 1.0)
	var cloth := Rect2(r.position.x + 8, r.position.y + 1, r.size.x - 16, 16)
	SuburbArt.box(ci, cloth, col)
	ci.draw_rect(Rect2(cloth.position.x + 1, cloth.position.y + 1, cloth.size.x - 2, 1), col.lightened(0.3))
	SuburbArt.sign_text(ci, cloth.grow(-2), PackedStringArray([text]), Color.WHITE, 8)
	ci.draw_rect(Rect2(cloth.position.x, cloth.position.y - 1, cloth.size.x, 1), SNOW)


func _paint_lamp(ci, r: Rect2) -> void:
	SuburbArt.box(ci, r, Color("5a5e66"))
	ci.draw_rect(Rect2(r.position.x + 1, r.position.y - 1, r.size.x - 2, 1), SNOW)
	for k in 3:
		var lamp := Rect2(r.position.x + 4 + k * 13, r.end.y, 10, 4)
		SuburbArt.box(ci, lamp, Color("f8f4dc"))
		ci.draw_colored_polygon(PackedVector2Array([lamp.position + Vector2(0, 4), lamp.position + Vector2(10, 4),
				lamp.position + Vector2(16, 40), lamp.position + Vector2(-6, 40)]), Color(1, 1, 0.9, 0.06))


## The gold star on the tree's tip (the little ledge under it is the platform).
func _paint_star_top(ci, r: Rect2) -> void:
	SuburbArt.box(ci, Rect2(r.position.x + 4, r.position.y, r.size.x - 8, r.size.y), Color("2f6a3a"))
	var c := Vector2(0, r.position.y - 9)
	var pulse := 0.5 + 0.5 * sin(_t * 3.0)
	ci.draw_circle(c, 12.0 + pulse * 3.0, Color(1, 0.9, 0.4, 0.15))
	Vfx.draw_star(ci, c, 8.0, Color("f8d24a"), true)
