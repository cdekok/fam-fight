class_name MenuCard
extends Control
## The card the overlay menus (pause, settings) sit on, in the title screen's style: a slow sunburst
## behind it, a glossy navy panel with the portraits' ink-and-gold double frame, the title in bouncing
## logo letters across the top edge, and a blue-and-gold bar with bobbing arrows behind the selected row.
## It pops in when added. Put the menu's labels in it as children; set `selected` to the selected row's
## rect (local coordinates) or an empty Rect2 for none.

## The mouse is over row `index` of `rows`, or clicked it: `dir` is -1 for the left half of its value or a right-click.
signal row_hovered(index: int)
signal row_clicked(index: int, dir: int)

const FILL := Color(0.07, 0.08, 0.18, 0.96)
const HEADER := Color(0.12, 0.2, 0.42, 0.55)

var title := ""
var rows: Array[Rect2] = []       # the menu's rows, for the mouse
var value_x := 0.0                # where the rows' values start, up to the right edge
var hints: Array = []             # [key, what it does] pairs along the bottom
var selected := Rect2():
	set(value):
		if value != selected:
			selected = value
			_bump = 1.0
var _t := 0.0
var _bump := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	pivot_offset = size / 2.0
	scale = Vector2.ONE * 0.85
	modulate.a = 0.0
	var tween := create_tween()
	tween.tween_property(self, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(self, "modulate:a", 1.0, 0.12)


func _process(delta: float) -> void:
	_t += delta
	_bump = maxf(_bump - delta * 5.0, 0.0)
	queue_redraw()


## In _input, as the full-screen Controls over and under the card would swallow the mouse. A click never reaches the
## screen underneath.
func _input(event: InputEvent) -> void:
	if rows.is_empty() or not event is InputEventMouse:
		return
	var at := (make_input_local(event) as InputEventMouse).position
	var index := rows.find_custom(func(r: Rect2) -> bool: return r.has_point(at))
	if event is InputEventMouseMotion:
		if index >= 0:
			row_hovered.emit(index)
		return
	var click := event as InputEventMouseButton
	if not click or not click.pressed or click.button_index not in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		return
	get_viewport().set_input_as_handled()
	if index >= 0:
		var left_half := at.x >= value_x and at.x < (value_x + size.x) / 2.0
		row_clicked.emit(index, -1 if click.button_index == MOUSE_BUTTON_RIGHT or left_half else 1)


## Text in the menus' style: the chunky heading font with a thick ink outline.
static func style_label(label: Label, font_size: int, color: Color) -> void:
	label.add_theme_font_override("font", SuburbArt.heading_font())
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", MenuArt.INK)
	label.add_theme_constant_override("outline_size", 4)


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var c := size / 2.0
	MenuArt.sunburst(self, c, size.length() * 0.75, 24, _t * 0.15, Color(1.0, 0.85, 0.4, 0.0),
			Color(1.0, 0.92, 0.55, 0.09))
	# Drop shadow, then the panel with a thick ink edge and a thin gold inner line.
	_box(Rect2(r.position + Vector2(0, 5), r.size).grow(1), Color(MenuArt.INK, 0.7), Color.TRANSPARENT, 0, 8)
	_box(r, FILL, MenuArt.INK, 3, 7)
	draw_rect(Rect2(4, 4, size.x - 8, 20), HEADER)
	draw_rect(Rect2(4, 24, size.x - 8, 1), Color(MenuArt.GOLD, 0.35))
	_box(r.grow(-4), Color.TRANSPARENT, MenuArt.GOLD, 1, 4)
	draw_rect(Rect2(10, 5, size.x - 20, 1), Color(1, 1, 1, 0.14))
	if selected.has_area():
		_draw_selection()
	if hints:
		MenuArt.key_hints(self, c.x, size.y - 11.0, hints)
	if title != "":
		var shine := fmod(_t * 0.45, 1.6) - 0.3
		MenuArt.logo_text(self, Vector2(c.x, 2), title, 24, _t, 1.5, shine)


func _draw_selection() -> void:
	var s := selected.grow(_bump * 1.5)
	_box(Rect2(s.position + Vector2(0, 2), s.size), Color(MenuArt.INK, 0.6), Color.TRANSPARENT, 0, 4)
	_box(s, MenuArt.LOGO_BLUE, MenuArt.GOLD, 1, 4)
	draw_rect(Rect2(s.position.x + 4, s.position.y + 2, s.size.x - 8, 1), Color(1, 1, 1, 0.25))
	# Gold arrows either side, bobbing inwards.
	var nudge := 2.0 + sin(_t * 7.0) * 1.5
	var mid := s.get_center().y
	for side in [-1.0, 1.0]:
		var tip_x: float = (s.position.x - nudge) if side < 0.0 else (s.end.x + nudge)
		var back: float = tip_x + side * 9.0
		var points := PackedVector2Array([Vector2(tip_x, mid), Vector2(back, mid - 6), Vector2(back, mid + 6)])
		var outline := PackedVector2Array([points[0], points[1], points[2], points[0]])
		draw_colored_polygon(points, MenuArt.GOLD)
		draw_polyline(outline, MenuArt.INK, 1.5)


func _box(r: Rect2, fill: Color, border: Color, width: int, radius: int) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.draw_center = fill.a > 0.0
	style.border_color = border
	style.set_border_width_all(width)
	style.set_corner_radius_all(radius)
	style.anti_aliasing = true
	style.draw(get_canvas_item(), r)
