class_name BakedArt
extends RefCounted
## Draws a painter's scenery as one mesh instead of hundreds of separate draw calls.
##
## Godot batches only runs of the same kind of command: rects with rects, quads with quads. Every polygon,
## circle and polyline is a draw call of its own, and each one also breaks the run of rects around it. A
## painted stage layer (houses, trees, fences) easily came to 2000+ draw calls a frame, which the Steam
## Deck's CPU can't keep up with. A BakedArt stands in for the CanvasItem while the painter runs: it takes the
## same draw_* calls, builds exactly the triangles Godot would have built for them (the same 64-segment
## circles, the same mitred polyline strips, the same polygon triangulation) and hands them to the canvas
## as one mesh. It looks the same, but it is one draw call.
##
## What it can't rebuild exactly (text, hairlines with a negative width, antialiased shapes) goes straight
## to the canvas, in order, between mesh pieces.
##
## Use `BakedArt.connect_painter(canvas, painter)` instead of `canvas.draw.connect(painter.bind(canvas))`. A canvas
## that animates (redrawn every frame) is drawn directly while it moves and baked again once it is still.
## The painter gets the BakedArt as its `ci`, so painters and the helpers they call must leave `ci` untyped.

const CIRCLE_SEGMENTS := 64   # as in Godot's canvas_item_add_ellipse()
## A canvas redrawn again within this many frames is animating: it is drawn directly (rebuilding its mesh
## every frame would cost more than the draw calls it saves) until it has been still this long, then baked.
const QUIET_FRAMES := 8

static var _unit_circle := PackedVector2Array()

var _xf := Transform2D.IDENTITY
var _verts := PackedVector2Array()   # the current run of triangles, already transformed
var _cols := PackedColorArray()
var _ops: Array = []                  # [mesh] or [method, args, transform], in draw order


## Draws `painter(ci, ...extra)` on `canvas`, baked into a mesh whenever the canvas is standing still (scenery,
## a prop between hits, a towel lying on the floor) and drawn directly while it's being redrawn every frame.
static func connect_painter(canvas: CanvasItem, painter: Callable, extra: Array = []) -> void:
	var state := {"last": -1000000, "bake": false, "waiting": false}
	canvas.draw.connect(func() -> void:
		var frame := Engine.get_process_frames()
		var still: bool = frame - int(state.last) > QUIET_FRAMES
		state.last = frame
		if still or state.bake:
			state.bake = false
			paint(canvas, painter, extra)
		else:
			canvas.remove_meta(&"baked_meshes")
			painter.callv([canvas] + extra)
			if not state.waiting:
				_bake_when_still(canvas, state))


## Waits until `canvas` hasn't been redrawn for QUIET_FRAMES, then redraws it baked.
static func _bake_when_still(canvas: CanvasItem, state: Dictionary) -> void:
	state.waiting = true
	var tree := canvas.get_tree()
	while true:
		await tree.process_frame
		if not is_instance_valid(canvas):
			return
		if Engine.get_process_frames() - int(state.last) > QUIET_FRAMES:
			break
	state.waiting = false
	state.bake = true
	canvas.queue_redraw()


## Runs `painter(recorder, ...extra)` and draws the result on `canvas`. Call it from inside a draw callback.
static func paint(canvas: CanvasItem, painter: Callable, extra: Array = []) -> void:
	var rec := BakedArt.new()
	painter.callv([rec] + extra)
	rec._replay(canvas)


## Runs `painter(recorder)` once and returns its triangles as one mesh, to draw again and again with draw_mesh()
## (a shape that only moves, like a hat's pompom). The painter may only use what BakedArt turns into triangles.
static func mesh_of(painter: Callable) -> ArrayMesh:
	var rec := BakedArt.new()
	painter.call(rec)
	rec._flush()
	assert(rec._ops.size() == 1 and rec._ops[0].size() == 1, "mesh_of: the painter drew something that can't be baked")
	return rec._ops[0][0]


# --- The CanvasItem drawing API ----------------------------------------------------

func draw_set_transform(position: Vector2, rotation := 0.0, scale := Vector2.ONE) -> void:
	_xf = Transform2D(rotation, scale, 0.0, position)


func draw_set_transform_matrix(xform: Transform2D) -> void:
	_xf = xform


func draw_rect(rect: Rect2, color: Color, filled := true, width := -1.0, antialiased := false) -> void:
	if antialiased:
		_pass("draw_rect", [rect, color, filled, width, antialiased])
		return
	var r := rect.abs()
	if filled:
		_quad(r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y), color)
	elif width >= r.size.x or width >= r.size.y:
		var g := r.grow(0.5 * width)
		_quad(g.position, Vector2(g.end.x, g.position.y), g.end, Vector2(g.position.x, g.end.y), color)
	elif width < 0.0:
		_pass("draw_rect", [rect, color, filled, width, antialiased])
	else:
		_polyline(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end,
				Vector2(r.position.x, r.end.y), r.position]), color, width)


func draw_line(from: Vector2, to: Vector2, color: Color, width := -1.0, antialiased := false) -> void:
	if width < 0.0 or antialiased:
		_pass("draw_line", [from, to, color, width, antialiased])
		return
	var t := (from - to).orthogonal().normalized() * width * 0.5
	_quad(from + t, from - t, to - t, to + t, color)


func draw_circle(position: Vector2, radius: float, color: Color, filled := true, width := -1.0,
		antialiased := false) -> void:
	if antialiased:
		_pass("draw_circle", [position, radius, color, filled, width, antialiased])
	elif filled:
		_disc(position, radius, color)
	elif width >= 2.0 * radius:
		_disc(position, radius + 0.5 * width, color)
	elif width < 0.0:
		_pass("draw_circle", [position, radius, color, filled, width, antialiased])
	else:
		var points := PackedVector2Array()
		points.resize(CIRCLE_SEGMENTS + 1)
		for i in CIRCLE_SEGMENTS:
			var angle := i * TAU / CIRCLE_SEGMENTS
			points[i] = position + Vector2(cos(angle), sin(angle)) * radius
		points[CIRCLE_SEGMENTS] = points[0]
		_polyline(points, color, width)


func draw_arc(center: Vector2, radius: float, start_angle: float, end_angle: float, point_count: int,
		color: Color, width := -1.0, antialiased := false) -> void:
	var points := PackedVector2Array()
	points.resize(point_count)
	var delta := clampf(end_angle - start_angle, -TAU, TAU)
	for i in point_count:
		var theta := (i / (point_count - 1.0)) * delta + start_angle
		points[i] = center + Vector2(radius * cos(theta), radius * sin(theta))
	draw_polyline(points, color, width, antialiased)


func draw_polyline(points: PackedVector2Array, color: Color, width := -1.0, antialiased := false) -> void:
	if width < 0.0 or antialiased or points.size() < 2:
		_pass("draw_polyline", [points, color, width, antialiased])
		return
	_polyline(points, color, width)


func draw_colored_polygon(points: PackedVector2Array, color: Color, uvs := PackedVector2Array(),
		texture: Texture2D = null) -> void:
	if texture != null:
		_pass("draw_colored_polygon", [points, color, uvs, texture])
		return
	_polygon(points, PackedColorArray([color]))


func draw_polygon(points: PackedVector2Array, colors: PackedColorArray, uvs := PackedVector2Array(),
		texture: Texture2D = null) -> void:
	if texture != null:
		_pass("draw_polygon", [points, colors, uvs, texture])
		return
	_polygon(points, colors)


func draw_string(font: Font, pos: Vector2, text: String, alignment := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0,
		font_size := 16, modulate := Color.WHITE) -> void:
	_pass("draw_string", [font, pos, text, alignment, width, font_size, modulate])


func draw_string_outline(font: Font, pos: Vector2, text: String, alignment := HORIZONTAL_ALIGNMENT_LEFT,
		width := -1.0, font_size := 16, size := 1, modulate := Color.WHITE) -> void:
	_pass("draw_string_outline", [font, pos, text, alignment, width, font_size, size, modulate])


func draw_mesh(mesh: Mesh, texture: Texture2D, transform := Transform2D.IDENTITY, modulate := Color.WHITE) -> void:
	_pass("draw_mesh", [mesh, texture, transform, modulate])


func draw_texture(texture: Texture2D, position: Vector2, modulate := Color.WHITE) -> void:
	_pass("draw_texture", [texture, position, modulate])


func draw_texture_rect(texture: Texture2D, rect: Rect2, tile: bool, modulate := Color.WHITE,
		transpose := false) -> void:
	_pass("draw_texture_rect", [texture, rect, tile, modulate, transpose])


# --- Building the triangles -------------------------------------------------------

func _tri(a: Vector2, b: Vector2, c: Vector2, ca: Color, cb: Color, cc: Color) -> void:
	_verts.append(_xf * a)
	_verts.append(_xf * b)
	_verts.append(_xf * c)
	_cols.append(ca)
	_cols.append(cb)
	_cols.append(cc)


## A four-point primitive, split the way the renderer splits it (0-1-2, 0-2-3).
func _quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, color: Color) -> void:
	_tri(a, b, c, color, color, color)
	_tri(a, c, d, color, color, color)


## A filled circle: the same 64-segment fan as Godot's canvas_item_add_ellipse().
func _disc(center: Vector2, radius: float, color: Color) -> void:
	if _unit_circle.is_empty():
		for i in CIRCLE_SEGMENTS + 1:
			var angle := i * TAU / CIRCLE_SEGMENTS
			_unit_circle.append(Vector2(cos(angle), sin(angle)))
	var prev := center + _unit_circle[0] * radius
	for i in range(1, CIRCLE_SEGMENTS + 1):
		var p := center + _unit_circle[i] * radius
		_tri(center, prev, p, color, color, color)
		prev = p


func _polygon(points: PackedVector2Array, colors: PackedColorArray) -> void:
	if points.size() < 3:
		return
	var indices := Geometry2D.triangulate_polygon(points)
	if indices.is_empty():
		push_error("Invalid polygon data, triangulation failed.")
		return
	var single := colors.size() != points.size()
	var c0: Color = colors[0] if not colors.is_empty() else Color.WHITE
	for k in range(0, indices.size(), 3):
		var i := indices[k]
		var j := indices[k + 1]
		var l := indices[k + 2]
		if single:
			_tri(points[i], points[j], points[l], c0, c0, c0)
		else:
			_tri(points[i], points[j], points[l], colors[i], colors[j], colors[l])


## A polyline `width` wide: the same mitred triangle strip as Godot's canvas_item_add_polyline() (no antialiasing).
func _polyline(points: PackedVector2Array, color: Color, width: float) -> void:
	var count := points.size()
	var loop := points[0].is_equal_approx(points[count - 1])
	var first_dir := Vector2.ZERO
	for i in range(1, count):
		first_dir = (points[i] - points[i - 1]).normalized()
		if not first_dir.is_zero_approx():
			break
	var last_dir := Vector2.ZERO
	for i in range(count - 1, 0, -1):
		last_dir = (points[i] - points[i - 1]).normalized()
		if not last_dir.is_zero_approx():
			break
	var strip := PackedVector2Array()
	strip.resize(count * 2)
	var prev_dir := Vector2.ZERO
	for i in count:
		var is_first := i == 0
		var is_last := i == count - 1
		var dir := prev_dir
		if not is_last:
			dir = (points[i + 1] - points[i]).normalized()
			if dir.is_zero_approx():
				dir = prev_dir
		if is_first and loop:
			prev_dir = last_dir
		elif is_last and loop:
			prev_dir = first_dir
		var offset: Vector2
		if is_first and not loop:
			offset = first_dir.orthogonal()
		elif is_last and not loop:
			offset = last_dir.orthogonal()
		else:
			offset = _miter(dir, prev_dir)
		offset *= width * 0.5
		strip[i * 2] = points[i] + offset
		strip[i * 2 + 1] = points[i] - offset
		prev_dir = dir
	for i in strip.size() - 2:
		_tri(strip[i], strip[i + 1], strip[i + 2], color, color, color)


## Godot's compute_polyline_edge_offset_clamped(): the joint's offset, its length clamped to 3.
static func _miter(dir: Vector2, prev_dir: Vector2) -> Vector2:
	var length := 1.0
	var bisector := (prev_dir * dir.length() - dir * prev_dir.length()).normalized()
	var angle := atan2(bisector.cross(prev_dir), bisector.dot(prev_dir))
	var sin_angle := sin(angle)
	if not is_zero_approx(sin_angle) and not dir.is_equal_approx(prev_dir):
		length = clampf(1.0 / sin_angle, -3.0, 3.0)
	else:
		bisector = dir.orthogonal()
	if bisector.is_zero_approx():
		bisector = dir.orthogonal()
	return bisector * length


# --- Handing it to the canvas -------------------------------------------------------

## Something drawn straight on the canvas (with the transform it was drawn under), after the triangles so far.
func _pass(method: String, args: Array) -> void:
	_flush()
	_ops.append([method, args, _xf])


func _flush() -> void:
	if _verts.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _verts
	arrays[Mesh.ARRAY_COLOR] = _cols
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_ops.append([mesh])
	_verts = PackedVector2Array()
	_cols = PackedColorArray()


func _replay(canvas: CanvasItem) -> void:
	_flush()
	# The canvas only keeps the meshes' RIDs: hold on to the meshes until it is drawn again.
	var meshes: Array[ArrayMesh] = []
	for op: Array in _ops:
		if op.size() == 1:
			meshes.append(op[0])
	canvas.set_meta(&"baked_meshes", meshes)
	for op: Array in _ops:
		if op.size() == 1:
			canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
			canvas.draw_mesh(op[0], null)
		else:
			canvas.draw_set_transform_matrix(op[2])
			canvas.callv(op[0], op[1])
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
