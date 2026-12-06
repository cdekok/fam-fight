class_name SunLight
extends Node2D
## Soft light shafts falling across the stage from the sun, slowly shimmering, plus a warm glow
## near the light source. Drawn additively over the scenery and the fighters (but under the HUD),
## so the whole stage feels lit rather than flat.

## Where the light comes from (world space, usually off the top of the screen).
@export var origin := Vector2(-420, -300)
## The direction the shafts point (they fan out around it).
@export var direction := Vector2(0.62, 1.0)
@export var color := Color(1.0, 0.92, 0.7)
@export var strength := 0.10
@export var shafts := 7
@export var length := 900.0

var _t := 0.0


func _ready() -> void:
	z_index = 25
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = add


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	var dir := direction.normalized()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in shafts:
		var spread := (float(i) / maxf(1.0, shafts - 1) - 0.5) * 0.7
		var a := dir.rotated(spread + rng.randf_range(-0.04, 0.04))
		var width := rng.randf_range(18.0, 55.0)
		var pulse := 0.55 + 0.45 * sin(_t * rng.randf_range(0.25, 0.6) + rng.randf() * TAU)
		var alpha := strength * pulse * rng.randf_range(0.5, 1.0)
		var side := a.orthogonal()
		var near := origin + a * 60.0
		var far := origin + a * length
		var points := PackedVector2Array([near - side * width * 0.25, near + side * width * 0.25,
				far + side * width, far - side * width])
		var c0 := Color(color, alpha)
		var c1 := Color(color, 0.0)
		draw_polygon(points, PackedColorArray([c0, c0, c1, c1]))
	# The glow of the sun itself, a few soft rings.
	for k in 5:
		draw_circle(origin, 220.0 - k * 38.0, Color(color, strength * 0.35))
