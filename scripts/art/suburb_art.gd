class_name SuburbArt
extends RefCounted
## Shared drawing helpers for the pixel-art suburb from the concepts: clapboard houses, trees,
## picket fences, clouds and wooden decks. Everything is flat colours with 1 px dark outlines,
## drawn on whole pixels so it stays crisp at the 640x360 base resolution.

const OUTLINE := Color("2b1f1d")
const TRIM := Color("f4f1e6")
const GLASS := Color("4f6f99")
const WOOD := Color("b06d3b")
const WOOD_DARK := Color("8a4f28")
const WOOD_LIGHT := Color("d38f55")
const WOOD_SHADOW := Color("5e3519")
const LEAF := Color("5f9e3e")
const BARK := Color("6e4a2c")

## House palettes from the concepts: grey-blue, cream, white and brick, with brown or slate roofs.
const HOUSE_COLORS := [
	[Color("8d9db3"), Color("6a4536")],
	[Color("e6dcc0"), Color("8a5038")],
	[Color("eef0ec"), Color("5c6472")],
	[Color("b25c43"), Color("4f4a52")],
	[Color("a9c3c9"), Color("7a4632")],
	[Color("f1e3a6"), Color("5c6472")],
]

static var _heading_font: Font


## The chunky title font: the default font, emboldened.
static func heading_font() -> Font:
	if _heading_font == null:
		var font := FontVariation.new()
		font.base_font = ThemeDB.fallback_font
		font.variation_embolden = 0.9
		_heading_font = font
	return _heading_font


## A depth-haze material for a parallax layer (see depth_haze.gdshader): `far` at local y = `y_far`,
## fading to `near` at y = `y_near`.
static func haze_material(col: Color, far: float, near: float, y_far: float, y_near: float,
		desaturate := 0.5) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/art/depth_haze.gdshader")
	mat.set_shader_parameter("haze_color", col)
	mat.set_shader_parameter("far_amount", far)
	mat.set_shader_parameter("near_amount", near)
	mat.set_shader_parameter("y_far", y_far)
	mat.set_shader_parameter("y_near", y_near)
	mat.set_shader_parameter("desaturate", desaturate)
	return mat


# --- Primitives -------------------------------------------------------------

static func box(ci: CanvasItem, r: Rect2, fill: Color, outline := OUTLINE) -> void:
	ci.draw_rect(r, fill)
	if outline.a > 0.0:
		frame(ci, r, outline)


## A 1 px border drawn on the pixels just inside the rect.
static func frame(ci: CanvasItem, r: Rect2, col: Color) -> void:
	ci.draw_rect(Rect2(r.position, Vector2(r.size.x, 1)), col)
	ci.draw_rect(Rect2(r.position.x, r.end.y - 1, r.size.x, 1), col)
	ci.draw_rect(Rect2(r.position, Vector2(1, r.size.y)), col)
	ci.draw_rect(Rect2(r.end.x - 1, r.position.y, 1, r.size.y), col)


static func poly(ci: CanvasItem, points: PackedVector2Array, fill: Color, outline := OUTLINE) -> void:
	ci.draw_colored_polygon(points, fill)
	if outline.a > 0.0:
		var closed := points.duplicate()
		closed.append(points[0])
		ci.draw_polyline(closed, outline, 1.0)


## Horizontal colour bands, like a pixel-art gradient.
static func bands(ci: CanvasItem, r: Rect2, top: Color, bottom: Color, count: int) -> void:
	var h := r.size.y / count
	for i in count:
		var col := top.lerp(bottom, float(i) / maxf(1.0, count - 1))
		ci.draw_rect(Rect2(r.position.x, r.position.y + floorf(i * h), r.size.x, ceilf(h) + 1), col)


## Text centred in `r` (one line per entry in `lines`), at the biggest font size up to `max_size` that fits.
static func sign_text(ci: CanvasItem, r: Rect2, lines: PackedStringArray, col: Color, max_size := 8) -> void:
	var font := heading_font()
	var size := max_size
	while size > 4:
		var fits := true
		for line in lines:
			if font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > r.size.x:
				fits = false
		if fits and font.get_height(size) * lines.size() <= r.size.y + 2:
			break
		size -= 1
	var line_h := font.get_height(size)
	var y := r.get_center().y - line_h * lines.size() / 2.0 + font.get_ascent(size)
	for line in lines:
		var w := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		ci.draw_string(font, Vector2(roundf(r.get_center().x - w / 2.0), roundf(y)), line, HORIZONTAL_ALIGNMENT_LEFT,
				-1, size, col)
		y += line_h


# --- Scenery ----------------------------------------------------------------

## A puffy cumulus: a shaded underside, a white body and sunlit tops (light from the upper left).
## `shade` is the underside's colour (pick it from the sky), `lit` the colour of the sunny tops.
static func cloud(ci: CanvasItem, at: Vector2, s: float, shade := Color("cfe0ee"), lit := Color("ffffff"),
		body := Color("f4f8fb")) -> void:
	var puffs := [Vector2(-16, 0), Vector2(-6, -6), Vector2(6, -8), Vector2(16, -2), Vector2(0, 0), Vector2(-24, 3),
			Vector2(24, 3)]
	var radii := [7.0, 9.0, 10.0, 7.0, 9.0, 4.5, 4.5]
	# Each cloud gets its own lumps, picked from where it is.
	var rng := RandomNumberGenerator.new()
	rng.seed = int(at.x * 13.0 + at.y * 7.0)
	for i in puffs.size():
		puffs[i] += Vector2(rng.randf_range(-3, 3), rng.randf_range(-2.5, 2.0))
		radii[i] *= rng.randf_range(0.8, 1.2)
	if rng.randf() < 0.5:   # a tall tower on top
		var tx := rng.randf_range(-10, 10)
		puffs.append(Vector2(tx, -13))
		radii.append(rng.randf_range(6.5, 8.5))
	for i in puffs.size():
		ci.draw_circle(at + puffs[i] * s + Vector2(0, 2.5 * s), radii[i] * s, shade)
	for i in puffs.size():
		ci.draw_circle(at + puffs[i] * s + Vector2(0, 0.5 * s), radii[i] * s * 0.94, body)
	for i in puffs.size():   # the sunlit caps, offset toward the light
		ci.draw_circle(at + puffs[i] * s + Vector2(-1.4, -1.8) * s, radii[i] * s * 0.66, lit)
	ci.draw_rect(Rect2(at.x - 27 * s, at.y + 3 * s, 54 * s, 4 * s), shade)   # flat bottom
	ci.draw_rect(Rect2(at.x - 22 * s, at.y + 6.5 * s, 44 * s, 1.5 * s), shade.darkened(0.06))


## A smooth vertical gradient over `r` through `stops`, an array of [t (0..1), Color] pairs.
static func gradient(ci: CanvasItem, r: Rect2, stops: Array) -> void:
	for i in stops.size() - 1:
		var y0: float = r.position.y + r.size.y * float(stops[i][0])
		var y1: float = r.position.y + r.size.y * float(stops[i + 1][0])
		var c0: Color = stops[i][1]
		var c1: Color = stops[i + 1][1]
		ci.draw_polygon(PackedVector2Array([Vector2(r.position.x, y0), Vector2(r.end.x, y0), Vector2(r.end.x, y1),
				Vector2(r.position.x, y1)]), PackedColorArray([c0, c0, c1, c1]))


## A whole sky for a backdrop layer: `top` far overhead, fading through `mid` to `low` at the horizon
## (world y ≈ `horizon`), flat below. Drawn wide enough for any zoom.
static func sky(ci: CanvasItem, top: Color, mid: Color, low: Color, horizon := 60.0) -> void:
	ci.draw_rect(Rect2(-1600, -1400, 3200, 900), top)
	gradient(ci, Rect2(-1600, -500, 3200, horizon + 500), [[0.0, top], [0.55, mid], [1.0, low]])
	ci.draw_rect(Rect2(-1600, horizon - 1, 3200, 1400), low)


## A soft round glow (a sun, a lamp, a window at night): `rings` circles fading out to `radius`.
static func glow(ci: CanvasItem, at: Vector2, radius: float, col: Color, rings := 8) -> void:
	for i in rings:
		var t := float(i) / rings
		ci.draw_circle(at, radius * (1.0 - t), Color(col, col.a * (0.25 + t * t) / rings * 2.0))


## The ground cut away under a floor, like a slice of earth in a diorama: `top` is the surface material's
## colour band (grass, sand, tiles...) already drawn above `r`; this fills `r` with soil strata that get
## darker with depth, pebbles, roots and the odd buried thing.
static func soil(ci: CanvasItem, r: Rect2, seed_value := 0, dirt := Color("7a5a3e"), roots := true) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var deep := dirt.darkened(0.55)
	gradient(ci, r, [[0.0, dirt], [0.35, dirt.darkened(0.18)], [1.0, deep]])
	# Wavy strata lines.
	for band in 4:
		var by := r.position.y + 10.0 + band * (r.size.y - 10.0) / 4.0
		var col := dirt.darkened(0.3 + band * 0.08)
		var x := r.position.x
		while x < r.end.x:
			var w := rng.randf_range(8, 22)
			var yy := roundf(by + sin(x * 0.03 + band) * 3.0)
			ci.draw_rect(Rect2(x, yy, minf(w, r.end.x - x), 1), col)
			x += w + rng.randf_range(2, 10)
	# Pebbles: lighter rounded stones with a dark underside.
	for i in int(r.size.x * r.size.y / 260.0):
		var p := Vector2(rng.randf_range(r.position.x + 3, r.end.x - 6), rng.randf_range(r.position.y + 6, r.end.y - 4)).floor()
		var w := rng.randi_range(2, 5)
		var depth := (p.y - r.position.y) / r.size.y
		var stone := Color("a89a88").lerp(Color("5a5048"), depth).lerp(dirt, 0.25)
		ci.draw_rect(Rect2(p + Vector2(0, 1), Vector2(w, 2)), stone.darkened(0.35))
		ci.draw_rect(Rect2(p, Vector2(w, 2)), stone)
		ci.draw_rect(Rect2(p, Vector2(maxf(1, w - 2), 1)), stone.lightened(0.2))
	# Roots hanging down from the surface.
	if roots:
		for i in int(r.size.x / 70.0):
			var x := rng.randf_range(r.position.x + 6, r.end.x - 6)
			var y := r.position.y + 2.0
			var length := rng.randf_range(10, minf(34.0, r.size.y * 0.6))
			var col := Color("4a3424")
			while y < r.position.y + length:
				ci.draw_rect(Rect2(roundf(x), roundf(y), 1, 2), col)
				x += rng.randf_range(-1.0, 1.0)
				y += 2.0
				if rng.randf() < 0.2:
					ci.draw_rect(Rect2(roundf(x) + (1 if rng.randf() < 0.5 else -2), roundf(y), 2, 1), col)
	# A darker lip right under the surface, so the top reads as a shelf.
	ci.draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 2), dirt.darkened(0.35))


static func tree(ci: CanvasItem, x: float, base_y: float, size: float, leaf := LEAF, seed_value := 0) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var trunk_w := maxf(2.0, roundf(size * 0.22))
	box(ci, Rect2(x - trunk_w / 2.0, base_y - size * 1.3, trunk_w, size * 1.3), BARK, BARK.darkened(0.5))
	canopy(ci, Vector2(x, base_y - size * 1.45), size, leaf, rng)


## A leafy crown of overlapping blobs around `center`, with no trunk (for big trees drawn by hand).
## `rng` is a RandomNumberGenerator or an int seed.
static func canopy(ci: CanvasItem, center: Vector2, size: float, leaf := LEAF, rng: Variant = 0) -> void:
	if rng is int:
		var seeded := RandomNumberGenerator.new()
		seeded.seed = rng
		rng = seeded
	var blobs: Array[Vector3] = []
	for i in 8:
		var offset := Vector2(rng.randf_range(-0.75, 0.75) * size, rng.randf_range(-0.7, 0.45) * size)
		blobs.append(Vector3(center.x + offset.x, center.y + offset.y, size * rng.randf_range(0.42, 0.6)))
	var dark := leaf.darkened(0.25)
	for b in blobs:
		ci.draw_circle(Vector2(b.x, b.y), b.z + 1.0, leaf.darkened(0.6))
	for b in blobs:
		ci.draw_circle(Vector2(b.x, b.y), b.z, dark)
	for b in blobs:
		ci.draw_circle(Vector2(b.x - b.z * 0.2, b.y - b.z * 0.25), b.z * 0.72, leaf)
	for b in blobs:
		if b.y < center.y:
			ci.draw_circle(Vector2(b.x - b.z * 0.35, b.y - b.z * 0.45), b.z * 0.32, leaf.lightened(0.22))


static func bush(ci: CanvasItem, at: Vector2, w: float, leaf := LEAF) -> void:
	var count := maxi(2, int(w / 7.0))
	for i in count:
		var p := at + Vector2(-w / 2.0 + (i + 0.5) * w / count, -3.0 - (i % 2) * 2.0)
		ci.draw_circle(p, w / count * 0.8 + 1.0, leaf.darkened(0.55))
	for i in count:
		var p := at + Vector2(-w / 2.0 + (i + 0.5) * w / count, -3.0 - (i % 2) * 2.0)
		ci.draw_circle(p, w / count * 0.8, leaf.darkened(0.12))
		ci.draw_circle(p + Vector2(-1, -2), w / count * 0.45, leaf.lightened(0.1))


static func picket_fence(ci: CanvasItem, x0: float, x1: float, base_y: float, h := 10.0, col := TRIM) -> void:
	var shade := col.darkened(0.25)
	ci.draw_rect(Rect2(x0, base_y - h * 0.75, x1 - x0, 2), shade)
	ci.draw_rect(Rect2(x0, base_y - h * 0.3, x1 - x0, 2), shade)
	var x := x0
	while x < x1 - 2:
		var pts := PackedVector2Array([Vector2(x, base_y), Vector2(x, base_y - h + 2), Vector2(x + 1.5, base_y - h),
				Vector2(x + 3, base_y - h + 2), Vector2(x + 3, base_y)])
		poly(ci, pts, col, shade.darkened(0.3))
		x += 5.0


static func window(ci: CanvasItem, r: Rect2, trim := TRIM, shutters := Color(0, 0, 0, 0)) -> void:
	if shutters.a > 0.0:
		box(ci, Rect2(r.position.x - 4, r.position.y, 4, r.size.y), shutters, shutters.darkened(0.5))
		box(ci, Rect2(r.end.x, r.position.y, 4, r.size.y), shutters, shutters.darkened(0.5))
	box(ci, r.grow(1), trim, OUTLINE)
	var glass := r.grow(-1)
	ci.draw_rect(glass, GLASS)
	# a sky reflection in the top half and a diagonal glint
	ci.draw_rect(Rect2(glass.position, Vector2(glass.size.x, floorf(glass.size.y * 0.4))), GLASS.lightened(0.25))
	ci.draw_rect(Rect2(glass.position + Vector2(2, 1), Vector2(1, floorf(glass.size.y * 0.35))), Color(1, 1, 1, 0.55))
	ci.draw_rect(Rect2(r.position.x + floorf(r.size.x / 2.0), r.position.y, 1, r.size.y), trim)   # cross bars
	ci.draw_rect(Rect2(r.position.x, r.position.y + floorf(r.size.y / 2.0), r.size.x, 1), trim)
	ci.draw_rect(Rect2(r.position.x - 2, r.end.y, r.size.x + 4, 2), trim.darkened(0.1))   # sill


## A two-storey clapboard house standing on base_y, with x as its left edge.
## `palette` is an index into HOUSE_COLORS. `scale` shrinks the details for distant houses.
static func house(ci: CanvasItem, x: float, base_y: float, w: float, h: float, palette: int, seed_value := 0,
		s := 1.0) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var wall: Color = HOUSE_COLORS[palette % HOUSE_COLORS.size()][0]
	var roof: Color = HOUSE_COLORS[palette % HOUSE_COLORS.size()][1]
	var brick := palette == 3
	var top := base_y - h
	# Roof first: a gable with overhanging eaves and a wall-coloured triangle inside.
	var roof_h := roundf(w * 0.42)
	var eave := roundf(5 * s)
	var apex := Vector2(x + w / 2.0, top - roof_h)
	poly(ci, PackedVector2Array([Vector2(x - eave, top + 1), apex + Vector2(0, -2), Vector2(x + w + eave, top + 1)]),
			roof)
	# The slope facing the sun (upper left) is lit; the other keeps the base colour.
	ci.draw_colored_polygon(PackedVector2Array([Vector2(x - eave + 2, top), apex + Vector2(0, 0), Vector2(apex.x, top)]),
			roof.lightened(0.14))
	var inset := roundf(5 * s)
	var gable := PackedVector2Array([Vector2(x + inset, top + 1), apex + Vector2(0, inset), Vector2(x + w - inset, top + 1)])
	ci.draw_colored_polygon(gable, wall.darkened(0.06))
	# shingle rows on the roof edges
	var y := top - 4.0 * s
	while y > apex.y + 4:
		var t := (top - y) / roof_h
		var half := (w / 2.0 + eave) * (1.0 - t)
		var inner := (w / 2.0 - inset) * (1.0 - (top - y + inset) / roof_h)
		ci.draw_rect(Rect2(apex.x - half, y, half - maxf(inner, 0.0), 1), roof.darkened(0.2))
		ci.draw_rect(Rect2(apex.x + maxf(inner, 0.0), y, half - maxf(inner, 0.0), 1), roof.darkened(0.2))
		y -= 4.0 * s
	if s > 0.7:
		var attic := Rect2(apex.x - 3 * s, top - roof_h * 0.45, 6 * s, 6 * s)
		window(ci, attic.abs())
	# Walls: clapboard siding (or brick) with a shaded corner.
	ci.draw_rect(Rect2(x, top, w, h), wall)
	var row := 0
	y = top + 3
	while y < base_y:
		if brick:
			ci.draw_rect(Rect2(x, y, w, 1), wall.darkened(0.2))
			var bx := x + (4.0 if row % 2 else 0.0)
			while bx < x + w:
				ci.draw_rect(Rect2(bx, y - 3, 1, 3), wall.darkened(0.2))
				bx += 8.0
		else:
			ci.draw_rect(Rect2(x, y, w, 1), wall.darkened(0.12))
		y += 4.0 if not brick else 4.0
		row += 1
	ci.draw_rect(Rect2(x + w - 4 * s, top, 4 * s, h), Color(0, 0, 0, 0.12))
	ci.draw_rect(Rect2(x + roundf(w * 0.62), top, roundf(w * 0.38) - 4 * s, h), Color(0, 0, 0, 0.05))   # turning away
	ci.draw_rect(Rect2(x, top, w, roundf(4 * s)), Color(0.1, 0.05, 0.15, 0.22))   # the eaves' shadow
	ci.draw_rect(Rect2(x, top + roundf(4 * s), w, roundf(2 * s)), Color(0.1, 0.05, 0.15, 0.1))
	ci.draw_rect(Rect2(x, base_y - roundf(3 * s), w, roundf(3 * s)), Color(0.1, 0.05, 0.15, 0.12))   # grounded
	box(ci, Rect2(x - 1, top, 3, h), TRIM.darkened(0.05), Color(0, 0, 0, 0))   # corner boards
	box(ci, Rect2(x + w - 2, top, 3, h), TRIM.darkened(0.15), Color(0, 0, 0, 0))
	frame(ci, Rect2(x - 1, top, w + 2, h + 1), OUTLINE)
	# Windows: an upper row and a lower row, with a door on the lower one.
	var shutters := Color(0, 0, 0, 0)
	if rng.randf() < 0.6:
		shutters = [Color("6b3a2e"), Color("2f4a3a"), Color("3a4a66")][rng.randi() % 3]
	var win := Vector2(roundf(10 * s), roundf(12 * s))
	var count := maxi(1, int((w - 8 * s) / (24 * s)))
	var gap := (w - count * win.x) / (count + 1)
	for i in count:
		window(ci, Rect2(roundf(x + gap + i * (win.x + gap)), roundf(top + h * 0.12), win.x, win.y), TRIM, shutters)
	var door_i := rng.randi() % count
	for i in count:
		var wx := roundf(x + gap + i * (win.x + gap))
		if i == door_i:
			var door := Rect2(wx, base_y - roundf(18 * s), win.x, roundf(18 * s))
			box(ci, door.grow(1), TRIM, OUTLINE)
			ci.draw_rect(door, [Color("8a3b30"), Color("2f4f6f"), Color("3d5a3a")][rng.randi() % 3])
			ci.draw_rect(Rect2(door.end.x - 3, door.position.y + door.size.y / 2.0, 1, 1), Color("f2c94c"))
		else:
			window(ci, Rect2(wx, roundf(base_y - h * 0.48), win.x, win.y), TRIM, shutters)


# --- Wood -------------------------------------------------------------------

## A deck seen from the side: a lit plank surface on top and a fascia board below it.
## `cast_shadow`: shade what's right under it (off for decks hanging in open air, like the swing).
static func deck(ci: CanvasItem, r: Rect2, seed_value := 0, cast_shadow := true) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var top_h := minf(4.0, r.size.y)
	# A soft shadow cast on whatever is under the deck.
	if cast_shadow:
		ci.draw_rect(Rect2(r.position.x + 2, r.end.y, r.size.x - 4, 3), Color(0.1, 0.05, 0.15, 0.24))
		ci.draw_rect(Rect2(r.position.x + 4, r.end.y + 3, r.size.x - 8, 3), Color(0.1, 0.05, 0.15, 0.1))
	box(ci, r, WOOD_DARK, OUTLINE)
	# the walkable surface: boards with seams
	var surface := Rect2(r.position + Vector2(1, 1), Vector2(r.size.x - 2, top_h))
	ci.draw_rect(surface, WOOD_LIGHT)
	ci.draw_rect(Rect2(surface.position, Vector2(surface.size.x, 1)), WOOD_LIGHT.lightened(0.2))
	var x := surface.position.x + rng.randi_range(4, 10)
	while x < surface.end.x - 2:
		ci.draw_rect(Rect2(x, surface.position.y + 1, 1, top_h - 1), WOOD)
		x += rng.randi_range(9, 16)
	# the fascia boards
	var fascia := Rect2(r.position.x + 1, r.position.y + 1 + top_h, r.size.x - 2, r.size.y - 2 - top_h)
	if fascia.size.y <= 0:
		return
	ci.draw_rect(Rect2(fascia.position, Vector2(fascia.size.x, 1)), WOOD_SHADOW)
	var boards := maxi(1, int(fascia.size.y / 7.0))
	var bh := fascia.size.y / boards
	for b in boards:
		var by := fascia.position.y + 1 + floorf(b * bh)
		ci.draw_rect(Rect2(fascia.position.x, by, fascia.size.x, 1), WOOD.lightened(0.05))
		if b > 0:
			ci.draw_rect(Rect2(fascia.position.x, by - 1, fascia.size.x, 1), WOOD_SHADOW)
		x = fascia.position.x + rng.randi_range(10, 40)
		while x < fascia.end.x - 4:   # board ends with a pair of nails
			ci.draw_rect(Rect2(x, by, 1, bh - 1), WOOD_SHADOW)
			ci.draw_rect(Rect2(x - 2, by + 2, 1, 1), Color("3a3a3a"))
			ci.draw_rect(Rect2(x + 2, by + 2, 1, 1), Color("3a3a3a"))
			x += rng.randi_range(40, 80)
	# a little wood grain
	for i in int(r.size.x / 12.0):
		var g := Vector2(rng.randf_range(fascia.position.x, fascia.end.x - 6), rng.randf_range(fascia.position.y + 2, fascia.end.y - 1))
		ci.draw_rect(Rect2(g.floor(), Vector2(rng.randi_range(3, 7), 1)), WOOD_DARK.darkened(0.1))


## A vertical wooden post.
static func post(ci: CanvasItem, x: float, y0: float, y1: float, w := 4.0, col := WOOD_DARK) -> void:
	box(ci, Rect2(x - w / 2.0, y0, w, y1 - y0), col, OUTLINE)
	ci.draw_rect(Rect2(x - w / 2.0 + 1, y0 + 1, 1, y1 - y0 - 2), col.lightened(0.18))


## A diagonal beam between two points.
static func beam(ci: CanvasItem, a: Vector2, b: Vector2, w := 3.0, col := WOOD_DARK) -> void:
	ci.draw_line(a, b, OUTLINE, w + 2.0)
	ci.draw_line(a, b, col, w)


## A simple porch railing: posts and two rails.
static func railing(ci: CanvasItem, x0: float, x1: float, base_y: float, h := 14.0, col := TRIM) -> void:
	var shade := col.darkened(0.2)
	box(ci, Rect2(x0, base_y - h, x1 - x0, 3), col, OUTLINE)
	var x := x0 + 3
	while x < x1 - 2:
		ci.draw_rect(Rect2(x, base_y - h + 3, 2, h - 3), shade)
		ci.draw_rect(Rect2(x, base_y - h + 3, 1, h - 3), col)
		x += 6.0


## A parked car seen from the side, nose to the right (mirror with `facing` = -1). `r` is its whole
## outline: the lower body fills the bottom 20 px and the cabin the top, inset from both ends.
static func car(ci: CanvasItem, r: Rect2, paint: Color, facing := 1.0) -> void:
	var body := Rect2(r.position.x, r.end.y - 22, r.size.x, 16)
	var cabin_l := r.position.x + (14.0 if facing > 0.0 else 26.0)
	var cabin_r := r.end.x - (26.0 if facing > 0.0 else 14.0)
	var top := r.position.y
	# The cabin: slanted windscreen toward the nose, glass split by a pillar.
	var nose_slant := 12.0
	var pts := PackedVector2Array()
	if facing > 0.0:
		pts = PackedVector2Array([Vector2(cabin_l - 4, body.position.y), Vector2(cabin_l, top),
				Vector2(cabin_r, top), Vector2(cabin_r + nose_slant, body.position.y)])
	else:
		pts = PackedVector2Array([Vector2(cabin_l - nose_slant, body.position.y), Vector2(cabin_l, top),
				Vector2(cabin_r, top), Vector2(cabin_r + 4, body.position.y)])
	poly(ci, pts, paint)
	var glass := PackedVector2Array([pts[0] + Vector2(4, -1), pts[1] + Vector2(2, 3), pts[2] + Vector2(-2, 3),
			pts[3] + Vector2(-4, -1)])
	ci.draw_colored_polygon(glass, Color("9fd0e8"))
	ci.draw_line(glass[1] + Vector2(2, 1), glass[0] + Vector2(6, -2), Color(1, 1, 1, 0.6), 1.0)   # glint
	var mid := floorf((cabin_l + cabin_r) / 2.0)
	ci.draw_rect(Rect2(mid - 1, top + 2, 3, body.position.y - top - 2), paint)
	# Lower body with a stripe, door seams, lights and a bumper.
	box(ci, body, paint)
	ci.draw_rect(Rect2(body.position.x + 1, body.position.y + 1, body.size.x - 2, 1), paint.lightened(0.3))
	ci.draw_rect(Rect2(body.position.x + 1, body.position.y + 8, body.size.x - 2, 2), paint.darkened(0.25))
	for x in [mid, cabin_l + 2.0, cabin_r - 2.0]:
		ci.draw_rect(Rect2(floorf(x), body.position.y + 1, 1, body.size.y - 4), paint.darkened(0.3))
	ci.draw_rect(Rect2(mid - 6, body.position.y + 4, 3, 1), TRIM)
	ci.draw_rect(Rect2(mid + 4, body.position.y + 4, 3, 1), TRIM)
	var front := body.end.x - 3.0 if facing > 0.0 else body.position.x + 1.0
	var back := body.position.x + 1.0 if facing > 0.0 else body.end.x - 3.0
	ci.draw_rect(Rect2(front, body.position.y + 3, 2, 3), Color("fff1b0"))
	ci.draw_rect(Rect2(back, body.position.y + 3, 2, 3), Color("e04040"))
	box(ci, Rect2(body.position.x - 2, body.end.y - 4, body.size.x + 4, 3), Color("8a8f99"))
	# Wheels.
	for x in [body.position.x + 16.0, body.end.x - 16.0]:
		var c := Vector2(x, r.end.y - 6)
		ci.draw_circle(c, 7, OUTLINE)
		ci.draw_circle(c, 5.5, Color("33333a"))
		ci.draw_circle(c, 3, Color("b4b8c0"))
		ci.draw_circle(c, 1, Color("6a6e78"))
