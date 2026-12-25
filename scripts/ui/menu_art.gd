class_name MenuArt
extends RefCounted
## Drawing helpers shared by the menus: the chunky gold FAM FIGHT logo with bouncing letters,
## a spinning sunburst and a glossy panel.

const GOLD := Color("f2c94c")
const GOLD_LIGHT := Color("fff0a0")
const GOLD_DARK := Color("c8901e")
const LOGO_BLUE := Color("1f4fa8")
const INK := Color("101830")


## Rays spinning around `center`, alternating two colours (like the portrait backgrounds).
static func sunburst(ci: CanvasItem, center: Vector2, radius: float, rays: int, angle: float, a: Color, b: Color) -> void:
	ci.draw_circle(center, radius, a)
	var step := TAU / rays
	for i in rays:
		if i % 2:
			continue
		var a0 := angle + i * step
		ci.draw_colored_polygon(PackedVector2Array([center, center + Vector2.from_angle(a0) * radius,
				center + Vector2.from_angle(a0 + step) * radius]), b)


## Logo-style text centred on `center`: each letter bobs on its own wave, with a thick blue outline,
## a drop shadow, a gold fill and a light glint across the top. `t` is the time (for the bob),
## `bob` the bob height in pixels, `shine` 0..1 sweeps a white glint across the word.
static func logo_text(ci: CanvasItem, center: Vector2, text: String, size: int, t: float, bob := 2.0,
		shine := -1.0, fill := GOLD, outline := LOGO_BLUE) -> void:
	var font := SuburbArt.heading_font()
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var x := center.x - width / 2.0
	var base_y := center.y + size * 0.35
	var o := maxi(3, size / 5)
	for pass_i in 4:
		var cx := x
		for i in text.length():
			var ch := text[i]
			var w := font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
			var at := Vector2(cx, base_y + sin(t * 4.0 + i * 0.6) * bob)
			match pass_i:
				0:   # shadow
					ci.draw_string_outline(font, at + Vector2(0, o * 0.8), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size, o * 2,
							Color(INK, 0.9))
				1:
					ci.draw_string_outline(font, at, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size, o * 2, outline)
				2:
					ci.draw_string(font, at + Vector2(0, 1), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size, GOLD_DARK)
					ci.draw_string(font, at, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size, fill)
				3:
					var k := (cx - x) / maxf(width, 1.0)
					if shine >= 0.0 and absf(k - shine) < 0.08:
						ci.draw_string(font, at, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(1, 1, 1, 0.7))
			cx += w
		if pass_i == 2:
			# A highlight line across the upper part of the letters.
			pass


## A rounded dark panel with a coloured border and a lighter top edge.
static func panel(ci: CanvasItem, r: Rect2, border: Color, fill := Color(0.07, 0.08, 0.16, 0.9), width := 2.0) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(int(width))
	style.set_corner_radius_all(4)
	style.shadow_color = Color(0, 0, 0, 0.35)
	style.shadow_size = 3
	style.shadow_offset = Vector2(0, 2)
	style.draw(ci.get_canvas_item(), r)
	ci.draw_rect(Rect2(r.position.x + 4, r.position.y + width, r.size.x - 8, 1), Color(1, 1, 1, 0.12))


## A key cap with what it does behind it, for the hints. `at` is the left end of the text's baseline. Returns the width.
static func key_hint(ci: CanvasItem, at: Vector2, key: String, text: String, fs := 8, color := Color.WHITE) -> float:
	var font := SuburbArt.heading_font()
	var cap := Rect2(at.x, at.y - fs - 0.5, maxf(_width(font, key, fs) + 8.0, fs + 5.0), fs + 3.0)
	ci.draw_rect(Rect2(cap.position + Vector2(0, 1.5), cap.size), Color("6a7490"))
	ci.draw_rect(cap, Color("e4e8f4"))
	ci.draw_string(font, Vector2(cap.position.x, at.y), key, HORIZONTAL_ALIGNMENT_CENTER, cap.size.x, fs, INK)
	var x := cap.end.x + 4.0
	ci.draw_string_outline(font, Vector2(x, at.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 3, INK)
	ci.draw_string(font, Vector2(x, at.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, color)
	return key_hint_width(key, text, fs)


static func key_hint_width(key: String, text: String, fs := 8) -> float:
	var font := SuburbArt.heading_font()
	return maxf(_width(font, key, fs) + 8.0, fs + 5.0) + 4.0 + _width(font, text, fs)


## A row of [key, text] hints centred on `center_x`.
static func key_hints(ci: CanvasItem, center_x: float, y: float, hints: Array, fs := 8, gap := 14.0) -> void:
	var total := -gap
	for h: Array in hints:
		total += key_hint_width(h[0], h[1], fs) + gap
	var x := center_x - total / 2.0
	for h: Array in hints:
		x += key_hint(ci, Vector2(x, y), h[0], h[1], fs) + gap


static func _width(font: Font, text: String, fs: int) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
