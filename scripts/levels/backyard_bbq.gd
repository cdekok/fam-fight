class_name BackyardBBQ
extends Level
## Backyard BBQ at sunset: a lawn with a trampoline on the left, a swimming pool in the middle,
## a stone patio with a hot grill on the right, a treehouse deck, the garden shed's roof and a
## pergola with string lights over the pool. Further out: a swing set and a doghouse on the lawn, and a
## picnic table under a patio umbrella on the right. The yard is wider than one screen.
##   Trampoline: land on it and you're bounced sky-high (great for escaping, or for a cheeky dive).
##   Pool: wading slows you down and the water holds you up; you can always jump back out.
##   Grill: walk past it freely, but get knocked into it (or jump/fall onto the grate) and you're
##   seared and popped into the air.
## The yard ends at the walls on both sides: off the edge (or the screen) is a ring-out.

const LAWN := Rect2(-500, 110, 455, 70)
const PATIO := Rect2(45, 110, 455, 70)
const POOL_FLOOR := Rect2(-45, 162, 90, 18)
const WATER := Rect2(-45, 121, 90, 41)
const TREEHOUSE := Rect2(-265, 40, 95, 10)       # one jump from the lawn
const SHED_ROOF := Rect2(165, 40, 95, 10)        # one jump from the patio
const PERGOLA := Rect2(-75, -25, 150, 8)         # a double jump from the ground, one from the decks
const TRAMPOLINE := Rect2(-142, 94, 58, 6)
const SWING_SET := Rect2(-488, 2, 104, 6)        # the top bar: a double jump from the lawn
const DOGHOUSE := Rect2(-360, 76, 48, 34)        # hop over it, or onto its roof
const TABLE := Rect2(316, 88, 76, 22)            # the picnic table and its benches
const UMBRELLA := Rect2(306, 8, 96, 6)           # the patio umbrella's canopy, one jump from the table
const GRILL_X := 120.0
const GRILL_HOT := Rect2(GRILL_X - 17, 72, 34, 16)   # the flames over the grate

const TRAMPOLINE_SPEED := 620.0
const WATER_DRAG := 5.0
const WATER_LIFT := 0.55        # buoyancy, as a fraction of gravity
const GRILL_DAMAGE := 7.0
const GRILL_KNOCKBACK := Vector2(300, -430)
const GRILL_COOLDOWN := 0.9

const SKY_TOP := Color("2e2f6e")
const SKY_MID := Color("c85a86")
const SKY_LOW := Color("f59a55")
const SKY_GLOW := Color("ffd88a")
const DUSK := Color("4a3a6a")
const FENCE := Color("a86a42")
const GRASS := Color("5e9e44")
const STONE := Color("c4b49a")
const WATER_COL := Color("38b6e0")
const BULB_COLORS := [Color("ffd75e"), Color("ff7a7a"), Color("7ae0ff"), Color("9cff7a"), Color("ffb05e")]

var _trampoline: StaticBody2D
var _tramp_art: Node2D
var _tramp_dip := 0.0
var _water_front: Node2D
var _lights: Node2D
var _grill_art: Node2D
var _t := 0.0
var _burn_cooldown := {}         # Fighter -> seconds until the grill can burn them again
var _in_water := {}              # Fighter -> was in the pool last frame
var _bounce_cooldown := {}       # Fighter -> seconds
var _smoke_timer := 0.0
var _fireflies: Array[Dictionary] = []


func build() -> void:
	spawns = [Vector2(-290, 60), Vector2(160, 60), Vector2(-215, -10), Vector2(210, -10)]
	drop_range = Vector2(-440, 440)
	light_dir = Vector2(1.0, -0.35)          # the low sun on the right
	rim_color = Color(1.0, 0.62, 0.35)
	rim_strength = 0.55
	ambient = Color(1.0, 0.92, 0.88)
	_build_backdrop()
	add_art(_draw_hedge, -7)
	add_art(_draw_scenery, -6)
	add_platform(LAWN, _paint_lawn)
	add_platform(PATIO, _paint_patio)
	add_platform(POOL_FLOOR, _paint_pool_floor, -7)
	add_platform(TREEHOUSE, func(ci: CanvasItem, r: Rect2) -> void: SuburbArt.deck(ci, r, 11), -4, true)
	add_platform(SHED_ROOF, _paint_shed_roof)
	add_platform(PERGOLA, _paint_pergola_top, -4, true)
	add_platform(SWING_SET, _paint_swing_bar, -4, true)
	add_platform(DOGHOUSE, _paint_doghouse, -3)
	add_platform(TABLE, _paint_table, -3)
	add_platform(UMBRELLA, _paint_umbrella, -4, true)
	_trampoline = add_platform(TRAMPOLINE, func(_ci: CanvasItem, _r: Rect2) -> void: pass)
	_tramp_art = add_art(_paint_trampoline, -3)
	_grill_art = add_art(_paint_grill, -3)
	# Smashable props: a crate on each side of the pool, and a flower pot by the grill.
	add_destructible(Destructible.Kind.CRATE, Vector2(-62, LAWN.position.y))
	add_destructible(Destructible.Kind.CRATE, Vector2(284, PATIO.position.y))
	add_destructible(Destructible.Kind.POT, Vector2(62, PATIO.position.y))
	_water_front = add_art(_paint_water, 12)   # in front of the fighters, so they look submerged
	_lights = add_art(_paint_string_lights, 14)
	var glow := CanvasItemMaterial.new()
	glow.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_lights.material = glow
	var sun := SunLight.new()
	sun.origin = Vector2(330, -40)
	sun.direction = Vector2(-1.0, 0.35)
	sun.color = Color(1.0, 0.62, 0.35)
	sun.strength = 0.09
	sun.length = 1000.0
	add_child(sun)
	for i in 22:
		_fireflies.append({"home": Vector2(randf_range(-480, 480), randf_range(-60, 90)),
				"phase": randf() * TAU, "speed": randf_range(0.4, 0.9)})


func _process(delta: float) -> void:
	_t += delta
	_tramp_dip = move_toward(_tramp_dip, 0.0, delta * 30.0)
	_tramp_art.queue_redraw()
	_grill_art.queue_redraw()
	_water_front.queue_redraw()
	_lights.queue_redraw()
	_smoke_timer -= delta
	if _smoke_timer <= 0.0:
		_smoke_timer = randf_range(0.25, 0.5)
		Vfx.smoke(self, Vector2(GRILL_X + randf_range(-10, 10), GRILL_HOT.position.y), 1, Color(0.85, 0.82, 0.8, 0.7))


func _physics_process(delta: float) -> void:
	for f: Fighter in fighters():
		if not is_instance_valid(f) or f.torso == null:
			continue
		_bounce_cooldown[f] = float(_bounce_cooldown.get(f, 0.0)) - delta
		_burn_cooldown[f] = float(_burn_cooldown.get(f, 0.0)) - delta
		_trampoline_check(f)
		_water_check(f, delta)
		_grill_check(f)
	for w in get_tree().get_nodes_in_group("weapons"):
		var body := w as RigidBody2D
		if body and WATER.has_point(body.global_position):
			body.linear_velocity *= 1.0 - minf(WATER_DRAG * delta, 0.5)
			body.linear_velocity.y -= 980.0 * 0.8 * delta


# --- Gimmicks -----------------------------------------------------------------

func _trampoline_check(f: Fighter) -> void:
	if f.ground_body != _trampoline or _bounce_cooldown[f] > 0.0 or f.torso.linear_velocity.y < -60.0:
		return
	_bounce_cooldown[f] = 0.25
	f.launch_up(TRAMPOLINE_SPEED)
	_tramp_dip = 6.0
	var at := Vector2(f.torso.global_position.x, TRAMPOLINE.position.y)
	Vfx.air_ring(self, at, Color("8fe0ff"))
	Vfx.dust(self, at, 3, 0.6)
	Audio.play_at("boing", at, -3.0, randf_range(0.95, 1.1))


func _water_check(f: Fighter, delta: float) -> void:
	var inside := WATER.grow(2).has_point(f.torso.global_position)
	var was: bool = _in_water.get(f, false)
	if inside != was:
		_in_water[f] = inside
		var speed := absf(f.torso.linear_velocity.y)
		if speed > 120.0 or not inside:
			var at := Vector2(f.torso.global_position.x, WATER.position.y)
			Vfx.sparks(self, at, Color("bfefff"), 8 + int(speed / 40.0), 120.0 + speed * 0.3, Vector2.UP)
			Vfx.sparks(self, at, Color("38b6e0"), 6, 90.0, Vector2.UP)
			if speed > 120.0:
				Audio.play_at("splash", at, -4.0 if speed > 350.0 else -9.0)
			if inside and speed > 420.0:
				Vfx.comic_word(self, at + Vector2(0, -24), "SPLASH!", Color("8fe0ff"))
	if not inside:
		return
	f.refresh_jumps()   # paddling: you can always jump out
	for part: RigidBody2D in f.parts.values():
		if WATER.has_point(part.global_position):
			part.linear_velocity *= 1.0 - minf(WATER_DRAG * delta, 0.5)
			part.linear_velocity.y -= 980.0 * WATER_LIFT * delta


func _grill_check(f: Fighter) -> void:
	# Walking past on your feet is safe (you pass in front of it); only flying into the flames burns.
	if not f.alive or _burn_cooldown[f] > 0.0 or f.grounded:
		return
	var hot := GRILL_HOT.grow(2)
	for part: RigidBody2D in f.parts.values():
		if hot.has_point(part.global_position):
			_burn_cooldown[f] = GRILL_COOLDOWN
			var dir := signf(f.torso.global_position.x - GRILL_X)
			if dir == 0.0:
				dir = 1.0
			var at := part.global_position
			f.take_hit(GRILL_DAMAGE, Vector2(GRILL_KNOCKBACK.x * dir, GRILL_KNOCKBACK.y), part, true, null,
					Fighter.Guard.NONE)
			f.scorch()
			Vfx.sparks(self, at, Color("ff9a3a"), 16, 220.0, Vector2.UP)
			Vfx.smoke(self, at, 6, Color(0.35, 0.32, 0.32, 0.8))
			Vfx.comic_word(self, at + Vector2(0, -22), "SIZZLE!", Color("ff8a3a"), true)
			Audio.play_at("sizzle", at, -2.0)
			impact(2.0, at, Color("ff8a3a"))
			return


# --- Backdrop -------------------------------------------------------------------

func _build_backdrop() -> void:
	_layer(0.0, -30, _draw_sky)
	_layer(0.12, -29, _draw_far_clouds)
	# Aerial perspective: the neighbours' roofs sink into the sunset glow, more toward the horizon,
	# and the fence's top boards fade slightly so the yard in front stands out.
	_layer(0.3, -28, _draw_far, SuburbArt.haze_material(SKY_MID.lerp(SKY_LOW, 0.35), 0.1, 0.26, -40.0, 60.0, 0.0))
	_layer(0.6, -27, _draw_fence, SuburbArt.haze_material(SKY_LOW, 0.14, 0.0, 30.0, 110.0, 0.3))
	add_art(_draw_fireflies, -5)


func _layer(scroll: float, z: int, painter: Callable, mat: Material = null) -> void:
	var layer := Parallax2D.new()
	layer.scroll_scale = Vector2(scroll, scroll)
	layer.z_index = z
	add_child(layer)
	var canvas := Node2D.new()
	canvas.material = mat
	canvas.draw.connect(painter.bind(canvas))
	layer.add_child(canvas)


func _draw_sky(ci: CanvasItem) -> void:
	ci.draw_rect(Rect2(-1600, -1400, 3200, 1200), SKY_TOP)
	SuburbArt.gradient(ci, Rect2(-1600, -200, 3200, 260), [[0.0, SKY_TOP], [0.25, SKY_TOP.lerp(SKY_MID, 0.5)],
			[0.45, SKY_MID], [0.8, SKY_LOW], [1.0, SKY_GLOW]])
	ci.draw_rect(Rect2(-1600, 59, 3200, 1200), SKY_GLOW)
	# The setting sun, sliced by thin bands of haze, with a big warm bloom around it.
	var sun := Vector2(150, 30)
	SuburbArt.glow(ci, sun, 320, Color(1.0, 0.75, 0.45, 0.45), 14)
	for k in 4:
		ci.draw_circle(sun, 70.0 - k * 14.0, Color(1.0, 0.85, 0.55, 0.12))
	ci.draw_circle(sun, 30, Color("ffe7a0"))
	ci.draw_circle(sun, 26, Color("fff4c8"))
	for k in 4:
		ci.draw_rect(Rect2(sun.x - 34, sun.y + 6 + k * 6, 68, 2), Color(SKY_LOW, 0.75))
	# A few early stars high up.
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	for i in 40:
		var p := Vector2(rng.randf_range(-700, 700), rng.randf_range(-420, -150)).floor()
		ci.draw_rect(Rect2(p, Vector2.ONE), Color(1, 1, 1, rng.randf_range(0.3, 0.8)))


func _draw_far_clouds(ci: CanvasItem) -> void:
	# Long, thin sunset clouds lit pink from below.
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	for i in 14:
		var x := rng.randf_range(-800, 800)
		var y := rng.randf_range(-150, -20)
		var w := rng.randf_range(60, 160)
		x = floorf(x)
		y = floorf(y)
		w = floorf(w)
		ci.draw_rect(Rect2(x, y, w, 4), Color("8a4f8a"))
		ci.draw_rect(Rect2(x + 8, y + 3, w - 16, 2), Color("ff9fa0"))
		ci.draw_rect(Rect2(x + floorf(w * 0.2), y - 3, floorf(w * 0.5), 3), Color("7a4a86"))


func _draw_far(ci: CanvasItem) -> void:
	# Neighbours' roofs and trees in dusky silhouette, with a few warm windows lit.
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	var base := 60.0
	for i in 60:
		var x := -900.0 + i * 30.0 + rng.randf_range(-8, 8)
		var r := rng.randf_range(14, 30)
		ci.draw_circle(Vector2(x, base - r * 0.5), r, DUSK.lightened(0.08))
	# Tall poplars and a few big trees between the houses, in silhouette with a warm rim from the sun.
	for i in 14:
		var tx := rng.randf_range(-880, 880)
		var th := rng.randf_range(50, 90)
		ci.draw_rect(Rect2(roundf(tx) - 1, base - th * 0.4, 3, th * 0.4 + 10), DUSK.darkened(0.2))
		var pts := PackedVector2Array()
		for k in 12:
			var a := TAU * k / 12.0
			pts.append(Vector2(tx, base - th * 0.6) + Vector2(cos(a) * th * 0.18, sin(a) * th * 0.45))
		ci.draw_colored_polygon(pts, DUSK.darkened(0.1))
		var rim := 1.0 if tx < 150.0 else -1.0   # lit on the side facing the sun
		ci.draw_line(Vector2(tx + rim * th * 0.17, base - th * 0.75), Vector2(tx + rim * th * 0.15, base - th * 0.45),
				Color(1.0, 0.6, 0.4, 0.5), 1.0)
	var x := -880.0
	while x < 880.0:
		var w := rng.randf_range(60, 90)
		var h := rng.randf_range(26, 40)
		var top := base - h
		var peak := Vector2(x + w / 2.0, top - w * 0.35)
		if rng.randf() < 0.35:   # a TV aerial
			ci.draw_line(peak, peak + Vector2(0, -12), DUSK.darkened(0.3), 1.0)
			ci.draw_line(peak + Vector2(-5, -10), peak + Vector2(5, -10), DUSK.darkened(0.3), 1.0)
			ci.draw_line(peak + Vector2(-3, -7), peak + Vector2(3, -7), DUSK.darkened(0.3), 1.0)
		SuburbArt.poly(ci, PackedVector2Array([Vector2(x - 4, top), peak, Vector2(x + w + 4, top)]), DUSK.darkened(0.15),
				Color(0, 0, 0, 0))
		# The roof slope facing the sun catches the last light.
		var lit_side := 1.0 if peak.x < 150.0 else -1.0
		ci.draw_line(peak, Vector2(peak.x + lit_side * (w / 2.0 + 4), top), Color(1.0, 0.62, 0.42, 0.7), 1.0)
		SuburbArt.gradient(ci, Rect2(x, top, w, h + 80), [[0.0, DUSK.lightened(0.04)], [0.5, DUSK.darkened(0.12)], [1.0, DUSK.darkened(0.2)]])
		ci.draw_rect(Rect2(x, top, w, 2), DUSK.darkened(0.35))   # eaves shadow
		for k in 3:
			if rng.randf() < 0.55:
				var wr := Rect2(roundf(x + 8 + k * (w - 20) / 2.0), roundf(top + 8), 7, 8)
				ci.draw_rect(wr.grow(3), Color(1.0, 0.8, 0.4, 0.12))
				ci.draw_rect(wr, Color("ffd27a"))
				ci.draw_rect(Rect2(wr.position.x + 3, wr.position.y, 1, wr.size.y), Color("c89a4a"))
		if rng.randf() < 0.5:
			var cx := x + w * 0.7
			ci.draw_rect(Rect2(cx, top - w * 0.3, 7, 16), DUSK.darkened(0.25))
		x += w + rng.randf_range(30, 70)


func _draw_fence(ci: CanvasItem) -> void:
	# A tall cedar privacy fence with dog-eared boards, lit orange along the top by the low sun.
	var top := 38.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	ci.draw_rect(Rect2(-1000, top, 2000, 300), FENCE.darkened(0.25))
	var x := -1000.0
	while x < 1000.0:
		var w := 9.0
		var lift := float(rng.randi_range(0, 1))
		var board := Rect2(x, top - lift, w - 1, 300)
		var col := FENCE.lerp(Color("b87a4a"), rng.randf() * 0.5)
		ci.draw_rect(board, col)
		ci.draw_colored_polygon(PackedVector2Array([Vector2(x, top - lift), Vector2(x + 2, top - lift - 2),
				Vector2(x + w - 3, top - lift - 2), Vector2(x + w - 1, top - lift)]), col)
		ci.draw_rect(Rect2(x, top - lift - 1, w - 1, 2), Color("f0a868"))   # sunlit edge
		ci.draw_rect(Rect2(x + w - 1, top, 1, 300), FENCE.darkened(0.45))
		if rng.randf() < 0.3:   # a knot
			ci.draw_rect(Rect2(x + 3, floorf(top + rng.randf_range(10, 50)), 2, 2), FENCE.darkened(0.4))
		x += w
	for y in [top + 14.0, top + 52.0]:   # the rails behind
		ci.draw_rect(Rect2(-1000, y, 2000, 2), FENCE.darkened(0.4))
	# Long evening shadows across the lower fence.
	ci.draw_rect(Rect2(-1000, top + 30, 2000, 300), Color(0.25, 0.1, 0.3, 0.28))


## A hedge and flower beds along the foot of the fence, standing on the lawn and the patio (in world space,
## not in the fence's parallax layer, so they stay planted on the ground however the camera moves).
func _draw_hedge(ci: CanvasItem) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	var ground := LAWN.position.y + 1.0
	for side: Rect2 in [LAWN, PATIO]:
		var x := side.position.x + 26.0
		while x < side.end.x - 24.0:
			var w := rng.randf_range(26, 38)
			SuburbArt.bush(ci, Vector2(x, ground), w, Color("3f7a3a"))
			if rng.randf() < 0.35:   # a few flowers in it
				for k in 3:
					var p := Vector2(x + rng.randf_range(-w * 0.35, w * 0.35), ground - rng.randf_range(4, 9)).floor()
					ci.draw_rect(Rect2(p, Vector2(2, 2)), [Color("ff8fb1"), Color("fff1b0"), Color("ffb05e")][k])
			x += w * 0.8 + rng.randf_range(4, 20)


func _draw_fireflies(ci: CanvasItem) -> void:
	for f in _fireflies:
		var home: Vector2 = f.home
		var ph: float = f.phase
		var sp: float = f.speed
		var p := home + Vector2(sin(_t * sp + ph) * 26.0, sin(_t * sp * 1.7 + ph * 1.3) * 12.0)
		var on := 0.5 + 0.5 * sin(_t * 2.5 * sp + ph * 3.0)
		if on < 0.25:
			continue
		ci.draw_circle(p, 3.0, Color(1.0, 0.95, 0.4, 0.15 * on))
		ci.draw_rect(Rect2(p.round(), Vector2.ONE), Color(1.0, 1.0, 0.6, on))


# --- Scenery right behind the play area -------------------------------------------

func _draw_scenery(ci: CanvasItem) -> void:
	_draw_swing_set(ci)
	_draw_umbrella_pole(ci)
	_draw_oak(ci)
	_draw_treehouse(ci)
	_draw_shed(ci)
	_draw_pergola(ci)


## The big oak on the left that holds the treehouse.
func _draw_oak(ci: CanvasItem) -> void:
	var trunk := Rect2(-238, -100, 26, 215)
	# Roots flaring into the lawn.
	SuburbArt.poly(ci, PackedVector2Array([Vector2(trunk.position.x - 10, 111), Vector2(trunk.position.x, 85),
			Vector2(trunk.end.x, 85), Vector2(trunk.end.x + 12, 111)]), SuburbArt.BARK)
	SuburbArt.box(ci, trunk, SuburbArt.BARK)
	ci.draw_rect(Rect2(trunk.position.x + 3, trunk.position.y + 2, 4, trunk.size.y - 4), SuburbArt.BARK.lightened(0.15))
	ci.draw_rect(Rect2(trunk.end.x - 7, trunk.position.y + 2, 5, trunk.size.y - 4), SuburbArt.BARK.darkened(0.25))
	for k in 11:
		ci.draw_rect(Rect2(trunk.position.x + 9 + (k % 3) * 4, trunk.position.y + 14 + k * 17, 2, 6), SuburbArt.BARK.darkened(0.3))
	# Limbs growing out of the trunk and up into the crown (their tips end inside the leaves).
	SuburbArt.beam(ci, Vector2(-214, -50), Vector2(-160, -112), 8, SuburbArt.BARK)
	SuburbArt.beam(ci, Vector2(-236, -40), Vector2(-292, -108), 7, SuburbArt.BARK)
	SuburbArt.beam(ci, Vector2(-222, -88), Vector2(-200, -140), 6, SuburbArt.BARK)
	# One big crown, built from overlapping clumps.
	var leaf := Color("4f8a3c")
	var clumps := [Vector3(-292, -112, 30), Vector3(-160, -114, 30), Vector3(-262, -138, 34),
			Vector3(-190, -142, 34), Vector3(-225, -122, 36), Vector3(-226, -160, 30)]
	for i in clumps.size():
		var c: Vector3 = clumps[i]
		SuburbArt.canopy(ci, Vector2(c.x, c.y), c.z, leaf, 700 + i)


func _draw_treehouse(ci: CanvasItem) -> void:
	var deck := TREEHOUSE
	# A little cabin on the back of the deck.
	var cabin := Rect2(deck.position.x + 8, deck.position.y - 40, 62, 40)
	SuburbArt.box(ci, cabin, Color("c98d55"))
	var y := cabin.position.y + 4
	while y < cabin.end.y:
		ci.draw_rect(Rect2(cabin.position.x + 1, y, cabin.size.x - 2, 1), Color("a8703e"))
		y += 5.0
	SuburbArt.poly(ci, PackedVector2Array([Vector2(cabin.position.x - 6, cabin.position.y + 1),
			Vector2(cabin.get_center().x, cabin.position.y - 22), Vector2(cabin.end.x + 6, cabin.position.y + 1)]),
			Color("b44a3a"))
	ci.draw_rect(Rect2(cabin.position.x - 4, cabin.position.y - 2, cabin.size.x + 8, 3), Color("8a3428"))
	SuburbArt.window(ci, Rect2(cabin.position.x + 10, cabin.position.y + 14, 12, 12), SuburbArt.TRIM)
	ci.draw_rect(Rect2(cabin.position.x + 11, cabin.position.y + 15, 10, 10), Color(1.0, 0.75, 0.3, 0.35))
	var door := Rect2(cabin.end.x - 22, cabin.position.y + 12, 14, 28)
	SuburbArt.box(ci, door, Color("6a3e22"))
	ci.draw_rect(Rect2(door.position.x + 2, door.position.y + 2, door.size.x - 4, 1), Color("8a5a32"))
	# A hand-painted "NO PARENTS" sign.
	var sign_rect := Rect2(cabin.position.x + 9, cabin.position.y + 2, 44, 8)
	SuburbArt.box(ci, sign_rect, Color("f0e6c8"))
	ci.draw_rect(Rect2(sign_rect.position.x + 3, sign_rect.position.y + 1, 1, 1), Color("6a3e22"))   # nails
	ci.draw_rect(Rect2(sign_rect.end.x - 4, sign_rect.position.y + 1, 1, 1), Color("6a3e22"))
	SuburbArt.sign_text(ci, sign_rect.grow_individual(-2, -1, -2, -1), PackedStringArray(["NO PARENTS!"]), Color("c0392b"), 6)
	# Supports and a rope ladder down to the lawn.
	SuburbArt.post(ci, deck.position.x + 8, deck.end.y, 112, 5)
	SuburbArt.post(ci, deck.end.x - 8, deck.end.y, 112, 5)
	SuburbArt.beam(ci, Vector2(deck.end.x - 10, deck.end.y + 30), Vector2(deck.position.x + 14, deck.end.y + 2), 2)
	var lx := deck.end.x - 22
	ci.draw_line(Vector2(lx, deck.end.y), Vector2(lx - 3, 110), Color("c9a56b"), 1.0)
	ci.draw_line(Vector2(lx + 12, deck.end.y), Vector2(lx + 9, 110), Color("c9a56b"), 1.0)
	var r := deck.end.y + 8
	while r < 108:
		var k := (r - deck.end.y) / 60.0
		ci.draw_rect(Rect2(lx - 3 * k, r, 12, 2), Color("8a5a32"))
		r += 10.0
	SuburbArt.railing(ci, deck.position.x + 2, deck.end.x - 2, deck.position.y, 12)


func _draw_shed(ci: CanvasItem) -> void:
	var roof := SHED_ROOF
	var shed := Rect2(roof.position.x + 6, roof.end.y, roof.size.x - 12, 110 - roof.end.y)
	SuburbArt.box(ci, shed, Color("6f8f7a"))
	var x := shed.position.x + 5
	while x < shed.end.x - 2:
		ci.draw_rect(Rect2(x, shed.position.y + 1, 1, shed.size.y - 2), Color("5d7a68"))
		x += 7.0
	# Barn doors with a white Z brace.
	var door := Rect2(shed.position.x + 10, shed.position.y + 12, 40, shed.size.y - 12)
	SuburbArt.box(ci, door, Color("7f9f8a"))
	ci.draw_rect(Rect2(door.get_center().x, door.position.y, 1, door.size.y), SuburbArt.OUTLINE)
	for half in [Rect2(door.position, Vector2(door.size.x / 2.0, door.size.y)),
			Rect2(door.position + Vector2(door.size.x / 2.0, 0), Vector2(door.size.x / 2.0, door.size.y))]:
		SuburbArt.frame(ci, half.grow(-2), SuburbArt.TRIM)
		ci.draw_line(half.position + Vector2(3, half.size.y - 3), half.position + Vector2(half.size.x - 3, 3), SuburbArt.TRIM, 1.0)
	SuburbArt.window(ci, Rect2(shed.end.x - 22, shed.position.y + 14, 12, 12), SuburbArt.TRIM)
	ci.draw_rect(Rect2(shed.end.x - 21, shed.position.y + 15, 10, 10), Color(1.0, 0.7, 0.3, 0.3))
	# A garden hose coiled on the wall, and a rake leaning on it.
	ci.draw_arc(Vector2(shed.end.x - 14, shed.position.y + 42), 6, 0, TAU, 14, Color("3a8a3a"), 2.0)
	ci.draw_arc(Vector2(shed.end.x - 14, shed.position.y + 42), 3, 0, TAU, 10, Color("3a8a3a"), 1.5)
	ci.draw_line(Vector2(shed.position.x + 56, shed.end.y), Vector2(shed.position.x + 62, shed.position.y + 14), SuburbArt.BARK, 2.0)
	for k in 5:
		ci.draw_line(Vector2(shed.position.x + 58 + k * 2, shed.position.y + 14), Vector2(shed.position.x + 58 + k * 2, shed.position.y + 9),
				Color("8a8f99"), 1.0)


func _draw_pergola(ci: CanvasItem) -> void:
	for x in [PERGOLA.position.x + 10.0, PERGOLA.end.x - 10.0]:
		SuburbArt.post(ci, x, PERGOLA.end.y, 112, 6, Color("e8dcc4"))
	for x in [PERGOLA.position.x + 10.0, PERGOLA.end.x - 10.0]:
		SuburbArt.beam(ci, Vector2(x, PERGOLA.end.y + 22), Vector2(x + (14.0 if x < 0.0 else -14.0), PERGOLA.end.y + 2),
				2, Color("d8ccb4"))
	# Vines growing up the posts.
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for x in [PERGOLA.position.x + 10.0, PERGOLA.end.x - 10.0]:
		var y := 108.0
		while y > PERGOLA.end.y:
			var side := 3.0 if int(y) % 2 == 0 else -3.0
			ci.draw_circle(Vector2(x + side, y), 2.5, Color("3f7a3a"))
			ci.draw_circle(Vector2(x + side - 0.5, y - 0.5), 1.5, Color("5fae4a"))
			if rng.randf() < 0.18:
				ci.draw_circle(Vector2(x + side, y), 1.2, Color("ff8fb1"))
			y -= rng.randf_range(5, 9)


# --- Platforms ----------------------------------------------------------------------

## The lawn: a grassy top over a cross-section of soil and a stone retaining wall on the outer edge.
func _paint_lawn(ci: CanvasItem, r: Rect2) -> void:
	_paint_ground(ci, r, true)


func _paint_patio(ci: CanvasItem, r: Rect2) -> void:
	_paint_ground(ci, r, false)


func _paint_ground(ci: CanvasItem, r: Rect2, lawn: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3 if lawn else 5
	# Under the surface: soil (lawn) or a stone base, with a stone wall face at the outer edge.
	var under := Rect2(r.position.x, r.position.y + 6, r.size.x, r.size.y - 6)
	if lawn:
		SuburbArt.soil(ci, under, 31, Color("6e4c34"))
	else:
		# The patio's bed: a layer of sand, then rubble, then the earth.
		SuburbArt.soil(ci, under, 32, Color("6e5a46"), false)
		ci.draw_rect(Rect2(under.position.x, under.position.y, under.size.x, 5), Color("c8b48c"))
		ci.draw_rect(Rect2(under.position.x, under.position.y + 5, under.size.x, 1), Color("9a8a6a"))
		for i in int(under.size.x / 5.0):
			var p := Vector2(under.position.x + i * 5 + rng.randf_range(0, 3), under.position.y + 6 + rng.randf_range(0, 6)).floor()
			ci.draw_rect(Rect2(p, Vector2(rng.randi_range(2, 4), 2)), Color("9a9088").lightened(rng.randf_range(-0.1, 0.15)))
	var wall_w := 14.0
	var outer_x := r.position.x if lawn else r.end.x - wall_w
	var wall := Rect2(outer_x, r.position.y + 4, wall_w, r.size.y - 4)
	ci.draw_rect(wall, Color("9a948a"))
	var y := wall.position.y
	var row := 0
	while y < wall.end.y:
		ci.draw_rect(Rect2(wall.position.x, y, wall.size.x, 1), Color("6a665e"))
		ci.draw_rect(Rect2(wall.position.x + (4 if row % 2 else 9), y, 1, 7), Color("6a665e"))
		ci.draw_rect(Rect2(wall.position.x + 1, y + 1, wall.size.x - 2, 1), Color("b8b2a6"))
		y += 7.0
		row += 1
	# Pool coping along the inner edge (the pool side), white stone with a blue tile line under it.
	var inner_x := r.end.x - 6 if lawn else r.position.x
	ci.draw_rect(Rect2(inner_x, r.position.y + 4, 6, r.size.y - 4), Color("e8f4f8"))
	for k in int((r.size.y - 4) / 6.0):
		ci.draw_rect(Rect2(inner_x, r.position.y + 4 + k * 6, 6, 1), Color("9fd4e6"))
	if lawn:
		ci.draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 6), GRASS)
		ci.draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 1), GRASS.lightened(0.3))
		ci.draw_rect(Rect2(r.position.x, r.position.y + 5, r.size.x, 1), GRASS.darkened(0.35))
		for i in int(r.size.x / 3.0):   # grass tufts poking up
			var gx := r.position.x + i * 3.0 + rng.randf_range(0, 2)
			ci.draw_rect(Rect2(floorf(gx), r.position.y - rng.randi_range(1, 2), 1, 2), GRASS.lightened(rng.randf_range(0.0, 0.25)))
		for i in 6:   # a few daisies
			var fx := floorf(rng.randf_range(r.position.x + 20, r.end.x - 12))
			ci.draw_rect(Rect2(fx - 1, r.position.y - 2, 3, 1), Color.WHITE)
			ci.draw_rect(Rect2(fx, r.position.y - 3, 1, 3), Color.WHITE)
			ci.draw_rect(Rect2(fx, r.position.y - 2, 1, 1), Color("ffd23f"))
	else:
		# Sandstone pavers.
		ci.draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 6), STONE)
		ci.draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 1), STONE.lightened(0.3))
		ci.draw_rect(Rect2(r.position.x, r.position.y + 5, r.size.x, 1), STONE.darkened(0.4))
		var x := r.position.x + 4
		while x < r.end.x:
			ci.draw_rect(Rect2(x, r.position.y + 1, 1, 4), STONE.darkened(0.25))
			x += rng.randi_range(14, 22)
	SuburbArt.frame(ci, r, SuburbArt.OUTLINE)


func _paint_pool_floor(ci: CanvasItem, r: Rect2) -> void:
	ci.draw_rect(r, Color("7ccbe0"))
	ci.draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 1), Color("5aa8c8"))


func _paint_shed_roof(ci: CanvasItem, r: Rect2) -> void:
	SuburbArt.box(ci, r.grow_individual(4, 2, 4, 0), Color("5a5f6e"))
	var x := r.position.x - 2
	while x < r.end.x + 2:
		ci.draw_rect(Rect2(x, r.position.y - 1, 1, r.size.y), Color("464a56"))
		x += 6.0
	ci.draw_rect(Rect2(r.position.x - 3, r.position.y - 1, r.size.x + 6, 1), Color("ff9a5a"))   # sunlit edge


func _paint_pergola_top(ci: CanvasItem, r: Rect2) -> void:
	var col := Color("e8dcc4")
	SuburbArt.box(ci, r, col)
	ci.draw_rect(Rect2(r.position.x + 1, r.position.y + 1, r.size.x - 2, 1), Color("fff4e0"))
	var x := r.position.x + 6
	while x < r.end.x - 4:   # the rafter ends
		SuburbArt.box(ci, Rect2(x, r.position.y - 3, 4, r.size.y + 6), Color("d8ccb4"))
		x += 14.0


# --- Animated props ------------------------------------------------------------------

func _paint_trampoline(ci: CanvasItem) -> void:
	var r := TRAMPOLINE
	var dip := _tramp_dip
	# Legs, the frame and a sagging black mat on springs.
	for x in [r.position.x + 4, r.end.x - 4]:
		ci.draw_line(Vector2(x, r.end.y), Vector2(x - 4, 110), SuburbArt.OUTLINE, 3.0)
		ci.draw_line(Vector2(x, r.end.y), Vector2(x - 4, 110), Color("4a6ad0"), 1.5)
		ci.draw_line(Vector2(x, r.end.y), Vector2(x + 4, 110), SuburbArt.OUTLINE, 3.0)
		ci.draw_line(Vector2(x, r.end.y), Vector2(x + 4, 110), Color("4a6ad0"), 1.5)
	var mid := Vector2(r.get_center().x, r.position.y + 1 + dip)
	var left := Vector2(r.position.x + 3, r.position.y + 1)
	var right := Vector2(r.end.x - 3, r.position.y + 1)
	ci.draw_polyline(PackedVector2Array([left, mid, right]), SuburbArt.OUTLINE, 4.0)
	ci.draw_polyline(PackedVector2Array([left, mid, right]), Color("2a2a36"), 2.0)
	# The padded rim (blue) with springs.
	SuburbArt.box(ci, Rect2(r.position.x - 2, r.position.y, 6, 4), Color("3f7fe0"))
	SuburbArt.box(ci, Rect2(r.end.x - 4, r.position.y, 6, 4), Color("3f7fe0"))
	ci.draw_rect(Rect2(r.position.x - 1, r.position.y, 4, 1), Color("8fb6ff"))
	ci.draw_rect(Rect2(r.end.x - 3, r.position.y, 4, 1), Color("8fb6ff"))


func _paint_grill(ci: CanvasItem) -> void:
	var x := GRILL_X
	var base := 110.0
	# Legs on wheels, a shelf, the red kettle body and the grate with flickering flames.
	ci.draw_line(Vector2(x - 12, 92), Vector2(x - 15, base - 3), SuburbArt.OUTLINE, 3.0)
	ci.draw_line(Vector2(x + 12, 92), Vector2(x + 15, base - 3), SuburbArt.OUTLINE, 3.0)
	ci.draw_line(Vector2(x - 12, 92), Vector2(x - 15, base - 3), Color("6a6e78"), 1.5)
	ci.draw_line(Vector2(x + 12, 92), Vector2(x + 15, base - 3), Color("6a6e78"), 1.5)
	ci.draw_circle(Vector2(x - 15, base - 3), 3, SuburbArt.OUTLINE)
	ci.draw_circle(Vector2(x + 15, base - 3), 3, SuburbArt.OUTLINE)
	ci.draw_circle(Vector2(x - 15, base - 3), 1.5, Color("8a8f99"))
	ci.draw_circle(Vector2(x + 15, base - 3), 1.5, Color("8a8f99"))
	var body := PackedVector2Array([Vector2(x - 18, 84), Vector2(x + 18, 84), Vector2(x + 14, 93), Vector2(x + 6, 97),
			Vector2(x - 6, 97), Vector2(x - 14, 93)])
	SuburbArt.poly(ci, body, Color("c0392b"))
	ci.draw_rect(Rect2(x - 16, 85, 32, 2), Color("e05a4a"))
	ci.draw_rect(Rect2(x - 4, 90, 8, 2), Color("8a8f99"))   # vent
	# A side table with a plate of burgers waiting.
	ci.draw_rect(Rect2(x + 18, 86, 16, 2), Color("8a8f99"))
	ci.draw_rect(Rect2(x + 20, 83, 12, 3), Color("f4f1e6"))
	ci.draw_rect(Rect2(x + 22, 81, 8, 2), Color("8a5a32"))
	# The grate and the food on it.
	ci.draw_rect(Rect2(x - 18, 83, 36, 2), Color("2a2a30"))
	for k in 3:
		var bx := x - 12 + k * 10
		var sear := 0.6 + 0.4 * sin(_t * 3.0 + k)
		ci.draw_rect(Rect2(bx, 80, 7, 3), Color("6a3a22").lerp(Color("4a2614"), sear))
		ci.draw_rect(Rect2(bx + 1, 81, 5, 1), Color("3a1c10"))
	# Flames licking up between the burgers.
	for k in 6:
		var fx := x - 15 + k * 6
		var h := 5.0 + 4.0 * absf(sin(_t * 9.0 + k * 1.7)) + 2.0 * sin(_t * 23.0 + k)
		ci.draw_colored_polygon(PackedVector2Array([Vector2(fx - 2.5, 83), Vector2(fx, 83 - h), Vector2(fx + 2.5, 83)]),
				Color("ff6a2a"))
		ci.draw_colored_polygon(PackedVector2Array([Vector2(fx - 1.2, 83), Vector2(fx, 83 - h * 0.55), Vector2(fx + 1.2, 83)]),
				Color("ffd23f"))
	ci.draw_circle(Vector2(x, 80), 22, Color(1.0, 0.5, 0.2, 0.08 + 0.03 * sin(_t * 11.0)))   # heat glow


## The pool water: drawn over the fighters, so whoever wades in looks submerged. A rippling surface.
func _paint_water(ci: CanvasItem) -> void:
	var r := WATER
	var surface := PackedVector2Array()
	var steps := 18
	for i in steps + 1:
		var x := r.position.x + r.size.x * i / steps
		surface.append(Vector2(x, r.position.y + sin(_t * 3.0 + x * 0.2) * 1.2))
	var body := surface.duplicate()
	body.append(Vector2(r.end.x, r.end.y))
	body.append(Vector2(r.position.x, r.end.y))
	ci.draw_colored_polygon(body, Color(WATER_COL, 0.55))
	# Light caustics wobbling through the water.
	for k in 7:
		var cx := r.position.x + 6 + fmod(k * 13.0 + _t * 6.0, r.size.x - 12)
		var cy := r.position.y + 10 + (k % 3) * 10 + sin(_t * 2.0 + k) * 2.0
		ci.draw_line(Vector2(cx - 4, cy), Vector2(cx + 4, cy + 1), Color(1, 1, 1, 0.22), 1.0)
	ci.draw_polyline(surface, Color(0.85, 0.97, 1.0, 0.95), 1.5)
	ci.draw_rect(Rect2(r.position.x, r.end.y - 6, r.size.x, 6), Color(0.1, 0.35, 0.55, 0.25))   # depth


## String lights from the treehouse over the pergola to the shed, glowing (drawn additively).
func _paint_string_lights(ci: CanvasItem) -> void:
	var spans := [[Vector2(-230, -30), Vector2(-75, -10)], [Vector2(-75, -10), Vector2(75, -10)],
			[Vector2(75, -10), Vector2(240, 30)]]
	var n := 0
	for span: Array in spans:
		var a: Vector2 = span[0]
		var b: Vector2 = span[1]
		var count := int(a.distance_to(b) / 16.0)
		var prev := a
		for i in count + 1:
			var k := float(i) / count
			var p := a.lerp(b, k) + Vector2(0, sin(k * PI) * 16.0)
			ci.draw_line(prev, p, Color(0.15, 0.1, 0.2, 0.6), 1.0)
			prev = p
			if i == 0 or i == count:
				continue
			var col: Color = BULB_COLORS[n % BULB_COLORS.size()]
			var flicker := 0.8 + 0.2 * sin(_t * 4.0 + n * 2.3)
			ci.draw_circle(p + Vector2(0, 3), 7.0, Color(col, 0.10 * flicker))
			ci.draw_circle(p + Vector2(0, 3), 3.5, Color(col, 0.25 * flicker))
			ci.draw_rect(Rect2(p + Vector2(-1, 1), Vector2(2, 3)), Color(col.lightened(0.4), 0.9))
			n += 1


# --- The outer yard ----------------------------------------------------------------

## The swing set's A-frame legs and two swings hanging from the bar (the bar itself is the platform).
func _draw_swing_set(ci: CanvasItem) -> void:
	var bar := SWING_SET
	var col := Color("d8402e")
	for x in [bar.position.x + 8.0, bar.end.x - 8.0]:
		SuburbArt.beam(ci, Vector2(x, bar.end.y), Vector2(x - 14, 110), 3, col)
		SuburbArt.beam(ci, Vector2(x, bar.end.y), Vector2(x + 14, 110), 3, col)
	for k in 2:
		var x0 := bar.position.x + 28.0 + k * 34.0
		var sway := 2.0 if k == 0 else -1.0   # the scenery is drawn once, so the swings hang still
		var seat := Vector2(x0 + 8 + sway, 80)
		ci.draw_line(Vector2(x0, bar.end.y), seat + Vector2(-8, 0), Color("6a6e78"), 1.0)
		ci.draw_line(Vector2(x0 + 16, bar.end.y), seat + Vector2(8, 0), Color("6a6e78"), 1.0)
		SuburbArt.box(ci, Rect2(seat.x - 9, seat.y, 18, 3), Color("f2c94c"))


func _draw_umbrella_pole(ci: CanvasItem) -> void:
	var x := UMBRELLA.get_center().x
	SuburbArt.box(ci, Rect2(x - 1, UMBRELLA.end.y, 3, TABLE.position.y - UMBRELLA.end.y), Color("e8dcc4"))


## A striped patio umbrella canopy; the flat top is what you stand on.
func _paint_umbrella(ci: CanvasItem, r: Rect2) -> void:
	var stripes := 8
	var w := r.size.x / stripes
	for k in stripes:
		var col := Color("2f8f8a") if k % 2 == 0 else Color("f4f1e6")
		var x := r.position.x + k * w
		ci.draw_rect(Rect2(x, r.position.y, w, r.size.y), col)
		# The scalloped valance hanging under the canopy.
		ci.draw_colored_polygon(PackedVector2Array([Vector2(x, r.end.y), Vector2(x + w, r.end.y),
				Vector2(x + w / 2.0, r.end.y + 4)]), col)
	ci.draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 1), Color(1.0, 0.75, 0.55))   # sunlit top
	SuburbArt.frame(ci, r, SuburbArt.OUTLINE)
	SuburbArt.box(ci, Rect2(-2, r.position.y - 4, 5, 4), Color("e8dcc4"))   # the finial


## A wooden picnic table with benches either side, and a bowl of chips on it.
func _paint_table(ci: CanvasItem, r: Rect2) -> void:
	var top := Rect2(r.position.x + 8, r.position.y, r.size.x - 16, 5)
	for x in [top.position.x + 10.0, top.end.x - 10.0]:   # crossed legs
		SuburbArt.beam(ci, Vector2(x - 8, r.end.y), Vector2(x + 4, top.end.y), 2)
		SuburbArt.beam(ci, Vector2(x + 8, r.end.y), Vector2(x - 4, top.end.y), 2)
	for b in [Rect2(r.position.x, r.position.y + 11, 14, 4), Rect2(r.end.x - 14, r.position.y + 11, 14, 4)]:
		SuburbArt.box(ci, b, SuburbArt.WOOD)
		SuburbArt.post(ci, b.get_center().x, b.end.y, r.end.y, 3)
	SuburbArt.box(ci, top, SuburbArt.WOOD_LIGHT)
	ci.draw_rect(Rect2(top.position.x + 1, top.position.y + 1, top.size.x - 2, 1), SuburbArt.WOOD_LIGHT.lightened(0.2))
	ci.draw_rect(Rect2(top.position.x + 20, top.position.y - 3, 12, 3), Color("e8e8f0"))
	ci.draw_rect(Rect2(top.position.x + 21, top.position.y - 5, 10, 2), Color("f2c94c"))   # chips
	ci.draw_rect(Rect2(top.end.x - 18, top.position.y - 7, 4, 7), Color("c0392b"))          # ketchup
	ci.draw_rect(Rect2(top.end.x - 17, top.position.y - 9, 2, 2), Color("f4f1e6"))


## A doghouse with a red roof and a bone over the door.
func _paint_doghouse(ci: CanvasItem, r: Rect2) -> void:
	var walls := Rect2(r.position.x + 3, r.position.y + 8, r.size.x - 6, r.size.y - 8)
	SuburbArt.box(ci, walls, Color("c98d55"))
	var y := walls.position.y + 4
	while y < walls.end.y:
		ci.draw_rect(Rect2(walls.position.x + 1, y, walls.size.x - 2, 1), Color("a8703e"))
		y += 5.0
	var door := Rect2(walls.get_center().x - 7, walls.end.y - 16, 14, 16)
	ci.draw_rect(door, Color("2a1c14"))
	ci.draw_circle(Vector2(door.get_center().x, door.position.y), 7, Color("2a1c14"))
	ci.draw_rect(Rect2(door.get_center().x - 4, door.position.y - 12, 8, 2), Color("f4f1e6"))   # the bone
	ci.draw_circle(Vector2(door.get_center().x - 4, door.position.y - 11), 1.5, Color("f4f1e6"))
	ci.draw_circle(Vector2(door.get_center().x + 4, door.position.y - 11), 1.5, Color("f4f1e6"))
	SuburbArt.box(ci, Rect2(r.position.x, r.position.y, r.size.x, 9), Color("b44a3a"))   # flat roof to stand on
	ci.draw_rect(Rect2(r.position.x + 1, r.position.y + 1, r.size.x - 2, 1), Color("ff9a5a"))
	ci.draw_rect(Rect2(r.position.x + 1, r.position.y + 7, r.size.x - 2, 1), Color("8a3428"))
	# A food bowl by the door.
	ci.draw_rect(Rect2(r.end.x + 2, r.end.y - 3, 9, 3), Color("3f7fe0"))
	ci.draw_rect(Rect2(r.end.x + 3, r.end.y - 4, 7, 1), Color("8a5a32"))


func _paint_swing_bar(ci: CanvasItem, r: Rect2) -> void:
	SuburbArt.box(ci, r, Color("d8402e"))
	ci.draw_rect(Rect2(r.position.x + 1, r.position.y + 1, r.size.x - 2, 1), Color("ff9a5a"))
