class_name PadlandClassroom
extends Level
## Inside 't Padland, as a dollhouse cut-away. On the left the hallway: coat hooks with jackets and bags, the hat
## shelf over them, a row of lockers and the fire extinguisher. Through the open doorway the classroom: pale
## walls, windows onto the trees, the letter line over the digibord, kids' drawings, three groups of desks with
## little chairs, the teacher's desk and the tall cupboard by the window.
##   Loose TL lamps: the long ceiling lamps you can stand on. Every so often one flickers and buzzes, then a chain
##   snaps and it swings down on the other one like a big bat: it whacks anyone in its path and dumps whoever was
##   standing on it. A moment later the caretaker hoists it back up.
##   Props: a fire extinguisher in the hall and another by the teacher's desk (smash one and it blasts foam the
##   way you hit it), the lost-property box (always has a weapon in it), and school bags under the desks.
## Past either end of the building is a ring-out.

const FLOOR := Rect2(-500, 110, 1000, 70)
const ROOM := Rect2(-496, -92, 992, 202)         # inside the building
const HALL_WALL_X := -250.0                      # the wall between the hallway and the classroom (with a doorway)
const HAT_SHELF := Rect2(-488, 42, 120, 5)       # over the coat hooks: one jump from the floor
const LOCKERS := Rect2(-344, 48, 70, 62)         # solid: hop onto them
const DESKS: Array[Rect2] = [Rect2(-208, 82, 74, 5), Rect2(-72, 82, 74, 5), Rect2(64, 82, 74, 5)]
const TEACHER_DESK := Rect2(254, 78, 80, 32)
const CUPBOARD := Rect2(404, 22, 76, 88)         # one jump from the teacher's desk
const LAMPS: Array[Rect2] = [Rect2(-190, 16, 84, 4), Rect2(-16, 16, 84, 4), Rect2(158, 16, 84, 4)]
const DIGIBORD := Rect2(96, -58, 120, 56)

const LAMP_WARN := 1.3
const LAMP_HANG := 2.4
const LAMP_REEL := 0.7
const LAMP_DAMAGE := 9.0
const LAMP_KNOCK := 430.0
const SWING_GRAVITY := 980.0
const SWING_DAMPING := 1.6

const SKY_TOP := Color("2f7fd8")
const SKY_LOW := Color("bfe0f6")
const WALL := Color("f2ecdc")
const HALL := Color("e8dcc0")
const FLOOR_COL := Color("b08a5a")
const NAVY := Color("1f2a48")
const BRICK := Color("a4553c")
const INK := Color("241a18")
const KID_COLORS := [Color("e04040"), Color("3f7fe0"), Color("3fbf5f"), Color("e8c23a"), Color("ff9ad0"), Color("8a5ac8")]

enum LampState { UP, WARN, DROP, REEL }

var _lamp_bodies: Array[StaticBody2D] = []
var _lamp_state: Array[int] = []
var _lamp_timer: Array[float] = []
var _lamp_phi: Array[float] = []      # 0 = level, PI/2 = hanging straight down from the hinge
var _lamp_dphi: Array[float] = []
var _lamp_side: Array[float] = []     # +1: the hinge is the left end (the free end swings down on the right)
var _lamp_hit: Array[Dictionary] = []
var _next_drop := 9.0
var _lamps_art: Node2D
var _glow: Node2D
var _t := 0.0


func build() -> void:
	spawns = [Vector2(-420, 60), Vector2(200, 40), Vector2(-120, 40), Vector2(330, 30)]
	drop_range = Vector2(-460, 460)
	light_dir = Vector2(0.4, -0.9)
	rim_color = Color(0.95, 0.98, 1.0)
	rim_strength = 0.3
	mood = "cosy"
	outdoors = false
	ambient = Color(1.0, 0.98, 0.94)
	_build_backdrop()
	add_art(_draw_building, -8)
	add_art(_draw_furniture_back, -6)
	add_platform(FLOOR, _paint_floor)
	add_platform(HAT_SHELF, _paint_hat_shelf, -4, true)
	add_platform(LOCKERS, _paint_lockers, -4)
	for desk in DESKS:
		add_platform(desk, _paint_desk, -3, true)
	add_platform(TEACHER_DESK, _paint_teacher_desk, -3)
	add_platform(CUPBOARD, _paint_cupboard, -4)
	var nothing := func(_ci, _r: Rect2) -> void: pass
	for i in LAMPS.size():
		_lamp_bodies.append(add_platform(LAMPS[i], nothing, -3, true))
		_lamp_state.append(LampState.UP)
		_lamp_timer.append(0.0)
		_lamp_phi.append(0.0)
		_lamp_dphi.append(0.0)
		_lamp_side.append(1.0)
		_lamp_hit.append({})
	_lamps_art = add_art(_paint_lamps, -3)
	add_destructible(Destructible.Kind.EXTINGUISHER, Vector2(-268, FLOOR.position.y))
	add_destructible(Destructible.Kind.LOST_BOX, Vector2(-410, FLOOR.position.y))
	add_destructible(Destructible.Kind.SCHOOLBAG, Vector2(-122, FLOOR.position.y))
	add_destructible(Destructible.Kind.SCHOOLBAG, Vector2(150, FLOOR.position.y))
	add_destructible(Destructible.Kind.EXTINGUISHER, Vector2(366, FLOOR.position.y))
	add_destructible(Destructible.Kind.BIN, Vector2(232, FLOOR.position.y))
	_glow = add_art(_paint_glow, 14)
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_glow.material = add


func reset_round() -> void:
	super.reset_round()
	for i in LAMPS.size():
		_set_lamp_up(i)
	_next_drop = randf_range(7.0, 10.0)


func _process(delta: float) -> void:
	_t += delta
	_lamps_art.queue_redraw()
	_glow.queue_redraw()


func _physics_process(delta: float) -> void:
	_next_drop -= delta
	if _next_drop <= 0.0:
		_next_drop = randf_range(8.0, 12.0)
		var idle := []
		for i in LAMPS.size():
			if _lamp_state[i] == LampState.UP:
				idle.append(i)
		if not idle.is_empty():
			_start_warn(idle.pick_random())
	for i in LAMPS.size():
		_update_lamp(i, delta)


# --- Loose TL lamps -----------------------------------------------------------------

func _start_warn(i: int) -> void:
	_lamp_state[i] = LampState.WARN
	_lamp_timer[i] = LAMP_WARN
	_lamp_side[i] = 1.0 if randf() < 0.5 else -1.0
	var c := LAMPS[i].get_center()
	Audio.play_at("zap", c, -10.0, 0.6)
	Vfx.comic_word(self, c + Vector2(0, -16), "BZZZT!", Color("e8f4ff"), false)


func _update_lamp(i: int, delta: float) -> void:
	_lamp_timer[i] -= delta
	match _lamp_state[i]:
		LampState.WARN:
			if randf() < delta * 6.0:
				Audio.play_at("zap", LAMPS[i].get_center(), -16.0, randf_range(0.6, 1.2))
			if _lamp_timer[i] <= 0.0:
				_snap(i)
		LampState.DROP:
			# A rod swinging on one end: phi'' = 3g / 2L * cos(phi), damped.
			var length := LAMPS[i].size.x
			_lamp_dphi[i] += (1.5 * SWING_GRAVITY / length * cos(_lamp_phi[i]) - SWING_DAMPING * _lamp_dphi[i]) * delta
			_lamp_phi[i] = clampf(_lamp_phi[i] + _lamp_dphi[i] * delta, 0.0, PI * 0.9)
			if absf(_lamp_dphi[i]) > 2.5:
				_lamp_sweep(i)
			if _lamp_timer[i] <= 0.0:
				_lamp_state[i] = LampState.REEL
				_lamp_timer[i] = LAMP_REEL
				Audio.play_at("fuse_tick", _hinge(i), -8.0, 0.6)
		LampState.REEL:
			_lamp_phi[i] = lerpf(_lamp_phi[i], 0.0, 1.0 - exp(-8.0 * delta))
			_lamp_dphi[i] = 0.0
			if _lamp_timer[i] <= 0.0:
				_set_lamp_up(i)
				Audio.play_at("clunk", LAMPS[i].get_center(), -10.0)


func _snap(i: int) -> void:
	_lamp_state[i] = LampState.DROP
	_lamp_timer[i] = LAMP_HANG
	_lamp_phi[i] = 0.0
	_lamp_dphi[i] = 0.0
	_lamp_hit[i].clear()
	_set_lamp_solid(i, false)
	var snapped := _free_end(i)
	Audio.play_at("crack", snapped, -2.0, 1.3)
	Audio.play_at("whoosh", snapped, -4.0, 0.8)
	Vfx.sparks(self, snapped + Vector2(0, -6), Color("ffe08a"), 12, 220.0, Vector2.DOWN)
	Vfx.comic_word(self, snapped + Vector2(0, -20), "KRAK!", Color("ffe08a"), true)


func _set_lamp_up(i: int) -> void:
	_lamp_state[i] = LampState.UP
	_lamp_phi[i] = 0.0
	_lamp_dphi[i] = 0.0
	_set_lamp_solid(i, true)


func _set_lamp_solid(i: int, solid: bool) -> void:
	for child in _lamp_bodies[i].get_children():
		if child is CollisionShape2D:
			(child as CollisionShape2D).set_deferred("disabled", not solid)


## The end that stays on its chain.
func _hinge(i: int) -> Vector2:
	var r := LAMPS[i]
	return Vector2(r.position.x if _lamp_side[i] > 0.0 else r.end.x, r.get_center().y)


func _free_end(i: int) -> Vector2:
	return _hinge(i) + Vector2(_lamp_side[i] * cos(_lamp_phi[i]), sin(_lamp_phi[i])) * LAMPS[i].size.x


## Anyone near the swinging tube gets batted along the way it's moving.
func _lamp_sweep(i: int) -> void:
	var a := _hinge(i)
	var b := _free_end(i)
	var tangent := Vector2(-_lamp_side[i] * sin(_lamp_phi[i]), cos(_lamp_phi[i])) * signf(_lamp_dphi[i])
	for f: Fighter in fighters():
		if not is_instance_valid(f) or f.torso == null or not f.alive or _lamp_hit[i].has(f):
			continue
		for part: RigidBody2D in f.parts.values():
			var p := part.global_position
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) > 9.0 * f._s:
				continue
			# Only the swinging half really hurts; near the hinge it's a nudge.
			var reach := clampf(a.distance_to(p) / LAMPS[i].size.x, 0.3, 1.0)
			_lamp_hit[i][f] = true
			var knock := (tangent * LAMP_KNOCK + Vector2(0, -180)) * reach
			f.take_hit(LAMP_DAMAGE * reach, knock, part, true, null)
			Vfx.sparks(self, p, Color("e8f4ff"), 10, 220.0, tangent)
			Vfx.comic_word(self, p + Vector2(0, -18), "TOING!", Color("e8f4ff"), true)
			Audio.play_at("bonk", p, 0.0, 0.7)
			impact(1.6, p, Color("e8f4ff"))
			break


# --- Backdrop -------------------------------------------------------------------

func _build_backdrop() -> void:
	var sky := Parallax2D.new()
	sky.scroll_scale = Vector2.ZERO
	sky.z_index = -30
	add_child(sky)
	var canvas := Node2D.new()
	BakedArt.connect_painter(canvas, func(ci) -> void:
		SuburbArt.sky(ci, SKY_TOP.darkened(0.08), Color("6fb0ea"), SKY_LOW, 0.0)
		SuburbArt.glow(ci, Vector2(380, -330), 170, Color(1.0, 0.98, 0.85, 0.5), 10)
		var rng := RandomNumberGenerator.new()
		rng.seed = 44
		for i in 16:
			SuburbArt.cloud(ci, Vector2(rng.randf_range(-800, 800), rng.randf_range(-330, -60)).floor(), rng.randf_range(1.0, 1.8),
					Color("bcd6ec")))
	sky.add_child(canvas)
	# Venhuizen's rooftops and the church spire, far off over the school.
	var village := Parallax2D.new()
	village.scroll_scale = Vector2(0.35, 0.35)
	village.z_index = -29
	add_child(village)
	var village_canvas := Node2D.new()
	village_canvas.material = SuburbArt.haze_material(SKY_LOW, 0.45, 0.3, -40.0, 100.0, 0.4)
	BakedArt.connect_painter(village_canvas, func(ci) -> void:
		var rng := RandomNumberGenerator.new()
		rng.seed = 71
		var x := -1000.0
		while x < 1000.0:
			var w := rng.randf_range(50, 80)
			var top := 70.0 - rng.randf_range(0, 18)
			var wall: Color = [Color("8a5a48"), Color("9a6a52"), Color("a8a49a")][rng.randi() % 3]
			ci.draw_rect(Rect2(x, top, w, 200), wall)
			SuburbArt.poly(ci, PackedVector2Array([Vector2(x - 2, top), Vector2(x + w / 2.0, top - w * 0.45),
					Vector2(x + w + 2, top)]), Color("3a4258") if rng.randf() < 0.6 else Color("a8503a"))
			SuburbArt.shade_wall(ci, Rect2(x, top, w, 90), -1.0)
			SuburbArt.window(ci, Rect2(roundf(x + 10), roundf(top + 10), 10, 12))
			SuburbArt.window(ci, Rect2(roundf(x + w - 20), roundf(top + 10), 10, 12))
			x += w + rng.randf_range(6, 30)
		# The church tower with its spire.
		SuburbArt.box(ci, Rect2(-150, -10, 34, 140), Color("8a5a48"))
		SuburbArt.poly(ci, PackedVector2Array([Vector2(-154, -10), Vector2(-133, -110), Vector2(-112, -10)]), Color("4a5260"))
		ci.draw_circle(Vector2(-133, 15), 6, Color("e8e4d8"))
		ci.draw_line(Vector2(-133, -126), Vector2(-133, -110), SuburbArt.OUTLINE, 1.0)
		ci.draw_line(Vector2(-137, -121), Vector2(-129, -121), SuburbArt.OUTLINE, 1.0))
	village.add_child(village_canvas)
	var trees := Parallax2D.new()
	trees.scroll_scale = Vector2(0.6, 0.6)
	trees.z_index = -28
	add_child(trees)
	var tree_canvas := Node2D.new()
	BakedArt.connect_painter(tree_canvas, func(ci) -> void:
		var rng := RandomNumberGenerator.new()
		rng.seed = 6
		SuburbArt.meadow(ci, Rect2(-1100, 122, 2200, 400), Color("62a048"), 7)   # seen past either end of the building
		for i in 18:
			var tx := -1000.0 + i * 115.0 + rng.randf_range(-30, 30)
			var s := rng.randf_range(40, 60)
			# A trunk that forks into the crown, so the trees don't float over the roof.
			SuburbArt.trunk(ci, Vector2(tx, 140), 200, 9, Color("5a4a3a"))
			SuburbArt.canopy(ci, Vector2(tx, -58 - s * 0.2), s, Color("4f8a3c"), rng))
	trees.add_child(tree_canvas)


# --- The building -----------------------------------------------------------------

func _draw_building(ci) -> void:
	var r := ROOM
	_draw_rooftop(ci, r.position.y - 22)
	# The flat roof with the navy fascia, like outside.
	ci.draw_rect(Rect2(r.position.x - 8, r.position.y - 22, r.size.x + 16, 22), Color("6a6e74"))
	ci.draw_rect(Rect2(r.position.x - 8, r.position.y - 22, r.size.x + 16, 3), Color("8a8e94"))
	ci.draw_rect(Rect2(r.position.x - 8, r.position.y - 19, r.size.x + 16, 1), Color("4a4e54"))
	var fascia := Rect2(r.position.x - 10, r.position.y - 16, r.size.x + 20, 14)
	ci.draw_rect(fascia, NAVY)
	var y := fascia.position.y + 3
	while y < fascia.end.y:
		ci.draw_rect(Rect2(fascia.position.x, y, fascia.size.x, 1), Color("3a4a72"))
		y += 4.0
	SuburbArt.frame(ci, fascia, SuburbArt.OUTLINE)
	# The hallway: warm beige walls, coat hooks with jackets and bags hanging.
	var hall := Rect2(r.position.x, r.position.y, HALL_WALL_X + 6 - r.position.x, r.size.y)   # up to the classroom: no gap in the doorway
	ci.draw_rect(hall, HALL)
	ci.draw_rect(Rect2(hall.position.x, 70, hall.size.x, 40), HALL.darkened(0.08))   # the scuffed lower half
	ci.draw_rect(Rect2(hall.position.x, 69, hall.size.x, 2), Color("b89a6a"))
	for k in 6:
		var hx := HAT_SHELF.position.x + 10 + k * 19
		ci.draw_rect(Rect2(hx, HAT_SHELF.end.y + 3, 2, 4), Color("8a929c"))
		var col: Color = KID_COLORS[k % KID_COLORS.size()]
		if k % 3 == 2:   # a backpack
			SuburbArt.box(ci, Rect2(hx - 5, HAT_SHELF.end.y + 7, 12, 14), col)
		else:            # a little coat
			SuburbArt.poly(ci, PackedVector2Array([Vector2(hx - 4, HAT_SHELF.end.y + 7), Vector2(hx + 6, HAT_SHELF.end.y + 7),
					Vector2(hx + 9, HAT_SHELF.end.y + 32), Vector2(hx - 7, HAT_SHELF.end.y + 32)]), col)
	# A notice board with a lunch rota and a big "WELKOM" banner across the hall.
	SuburbArt.box(ci, Rect2(-470, -50, 80, 50), Color("c8a46a"))
	for k in 5:
		ci.draw_rect(Rect2(-464 + k * 15, -44 + (k % 2) * 8, 12, 14), [Color("f4f1e6"), Color("fff4a0"), Color("c8e8ff")][k % 3])
	SuburbArt.box(ci, Rect2(-380, -70, 112, 16), Color("f4f1e6"))
	SuburbArt.sign_text(ci, Rect2(-380, -70, 112, 16), PackedStringArray(["WELKOM!"]), Color("e04040"), 10)
	# The classroom.
	var room := Rect2(HALL_WALL_X + 6, r.position.y, r.end.x - HALL_WALL_X - 6, r.size.y)
	ci.draw_rect(room, WALL)
	for lamp: Rect2 in LAMPS:   # the light of the lamps on the wall
		SuburbArt.soft(ci, lamp.get_center() + Vector2(0, 10), Vector2(96, 60), Color(1.0, 0.98, 0.88, 0.3))
	# A painted lower wall in soft sage with a wooden rail, and the skirting tiles.
	SuburbArt.gradient(ci, Rect2(room.position.x, 48, room.size.x, 48), [[0.0, Color("b4cbb0")], [1.0, Color("94b096")]])
	ci.draw_rect(Rect2(room.position.x, 46, room.size.x, 3), Color("c89a62"))
	ci.draw_rect(Rect2(room.position.x, 46, room.size.x, 1), Color("e6c08a"))
	ci.draw_rect(Rect2(room.position.x, 49, room.size.x, 2), Color(0.1, 0.05, 0.15, 0.16))
	ci.draw_rect(Rect2(room.position.x, 96, room.size.x, 14), Color("8aa0b4"))
	for tx in range(int(room.position.x), int(room.end.x), 12):
		ci.draw_rect(Rect2(tx, 97, 1, 13), Color("748a9e"))
	ci.draw_rect(Rect2(room.position.x, 96, room.size.x, 1), Color("b4c6d4"))
	# Big windows onto the schoolyard trees (the sky shows through).
	for wx in [-226.0, -60.0, 300.0]:
		var win := Rect2(wx, -66, 90 if wx < 0.0 else 70, 60)
		# The view: sky, then the schoolyard trees.
		SuburbArt.gradient(ci, win, [[0.0, SKY_TOP.lightened(0.15)], [0.55, SKY_LOW], [1.0, SKY_LOW]])
		SuburbArt.soft(ci, win.position + Vector2(win.size.x * 0.3, 16), Vector2(20, 5), Color(1, 1, 1, 0.9))
		SuburbArt.soft(ci, win.position + Vector2(win.size.x * 0.62, 11), Vector2(16, 4), Color(1, 1, 1, 0.8))
		var bump := win.position.x + 5.0
		var bi := 0
		while bump < win.end.x - 4.0:   # the far tree line, the field, then two nearer trees
			ci.draw_circle(Vector2(bump, win.position.y + 37), 3.0 + bi % 3, Color("6a9c5c"))
			bump += 5.0
			bi += 1
		SuburbArt.gradient(ci, Rect2(win.position.x, win.position.y + 38, win.size.x, 22), [[0.0, Color("8cc060")], [1.0, Color("4f8a3c")]])
		for k in 2:
			var tree_at := Vector2(win.position.x + win.size.x * (0.24 + 0.52 * k), win.position.y + 46)
			SuburbArt.trunk(ci, tree_at, 10, 2, Color("5a4a3a"))
			SuburbArt.canopy(ci, tree_at + Vector2(0, -15), 9.0, Color("5a9440"), int(wx) + k)
		for k in 2:   # the sky mirrored in the panes
			var gx := win.position.x + 8 + k * win.size.x * 0.5
			ci.draw_colored_polygon(PackedVector2Array([Vector2(gx + 12, win.position.y), Vector2(gx + 20, win.position.y),
					Vector2(gx + 6, win.end.y), Vector2(gx - 2, win.end.y)]), Color(1, 1, 1, 0.16))
		SuburbArt.frame(ci, win.grow(2), Color("f4f6f8"))
		SuburbArt.frame(ci, win.grow(3), SuburbArt.OUTLINE)
		ci.draw_rect(Rect2(win.position.x, win.get_center().y, win.size.x, 2), Color("f4f6f8"))
		ci.draw_rect(Rect2(win.get_center().x, win.position.y, 2, win.size.y), Color("f4f6f8"))
		ci.draw_rect(Rect2(win.position.x - 3, win.end.y + 2, win.size.x + 6, 3), Color("d8dee4"))   # the sill
		for k in 3:   # a few plants on the sill
			var px: float = win.position.x + 10 + k * (win.size.x - 20) / 2.0
			SuburbArt.box(ci, Rect2(px - 3, win.end.y - 4, 6, 6), Color("c8643c"))
			ci.draw_circle(Vector2(px, win.end.y - 7), 4, Color("5f9e3e"))
	# The letter line along the top: a card per letter.
	var letters := "aa bb cc dd ee ff gg hh ii jj kk ll mm nn oo pp qq rr ss tt uu vv ww xx yy zz"
	var lx := room.position.x + 6
	var li := 0
	for word in letters.split(" "):
		SuburbArt.box(ci, Rect2(lx, -88, 12, 12), Color("f4f1e6"))
		SuburbArt.sign_text(ci, Rect2(lx, -88, 12, 12), PackedStringArray([word[0].to_upper() + word[0]]), KID_COLORS[li % KID_COLORS.size()], 6)
		lx += 14.0
		li += 1
		if lx > room.end.x - 14:
			break
	# The digibord, showing a sum, with the whiteboards folded out each side.
	SuburbArt.box(ci, DIGIBORD.grow_individual(30, 2, 30, 2), Color("f4f6f8"))
	ci.draw_rect(Rect2(DIGIBORD.position.x - 29, DIGIBORD.position.y - 1, 1, DIGIBORD.size.y + 2), Color("b8bcc0"))
	ci.draw_rect(Rect2(DIGIBORD.end.x + 28, DIGIBORD.position.y - 1, 1, DIGIBORD.size.y + 2), Color("b8bcc0"))
	SuburbArt.box(ci, DIGIBORD, Color("1a1e26"))
	ci.draw_rect(DIGIBORD.grow(-3), Color("2f6ad8"))
	SuburbArt.sign_text(ci, Rect2(DIGIBORD.position.x, DIGIBORD.position.y + 6, DIGIBORD.size.x, 22),
			PackedStringArray(["7 + 5 = ?"]), Color.WHITE, 14)
	for k in 3:
		var button := Rect2(DIGIBORD.position.x + 18 + k * 30, DIGIBORD.position.y + 32, 24, 16)
		SuburbArt.box(ci, button, [Color("e04040"), Color("3fbf5f"), Color("e8a23a")][k])
		ci.draw_rect(Rect2(button.position + Vector2(1, 1), Vector2(22, 2)), Color(1, 1, 1, 0.3))
		SuburbArt.sign_text(ci, button, PackedStringArray([str(11 + k)]), Color.WHITE, 9)
	ci.draw_colored_polygon(PackedVector2Array([DIGIBORD.position + Vector2(70, 3), DIGIBORD.position + Vector2(96, 3),
			DIGIBORD.position + Vector2(52, 53), DIGIBORD.position + Vector2(26, 53)]), Color(1, 1, 1, 0.07))   # a reflection
	ci.draw_rect(Rect2(DIGIBORD.position.x - 20, DIGIBORD.end.y + 4, DIGIBORD.size.x + 40, 3), Color("b8bcc0"))   # the marker tray
	# Kids' drawings taped up between the windows: houses, suns and a cat.
	var spots := [Vector2(-128, -38), Vector2(-106, -34), Vector2(-84, -38), Vector2(252, -60), Vector2(274, -55), Vector2(262, -30)]
	for k in spots.size():
		var dp: Vector2 = spots[k]
		var paper := Rect2(dp, Vector2(16, 20))
		SuburbArt.box(ci, paper, Color("f4f1e6"))
		ci.draw_circle(paper.position + Vector2(11, 6), 3, Color("f2c94c"))
		ci.draw_rect(Rect2(paper.position.x + 3, paper.position.y + 11, 8, 6), KID_COLORS[k % KID_COLORS.size()])
		ci.draw_colored_polygon(PackedVector2Array([paper.position + Vector2(2, 11), paper.position + Vector2(7, 7),
				paper.position + Vector2(12, 11)]), Color("c0392b"))
		ci.draw_rect(Rect2(paper.position.x + 6, paper.position.y - 1, 4, 2), Color(1, 1, 1, 0.6))   # tape
	# A clock between the windows.
	var clock := Vector2(-98, -57)
	ci.draw_circle(clock, 9, SuburbArt.OUTLINE)
	ci.draw_circle(clock, 8, Color.WHITE)
	var minutes := fmod(Time.get_ticks_msec() / 1000.0, 60.0) / 60.0
	ci.draw_line(clock, clock + Vector2.from_angle(-PI / 2 + TAU * minutes) * 6, INK, 1.0)
	ci.draw_line(clock, clock + Vector2(4, 0), INK, 1.5)
	# Sunlight falling in through the windows onto the floor, and soft shadow under the ceiling and in the corners.
	for wx in [-226.0, -60.0, 300.0]:
		var ww := 90.0 if wx < 0.0 else 70.0
		ci.draw_colored_polygon(PackedVector2Array([Vector2(wx, -6), Vector2(wx + ww, -6), Vector2(wx + ww - 70, 110),
				Vector2(wx - 70, 110)]), Color(1.0, 0.96, 0.78, 0.2))
		ci.draw_rect(Rect2(wx - 70, 104, ww, 6), Color(1.0, 0.96, 0.78, 0.18))
	SuburbArt.shade_wall(ci, hall, 1.0, 1.0)
	SuburbArt.shade_wall(ci, room, -1.0, 0.8)
	SuburbArt.gradient(ci, Rect2(r.position.x, r.end.y - 16, r.size.x, 16), [[0.0, Color(0.2, 0.15, 0.1, 0.0)], [1.0, Color(0.2, 0.15, 0.1, 0.18)]])
	# The wall between hall and classroom, cut away, with the open doorway.
	var wall := Rect2(HALL_WALL_X - 4, r.position.y, 10, 40 - r.position.y)
	ci.draw_rect(wall, Color("c8bca8"))
	SuburbArt.frame(ci, wall, SuburbArt.OUTLINE)
	SuburbArt.box(ci, Rect2(HALL_WALL_X - 6, 38, 14, 4), Color("8a6a4a"))   # the door frame's top
	SuburbArt.box(ci, Rect2(HALL_WALL_X - 6, 38, 3, FLOOR.position.y - 38), Color("8a6a4a"))
	# The door itself, swung open against the hall wall.
	SuburbArt.box(ci, Rect2(HALL_WALL_X - 30, 42, 22, FLOOR.position.y - 42), Color("d8312c"))
	ci.draw_rect(Rect2(HALL_WALL_X - 26, 50, 14, 18), Color("8ac8e8"))
	# The outer walls, cut away to show the brick.
	for x in [r.position.x - 6.0, r.end.x - 2.0]:
		var side := Rect2(x, r.position.y, 8, r.size.y)
		ci.draw_rect(side, BRICK)
		for yy in range(-90, 110, 4):
			ci.draw_rect(Rect2(side.position.x, yy, side.size.x, 1), BRICK.darkened(0.25))
		SuburbArt.frame(ci, side, SuburbArt.OUTLINE)


## What's on the flat roof: the gravel edge, a row of solar panels, the air handler, a skylight and vent pipes.
func _draw_rooftop(ci, roof_y: float) -> void:
	# Solar panels tilted toward the sun, on frames.
	for k in 7:
		var px := -150.0 + k * 40.0
		var panel := PackedVector2Array([Vector2(px, roof_y - 6), Vector2(px + 34, roof_y - 16), Vector2(px + 36, roof_y - 13),
				Vector2(px + 2, roof_y - 3)])
		ci.draw_line(Vector2(px + 30, roof_y - 14), Vector2(px + 30, roof_y), Color("8a8e94"), 1.0)
		SuburbArt.poly(ci, panel, Color("2a3a64"))
		for j in 3:
			var t := (j + 1) / 4.0
			ci.draw_line(Vector2(px, roof_y - 6).lerp(Vector2(px + 34, roof_y - 16), t) + Vector2(0.5, 0.5),
					Vector2(px + 2, roof_y - 3).lerp(Vector2(px + 36, roof_y - 13), t) + Vector2(0.5, 0.5), Color("4a6aa4"), 1.0)
		ci.draw_line(Vector2(px + 4, roof_y - 6), Vector2(px + 30, roof_y - 14), Color(1, 1, 1, 0.45), 1.0)   # glint
	# The air handler: a grey box with a fan grille and a duct into the roof.
	var unit := Rect2(-380, roof_y - 22, 54, 22)
	SuburbArt.box(ci, unit, Color("b8bcc2"))
	ci.draw_rect(Rect2(unit.position.x + 1, unit.position.y + 1, unit.size.x - 2, 2), Color("d8dce0"))
	ci.draw_circle(unit.position + Vector2(16, 12), 7, Color("4a4e54"))
	for k in 4:
		ci.draw_line(unit.position + Vector2(10, 7 + k * 3), unit.position + Vector2(22, 7 + k * 3), Color("8a8e94"), 1.0)
	for k in 5:
		ci.draw_rect(Rect2(unit.position.x + 30, unit.position.y + 5 + k * 3, 18, 1), Color("8a8e94"))
	SuburbArt.box(ci, Rect2(unit.end.x - 2, roof_y - 10, 18, 7), Color("a8acb2"))
	# A domed skylight over the hall.
	SuburbArt.box(ci, Rect2(-300, roof_y - 6, 30, 6), Color("d8dce0"))
	ci.draw_colored_polygon(PackedVector2Array([Vector2(-298, roof_y - 6), Vector2(-292, roof_y - 13), Vector2(-278, roof_y - 13),
			Vector2(-272, roof_y - 6)]), Color(0.75, 0.88, 0.98, 0.85))
	ci.draw_line(Vector2(-292, roof_y - 11), Vector2(-284, roof_y - 11), Color.WHITE, 1.0)
	# Vent pipes with little rain caps.
	for vx in [200.0, 236.0, 420.0]:
		SuburbArt.box(ci, Rect2(vx, roof_y - 14, 5, 14), Color("8a8e94"))
		SuburbArt.box(ci, Rect2(vx - 2, roof_y - 17, 9, 3), Color("6a6e74"))
	# The roof's edge: a low parapet with a gravel line.
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	for i in 160:
		var gx := rng.randf_range(ROOM.position.x - 6, ROOM.end.x + 4)
		ci.draw_rect(Rect2(roundf(gx), roof_y - 1, 2, 1), Color("9a9a96") if i % 2 else Color("7a7a76"))


## Little blue chairs at the desks (behind them).
func _draw_furniture_back(ci) -> void:
	for desk in DESKS:
		for side in [-1.0, 1.0]:
			var cx: float = desk.get_center().x + side * 20.0
			SuburbArt.box(ci, Rect2(cx - 6, 94, 12, 3), Color("3f7fe0"))
			SuburbArt.box(ci, Rect2(cx + side * 5 - 1, 78, 3, 18), Color("3f7fe0"))
			ci.draw_line(Vector2(cx - 5, 97), Vector2(cx - 5, 110), Color("8a929c"), 1.0)
			ci.draw_line(Vector2(cx + 5, 97), Vector2(cx + 5, 110), Color("8a929c"), 1.0)
	# The teacher's swivel chair.
	var tx := TEACHER_DESK.end.x - 18
	SuburbArt.box(ci, Rect2(tx - 8, 84, 16, 4), Color("2a2a30"))
	SuburbArt.box(ci, Rect2(tx + 4, 62, 5, 24), Color("2a2a30"))
	ci.draw_line(Vector2(tx, 88), Vector2(tx, 106), Color("6a727c"), 2.0)
	ci.draw_line(Vector2(tx - 7, 108), Vector2(tx + 7, 108), Color("6a727c"), 2.0)


# --- Platforms ----------------------------------------------------------------------

## Grey-blue lino in the hall, warm wood-look floor in the classroom.
func _paint_floor(ci, r: Rect2) -> void:
	# A concrete slab with the crawl space under it, on the earth.
	SuburbArt.soil(ci, Rect2(r.position.x, r.position.y + 22, r.size.x, r.size.y - 22), 23, Color("7a5e44"), false)
	ci.draw_rect(Rect2(r.position.x, r.position.y + 7, r.size.x, 9), Color("a8a49c"))
	ci.draw_rect(Rect2(r.position.x, r.position.y + 7, r.size.x, 1), Color("c8c4bc"))
	ci.draw_rect(Rect2(r.position.x, r.position.y + 15, r.size.x, 1), Color("6a665e"))
	ci.draw_rect(Rect2(r.position.x, r.position.y + 16, r.size.x, 6), Color("2a2420"))   # the dark crawl space
	var post_x := r.position.x + 20.0
	while post_x < r.end.x:   # the foundation beams holding the slab up
		ci.draw_rect(Rect2(post_x, r.position.y + 16, 8, 8), Color("8a867e"))
		post_x += 80.0
	# A pipe running through the crawl space.
	ci.draw_rect(Rect2(r.position.x, r.position.y + 18, r.size.x, 2), Color("6a7a8a"))
	var cut := HALL_WALL_X - r.get_center().x
	var hall := Rect2(r.position.x, r.position.y, cut - r.position.x, 7)
	ci.draw_rect(hall, Color("8a96a4"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in 60:
		var p := Vector2(rng.randf_range(hall.position.x, hall.end.x - 2), hall.position.y + rng.randi_range(1, 5)).floor()
		ci.draw_rect(Rect2(p, Vector2(2, 1)), Color("a4b0bc"))
	var room := Rect2(cut, r.position.y, r.end.x - cut, 7)
	ci.draw_rect(room, FLOOR_COL)
	var x := room.position.x
	var row := 0
	while x < room.end.x:
		ci.draw_rect(Rect2(x, room.position.y + 1, 1, 6), FLOOR_COL.darkened(0.25))
		ci.draw_rect(Rect2(x + 2, room.position.y + 2 + row % 3, 10, 1), FLOOR_COL.lightened(0.1))
		x += 16.0
		row += 1
	ci.draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 1), Color(1, 1, 1, 0.35))
	ci.draw_rect(Rect2(r.position.x, r.position.y + 7, r.size.x, 1), SuburbArt.OUTLINE)
	SuburbArt.frame(ci, r, SuburbArt.OUTLINE)


func _paint_hat_shelf(ci, r: Rect2) -> void:
	SuburbArt.box(ci, r, Color("c8a46a"))
	ci.draw_rect(Rect2(r.position.x + 1, r.position.y + 1, r.size.x - 2, 1), Color("e0c48a"))
	# A hat and a bike helmet left on it.
	ci.draw_circle(Vector2(r.position.x + 30, r.position.y - 2), 4, Color("e04040"))
	ci.draw_circle(Vector2(r.position.x + 30, r.position.y - 6), 1.5, Color("f4f1e6"))
	ci.draw_arc(Vector2(r.position.x + 80, r.position.y), 5, PI, TAU, 8, Color("3fbf5f"), 3.0)


func _paint_lockers(ci, r: Rect2) -> void:
	var cols := [Color("3f7fe0"), Color("e8c23a"), Color("3fbf5f"), Color("e04040")]
	var w := r.size.x / 4.0
	for k in 4:
		var door := Rect2(r.position.x + k * w, r.position.y, w, r.size.y)
		SuburbArt.box(ci, door, cols[k])
		for v in 3:   # vents
			ci.draw_rect(Rect2(door.position.x + 4, door.position.y + 6 + v * 3, w - 8, 1), cols[k].darkened(0.35))
		ci.draw_rect(Rect2(door.end.x - 5, door.get_center().y, 2, 6), Color("d8dee4"))
		ci.draw_rect(Rect2(door.position.x + 4, door.position.y + 18, w - 8, 5), Color("f4f1e6"))   # name tag
	ci.draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 2), Color("d8dee4"))


func _paint_desk(ci, r: Rect2) -> void:
	SuburbArt.box(ci, r, Color("e8dcc0"))
	ci.draw_rect(Rect2(r.position.x, r.end.y - 1, r.size.x, 1), Color("8a929c"))
	var legs := FLOOR.position.y - DESKS[0].end.y
	for x in [r.position.x + 3.0, r.end.x - 6.0]:
		SuburbArt.box(ci, Rect2(x, r.end.y, 3, legs), Color("8a929c"))
	# Exercise books, a pencil case and a glue stick.
	ci.draw_rect(Rect2(r.position.x + 10, r.position.y - 2, 12, 2), Color("3f7fe0"))
	ci.draw_rect(Rect2(r.position.x + 30, r.position.y - 3, 10, 3), Color("e04040"))
	ci.draw_rect(Rect2(r.end.x - 20, r.position.y - 2, 12, 2), Color("f4f1e6"))
	ci.draw_rect(Rect2(r.end.x - 26, r.position.y - 4, 2, 4), Color("e8c23a"))


func _paint_teacher_desk(ci, r: Rect2) -> void:
	SuburbArt.box(ci, r, Color("c8a46a"))
	ci.draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 3), Color("e0c48a"))
	SuburbArt.frame(ci, Rect2(r.position.x + 4, r.position.y + 6, 30, r.size.y - 9), Color("8a6a4a"))
	for k in 3:
		ci.draw_rect(Rect2(r.position.x + 15, r.position.y + 10 + k * 7, 8, 1), Color("8a6a4a"))
	# A laptop, a coffee mug and a stack of marking.
	SuburbArt.box(ci, Rect2(r.position.x + 40, r.position.y - 12, 18, 12), Color("2a2a30"))
	ci.draw_rect(Rect2(r.position.x + 42, r.position.y - 10, 14, 8), Color("8ac8e8"))
	ci.draw_rect(Rect2(r.position.x + 36, r.position.y - 1, 26, 1), Color("4a4e56"))
	SuburbArt.box(ci, Rect2(r.end.x - 14, r.position.y - 7, 6, 7), Color("f4f1e6"))
	ci.draw_rect(Rect2(r.position.x + 8, r.position.y - 5, 14, 5), Color("f4f1e6"))
	ci.draw_rect(Rect2(r.position.x + 8, r.position.y - 3, 14, 1), Color("b8bcc0"))


func _paint_cupboard(ci, r: Rect2) -> void:
	SuburbArt.box(ci, r, Color("e8dcc0"))
	ci.draw_rect(Rect2(r.get_center().x, r.position.y + 2, 1, r.size.y - 4), Color("8a929c"))
	for x in [r.get_center().x - 4, r.get_center().x + 3]:
		ci.draw_rect(Rect2(x, r.get_center().y - 4, 1, 8), Color("4a4e56"))
	# Boxes of craft stuff and a globe on top.
	SuburbArt.box(ci, Rect2(r.position.x + 6, r.position.y - 10, 18, 10), Color("e8c23a"))
	SuburbArt.box(ci, Rect2(r.position.x + 26, r.position.y - 8, 14, 8), Color("3fbf5f"))
	ci.draw_circle(Vector2(r.end.x - 16, r.position.y - 10), 7, Color("3f7fe0"))
	ci.draw_circle(Vector2(r.end.x - 18, r.position.y - 12), 3, Color("5f9e3e"))
	ci.draw_line(Vector2(r.end.x - 16, r.position.y - 3), Vector2(r.end.x - 16, r.position.y), INK, 1.0)


## The TL lamps: long white housings with diffuser panels, hanging on two chains each.
func _paint_lamps(ci) -> void:
	var ceiling := ROOM.position.y
	for i in LAMPS.size():
		var r := LAMPS[i]
		var a := _hinge(i)
		var b := _free_end(i)
		var lit := _lamp_lit(i)
		# The chains: the hinge chain always, the far one only while the lamp is up.
		ci.draw_line(Vector2(a.x, ceiling), a, Color("6a727c"), 1.0)
		if _lamp_state[i] in [LampState.UP, LampState.WARN]:
			ci.draw_line(Vector2(b.x, ceiling), b, Color("6a727c"), 1.0)
		elif _lamp_state[i] == LampState.DROP:
			var stub_x := a.x + _lamp_side[i] * r.size.x
			ci.draw_line(Vector2(stub_x, ceiling), Vector2(stub_x, ceiling + 22), Color("6a727c"), 1.0)   # the snapped stub
		var dir := (b - a).normalized()
		var n := dir.orthogonal()
		var flip := 1.0 if n.y > 0.0 else -1.0
		var housing := PackedVector2Array([a - n * 2.0 * flip, b - n * 2.0 * flip, b + n * 3.0 * flip, a + n * 3.0 * flip])
		SuburbArt.poly(ci, housing, Color("e8ecf0"))
		ci.draw_line(a + n * 2.0 * flip + dir * 3.0, b + n * 2.0 * flip - dir * 3.0,
				Color("fffbe8") if lit else Color("8a929c"), 2.0)


func _lamp_lit(i: int) -> bool:
	match _lamp_state[i]:
		LampState.WARN:
			return int(_t * 18.0 + i * 3) % 3 != 0
		LampState.DROP, LampState.REEL:
			return int(_t * 10.0) % 4 == 0
	return true


## Cool light pools under the lamps and a faint glow from the digibord.
func _paint_glow(ci) -> void:
	for i in LAMPS.size():
		if not _lamp_lit(i):
			continue
		var c := (_hinge(i) + _free_end(i)) / 2.0
		SuburbArt.soft(ci, c + Vector2(0, 22), Vector2(80, 60), Color(0.9, 0.95, 1.0, 0.07))
		SuburbArt.soft(ci, c, Vector2(56, 12), Color(1.0, 1.0, 0.94, 0.2))
	SuburbArt.soft(ci, DIGIBORD.get_center(), DIGIBORD.size * 0.85, Color(0.3, 0.5, 1.0, 0.12))
