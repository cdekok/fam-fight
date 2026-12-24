class_name Thuis
extends Level
## Thuis: home, on a grey-and-blue Dutch summer day (from the photos). On the left the pond with its weeping
## willows, reeds and a wooden jetty, and the little bridge over it (grey pavers, the blue mesh railing with its
## steel handrail). Then the herringbone brick street with a row of green and grey klikos along the kerb, and the
## corner house: red brick, a dark tiled hip roof with a skylight, the white bay window with its striped awning, the
## dark front door with a climbing rose, round clipped shrubs, and the red Toyota in the drive by the garage.
##   The pond: fall in and you paddle (slowed and held up; you can always jump out). The ducks don't like splashes.
##   The rope swing hangs from the willow over the water: grab it off the end of the jetty, pump it up, jump off
##   (or kick, or Superman punch: see PlaySwing).
##   The kliko (see Kliko): climb into the green bin at the end of the row and scoot it along the street. Rolling
##   fast it bowls people over; it gets quicker down the bridge. Roll it into the pond and it sinks.
##   The awning over the bay window is bouncy: it throws you up to the gutter and the roof.
##   The red car: every so often it beeps and reverses out of the drive, all the way up onto the bridge, then
##   drives back in. Anyone in the way gets run over and flung (props and the kliko too); hop onto the roof or the
##   bonnet to ride along.
## Off either end is a ring-out (the left end past the jetty, the right end past the garage).

const GROUND_Y := 110.0
const BOTTOM := 210.0
const BRIDGE_L := -298.0
const BRIDGE_R := -92.0
const BRIDGE_RISE := 14.0

const WATER := Rect2(-524, 122, 226, 50)
const POND_FLOOR := Rect2(-524, 172, 226, 40)
const JETTY := Rect2(-524, 104, 78, 6)
const SWING_PIVOT := Vector2(-447, -32)
const SWING_LENGTH := 84.0
const WILLOW_X := -172.0
const WILLOW_BRANCH := Rect2(-238, 38, 64, 5)

const KLIKO_ROW := Vector2(-74, 56)      # x of the first bin, x of the last
const KLIKO_HOME := Vector2(78, GROUND_Y)
const TREE_X := 98.0
const TREE_BRANCH := Rect2(52, 40, 62, 5)

const HOUSE_L := 116.0
const HOUSE_R := 412.0
const EAVE := 6.0
const RIDGE := Rect2(204, -58, 120, 5)
const GUTTER_L := Rect2(104, 2, 70, 5)
const GUTTER_R := Rect2(354, 2, 66, 5)
const SKYLIGHT := Rect2(174, -26, 34, 4)
const AWNING := Rect2(134, 58, 118, 5)
const BAY := Rect2(140, 63, 106, 47)
const DOOR_X := 292.0
const GARAGE := Rect2(420, 48, 104, 62)
const GARAGE_ROOF := Rect2(420, 44, 104, 5)

const AWNING_SPEED := 520.0
const WATER_DRAG := 5.0
const WATER_LIFT := 0.55

const PARK_X := 474.0
const STOP_X := -195.0
const CAR_HALF := 32.0
const CAR_ACCEL := 260.0
const CAR_REVERSE := 230.0
const CAR_FORWARD := 250.0
const CAR_FIRST := Vector2(9.0, 13.0)    # seconds into a round before it first leaves ...
const CAR_EVERY := Vector2(18.0, 26.0)   # ... and between trips
const CAR_WARN := 1.5
const CAR_WAIT := 1.3
const CAR_REHIT := 0.8

const SKY_TOP := Color("4a8ad6")
const SKY_MID := Color("8cbdea")
const SKY_LOW := Color("e2eff6")
const BRICK := Color("a0483a")
const BRICK_DARK := Color("7e362c")
const BRICK_LIGHT := Color("b85a48")
const ROOF := Color("3c3a40")
const ROOF_DARK := Color("2a282e")
const TRIM := Color("f4f2ec")
const KLINKER := Color("8a8480")
const KLINKER_DARK := Color("6a6460")
const DRIVE := Color("8a5a4a")
const PAVER := Color("b4b0aa")
const RAIL_BLUE := Color("2e4a78")
const RAIL_BLUE_DARK := Color("1e3254")
const STEEL := Color("c8ccd0")
const WATER_COL := Color("3a5a4a")
const WATER_DEEP := Color("1e3228")
const WILLOW := Color("7a9a3a")
const WILLOW_DARK := Color("56762a")
const WILLOW_LIT := Color("9ab84e")
const LEAF := Color("4a7a3a")
const HEDGE := Color("3e6a30")
const CAR_RED := Color("c8282a")
const KLIKO_GREEN := Color("2f7a3a")
const KLIKO_GREY := Color("3a3c42")
const WOOD := Color("8a7056")
const WOOD_DARK := Color("5e4a38")
const INK := Color("1e1820")

enum CarState { PARKED, WARN, OUT, WAIT, BACK }

var _t := 0.0
var _swing: RopeSwing
var _kliko: Kliko
var _awning: StaticBody2D
var _awning_dip := 0.0
var _bounce_cooldown := {}
var _in_water := {}
var _ducks: Array[Dictionary] = []
var _live_art: Array[Node2D] = []
var _water_front: Node2D

var _car: Node2D
var _car_art: Node2D
var _car_bodies: Array[StaticBody2D] = []
var _car_x := PARK_X
var _car_speed := 0.0
var _car_state := CarState.PARKED
var _car_timer := 0.0
var _car_hit := {}   # Fighter or Destructible -> time it was last run over
var _beep := 0.0


## The rope swing under the willow: a knotted rope with a round wooden seat, swinging out over the pond.
class RopeSwing extends PlaySwing:
	const ROPE := Color("c8a874")
	const ROPE_DARK := Color("8a6e48")
	const SEAT_WOOD := Color("9a6a3e")

	func _paint() -> void:
		var ci := _art
		ci.draw_set_transform(-global_position)
		var at := seat()
		ci.draw_line(pivot, at, INK, 3.0)
		ci.draw_line(pivot, at, ROPE, 1.6)
		var n := int(length / 6.0)
		for i in n:   # the twist of the rope
			var p := pivot.lerp(at, (i + 0.5) / n)
			ci.draw_rect(Rect2(p - Vector2(0.5, 0.5), Vector2(1, 1)), ROPE_DARK)
		ci.draw_circle(pivot.lerp(at, 0.55), 2.2, ROPE_DARK)   # a knot to hold on to
		# The round seat, threaded on the rope, tilting with the swing.
		var across := Vector2(cos(angle), -sin(angle))
		ci.draw_line(at - across * 7.0, at + across * 7.0, INK, 5.0)
		ci.draw_line(at - across * 7.0, at + across * 7.0, SEAT_WOOD, 3.4)
		ci.draw_line(at - across * 6.0 + Vector2(0, -1), at + across * 6.0 + Vector2(0, -1), Color(1, 1, 1, 0.18), 1.0)
		ci.draw_circle(at + Vector2(sin(angle), cos(angle)) * 3.0, 1.5, ROPE_DARK)   # the stopper knot
		ci.draw_set_transform(Vector2.ZERO)


func build() -> void:
	spawns = [Vector2(-195, 60), Vector2(300, 60), Vector2(-478, 60), Vector2(30, 60)]
	drop_range = Vector2(-470, 500)
	light_dir = Vector2(-0.45, -0.89)
	rim_color = Color(1.0, 0.97, 0.9)
	rim_strength = 0.32
	ambient = Color(0.98, 0.99, 1.0)
	_build_backdrop()
	var sun := SunLight.new()
	sun.origin = Vector2(-580, -430)
	sun.direction = Vector2(0.55, 1.0)
	sun.color = Color(1.0, 0.97, 0.83)
	sun.strength = 0.07
	sun.shafts = 5
	add_child(sun)
	_live_art.append(add_art(_draw_pond_back, -9))
	add_art(_draw_willows, -8)
	_live_art.append(add_art(_draw_fronds, -8))
	add_art(_draw_house, -7)
	add_art(_draw_garage, -7)
	add_art(_draw_street_side, -6)
	add_art(_draw_tree, -6)
	add_art(_draw_bridge_rail, -5)
	add_art(_draw_front_garden, -3)
	_add_ground()
	add_platform(POND_FLOOR, _paint_pond_floor, -8)
	add_platform(JETTY, _paint_jetty, -4, true)
	add_platform(WILLOW_BRANCH, _paint_willow_branch, -4, true)
	add_platform(TREE_BRANCH, _paint_tree_branch, -4, true)
	add_platform(GUTTER_L, _paint_gutter, -4, true)
	add_platform(GUTTER_R, _paint_gutter, -4, true)
	add_platform(SKYLIGHT, _paint_skylight, -4, true)
	add_platform(RIDGE, _paint_ridge, -4, true)
	add_platform(GARAGE_ROOF, _paint_garage_roof, -4, true)
	_awning = add_platform(AWNING, func(_ci, _r: Rect2) -> void: pass, -4, true)
	_live_art.append(add_art(_paint_awning, -4))
	# (keep the spawn points clear: a fighter dropped onto a prop's edge gets flung off it)
	add_destructible(Destructible.Kind.CRATE, Vector2(-40, GROUND_Y))   # a moving box out with the bins
	add_destructible(Destructible.Kind.POT, Vector2(268, GROUND_Y))
	add_destructible(Destructible.Kind.POT, Vector2(352, GROUND_Y))
	add_destructible(Destructible.Kind.CRATE, Vector2(512, GROUND_Y))
	_build_car()
	_kliko = Kliko.new()
	_kliko.level = self
	_kliko.position = KLIKO_HOME
	_kliko.water = WATER
	add_child(_kliko)
	_swing = RopeSwing.new()
	_swing.level = self
	_swing.pivot = SWING_PIVOT
	_swing.length = SWING_LENGTH
	add_child(_swing)
	_swing.reset(0.1)
	for i in 3:
		_ducks.append({"x": -420.0 + i * 38.0, "vx": [7.0, -5.0, 6.0][i], "fly": 0.0, "lift": 0.0, "dir": 1.0})
	_water_front = add_art(_paint_water, 12)
	_live_art.append(add_art(_draw_ducks, 13))
	reset_round()


func reset_round() -> void:
	super.reset_round()
	if _kliko:
		_kliko.reset()
	if _swing:
		_swing.reset(0.1)
	_car_x = PARK_X
	_car_speed = 0.0
	_car_state = CarState.PARKED
	_car_timer = randf_range(CAR_FIRST.x, CAR_FIRST.y)
	_car_hit.clear()
	_place_car()


func _process(delta: float) -> void:
	_t += delta
	_awning_dip = move_toward(_awning_dip, 0.0, delta * 30.0)
	_water_front.queue_redraw()
	_car_art.queue_redraw()
	redraw_ambient(_live_art)


func _physics_process(delta: float) -> void:
	for f: Fighter in fighters():
		if not is_instance_valid(f) or f.torso == null:
			continue
		_bounce_cooldown[f] = float(_bounce_cooldown.get(f, 0.0)) - delta
		_awning_check(f)
		_water_check(f, delta)
	for w in get_tree().get_nodes_in_group("weapons"):
		var body := w as RigidBody2D
		if body and WATER.has_point(body.global_position):
			body.linear_velocity *= 1.0 - minf(WATER_DRAG * delta, 0.5)
			body.linear_velocity.y -= 980.0 * 0.8 * delta
	_update_car(delta)
	_update_ducks(delta)


## The floor height along the street (the bridge arches up over the pond).
func ground_y(x: float) -> float:
	if x > BRIDGE_L and x < BRIDGE_R:
		return GROUND_Y - BRIDGE_RISE * sin(PI * (x - BRIDGE_L) / (BRIDGE_R - BRIDGE_L))
	return GROUND_Y


## One solid floor from the bridge to the garage: the bridge's arch, then the flat street. Slopes work: the
## fighters', the kliko's and the car's ground checks follow it.
func _add_ground() -> void:
	var top := PackedVector2Array()
	for i in 13:
		var x := lerpf(BRIDGE_L, BRIDGE_R, i / 12.0)
		top.append(Vector2(x, ground_y(x)))
	top.append(Vector2(524, GROUND_Y))
	var body := StaticBody2D.new()
	body.collision_layer = Fighter.WORLD_LAYER
	body.collision_mask = 0
	var pts := PackedVector2Array(top)
	pts.append(Vector2(524, BOTTOM))
	pts.append(Vector2(BRIDGE_L, BOTTOM))
	var shape := CollisionPolygon2D.new()
	shape.polygon = pts
	body.add_child(shape)
	var art := Node2D.new()
	art.z_index = -4
	BakedArt.connect_painter(art, _paint_ground, [top])
	body.add_child(art)
	add_child(body)


# --- Gimmicks -----------------------------------------------------------------

func _awning_check(f: Fighter) -> void:
	if f.ground_body != _awning or _bounce_cooldown[f] > 0.0 or f.torso.linear_velocity.y < -60.0:
		return
	_bounce_cooldown[f] = 0.25
	f.launch_up(AWNING_SPEED)
	_awning_dip = 5.0
	var at := Vector2(f.torso.global_position.x, AWNING.position.y)
	Vfx.air_ring(self, at, Color("f4f2ec"))
	Audio.play_at("boing", at, -4.0, randf_range(1.05, 1.2))


func _water_check(f: Fighter, delta: float) -> void:
	var inside := WATER.grow(2).has_point(f.torso.global_position)
	var was: bool = _in_water.get(f, false)
	if inside != was:
		_in_water[f] = inside
		var speed := absf(f.torso.linear_velocity.y)
		if speed > 120.0 or not inside:
			var at := Vector2(f.torso.global_position.x, WATER.position.y)
			Vfx.sparks(self, at, Color("cfe8e0"), 8 + int(speed / 40.0), 120.0 + speed * 0.3, Vector2.UP)
			Vfx.sparks(self, at, Color("5a8a6a"), 6, 90.0, Vector2.UP)
			if speed > 120.0:
				Audio.play_at("splash", at, -4.0 if speed > 350.0 else -9.0)
				_scare_ducks(at.x, 90.0)
			if inside and speed > 420.0:
				Vfx.comic_word(self, at + Vector2(0, -24), ["PLONS!", "SPLASH!"].pick_random(), Color("8fe0ff"))
	if not inside:
		return
	f.refresh_jumps()   # paddling: you can always jump out
	for part: RigidBody2D in f.parts.values():
		if WATER.has_point(part.global_position):
			part.linear_velocity *= 1.0 - minf(WATER_DRAG * delta, 0.5)
			part.linear_velocity.y -= 980.0 * WATER_LIFT * delta


# --- The ducks ----------------------------------------------------------------

## Three mallards paddling about. Someone splashing in (or wading up to them) sends them flapping off over the
## pond; they come back down a little later.
func _update_ducks(delta: float) -> void:
	for f: Fighter in fighters():
		if is_instance_valid(f) and f.torso and _in_water.get(f, false):
			_scare_ducks(f.torso.global_position.x, 34.0)
	for d in _ducks:
		if d.fly > 0.0:
			d.fly -= delta
			d.x += d.vx * delta
			d.lift = minf(d.lift + delta * 90.0, 70.0) if d.fly > 1.0 else maxf(d.lift - delta * 70.0, 0.0)
			if d.fly <= 0.0:
				d.lift = 0.0
				d.vx = signf(d.vx) * randf_range(4.0, 8.0)
		else:
			d.x += d.vx * delta
			if randf() < delta * 0.15:
				d.vx = -d.vx
		var lo := JETTY.end.x + 8.0
		var hi := WATER.end.x - 10.0
		if d.x < lo or d.x > hi:
			d.x = clampf(d.x, lo, hi)
			d.vx = -d.vx
		d.dir = signf(d.vx) if d.vx != 0.0 else d.dir


func _scare_ducks(x: float, radius: float) -> void:
	var quacked := false
	for d in _ducks:
		if d.fly > 0.0 or absf(d.x - x) > radius:
			continue
		d.fly = randf_range(2.4, 3.2)
		d.vx = (40.0 if d.x > x else -40.0) * randf_range(0.8, 1.2)
		if not quacked:
			quacked = true
			Audio.play_at("quack", Vector2(d.x, WATER.position.y), -4.0)
			Vfx.comic_word(self, Vector2(d.x, WATER.position.y - 30), "KWAK!", Color("e8c23a"))


func _draw_ducks(ci) -> void:
	for i in _ducks.size():
		var d: Dictionary = _ducks[i]
		var bob := sin(_t * 2.2 + i * 1.7) * 0.6 if d.fly <= 0.0 else 0.0
		var p := Vector2(d.x, WATER.position.y - 2.0 - d.lift + bob).round()
		var s: float = d.dir
		if d.fly <= 0.0:
			ci.draw_line(p + Vector2(-6, 3), p + Vector2(6, 3), Color(1, 1, 1, 0.3), 1.0)   # the wake ring
		var drake := i != 1
		var body_col := Color("8a7a66") if drake else Color("9a7a52")
		ci.draw_colored_polygon(PackedVector2Array([p + Vector2(-5 * s, 0), p + Vector2(-6 * s, -3), p + Vector2(-2 * s, -4),
				p + Vector2(4 * s, -3), p + Vector2(5 * s, 1), p + Vector2(-4 * s, 2)]), INK)
		ci.draw_colored_polygon(PackedVector2Array([p + Vector2(-4.5 * s, 0), p + Vector2(-5 * s, -2.5),
				p + Vector2(-2 * s, -3.4), p + Vector2(3.5 * s, -2.5), p + Vector2(4 * s, 0.5), p + Vector2(-3.5 * s, 1.4)]), body_col)
		var head := p + Vector2(4 * s, -5)
		ci.draw_circle(head, 2.4, INK)
		ci.draw_circle(head, 1.8, Color("2a6a3a") if drake else Color("8a6a44"))
		if drake:
			ci.draw_rect(Rect2(head + Vector2(-1.5, 1.5), Vector2(3, 1)), Color.WHITE)   # the white collar
		ci.draw_rect(Rect2(head + Vector2(1.5 * s - (2.0 if s < 0.0 else 0.0), -0.5), Vector2(2.5, 1.2)), Color("f2b42a"))
		if d.fly > 0.0:   # flapping wings
			var flap := sin(_t * 30.0 + i) * 4.0
			ci.draw_line(p + Vector2(-1 * s, -3), p + Vector2(-4 * s, -6 - flap), body_col.darkened(0.3), 2.0)


# --- The red car --------------------------------------------------------------

## The car is a Node2D that moves along the street; its roof and bonnet are one-way platforms you can ride on.
## It doesn't push anyone physically: whoever it reaches is run over (a heavy hit) instead.
func _build_car() -> void:
	_car = Node2D.new()
	_car.z_index = -3
	add_child(_car)
	_car_art = Node2D.new()
	_car_art.draw.connect(_paint_car.bind(_car_art))
	_car.add_child(_car_art)
	for r: Rect2 in [Rect2(-26, -31, 32, 4), Rect2(14, -21, 18, 4)]:   # the roof and the bonnet
		var body := StaticBody2D.new()
		body.collision_layer = Fighter.WORLD_LAYER
		body.collision_mask = 0
		var shape := RectangleShape2D.new()
		shape.size = r.size
		var collision := CollisionShape2D.new()
		collision.shape = shape
		collision.one_way_collision = true
		collision.one_way_collision_margin = 6.0
		body.add_child(collision)
		body.position = r.get_center()
		_car.add_child(body)
		one_way_platforms.append(body)
		_car_bodies.append(body)
	_place_car()


func _place_car() -> void:
	if _car == null:
		return
	var rear := Vector2(_car_x - 21.0, ground_y(_car_x - 21.0))
	var front := Vector2(_car_x + 21.0, ground_y(_car_x + 21.0))
	_car.position = (rear + front) / 2.0
	_car.rotation = (front - rear).angle()
	for body in _car_bodies:
		body.set_meta("conveyor", _car_speed)   # standing fighters ride along (Fighter.floor_speed)
		body.constant_linear_velocity = Vector2(_car_speed, 0)


func _update_car(delta: float) -> void:
	_car_timer -= delta
	match _car_state:
		CarState.PARKED:
			if _car_timer <= 0.0:
				_car_state = CarState.WARN
				_car_timer = CAR_WARN
				_beep = 0.0
		CarState.WARN:
			_beep -= delta
			if _beep <= 0.0:
				_beep = 0.9
				Audio.play_at("car_beep", _car.position, -2.0)
				Vfx.comic_word(self, _car.position + Vector2(-36, -40), "PIEP PIEP!", Color("f4f2ec"))
			if _car_timer <= 0.0:
				_car_state = CarState.OUT
				Audio.play_at("moto_rev", _car.position, -6.0, 0.7)
		CarState.OUT:
			_drive_to(STOP_X, CAR_REVERSE, delta)
			_beep -= delta
			if _beep <= 0.0:
				_beep = 0.9
				Audio.play_at("car_beep", _car.position, -8.0)
			if absf(_car_x - STOP_X) < 1.0 and absf(_car_speed) < 8.0:
				_car_speed = 0.0
				_car_state = CarState.WAIT
				_car_timer = CAR_WAIT
		CarState.WAIT:
			if _car_timer <= 0.0:
				_car_state = CarState.BACK
				Audio.play_at("moto_horn", _car.position, -4.0, 1.25)
				Vfx.comic_word(self, _car.position + Vector2(30, -40), "TOET TOET!", Color("ffd84a"))
		CarState.BACK:
			_drive_to(PARK_X, CAR_FORWARD, delta)
			if absf(_car_x - PARK_X) < 1.0 and absf(_car_speed) < 8.0:
				_car_x = PARK_X
				_car_speed = 0.0
				_car_state = CarState.PARKED
				_car_timer = randf_range(CAR_EVERY.x, CAR_EVERY.y)
	_place_car()
	if absf(_car_speed) > 20.0 and Engine.get_physics_frames() % 6 == 0:   # exhaust puffs
		Vfx.smoke(self, _car.to_global(Vector2(-31, -4)), 1, Color(0.8, 0.8, 0.82, 0.5))
	_run_over()


func _on_car(f: Fighter) -> bool:
	for body in _car_bodies:
		if f.ground_body == body:
			return true
	return false


## Speeds up toward `target_x`, braking in time to stop on it.
func _drive_to(target_x: float, top_speed: float, delta: float) -> void:
	var d := target_x - _car_x
	var want := signf(d) * minf(top_speed, sqrt(2.0 * CAR_ACCEL * absf(d)))
	_car_speed = move_toward(_car_speed, want, CAR_ACCEL * 1.6 * delta)
	_car_x += _car_speed * delta
	if signf(target_x - _car_x) != signf(d):   # (past it)
		_car_x = target_x


func _run_over() -> void:
	var fast := absf(_car_speed)
	if fast < 50.0:
		return
	var side := signf(_car_speed)
	var now := Time.get_ticks_msec() / 1000.0
	var hit_box := Rect2(-CAR_HALF - 4.0, -34.0, CAR_HALF * 2.0 + 8.0, 36.0)
	for f: Fighter in fighters():
		if not is_instance_valid(f) or not f.alive or f.torso == null:
			continue
		if f.grounded and _on_car(f):
			continue   # riding on the roof
		if now - float(_car_hit.get(f, -10.0)) < CAR_REHIT:
			continue
		if not hit_box.has_point(_car.to_local(f.torso.global_position)):
			continue
		_car_hit[f] = now
		var knock := Vector2(side * (300.0 + fast * 1.1), -300.0 - fast * 0.4)
		if f.take_hit(clampf(8.0 + fast * 0.03, 8.0, 16.0), knock, f.torso, true, null, Fighter.Guard.HALF):
			continue
		Vfx.comic_word(self, f.torso.global_position + Vector2(0, -26), ["VROEM!", "TOET!", "AANGEREDEN!"].pick_random(),
				CAR_RED.lightened(0.3), true)
		Vfx.sparks(self, f.torso.global_position, Color.WHITE, 8, 200.0, Vector2(side, -0.6))
		Audio.play_at("punch_heavy", f.torso.global_position, -2.0, 0.8)
		impact(2.0, f.torso.global_position, CAR_RED)
	for prop in props:
		if prop.broken or now - float(_car_hit.get(prop, -10.0)) < CAR_REHIT:
			continue
		var r := prop.rect()
		if absf(r.get_center().x - _car_x) < CAR_HALF + r.size.x / 2.0 and r.end.y > _car.position.y - 30.0:
			_car_hit[prop] = now
			prop.damage(60.0, Vector2(side, -0.4))
	if _kliko.rider == null and absf(_kliko.global_position.x - _car_x) < CAR_HALF + 10.0 \
			and absf(_kliko.global_position.y - _car.position.y) < 30.0:
		_kliko.shove_by(null, Vector2(side, 0), fast * 1.5)


## The red Toyota hatchback, drawn nose to the right (toward the garage); the ground point is (0, 0).
func _paint_car(ci) -> void:
	var paint := CAR_RED
	# The shadow.
	ci.draw_rect(Rect2(-30, -1, 60, 3), Color(0.08, 0.06, 0.1, 0.28))
	var shell := PackedVector2Array([Vector2(-32, -7), Vector2(-32, -18), Vector2(-28, -30), Vector2(4, -31),
			Vector2(14, -21), Vector2(28, -18), Vector2(32, -13), Vector2(32, -7)])
	SuburbArt.poly(ci, shell, paint)
	ci.draw_line(Vector2(-31, -18), Vector2(31, -17), paint.lightened(0.25), 1.0)   # the shoulder line
	ci.draw_line(Vector2(-30, -10), Vector2(31, -10), paint.darkened(0.3), 1.0)
	# The windows: the black glass band of a little hatch, split by the pillars.
	var glass := PackedVector2Array([Vector2(-29, -19), Vector2(-26.5, -28), Vector2(3, -29), Vector2(11, -20)])
	ci.draw_colored_polygon(glass, Color("2a2e36"))
	ci.draw_line(Vector2(-25, -27), Vector2(-4, -27.5), Color(1, 1, 1, 0.25), 1.0)
	for x in [-20.0, -6.0]:
		ci.draw_line(Vector2(x, -19), Vector2(x + 1, -29), paint, 2.0)
	# Door seams and the handle.
	ci.draw_line(Vector2(-6, -18), Vector2(-6, -8), paint.darkened(0.35), 1.0)
	ci.draw_line(Vector2(12, -19), Vector2(12, -8), paint.darkened(0.35), 1.0)
	ci.draw_rect(Rect2(-3, -16, 4, 1), paint.darkened(0.4))
	# Bumpers, the yellow number plate and the lights.
	SuburbArt.box(ci, Rect2(-33, -9, 8, 4), Color("2a2a30"))
	SuburbArt.box(ci, Rect2(26, -10, 8, 4), Color("2a2a30"))
	ci.draw_rect(Rect2(-33, -14, 2, 3), Color("f2c42a"))
	ci.draw_rect(Rect2(31, -14, 2, 3), Color("f2c42a"))
	var reversing := _car_state == CarState.WARN or (_car_state == CarState.OUT and _car_speed < -5.0)
	var braking := (_car_state == CarState.OUT and _car_speed > -CAR_REVERSE + 20.0) or _car_state == CarState.WAIT \
			or (_car_state == CarState.BACK and absf(PARK_X - _car_x) < 60.0)
	ci.draw_rect(Rect2(-32, -21, 2, 3), Color("ff3a3a") if braking else Color("9a2020"))
	ci.draw_rect(Rect2(-32, -18, 2, 2), Color.WHITE if reversing and fmod(_t, 0.5) < 0.35 else Color("c8c8c8"))
	ci.draw_rect(Rect2(29, -17, 3, 3), Color("fff4c0"))   # the headlight
	ci.draw_rect(Rect2(21, -12, 4, 1), Color("1a1a20"))   # the grille
	# Wheels, turning as it goes.
	for x in [-21.0, 21.0]:
		var c := Vector2(x, -6)
		ci.draw_circle(c, 6.5, INK)
		ci.draw_circle(c, 5.2, Color("2a2a30"))
		ci.draw_circle(c, 2.8, Color("b4b8c0"))
		var a := _car_x / 5.5
		for k in 3:
			var aa := a + k * TAU / 3.0
			ci.draw_line(c, c + Vector2(cos(aa), sin(aa)) * 2.6, Color("6a6e78"), 1.0)


# --- Backdrop -----------------------------------------------------------------------

func _build_backdrop() -> void:
	_layer(0.0, -30, _draw_sky)
	_layer(0.15, -29, _draw_far, SuburbArt.haze_material(Color("dfe8ef"), 0.5, 0.25, -60.0, 100.0, 0.3))
	_layer(0.4, -28, _draw_neighbours, SuburbArt.haze_material(Color("dfe8ef"), 0.25, 0.08, -60.0, 100.0, 0.2))
	_layer(0.7, -27, _draw_near)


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


## A Dutch summer sky like in the photos: big soft grey-and-white clouds drifting over a washed-out blue.
func _draw_sky(ci) -> void:
	SuburbArt.sky(ci, SKY_TOP, SKY_MID, SKY_LOW, 90.0)
	SuburbArt.glow(ci, Vector2(-300, -250), 170, Color(1.0, 0.98, 0.9, 0.4), 10)
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	for i in 9:   # the heavy grey-bottomed ones up high, spread evenly so there are always some in view
		var at := Vector2(-1080.0 + i * 270.0 + rng.randf_range(-50, 50), -250.0 + (i % 3) * 44.0 + rng.randf_range(-12, 12))
		SuburbArt.cloud(ci, at, rng.randf_range(2.6, 3.8), Color("9fb2c8"), Color("ffffff"), Color("e6edf4"))
	for i in 13:   # smaller and paler toward the horizon
		var at := Vector2(-1080.0 + i * 180.0 + rng.randf_range(-40, 40), -110.0 + (i * 5 % 4) * 36.0 + rng.randf_range(-10, 10))
		SuburbArt.cloud(ci, at, rng.randf_range(0.9, 1.6), Color("bfd2e4"), Color("ffffff"), Color("eef4f9"))


## Far off: a line of trees with dark roofs poking through.
func _draw_far(ci) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 6
	var x := -1300.0
	while x < 1300.0:
		ci.draw_circle(Vector2(x, 76 + rng.randf_range(-5, 5)), rng.randf_range(12, 24), Color("5a7e52"))
		x += rng.randf_range(14, 28)
	for k in 16:
		var rx := -1250.0 + k * 160.0 + rng.randf_range(-30, 30)
		var w := rng.randf_range(44, 80)
		SuburbArt.poly(ci, PackedVector2Array([Vector2(rx, 74), Vector2(rx + w * 0.3, 54), Vector2(rx + w * 0.7, 54),
				Vector2(rx + w, 74)]), Color("5a5a64"), Color(0, 0, 0, 0))
	ci.draw_rect(Rect2(-1600, 70, 3200, 12), Color("5a7e52"))   # (no sky between the lowest crowns)
	SuburbArt.meadow(ci, Rect2(-1600, 80, 3200, 600), Color("7da468"), 12, false)


## The neighbours from the photos: red-brick houses with dark tiled hip roofs, white window frames and white bay
## windows, one with a cream striped awning, one with solar panels, trees in between.
func _draw_neighbours(ci) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 14
	var x := -1000.0
	var k := 0
	while x < 1000.0:
		var w := rng.randf_range(70, 100)
		var base := 94.0
		var wall_h := 36.0
		var wall: Color = [BRICK, BRICK_LIGHT, Color("e8e0d0"), BRICK][k % 4]
		var roof_h := rng.randf_range(26, 36)
		SuburbArt.poly(ci, PackedVector2Array([Vector2(x - 4, base - wall_h), Vector2(x + w * 0.3, base - wall_h - roof_h),
				Vector2(x + w * 0.7, base - wall_h - roof_h), Vector2(x + w + 4, base - wall_h)]), ROOF)
		for r in int(roof_h / 4.0):
			var up := (3.0 + r * 4.0) / roof_h   # following the hips
			var row_l := lerpf(x - 3, x + w * 0.3 + 1, up)
			ci.draw_rect(Rect2(row_l, base - wall_h - 3 - r * 4, lerpf(x + w + 3, x + w * 0.7 - 1, up) - row_l, 1), ROOF_DARK)
		SuburbArt.shade_roof(ci, PackedVector2Array([Vector2(x + w * 0.3, base - wall_h - roof_h), Vector2(x + w * 0.7, base - wall_h - roof_h),
				Vector2(x + w + 4, base - wall_h), Vector2(x - 4, base - wall_h)]))
		if k % 3 == 1:   # solar panels
			for p in 3:
				SuburbArt.box(ci, Rect2(x + w * 0.32 + p * 10, base - wall_h - roof_h + 8, 9, 12), Color("23304a"), Color("8a94a4"))
		else:            # a skylight
			SuburbArt.box(ci, Rect2(x + w * 0.4, base - wall_h - roof_h + 10, 10, 7), Color("6a7a8a"))
		ci.draw_rect(Rect2(x, base - wall_h, w, wall_h), wall)
		for b in int(wall_h / 3.0):
			ci.draw_rect(Rect2(x, base - wall_h + 2 + b * 3, w, 1), wall.darkened(0.1))
		SuburbArt.shade_wall(ci, Rect2(x, base - wall_h, w, wall_h), -1.0)
		SuburbArt.box(ci, Rect2(x - 5, base - wall_h - 1, w + 10, 3), TRIM)   # the gutter
		SuburbArt.window(ci, Rect2(x + 8, base - wall_h + 5, 16, 10), TRIM)
		SuburbArt.window(ci, Rect2(x + w - 26, base - wall_h + 5, 18, 10), TRIM)
		SuburbArt.box(ci, Rect2(x + 6, base - 17, 28, 17), TRIM)   # the white bay window
		ci.draw_rect(Rect2(x + 8, base - 15, 24, 13), SuburbArt.GLASS)
		if k % 4 == 2:   # a striped awning over it
			for s in 6:
				ci.draw_rect(Rect2(x + 4 + s * 5, base - 22, 5, 5), Color("e8e0c8") if s % 2 else Color("b8a888"))
		SuburbArt.box(ci, Rect2(x + w - 20, base - 18, 10, 18), [Color("2a3a2a"), Color("6a2a2a"), Color("2a2a3a")][k % 3])
		SuburbArt.tree(ci, x + w + 14, base + 2, rng.randf_range(20, 30), Color("4f7e3e"), k)
		x += w + rng.randf_range(30, 60)
		k += 1
	SuburbArt.meadow(ci, Rect2(-1200, 94, 2400, 400), Color("679c4e"), 3)


## Closer: a low hedge, a strip of grass, white lamp posts and a little red Aygo parked across the way.
func _draw_near(ci) -> void:
	for car: Vector2 in [Vector2(-560, 54), Vector2(300, 60)]:
		SuburbArt.ground_shadow(ci, car.x - 2, car.x + car.y + 2, 101, 0.6)
	ci.draw_rect(Rect2(-1000, 96, 2000, 10), Color("7a7470"))
	ci.draw_rect(Rect2(-1000, 96, 2000, 1), Color("a8a29c"))
	SuburbArt.gradient(ci, Rect2(-1000, 100, 2000, 6), [[0.0, Color(0.1, 0.05, 0.2, 0.0)], [1.0, Color(0.1, 0.05, 0.2, 0.3)]])
	for lx in [-640.0, -120.0, 420.0]:
		ci.draw_line(Vector2(lx, 104), Vector2(lx, 34), Color("5a5e64"), 2.0)
		SuburbArt.box(ci, Rect2(lx - 5, 30, 10, 5), Color("4a4e54"))
	SuburbArt.car(ci, Rect2(-560, 76, 54, 26), CAR_RED.darkened(0.08), -1.0)
	SuburbArt.car(ci, Rect2(300, 76, 60, 26), Color("d8d8dc"), 1.0)
	SuburbArt.meadow(ci, Rect2(-1000, 105, 2000, 400), Color("5f9a42"), 8)
	_hedge_row(ci, 111.0, HEDGE.lightened(0.08))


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


# --- The pond and the willows --------------------------------------------------------

## The pond behind the fighters: dark green water with the willows' reflections and reeds along the far bank.
func _draw_pond_back(ci) -> void:
	var r := Rect2(WATER.position.x, WATER.position.y - 2, WATER.size.x, WATER.size.y + 2)
	SuburbArt.gradient(ci, r, [[0.0, Color("4a6a50")], [0.4, WATER_COL], [1.0, WATER_DEEP]])
	for k in 9:   # the willows mirrored in it
		var x := -500.0 + k * 22.0
		var h := 14.0 + (k * 7) % 12
		ci.draw_rect(Rect2(x, WATER.position.y + 2, 10, h), Color(0.45, 0.6, 0.3, 0.25))
	for k in 6:   # glints
		var gx := WATER.position.x + fmod(k * 41.0 + _t * 4.0, WATER.size.x)
		ci.draw_rect(Rect2(gx, WATER.position.y + 6 + (k % 3) * 9, 6, 1), Color(1, 1, 1, 0.2))
	# Reeds and duckweed at the back of the water.
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	for i in 34:
		var x := rng.randf_range(-524, -300)
		var h := rng.randf_range(10, 26)
		var sway := sin(_t * 1.3 + i) * 1.2
		ci.draw_line(Vector2(x, WATER.position.y), Vector2(x + sway, WATER.position.y - h), Color("6a8a3a"), 1.0)
		if i % 4 == 0:
			ci.draw_rect(Rect2(x + sway - 1, WATER.position.y - h - 4, 2, 5), Color("6a4a2a"))   # a bulrush head
	# The bank on the far side, behind the reeds.
	ci.draw_rect(Rect2(-524, WATER.position.y - 14, 226, 12), Color("5a8a42"))


## The two weeping willows: the big one leaning over the bridge (with a branch to stand on) and the one by the
## jetty, whose branch holds the rope swing. (Their fronds sway, so they are drawn apart: _draw_fronds.)
func _draw_willows(ci) -> void:
	_willow(ci, Vector2(WILLOW_X, 100), 1.0, 3)
	# The branch the rope swing hangs from.
	ci.draw_line(Vector2(-482, -10), SWING_PIVOT + Vector2(-2, 0), INK, 6.0)
	ci.draw_line(Vector2(-482, -10), SWING_PIVOT + Vector2(-2, 0), SuburbArt.BARK, 4.0)
	ci.draw_line(SWING_PIVOT + Vector2(-4, -2), SWING_PIVOT + Vector2(14, -8), SuburbArt.BARK, 3.0)
	_willow(ci, Vector2(-482, WATER.position.y - 8), 0.82, 7)


func _willow(ci, base: Vector2, s: float, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var crown := base + Vector2(4, -170) * s
	SuburbArt.ground_shadow(ci, base.x - 50 * s, base.x + 50 * s, base.y + 8, 0.35)
	# The trunk forking into a few big limbs.
	SuburbArt.trunk(ci, base + Vector2(0, 12), 108.0 * s, 13.0 * s)
	var limbs := []
	for limb: Vector2 in [Vector2(-50, -150), Vector2(10, -190), Vector2(60, -140)]:
		limbs.append([base + Vector2(0, -76) * s, base + limb * s, 8.0 * s, 4.0 * s])
	SuburbArt.draw_branches(ci, limbs, SuburbArt.BARK.darkened(0.2), Color(0, 0, 0, 0), INK)
	# The crown: domes of leaves, combed over with strands arching out from the top and falling.
	var domes := [Vector3(-54, 12, 54), Vector3(56, 10, 52), Vector3(0, -22, 68)]
	for d: Vector3 in domes:
		ci.draw_circle(crown + Vector2(d.x, d.y) * s, d.z * s + 1.2, INK)
	for d: Vector3 in domes:
		ci.draw_circle(crown + Vector2(d.x, d.y) * s, d.z * s, WILLOW_DARK.darkened(0.18))
	for d: Vector3 in domes:
		var c := crown + Vector2(d.x, d.y) * s
		var strands := int(d.z * 8.0 * s)
		for i in strands:
			var depth := sqrt(rng.randf())   # 0 in the middle of the dome, 1 at its rim
			var a := rng.randf() * TAU
			if i % 4 == 0:   # every fourth one springs from the top edge, so the crown has a leafy outline
				depth = 1.02
				a = -rng.randf_range(0.02, 0.98) * PI
			var off := Vector2.from_angle(a) * depth
			var at := c + off * d.z * s * 0.97
			var sun := clampf(0.5 - off.x * 0.3 - off.y * 0.55 + rng.randf_range(-0.16, 0.16), 0.0, 1.0)
			var col := WILLOW_DARK.darkened(0.1).lerp(WILLOW, minf(sun * 2.0, 1.0)).lerp(WILLOW_LIT.lightened(0.1), maxf(sun * 2.0 - 1.0, 0.0))
			var out := Vector2(off.x * 9.0, 9.0) * s
			var fall := Vector2(off.x * 4.0, rng.randf_range(10, 17)) * s
			ci.draw_line(at, at + out, col, 2.6 * s)
			ci.draw_line(at + out, at + out + fall, col.darkened(0.08), 1.8 * s)


## The willows' long fronds, swaying: longest at the sides, each one bending in the breeze. Plain lines, so a whole
## curtain is one batch.
func _draw_fronds(ci) -> void:
	for tree: Array in [[Vector2(WILLOW_X, 100), 1.0, 3], [Vector2(-482, WATER.position.y - 8), 0.82, 7]]:
		var s: float = tree[1]
		var crown: Vector2 = tree[0] + Vector2(4, -170) * s
		var rng := RandomNumberGenerator.new()
		rng.seed = tree[2]
		var n := int(66 * s)
		for k in n:
			var side := k / float(n - 1) * 2.0 - 1.0
			var x := crown.x + side * 104.0 * s
			var top := crown.y + (30.0 - 22.0 * side * side + rng.randf_range(-14, 10)) * s
			var length := (76.0 + 34.0 * absf(side) + rng.randf_range(-24, 26)) * s
			var sway := sin(_t * 1.1 + k * 0.35) * 3.0
			var col: Color = [WILLOW_DARK, WILLOW, WILLOW_LIT][k % 3]
			var bend := Vector2(x + sway * 0.3, top + length * 0.5)
			ci.draw_line(Vector2(x, top), bend, col.darkened(0.12), 2.2)
			ci.draw_line(bend, Vector2(x + sway, top + length), col, 1.6)


## The little bridge's far railing: blue steel posts and mesh panels with a steel handrail along the arch.
func _draw_bridge_rail(ci) -> void:
	var h := 24.0
	var x := BRIDGE_L + 6.0
	var rail := PackedVector2Array()
	while x <= BRIDGE_R - 4.0:
		rail.append(Vector2(x, ground_y(x) - h))
		x += 6.0
	for i in rail.size() - 1:   # the mesh panels
		var a := rail[i]
		var b := rail[i + 1]
		var panel := PackedVector2Array([a + Vector2(0, 3), b + Vector2(0, 3), Vector2(b.x, ground_y(b.x) - 2),
				Vector2(a.x, ground_y(a.x) - 2)])
		ci.draw_colored_polygon(panel, Color(RAIL_BLUE, 0.55))
		for k in 4:
			var y := a.y + 6 + k * 4
			ci.draw_line(Vector2(a.x, y), Vector2(b.x, y + (b.y - a.y)), Color(RAIL_BLUE_DARK, 0.8), 1.0)
		ci.draw_line(a + Vector2(0, 3), Vector2(a.x, ground_y(a.x) - 2), Color(RAIL_BLUE_DARK, 0.6), 1.0)
	var px := BRIDGE_L + 6.0
	while px <= BRIDGE_R:   # the posts
		SuburbArt.box(ci, Rect2(px - 2, ground_y(px) - h, 4, h), RAIL_BLUE)
		px += 48.0
	ci.draw_polyline(rail, INK, 3.0)
	ci.draw_polyline(rail, STEEL, 1.6)
	# A concrete bollard ball at each end, like in the photo.
	for bx in [BRIDGE_L - 4.0, BRIDGE_R + 6.0]:
		ci.draw_circle(Vector2(bx, GROUND_Y - 6), 6.5, INK)
		ci.draw_circle(Vector2(bx, GROUND_Y - 6), 5.5, Color("b8b4ac"))
		ci.draw_circle(Vector2(bx - 2, GROUND_Y - 8), 2.0, Color("d8d4cc"))


# --- The street side ----------------------------------------------------------------

## The row of klikos out on the kerb (mostly green, some grey), the street sign and a black bollard.
func _draw_street_side(ci) -> void:
	var x := KLIKO_ROW.x
	var k := 0
	while x <= KLIKO_ROW.y:
		var col := KLIKO_GREEN if k % 3 != 1 else KLIKO_GREY
		var body := PackedVector2Array([Vector2(x - 7, GROUND_Y - 2), Vector2(x + 7, GROUND_Y - 2),
				Vector2(x + 8, GROUND_Y - 25), Vector2(x - 8, GROUND_Y - 25)])
		SuburbArt.poly(ci, body, col)
		ci.draw_rect(Rect2(x - 7, GROUND_Y - 24, 2, 20), col.lightened(0.15))
		SuburbArt.box(ci, Rect2(x - 9, GROUND_Y - 28, 18, 4), col.darkened(0.2))
		ci.draw_rect(Rect2(x - 2, GROUND_Y - 18, 4, 3), Color("f0f0ea"))
		ci.draw_circle(Vector2(x + 5, GROUND_Y - 3), 3.0, INK)
		x += 17.0
		k += 1
	# The street sign: a white name plate with a blue rim.
	var sx := -104.0
	SuburbArt.box(ci, Rect2(sx - 1, GROUND_Y - 44, 3, 44), Color("8a8f99"))
	var plate := Rect2(sx - 22, GROUND_Y - 56, 46, 13)
	SuburbArt.box(ci, plate, Color("f4f6fa"))
	SuburbArt.frame(ci, plate.grow(-1), Color("2a4a9a"))
	# The black bollard with its red band, by the drive.
	SuburbArt.box(ci, Rect2(414, GROUND_Y - 22, 5, 22), Color("1e1e22"))
	ci.draw_rect(Rect2(414, GROUND_Y - 19, 5, 2), Color("c8302a"))


## The young maple in front of the house, with a branch to stand on.
func _draw_tree(ci) -> void:
	SuburbArt.trunk(ci, Vector2(TREE_X, GROUND_Y), 98, 7)
	ci.draw_line(Vector2(TREE_X, 50), Vector2(TREE_X - 30, 20), SuburbArt.BARK, 3.0)
	ci.draw_line(Vector2(TREE_X, 40), Vector2(TREE_X + 22, 6), SuburbArt.BARK, 3.0)
	SuburbArt.canopy(ci, Vector2(TREE_X - 6, -4), 44, LEAF, 12)
	SuburbArt.canopy(ci, Vector2(TREE_X + 18, 12), 26, LEAF.lightened(0.05), 13)


# --- The house -----------------------------------------------------------------------

## The corner house from the photos: red brick with a darker band, white window frames, the big corner window
## upstairs, the white bay window downstairs (its awning is a platform: _paint_awning), the dark front door with a
## climbing rose and a lantern, the white downpipe, and the dark tiled hip roof with its skylight.
func _draw_house(ci) -> void:
	var wall := Rect2(HOUSE_L, EAVE, HOUSE_R - HOUSE_L, GROUND_Y - EAVE)
	ci.draw_rect(wall, BRICK)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var row := 0
	var y := EAVE + 2.0
	while y < GROUND_Y:   # brick courses and staggered joints
		ci.draw_rect(Rect2(wall.position.x, y, wall.size.x, 1), BRICK_DARK)
		var jx := wall.position.x + (4.0 if row % 2 else 0.0)
		while jx < wall.end.x:
			ci.draw_rect(Rect2(jx, y - 2, 1, 2), BRICK_DARK.lightened(0.05))
			jx += 8.0
		y += 3.0
		row += 1
	for i in 40:   # a few lighter and darker bricks
		var p := Vector2(rng.randf_range(wall.position.x, wall.end.x - 4), EAVE + 3 + rng.randi_range(0, 33) * 3).floor()
		ci.draw_rect(Rect2(p, Vector2(4, 2)), BRICK_LIGHT if i % 2 else BRICK_DARK)
	ci.draw_rect(Rect2(wall.position.x, 50, wall.size.x, 3), BRICK_DARK.darkened(0.1))   # the soldier course
	ci.draw_rect(Rect2(wall.position.x, GROUND_Y - 8, wall.size.x, 8), BRICK_DARK)      # the plinth
	SuburbArt.frame(ci, wall, SuburbArt.OUTLINE)
	SuburbArt.shade_wall(ci, wall, -1.0, 0.8)
	# Upstairs: a window on the left, the big corner window, a small one over the door, one on the right.
	_white_window(ci, Rect2(146, 16, 30, 26), 1)
	_white_window(ci, Rect2(196, 14, 64, 30), 3)
	_white_window(ci, Rect2(282, 18, 22, 22), 1)
	_white_window(ci, Rect2(330, 16, 52, 26), 2)
	# Downstairs on the right of the door: a wide window with vertical blinds.
	_white_window(ci, Rect2(322, 64, 64, 34), 3)
	# The bay window: white frames, net curtains and the green vertical blinds of the photo.
	SuburbArt.box(ci, BAY, TRIM)
	for k in 4:
		var pane := Rect2(BAY.position.x + 4 + k * 25.5, BAY.position.y + 4, 22, BAY.size.y - 12)
		ci.draw_rect(pane, SuburbArt.GLASS)
		ci.draw_rect(Rect2(pane.position, Vector2(pane.size.x, 8)), SuburbArt.GLASS.lightened(0.25))
		for b in 5:   # the blinds
			ci.draw_rect(Rect2(pane.position.x + 1 + b * 4.4, pane.position.y + 2, 2, pane.size.y - 2), Color(0.75, 0.88, 0.82, 0.55))
	ci.draw_rect(Rect2(BAY.position.x - 2, BAY.end.y - 8, BAY.size.x + 4, 8), BRICK_DARK)   # its brick base
	# The front door: dark, in a white frame, with a little window, a lantern and the climbing rose.
	var door := Rect2(DOOR_X, 68, 18, 42)
	SuburbArt.box(ci, door.grow(2), TRIM)
	SuburbArt.box(ci, door, Color("23302c"))
	ci.draw_rect(Rect2(door.position.x + 5, door.position.y + 5, 8, 12), SuburbArt.GLASS.darkened(0.2))
	ci.draw_rect(Rect2(door.end.x - 5, door.position.y + 22, 2, 2), Color("d8c870"))   # the handle
	SuburbArt.box(ci, Rect2(door.end.x + 5, 74, 5, 8), Color("2a2a2a"))   # the lantern
	ci.draw_rect(Rect2(door.end.x + 6, 76, 3, 4), Color("f8e8a0"))
	for i in 26:   # the rose climbing the wall beside the door
		var p := Vector2(DOOR_X - 8 + rng.randf_range(-4, 4), GROUND_Y - i * 2.6)
		ci.draw_circle(p, 2.6, Color("3a6a2a"))
		if i % 4 == 1:
			ci.draw_circle(p + Vector2(1, 0), 1.3, Color("e85a7a"))
	# The white downpipe from the gutter.
	ci.draw_rect(Rect2(272, EAVE, 3, GROUND_Y - EAVE - 8), TRIM)
	ci.draw_rect(Rect2(274, EAVE, 1, GROUND_Y - EAVE - 8), TRIM.darkened(0.2))
	# The hip roof: one slope seen from the front, rows of dark tiles, the skylight on the left.
	var roof := PackedVector2Array([Vector2(HOUSE_L - 12, EAVE), Vector2(RIDGE.position.x, RIDGE.position.y),
			Vector2(RIDGE.end.x, RIDGE.position.y), Vector2(HOUSE_R + 12, EAVE)])
	SuburbArt.poly(ci, roof, ROOF)
	var ry := EAVE - 3.0
	while ry > RIDGE.position.y + 1:
		var k := (EAVE - ry) / (EAVE - RIDGE.position.y)
		var xl := lerpf(HOUSE_L - 12, RIDGE.position.x, k)
		var xr := lerpf(HOUSE_R + 12, RIDGE.end.x, k)
		ci.draw_rect(Rect2(xl + 1, ry, xr - xl - 2, 1), ROOF_DARK)
		var tx := xl + 7.0 + fmod(ry * 1.7, 5.0)   # (a joint reaches up to where the roof is narrower)
		while tx < xr - 7:   # the tile joints
			ci.draw_rect(Rect2(tx, ry - 3, 1, 3), ROOF_DARK)
			tx += 6.0
		ry -= 4.0
	var moss := RandomNumberGenerator.new()
	moss.seed = 9
	for i in 60:   # weathered tiles: some paler, some mossy
		var line := moss.randi_range(1, 13)
		var k := (3.0 + line * 4.0) / (EAVE - RIDGE.position.y)
		var tile_x := lerpf(lerpf(HOUSE_L, RIDGE.position.x, k), lerpf(HOUSE_R, RIDGE.end.x, k), moss.randf_range(0.03, 0.95))
		ci.draw_rect(Rect2(roundf(tile_x), EAVE - 2 - line * 4, 5, 3), Color(0.7, 0.68, 0.8, 0.2) if i % 3 else Color(0.42, 0.58, 0.3, 0.35))
	SuburbArt.shade_roof(ci, PackedVector2Array([roof[1], roof[2], roof[3], roof[0]]), 1.3)
	ci.draw_line(Vector2(HOUSE_L - 12, EAVE), Vector2(RIDGE.position.x, RIDGE.position.y), Color("55535a"), 2.0)
	ci.draw_line(Vector2(HOUSE_R + 12, EAVE), Vector2(RIDGE.end.x, RIDGE.position.y), Color("55535a"), 2.0)
	# The white fascia and gutter along the eave.
	SuburbArt.box(ci, Rect2(HOUSE_L - 14, EAVE - 1, HOUSE_R - HOUSE_L + 28, 5), TRIM)


func _white_window(ci, r: Rect2, panes: int) -> void:
	SuburbArt.box(ci, r.grow(2), TRIM)
	var w := (r.size.x - (panes - 1) * 2.0) / panes
	for k in panes:
		var pane := Rect2(r.position.x + k * (w + 2.0), r.position.y, w, r.size.y)
		ci.draw_rect(pane, SuburbArt.GLASS)
		ci.draw_rect(Rect2(pane.position, Vector2(pane.size.x, floorf(pane.size.y * 0.35))), SuburbArt.GLASS.lightened(0.25))
		ci.draw_rect(Rect2(pane.position + Vector2(2, 1), Vector2(1, pane.size.y * 0.3)), Color(1, 1, 1, 0.5))
		for b in int(pane.size.x / 5.0):   # net curtains / blinds
			ci.draw_rect(Rect2(pane.position.x + 1 + b * 5, pane.position.y + pane.size.y * 0.35, 2, pane.size.y * 0.65 - 1),
					Color(0.8, 0.9, 0.86, 0.4))
	ci.draw_rect(Rect2(r.position.x - 3, r.end.y + 2, r.size.x + 6, 2), TRIM.darkened(0.12))   # the sill


## The garage on the right, set back: brick with a dark up-and-over door and a flat roof (a platform).
func _draw_garage(ci) -> void:
	var g := GARAGE
	ci.draw_rect(g, BRICK.darkened(0.08))
	var y := g.position.y + 2.0
	while y < g.end.y:
		ci.draw_rect(Rect2(g.position.x, y, g.size.x, 1), BRICK_DARK)
		y += 3.0
	SuburbArt.shade_wall(ci, g, -1.0, 1.1)
	var door := Rect2(g.position.x + 14, g.position.y + 12, g.size.x - 22, g.size.y - 12)
	SuburbArt.box(ci, door.grow(2), TRIM)
	ci.draw_rect(door, Color("2a2e34"))
	var dy := door.position.y + 4.0
	while dy < door.end.y:
		ci.draw_rect(Rect2(door.position.x, dy, door.size.x, 1), Color("3a3e46"))
		dy += 5.0
	SuburbArt.gradient(ci, Rect2(door.position, Vector2(door.size.x, 14)), [[0.0, Color(0, 0, 0.05, 0.6)], [1.0, Color(0, 0, 0.05, 0.0)]])
	SuburbArt.frame(ci, g, SuburbArt.OUTLINE)


## The front garden along the house: round clipped shrubs, the variegated standard ball on its stem, and the yellow
## hypericum by the drive.
func _draw_front_garden(ci) -> void:
	for b: Vector3 in [Vector3(128, 110, 22), Vector3(250, 110, 18), Vector3(312, 110, 16), Vector3(400, 110, 20)]:
		SuburbArt.bush(ci, Vector2(b.x, b.y), b.z, HEDGE.lightened(0.1))
	# The standard: a ball of white-and-green leaves on a thin stem.
	var sx := 262.0
	ci.draw_line(Vector2(sx, GROUND_Y), Vector2(sx, 84), SuburbArt.BARK, 2.0)
	ci.draw_circle(Vector2(sx, 78), 12, INK)
	ci.draw_circle(Vector2(sx, 78), 11, Color("9ab48a"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 2
	for i in 22:
		var p := Vector2(sx, 78) + Vector2(rng.randf_range(-8, 8), rng.randf_range(-8, 8))
		ci.draw_rect(Rect2(p.floor(), Vector2(2, 1)), Color("e8eed8") if i % 2 else Color("6a8a5a"))
	# The yellow hypericum.
	SuburbArt.bush(ci, Vector2(520, GROUND_Y), 18, Color("4a7a32"))
	for i in 10:
		ci.draw_circle(Vector2(512 + rng.randf_range(0, 16), GROUND_Y - rng.randf_range(3, 10)), 1.2, Color("f2d22a"))


# --- Platforms ----------------------------------------------------------------------

## The floor: the bridge's grey concrete pavers over its side beam (the canal running on under it), then the
## herringbone klinkers of the street and the reddish drive.
func _paint_ground(ci, top: PackedVector2Array) -> void:
	SuburbArt.soil(ci, Rect2(BRIDGE_R, GROUND_Y + 6, 524 - BRIDGE_R, BOTTOM - GROUND_Y - 6), 4, Color("6e5a48"))
	# Under the bridge: its concrete side beam, then the dark canal under the arch between the abutments.
	var under := PackedVector2Array()
	for p in top:
		if p.x <= BRIDGE_R:
			under.append(p)
	for i in range(under.size() - 1, -1, -1):
		under.append(Vector2(under[i].x, BOTTOM))
	ci.draw_colored_polygon(under, WATER_DEEP)
	ci.draw_rect(Rect2(BRIDGE_L + 14, WATER.position.y, BRIDGE_R - BRIDGE_L - 28, WATER.size.y), WATER_COL.darkened(0.2))
	for p: float in [BRIDGE_L, BRIDGE_R - 16]:   # the abutments
		ci.draw_rect(Rect2(p, GROUND_Y - 4, 16, BOTTOM - GROUND_Y + 4), Color("a8a49c"))
		ci.draw_rect(Rect2(p + (15.0 if p > BRIDGE_L else 0.0), GROUND_Y - 4, 1, BOTTOM - GROUND_Y + 4), SuburbArt.OUTLINE)
	var deck_pts := top.slice(0, 13)   # (the arch's points: see _add_ground)
	var beam := PackedVector2Array(deck_pts)
	for i in range(beam.size() - 1, -1, -1):
		beam.append(beam[i] + Vector2(0, 12))
	ci.draw_colored_polygon(beam, Color("b8b4ac"))
	var beam_low := PackedVector2Array()
	for p in deck_pts:
		beam_low.append(p + Vector2(0, 12))
	ci.draw_polyline(beam_low, SuburbArt.OUTLINE, 1.0)
	# The bridge deck: pale concrete pavers along the arch.
	for i in deck_pts.size() - 1:
		var a := deck_pts[i]
		var b := deck_pts[i + 1]
		ci.draw_colored_polygon(PackedVector2Array([a, b, b + Vector2(0, 5), a + Vector2(0, 5)]), PAVER)
		var n := int((b.x - a.x) / 5.0)
		for k in n:
			var p := a.lerp(b, (k + 0.5) / n)
			ci.draw_rect(Rect2(p.floor() + Vector2(0, 1), Vector2(1, 3)), PAVER.darkened(0.18))
	ci.draw_polyline(deck_pts, Color("d8d4cc"), 1.0)
	# The street: herringbone klinkers, grey on the road and reddish on the drive.
	for seg: Array in [[BRIDGE_R, 404.0, KLINKER], [404.0, 524.0, DRIVE]]:
		var a: float = seg[0]
		var b: float = seg[1]
		var col: Color = seg[2]
		ci.draw_rect(Rect2(a, GROUND_Y, b - a, 8), col)
		var x := a
		var k := 0
		while x < b - 3.0:   # the zigzag of the herringbone
			for r in 2:
				var yy := GROUND_Y + 1 + r * 4
				var dx := 2.0 if (k + r) % 2 else 0.0
				ci.draw_line(Vector2(x + dx, yy), Vector2(x + dx + 2, yy + 3), col.darkened(0.25), 1.0)
			x += 4.0
			k += 1
		ci.draw_rect(Rect2(a, GROUND_Y, b - a, 1), col.lightened(0.18))
		ci.draw_rect(Rect2(a, GROUND_Y + 8, b - a, 1), SuburbArt.OUTLINE)
	ci.draw_rect(Rect2(400, GROUND_Y - 1, 4, 9), Color("b4b0aa"))   # the kerb of the drive


func _paint_pond_floor(ci, r: Rect2) -> void:
	ci.draw_rect(r, Color("2a3424"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in 30:
		var p := Vector2(rng.randf_range(r.position.x, r.end.x - 3), rng.randf_range(r.position.y, r.position.y + 6)).floor()
		ci.draw_rect(Rect2(p, Vector2(3, 1)), Color("3a4a2e"))
	for i in 8:   # weeds
		var wx := rng.randf_range(r.position.x + 4, r.end.x - 4)
		ci.draw_line(Vector2(wx, r.position.y), Vector2(wx + rng.randf_range(-3, 3), r.position.y - rng.randf_range(8, 18)),
				Color("2a4a2a"), 1.0)


## The wooden jetty: grey weathered planks on posts standing in the water.
func _paint_jetty(ci, r: Rect2) -> void:
	for x in [r.position.x + 10, r.end.x - 6]:
		SuburbArt.box(ci, Rect2(x, r.end.y, 5, WATER.end.y - r.end.y), WOOD_DARK)
	SuburbArt.box(ci, r, WOOD)
	var x0 := r.position.x
	while x0 < r.end.x:
		ci.draw_rect(Rect2(x0, r.position.y, 1, r.size.y), WOOD_DARK)
		x0 += 7.0
	ci.draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 1), WOOD.lightened(0.2))


func _paint_willow_branch(ci, r: Rect2) -> void:
	ci.draw_line(Vector2(r.end.x + 20, r.position.y + 10), Vector2(r.position.x, r.position.y + 2), INK, 6.0)
	ci.draw_line(Vector2(r.end.x + 20, r.position.y + 10), Vector2(r.position.x, r.position.y + 2), SuburbArt.BARK, 4.0)
	for k in 8:   # fronds hanging from it
		var fx := r.position.x + 4 + k * 8.0
		var sway := sin(_t * 1.2 + k) * 1.5
		ci.draw_line(Vector2(fx, r.position.y + 4), Vector2(fx + sway, r.position.y + 22 + (k * 5) % 10), WILLOW_LIT, 1.0)


func _paint_tree_branch(ci, r: Rect2) -> void:
	ci.draw_line(Vector2(r.end.x, r.position.y + 3), Vector2(r.position.x, r.position.y + 1), INK, 5.0)
	ci.draw_line(Vector2(r.end.x, r.position.y + 3), Vector2(r.position.x, r.position.y + 1), SuburbArt.BARK, 3.0)
	SuburbArt.canopy(ci, Vector2(r.position.x + 4, r.position.y - 4), 10, LEAF, 4)


func _paint_gutter(ci, r: Rect2) -> void:
	SuburbArt.box(ci, Rect2(r.position.x, r.position.y + 1, r.size.x, 4), TRIM)
	ci.draw_rect(Rect2(r.position.x + 1, r.position.y + 1, r.size.x - 2, 1), Color.WHITE)


func _paint_skylight(ci, r: Rect2) -> void:
	var glass := Rect2(r.position.x + 3, r.position.y - 9, r.size.x - 6, 10)
	SuburbArt.box(ci, glass.grow(1), Color("5a5a62"))
	ci.draw_rect(glass, SuburbArt.GLASS.lightened(0.15))
	ci.draw_line(glass.position + Vector2(3, 8), glass.position + Vector2(10, 1), Color(1, 1, 1, 0.5), 1.0)
	SuburbArt.box(ci, r, Color("6a6a72"))
	ci.draw_rect(Rect2(r.position.x + 2, r.end.y, r.size.x - 4, 3), Color(0.03, 0.02, 0.1, 0.45))   # its shadow on the tiles


func _paint_ridge(ci, r: Rect2) -> void:
	SuburbArt.box(ci, r, ROOF_DARK)
	var x := r.position.x + 2
	while x < r.end.x - 2:
		ci.draw_rect(Rect2(x, r.position.y + 1, 6, 1), Color("55535a"))
		x += 8.0
	ci.draw_line(Vector2(r.get_center().x + 30, r.position.y), Vector2(r.get_center().x + 30, r.position.y - 6), INK, 1.0)   # a little vent


func _paint_garage_roof(ci, r: Rect2) -> void:
	SuburbArt.box(ci, r, Color("4a4a50"))
	ci.draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 1), Color("8a8a90"))


## The cream-and-beige striped awning over the bay window. It's bouncy: it sags when someone lands on it.
func _paint_awning(ci) -> void:
	var r := AWNING
	var dip := _awning_dip
	var stripes := 12
	var w := r.size.x / stripes
	for k in stripes:
		var x := r.position.x + k * w
		var sag := sin(PI * (k + 0.5) / stripes) * dip
		var pts := PackedVector2Array([Vector2(x, r.position.y + sag), Vector2(x + w, r.position.y + sag),
				Vector2(x + w + 1, r.end.y + 3 + sag), Vector2(x + 1, r.end.y + 3 + sag)])
		ci.draw_colored_polygon(pts, Color("ece4cc") if k % 2 else Color("b8a888"))
	ci.draw_line(Vector2(r.position.x, r.position.y), Vector2(r.end.x, r.position.y), SuburbArt.OUTLINE, 1.0)
	# The scalloped valance.
	for k in stripes:
		var c := Vector2(r.position.x + (k + 0.5) * w + 1, r.end.y + 3 + sin(PI * (k + 0.5) / stripes) * dip)
		ci.draw_circle(c, w * 0.5, Color("ece4cc") if k % 2 else Color("b8a888"))
	# The folding arms down to the wall.
	ci.draw_line(Vector2(r.position.x + 2, r.end.y), Vector2(BAY.position.x + 4, BAY.position.y + 8), Color("8a8a90"), 1.0)
	ci.draw_line(Vector2(r.end.x - 2, r.end.y), Vector2(BAY.end.x - 4, BAY.position.y + 8), Color("8a8a90"), 1.0)


## The pond water in front of the fighters, so whoever falls in looks submerged. A rippling green surface.
func _paint_water(ci) -> void:
	var r := WATER
	var surface := PackedVector2Array()
	var steps := 30
	for i in steps + 1:
		var x := r.position.x + r.size.x * i / steps
		surface.append(Vector2(x, r.position.y + sin(_t * 2.4 + x * 0.15) * 1.0))
	var body := surface.duplicate()
	body.append(Vector2(r.end.x, r.end.y))
	body.append(Vector2(r.position.x, r.end.y))
	ci.draw_colored_polygon(body, Color(WATER_COL, 0.62))
	for k in 6:   # duckweed specks drifting on the surface
		var cx := r.position.x + 6 + fmod(k * 37.0 + _t * 3.0, r.size.x - 12)
		ci.draw_rect(Rect2(cx, r.position.y + 1, 3, 1), Color(0.55, 0.75, 0.3, 0.6))
	ci.draw_polyline(surface, Color(0.8, 0.9, 0.85, 0.85), 1.2)
	ci.draw_rect(Rect2(r.position.x, r.end.y - 8, r.size.x, 8), Color(0.05, 0.12, 0.08, 0.35))
