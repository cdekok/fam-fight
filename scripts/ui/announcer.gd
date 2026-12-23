class_name Announcer
extends Control
## The big words in the middle of the screen (ROUND 1, FIGHT!, KAI WINS!). The letters slam in one after another,
## overshoot and settle, over a slanted ribbon in the event's colour, with a line of family commentary underneath.
## Runs on real time, so slow-mo and hit-stop don't slow it down.

const VIEW := Vector2(640, 360)
const LETTER_GAP := 0.028     # seconds between the letters
const SLAM := 0.2
const OUT := 0.16

var text := ""
var _sub := ""
var _color := Color.WHITE
var _hold := 0.0
var _size := 44
var _start_us := 0
var _tilt := 0.0


func _ready() -> void:
	size = VIEW
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS


## Show `words` until replaced, or for `hold` seconds. `sub`: a smaller line underneath.
func say(words: String, color: Color, hold := 0.0, sub := "") -> void:
	text = words
	_sub = sub
	_color = color
	_hold = hold
	_tilt = randf_range(-0.05, -0.025)
	_start_us = Time.get_ticks_usec()
	var font := SuburbArt.heading_font()
	_size = 46
	while _size > 20 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, _size).x > VIEW.x - 90.0:
		_size -= 2
	queue_redraw()


func clear() -> void:
	text = ""
	queue_redraw()


func _process(_delta: float) -> void:
	if text != "":
		queue_redraw()


func _draw() -> void:
	if text == "":
		return
	var t := (Time.get_ticks_usec() - _start_us) / 1000000.0
	var landed := text.length() * LETTER_GAP + SLAM
	var leave := 0.0
	if _hold > 0.0:
		leave = clampf((t - landed - _hold) / OUT, 0.0, 1.0)
		if leave >= 1.0:
			text = ""
			return
	var center := Vector2(VIEW.x / 2.0, 138)
	var open := ease(clampf(t / 0.16, 0.0, 1.0), 0.3) * (1.0 - leave)
	draw_set_transform(center, _tilt, Vector2.ONE)
	# The ribbon: ink edges, the colour, a gloss and a row of comic dots.
	var h := _size * 0.62 * open
	_ribbon(h + 5.0, 0.0, MenuArt.INK)
	_ribbon(h + 2.5, 3.0, _color.lightened(0.45))
	_ribbon(h, 0.0, _color.darkened(0.15))
	if h > 6.0:
		for i in 46:
			var x := -345.0 + i * 15.0 + fmod(t * 14.0, 15.0)
			var k := absf(x) / 345.0
			draw_circle(Vector2(x, h * 0.62), 3.4 * k, Color(1, 1, 1, 0.13))
			draw_circle(Vector2(x + 7.5, h * 0.32), 2.2 * k, Color(1, 1, 1, 0.1))
	var font := SuburbArt.heading_font()
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, _size).x
	for layer in 3:   # shadows, outlines, then the letters, so no outline covers its neighbour
		var x := -width / 2.0
		for i in text.length():
			var ch := text[i]
			var w := font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, _size).x
			var k := clampf((t - i * LETTER_GAP) / SLAM, 0.0, 1.0)
			if k > 0.0:
				_letter(font, ch, Vector2(x + w / 2.0, 0), w, k, t, i, layer, leave)
			x += w
	draw_set_transform(center, _tilt, Vector2.ONE)
	if _sub != "" and t > landed:
		var a := clampf((t - landed) / 0.15, 0.0, 1.0) * (1.0 - leave)
		var sw := font.get_string_size(_sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		var at := Vector2(-sw / 2.0 + (1.0 - a) * 30.0, _size * 0.62 + 19.0)
		draw_string_outline(font, at, _sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 6, Color(MenuArt.INK, a))
		draw_string(font, at, _sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1, a))
	draw_set_transform(Vector2.ZERO)


func _ribbon(half: float, inset: float, col: Color) -> void:
	if half < 0.5:
		return
	draw_colored_polygon(PackedVector2Array([Vector2(-360, -half + inset * 0.2), Vector2(360, -half),
			Vector2(360, half), Vector2(-360, half - inset * 0.2)]), col)


func _letter(font: Font, ch: String, at: Vector2, w: float, k: float, t: float, i: int, layer: int,
		leave: float) -> void:
	var back := 1.0 + 2.2 * pow(k - 1.0, 3.0) + 1.2 * pow(k - 1.0, 2.0)   # overshoots, then settles
	var s := lerpf(3.0, 1.0, back) * (1.0 + leave * 0.6)
	var a := clampf(k * 3.0, 0.0, 1.0) * (1.0 - leave)
	var bob := sin(t * 5.0 + i * 0.7) * 1.4 if k >= 1.0 else 0.0
	var turn := (1.0 - back) * (0.7 if i % 2 == 0 else -0.7)
	draw_set_transform(Vector2(VIEW.x / 2.0, 138) + (at + Vector2(0, bob)).rotated(_tilt), _tilt + turn, Vector2.ONE * s)
	var p := Vector2(-w / 2.0, _size * 0.35)
	match layer:
		0:
			draw_string_outline(font, p + Vector2(0, 4), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, _size, 12, Color(MenuArt.INK, a))
		1:
			draw_string_outline(font, p, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, _size, 10, Color(MenuArt.INK, a))
		2:
			draw_string(font, p + Vector2(0, 2), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, _size, Color(MenuArt.GOLD_DARK, a))
			draw_string(font, p, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, _size, Color(MenuArt.GOLD.lerp(Color.WHITE,
					maxf(0.0, 1.0 - absf(fmod(t * 1.4, 2.2) * 12.0 - i) * 0.5)), a))
