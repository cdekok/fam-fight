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
static var _soft_dot: GradientTexture2D


## The chunky cartoon font for titles, names and signs (Lilita One, SIL Open Font License).
static func heading_font() -> Font:
	if _heading_font == null:
		var font := FontVariation.new()
		font.base_font = load(   # not preload: a fresh checkout compiles this before the font is imported
				"res://assets/fonts/LilitaOne-Regular.ttf")
		font.spacing_glyph = 0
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

static func box(ci, r: Rect2, fill: Color, outline := OUTLINE) -> void:
	ci.draw_rect(r, fill)
	if outline.a > 0.0:
		frame(ci, r, outline)


## A 1 px border drawn on the pixels just inside the rect.
static func frame(ci, r: Rect2, col: Color) -> void:
	ci.draw_rect(Rect2(r.position, Vector2(r.size.x, 1)), col)
	ci.draw_rect(Rect2(r.position.x, r.end.y - 1, r.size.x, 1), col)
	ci.draw_rect(Rect2(r.position, Vector2(1, r.size.y)), col)
	ci.draw_rect(Rect2(r.end.x - 1, r.position.y, 1, r.size.y), col)


static func poly(ci, points: PackedVector2Array, fill: Color, outline := OUTLINE) -> void:
	ci.draw_colored_polygon(points, fill)
	if outline.a > 0.0:
		var closed := points.duplicate()
		closed.append(points[0])
		ci.draw_polyline(closed, outline, 1.0)


## Horizontal colour bands, like a pixel-art gradient.
static func bands(ci, r: Rect2, top: Color, bottom: Color, count: int) -> void:
	var h := r.size.y / count
	for i in count:
		var col := top.lerp(bottom, float(i) / maxf(1.0, count - 1))
		ci.draw_rect(Rect2(r.position.x, r.position.y + floorf(i * h), r.size.x, ceilf(h) + 1), col)


## Text centred in `r` (one line per entry in `lines`), at the biggest font size up to `max_size` that fits.
static func sign_text(ci, r: Rect2, lines: PackedStringArray, col: Color, max_size := 8) -> void:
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

## A puffy cumulus with a flat base: a shaded underside, a white body and sunlit tops (light from the upper left).
## `shade` is the underside's colour (pick it from the sky), `lit` the colour of the sunny tops.
static func cloud(ci, at: Vector2, s: float, shade := Color("cfe0ee"), lit := Color("ffffff"),
		body := Color("f4f8fb")) -> void:
	# Each cloud gets its own lumps, picked from where it is. The puffs all rest on the same base line.
	var rng := RandomNumberGenerator.new()
	rng.seed = int(at.x * 13.0 + at.y * 7.0)
	var puffs: Array[Vector3] = []
	var lean := rng.randf_range(-0.35, 0.35)   # where the cloud is tallest
	for i in 9:
		var t := i / 4.0 - 1.0
		var r := lerpf(4.5, 11.5, clampf(1.0 - absf(t - lean) * 0.85, 0.0, 1.0)) * rng.randf_range(0.85, 1.15)
		puffs.append(Vector3(t * 27.0 + rng.randf_range(-2, 2), 6.0 - r, r))
	for i in 4:   # the heap on top
		puffs.append(Vector3(lean * 22.0 + rng.randf_range(-13, 13), rng.randf_range(-17, -8), rng.randf_range(5.0, 8.5)))
	for b in puffs:
		ci.draw_circle(at + Vector2(b.x, b.y) * s, b.z * s, shade)
	for b in puffs:
		ci.draw_circle(at + Vector2(b.x - 0.5, b.y - 1.6) * s, b.z * s * 0.9, shade.lerp(body, 0.7))
	for b in puffs:
		ci.draw_circle(at + Vector2(b.x - 1.0, b.y - 2.6) * s, b.z * s * 0.74, body)
	for b in puffs:   # the sunlit caps, offset toward the light
		ci.draw_circle(at + Vector2(b.x - 1.9, b.y - 3.6) * s, b.z * s * 0.5, lit)


## A smooth vertical gradient over `r` through `stops`, an array of [t (0..1), Color] pairs.
static func gradient(ci, r: Rect2, stops: Array) -> void:
	for i in stops.size() - 1:
		var y0: float = r.position.y + r.size.y * float(stops[i][0])
		var y1: float = r.position.y + r.size.y * float(stops[i + 1][0])
		var c0: Color = stops[i][1]
		var c1: Color = stops[i + 1][1]
		ci.draw_polygon(PackedVector2Array([Vector2(r.position.x, y0), Vector2(r.end.x, y0), Vector2(r.end.x, y1),
				Vector2(r.position.x, y1)]), PackedColorArray([c0, c0, c1, c1]))


## A whole sky for a backdrop layer: `top` far overhead, fading through `mid` to `low` at the horizon
## (world y ≈ `horizon`), flat below. Drawn wide enough for any zoom.
static func sky(ci, top: Color, mid: Color, low: Color, horizon := 60.0) -> void:
	ci.draw_rect(Rect2(-1600, -1400, 3200, 900), top)
	gradient(ci, Rect2(-1600, -500, 3200, horizon + 500), [[0.0, top], [0.55, mid], [1.0, low]])
	ci.draw_rect(Rect2(-1600, horizon - 1, 3200, 1400), low)


## A soft round glow (a sun, a lamp, a window at night), fading out smoothly to `radius`.
static func glow(ci, at: Vector2, radius: float, col: Color, _rings := 8) -> void:
	soft(ci, at, Vector2.ONE * radius, col)
	soft(ci, at, Vector2.ONE * radius * 0.5, Color(col, col.a * 0.6))


## A soft-edged ellipse fading from `col` in the middle to nothing at `radii`: light pools, contact shadows, haze.
## One textured quad, so it is cheap enough to animate.
static func soft(ci, at: Vector2, radii: Vector2, col: Color) -> void:
	if _soft_dot == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.25, 0.5, 0.75, 1.0])
		g.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.8), Color(1, 1, 1, 0.4), Color(1, 1, 1, 0.1),
				Color(1, 1, 1, 0)])
		_soft_dot = GradientTexture2D.new()
		_soft_dot.gradient = g
		_soft_dot.width = 128
		_soft_dot.height = 128
		_soft_dot.fill = GradientTexture2D.FILL_RADIAL
		_soft_dot.fill_from = Vector2(0.5, 0.5)
		_soft_dot.fill_to = Vector2(1.0, 0.5)
	ci.draw_texture_rect(_soft_dot, Rect2(at - radii, radii * 2.0), false, col)


## The shadow something standing on the ground from `x0` to `x1` leaves on it at `y`.
static func ground_shadow(ci, x0: float, x1: float, y: float, strength := 0.35) -> void:
	soft(ci, Vector2((x0 + x1) / 2.0, y), Vector2((x1 - x0) * 0.62, 5.0), Color(0.08, 0.05, 0.18, strength))


## Light and shade over a flat painted wall, so it reads as a volume: a deep shadow under the eaves, the lit side
## toward the sun (`sun` -1: from the left, 1: from the right), the other side falling away, darker at the ground.
static func shade_wall(ci, r: Rect2, sun := -1.0, strength := 1.0) -> void:
	var ink := Color(0.1, 0.04, 0.2)
	var none := Color(ink, 0.0)
	var eave := minf(r.size.y * 0.25, 16.0)
	gradient(ci, Rect2(r.position, Vector2(r.size.x, eave)), [[0.0, Color(ink, 0.42 * strength)], [0.35, Color(ink, 0.2 * strength)],
			[1.0, none]])
	var foot := minf(r.size.y * 0.3, 22.0)
	gradient(ci, Rect2(r.position.x, r.end.y - foot, r.size.x, foot), [[0.0, none], [1.0, Color(ink, 0.24 * strength)]])
	var far := Color(ink, 0.26 * strength)
	var lit := Color(1.0, 0.93, 0.72, 0.16 * strength)
	var lit_none := Color(lit, 0.0)
	var a := r.position
	var mid := r.position.x + r.size.x * (0.45 if sun < 0.0 else 0.55)
	var l0 := lit if sun < 0.0 else far
	var l1 := lit_none if sun < 0.0 else none
	var r0 := none if sun < 0.0 else lit_none
	var r1 := far if sun < 0.0 else lit
	ci.draw_polygon(PackedVector2Array([a, Vector2(mid, a.y), Vector2(mid, r.end.y), Vector2(a.x, r.end.y)]),
			PackedColorArray([l0, l1, l1, l0]))
	ci.draw_polygon(PackedVector2Array([Vector2(mid, a.y), Vector2(r.end.x, a.y), r.end, Vector2(mid, r.end.y)]),
			PackedColorArray([r0, r1, r1, r0]))


## Light falling down a roof (any convex quad, its points given top-left, top-right, bottom-right, bottom-left).
static func shade_roof(ci, quad: PackedVector2Array, strength := 1.0) -> void:
	var lit := Color(1.0, 0.95, 0.8, 0.2 * strength)
	var dark := Color(0.08, 0.03, 0.18, 0.3 * strength)
	var mid := PackedVector2Array([quad[0].lerp(quad[3], 0.5), quad[1].lerp(quad[2], 0.5)])
	var none := Color(lit, 0.0)
	var none_dark := Color(dark, 0.0)
	ci.draw_polygon(PackedVector2Array([quad[0], quad[1], mid[1], mid[0]]), PackedColorArray([lit, none, none, none]))
	ci.draw_polygon(PackedVector2Array([mid[0], mid[1], quad[2], quad[3]]), PackedColorArray([none_dark, none_dark, dark, dark]))


## A summer field running down out of sight: lit far off, richer close by, with mown stripes fanning toward the
## camera, soft dips, tufts and flowers.
static func meadow(ci, r: Rect2, col: Color, seed_value := 0, flowers := true) -> void:
	gradient(ci, r, [[0.0, col.lightened(0.22)], [0.12, col.lightened(0.06)], [0.4, col.darkened(0.14)], [1.0, col.darkened(0.3)]])
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 700
	var depth := minf(r.size.y, 110.0)
	var x := r.position.x
	while x < r.end.x:   # the stripes get wider as they come closer
		var spread := (x - r.get_center().x) * 0.35
		ci.draw_polygon(PackedVector2Array([Vector2(x, r.position.y), Vector2(x + 34, r.position.y),
				Vector2(x + spread + 46, r.position.y + depth), Vector2(x + spread, r.position.y + depth)]),
				PackedColorArray([Color(1, 1, 0.8, 0.1), Color(1, 1, 0.8, 0.1), Color(1, 1, 0.8, 0.0), Color(1, 1, 0.8, 0.0)]))
		x += 68.0
	for i in int(r.size.x / 60.0):   # the ground rolls a little
		var k := rng.randf()
		var at := Vector2(rng.randf_range(r.position.x, r.end.x), r.position.y + 8.0 + k * depth * 0.6)
		soft(ci, at, Vector2(rng.randf_range(50, 120), 5.0 + k * 8.0),
				Color(col.darkened(0.45), 0.35) if i % 2 else Color(col.lightened(0.4), 0.3))
	var petals := [Color("fff6e0"), Color("ffd84a"), Color("ff9ab8"), Color("fff6e0")]
	for i in int(r.size.x / 5.0):
		var k := rng.randf()
		var p := Vector2(rng.randf_range(r.position.x, r.end.x), r.position.y + 3.0 + k * k * depth).floor()
		if flowers and i % 6 == 0:
			ci.draw_rect(Rect2(p, Vector2.ONE * (1.0 + roundf(k))), petals[i / 6 % 4])
		else:
			ci.draw_rect(Rect2(p, Vector2(1, 1.0 + roundf(k * 2.0))), col.lightened(0.24) if i % 2 else col.darkened(0.3))


## A field of snow running down out of sight: drifts with sunlit crests and blue hollows, a few tracks, sparkles.
static func snowfield(ci, r: Rect2, seed_value := 0, sunny := Color("fff4ec"), hollow := Color("a9bfe0")) -> void:
	gradient(ci, r, [[0.0, Color("dce3ee")], [0.25, Color("ecf0f7")], [1.0, Color("f3f6fb")]])
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 900
	var depth := minf(r.size.y, 120.0)
	for i in int(r.size.x / 34.0):
		var k := rng.randf()
		var at := Vector2(rng.randf_range(r.position.x, r.end.x), r.position.y + 5.0 + k * depth)
		var w := rng.randf_range(36, 80) * (0.7 + k)
		var h := 3.0 + k * 7.0
		soft(ci, at + Vector2(w * 0.15, h * 0.9), Vector2(w, h), Color(hollow, 0.5))   # the hollow behind the crest
		soft(ci, at, Vector2(w * 0.9, h * 0.8), Color(sunny, 0.95))
	for i in int(r.size.x / 11.0):
		var k := rng.randf()
		var p := Vector2(rng.randf_range(r.position.x, r.end.x), r.position.y + 2.0 + k * depth).floor()
		ci.draw_rect(Rect2(p, Vector2(rng.randf_range(3, 9) * (0.6 + k), 1)), Color(hollow, 0.4) if i % 3 else Color.WHITE)


## Every branch of a bare winter tree as [from, to, width at from, width at to], forking `depth` times.
static func branches(from: Vector2, angle: float, length: float, width: float, depth: int, rng: RandomNumberGenerator,
		into: Array = []) -> Array:
	var mid := from + Vector2.from_angle(angle + rng.randf_range(-0.1, 0.1)) * length * 0.55
	var to := mid + Vector2.from_angle(angle + rng.randf_range(-0.22, 0.22)) * length * 0.45
	into.append([from, mid, width, width * 0.84])
	into.append([mid, to, width * 0.84, width * 0.68])
	if depth <= 0:
		return into
	var side := 1.0 if rng.randf() < 0.5 else -1.0
	branches(to, angle + side * rng.randf_range(0.12, 0.34), length * rng.randf_range(0.68, 0.82), width * 0.66, depth - 1, rng, into)
	branches(to, angle - side * rng.randf_range(0.36, 0.7), length * rng.randf_range(0.55, 0.74), width * 0.52, depth - 1, rng, into)
	if depth > 1:
		branches(mid, angle + side * rng.randf_range(0.6, 0.95), length * 0.5, width * 0.4, depth - 2, rng, into)
	return into


## Draws the branches of `branches()`: an optional ink edge, the bark with a lit side, snow along the top of the flat ones.
static func draw_branches(ci, limbs: Array, bark: Color, snow := Color(0, 0, 0, 0), ink := Color(0, 0, 0, 0)) -> void:
	if ink.a > 0.0:
		for l: Array in limbs:
			_limb(ci, l, 1.0, ink)
	for l: Array in limbs:
		_limb(ci, l, 0.0, bark)
	for l: Array in limbs:
		var n: Vector2 = (l[1] - l[0]).orthogonal().normalized()
		if n.x > 0.0:
			n = -n
		if float(l[2]) > 1.6:   # light from the left
			ci.draw_line(l[0] + n * float(l[2]) * 0.28, l[1] + n * float(l[3]) * 0.28, bark.lightened(0.2), float(l[3]) * 0.3)
		var dir: Vector2 = (l[1] - l[0]).normalized()
		if snow.a > 0.0 and absf(dir.x) > 0.35:
			ci.draw_line(l[0] + Vector2(0, -float(l[2]) * 0.5), l[1] + Vector2(0, -float(l[3]) * 0.5), snow, maxf(0.7, float(l[3]) * 0.45))


static func _limb(ci, l: Array, grow: float, col: Color) -> void:
	var n: Vector2 = (l[1] - l[0]).orthogonal().normalized()
	var a := n * (float(l[2]) * 0.5 + grow)
	var b := n * (float(l[3]) * 0.5 + grow)
	ci.draw_colored_polygon(PackedVector2Array([l[0] + a, l[1] + b, l[1] - b, l[0] - a]), col)


## A whole bare tree standing on `base`, about `h` tall.
static func bare_tree(ci, base: Vector2, h: float, rng: RandomNumberGenerator, bark := BARK, snow := Color(0, 0, 0, 0)) -> void:
	var limbs := branches(base, -PI / 2.0 + rng.randf_range(-0.05, 0.05), h * 0.36, maxf(2.5, h * 0.05), 4, rng)
	draw_branches(ci, limbs, bark, snow)


## The ground cut away under a floor, like a slice of earth in a diorama: `top` is the surface material's
## colour band (grass, sand, tiles...) already drawn above `r`; this fills `r` with soil strata that get
## darker with depth, pebbles, roots and the odd buried thing.
static func soil(ci, r: Rect2, seed_value := 0, dirt := Color("7a5a3e"), roots := true) -> void:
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


static func tree(ci, x: float, base_y: float, size: float, leaf := LEAF, seed_value := 0) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var trunk_w := maxf(2.0, roundf(size * 0.22))
	ground_shadow(ci, x - size, x + size, base_y, 0.4)
	trunk(ci, Vector2(x, base_y), size * 1.3, trunk_w)
	canopy(ci, Vector2(x, base_y - size * 1.45), size, leaf, rng)


## A trunk standing on `base`, forking into two limbs at the top so it runs up into a canopy.
static func trunk(ci, base: Vector2, h: float, w: float, col := BARK) -> void:
	var top := base + Vector2(0, -h)
	var fork := base + Vector2(0, -h * 0.72)
	for side: float in [-1.0, 1.0]:
		var tip := top + Vector2(side * h * 0.2, -h * 0.05)
		_limb(ci, [fork, tip, w * 0.7, w * 0.4], 0.8, col.darkened(0.5))
		_limb(ci, [fork, tip, w * 0.7, w * 0.4], 0.0, col)
	var shape := PackedVector2Array([base + Vector2(-w * 0.75, 0), fork + Vector2(-w * 0.45, 0), top + Vector2(-w * 0.35, 0),
			top + Vector2(w * 0.35, 0), fork + Vector2(w * 0.45, 0), base + Vector2(w * 0.75, 0)])
	poly(ci, shape, col, col.darkened(0.5))
	ci.draw_line(base + Vector2(-w * 0.3, -1), top + Vector2(-w * 0.15, 0), col.lightened(0.2), w * 0.2)
	ci.draw_line(base + Vector2(w * 0.4, -1), top + Vector2(w * 0.2, 0), col.darkened(0.25), w * 0.25)


## A leafy crown around `center`, with no trunk (for big trees drawn by hand): overlapping boughs with a scalloped
## edge, dark underneath and sunlit at the upper left, speckled with leaves.
## `rng` is a RandomNumberGenerator or an int seed.
static func canopy(ci, center: Vector2, size: float, leaf := LEAF, rng: Variant = 0) -> void:
	if rng is int:
		var seeded := RandomNumberGenerator.new()
		seeded.seed = rng
		rng = seeded
	# One bough in the middle and a ring around it, so the crown is always one full, round shape.
	var boughs: Array[Vector3] = [Vector3(center.x, center.y - size * 0.1, size * 0.72)]
	for i in 8:
		var a: float = i * TAU / 8.0 + rng.randf_range(-0.25, 0.25)
		var d: float = size * rng.randf_range(0.5, 0.72)
		boughs.append(Vector3(center.x + cos(a) * d * 1.08, center.y - size * 0.1 + sin(a) * d * 0.78, size * rng.randf_range(0.34, 0.48)))
	boughs.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.y > b.y)   # the upper ones in front, catching the light
	var ink := leaf.darkened(0.62)
	var edge := maxf(size * 0.1, 1.6)
	for b in boughs:
		ci.draw_circle(Vector2(b.x, b.y), b.z + 1.2, ink)
		for k in 11:   # leaves breaking up the outline
			var at := Vector2(b.x, b.y) + Vector2.from_angle(k * TAU / 11.0 + b.x) * b.z
			_leaf_dab(ci, at, edge + 1.2, ink)
	for b in boughs:
		var high := clampf((center.y + size * 0.6 - b.y) / (size * 1.4), 0.0, 1.0)
		var base := leaf.darkened(0.42).lerp(leaf.darkened(0.12), high)
		var at := Vector2(b.x, b.y)
		ci.draw_circle(at, b.z, base)
		for k in 11:
			_leaf_dab(ci, at + Vector2.from_angle(k * TAU / 11.0 + b.x) * b.z, edge, base)
		ci.draw_circle(at + Vector2(-b.z * 0.14, -b.z * 0.18), b.z * 0.76, base.lerp(leaf, 0.55))
		ci.draw_circle(at + Vector2(-b.z * 0.26, -b.z * 0.32), b.z * 0.5, leaf.lerp(leaf.lightened(0.16), high))
		for k in 14:   # clumps of leaves: light ones on the sunny side, dark ones underneath
			var off: Vector2 = Vector2.from_angle(rng.randf() * TAU) * b.z * sqrt(rng.randf()) * 0.94
			var sun := clampf(0.5 - (off.x * 0.45 + off.y) / b.z * 0.7, 0.0, 1.0)
			_leaf_dab(ci, at + off, edge * rng.randf_range(0.5, 0.95),
					leaf.darkened(0.34).lerp(leaf.lightened(0.26 + 0.1 * high), sun))


## A small clump of leaves: a cheap five-sided dab.
static func _leaf_dab(ci, at: Vector2, r: float, col: Color) -> void:
	var turn := at.x * 0.7 + at.y
	var pts := PackedVector2Array()
	for k in 5:
		pts.append(at + Vector2.from_angle(turn + k * TAU / 5.0) * r)
	ci.draw_colored_polygon(pts, col)


static func bush(ci, at: Vector2, w: float, leaf := LEAF) -> void:
	var count := maxi(2, int(w / 7.0))
	var r := w / count * 0.8
	ground_shadow(ci, at.x - w * 0.6, at.x + w * 0.6, at.y, 0.3)
	for i in count:
		var p := at + Vector2(-w / 2.0 + (i + 0.5) * w / count, -3.0 - (i % 2) * 2.0)
		ci.draw_circle(p, r + 1.0, leaf.darkened(0.55))
	for i in count:
		var p := at + Vector2(-w / 2.0 + (i + 0.5) * w / count, -3.0 - (i % 2) * 2.0)
		ci.draw_circle(p, r, leaf.darkened(0.22))
		ci.draw_circle(p + Vector2(-0.6, -1.2), r * 0.72, leaf.darkened(0.04))
		ci.draw_circle(p + Vector2(-1, -2.4), r * 0.42, leaf.lightened(0.14))
		for k in 5:
			_leaf_dab(ci, p + Vector2.from_angle(k * 2.4 + i) * r * (0.45 + 0.1 * k), maxf(r * 0.16, 0.8),
					leaf.lightened(0.24) if k % 2 else leaf.darkened(0.32))


static func picket_fence(ci, x0: float, x1: float, base_y: float, h := 10.0, col := TRIM) -> void:
	var shade := col.darkened(0.25)
	ci.draw_rect(Rect2(x0, base_y - h * 0.75, x1 - x0, 2), shade)
	ci.draw_rect(Rect2(x0, base_y - h * 0.3, x1 - x0, 2), shade)
	var x := x0
	while x < x1 - 2:
		var pts := PackedVector2Array([Vector2(x, base_y), Vector2(x, base_y - h + 2), Vector2(x + 1.5, base_y - h),
				Vector2(x + 3, base_y - h + 2), Vector2(x + 3, base_y)])
		poly(ci, pts, col, shade.darkened(0.3))
		x += 5.0


static func window(ci, r: Rect2, trim := TRIM, shutters := Color(0, 0, 0, 0)) -> void:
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
	ci.draw_rect(Rect2(glass.position, Vector2(glass.size.x, 1)), Color(0.05, 0.05, 0.2, 0.45))   # set back in its frame
	ci.draw_rect(Rect2(glass.position, Vector2(1, glass.size.y)), Color(0.05, 0.05, 0.2, 0.3))
	ci.draw_rect(Rect2(r.position.x - 2, r.end.y, r.size.x + 4, 2), trim.darkened(0.1))   # sill
	ci.draw_rect(Rect2(r.position.x - 1, r.end.y + 2, r.size.x + 2, 2), Color(0.08, 0.04, 0.16, 0.22))   # its shadow


## A two-storey clapboard house standing on base_y, with x as its left edge.
## `palette` is an index into HOUSE_COLORS. `scale` shrinks the details for distant houses.
static func house(ci, x: float, base_y: float, w: float, h: float, palette: int, seed_value := 0,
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
static func deck(ci, r: Rect2, seed_value := 0, cast_shadow := true) -> void:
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


## A diagonal beam between two points.
static func beam(ci, a: Vector2, b: Vector2, w := 3.0, col := WOOD_DARK) -> void:
	ci.draw_line(a, b, OUTLINE, w + 2.0)
	ci.draw_line(a, b, col, w)


## A parked car seen from the side, nose to the right (mirror with `facing` = -1). `r` is its whole
## outline: the lower body fills the bottom 20 px and the cabin the top, inset from both ends.
static func car(ci, r: Rect2, paint: Color, facing := 1.0) -> void:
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
