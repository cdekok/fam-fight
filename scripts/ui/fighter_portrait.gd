class_name FighterPortrait
extends Control
## A head-and-shoulders portrait drawn from shapes, in the same outfits as the in-game fighters.
## It draws itself centred in its rect at any size; the art is designed for about 64x52.

const OUTLINE := Color("1e1820")
## Per fighter: background tint, skin, hair, top, accent.
const LOOKS := {
	"kai": [Color("3f7fe0"), Color("f0c7a0"), Color("1a1a22"), Color("2e7352"), Color("e6e6dc")],
	"chris": [Color("4caf50"), Color("e8b58f"), Color("735239"), Color("59a040"), Color("458030")],
	"philas": [Color("e05fa8"), Color("c98f63"), Color("1c1418"), Color("6b40b0"), Color("212133")],
	"snowball": [Color("e8a33a"), Color("f6f6fa"), Color("f6f6fa"), Color("f6f6fa"), Color("f29bb0")],
}

var fighter_id := "kai":
	set(value):
		fighter_id = value
		queue_redraw()
var locked := false:
	set(value):
		locked = value
		queue_redraw()
## Knocked out: drawn grey.
var knocked_out := false:
	set(value):
		knocked_out = value
		queue_redraw()


func _draw() -> void:
	var look: Array = LOOKS.get(fighter_id, LOOKS.kai)
	# A sunburst background in the fighter's colour.
	var bg: Color = look[0]
	draw_rect(Rect2(Vector2.ZERO, size), _c(bg.darkened(0.35)))
	var c := size / 2.0 + Vector2(0, 3)
	for i in 12:
		var a := TAU * i / 12.0
		draw_colored_polygon(PackedVector2Array([c, c + Vector2.from_angle(a) * 60.0,
				c + Vector2.from_angle(a + 0.26) * 60.0]), _c(bg.darkened(0.15)))
	var scale_to_fit := minf(size.x / 64.0, size.y / 52.0)
	draw_set_transform(c, 0.0, Vector2.ONE * maxf(scale_to_fit, 0.4))
	match fighter_id:
		"kai": _draw_kai(look)
		"chris": _draw_chris(look)
		"philas": _draw_philas(look)
		"snowball": _draw_snowball(look)
	draw_set_transform(Vector2.ZERO)
	if locked:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.6))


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


## A kid's open-mouthed grin, top teeth showing.
func _grin(skin: Color) -> void:
	var mouth := PackedVector2Array([Vector2(-3.5, -0.6), Vector2(3.5, -0.6), Vector2(2.2, 2.0),
			Vector2(0, 2.6), Vector2(-2.2, 2.0)])
	draw_colored_polygon(mouth, _c(Color("5a1e24")))
	draw_colored_polygon(PackedVector2Array([Vector2(-3.2, -0.5), Vector2(3.2, -0.5), Vector2(2.8, 0.4),
			Vector2(-2.8, 0.4)]), _c(Color.WHITE))
	draw_circle(Vector2(0, 1.7), 1.0, _c(Color("e0606e")))   # tongue
	mouth.append(mouth[0])
	draw_polyline(mouth, _c(skin.darkened(0.55)), 1.0, true)


func _shoulders(top: Color, width := 22.0) -> void:
	_blob([Vector2(-width, 26), Vector2(-width + 4, 10), Vector2(-6, 5), Vector2(6, 5), Vector2(width - 4, 10),
			Vector2(width, 26)], top)


func _draw_kai(look: Array) -> void:
	var skin: Color = look[1]
	var hair: Color = look[2]
	var top: Color = look[3]
	draw_circle(Vector2(0, 6), 9.0, _c(top.darkened(0.2)))   # hood behind the neck
	_shoulders(top)
	_blob([Vector2(-5, 6), Vector2(5, 6), Vector2(2, 26), Vector2(-2, 26)], look[4])   # tee
	draw_line(Vector2(-4, 8), Vector2(-4, 16), _c(look[4]), 1.0)                       # drawstrings
	draw_line(Vector2(4, 8), Vector2(4, 16), _c(look[4]), 1.0)
	_head(skin)
	_grin(skin)
	# Anime hair: a rounded mop with pointed bangs over the forehead, side locks and one cowlick.
	_blob([Vector2(0, -19.5), Vector2(1, -25), Vector2(5.5, -25.5), Vector2(2.8, -23.4), Vector2(2.6, -19.5)],
			hair)
	_blob([Vector2(-12.5, 0), Vector2(-13.8, -9), Vector2(-10.5, -16), Vector2(-4, -19.8), Vector2(2.5, -20),
			Vector2(8.5, -17.8), Vector2(12.8, -12.5), Vector2(13.8, -6), Vector2(12.5, 0), Vector2(10.6, -7.5),
			Vector2(9.2, -13), Vector2(7, -9.5), Vector2(4.5, -13.5), Vector2(2, -9.2), Vector2(-0.5, -13.5),
			Vector2(-3, -9.5), Vector2(-5.5, -13.2), Vector2(-8, -9.2), Vector2(-9.4, -12.5), Vector2(-10.6, -7.5)],
			hair)
	draw_polyline(PackedVector2Array([Vector2(-8, -14.5), Vector2(-4, -16.8), Vector2(1, -17.4),
			Vector2(5, -16.6)]), _c(hair.lightened(0.38).lerp(Color("6a7fb8"), 0.35)), 1.5, true)
	_eyes(Vector2(0, -6), Color("2a1e18"), true)


func _draw_chris(look: Array) -> void:
	var skin: Color = look[1]
	var top: Color = look[3]
	_shoulders(top, 21.0)
	_blob([Vector2(-7, 5), Vector2(7, 5), Vector2(5, 9), Vector2(-5, 9)], look[4])   # crew-neck collar
	for y in [13.0, 17.0, 21.0]:
		draw_line(Vector2(-14, y), Vector2(14, y), _c(top.darkened(0.1)), 1.0)
	_head(skin, 11.5)
	draw_rect(Rect2(-11, -12, 2, 8), _c(look[2]))   # side fringe
	draw_rect(Rect2(9, -12, 2, 8), _c(look[2]))
	draw_colored_polygon(PackedVector2Array([Vector2(-8, -2), Vector2(8, -2), Vector2(6, 5), Vector2(-6, 5)]),
			_c(skin.darkened(0.14)))   # stubble
	_eyes(Vector2(0, -6), Color("3a2a1e"), false)
	draw_polyline(PackedVector2Array([Vector2(-3.5, 1.2), Vector2(-0.5, 1.6), Vector2(2.5, 0.9),
			Vector2(3.8, -0.2)]), _c(skin.darkened(0.55)), 1.2, true)   # a dad smirk
	draw_rect(Rect2(-5, -16, 4, 2), _c(Color(1, 1, 1, 0.9)))     # the shine
	draw_rect(Rect2(-6, -14, 2, 1), _c(Color(1, 1, 1, 0.6)))


func _draw_philas(look: Array) -> void:
	var skin: Color = look[1]
	var hair: Color = look[2]
	var top: Color = look[3]
	_blob([Vector2(-14, -8), Vector2(-11, -17), Vector2(0, -20), Vector2(11, -17), Vector2(14, -8),
			Vector2(17, 20), Vector2(-17, 20)], hair)   # long hair behind
	_shoulders(top)
	_blob([Vector2(-5, 6), Vector2(5, 6), Vector2(3, 26), Vector2(-3, 26)], look[4])   # dark top
	draw_line(Vector2(-6, 6), Vector2(-4, 26), _c(top.lightened(0.2)), 1.0)            # lapels
	draw_line(Vector2(6, 6), Vector2(4, 26), _c(top.lightened(0.2)), 1.0)
	_blob([Vector2(-17, 20), Vector2(-14, 2), Vector2(-11, 8), Vector2(-12, 22)], hair)  # hair over the shoulders
	_blob([Vector2(17, 20), Vector2(14, 2), Vector2(11, 8), Vector2(12, 22)], hair)
	_head(skin, 10.5)
	_eyes(Vector2(0, -6), Color("2a1e18"), false)
	draw_polyline(PackedVector2Array([Vector2(-3.5, -0.4), Vector2(-1.5, 1.2), Vector2(1.5, 1.2),
			Vector2(3.5, -0.4)]), _c(Color("b8485a")), 1.5, true)   # smile
	_blob([Vector2(-11, -2), Vector2(-12, -12), Vector2(-4, -18), Vector2(6, -17), Vector2(12, -11),
			Vector2(11, -3), Vector2(7, -11), Vector2(0, -12), Vector2(-6, -10)], hair)   # fringe
	draw_line(Vector2(-3, -16), Vector2(3, -16), _c(hair.lightened(0.3)), 1.0)
	# her folding fan
	var fan := Vector2(18, 10)
	for i in 5:
		var a := -2.4 + i * 0.25
		draw_colored_polygon(PackedVector2Array([fan, fan + Vector2.from_angle(a) * 13.0,
				fan + Vector2.from_angle(a + 0.25) * 13.0]), _c(Color("ff6fb0") if i % 2 == 0 else Color("ffd1e6")))
	draw_arc(fan, 13.0, -2.4, -1.15, 8, _c(OUTLINE), 1.0)


func _draw_snowball(look: Array) -> void:
	var white: Color = look[1]
	_blob([Vector2(-14, -2), Vector2(-14, -22), Vector2(-3, -12)], white)   # ears
	_blob([Vector2(14, -2), Vector2(14, -22), Vector2(3, -12)], white)
	draw_colored_polygon(PackedVector2Array([Vector2(-12, -6), Vector2(-12, -17), Vector2(-6, -11)]), _c(look[4]))
	draw_colored_polygon(PackedVector2Array([Vector2(12, -6), Vector2(12, -17), Vector2(6, -11)]), _c(look[4]))
	draw_circle(Vector2(0, 10), 15.0, _c(OUTLINE))
	draw_circle(Vector2(0, 10), 14.0, _c(white))
	draw_circle(Vector2(0, -2), 14.0, _c(OUTLINE))
	draw_circle(Vector2(0, -2), 13.0, _c(white))
	for side in [-1.0, 1.0]:
		var e := Vector2(side * 5.5, -3)
		draw_circle(e, 4.0, _c(Color("4aa8ff")))
		draw_circle(e, 2.0, _c(OUTLINE))
		draw_rect(Rect2(e + Vector2(-2, -3), Vector2(2, 2)), _c(Color.WHITE))
	draw_colored_polygon(PackedVector2Array([Vector2(-2, 3), Vector2(2, 3), Vector2(0, 5)]), _c(look[4]))
	for side in [-1.0, 1.0]:   # whiskers
		draw_line(Vector2(side * 8, 5), Vector2(side * 17, 3), _c(Color(0.6, 0.6, 0.7)), 1.0)
		draw_line(Vector2(side * 8, 7), Vector2(side * 17, 8), _c(Color(0.6, 0.6, 0.7)), 1.0)
