class_name UltCutIn
extends Control
## The ultimate's cut-in banner: a slanted band in the fighter's colour slams in from the left with their
## portrait and the ultimate's name, holds during the super-freeze, then shoots off to the right.
## Runs on real time (the game is nearly paused while it shows). Frees itself.

const VIEW := Vector2(640, 360)
const OUTLINE := Color("1e1820")
const GOLD := Color("f2c94c")
const LOGO_BLUE := Color("1f4fa8")
const IN_TIME := 0.12
const HOLD_TIME := 0.38
const OUT_TIME := 0.14

var fighter_id := "kai"
var title := "ULTIMATE"
var color := Color.WHITE
var player_color := Color.WHITE

var _portrait: FighterPortrait
var _start_ms := 0


func _ready() -> void:
	size = VIEW
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	_portrait = FighterPortrait.new()
	_portrait.fighter_id = fighter_id
	_portrait.size = Vector2(72, 58)
	_portrait.position = Vector2(64, 122)
	_portrait.clip_contents = true
	add_child(_portrait)
	_start_ms = Time.get_ticks_msec()
	position.x = -VIEW.x


func _process(_delta: float) -> void:
	var s := (Time.get_ticks_msec() - _start_ms) / 1000.0
	if s < IN_TIME:
		position.x = -VIEW.x * (1.0 - ease(s / IN_TIME, 0.4))
	elif s < IN_TIME + HOLD_TIME:
		position.x = 10.0 * (s - IN_TIME) / HOLD_TIME   # a slow drift while it holds
	elif s < IN_TIME + HOLD_TIME + OUT_TIME:
		position.x = 10.0 + VIEW.x * ease((s - IN_TIME - HOLD_TIME) / OUT_TIME, 2.0)
	else:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	# The slanted band, with an ink edge and a gold stripe above and below.
	var top_l := 132.0
	var top_r := 108.0
	var h := 74.0
	var band := PackedVector2Array([Vector2(-20, top_l), Vector2(VIEW.x + 20, top_r),
			Vector2(VIEW.x + 20, top_r + h), Vector2(-20, top_l + h)])
	draw_colored_polygon(PackedVector2Array([band[0] + Vector2(0, -6), band[1] + Vector2(0, -6),
			band[2] + Vector2(0, 6), band[3] + Vector2(0, 6)]), OUTLINE)
	draw_colored_polygon(PackedVector2Array([band[0] + Vector2(0, -4), band[1] + Vector2(0, -4),
			band[2] + Vector2(0, 4), band[3] + Vector2(0, 4)]), GOLD)
	draw_colored_polygon(band, color.darkened(0.25))
	# Speed lines racing across the band.
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var t := (Time.get_ticks_msec() - _start_ms) / 1000.0
	for i in 18:
		var y := rng.randf_range(0.1, 0.9)
		var x := fmod(rng.randf_range(0, VIEW.x) + t * rng.randf_range(500, 900), VIEW.x + 80) - 40
		var yy := lerpf(top_l, top_r, x / VIEW.x) + h * y
		draw_line(Vector2(x, yy), Vector2(x + rng.randf_range(20, 60), yy - 2), Color(1, 1, 1, 0.25), 1.0)
	# Portrait in a frame.
	draw_rect(Rect2(_portrait.position - Vector2(3, 3), _portrait.size + Vector2(6, 6)), OUTLINE)
	draw_rect(Rect2(_portrait.position - Vector2(2, 2), _portrait.size + Vector2(4, 4)), player_color)
	# The ultimate's name, big and gold like the logo.
	var font := SuburbArt.heading_font()
	var font_size := 28
	var at := Vector2(160, 176)
	draw_string_outline(font, at + Vector2(0, 3), title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 10, Color(0.05, 0.08, 0.2, 0.8))
	draw_string_outline(font, at, title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 10, LOGO_BLUE)
	draw_string(font, at, title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, GOLD)
	var tag := "ULTIMATE"
	draw_string_outline(font, at + Vector2(2, -28), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, 4, OUTLINE)
	draw_string(font, at + Vector2(2, -28), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color.WHITE)
