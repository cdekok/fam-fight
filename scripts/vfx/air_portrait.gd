class_name AirPortrait
extends Node2D
## What Grandma's taunt paints in the air in front of her: a stick figure of the nearest opponent, out cold. It grows
## stroke by stroke along with her brush (Taunts.STROKES), hangs there while she admires it, and fades. Only for show.

const FADE := 0.35

var _painter: Fighter
var _color := Color.WHITE
var _round := 0           # which time through the taunt this one belongs to (holding the button starts a new one)
var _t := 0.0             # beats into it
var _gone := 0.0


static func start(painter: Fighter) -> void:
	var p := AirPortrait.new()
	p._painter = painter
	p._color = painter.stats.vfx_color
	p._round = p._rounds()
	var best := INF
	for node in painter.get_tree().get_nodes_in_group("fighters"):
		var other := node as Fighter
		if other == null or other == painter or not other.alive or other.torso == null:
			continue
		var gap := other.torso.global_position.distance_to(painter.torso.global_position)
		if gap < best:
			best = gap
			p._color = other.color
	p.z_index = 22
	painter.get_parent().add_child(p)
	p._follow()


func _rounds() -> int:
	return int(_painter._taunt_time / Taunts.BEAT / Taunts.beats("paint"))


func _follow() -> void:
	var at := Taunts.PORTRAIT_AT * _painter._s
	global_position = _painter.torso.global_position + Vector2(at.x * _painter.facing, -at.y)
	scale = Vector2(_painter.facing, 1.0) * _painter._s


func _process(delta: float) -> void:
	if _gone <= 0.0 and is_instance_valid(_painter) and _painter.is_taunting() and _rounds() == _round:
		_follow()
		_t = fposmod(_painter._taunt_time / Taunts.BEAT, float(Taunts.beats("paint")))
	else:   # done, or interrupted: it drips away
		_gone += delta
		position.y += 30.0 * delta
		modulate.a = 1.0 - _gone / FADE
		if _gone >= FADE:
			queue_free()
	queue_redraw()


func _draw() -> void:
	var done: Array[PackedVector2Array] = []
	for stroke: Array in Taunts.STROKES:
		var u := clampf((_t - float(stroke[0])) / (float(stroke[1]) - float(stroke[0])), 0.0, 1.0)
		if u <= 0.0:
			break
		var line := PackedVector2Array()
		var steps := maxi(ceili(24.0 * u), 1)
		for i in steps + 1:
			var at := Taunts.along(stroke[2], u * i / steps)
			line.append(Vector2(at.x, -at.y))
		done.append(line)
	# A canvas of light behind the face, so the eyes show on any background.
	if not done.is_empty() and _t > float(Taunts.STROKES[0][1]):
		draw_colored_polygon(done[0], Color(1.0, 0.98, 0.92, 0.9 * clampf((_t - float(Taunts.STROKES[0][1])) * 3.0, 0.0, 1.0)))
	for i in done.size():
		if not _on_face(i):
			_line(done[i], 2.9, Vfx.INK)
	for i in done.size():
		_line(done[i], 1.0 if _on_face(i) else 1.6, Vfx.INK if _on_face(i) else _color.lightened(0.1))


func _on_face(stroke: int) -> bool:
	return stroke >= Taunts.PORTRAIT_FACE[0] and stroke <= Taunts.PORTRAIT_FACE[1]


func _line(points: PackedVector2Array, width: float, col: Color) -> void:
	draw_polyline(points, col, width, true)
	draw_circle(points[0], width / 2.0, col)
	draw_circle(points[-1], width / 2.0, col)
