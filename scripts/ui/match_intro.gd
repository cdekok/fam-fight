class_name MatchIntro
extends Control
## The splash before a match: a slanted panel per fighter slams in with their portrait, name and special, then the
## stage's name; everything flies apart to show the arena. Any button skips it. Emits `finished` and frees itself.

signal finished

const VIEW := Vector2(640, 360)
const IN := 0.28
const STAGGER := 0.14
const HOLD := 1.5
const OUT := 0.3
const SLANT := 26.0

var picks: Dictionary = {}     # player index -> FighterStats
var bots: Array = []
var stage_name := ""
var _players: Array = []
var _portraits: Array[FighterPortrait] = []
var _t := 0.0
var _slammed := 0
var _done := false
var _front: Control                # the name plates, over the portraits
var _centers: Array[Vector2] = []  # of the panels on screen, and how far each is from its place
var _plates: Array[float] = []


func _ready() -> void:
	size = VIEW
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_players = Game.seat_order().filter(func(p: int) -> bool: return picks.has(p))
	for p: int in _players:
		var portrait := FighterPortrait.new()
		portrait.fighter_id = _id(picks[p])
		portrait.bare = true
		portrait.size = Vector2(150, 130)
		portrait.visible = false
		add_child(portrait)
		_portraits.append(portrait)
	# The portraits are children, so they cover anything this node draws itself: the names need a node after them.
	_front = Control.new()
	_front.size = VIEW
	_front.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_front.draw.connect(_draw_front)
	add_child(_front)


static func _id(stats: FighterStats) -> String:
	return stats.id if stats.id != "" else stats.display_name.to_lower()


func _process(delta: float) -> void:
	_t += minf(delta, 0.05)
	var n := _players.size()
	while _slammed < n and _t > _slammed * STAGGER + IN * 0.6:
		Audio.play("punch_heavy", -4.0, 0.9 + _slammed * 0.08)
		_slammed += 1
	var close := n * STAGGER + IN + HOLD
	if _t > 0.35 and _t < close and _skip_pressed():
		_t = close
	if _t >= close + OUT and not _done:
		_done = true
		finished.emit()
		queue_free()
		return
	queue_redraw()
	_front.queue_redraw()


func _skip_pressed() -> bool:
	if Input.is_action_just_pressed("ui_accept"):
		return true
	for p in InputManager.MAX_PLAYERS:
		if Input.is_action_just_pressed(InputManager.action_for(p, "attack")):
			return true
	return false


func _draw() -> void:
	var n := _players.size()
	var w := VIEW.x / n
	var leave := clampf((_t - (n * STAGGER + IN + HOLD)) / OUT, 0.0, 1.0)
	draw_rect(Rect2(Vector2.ZERO, VIEW), Color(MenuArt.INK, 1.0 - leave))
	_centers.clear()
	_plates.clear()
	for i in n:
		var p: int = _players[i]
		var stats: FighterStats = picks[p]
		var k := clampf((_t - i * STAGGER) / IN, 0.0, 1.0)
		var portrait := _portraits[i]
		portrait.visible = k > 0.0
		if k <= 0.0:
			continue
		# In from above and below in turn, out the same way.
		var from := -1.0 if i % 2 == 0 else 1.0
		var land := 1.0 - pow(1.0 - k, 3.0)
		var y := from * VIEW.y * 1.15 * ((1.0 - land) + leave * leave)
		var x0 := i * w - (SLANT if i > 0 else 60.0)
		var x1 := (i + 1) * w + (0.0 if i < n - 1 else 60.0)
		var quad := PackedVector2Array([Vector2(x0 + SLANT, y), Vector2(x1 + SLANT, y), Vector2(x1, y + VIEW.y),
				Vector2(x0, y + VIEW.y)])
		var col: Color = FighterPortrait.LOOKS.get(portrait.fighter_id, FighterPortrait.LOOKS.kai)[0]
		draw_polygon(quad, PackedColorArray([col.darkened(0.15), col.darkened(0.15), col.darkened(0.65), col.darkened(0.65)]))
		var c := Vector2((x0 + x1 + SLANT) / 2.0, y + 160.0)
		if n > 2:
			c.x = clampf(c.x, w * i + w * 0.5 - 4.0, w * i + w * 0.5 + 6.0)
		for r in 12:   # rays, kept inside the panel's width
			var a := TAU * r / 12.0 + _t * 0.25
			var tip := minf(w * 0.5, 150.0)
			draw_colored_polygon(PackedVector2Array([c, c + Vector2.from_angle(a) * tip,
					c + Vector2.from_angle(a + 0.24) * tip]), Color(1, 1, 1, 0.1))
		draw_line(quad[0], quad[3], MenuArt.INK, 5.0)
		var s := minf(w / 160.0, 1.25)
		var bounce := 1.0 + 0.16 * sin(minf(k * 1.0, 1.0) * PI) + 0.012 * sin(_t * 5.0 + i)
		portrait.pivot_offset = portrait.size / 2.0
		portrait.scale = Vector2.ONE * s * bounce
		portrait.position = c - portrait.size / 2.0
		_centers.append(c)
		_plates.append(y)


## The name plates (over every panel and portrait, so nothing covers a name), the stage's name and the VS.
func _draw_front() -> void:
	var n := _players.size()
	var w := VIEW.x / n
	var leave := clampf((_t - (n * STAGGER + IN + HOLD)) / OUT, 0.0, 1.0)
	var font := SuburbArt.heading_font()
	for i in _centers.size():
		var p: int = _players[i]
		var stats: FighterStats = picks[p]
		var c := _centers[i]
		var y := _plates[i]
		# Name plate over the bottom of the portrait.
		var plate := Rect2(c.x - w * 0.5 + 5.0, y + 236.0, w - 22.0, 30.0)
		_front.draw_rect(plate.grow(2), MenuArt.INK)
		_front.draw_rect(plate, Game.player_color(p).darkened(0.15))
		_front.draw_rect(Rect2(plate.position, Vector2(plate.size.x, 9)), Color(1, 1, 1, 0.16))
		var name_text := stats.display_name.to_upper()
		var fs := 26
		while fs > 12 and font.get_string_size(name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > plate.size.x - 14.0:
			fs -= 1
		_text(font, Vector2(plate.position.x, plate.position.y + 15.0 + fs * 0.36), name_text, plate.size.x, fs, MenuArt.GOLD, 7)
		_text(font, Vector2(plate.position.x, plate.end.y + 15.0), "CPU" if p in bots else "P%d" % (p + 1), plate.size.x, 11,
				Color.WHITE, 5)
		if Game.team_match and i % 2 == 1:   # both of a team are in: its name over their panels
			var team := Game.side_of(p)
			_text(font, Vector2(w * (i - 1), y + 34.0), Game.TEAM_NAMES[team].to_upper(), w * 2.0, 24,
					Game.side_color(team).lightened(0.35), 8)
	# The stage's name along the bottom, and a VS between two fighters or two teams.
	var late := clampf((_t - n * STAGGER - 0.15) / 0.2, 0.0, 1.0)
	if late > 0.0:
		var y := VIEW.y - 32.0 * late + 60.0 * leave
		_front.draw_rect(Rect2(0, y, VIEW.x, 40), Color(MenuArt.INK, 0.92))
		_front.draw_rect(Rect2(0, y, VIEW.x, 2), MenuArt.GOLD)
		_text(font, Vector2(0, y + 21.0), stage_name.to_upper(), VIEW.x, 16, Color.WHITE, 5)
		if (n == 2 or Game.team_match) and leave <= 0.0:
			var s := lerpf(4.0, 1.0, late) + 0.04 * sin(_t * 9.0)
			_front.draw_set_transform(Vector2(VIEW.x / 2.0, 150), -0.12, Vector2.ONE * s)
			_text(font, Vector2(-60, 22), "VS", 120.0, 62, Color("ff5a3c"), 18)
			_front.draw_set_transform(Vector2.ZERO)


func _text(font: Font, at: Vector2, text: String, width: float, fs: int, col: Color, outline: int) -> void:
	_front.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, width, fs, outline, MenuArt.INK)
	_front.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, width, fs, col)
