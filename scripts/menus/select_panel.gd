class_name SelectPanel
extends Control
## One player's tall, leaning panel on the character select. It is drawn in two halves with the live fighter in between:
## `back` (the fighter's colours, light rays, a spotlight on the floor) goes on a layer behind the fighters, and the
## panel itself (the P-number, the name plate with the stats, READY!) on top of them, so a name is never hidden.
## Empty: a dark pane with the key to press.

const LEAN := 14.0          # how far the top edge sits to the right of the bottom edge
const FLOOR := 147.0        # where the fighter stands
const PLATE := 155.0        # the top of the name plate
const PIPS := 6
## Bars are scaled against the strongest value in the roster.
const STAT_MAX := {"HP": 120.0, "SPD": 150.0, "POW": 14.0, "JMP": 3.0}

var player_index := 0
var keys := {}                # what this player presses (InputManager.keys_for)
var back: Control
var is_cpu := false
var seat_focus: Array[int] = []  # the players who are at this computer player's or empty panel
var choosing := false         # ... and have activated it: Left/Right changes its fighter
var seat_keys := {}           # what the first of them presses
var team := -1                # 0 or 1 in a 2 vs 2
var team_focus := false       # this player is on the team row: Left/Right switches it
var offer_cpu := false        # somebody could add a computer player here
var available := true
var joined := false:
	set(value):
		if value and not joined:
			_pop = 1.0
		joined = value
var is_ready := false:
	set(value):
		if value and not is_ready:
			_stamp = 1.0
			_pop = 1.0
		is_ready = value
var entry: Dictionary = {}:
	set(value):
		if value != entry and joined:
			_pop = 1.0
		entry = value
var _t := 0.0
var _pop := 0.0
var _stamp := 0.0
var _shake := 0.0
var _bars := {}               # stat -> the value shown, easing toward the real one
var _home := Vector2.ZERO


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	back = Control.new()
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.draw.connect(_draw_back)


func _ready() -> void:
	_home = position
	back.position = position
	back.size = size


func shake() -> void:
	_shake = 0.25


func _process(delta: float) -> void:
	_t += delta
	_pop = maxf(_pop - delta * 4.0, 0.0)
	_stamp = maxf(_stamp - delta * 5.0, 0.0)
	_shake = maxf(_shake - delta, 0.0)
	position.x = _home.x + sin(_shake * 80.0) * 3.0 * _shake / 0.25
	back.position = position
	var stats: FighterStats = entry.get("stats")
	if stats:
		var values := {"HP": stats.max_hp, "SPD": stats.move_speed, "POW": stats.punch_damage, "JMP": float(stats.max_jumps)}
		for key: String in values:
			var target := clampf(values[key] / STAT_MAX[key], 0.0, 1.0)
			_bars[key] = lerpf(_bars.get(key, 0.0), target, 1.0 - exp(-delta * 12.0))
	queue_redraw()
	back.queue_redraw()


## The panel's outline between two heights, `grow` px bigger all round.
func _lean(y0: float, y1: float, grow := 0.0) -> PackedVector2Array:
	var a := LEAN * (1.0 - (y0 - grow) / size.y)
	var b := LEAN * (1.0 - (y1 + grow) / size.y)
	var w := size.x - LEAN
	return PackedVector2Array([Vector2(a - grow, y0 - grow), Vector2(a + w + grow, y0 - grow), Vector2(b + w + grow, y1 + grow),
			Vector2(b - grow, y1 + grow)])


func _draw_back() -> void:
	var player: Color = Game.player_color(player_index)
	var active := joined and (available or is_cpu)
	back.draw_colored_polygon(_shifted(_lean(0, size.y, 3.0), Vector2(3, 5)), Color(0.02, 0.02, 0.08, 0.45))
	back.draw_colored_polygon(_lean(0, size.y, 3.0), MenuArt.INK)
	var edge := player.darkened(0.45)
	if active:
		edge = MenuArt.GOLD if is_ready else player
	if seat_focus:
		edge = Game.player_color(seat_focus[0]).lerp(Color.WHITE, 0.35 + 0.3 * sin(_t * 6.0))
		back.draw_colored_polygon(_lean(0, size.y, 4.5), MenuArt.INK)
		back.draw_colored_polygon(_lean(0, size.y, 3.0), edge)
	back.draw_colored_polygon(_lean(0, size.y, 1.6), edge)
	if not active:
		var top := Color(player.darkened(0.72), 1.0)
		var low := Color(0.04, 0.05, 0.11)
		back.draw_polygon(_lean(0, size.y), PackedColorArray([top, top, low, low]))
		return
	var col: Color = FighterPortrait.LOOKS.get(entry.get("id", "kai"), FighterPortrait.LOOKS.kai)[0]
	var hi := col.lightened(0.12)
	var lo := col.darkened(0.72)
	back.draw_polygon(_lean(0, size.y), PackedColorArray([hi, col, lo, lo]))
	# Rays turning behind the fighter, clipped to the panel.
	var c := Vector2(size.x * 0.5, 84)
	var pane := _lean(0, size.y)
	for i in 10:
		var a := i * TAU / 10.0 + _t * 0.18
		var ray := PackedVector2Array([c, c + Vector2.from_angle(a) * 260.0, c + Vector2.from_angle(a + 0.3) * 260.0])
		for piece in Geometry2D.intersect_polygons(ray, pane):
			back.draw_colored_polygon(piece, Color(1, 1, 1, 0.09))
	SuburbArt.soft(back, c, Vector2(66, 84), Color(1.0, 0.97, 0.85, 0.5 + 0.35 * _pop))
	# The floor: a dark step with a pool of light on it.
	var floor_pts := _lean(FLOOR - 9.0, size.y)
	back.draw_polygon(floor_pts, PackedColorArray([Color(lo, 0.9), Color(lo, 0.9), Color(0.03, 0.03, 0.08), Color(0.03, 0.03, 0.08)]))
	back.draw_line(floor_pts[0], floor_pts[1], Color(1, 1, 1, 0.28), 1.0)
	SuburbArt.soft(back, Vector2(size.x * 0.5, FLOOR - 1.0), Vector2(56, 9), Color(col.lightened(0.55), 0.75))
	SuburbArt.soft(back, Vector2(size.x * 0.5, FLOOR), Vector2(30, 5), Color(0.02, 0.02, 0.1, 0.7))
	if is_ready:   # sparks of gold drifting up behind a locked-in fighter
		var rng := RandomNumberGenerator.new()
		rng.seed = player_index + 5
		for i in 14:
			var rise := fposmod(rng.randf() * 130.0 + _t * rng.randf_range(14, 32), 130.0)
			var at := Vector2(24.0 + rng.randf() * (size.x - 48.0) + sin(_t * 2.0 + i) * 3.0, FLOOR - rise)
			SuburbArt.soft(back, at, Vector2.ONE * rng.randf_range(2.0, 4.0), Color(MenuArt.GOLD_LIGHT, 1.0 - rise / 130.0))


func _draw() -> void:
	var player: Color = Game.player_color(player_index)
	var heading := SuburbArt.heading_font()
	if team >= 0:
		var team_name: String = Game.TEAM_NAMES[team].to_upper()
		if team_focus:
			var bar := Rect2(LEAN + 44.0, 1.0, size.x - LEAN - 50.0, 16.0)
			MenuArt.panel(self, bar, Color.WHITE.lerp(MenuArt.GOLD, 0.5 + 0.5 * sin(_t * 6.0)), player.darkened(0.55), 1.0)
			team_name = "<  %s  >" % team_name
		_text(heading, Vector2(LEAN + 42.0, 13), team_name, size.x - LEAN - 46.0, 11,
				Game.side_color(team).lightened(0.4), 4)
	if not joined or not (available or is_cpu):
		_draw_empty(player, heading)
		_draw_seat_choice(heading)
		return
	if team >= 0 and not is_ready and not is_cpu:
		_text(heading, Vector2(LEAN + 42.0, 24), "%s: SWITCH" % String(keys.sides).to_upper() if team_focus else "%s: SWITCH TEAM" % String(keys.up).to_upper(), size.x - LEAN - 46.0, 7, Color(1, 1, 1, 0.85), 3)
	# The name plate over the fighter's feet.
	var plate := _lean(PLATE, size.y)
	var night := Color(0.05, 0.06, 0.14, 0.97)
	draw_polygon(plate, PackedColorArray([Color(player.darkened(0.45), 0.97), night, night, Color(player.darkened(0.7), 0.97)]))
	draw_line(plate[0], plate[1], MenuArt.GOLD if is_ready else player.lightened(0.25), 1.5)
	var stats: FighterStats = entry.get("stats")
	var fighter_name: String = (stats.display_name if stats else String(entry.get("name", "???"))).to_upper()
	var fs := 20
	while fs > 12 and heading.get_string_size(fighter_name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > size.x - 40.0:
		fs -= 1
	draw_set_transform(Vector2(size.x * 0.5 - 1.0, PLATE + 5.0), 0.0, Vector2.ONE * (1.0 + 0.14 * sin(_pop * PI)))
	_text(heading, Vector2(-size.x * 0.5, 7), fighter_name, size.x, fs, MenuArt.GOLD, 7)
	draw_set_transform(Vector2.ZERO)
	var special: String = entry.get("special", "")
	_text(heading, Vector2(0, PLATE + 23.0), "%s  ~  %s" % [entry.get("role", ""), special], size.x - 4.0, 8, Color("bfe3ff"), 3)
	var x := 12.0
	for key: String in _bars:
		_draw_stat(heading, Vector2(x, PLATE + 28.0), key, _bars[key], player)
		x += 31.0
	# The player's flag in the top corner.
	var tag := "CPU" if is_cpu else "P%d" % (player_index + 1)
	var flag := PackedVector2Array([Vector2(LEAN - 1, 0), Vector2(LEAN + 39, 0), Vector2(LEAN + 32, 17), Vector2(LEAN - 2.2, 17)])
	draw_colored_polygon(_shifted(flag, Vector2(1, 2)), Color(MenuArt.INK, 0.8))
	draw_colored_polygon(flag, player)
	draw_line(flag[0] + Vector2(0, 0.5), flag[1] + Vector2(0, 0.5), Color(1, 1, 1, 0.5), 1.0)
	_text(heading, Vector2(LEAN - 1, 13), tag, 35.0, 12 if not is_cpu else 11, Color.WHITE, 4)
	_draw_seat_choice(heading)
	if is_ready:
		_draw_ready(heading)
	elif not is_cpu and not team_focus:
		MenuArt.key_hints(self, size.x * 0.5 + 4.0, 41.0 if team >= 0 else 34.0, [[keys.punch, "I'M READY!"]], 10)


## Along the top of a computer player's or empty panel: what somebody who is at it can do.
func _draw_seat_choice(font: Font) -> void:
	if seat_focus:
		var chooser: Color = Game.player_color(seat_focus[0])
		var bar := Rect2(LEAN + 4.0, 20.0, size.x - LEAN * 2.0 - 8.0, 18.0)
		MenuArt.panel(self, bar, Color.WHITE.lerp(MenuArt.GOLD, 0.5 + 0.5 * sin(_t * 6.0)), chooser.darkened(0.55), 1.0)
		if choosing:
			_text(font, Vector2(bar.position.x, 33), "<  PICK FIGHTER  >", bar.size.x, 11, Color.WHITE, 4)
		else:
			MenuArt.key_hints(self, bar.get_center().x, 32.5, [[seat_keys.punch, "Fighter"], [seat_keys.pickup, "Remove"]] if joined
					else [[seat_keys.punch, "Add a CPU"]], 9, 8.0)


func _draw_stat(font: Font, at: Vector2, key: String, value: float, player: Color) -> void:
	_text(font, at + Vector2(0, 5), key, 27.0, 6, Color(1, 1, 1, 0.85), 2)
	var filled := value * PIPS
	for i in PIPS:
		var pip := Rect2(at.x + i * 4.6, at.y + 7.0, 3.8, 3.4)
		draw_rect(pip, Color(1, 1, 1, 0.14))
		var part := clampf(filled - i, 0.0, 1.0)
		if part > 0.05:
			draw_rect(Rect2(pip.position, Vector2(pip.size.x * part, pip.size.y)), player.lightened(0.2 + 0.05 * i))
			draw_rect(Rect2(pip.position, Vector2(pip.size.x * part, 1)), Color(1, 1, 1, 0.45))


## The READY! ribbon that slams in across the fighter's shins (the face stays clear).
func _draw_ready(font: Font) -> void:
	var k := _stamp
	draw_set_transform(Vector2(size.x * 0.5, PLATE - 16.0), -0.07, Vector2.ONE * (1.0 + 1.3 * k * k))
	var a := 1.0 - k
	var half := size.x * 0.5 - 8.0
	draw_colored_polygon(PackedVector2Array([Vector2(-half - 1, -11), Vector2(half + 5, -11), Vector2(half + 1, 11), Vector2(-half - 5, 11)]),
			Color(MenuArt.INK, a))
	draw_polygon(PackedVector2Array([Vector2(-half + 1, -9), Vector2(half + 3, -9), Vector2(half, 9), Vector2(-half - 2, 9)]),
			PackedColorArray([Color(1.0, 0.86, 0.36, a), Color(1.0, 0.86, 0.36, a), Color(0.9, 0.56, 0.12, a), Color(0.9, 0.56, 0.12, a)]))
	var sweep := fmod(_t * 0.6 + player_index * 0.2, 1.8) * half * 2.0 - half
	if sweep < half - 12.0:
		draw_colored_polygon(PackedVector2Array([Vector2(sweep + 3, -9), Vector2(sweep + 11, -9), Vector2(sweep + 8, 9), Vector2(sweep, 9)]),
				Color(1, 1, 1, 0.45 * a))
	draw_string_outline(font, Vector2(-half, 6.5), "READY!", HORIZONTAL_ALIGNMENT_CENTER, half * 2.0, 18, 5, Color(MenuArt.INK, a))
	draw_string(font, Vector2(-half, 6.5), "READY!", HORIZONTAL_ALIGNMENT_CENTER, half * 2.0, 18, Color(1, 1, 1, a))
	draw_set_transform(Vector2.ZERO)


func _draw_empty(player: Color, font: Font) -> void:
	var on := available or offer_cpu
	var pulse := 0.5 + 0.5 * sin(_t * 4.0 + player_index)
	var big := "P%d" % (player_index + 1)
	draw_string(font, Vector2(0, 92), big, HORIZONTAL_ALIGNMENT_CENTER, size.x, 76, Color(player, 0.24 if on else 0.12))
	if available:
		_text(font, Vector2(0, 108), "PRESS", size.x, 11, Color.WHITE, 4)
		var bounce := -absf(sin(_t * 3.6 + player_index * 0.8)) * 4.0
		_key(font, Vector2(size.x * 0.5, 128.0 + bounce), String(keys.punch), player.lerp(Color.WHITE, 0.15 * pulse), 13.0, 16)
		_text(font, Vector2(0, 160), "TO JOIN", size.x, 14, MenuArt.GOLD.lerp(Color.WHITE, pulse * 0.4), 5)
		if player_index < 2:
			_text(font, Vector2(0, 174), "or %s" % ("%s on the keyboard" % InputManager.key_name(player_index, "attack") if InputManager.using_pad(player_index) else "A on a gamepad"), size.x, 8, Color(1, 1, 1, 0.65), 3)
	if offer_cpu:
		var y := 190.0 if available else 122.0
		_text(font, Vector2(0, y), "OR UP: ADD A CPU" if available else "UP: ADD A CPU", size.x, 9 if available else 11, player.lightened(0.35 + 0.35 * pulse), 4)
	elif not available:
		_draw_pad(Vector2(size.x * 0.5, 120))
		_text(font, Vector2(0, 150), "PLUG IN A GAMEPAD", size.x, 9, Color(1, 1, 1, 0.6), 3)


## A gamepad: one solid silhouette (an ink outline first, then the body), a D-pad, four buttons and two sticks.
func _draw_pad(c: Vector2) -> void:
	var body := Color("8d93a6")
	var ink := Color("0b0d18")
	for layer: Array in [[1.6, ink], [0.0, body]]:
		var grow: float = layer[0]
		var col: Color = layer[1]
		for side: float in [-1.0, 1.0]:
			draw_circle(c + Vector2(side * 13.0, -1.0), 8.5 + grow, col)
			# The grip, tapering down and out.
			draw_colored_polygon(PackedVector2Array([c + Vector2(side * (21.5 + grow), -1.0), c + Vector2(side * (23.5 + grow), 10.0),
					c + Vector2(side * (15.0 - grow), 10.0), c + Vector2(side * (7.0 - grow), 5.0), c + Vector2(side * 7.0, -1.0)]), col)
			draw_circle(c + Vector2(side * 19.2, 10.0), 4.3 + grow, col)
		draw_rect(Rect2(c + Vector2(-13.0, -9.5 - grow), Vector2(26.0, 15.5 + grow * 2.0)), col)
	draw_rect(Rect2(c + Vector2(-13.0, -9.5), Vector2(26.0, 1.0)), body.lightened(0.35))
	draw_rect(Rect2(c + Vector2(-17.0, -3.0), Vector2(8.0, 2.6)), ink)
	draw_rect(Rect2(c + Vector2(-14.3, -5.7), Vector2(2.6, 8.0)), ink)
	for at: Vector2 in [Vector2(0, -3.2), Vector2(3.2, 0), Vector2(0, 3.2), Vector2(-3.2, 0)]:
		draw_circle(c + Vector2(13.0, -1.7) + at, 1.4, ink)
	for side: float in [-1.0, 1.0]:
		draw_circle(c + Vector2(side * 5.5, 2.5), 2.8, ink)
		draw_circle(c + Vector2(side * 5.5, 2.2), 1.6, body.darkened(0.3))


## A big keyboard key / gamepad button centred on `at`.
func _key(font: Font, at: Vector2, text: String, col: Color, half: float, fs: int) -> void:
	var r := Rect2(at - Vector2(half, 11), Vector2(half * 2.0, 22))
	MenuArt.panel(self, Rect2(r.position + Vector2(0, 4), r.size), MenuArt.INK, col.darkened(0.5), 1.0)
	MenuArt.panel(self, r, MenuArt.INK, col, 1.0)
	_text(font, Vector2(r.position.x, r.position.y + 11.0 + fs * 0.36), text, r.size.x, fs, Color.WHITE, 4)


func _text(font: Font, at: Vector2, text: String, width: float, fs: int, col: Color, outline: int) -> void:
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, width, fs, outline, MenuArt.INK)
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, width, fs, col)


static func _shifted(pts: PackedVector2Array, by: Vector2) -> PackedVector2Array:
	var moved := PackedVector2Array()
	for p in pts:
		moved.append(p + by)
	return moved
