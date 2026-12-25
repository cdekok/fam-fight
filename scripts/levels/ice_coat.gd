class_name IceCoat
extends Node2D
## The ice of an ice round (see SillyRounds): a frozen layer with icicles on every floor and platform of the stage, and
## falling snow. It is only for show; Fighter.grip_limit makes it slippery. The floors are found by looking straight
## down through the stage every few pixels, so it fits any level.

const STEP := 4.0
const THICK := 4.0
const LAYERS := 8                 # floors above each other, at most
const ICE := Color("a9e2fa")
const EDGE := Color("5aa7d6")
const SHINE := Color("f6fdff")

var level: Level
## The frozen stretches: {"points": PackedVector2Array (left to right), "body": what it is on, "at": where that was}.
var _runs: Array[Dictionary] = []
var _scanned := false
var _check := 0.0


func _ready() -> void:
	z_index = -2   # over the stage and the shadows, behind the fighters
	var snow := CPUParticles2D.new()
	var view := level.view_rect
	snow.position = Vector2(view.get_center().x, view.position.y - 10.0)
	snow.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	snow.emission_rect_extents = Vector2(view.size.x * 0.55, 4.0)
	snow.texture = _flake()
	snow.amount = 260
	snow.lifetime = 12.0
	snow.preprocess = 12.0
	snow.direction = Vector2(0.2, 1.0)
	snow.spread = 12.0
	snow.gravity = Vector2.ZERO
	snow.initial_velocity_min = 35.0
	snow.initial_velocity_max = 65.0
	snow.scale_amount_min = 0.12
	snow.scale_amount_max = 0.42   # of 16 units
	snow.color = Color(1, 1, 1, 0.95)
	add_child(snow)


## A round flake with a soft edge.
func _flake() -> GradientTexture2D:
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.7, 1.0])
	fade.colors = PackedColorArray([Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])
	var flake := GradientTexture2D.new()
	flake.gradient = fade
	flake.fill = GradientTexture2D.FILL_RADIAL
	flake.fill_from = Vector2(0.5, 0.5)
	flake.fill_to = Vector2(1.0, 0.5)
	flake.width = 16
	flake.height = 16
	return flake


func _physics_process(delta: float) -> void:
	if not _scanned:
		_scanned = true
		_scan()
		queue_redraw()
	_check -= delta
	if _check > 0.0:
		return
	_check = 0.25
	var left := _runs.filter(func(run: Dictionary) -> bool:   # what broke or moved away takes its ice along
		return is_instance_valid(run.body) and run.body.global_position.is_equal_approx(run.at))
	if left.size() != _runs.size():
		_runs = left
		queue_redraw()


func _scan() -> void:
	var view := level.view_rect
	var open: Array[Dictionary] = []   # the stretches that reach the previous column
	var x := view.position.x
	while x <= view.end.x:
		var next: Array[Dictionary] = []
		for hit in _floors(x, view):
			var run := {}
			for other in open:
				var last: Vector2 = other.points[-1]
				if other.body == hit.collider and absf(last.y - hit.position.y) < STEP * 1.5:
					run = other
			if run.is_empty():
				run = {"points": PackedVector2Array(), "body": hit.collider, "at": hit.collider.global_position}
				_runs.append(run)
			run.points.append(hit.position)
			next.append(run)
		open = next
		x += STEP
	_runs = _runs.filter(func(run: Dictionary) -> bool: return run.points.size() >= 3)


## The tops of everything solid and standing still in one column, from the sky down.
func _floors(x: float, view: Rect2) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var space := get_world_2d().direct_space_state
	var y := view.position.y - 20.0
	for i in LAYERS:
		var hit := space.intersect_ray(PhysicsRayQueryParameters2D.create(Vector2(x, y), Vector2(x, view.end.y), Fighter.WORLD_LAYER))
		if hit.is_empty():
			break
		y = hit.position.y + 6.0
		if hit.collider is not StaticBody2D or hit.collider is AnimatableBody2D or hit.normal.y > -0.5:
			continue
		var above := PhysicsPointQueryParameters2D.new()   # a seam inside the ground isn't a floor
		above.position = hit.position - Vector2(0, 3)
		above.collision_mask = Fighter.WORLD_LAYER
		if space.intersect_point(above, 1).is_empty():
			found.append(hit)
	return found


func _draw() -> void:
	for run in _runs:
		var top: PackedVector2Array = run.points
		var bottom := PackedVector2Array()
		for p in top:   # (the same shape every time: it depends only on the place)
			bottom.append(p + Vector2(0, THICK + 1.2 * sin(p.x * 0.31) + 0.8 * sin(p.x * 0.83)))
		for i in range(1, top.size() - 1):
			var k := hash(Vector2i(top[i])) % 100
			if k < 30:
				var at := bottom[i] - Vector2(0, 1)
				var tip := at + Vector2(0, 4.0 + k * 0.25)
				draw_colored_polygon(PackedVector2Array([at + Vector2(-2.6, 0), at + Vector2(2.6, 0), tip + Vector2(0, 1.5)]), EDGE)
				draw_colored_polygon(PackedVector2Array([at + Vector2(-1.6, 0), at + Vector2(1.6, 0), tip]), ICE)
		for i in top.size() - 1:
			draw_colored_polygon(PackedVector2Array([top[i], top[i + 1], bottom[i + 1], bottom[i]]), ICE)
		draw_polyline(bottom, EDGE, 1.0)
		draw_polyline(top, SHINE, 1.6)
		for i in range(0, top.size() - 2, 7):   # glints
			var g := top[i] + Vector2(1, 2.4)
			draw_line(g, g + Vector2(5, 0), Color(SHINE, 0.8), 0.8)
