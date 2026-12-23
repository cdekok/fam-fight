class_name SkyTraffic
extends Node2D
## Something crossing the sky now and then: a little red plane towing a banner with a family announcement, or a hot-air
## balloon shaped like a cheese. Each is painted once and only moved, so it costs next to nothing.

const HALF := 640.0
const MESSAGES := ["WIE DOET DE AFWAS?", "OMA KIJKT MEE!", "NIET OP DE BANK!", "MAM! HIJ BEGON!", "HUP FAM HUP!",
		"SCHOENEN UIT!", "WIE HET LAATST LACHT...", "ETEN IS KLAAR!"]
const EVERY := Vector2(14.0, 26.0)

var altitude := -205.0
var _wait := 3.0
var _craft: Node2D
var _prop: Node2D
var _speed := 0.0
var _t := 0.0
var _is_plane := true
var _next_plane := true


func _process(delta: float) -> void:
	_t += delta
	if _craft == null:
		_wait -= delta
		if _wait <= 0.0:
			_launch()
		return
	_craft.position.x += _speed * delta
	_craft.position.y = altitude + sin(_t * (1.1 if _is_plane else 0.5)) * (5.0 if _is_plane else 9.0)
	_craft.rotation = cos(_t * 1.1) * (0.025 if _is_plane else 0.04)
	if _prop:
		_prop.scale.y = sin(_t * 55.0)
	if absf(_craft.position.x) > HALF + 320.0:
		_craft.queue_free()
		_craft = null
		_prop = null
		_wait = randf_range(EVERY.x, EVERY.y)


func _launch() -> void:
	_is_plane = _next_plane
	_next_plane = not _next_plane
	_craft = Node2D.new()
	add_child(_craft)
	if not _is_plane:
		_speed = randf_range(12.0, 18.0)
		_craft.position = Vector2(-HALF * 0.75, altitude)
		_craft.modulate = Color(0.94, 0.97, 1.0)
		BakedArt.connect_painter(_craft, _paint_balloon)
		_craft.modulate.a = 0.0
		_craft.create_tween().tween_property(_craft, "modulate:a", 1.0, 1.5)
		return
	_speed = 62.0
	_craft.position = Vector2(-HALF - 40.0, altitude)
	BakedArt.connect_painter(_craft, _paint_plane, [MESSAGES.pick_random()])
	_prop = Node2D.new()
	_prop.position = Vector2(25, 0)
	_prop.draw.connect(func() -> void:
		_prop.draw_rect(Rect2(-1, -10, 2.4, 20), Color(0.15, 0.12, 0.18, 0.75)))
	_craft.add_child(_prop)


func _paint_plane(ci, message: String) -> void:
	var ink := MenuArt.INK
	var red := Color("e2483a")
	# The banner on its rope, trailing behind.
	var font := SuburbArt.heading_font()
	var w := font.get_string_size(message, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 22.0
	ci.draw_line(Vector2(-20, 0), Vector2(-52, -7), ink, 0.8)
	ci.draw_line(Vector2(-20, 0), Vector2(-52, 9), ink, 0.8)
	var top := PackedVector2Array()
	var bottom := PackedVector2Array()
	var steps := 18
	for i in steps + 1:
		var x := -52.0 - w * i / steps
		var y := sin(i * 0.8) * 1.6
		top.append(Vector2(x, -10 + y))
		bottom.append(Vector2(x, 12 + y))
	top.append(Vector2(-52.0 - w - 13.0, -8))   # a swallow tail
	top.append(Vector2(-52.0 - w - 5.0, 1))
	top.append(Vector2(-52.0 - w - 13.0, 13))
	bottom.reverse()
	top.append_array(bottom)
	ci.draw_colored_polygon(top, Color("fff6e0"))
	top.append(top[0])
	ci.draw_polyline(top, ink, 1.4)
	ci.draw_string(font, Vector2(-52.0 - w + 9.0, 7), message, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("c0392b"))
	# A stubby biplane.
	var body := PackedVector2Array([Vector2(24, -4), Vector2(25, 4), Vector2(14, 8), Vector2(-20, 3), Vector2(-26, -9),
			Vector2(-20, -10), Vector2(-14, -3), Vector2(6, -7), Vector2(18, -7)])
	ci.draw_colored_polygon(body, red)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(24, 0), Vector2(25, 4), Vector2(14, 8), Vector2(-20, 3),
			Vector2(-20, 0)]), red.darkened(0.25))
	body.append(body[0])
	ci.draw_polyline(body, ink, 1.6)
	ci.draw_circle(Vector2(3, -10), 5.0, ink)   # the pilot, scarf and all
	ci.draw_circle(Vector2(3, -10), 3.8, Color("f2c4a0"))
	ci.draw_rect(Rect2(1, -14.5, 7, 3), Color("6a4a2e"))
	ci.draw_line(Vector2(-1, -7), Vector2(-13, -11), Color("f2c94c"), 2.4)
	for y: float in [-15.0, 5.0]:
		ci.draw_rect(Rect2(2, y - 1, 20, 5), ink)
		ci.draw_rect(Rect2(3, y, 18, 3), Color("f2c94c"))
	ci.draw_line(Vector2(6, -11), Vector2(8, 5), ink, 1.0)
	ci.draw_line(Vector2(18, -11), Vector2(17, 5), ink, 1.0)
	ci.draw_circle(Vector2(12, 14), 3.6, ink)
	ci.draw_circle(Vector2(12, 14), 1.4, Color("d8dce4"))


func _paint_balloon(ci) -> void:
	var ink := MenuArt.INK
	var cheese := Color("f4b93a")
	for x: float in [-7.0, 7.0]:
		ci.draw_line(Vector2(x * 1.8, 20), Vector2(x, 41), ink, 1.0)
	ci.draw_circle(Vector2.ZERO, 27.5, ink)
	ci.draw_circle(Vector2.ZERO, 26.0, cheese.darkened(0.2))
	ci.draw_circle(Vector2(-3, -3), 22.5, cheese)
	ci.draw_circle(Vector2(-9, -11), 8.0, cheese.lightened(0.35))
	for hole: Vector3 in [Vector3(6, -9, 4), Vector3(-7, 5, 5), Vector3(11, 7, 3.2), Vector3(-15, -4, 2.6), Vector3(1, 15, 2.8)]:
		ci.draw_circle(Vector2(hole.x, hole.y), hole.z, cheese.darkened(0.32))
		ci.draw_circle(Vector2(hole.x + 0.8, hole.y + 0.9), hole.z * 0.75, cheese.darkened(0.16))
	ci.draw_rect(Rect2(-9, 40, 18, 12), ink)
	ci.draw_rect(Rect2(-7.6, 41.4, 15.2, 9.2), Color("a8743e"))
	ci.draw_rect(Rect2(-7.6, 44, 15.2, 1.2), Color("7e5228"))
	ci.draw_circle(Vector2(-3, 38), 3.2, ink)    # two mice enjoying the view
	ci.draw_circle(Vector2(-3, 38), 2.3, Color("b8b4c0"))
	ci.draw_circle(Vector2(4, 38), 3.2, ink)
	ci.draw_circle(Vector2(4, 38), 2.3, Color("d8cfc4"))
