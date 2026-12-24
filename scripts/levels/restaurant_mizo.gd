class_name RestaurantMizo
extends Level
## Restaurant Mizo, the all-you-can-eat sushi place in an old white Dutch house, as a dollhouse cut-away.
## On the left you're outside on the brick pavers in front of the white facade, under its orange tiled roof: a window
## with a navy awning, the street lamp with its blue road signs, the black oval Mizo sign on its iron bracket over the
## door and the gutter along the roof. Walk through the cut-away wall and you're inside: warm red walls, woven
## pendant lamps, oak tables, the big Mizo logo over the sushi bar and an open kitchen on the right.
##   Sushi belt: the bar's conveyor carries whoever stands on it (and the plates, and any weapon) toward the kitchen.
##   Flambé wok: every so often the chef tosses the wok and a pillar of fire roars up to the hood. It sears and
##   launches anyone in it, including whoever is on the shelf above. The wok glows and sizzles first.
##   Pendant lamps swing when someone barges through them.
## Off the quay on the left (into the canal) or past the kitchen wall on the right is a ring-out.

const FLOOR := Rect2(-500, 110, 1000, 70)
const CUT_X := -160.0                            # the front wall stops here: inside from here on
const FACADE := Rect2(-450, -92, 290, 202)
const INSIDE := Rect2(-156, -92, 650, 202)
const EAVE := Rect2(-462, -97, 304, 6)           # the gutter: one jump from the lamp or the sign bracket
const AWNING := Rect2(-434, 36, 66, 6)           # over the left window, one jump from the pavers
const LAMP_X := -340.0
const LAMP_HEAD := Rect2(LAMP_X - 2, -30, 30, 5) # the street lamp's head, one jump from the road signs
const ROAD_SIGNS := Rect2(LAMP_X - 30, 16, 62, 5)   # the top road sign: a double jump from the pavers
const BRACKET := Rect2(-258, -28, 52, 5)         # the iron bracket the Mizo sign hangs from
const DOOR := Rect2(-244, 48, 26, 62)
const TABLE_A := Rect2(-132, 82, 66, 5)
const BAR := Rect2(-24, 66, 196, 44)             # the sushi bar; its top is the conveyor belt
const BEAM := Rect2(-40, -8, 170, 8)             # a double jump from the floor, one from the belt
const TABLE_B := Rect2(206, 82, 66, 5)
const STOVE := Rect2(330, 76, 112, 34)
const SHELF := Rect2(300, -20, 100, 5)           # a double jump from the stove (room for Chris under it), in the flambé
const WOK_X := 380.0
const HOOD := Rect2(WOK_X - 32, -72, 64, 18)
const FLAME := Rect2(WOK_X - 20, -54, 40, 130)   # the flambé pillar, from the wok up to the hood
const LAMP_ANCHORS := [Vector2(-99, -92), Vector2(239, -92)]
const LAMP_LEN := 82.0
const LAMP_R := 12.0

const BELT_SPEED := 70.0
const FLAMBE_DAMAGE := 10.0
const FLAMBE_KNOCKBACK := Vector2(-220, -540)
const HEAT_TIME := 1.4
const BURST_TIME := 0.7

const SKY_TOP := Color("2f86d8")
const SKY_LOW := Color("a8d4f2")
const PLASTER := Color("f2f0ea")
const TILE := Color("d4623a")
const NAVY := Color("2a3550")
const WALL_RED := Color("a8442c")
const OAK := Color("d9b48a")
const INK := Color("241a18")
const SHRIMP := Color("ee5a1c")
const SIGN_BLUE := Color("1f5fb4")

enum Wok { IDLE, HEAT, BURST }

var _belt: StaticBody2D
var _belt_art: Node2D
var _kitchen_art: Node2D
var _flame_art: Node2D
var _lamps_art: Node2D
var _glow: Node2D
var _t := 0.0
var _wok := Wok.IDLE
var _wok_timer := 6.0
var _flambe_hit := {}            # Fighter -> already hit by this burst
var _lamp_angle: Array[float] = [0.0, 0.0]
var _lamp_vel: Array[float] = [0.0, 0.0]
var _lamp_cooldown: Array[float] = [0.0, 0.0]
var _steam_timer := 0.0


func build() -> void:
	spawns = [Vector2(-290, 60), Vector2(240, 40), Vector2(-100, 30), Vector2(80, -40)]
	drop_range = Vector2(-460, 460)
	light_dir = Vector2(-0.6, -0.8)
	rim_color = Color(1.0, 0.82, 0.6)
	rim_strength = 0.4
	mood = "cosy"
	outdoors = false
	ambient = Color(1.0, 0.95, 0.9)
	_build_backdrop()
	add_art(_draw_canal, -9)
	add_art(_draw_building, -8)
	add_art(_draw_scenery, -6)
	add_platform(FLOOR, _paint_floor)
	add_platform(EAVE, _paint_gutter, -4, true)
	add_platform(AWNING, _paint_awning, -4, true)
	add_platform(ROAD_SIGNS, _paint_top_sign, -4, true)
	add_platform(LAMP_HEAD, _paint_lamp_head, -4, true)
	add_platform(BRACKET, _paint_bracket, -4, true)
	add_platform(TABLE_A, _paint_table, -3, true)
	add_platform(TABLE_B, _paint_table, -3, true)
	add_platform(BEAM, _paint_beam, -4, true)
	add_platform(SHELF, _paint_shelf, -4, true)
	_kitchen_art = add_art(_paint_chef, -4)
	add_platform(STOVE, _paint_stove, -3)
	_belt = add_platform(BAR, _paint_bar, -3)
	_belt.constant_linear_velocity = Vector2(BELT_SPEED, 0)   # ragdolls and weapons ride it by friction
	_belt.set_meta("conveyor", BELT_SPEED)                    # standing fighters ride it (Fighter.floor_speed)
	_belt_art = add_art(_paint_belt, -3)
	_lamps_art = add_art(_paint_lamps, -3)
	# Smashable props: a bin on the street, a plant pot each side of the door, a fish crate in the kitchen.
	add_destructible(Destructible.Kind.BIN, Vector2(-470, FLOOR.position.y))
	add_destructible(Destructible.Kind.POT, Vector2(-254, FLOOR.position.y))
	add_destructible(Destructible.Kind.POT, Vector2(-208, FLOOR.position.y))
	add_destructible(Destructible.Kind.CRATE, Vector2(470, FLOOR.position.y))
	_flame_art = add_art(_paint_flambe, 12)   # in front of the fighters: they're engulfed
	_glow = add_art(_paint_glow, 14)
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_glow.material = add
	var sun := SunLight.new()
	sun.origin = Vector2(-700, -420)
	sun.direction = Vector2(0.45, 1.0)
	sun.color = Color(1.0, 0.95, 0.8)
	sun.strength = 0.06
	sun.shafts = 4
	add_child(sun)


func _process(delta: float) -> void:
	_t += delta
	_belt_art.queue_redraw()
	_kitchen_art.queue_redraw()
	_flame_art.queue_redraw()
	_lamps_art.queue_redraw()
	_glow.queue_redraw()
	_steam_timer -= delta
	if _steam_timer <= 0.0:
		_steam_timer = randf_range(0.5, 0.9) if _wok == Wok.IDLE else 0.12
		Vfx.smoke(self, Vector2(WOK_X + randf_range(-8, 8), STOVE.position.y - 6), 1, Color(0.95, 0.95, 0.95, 0.5))


func _physics_process(delta: float) -> void:
	_update_wok(delta)
	_update_lamps(delta)


# --- Gimmicks -----------------------------------------------------------------

func _update_wok(delta: float) -> void:
	_wok_timer -= delta
	if _wok_timer > 0.0:
		if _wok == Wok.BURST:
			_burn_check()
		return
	match _wok:
		Wok.IDLE:
			_wok = Wok.HEAT
			_wok_timer = HEAT_TIME
			Audio.play_at("sizzle", Vector2(WOK_X, STOVE.position.y), -6.0, 0.8)
		Wok.HEAT:
			_wok = Wok.BURST
			_wok_timer = BURST_TIME
			_flambe_hit.clear()
			var at := Vector2(WOK_X, STOVE.position.y - 10)
			Audio.play_at("whoosh_big", at, -2.0, 0.8)
			Audio.play_at("sizzle", at, -1.0, 1.2)
			Vfx.sparks(self, at, Color("ffb03a"), 24, 320.0, Vector2.UP)
			Vfx.comic_word(self, Vector2(WOK_X, FLAME.position.y - 10), "FLAMBÉ!", Color("ff8a3a"), true)
			impact(1.5, at, Color("ff8a3a"))
			_burn_check()
		Wok.BURST:
			_wok = Wok.IDLE
			_wok_timer = randf_range(7.0, 11.0)
			Vfx.smoke(self, Vector2(WOK_X, HOOD.end.y), 8, Color(0.4, 0.38, 0.38, 0.7))


func _burn_check() -> void:
	for f: Fighter in fighters():
		if not is_instance_valid(f) or f.torso == null or not f.alive or _flambe_hit.has(f):
			continue
		for part: RigidBody2D in f.parts.values():
			if not FLAME.has_point(part.global_position):
				continue
			_flambe_hit[f] = true
			# Always up and back toward the dining room: a scare, not a free ring-out over the kitchen wall.
			var at := part.global_position
			f.take_hit(FLAMBE_DAMAGE, FLAMBE_KNOCKBACK, part, true, null,
					Fighter.Guard.NONE)
			f.scorch(2.2)
			Vfx.sparks(self, at, Color("ff9a3a"), 16, 240.0, Vector2.UP)
			Vfx.smoke(self, at, 6, Color(0.35, 0.32, 0.32, 0.8))
			Audio.play_at("sizzle", at, -2.0)
			break


func _update_lamps(delta: float) -> void:
	for i in LAMP_ANCHORS.size():
		_lamp_cooldown[i] -= delta
		var center := _lamp_pos(i)
		if _lamp_cooldown[i] <= 0.0:
			for f: Fighter in fighters():
				if not is_instance_valid(f) or f.torso == null:
					continue
				for part: RigidBody2D in f.parts.values():
					if part.global_position.distance_to(center) < LAMP_R + 5.0 and absf(part.linear_velocity.x) > 40.0:
						_lamp_vel[i] += clampf(part.linear_velocity.x * 0.006, -3.0, 3.0)
						_lamp_cooldown[i] = 0.35
						Audio.play_at("clunk_1", center, -14.0, 1.6)
						break
		# A damped pendulum.
		_lamp_vel[i] += (-_lamp_angle[i] * 9.8 / (LAMP_LEN / 60.0) - _lamp_vel[i] * 0.6) * delta
		_lamp_angle[i] = clampf(_lamp_angle[i] + _lamp_vel[i] * delta, -1.2, 1.2)


func _lamp_pos(i: int) -> Vector2:
	var anchor: Vector2 = LAMP_ANCHORS[i]
	return anchor + Vector2(sin(_lamp_angle[i]), cos(_lamp_angle[i])) * LAMP_LEN


# --- Backdrop -------------------------------------------------------------------

func _build_backdrop() -> void:
	_layer(0.0, -30, _draw_sky)
	_layer(0.1, -29, _draw_clouds)
	_layer(0.35, -28, _draw_village, SuburbArt.haze_material(SKY_LOW, 0.3, 0.1, -60.0, 100.0, 0.3))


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
	SuburbArt.sky(ci, SKY_TOP.darkened(0.1), Color("62a8e4"), SKY_LOW, 80.0)
	SuburbArt.glow(ci, Vector2(-420, -160), 170, Color(1.0, 0.97, 0.85, 0.5), 10)
	# High streaks of cirrus.
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	for i in 10:
		var p := Vector2(rng.randf_range(-900, 900), rng.randf_range(-420, -260)).floor()
		var w := rng.randf_range(60, 140)
		ci.draw_rect(Rect2(p, Vector2(w, 2)), Color(1, 1, 1, 0.28))
		ci.draw_rect(Rect2(p + Vector2(w * 0.2, 3), Vector2(w * 0.6, 1)), Color(1, 1, 1, 0.2))


func _draw_clouds(ci) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	for i in 18:
		SuburbArt.cloud(ci, Vector2(rng.randf_range(-800, 800), rng.randf_range(-300, -40)).floor(), rng.randf_range(0.8, 1.6),
				Color("b8d4ec"))


## A Dutch village street behind: gabled brick houses, bare winter trees and a church spire.
func _draw_village(ci) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	var base := 120.0
	var bricks := [Color("8a5a48"), Color("9a6a52"), Color("7a6a62"), Color("a8a49a")]
	# The far quay: a cobbled street in front of the houses, and its brick wall down to the water.
	ci.draw_rect(Rect2(-1200, base + 14, 2400, 500), Color("4a2e2a"))
	SuburbArt.gradient(ci, Rect2(-1200, base - 1, 2400, 13), [[0.0, Color("8a7f7c")], [1.0, Color("a89c94")]])
	ci.draw_rect(Rect2(-1200, base + 12, 2400, 3), Color("c8beb2"))
	for k in 260:
		ci.draw_rect(Rect2(-1200 + (k * 53) % 2400, base + 2 + (k * 7) % 9, 5, 1), Color("75696a"))
	for k in 500:
		var brick := Vector2(-1200 + (k * 9.6), base + 17 + (k % 3) * 5)
		ci.draw_rect(Rect2(brick, Vector2(8, 3)), Color("6e443a").darkened(0.06 * (k % 4)))
	var x := -1000.0
	while x < 1000.0:
		var w := rng.randf_range(44, 70)
		var h := rng.randf_range(60, 90)
		var top := base - h
		var col: Color = bricks[rng.randi() % bricks.size()]
		ci.draw_rect(Rect2(x, top, w, h), col)
		for by in range(int(top) + 4, int(base), 4):
			ci.draw_rect(Rect2(x, by, w, 1), col.darkened(0.1))
		SuburbArt.shade_wall(ci, Rect2(x, top, w, h), -1.0)
		var roof := Color("3a4258") if rng.randf() < 0.5 else Color("a8503a")
		SuburbArt.poly(ci, PackedVector2Array([Vector2(x - 2, top), Vector2(x + w / 2.0, top - w * 0.55),
				Vector2(x + w + 2, top)]), roof)
		for k in 2:
			for row in 2:
				SuburbArt.window(ci, Rect2(roundf(x + 8 + k * (w - 26)), roundf(top + 10 + row * 24), 10, 14))
		ci.draw_rect(Rect2(roundf(x + w / 2.0 - 5), base - 17, 10, 17), [Color("2f4a3e"), Color("6a2a28"), Color("2a3a5a")][int(w) % 3])   # the front door
		x += w + rng.randf_range(4, 24)
	# The church tower and spire, far right.
	var tx := 620.0
	ci.draw_rect(Rect2(tx, base - 150, 34, 150), Color("8a5a48"))
	SuburbArt.shade_wall(ci, Rect2(tx, base - 150, 34, 150), -1.0)
	SuburbArt.poly(ci, PackedVector2Array([Vector2(tx - 2, base - 150), Vector2(tx + 17, base - 240), Vector2(tx + 36, base - 150)]),
			Color("4a5a6a"))
	ci.draw_circle(Vector2(tx + 17, base - 128), 7, Color("e8e0c8"))
	ci.draw_line(Vector2(tx + 17, base - 248), Vector2(tx + 17, base - 238), INK, 1.0)
	# Bare trees.
	for i in 9:
		var bx := rng.randf_range(-900, 900)
		var bh := rng.randf_range(70, 110)
		SuburbArt.bare_tree(ci, Vector2(bx, base + 4), bh, rng, Color("5a4a44"))


## The canal past the quay on the left, and the gap past the kitchen wall on the right.
func _draw_canal(ci) -> void:
	var water := Rect2(-1200, 150, 700, 400)
	SuburbArt.gradient(ci, water, [[0.0, Color("5a94aa")], [0.12, Color("3a6a80")], [1.0, Color("1c3a50")]])
	for k in 10:
		var y := water.position.y + 4 + k * 9
		var off := fmod(k * 37.0, 60.0)
		var xx := water.position.x + off
		while xx < water.end.x:
			ci.draw_rect(Rect2(xx, y, 14, 1), Color("6aa0b8"))
			xx += 60.0
	ci.draw_rect(Rect2(water.position.x, water.position.y, water.size.x, 2), Color("a8d4f2"))
	# A low railing on the far bank.
	for k in 12:
		ci.draw_rect(Rect2(-980 + k * 40, 128, 2, 22), Color("2a2a30"))
	ci.draw_rect(Rect2(-1000, 128, 500, 2), Color("2a2a30"))


# --- The house --------------------------------------------------------------------

func _draw_building(ci) -> void:
	_draw_roof(ci)
	_draw_facade(ci)
	_draw_interior(ci)
	# The cut-away wall: white plaster on both faces, brick in between.
	var cut := Rect2(CUT_X - 6, -92, 10, 202)
	ci.draw_rect(cut, Color("b05a3a"))
	for y in range(-90, 110, 6):
		ci.draw_rect(Rect2(cut.position.x, y, cut.size.x, 1), Color("8a4028"))
	ci.draw_rect(Rect2(cut.position.x, -92, 2, 202), PLASTER)
	ci.draw_rect(Rect2(cut.end.x - 2, -92, 2, 202), PLASTER.darkened(0.1))
	SuburbArt.frame(ci, cut, SuburbArt.OUTLINE)
	# The back corner of the house, cut away the same way.
	var back := Rect2(INSIDE.end.x, -92, 8, 202)
	ci.draw_rect(back, Color("b05a3a"))
	for y in range(-90, 110, 6):
		ci.draw_rect(Rect2(back.position.x, y, back.size.x, 1), Color("8a4028"))
	ci.draw_rect(Rect2(back.end.x - 2, -92, 2, 202), PLASTER)
	SuburbArt.frame(ci, back, SuburbArt.OUTLINE)


func _draw_roof(ci) -> void:
	var l := FACADE.position.x - 14.0
	var r := INSIDE.end.x + 18.0
	var top := -196.0
	var roof := PackedVector2Array([Vector2(l, -92), Vector2(r, -92), Vector2(r - 34, top), Vector2(l + 38, top)])
	SuburbArt.poly(ci, roof, TILE)
	# Rows of pantiles: a wavy shadow line per row, the joints staggered.
	var y := -96.0
	var row := 0
	while y > top + 2:
		var k := (y + 92.0) / (top + 92.0)
		var x0 := lerpf(l, l + 38, k) + 2
		var x1 := lerpf(r, r - 34, k) - 2
		ci.draw_rect(Rect2(x0, y, x1 - x0, 1), TILE.darkened(0.3))
		ci.draw_rect(Rect2(x0, y - 1, x1 - x0, 1), TILE.lightened(0.15))
		var x := x0 + (4.0 if row % 2 else 0.0)
		while x < x1:
			ci.draw_rect(Rect2(x, y - 6, 1, 6), TILE.darkened(0.2))
			x += 9.0
		y -= 7.0
		row += 1
	ci.draw_rect(Rect2(l + 38, top - 3, r - l - 72, 4), TILE.darkened(0.35))   # ridge
	var worn := RandomNumberGenerator.new()
	worn.seed = 7
	for i in 170:   # sun-bleached, sooty and mossy tiles
		var line := worn.randi_range(0, 13)
		var k := (4.0 + line * 7.0) / 104.0
		var tx := lerpf(lerpf(l, l + 38, k) + 3, lerpf(r, r - 34, k) - 12, worn.randf())
		ci.draw_rect(Rect2(roundf(tx), -101 - line * 7, 8, 4),
				[Color(1.0, 0.8, 0.5, 0.2), Color(0.25, 0.05, 0.1, 0.22), Color(0.4, 0.5, 0.2, 0.22)][i % 3])
	SuburbArt.shade_roof(ci, PackedVector2Array([roof[3], roof[2], roof[1], roof[0]]), 1.2)
	# A chimney and a dormer over the facade.
	SuburbArt.box(ci, Rect2(150, top - 24, 18, 30), Color("8a4a3a"))
	SuburbArt.box(ci, Rect2(147, top - 28, 24, 5), Color("6a3a2e"))
	var d := Rect2(-360, -160, 56, 52)
	SuburbArt.poly(ci, PackedVector2Array([Vector2(d.position.x - 6, d.position.y), Vector2(d.get_center().x, d.position.y - 22),
			Vector2(d.end.x + 6, d.position.y)]), TILE.darkened(0.1))
	SuburbArt.box(ci, d, PLASTER)
	SuburbArt.shade_wall(ci, d, -1.0)
	SuburbArt.window(ci, Rect2(d.position.x + 12, d.position.y + 10, 32, 30), Color("f4f1e6"))
	_awning(ci, Rect2(d.position.x + 8, d.position.y + 6, 40, 6))


func _draw_facade(ci) -> void:
	var f := FACADE
	SuburbArt.box(ci, f, PLASTER)
	ci.draw_rect(Rect2(f.position.x + 1, f.position.y + 1, 4, f.size.y - 2), PLASTER.darkened(0.08))
	ci.draw_rect(Rect2(f.position.x, f.position.y, f.size.x, 6), Color("2f3440"))   # the dark eave board
	ci.draw_rect(Rect2(f.position.x, FLOOR.position.y - 10, f.size.x, 10), Color("5a5f66"))   # plinth
	var plaster := RandomNumberGenerator.new()
	plaster.seed = 3
	for i in 26:   # old plaster: faint stains and pale patches
		SuburbArt.soft(ci, Vector2(plaster.randf_range(f.position.x + 40, f.end.x - 40), plaster.randf_range(f.position.y + 20, FLOOR.position.y - 26)),
				Vector2(plaster.randf_range(14, 38), plaster.randf_range(5, 12)), Color(0.72, 0.62, 0.5, 0.18) if i % 2 else Color(1, 1, 1, 0.4))
	for y in range(int(f.position.y) + 8, int(FLOOR.position.y) - 12, 12):   # corner stones up the left edge
		SuburbArt.box(ci, Rect2(f.position.x, y, 12 if (y / 12) % 2 == 0 else 8, 11), Color("d8cfbf"), Color("a89c8a"))
	ci.draw_rect(Rect2(f.position.x, 4, f.size.x, 4), Color("e0d8c8"))   # the string course between the floors
	ci.draw_rect(Rect2(f.position.x, 8, f.size.x, 2), Color(0.1, 0.04, 0.2, 0.2))
	SuburbArt.shade_wall(ci, Rect2(f.position.x, f.position.y + 6, f.size.x, FLOOR.position.y - f.position.y - 6), -1.0, 0.85)
	# Upper windows with their own little awnings.
	for wx in [-420.0, -306.0]:
		var w := Rect2(wx, -62, 28, 34)
		SuburbArt.window(ci, w, Color("f4f1e6"))
		ci.draw_rect(w.grow(-3), Color(1.0, 0.8, 0.5, 0.2))
		_awning(ci, Rect2(w.position.x - 3, w.position.y - 6, w.size.x + 6, 6))
	# The big window under the awning platform, the warm dining room glowing through net curtains.
	var big := Rect2(AWNING.position.x + 4, AWNING.end.y + 6, AWNING.size.x - 8, 48)
	SuburbArt.box(ci, big, Color("3a2a2a"))
	ci.draw_rect(big.grow(-3), Color("e8a060"))
	ci.draw_rect(Rect2(big.position.x + 3, big.position.y + 3, big.size.x - 6, 18), Color("f4ece0"))   # nets
	ci.draw_rect(Rect2(big.get_center().x, big.position.y, 1, big.size.y), Color("3a2a2a"))
	# The second window with the All You Can Eat poster in it.
	var poster_win := Rect2(-318, 54, 50, 42)
	_awning(ci, Rect2(poster_win.position.x - 3, poster_win.position.y - 7, poster_win.size.x + 6, 6))
	SuburbArt.box(ci, poster_win, Color("3a2a2a"))
	ci.draw_rect(poster_win.grow(-3), Color("1a1a22"))
	var poster := poster_win.grow(-6)
	ci.draw_rect(Rect2(poster.position.x, poster.position.y, poster.size.x, 12), Color("e8604a"))   # sushi photo
	for k in 4:
		ci.draw_rect(Rect2(poster.position.x + 3 + k * 9, poster.position.y + 4, 6, 4), Color("f4f1e6"))
		ci.draw_rect(Rect2(poster.position.x + 3 + k * 9, poster.position.y + 3, 6, 2), [SHRIMP, Color("d83a3a"), Color("f0a040"), INK][k])
	SuburbArt.sign_text(ci, Rect2(poster.position.x, poster.position.y + 13, poster.size.x, 16),
			PackedStringArray(["ALL YOU", "CAN EAT"]), Color.WHITE, 7)
	# The front door: dark grey-green, a transom light, a lantern each side.
	SuburbArt.box(ci, DOOR.grow_individual(3, 3, 3, 0), PLASTER.darkened(0.12))
	SuburbArt.box(ci, DOOR, Color("3a4446"))
	ci.draw_rect(Rect2(DOOR.position.x + 3, DOOR.position.y + 3, DOOR.size.x - 6, 10), Color("6a9a7a"))   # transom
	SuburbArt.frame(ci, Rect2(DOOR.position.x + 4, DOOR.position.y + 18, DOOR.size.x - 8, 18), Color("2a3234"))
	SuburbArt.frame(ci, Rect2(DOOR.position.x + 4, DOOR.position.y + 40, DOOR.size.x - 8, 18), Color("2a3234"))
	ci.draw_rect(Rect2(DOOR.end.x - 6, DOOR.position.y + 36, 2, 3), Color("d8b860"))
	for lx in [DOOR.position.x - 12.0, DOOR.end.x + 8.0]:
		SuburbArt.box(ci, Rect2(lx, DOOR.position.y + 6, 6, 9), Color("2a2a30"))
		ci.draw_rect(Rect2(lx + 1, DOOR.position.y + 8, 4, 5), Color("ffd890"))
	# The coat-of-arms plaque.
	var shield := PackedVector2Array([Vector2(-200, 56), Vector2(-180, 56), Vector2(-180, 74), Vector2(-190, 82), Vector2(-200, 74)])
	SuburbArt.poly(ci, shield, Color("4a3a5a"))
	ci.draw_circle(Vector2(-190, 67), 4, Color("d8a040"))
	ci.draw_circle(Vector2(-190, 67), 2, Color("b03a2a"))


func _draw_interior(ci) -> void:
	var r := INSIDE
	ci.draw_rect(r, WALL_RED)
	ci.draw_rect(Rect2(r.position.x, FLOOR.position.y - 8, r.size.x, 8), WALL_RED.darkened(0.35))   # skirting
	# The wood ceiling with dark beams.
	ci.draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 14), Color("c8a27a"))
	var x := r.position.x + 10
	while x < r.end.x:
		ci.draw_rect(Rect2(x, r.position.y, 8, 14), Color("4a3024"))
		x += 44.0
	ci.draw_rect(Rect2(r.position.x, r.position.y + 13, r.size.x, 2), Color("3a2418"))
	# Dark wood panelling along the bottom, the wall above it lit in warm pools by the lamps.
	for lamp: Vector2 in LAMP_ANCHORS:
		SuburbArt.soft(ci, Vector2(lamp.x + (24.0 if lamp.x < 0.0 else 0.0), 0), Vector2(110, 90), Color(1.0, 0.56, 0.26, 0.42))
	SuburbArt.soft(ci, Vector2(BAR.get_center().x, 30), Vector2(150, 60), Color(1.0, 0.5, 0.26, 0.3))
	var panel := Rect2(r.position.x, 70, r.size.x, FLOOR.position.y - 70)
	SuburbArt.gradient(ci, panel, [[0.0, Color("6e3022")], [1.0, Color("3e1a16")]])
	ci.draw_rect(Rect2(panel.position.x, panel.position.y - 2, panel.size.x, 2), Color("c0744a"))
	ci.draw_rect(Rect2(panel.position.x, panel.position.y, panel.size.x, 2), Color(0.1, 0.02, 0.06, 0.5))
	x = panel.position.x + 6
	while x < panel.end.x - 24:
		SuburbArt.frame(ci, Rect2(x, panel.position.y + 6, 24, panel.size.y - 12), Color("8a4430"))
		ci.draw_rect(Rect2(x, panel.end.y - 7, 24, 1), Color("2a100e"))
		x += 30.0
	SuburbArt.gradient(ci, Rect2(r.position.x, r.position.y + 15, r.size.x, 34), [[0.0, Color(0.12, 0.0, 0.08, 0.55)],
			[1.0, Color(0.12, 0.0, 0.08, 0.0)]])   # the ceiling's shadow
	# A wooden slat screen behind the first table.
	var screen := Rect2(r.position.x + 4, r.position.y + 15, 58, FLOOR.position.y - r.position.y - 15)
	ci.draw_rect(screen, Color("6a3a22"))
	x = screen.position.x + 1
	while x < screen.end.x - 2:
		ci.draw_rect(Rect2(x, screen.position.y, 4, screen.size.y), Color("c48a52"))
		ci.draw_rect(Rect2(x, screen.position.y, 1, screen.size.y), Color("d8a06a"))
		x += 6.0
	SuburbArt.shade_wall(ci, screen, 1.0)
	# The Mizo logo painted big on the wall over the sushi bar, in black calligraphy ink.
	_draw_logo(ci, Vector2(BAR.get_center().x + 6, -50), 190.0, INK, WALL_RED.lightened(0.5))
	# Framed prints and a tall potted bamboo by the kitchen.
	for fx in [176.0, 230.0]:
		var pic := Rect2(fx, -30, 30, 40)
		SuburbArt.box(ci, pic, Color("f0e6d0"), INK)
		ci.draw_line(pic.position + Vector2(6, 32), pic.position + Vector2(15, 10), INK, 1.0)
		ci.draw_line(pic.position + Vector2(15, 10), pic.position + Vector2(24, 32), INK, 1.0)
		ci.draw_circle(pic.position + Vector2(22, 9), 3, Color("c0392b"))
	var bamboo_x := 288.0
	SuburbArt.box(ci, Rect2(bamboo_x - 8, 92, 16, 18), Color("2a2a30"))
	for k in 3:
		var sx := bamboo_x - 4 + k * 4
		ci.draw_line(Vector2(sx, 92), Vector2(sx + (k - 1) * 6, 10 + k * 8), Color("7a9a3a"), 2.0)
		for j in 5:
			var p := Vector2(sx + (k - 1) * 6 * (j / 5.0), 80 - j * 14)
			ci.draw_line(p, p + Vector2(8 if j % 2 else -8, -4), Color("4f8a3c"), 2.0)
	# The kitchen: white tiles, a pass shelf, and the extractor hood over the wok.
	var kitchen := Rect2(STOVE.position.x - 34, r.position.y + 15, r.end.x - STOVE.position.x + 34, FLOOR.position.y - r.position.y - 15)
	ci.draw_rect(kitchen, Color("e4e6e8"))
	var ty := kitchen.position.y
	while ty < kitchen.end.y:
		ci.draw_rect(Rect2(kitchen.position.x, ty, kitchen.size.x, 1), Color("b8bcc0"))
		ty += 8.0
	x = kitchen.position.x
	while x < kitchen.end.x:
		ci.draw_rect(Rect2(x, kitchen.position.y, 1, kitchen.size.y), Color("b8bcc0"))
		x += 8.0
	SuburbArt.shade_wall(ci, kitchen, -1.0, 0.9)
	SuburbArt.soft(ci, Vector2(WOK_X, 0), Vector2(74, 70), Color(1.0, 0.94, 0.78, 0.6))
	SuburbArt.frame(ci, kitchen, SuburbArt.OUTLINE)
	SuburbArt.poly(ci, PackedVector2Array([Vector2(HOOD.position.x + 8, HOOD.position.y), Vector2(HOOD.end.x - 8, HOOD.position.y),
			Vector2(HOOD.end.x, HOOD.end.y), Vector2(HOOD.position.x, HOOD.end.y)]), Color("9aa3ad"))
	SuburbArt.box(ci, Rect2(HOOD.get_center().x - 8, r.position.y + 14, 16, HOOD.position.y - r.position.y - 14), Color("8a929c"))
	ci.draw_rect(Rect2(HOOD.position.x + 2, HOOD.end.y - 3, HOOD.size.x - 4, 2), Color("5a626c"))
	# A big steel fridge at the back.
	var fridge := Rect2(446, 22, 42, 88)
	SuburbArt.box(ci, fridge, Color("c4cad0"))
	SuburbArt.shade_wall(ci, fridge.grow(-1), -1.0, 0.9)
	ci.draw_rect(Rect2(fridge.position.x + 1, fridge.position.y + 30, fridge.size.x - 2, 1), SuburbArt.OUTLINE)
	ci.draw_rect(Rect2(fridge.position.x + 4, fridge.position.y + 8, 2, 16), Color("6a727c"))
	ci.draw_rect(Rect2(fridge.position.x + 4, fridge.position.y + 36, 2, 24), Color("6a727c"))


## The Mizo logo: "Miz" in one long brush stroke, a pair of chopsticks for the "o" holding an ebi shrimp, and
## "Sushi Asian Fusion" underneath. `width` is the whole logo's width; points are traced from the 1120x374 original.
func _draw_logo(ci, center: Vector2, width: float, ink: Color, tag_col := Color(0, 0, 0, 0)) -> void:
	var s := width / 1120.0
	var o := Vector2(560, 187)
	var pen := maxf(22.0 * s, 1.5)
	var to := func(p: Vector2) -> Vector2: return center + (p - o) * s
	var stroke := PackedVector2Array()
	for p in [Vector2(20, 350), Vector2(110, 220), Vector2(200, 100), Vector2(250, 35), Vector2(275, 10), Vector2(272, 40),
			Vector2(245, 120), Vector2(218, 200), Vector2(212, 245), Vector2(222, 272), Vector2(240, 262), Vector2(290, 200),
			Vector2(340, 140), Vector2(375, 108), Vector2(392, 112), Vector2(380, 150), Vector2(355, 215), Vector2(350, 258),
			Vector2(362, 278), Vector2(390, 252), Vector2(430, 205), Vector2(415, 250), Vector2(420, 274), Vector2(445, 270),
			Vector2(480, 240), Vector2(520, 228), Vector2(575, 226), Vector2(590, 234), Vector2(560, 255), Vector2(530, 276),
			Vector2(575, 272), Vector2(620, 262), Vector2(650, 262)]:
		stroke.append(to.call(p))
	ci.draw_polyline(stroke, ink, pen, true)
	ci.draw_circle(to.call(Vector2(455, 157)), pen * 0.75, ink)   # the dot on the i
	# The chopsticks, and the shrimp pinched between them.
	ci.draw_line(to.call(Vector2(630, 208)), to.call(Vector2(1100, 84)), ink, pen * 0.7)
	ci.draw_line(to.call(Vector2(640, 282)), to.call(Vector2(1110, 214)), ink, pen * 0.7)
	var body := PackedVector2Array()
	for k in 16:
		var a := PI + TAU * k / 16.0
		body.append(to.call(Vector2(740, 232) + Vector2(cos(a) * 66.0, sin(a) * (34.0 if sin(a) < 0.0 else 26.0))))
	ci.draw_colored_polygon(body, SHRIMP)
	ci.draw_colored_polygon(PackedVector2Array([to.call(Vector2(790, 214)), to.call(Vector2(818, 204)),
			to.call(Vector2(810, 222)), to.call(Vector2(820, 234)), to.call(Vector2(792, 230))]), SHRIMP)
	for k in 3:   # the shell segments
		var sx := 700.0 + k * 26.0
		ci.draw_line(to.call(Vector2(sx, 206)), to.call(Vector2(sx + 8, 256)), SHRIMP.lightened(0.35), maxf(pen * 0.3, 1.0))
	if tag_col.a > 0.0:
		var tag_h := maxf(46.0 * s, 5.0)
		SuburbArt.sign_text(ci, Rect2(to.call(Vector2(330, 330)), Vector2(400.0 * s, tag_h)),
				PackedStringArray(["Sushi Asian Fusion"]), tag_col, 8)


func _awning(ci, r: Rect2) -> void:
	ci.draw_rect(r, NAVY)
	var n := maxi(int(r.size.x / 8.0), 2)
	var w := r.size.x / n
	for k in n:
		var x := r.position.x + k * w
		ci.draw_colored_polygon(PackedVector2Array([Vector2(x, r.end.y), Vector2(x + w, r.end.y), Vector2(x + w / 2.0, r.end.y + 3)]),
				NAVY)
	ci.draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 1), NAVY.lightened(0.3))
	SuburbArt.frame(ci, r, SuburbArt.OUTLINE)


# --- Scenery around the play area ------------------------------------------------------

func _draw_scenery(ci) -> void:
	# The street lamp (its head is a platform) with the blue road signs on its pole.
	var pole_x := LAMP_X
	SuburbArt.box(ci, Rect2(pole_x - 2, LAMP_HEAD.end.y, 5, FLOOR.position.y - LAMP_HEAD.end.y), Color("8a929c"))
	ci.draw_rect(Rect2(pole_x - 1, LAMP_HEAD.end.y, 1, FLOOR.position.y - LAMP_HEAD.end.y), Color("c4cad0"))
	# Up the pole above the top sign (the one you stand on), clear of the window awnings.
	var signs := [["Enkhuizen", -1.0, -16.0], ["Grootebroek", 1.0, -16.0], ["Hoorn", -1.0, -5.0]]
	for entry: Array in signs:
		var dir: float = entry[1]
		var plate := Rect2(pole_x + (2.0 if dir > 0.0 else -56.0), float(entry[2]), 54, 9)
		_road_sign(ci, plate, String(entry[0]), dir)
	# Bollards along the pavement.
	for bx in [-488.0, -380.0, -282.0, -176.0]:
		SuburbArt.box(ci, Rect2(bx - 3, FLOOR.position.y - 16, 7, 16), Color("4a4448"))
		ci.draw_rect(Rect2(bx - 2, FLOOR.position.y - 15, 2, 14), Color("6a6468"))
		ci.draw_rect(Rect2(bx - 3, FLOOR.position.y - 18, 7, 3), Color("3a3438"))
	# Inside: grey chairs at the tables, and stools at the bar.
	for table: Rect2 in [TABLE_A, TABLE_B]:
		for side in [-1.0, 1.0]:
			var cx: float = table.get_center().x + side * (table.size.x / 2.0 + 6.0)
			_chair(ci, cx, -side)
	for k in 3:
		var sx := BAR.position.x + 36 + k * 62
		SuburbArt.box(ci, Rect2(sx - 1, 92, 3, 18), Color("2a2a30"))
		SuburbArt.box(ci, Rect2(sx - 8, 90, 17, 4), Color("4a4448"))


func _road_sign(ci, plate: Rect2, text: String, dir: float) -> void:
	var tip := plate.end.x + 5 if dir > 0.0 else plate.position.x - 5
	var back := plate.position.x if dir > 0.0 else plate.end.x
	var front := plate.end.x if dir > 0.0 else plate.position.x
	SuburbArt.poly(ci, PackedVector2Array([Vector2(back, plate.position.y), Vector2(front, plate.position.y),
			Vector2(tip, plate.get_center().y), Vector2(front, plate.end.y), Vector2(back, plate.end.y)]), SIGN_BLUE)
	ci.draw_rect(Rect2(plate.position.x + 1, plate.position.y + 1, plate.size.x - 2, 1), Color("5a8ad8"))
	SuburbArt.sign_text(ci, plate.grow(-1), PackedStringArray([text]), Color.WHITE, 6)


func _chair(ci, x: float, facing: float) -> void:
	var col := Color("5a5f66")
	SuburbArt.box(ci, Rect2(x - 7, 92, 14, 4), col)
	SuburbArt.box(ci, Rect2(x - facing * 6 - 2, 70, 5, 24), col)   # the backrest
	ci.draw_line(Vector2(x - 5, 96), Vector2(x - 6, 110), INK, 1.0)
	ci.draw_line(Vector2(x + 5, 96), Vector2(x + 6, 110), INK, 1.0)


# --- Platforms ----------------------------------------------------------------------

## Brick pavers outside (and the quay wall into the canal), dark carpet inside, a brick foundation under it all.
func _paint_floor(ci, r: Rect2) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 6
	# The old brick foundation: each brick its own shade, darker and damper toward the bottom, with moss.
	SuburbArt.gradient(ci, r, [[0.0, Color("6a3424")], [1.0, Color("3a1c14")]])
	var y := r.position.y + 6
	var row := 0
	while y < r.end.y:
		var depth := (y - r.position.y) / r.size.y
		var x := r.position.x + (0.0 if row % 2 else 6.0) - 12.0
		while x < r.end.x:
			var brick := Color("8a4632").lerp(Color("4a241a"), depth * 0.8)
			brick = brick.lightened(rng.randf_range(-0.12, 0.1))
			var br := Rect2(x + 1, y + 1, 11, 5).intersection(r)
			if br.has_area():
				ci.draw_rect(br, brick)
				ci.draw_rect(Rect2(br.position, Vector2(br.size.x, 1)), brick.lightened(0.12))
				if rng.randf() < 0.12 * depth * 3.0:   # moss in the damp joints
					ci.draw_rect(Rect2(br.position.x + rng.randi_range(0, 6), br.end.y - 1, rng.randi_range(2, 5), 1), Color("4a6a32"))
			x += 12.0
		y += 6.0
		row += 1
	var cut := CUT_X - r.get_center().x   # local x of the cut-away wall
	var outside := Rect2(r.position.x, r.position.y, cut - r.position.x, 7)
	ci.draw_rect(outside, Color("6a6a70"))
	var x := outside.position.x
	while x < outside.end.x:   # klinkers in a herringbone-ish pattern
		var w := 5.0 if int(x) % 2 == 0 else 8.0
		ci.draw_rect(Rect2(x, outside.position.y + 1, 1, 5), Color("4a4a50"))
		ci.draw_rect(Rect2(x + 1, outside.position.y + 1 + float(int(x / w) % 3), w - 2, 1), Color("88888e"))
		x += w
	ci.draw_rect(Rect2(outside.position.x, outside.position.y, outside.size.x, 1), Color("a0a0a6"))
	var carpet := Rect2(cut, r.position.y, r.end.x - cut, 7)
	ci.draw_rect(carpet, Color("2e3446"))
	for i in 80:
		var p := Vector2(rng.randf_range(carpet.position.x, carpet.end.x - 2), carpet.position.y + rng.randi_range(1, 5)).floor()
		ci.draw_rect(Rect2(p, Vector2(2, 1)), Color("3a4258"))
	ci.draw_rect(Rect2(carpet.position.x, carpet.position.y, carpet.size.x, 1), Color("4a5470"))
	ci.draw_rect(Rect2(r.position.x, r.position.y + 7, r.size.x, 1), SuburbArt.OUTLINE)
	# The quay edge: a stone kerb at the left end.
	ci.draw_rect(Rect2(r.position.x, r.position.y, 6, r.size.y), Color("9a948a"))
	SuburbArt.frame(ci, r, SuburbArt.OUTLINE)


func _paint_gutter(ci, r: Rect2) -> void:
	SuburbArt.box(ci, r, Color("3a3f4a"))
	ci.draw_rect(Rect2(r.position.x + 1, r.position.y + 1, r.size.x - 2, 1), Color("7a828e"))
	ci.draw_rect(Rect2(r.position.x + 1, r.end.y - 2, r.size.x - 2, 1), Color("2a2e36"))


func _paint_awning(ci, r: Rect2) -> void:
	_awning(ci, r)


func _paint_top_sign(ci, r: Rect2) -> void:
	_road_sign(ci, Rect2(r.position.x + 2, r.position.y - 4, r.size.x - 4, 9), "Broekerhaven", 1.0)


func _paint_lamp_head(ci, r: Rect2) -> void:
	# A curved arm from the pole top out to the lantern.
	SuburbArt.box(ci, Rect2(r.position.x, r.position.y, r.size.x, 4), Color("6a727c"))
	SuburbArt.poly(ci, PackedVector2Array([Vector2(r.end.x - 12, r.end.y - 1), Vector2(r.end.x, r.end.y - 1),
			Vector2(r.end.x - 3, r.end.y + 5), Vector2(r.end.x - 9, r.end.y + 5)]), Color("4a525c"))
	ci.draw_rect(Rect2(r.end.x - 9, r.end.y + 5, 6, 2), Color("fff4c8"))


## The wrought-iron bracket over the door, with the black oval Mizo sign hanging under it.
func _paint_bracket(ci, r: Rect2) -> void:
	SuburbArt.box(ci, r, Color("2a2a30"))
	ci.draw_line(Vector2(r.position.x + 2, r.end.y), Vector2(r.position.x + 14, r.end.y + 12), Color("2a2a30"), 1.5)
	ci.draw_arc(Vector2(r.position.x + 10, r.end.y + 4), 4, 0, TAU, 10, Color("2a2a30"), 1.0)
	ci.draw_arc(Vector2(r.position.x + 18, r.end.y + 4), 3, 0, TAU, 10, Color("2a2a30"), 1.0)
	var c := Vector2(r.get_center().x + 6, r.end.y + 20)
	for x in [c.x - 12.0, c.x + 12.0]:
		ci.draw_line(Vector2(x, r.end.y), Vector2(x, c.y - 10), Color("2a2a30"), 1.0)
	var oval := PackedVector2Array()
	for k in 20:
		var a := TAU * k / 20.0
		oval.append(c + Vector2(cos(a) * 21.0, sin(a) * 12.0))
	SuburbArt.poly(ci, oval, Color("1a1a1e"))
	_draw_logo(ci, c + Vector2(1, 0), 34.0, Color.WHITE)


func _paint_table(ci, r: Rect2) -> void:
	SuburbArt.box(ci, r, OAK)
	ci.draw_rect(Rect2(r.position.x + 1, r.position.y + 1, r.size.x - 2, 1), OAK.lightened(0.25))
	for x in [r.position.x + 6.0, r.end.x - 9.0]:
		SuburbArt.box(ci, Rect2(x, r.end.y, 3, FLOOR.position.y - TABLE_A.end.y), Color("2a2a30"))
	# Slate plates, chopsticks and a soy dish.
	ci.draw_rect(Rect2(r.position.x + 10, r.position.y - 2, 14, 2), Color("2a2a30"))
	ci.draw_rect(Rect2(r.position.x + 12, r.position.y - 4, 4, 2), Color("f4f1e6"))
	ci.draw_rect(Rect2(r.position.x + 12, r.position.y - 5, 4, 1), SHRIMP)
	ci.draw_rect(Rect2(r.end.x - 26, r.position.y - 2, 14, 2), Color("2a2a30"))
	ci.draw_line(Vector2(r.end.x - 30, r.position.y - 1), Vector2(r.end.x - 42, r.position.y - 3), INK, 1.0)
	ci.draw_rect(Rect2(r.get_center().x - 2, r.position.y - 3, 5, 3), Color("c0392b"))   # a tealight


func _paint_beam(ci, r: Rect2) -> void:
	SuburbArt.box(ci, r, Color("4a3024"))
	ci.draw_rect(Rect2(r.position.x + 1, r.position.y + 1, r.size.x - 2, 1), Color("7a5038"))
	# Hung from the ceiling on two iron straps.
	for x in [r.position.x + 12.0, r.end.x - 14.0]:
		var ceiling := INSIDE.position.y + 14 - BEAM.get_center().y   # in the beam's local space
		SuburbArt.box(ci, Rect2(x, ceiling, 2, r.position.y - ceiling), Color("2a2a30"))


func _paint_shelf(ci, r: Rect2) -> void:
	# Bottles of soy sauce, sake and oil along the back, then the steel shelf.
	var cols := [Color("3a1c10"), Color("e8e0c8"), Color("2f6a3a"), Color("c8a040"), Color("3a1c10"), Color("8a2a2a")]
	for k in cols.size():
		var bx := r.position.x + 6 + k * 15
		var col: Color = cols[k]
		SuburbArt.box(ci, Rect2(bx, r.position.y - 12, 6, 12), col)
		SuburbArt.box(ci, Rect2(bx + 2, r.position.y - 16, 2, 4), col)
	SuburbArt.box(ci, r, Color("9aa3ad"))
	ci.draw_rect(Rect2(r.position.x + 1, r.position.y + 1, r.size.x - 2, 1), Color("d8dee4"))
	for x in [r.position.x + 6.0, r.end.x - 8.0]:
		ci.draw_line(Vector2(x, r.end.y), Vector2(x + 8, r.end.y + 8), Color("6a727c"), 1.0)


func _paint_stove(ci, r: Rect2) -> void:
	SuburbArt.box(ci, r, Color("b4bcc4"))
	ci.draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 4), Color("d8dee4"))
	ci.draw_rect(Rect2(r.position.x, r.position.y + 4, r.size.x, 1), Color("6a727c"))
	for k in 3:   # oven doors and knobs
		var d := Rect2(r.position.x + 6 + k * 35, r.position.y + 10, 30, r.size.y - 14)
		SuburbArt.frame(ci, d, Color("6a727c"))
		ci.draw_rect(Rect2(d.position.x + 6, d.position.y + 3, d.size.x - 12, 2), Color("8a929c"))
		ci.draw_circle(Vector2(d.get_center().x, r.position.y + 7), 1.5, INK)


## The sushi bar: an oak counter with the aqua-lit glass front from the photos; the belt is drawn on top by _paint_belt.
func _paint_bar(ci, r: Rect2) -> void:
	SuburbArt.box(ci, r, Color("3a2a22"))
	var glass := Rect2(r.position.x + 4, r.position.y + 12, r.size.x - 8, r.size.y - 16)
	ci.draw_rect(glass, Color("1f8a8a"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 14
	for i in 40:
		var p := Vector2(rng.randf_range(glass.position.x, glass.end.x - 3), rng.randf_range(glass.position.y, glass.end.y - 2)).floor()
		ci.draw_rect(Rect2(p, Vector2(2, 1)), Color("5ad8d0"))
	SuburbArt.frame(ci, glass, Color("0f4a4a"))
	ci.draw_rect(Rect2(r.position.x, r.position.y + 8, r.size.x, 3), OAK)


func _paint_belt(ci) -> void:
	var r := BAR
	var belt := Rect2(r.position.x + 2, r.position.y, r.size.x - 4, 8)
	ci.draw_rect(belt, Color("8a929c"))
	ci.draw_rect(Rect2(belt.position.x, belt.position.y, belt.size.x, 1), Color("d8dee4"))
	# Slats sliding along, and the end rollers.
	var shift := fmod(_t * BELT_SPEED, 8.0)
	var x := belt.position.x + shift
	while x < belt.end.x:
		ci.draw_rect(Rect2(floorf(x), belt.position.y + 2, 1, 5), Color("5a626c"))
		x += 8.0
	ci.draw_circle(Vector2(belt.position.x + 1, belt.get_center().y), 4, Color("4a525c"))
	ci.draw_circle(Vector2(belt.end.x - 1, belt.get_center().y), 4, Color("4a525c"))
	SuburbArt.frame(ci, belt, SuburbArt.OUTLINE)
	# Plates of sushi riding it: nigiri (salmon, tuna, ebi) and maki, on coloured plates.
	var spacing := 26.0
	var travel := fmod(_t * BELT_SPEED, spacing)
	var count := int(belt.size.x / spacing) + 1
	var base_index := int(_t * BELT_SPEED / spacing)
	for k in count:
		var px := belt.position.x + travel + k * spacing - spacing * 0.5
		if px < belt.position.x + 4 or px > belt.end.x - 14:
			continue
		var kind := posmod(k - base_index, 5)
		var plate_col: Color = [Color("e8e8f0"), Color("d83a3a"), Color("2a2a30"), Color("f2c94c"), Color("3a7ad8")][kind]
		var py := belt.position.y
		ci.draw_rect(Rect2(floorf(px), py - 2, 12, 2), plate_col)
		match kind:
			0, 3:   # salmon nigiri
				ci.draw_rect(Rect2(floorf(px) + 2, py - 5, 8, 3), Color("f4f1e6"))
				ci.draw_rect(Rect2(floorf(px) + 1, py - 6, 10, 2), Color("f08a4a"))
			1:      # ebi
				ci.draw_rect(Rect2(floorf(px) + 2, py - 5, 8, 3), Color("f4f1e6"))
				ci.draw_rect(Rect2(floorf(px) + 1, py - 7, 9, 2), SHRIMP)
				ci.draw_rect(Rect2(floorf(px) + 10, py - 8, 2, 2), SHRIMP)
			2:      # tuna
				ci.draw_rect(Rect2(floorf(px) + 2, py - 5, 8, 3), Color("f4f1e6"))
				ci.draw_rect(Rect2(floorf(px) + 1, py - 6, 10, 2), Color("d83a4a"))
			4:      # two maki rolls
				for m in 2:
					ci.draw_rect(Rect2(floorf(px) + 1 + m * 6, py - 7, 5, 5), Color("1a2a1a"))
					ci.draw_rect(Rect2(floorf(px) + 2 + m * 6, py - 6, 3, 3), Color("f4f1e6"))
					ci.draw_rect(Rect2(floorf(px) + 3 + m * 6, py - 5, 1, 1), Color("f08a4a"))


# --- Animated props ------------------------------------------------------------------

## The chef behind the stove (white jacket, tall hat), tossing the wok when it's about to flare up.
func _paint_chef(ci) -> void:
	var x := WOK_X + 26.0
	var toss := 0.0
	if _wok == Wok.HEAT:
		toss = absf(sin(_t * 14.0)) * 4.0
	elif _wok == Wok.BURST:
		toss = 2.0
	SuburbArt.box(ci, Rect2(x - 9, 44, 18, 34), Color("f4f1e6"))
	ci.draw_rect(Rect2(x - 1, 48, 1, 26), Color("c8c4b8"))
	for k in 3:
		ci.draw_rect(Rect2(x + 3, 50 + k * 7, 2, 2), INK)
	ci.draw_circle(Vector2(x, 34), 8, SuburbArt.OUTLINE)
	ci.draw_circle(Vector2(x, 34), 7, Color("e8b48a"))
	ci.draw_rect(Rect2(x - 5, 33, 3, 1), INK)
	ci.draw_rect(Rect2(x - 1, 33, 3, 1), INK)
	ci.draw_rect(Rect2(x - 4, 38, 5, 1), Color("8a4a3a") if _wok == Wok.IDLE else INK)
	SuburbArt.box(ci, Rect2(x - 6, 18, 13, 10), Color.WHITE)   # the hat
	ci.draw_circle(Vector2(x - 3, 18), 5, Color.WHITE)
	ci.draw_circle(Vector2(x + 4, 18), 5, Color.WHITE)
	ci.draw_rect(Rect2(x - 7, 26, 15, 2), Color("d8d4c8"))
	# His arm, out to the wok's handle.
	var hand := Vector2(WOK_X + 14, STOVE.position.y - 8 - toss)
	ci.draw_line(Vector2(x - 6, 52), hand, SuburbArt.OUTLINE, 5.0)
	ci.draw_line(Vector2(x - 6, 52), hand, Color("f4f1e6"), 3.0)
	ci.draw_circle(hand, 2.5, Color("e8b48a"))
	# The wok itself, rocking on the burner, with the stir-fry jumping when he tosses it.
	var wok_y := STOVE.position.y - 3 - toss
	var bowl := PackedVector2Array([Vector2(WOK_X - 16, wok_y - 6), Vector2(WOK_X + 16, wok_y - 6), Vector2(WOK_X + 10, wok_y),
			Vector2(WOK_X - 10, wok_y)])
	SuburbArt.poly(ci, bowl, Color("2a2a30"))
	ci.draw_line(Vector2(WOK_X + 14, wok_y - 5), hand, Color("4a3024"), 2.0)
	if toss > 0.5:
		for k in 5:
			var fx := WOK_X - 10 + k * 5
			ci.draw_rect(Rect2(fx, wok_y - 8 - toss * (1.0 + (k % 3)), 3, 2), [Color("6aa040"), Color("f08a4a"), Color("f4f1e6")][k % 3])
	# Small blue-orange burner flames under it.
	for k in 4:
		var fx := WOK_X - 9 + k * 6
		var h := 2.0 + absf(sin(_t * 12.0 + k)) * (5.0 if _wok == Wok.HEAT else 2.0)
		ci.draw_colored_polygon(PackedVector2Array([Vector2(fx - 2, wok_y + 2), Vector2(fx, wok_y + 2 - h), Vector2(fx + 2, wok_y + 2)]),
				Color("ff9a3a") if _wok == Wok.HEAT else Color("5a9aff"))


## The flambé pillar, roaring from the wok up to the hood (in front of the fighters).
func _paint_flambe(ci) -> void:
	if _wok == Wok.HEAT:
		# A telegraph: heat shimmer and stray flames licking out of the wok.
		var k := 1.0 - _wok_timer / HEAT_TIME
		for i in 3:
			var fx := WOK_X - 8 + i * 8
			var h := 6.0 + 16.0 * k * absf(sin(_t * 17.0 + i * 2.0))
			ci.draw_colored_polygon(PackedVector2Array([Vector2(fx - 3, STOVE.position.y - 8), Vector2(fx, STOVE.position.y - 8 - h),
					Vector2(fx + 3, STOVE.position.y - 8)]), Color(1.0, 0.55, 0.15, 0.85))
		return
	if _wok != Wok.BURST:
		return
	var life := 1.0 - _wok_timer / BURST_TIME
	var fade := clampf((1.0 - life) * 3.0, 0.0, 1.0)
	var r := FLAME
	var cols := [Color(1.0, 0.35, 0.1, 0.75 * fade), Color(1.0, 0.62, 0.15, 0.85 * fade), Color(1.0, 0.92, 0.55, 0.95 * fade)]
	for layer in 3:
		var w := r.size.x * (1.0 - layer * 0.3)
		var pts := PackedVector2Array()
		var steps := 10
		for i in steps + 1:
			var y := r.end.y - r.size.y * i / steps
			var wob := sin(_t * 30.0 + i * 1.3 + layer) * 3.0
			var taper := 1.0 - 0.35 * float(i) / steps
			pts.append(Vector2(WOK_X - w / 2.0 * taper + wob, y))
		for i in range(steps, -1, -1):
			var y := r.end.y - r.size.y * i / steps
			var wob := sin(_t * 27.0 + i * 1.7 + layer) * 3.0
			var taper := 1.0 - 0.35 * float(i) / steps
			pts.append(Vector2(WOK_X + w / 2.0 * taper + wob, y))
		ci.draw_colored_polygon(pts, cols[layer])
	# Flames curling out along the hood.
	for side in [-1.0, 1.0]:
		ci.draw_colored_polygon(PackedVector2Array([Vector2(WOK_X, r.position.y + 4), Vector2(WOK_X + side * 34, r.position.y + 2),
				Vector2(WOK_X + side * 20, r.position.y + 12)]), Color(1.0, 0.55, 0.15, 0.7 * fade))


## Woven rattan ball lamps on long cords; the light pokes through the weave.
func _paint_lamps(ci) -> void:
	for i in LAMP_ANCHORS.size():
		var anchor: Vector2 = LAMP_ANCHORS[i]
		var c := _lamp_pos(i)
		ci.draw_line(anchor + Vector2(0, 14), c, INK, 1.0)
		ci.draw_circle(c, LAMP_R + 1, SuburbArt.OUTLINE)
		ci.draw_circle(c, LAMP_R, Color("5a3a22"))
		var rng := RandomNumberGenerator.new()
		rng.seed = 30 + i
		for y in range(-10, 11, 3):
			for x in range(-10, 11, 3):
				var p := Vector2(x + (1 if (y / 3) % 2 else 0), y)
				if p.length() < LAMP_R - 2 and rng.randf() < 0.75:
					ci.draw_rect(Rect2((c + p).floor(), Vector2.ONE), Color("ffd890"))
		ci.draw_rect(Rect2(c.x - 2, c.y - LAMP_R - 2, 4, 3), INK)


## Additive light: the lamps' warm pools, the window glow and the wok's heat.
func _paint_glow(ci) -> void:
	for i in LAMP_ANCHORS.size():
		var c := _lamp_pos(i)
		var flicker := 0.9 + 0.1 * sin(_t * 5.0 + i * 2.0)
		SuburbArt.soft(ci, c, Vector2.ONE * 74.0, Color(1.0, 0.62, 0.28, 0.3 * flicker))
		SuburbArt.soft(ci, c, Vector2.ONE * 24.0, Color(1.0, 0.8, 0.5, 0.4 * flicker))
		SuburbArt.soft(ci, Vector2(c.x, FLOOR.position.y), Vector2(70, 9), Color(1.0, 0.6, 0.28, 0.3 * flicker))
	ci.draw_rect(Rect2(AWNING.position.x + 7, AWNING.end.y + 9, AWNING.size.x - 14, 42), Color(1.0, 0.6, 0.3, 0.08))
	var heat := 0.0
	if _wok == Wok.HEAT:
		heat = 1.0 - _wok_timer / HEAT_TIME
	elif _wok == Wok.BURST:
		heat = 2.0 * clampf(_wok_timer / BURST_TIME, 0.0, 1.0)
	if heat > 0.0:
		SuburbArt.soft(ci, Vector2(WOK_X, STOVE.position.y - 20), Vector2.ONE * (60.0 + 50.0 * heat), Color(1.0, 0.52, 0.18, 0.3 * heat))
