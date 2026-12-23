class_name FighterPortrait
extends Control
## A head-and-shoulders portrait drawn from shapes, in the same outfits as the in-game fighters.
## It draws itself centred in its rect at any size; the art is designed for about 64x52.

const OUTLINE := Color("1e1820")
## Per fighter: background tint, skin, hair, top, accent.
const LOOKS := {
	"kai": [Color("3f7fe0"), Color("f6c39a"), Color("5a3622"), Color("35333c"), Color("4fe3ea")],
	"chris": [Color("4caf50"), Color("f0b591"), Color("5a3e30"), Color("b3b1b8"), Color("96949e")],
	"philas": [Color("e05fa8"), Color("dba07c"), Color("1c1a24"), Color("c9ab98"), Color("a9a7b0")],
	"snowball": [Color("e8a33a"), Color("faf6f4"), Color("8a8492"), Color("faf6f4"), Color("f2a4a0")],
	"grandma": [Color("a66cff"), Color("f2c8a8"), Color("d9552e"), Color("7a8f46"), Color("627436")],
	"jan": [Color("f5c542"), Color("f4c6a4"), Color("b5ad9e"), Color("33456b"), Color("293656")],
	"ivar": [Color("6fcf4a"), Color("f8cdb0"), Color("ead9a0"), Color("6ea54f"), Color("36466e")],
	"janna": [Color("ff5c80"), Color("f9d1b7"), Color("cf5426"), Color("e35473"), Color("faf2ee")],
	"johan": [Color("36d6c3"), Color("f4c9ac"), Color("dcbf72"), Color("2c4070"), Color("a0a0a4")],
}

var fighter_id := "kai":
	set(value):
		fighter_id = value
		var path := "res://assets/sprites/fighters/%s/portrait.png" % value
		_sprite = load(path) if ResourceLoader.exists(path) else null
		queue_redraw()
## A pixel-art portrait (tools/art/gen_fighter_sprites.py), if the fighter has one. Kept here: a texture
## loaded inside _draw() would be freed before the frame is drawn.
var _sprite: Texture2D
var locked := false:
	set(value):
		locked = value
		queue_redraw()
## Knocked out: drawn grey.
var knocked_out := false:
	set(value):
		if value != knocked_out:   # (the HUD sets it every frame)
			knocked_out = value
			queue_redraw()


## Only the figure, no sunburst behind it.
var bare := false


func _draw() -> void:
	var look: Array = LOOKS.get(fighter_id, LOOKS.kai)
	# A sunburst background in the fighter's colour.
	var bg: Color = look[0]
	if not bare:
		draw_rect(Rect2(Vector2.ZERO, size), _c(bg.darkened(0.35)))
	var c := size / 2.0 + Vector2(0, 3)
	for i in (0 if bare else 12):
		var a := TAU * i / 12.0
		draw_colored_polygon(PackedVector2Array([c, c + Vector2.from_angle(a) * 60.0,
				c + Vector2.from_angle(a + 0.26) * 60.0]), _c(bg.darkened(0.15)))
	var scale_to_fit := minf(size.x / 64.0, size.y / 52.0)
	draw_set_transform(c, 0.0, Vector2.ONE * maxf(scale_to_fit, 0.4))
	if _sprite:
		# 64x58 with its origin at (32, 29), the same frame as the code-drawn portraits.
		var tint := Color(0.6, 0.6, 0.64) if knocked_out else Color.WHITE
		draw_texture_rect(_sprite, Rect2(-32, -29, 64, 58), false, tint)
	else:
		_draw_code_portrait(look)
	draw_set_transform(Vector2.ZERO)
	if locked:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.6))


func _draw_code_portrait(look: Array) -> void:
	match fighter_id:
		"kai": _draw_kai(look)
		"chris": _draw_chris(look)
		"philas": _draw_philas(look)
		"snowball": _draw_snowball(look)
		"grandma": _draw_grandma(look)
		"jan": _draw_jan(look)
		"ivar": _draw_ivar(look)
		"janna": _draw_janna(look)
		"johan": _draw_johan(look)


func _c(col: Color) -> Color:
	if knocked_out:
		var grey := col.get_luminance() * 0.7
		return Color(grey, grey, grey * 1.05)
	return col


func _blob(points: Array, col: Color) -> void:
	var packed := PackedVector2Array(points)
	draw_colored_polygon(packed, _c(col))
	packed.append(packed[0])
	draw_polyline(packed, _c(OUTLINE), 1.0)


func _head(skin: Color, r := 11.0, at := Vector2(0, -6)) -> void:
	draw_circle(at + Vector2(-r + 1, 1), 3.0, _c(OUTLINE))   # ears
	draw_circle(at + Vector2(r - 1, 1), 3.0, _c(OUTLINE))
	draw_circle(at + Vector2(-r + 1, 1), 2.2, _c(skin.darkened(0.1)))
	draw_circle(at + Vector2(r - 1, 1), 2.2, _c(skin.darkened(0.1)))
	draw_circle(at, r + 1.0, _c(OUTLINE))
	draw_circle(at, r, _c(skin))
	draw_rect(Rect2(at + Vector2(-r + 2, 4), Vector2(2 * r - 4, 3)), _c(skin.darkened(0.06)))


func _eyes(at := Vector2(0, -6), col := Color("2a1e18"), angry := true) -> void:
	for side in [-1.0, 1.0]:
		var e := at + Vector2(side * 4.5, 0)
		draw_rect(Rect2(e + Vector2(-2, -1), Vector2(4, 3)), _c(Color.WHITE))
		draw_rect(Rect2(e + Vector2(-1, -1), Vector2(2, 3)), _c(col))
		var brow_tilt := 1.0 if angry else -0.5
		draw_line(e + Vector2(-3 * side, -4 - brow_tilt), e + Vector2(2 * side, -3), _c(OUTLINE), 1.5)


## A friendly closed smile.
func _smile(col: Color) -> void:
	draw_polyline(PackedVector2Array([Vector2(-3.5, 0.2), Vector2(-1.5, 1.6), Vector2(1.5, 1.6),
			Vector2(3.5, 0.2)]), _c(col), 1.2, true)


func _shoulders(top: Color, width := 22.0) -> void:
	_blob([Vector2(-width, 26), Vector2(-width + 4, 10), Vector2(-6, 5), Vector2(6, 5), Vector2(width - 4, 10),
			Vector2(width, 26)], top)


func _draw_kai(look: Array) -> void:
	var skin: Color = look[1]
	var hair: Color = look[2]
	var top: Color = look[3]
	var glow: Color = look[4]
	draw_circle(Vector2(0, 6), 10.0, _c(OUTLINE))             # the hood behind the neck
	draw_circle(Vector2(0, 6), 9.0, _c(top.darkened(0.25)))
	_shoulders(top)
	draw_line(Vector2(-3, 7), Vector2(-3, 16), _c(Color("d8d8dc")), 1.0)   # drawstrings
	draw_line(Vector2(3, 7), Vector2(3, 16), _c(Color("d8d8dc")), 1.0)
	# The glowing gamepad logo on the chest.
	var logo := Vector2(11, 16)
	draw_rect(Rect2(logo + Vector2(-4, -2), Vector2(8, 4)), _c(glow), false, 1.0)
	draw_rect(Rect2(logo + Vector2(-5, 1), Vector2(2, 2)), _c(glow))
	draw_rect(Rect2(logo + Vector2(3, 1), Vector2(2, 2)), _c(glow))
	draw_rect(Rect2(logo + Vector2(-2.5, -0.5), Vector2(1, 1)), _c(glow))
	draw_rect(Rect2(logo + Vector2(1.5, -0.5), Vector2(1, 1)), _c(Color("ffd84a")))
	_head(skin)
	_smile(skin.darkened(0.55))
	# A shaggy, messy mop: tufts sticking up and out, bangs falling to the brows.
	_blob([Vector2(-12.5, 2), Vector2(-14.5, -4), Vector2(-13, -6.5), Vector2(-15.5, -11), Vector2(-12, -12.5),
			Vector2(-12.5, -17), Vector2(-8, -17), Vector2(-6.5, -21.5), Vector2(-2.5, -19.5), Vector2(0.5, -23),
			Vector2(3, -19.5), Vector2(7.5, -21), Vector2(8, -17), Vector2(12.5, -17.5), Vector2(12, -13),
			Vector2(15.5, -11), Vector2(13, -7), Vector2(14.5, -3), Vector2(12.5, 2), Vector2(11, -5),
			Vector2(9.5, -9.5), Vector2(7.5, -7.5), Vector2(5.5, -11), Vector2(3, -8.5), Vector2(0.5, -11.5),
			Vector2(-2, -8.5), Vector2(-4.5, -11), Vector2(-7, -7.5), Vector2(-9.5, -10), Vector2(-11, -5)], hair)
	draw_polyline(PackedVector2Array([Vector2(-8, -14.5), Vector2(-4, -16.5), Vector2(1, -17),
			Vector2(5, -16.2)]), _c(hair.lightened(0.3)), 1.5, true)
	for x in [-4.5, 0.5, 5.5]:   # strand partings
		draw_line(Vector2(x, -15), Vector2(x + 1.5, -10.5), _c(hair.darkened(0.3)), 1.0)
	_eyes(Vector2(0, -5), Color("3a2418"), false)


func _draw_chris(look: Array) -> void:
	var skin: Color = look[1]
	var top: Color = look[3]
	var shade: Color = look[4]
	_shoulders(top, 21.0)
	# Cable knit: twisted cables running down the sweater.
	for x in [-12.0, -6.0, 0.0, 6.0, 12.0]:
		for y in range(11, 26, 3):
			draw_line(Vector2(x - 1.5, y), Vector2(x + 1.5, y + 2.5), _c(shade), 1.0)
			draw_line(Vector2(x + 1.5, y), Vector2(x - 0.5, y + 1.6), _c(top.lightened(0.15)), 1.0)
	_blob([Vector2(-7, 5), Vector2(7, 5), Vector2(6, 9), Vector2(-6, 9)], top.darkened(0.05))   # crew-neck collar
	for x in [-5.0, -2.0, 1.0, 4.0]:
		draw_line(Vector2(x, 6), Vector2(x, 8.5), _c(shade), 1.0)
	_head(skin, 11.5)
	for x in [-8.0, -6.5, 6.5, 8.0]:   # a hint of stubble along the jaw
		draw_rect(Rect2(x, 2 + absf(x) * 0.15, 1, 1), _c(skin.darkened(0.12)))
	_eyes(Vector2(0, -6), Color("4a6fb5"), false)
	draw_polyline(PackedVector2Array([Vector2(-3.5, 1.2), Vector2(-0.5, 1.8), Vector2(2.5, 1.2),
			Vector2(3.8, 0.2)]), _c(skin.darkened(0.5)), 1.2, true)   # a dad smirk
	draw_rect(Rect2(-5, -16, 4, 2), _c(Color(1, 1, 1, 0.9)))     # the shine
	draw_rect(Rect2(-6, -14, 2, 1), _c(Color(1, 1, 1, 0.6)))


func _draw_philas(look: Array) -> void:
	var skin: Color = look[1]
	var hair: Color = look[2]
	var top: Color = look[3]
	var tee: Color = look[4]
	_blob([Vector2(-14, -8), Vector2(-11, -17), Vector2(0, -20), Vector2(11, -17), Vector2(14, -8),
			Vector2(16, 20), Vector2(-16, 20)], hair)   # long hair behind
	_shoulders(top)
	_blob([Vector2(-6, 5), Vector2(6, 5), Vector2(4, 26), Vector2(-4, 26)], tee)   # the grey tee
	draw_arc(Vector2(0, 5), 4.0, 0.2, PI - 0.2, 8, _c(tee.darkened(0.2)), 1.0)    # its crew neck
	draw_line(Vector2(-6, 6), Vector2(-4, 26), _c(top.darkened(0.3)), 1.0)         # the open zip
	draw_line(Vector2(6, 6), Vector2(4, 26), _c(top.darkened(0.3)), 1.0)
	draw_line(Vector2(-8, 7), Vector2(-8, 14), _c(top.lightened(0.25)), 1.0)       # drawstrings
	draw_line(Vector2(8, 7), Vector2(8, 14), _c(top.lightened(0.25)), 1.0)
	_blob([Vector2(-16, 22), Vector2(-14, 2), Vector2(-10, 8), Vector2(-11, 24)], hair)  # hair over the shoulders
	_blob([Vector2(16, 22), Vector2(14, 2), Vector2(10, 8), Vector2(11, 24)], hair)
	_head(skin, 10.5)
	_eyes(Vector2(0, -6), Color("2a1e18"), false)
	# A wide smile with the top teeth showing.
	var mouth := PackedVector2Array([Vector2(-4, -0.4), Vector2(4, -0.4), Vector2(2, 2.2), Vector2(-2, 2.2)])
	draw_colored_polygon(mouth, _c(Color("7a2a34")))
	draw_rect(Rect2(-3.2, -0.4, 6.4, 1.2), _c(Color.WHITE))
	mouth.append(mouth[0])
	draw_polyline(mouth, _c(Color("b8485a")), 1.0, true)
	# Straight fringe with a side part, falling past the cheeks.
	_blob([Vector2(-11, 2), Vector2(-12, -12), Vector2(-4, -18), Vector2(6, -17), Vector2(12, -11),
			Vector2(11, 2), Vector2(8.5, -9), Vector2(3, -12.5), Vector2(-2, -12), Vector2(-7, -8.5),
			Vector2(-9, -4)], hair)
	draw_line(Vector2(-6, -16), Vector2(0, -17), _c(hair.lightened(0.3)), 1.0)
	draw_line(Vector2(4, -15.5), Vector2(8, -13), _c(hair.lightened(0.3)), 1.0)
	# her folding fan
	var fan := Vector2(18, 10)
	for i in 5:
		var a := -2.4 + i * 0.25
		draw_colored_polygon(PackedVector2Array([fan, fan + Vector2.from_angle(a) * 13.0,
				fan + Vector2.from_angle(a + 0.25) * 13.0]), _c(Color("ff6fb0") if i % 2 == 0 else Color("ffd1e6")))
	draw_arc(fan, 13.0, -2.4, -1.15, 8, _c(OUTLINE), 1.0)


func _draw_snowball(look: Array) -> void:
	var white: Color = look[1]
	var patch: Color = look[2]
	var pink: Color = look[4]
	_blob([Vector2(-14, -2), Vector2(-14, -22), Vector2(-3, -12)], white)   # ears
	_blob([Vector2(14, -2), Vector2(14, -22), Vector2(3, -12)], white)
	draw_colored_polygon(PackedVector2Array([Vector2(-12, -6), Vector2(-12, -18), Vector2(-6, -11)]), _c(pink))
	draw_colored_polygon(PackedVector2Array([Vector2(12, -6), Vector2(12, -18), Vector2(6, -11)]), _c(pink))
	draw_circle(Vector2(0, 10), 15.0, _c(OUTLINE))
	draw_circle(Vector2(0, 10), 14.0, _c(white))
	draw_circle(Vector2(0, -2), 14.0, _c(OUTLINE))
	draw_circle(Vector2(0, -2), 13.0, _c(white))
	# The grey patch on top of her head.
	draw_colored_polygon(PackedVector2Array([Vector2(-5, -14.5), Vector2(0, -15), Vector2(5, -14.5),
			Vector2(3.5, -10.5), Vector2(0, -9), Vector2(-3.5, -10.5)]), _c(patch))
	# Odd eyes: amber on her right (our left), blue on her left.
	for side in [-1.0, 1.0]:
		var e := Vector2(side * 5.5, -3)
		draw_circle(e, 4.4, _c(OUTLINE))
		draw_circle(e, 3.6, _c(Color("f2b43a") if side < 0.0 else Color("4aa8ff")))
		draw_circle(e, 1.6, _c(OUTLINE))
		draw_rect(Rect2(e + Vector2(-2, -3), Vector2(2, 2)), _c(Color.WHITE))
	draw_colored_polygon(PackedVector2Array([Vector2(-2, 3), Vector2(2, 3), Vector2(0, 5)]), _c(pink.darkened(0.1)))
	draw_polyline(PackedVector2Array([Vector2(-3, 6.5), Vector2(-1.5, 7.5), Vector2(0, 5.5), Vector2(1.5, 7.5),
			Vector2(3, 6.5)]), _c(Color("6a5a66")), 1.0, true)   # "w" mouth
	for side in [-1.0, 1.0]:   # whiskers
		draw_line(Vector2(side * 8, 5), Vector2(side * 17, 3), _c(Color(0.6, 0.6, 0.7)), 1.0)
		draw_line(Vector2(side * 8, 7), Vector2(side * 17, 8), _c(Color(0.6, 0.6, 0.7)), 1.0)


func _draw_grandma(look: Array) -> void:
	var skin: Color = look[1]
	var hair: Color = look[2]
	var top: Color = look[3]
	var rib: Color = look[4]
	# The bun peeking up behind her head, with the hairpin through it.
	draw_line(Vector2(5, -27), Vector2(12, -18), _c(OUTLINE), 2.0)
	draw_line(Vector2(5, -27), Vector2(12, -18), _c(Color("a8a6b0")), 1.0)
	draw_circle(Vector2(4.6, -27.4), 1.4, _c(Color("8c8a94")))
	draw_circle(Vector2(0, -19), 7.0, _c(OUTLINE))
	draw_circle(Vector2(0, -19), 6.0, _c(hair))
	draw_arc(Vector2(0, -19), 3.0, 0.4, 4.6, 10, _c(hair.lightened(0.25)), 1.0)
	_shoulders(top, 23.0)
	_blob([Vector2(-7, 5), Vector2(7, 5), Vector2(6, 9), Vector2(-6, 9)], rib)   # ribbed crew neck
	for x in [-5.0, -2.0, 1.0, 4.0]:
		draw_line(Vector2(x, 6), Vector2(x, 8.5), _c(rib.darkened(0.2)), 1.0)
	# Her paintbrush over the shoulder, its tip loaded with colour.
	draw_line(Vector2(13, 26), Vector2(23, -2), _c(OUTLINE), 3.0)
	draw_line(Vector2(13, 26), Vector2(23, -2), _c(Color("c4783a")), 1.6)
	draw_rect(Rect2(21, -5, 4, 3), _c(Color("c9a646")))
	var cols := [Color("e8413c"), Color("f5d63d"), Color("3f8fe8"), Color("a05ce0")]
	for i in cols.size():
		draw_circle(Vector2(23.5 + i * 0.3, -7 - i * 1.6), 2.4 - i * 0.35, _c(cols[i]))
	_head(skin, 11.0)
	# Rosy cheeks and a few smile lines.
	draw_circle(Vector2(-6.5, -1), 2.0, _c(Color(1.0, 0.5, 0.5, 0.35)))
	draw_circle(Vector2(6.5, -1), 2.0, _c(Color(1.0, 0.5, 0.5, 0.35)))
	draw_line(Vector2(-9, -4), Vector2(-8, -2), _c(skin.darkened(0.15)), 1.0)
	draw_line(Vector2(9, -4), Vector2(8, -2), _c(skin.darkened(0.15)), 1.0)
	_eyes(Vector2(0, -6), Color("553622"), false)
	_smile(skin.darkened(0.5))
	# Round wire glasses.
	for side in [-1.0, 1.0]:
		draw_arc(Vector2(side * 4.5, -5.5), 3.6, 0.0, TAU, 16, _c(Color("6e6a76")), 1.0)
		draw_rect(Rect2(side * 4.5 - 2, -8, 1, 1), _c(Color(1, 1, 1, 0.8)))
	draw_line(Vector2(-1, -6), Vector2(1, -6), _c(Color("6e6a76")), 1.0)
	# Hair swept back from a middle parting, with wisps by the ears.
	_blob([Vector2(-11, -2), Vector2(-12, -10), Vector2(-8, -16), Vector2(0, -18), Vector2(8, -16), Vector2(12, -10),
			Vector2(11, -2), Vector2(9.5, -9), Vector2(5, -12.5), Vector2(0.5, -13.5), Vector2(0, -12),
			Vector2(-0.5, -13.5), Vector2(-5, -12.5), Vector2(-9.5, -9)], hair)
	draw_line(Vector2(-6, -15), Vector2(-2, -16.5), _c(hair.lightened(0.3)), 1.0)
	draw_line(Vector2(3, -16.5), Vector2(7, -14.5), _c(hair.lightened(0.3)), 1.0)
	draw_line(Vector2(-11.5, -3), Vector2(-12, 2), _c(hair), 1.5)
	draw_line(Vector2(11.5, -3), Vector2(12, 2), _c(hair), 1.5)


func _draw_jan(look: Array) -> void:
	var skin: Color = look[1]
	var hair: Color = look[2]
	var top: Color = look[3]
	var rib: Color = look[4]
	_shoulders(top, 24.0)
	_blob([Vector2(-7, 5), Vector2(7, 5), Vector2(6, 9), Vector2(-6, 9)], rib)   # ribbed crew neck
	for x in [-5.0, -2.0, 1.0, 4.0]:
		draw_line(Vector2(x, 6), Vector2(x, 8.5), _c(rib.darkened(0.2)), 1.0)
	_head(skin, 11.5)
	# The grey horseshoe of hair round the sides, the bald dome shining on top.
	for side in [-1.0, 1.0]:
		_blob([Vector2(side * 9, -13), Vector2(side * 12.5, -9), Vector2(side * 13, -2), Vector2(side * 11, 1),
				Vector2(side * 10, -5), Vector2(side * 9.5, -10)], hair)
	draw_line(Vector2(-10, -11), Vector2(-11.5, -6), _c(hair.lightened(0.25)), 1.0)
	draw_line(Vector2(10, -11), Vector2(11.5, -6), _c(hair.lightened(0.25)), 1.0)
	draw_rect(Rect2(-5, -16, 4, 2), _c(Color(1, 1, 1, 0.9)))     # the shine
	draw_rect(Rect2(-6, -14, 2, 1), _c(Color(1, 1, 1, 0.6)))
	draw_line(Vector2(-4, -12), Vector2(4, -12), _c(skin.darkened(0.12)), 1.0)   # forehead wrinkles
	draw_line(Vector2(-3, -10.5), Vector2(3, -10.5), _c(skin.darkened(0.1)), 1.0)
	# A short grey beard round the jaw and a moustache, with the smile peeking through.
	_blob([Vector2(-10.5, -2), Vector2(-9, 4), Vector2(-5, 8.5), Vector2(0, 9.5), Vector2(5, 8.5), Vector2(9, 4),
			Vector2(10.5, -2), Vector2(8, 0), Vector2(4, 2.5), Vector2(-4, 2.5), Vector2(-8, 0)], hair)
	_blob([Vector2(-5, 1.6), Vector2(-1, -0.4), Vector2(1, -0.4), Vector2(5, 1.6), Vector2(1, 1.2), Vector2(-1, 1.2)],
			hair.darkened(0.05))
	draw_polyline(PackedVector2Array([Vector2(-2.5, 3.6), Vector2(0, 4.4), Vector2(2.5, 3.6)]),
			_c(skin.darkened(0.5)), 1.0, true)
	for p in [Vector2(-6, 5), Vector2(-3, 7), Vector2(3, 7), Vector2(6, 5), Vector2(0, 7.5)]:
		draw_rect(Rect2(p, Vector2(1, 1)), _c(hair.darkened(0.2)))
	_eyes(Vector2(0, -6), Color("546a80"), false)
	# Round glasses.
	for side in [-1.0, 1.0]:
		draw_arc(Vector2(side * 4.5, -5.5), 3.6, 0.0, TAU, 16, _c(Color("4a4650")), 1.0)
		draw_rect(Rect2(side * 4.5 - 2, -8, 1, 1), _c(Color(1, 1, 1, 0.8)))
	draw_line(Vector2(-1, -6), Vector2(1, -6), _c(Color("4a4650")), 1.0)
	# His motorbike goggles pushed up, hanging off his shoulder by the strap.
	draw_line(Vector2(14, 8), Vector2(20, 26), _c(Color("5a3a24")), 2.0)
	for k in [0.0, 6.0]:
		draw_circle(Vector2(18 + k * 0.3, 12 + k), 3.0, _c(OUTLINE))
		draw_circle(Vector2(18 + k * 0.3, 12 + k), 2.2, _c(Color("9fd0e8")))
		draw_rect(Rect2(17 + k * 0.3, 11 + k, 1, 1), _c(Color.WHITE))


func _draw_ivar(look: Array) -> void:
	var skin: Color = look[1]
	var hair: Color = look[2]
	var top: Color = look[3]
	var sleeve: Color = look[4]
	_shoulders(top)
	for side in [-1.0, 1.0]:   # navy raglan sleeves up to the collar
		_blob([Vector2(side * 22, 26), Vector2(side * 18, 10), Vector2(side * 6, 5), Vector2(side * 9, 9),
				Vector2(side * 15, 18), Vector2(side * 15, 26)], sleeve)
	draw_rect(Rect2(-14, 15, 28, 3), _c(Color("dcc062")))     # the chest stripe
	_blob([Vector2(-6, 5), Vector2(6, 5), Vector2(5, 8), Vector2(-5, 8)], sleeve)   # collar
	_head(skin, 10.5)
	# A short blonde buzz cut hugging the top of the head.
	_blob([Vector2(-10.5, -6), Vector2(-9, -13), Vector2(-4, -17), Vector2(4, -17), Vector2(9, -13), Vector2(10.5, -6),
			Vector2(8.5, -10), Vector2(0, -11.5), Vector2(-8.5, -10)], hair)
	draw_line(Vector2(-5, -15), Vector2(3, -15.5), _c(hair.lightened(0.3)), 1.0)
	_eyes(Vector2(0, -5), Color("3f9a5a"), false)
	_smile(skin.darkened(0.45))


func _draw_janna(look: Array) -> void:
	var skin: Color = look[1]
	var hair: Color = look[2]
	var dress: Color = look[3]
	var collar: Color = look[4]
	# The ponytail swinging out behind her head.
	_blob([Vector2(8, -16), Vector2(15, -18), Vector2(19, -12), Vector2(19, -2), Vector2(16, 6), Vector2(15, -3),
			Vector2(13, -10)], hair)
	_shoulders(dress)
	for side in [-1.0, 1.0]:   # puffed sleeves
		_blob([Vector2(side * 22, 26), Vector2(side * 20, 12), Vector2(side * 15, 9), Vector2(side * 13, 16),
				Vector2(side * 15, 26)], dress.lightened(0.08))
	_blob([Vector2(-8, 5), Vector2(0, 7), Vector2(8, 5), Vector2(7, 11), Vector2(0, 12), Vector2(-7, 11)], collar)
	_head(skin, 10.5)
	_eyes(Vector2(0, -6), Color("3f7f58"), false)
	# A red-lipped smile.
	draw_polyline(PackedVector2Array([Vector2(-3.5, 0.2), Vector2(-1.5, 1.8), Vector2(1.5, 1.8),
			Vector2(3.5, 0.2)]), _c(Color("b8485a")), 1.5, true)
	# Swept back from a side fringe into the tie.
	_blob([Vector2(-10.5, -3), Vector2(-11, -11), Vector2(-6, -17), Vector2(2, -18), Vector2(9, -15), Vector2(11, -9),
			Vector2(10.5, -3), Vector2(9, -9), Vector2(4, -12), Vector2(-3, -12), Vector2(-8, -9)], hair)
	draw_line(Vector2(-5, -15), Vector2(3, -16), _c(hair.lightened(0.3)), 1.0)
	draw_circle(Vector2(11, -15), 2.6, _c(OUTLINE))   # the red scrunchie
	draw_circle(Vector2(11, -15), 1.9, _c(Color("e0344a")))


func _draw_johan(look: Array) -> void:
	var skin: Color = look[1]
	var hair: Color = look[2]
	var jacket: Color = look[3]
	var tee: Color = look[4]
	_shoulders(jacket)
	_blob([Vector2(-6, 5), Vector2(6, 5), Vector2(4, 26), Vector2(-4, 26)], tee)   # the grey tee
	draw_arc(Vector2(0, 5), 4.0, 0.2, PI - 0.2, 8, _c(tee.darkened(0.2)), 1.0)    # its crew neck
	draw_line(Vector2(-6, 6), Vector2(-4, 26), _c(jacket.darkened(0.35)), 1.0)     # the open zip
	draw_line(Vector2(6, 6), Vector2(4, 26), _c(jacket.darkened(0.35)), 1.0)
	for side in [-1.0, 1.0]:   # the collar points, turned down
		_blob([Vector2(side * 5, 4), Vector2(side * 13, 6), Vector2(side * 10, 11), Vector2(side * 6, 11)],
				jacket.lightened(0.1))
	_head(skin, 10.5)
	_eyes(Vector2(0, -5), Color("3f74b8"), false)
	_smile(skin.darkened(0.45))
	# Short blond hair combed over, pulled back at the temples.
	_blob([Vector2(-10.5, -6), Vector2(-9, -13), Vector2(-4, -17.5), Vector2(2, -18), Vector2(8, -15), Vector2(10.5, -6),
			Vector2(9, -11), Vector2(5, -12.5), Vector2(0, -11.5), Vector2(-5, -12.5), Vector2(-9, -11)], hair)
	draw_line(Vector2(-6, -15), Vector2(2, -16.5), _c(hair.lightened(0.3)), 1.0)
	# The magic wand with a twinkling tip.
	draw_line(Vector2(17, 24), Vector2(21, 10), _c(OUTLINE), 2.4)
	draw_line(Vector2(20.4, 12), Vector2(21, 10), _c(Color("f4f2ee")), 1.6)
	Vfx.draw_star(self, Vector2(21.4, 8.5), 3.0, _c(Color("fff2a0")))
