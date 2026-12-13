class_name SwingTrail
extends Node2D
## A smear behind a fast-moving fist, foot or weapon tip: a tapering ribbon through the point's recent
## positions, white at the head fading to the fighter's colour. Call `emitting = true` while the
## swing is live; the ribbon keeps shrinking after it stops and is drawn in world space.

const MAX_POINTS := 8
const POINT_LIFE := 0.09
const MIN_SPEED := 120.0   # px/s: a slow-moving point leaves no trail

var target: Callable          # returns the point to trace, in global coordinates
var color := Color.WHITE
var width := 4.0
var emitting := false

var _points: Array[Vector2] = []
var _ages: Array[float] = []


func _ready() -> void:
	top_level = true
	z_index = 2
	global_position = Vector2.ZERO


func _physics_process(delta: float) -> void:
	if _points.is_empty() and not emitting:
		return   # nothing to show (most of the time): don't redraw an empty trail every tick
	for i in _ages.size():
		_ages[i] += delta
	while not _ages.is_empty() and _ages[0] > POINT_LIFE:
		_ages.pop_front()
		_points.pop_front()
	if emitting and target.is_valid():
		var p: Vector2 = target.call()
		if _points.is_empty() or _points[-1].distance_to(p) > MIN_SPEED * delta:
			_points.append(p)
			_ages.append(0.0)
			if _points.size() > MAX_POINTS:
				_points.pop_front()
				_ages.pop_front()
	queue_redraw()


func _draw() -> void:
	var n := _points.size()
	if n < 2:
		return
	# Build the ribbon: offset each point sideways by a width that tapers toward the tail.
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in n:
		var dir := (_points[mini(i + 1, n - 1)] - _points[maxi(i - 1, 0)]).normalized()
		var normal := dir.orthogonal()
		var k := float(i) / float(n - 1)            # 0 = tail, 1 = head
		var w := width * k * (1.0 - _ages[i] / POINT_LIFE)
		left.append(_points[i] + normal * w * 0.5)
		right.append(_points[i] - normal * w * 0.5)
	var outer := left.duplicate()
	right.reverse()
	outer.append_array(right)
	if outer.size() >= 3 and not Geometry2D.triangulate_polygon(outer).is_empty():
		draw_colored_polygon(outer, Color(color, 0.55))
	# A bright core line.
	var core := PackedVector2Array(_points.slice(n / 2))
	if core.size() >= 2:
		draw_polyline(core, Color(1, 1, 1, 0.85), 1.0)
