class_name SuburbBackdrop
extends Node2D
## The Suburb Street background from concept_level: a banded sky with clouds, a hazy tree line,
## a row of houses behind picket fences, and the street that runs under the bridge.
## Each layer sits in a Parallax2D so the far layers move less as the camera follows the fight.
## World (0, 0) is the centre of the arena; the street runs across y ≈ 100–170.

const HORIZON := 30.0
const STREET_Y := 108.0
const HAZE := Color("cdeefa")   # the sky at the horizon

## Without parallax (the menus), the layers stay put.
@export var parallax := true

var _clouds: Node2D
var _cloud_drift := 0.0


func _ready() -> void:
	_layer(0.0, -30, _draw_sky)
	_clouds = _layer(0.08, -29, _draw_clouds)
	# Aerial perspective: the far hills and houses fade well into the sky; the street row fades a little
	# at the rooftops and not at all at the kerb.
	_layer(0.3, -28, _draw_far, SuburbArt.haze_material(HAZE, 0.62, 0.42, HORIZON - 10.0, HORIZON + 40.0))
	_layer(0.6, -27, _draw_street, SuburbArt.haze_material(HAZE, 0.28, 0.0, STREET_Y - 80.0, STREET_Y, 0.6))
	if parallax:
		var front := Node2D.new()
		front.z_index = 22
		front.modulate = Color(0.55, 0.62, 0.55)
		front.draw.connect(_draw_foreground.bind(front))
		add_child(front)


## Bushes and fence tops right in front of the camera along the bottom edge, darker and moving faster than
## the stage, for depth.
func _draw_foreground(ci: CanvasItem) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 55
	for j in 26:
		var x := -900.0 + j * 72.0 + rng.randf_range(-15, 15)
		var r := rng.randf_range(14, 24)
		var at := Vector2(x, 186 + rng.randf_range(0, 8))
		ci.draw_circle(at, r + 1.5, Color("1e3a1c"))
		ci.draw_circle(at, r, Color("3e7a34"))
		ci.draw_circle(at + Vector2(-r * 0.25, -r * 0.3), r * 0.6, Color("4f9040"))


func _process(delta: float) -> void:
	_cloud_drift += delta * 3.0
	_clouds.position.x = fmod(_cloud_drift, 400.0)


func _layer(scroll: float, z: int, painter: Callable, mat: Material = null) -> Node2D:
	var canvas := Node2D.new()
	canvas.material = mat
	canvas.draw.connect(painter.bind(canvas))
	if parallax:
		var layer := Parallax2D.new()
		layer.scroll_scale = Vector2(scroll, scroll)
		layer.z_index = z
		add_child(layer)
		layer.add_child(canvas)
	else:
		canvas.z_index = z
		add_child(canvas)
	return canvas


func _draw_sky(ci: CanvasItem) -> void:
	ci.draw_rect(Rect2(-1600, -1200, 3200, 1000), Color("5fb4ea"))
	SuburbArt.bands(ci, Rect2(-1600, -200, 3200, 260), Color("63b7ea"), Color("cdeefa"), 9)
	ci.draw_rect(Rect2(-1600, 60, 3200, 1200), Color("cdeefa"))


func _draw_clouds(ci: CanvasItem) -> void:
	# Drawn twice, 400 px apart, so the slow drift can wrap around.
	for repeat in [-800.0, -400.0, 0.0, 400.0]:
		SuburbArt.cloud(ci, Vector2(repeat - 120, -120), 1.0)
		SuburbArt.cloud(ci, Vector2(repeat + 60, -150), 0.7)
		SuburbArt.cloud(ci, Vector2(repeat + 210, -95), 1.3)
		SuburbArt.cloud(ci, Vector2(repeat + 330, -60), 0.6)


func _draw_far(ci: CanvasItem) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var haze := Color("cdeefa")
	# A hazy tree line on low hills.
	for i in 70:
		var x := -900.0 + i * 26.0 + rng.randf_range(-8, 8)
		var r := rng.randf_range(14, 26)
		ci.draw_circle(Vector2(x, HORIZON - r * 0.4), r, Color("8fc29b").lerp(haze, 0.35))
	for i in 90:
		var x := -900.0 + i * 20.0 + rng.randf_range(-6, 6)
		var r := rng.randf_range(9, 16)
		ci.draw_circle(Vector2(x, HORIZON + 6 - r * 0.3), r, Color("7db48a").lerp(haze, 0.3))
	ci.draw_rect(Rect2(-1000, HORIZON + 4, 2000, 600), Color("7db48a").lerp(haze, 0.3))
	# Distant houses, faded toward the sky colour.
	var x := -860.0
	var i := 0
	while x < 860.0:
		var w := rng.randf_range(30, 40)
		var h := rng.randf_range(16, 22)
		SuburbArt.house(ci, roundf(x), HORIZON + 30, roundf(w), roundf(h), i, 100 + i, 0.6)
		x += w + rng.randf_range(16, 40)
		i += 1
	ci.draw_rect(Rect2(-1000, HORIZON + 30, 2000, 600), Color("8cc47a").lerp(haze, 0.25))


func _lamp(ci: CanvasItem, x: float, base: float) -> void:
	ci.draw_rect(Rect2(x - 6, base, 14, 2), Color(0, 0, 0, 0.15))
	SuburbArt.box(ci, Rect2(x - 1, base - 46, 3, 46), Color("3d4450"))
	ci.draw_rect(Rect2(x, base - 45, 1, 44), Color("5d6470"))
	SuburbArt.box(ci, Rect2(x - 3, base - 4, 7, 4), Color("3d4450"))
	SuburbArt.beam(ci, Vector2(x + 1, base - 45), Vector2(x + 9, base - 47), 1, Color("3d4450"))
	SuburbArt.box(ci, Rect2(x + 6, base - 49, 7, 4), Color("3d4450"))
	ci.draw_rect(Rect2(x + 7, base - 46, 5, 2), Color("fff1b0"))


func _mailbox(ci: CanvasItem, x: float, base: float, i: int) -> void:
	SuburbArt.box(ci, Rect2(x, base - 12, 2, 12), SuburbArt.WOOD_DARK)
	var col: Color = [Color("3a5a8a"), Color("c0392b"), Color("2f4a3a"), Color("3a3a40")][i % 4]
	SuburbArt.box(ci, Rect2(x - 4, base - 18, 10, 7), col)
	ci.draw_rect(Rect2(x - 3, base - 17, 8, 1), col.lightened(0.3))
	if i % 2 == 0:
		SuburbArt.box(ci, Rect2(x + 5, base - 22, 2, 6), Color("e04040"))   # the flag is up


func _hydrant(ci: CanvasItem, x: float, base: float) -> void:
	ci.draw_rect(Rect2(x - 5, base, 12, 2), Color(0, 0, 0, 0.15))
	SuburbArt.box(ci, Rect2(x - 3, base - 10, 7, 10), Color("d8402e"))
	SuburbArt.box(ci, Rect2(x - 4, base - 12, 9, 3), Color("d8402e"))
	SuburbArt.box(ci, Rect2(x - 1, base - 14, 3, 3), Color("d8402e"))
	SuburbArt.box(ci, Rect2(x - 5, base - 8, 11, 3), Color("b8301e"))
	ci.draw_rect(Rect2(x - 2, base - 9, 1, 8), Color("ff7a5e"))


func _draw_street(ci: CanvasItem) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var base := STREET_Y - 30.0   # where the houses stand
	# Houses and trees in a row.
	var x := -760.0
	var i := 0
	while x < 760.0:
		var w := roundf(rng.randf_range(58, 76))
		var h := roundf(rng.randf_range(40, 48))
		SuburbArt.house(ci, roundf(x), base, w, h, i + 1, 200 + i, 0.85)
		var gap := roundf(rng.randf_range(34, 56))
		SuburbArt.tree(ci, x + w + gap / 2.0, base + 2, rng.randf_range(18, 24), SuburbArt.LEAF, 300 + i)
		x += w + gap
		i += 1
	# Front lawns, fences and bushes.
	ci.draw_rect(Rect2(-1000, base, 2000, STREET_Y - base), Color("7cc36a"))
	for j in 140:
		var gx := -980.0 + j * 14.0 + rng.randf_range(0, 8)
		ci.draw_rect(Rect2(roundf(gx), roundf(base + rng.randf_range(3, STREET_Y - base - 12)), 2, 1), Color("6aae5a"))
	SuburbArt.picket_fence(ci, -1000, 1000, base + 8, 9)
	for j in 30:
		SuburbArt.bush(ci, Vector2(-900.0 + j * 62.0 + rng.randf_range(-10, 10), base + 10), rng.randf_range(14, 22))
	# Sidewalk, curb and asphalt with a dashed centre line.
	var walk := STREET_Y - 10.0
	ci.draw_rect(Rect2(-1000, walk, 2000, 9), Color("cfcac0"))
	ci.draw_rect(Rect2(-1000, walk, 2000, 1), Color("e4e0d8"))
	for j in 125:
		ci.draw_rect(Rect2(-1000.0 + j * 16.0, walk + 1, 1, 8), Color("b4afa5"))
	ci.draw_rect(Rect2(-1000, STREET_Y - 1, 2000, 3), Color("a39e95"))
	# The asphalt darkens toward the camera: the far lane catches the sky's haze.
	SuburbArt.bands(ci, Rect2(-1000, STREET_Y + 2, 2000, 70), Color("6a6d75"), Color("53565e"), 7)
	ci.draw_rect(Rect2(-1000, STREET_Y + 2, 2000, 2), Color("4a4d55"))
	for j in 72:
		ci.draw_rect(Rect2(-1000.0 + j * 28.0, STREET_Y + 34, 13, 2), Color("e8c84a"))
	for j in 40:   # cracks and patches
		var p := Vector2(rng.randf_range(-950, 950), rng.randf_range(STREET_Y + 8, STREET_Y + 66)).floor()
		ci.draw_rect(Rect2(p, Vector2(rng.randi_range(3, 9), 1)), Color("50535b"))
	# The far side of the street: curb, sidewalk and a lawn with a fence (seen under the bridge).
	# Street furniture on the near sidewalk: lamp posts, mailboxes and a hydrant, with soft shadows.
	for j in 9:
		var lx := -880.0 + j * 220.0
		_lamp(ci, lx, walk + 6)
		_mailbox(ci, lx + 70.0, walk + 5, j)
		if j % 3 == 1:
			_hydrant(ci, lx + 140.0, walk + 7)
	ci.draw_rect(Rect2(-1000, STREET_Y + 72, 2000, 3), Color("a39e95"))
	ci.draw_rect(Rect2(-1000, STREET_Y + 75, 2000, 9), Color("cfcac0"))
	ci.draw_rect(Rect2(-1000, STREET_Y + 84, 2000, 400), Color("7cc36a"))
	SuburbArt.picket_fence(ci, -1000, 1000, STREET_Y + 104, 14)
	for j in 24:
		SuburbArt.bush(ci, Vector2(-900.0 + j * 80.0 + rng.randf_range(-10, 10), STREET_Y + 108), rng.randf_range(20, 30))
