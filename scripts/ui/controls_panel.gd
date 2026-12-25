class_name ControlsPanel
extends PanelContainer
## A table of every action with its keyboard keys (P1 / P2) and gamepad button.

const ROWS := [   # what it says, and the actions
	["Move / aim", ["left", "right"]],
	["Jump (hold = higher)", ["jump"]],
	["Duck (hold = lie down)", ["down"]],
	["Punch / use weapon", ["attack"]],
	["Kick", ["kick"]],
	["Pick up / throw (dizzy people too)", ["pickup"]],
	["Block", ["block"]],
	["Special (full meter)", ["special"]],
	["Taunt", ["taunt"]],
]
const HEADER := ["", "P1 keys", "P2 keys", "Gamepad"]
const FONT_SIZE := 8


func _ready() -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.1, 0.16, 0.85)
	style.border_color = Color("f2c94c")
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	style.set_content_margin_all(5)
	add_theme_stylebox_override("panel", style)
	var grid := GridContainer.new()
	grid.columns = HEADER.size()
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 0)
	add_child(grid)
	for i in HEADER.size():
		grid.add_child(_cell(HEADER[i], Color("f2c94c"), i > 0))
	var cells: Array[Label] = []
	for row: Array in ROWS:
		grid.add_child(_cell(row[0], Color.WHITE, false))
		for i in 3:
			cells.append(_cell("", Color("a8d8ff"), true))
			grid.add_child(cells[-1])
	var fill := func() -> void:
		for i in cells.size():
			cells[i].text = _keys(ROWS[i / 3][1], i % 3)
		reset_size()
	fill.call()
	InputManager.controls_changed.connect(fill)


## The names of the keys of a player (0 or 1) or of the gamepad's buttons (2) for these actions.
func _keys(actions: Array, column: int) -> String:
	if column == 2:
		return "Left stick" if actions.size() > 1 else InputManager.button_name(actions[0])
	return " ".join(actions.map(func(action: String) -> String: return InputManager.key_name(column, action)))


func _cell(text: String, color: Color, centered: bool) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", FONT_SIZE)
	label.add_theme_color_override("font_color", color)
	if centered:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label


## The table on its own over a darkened screen, hidden until it is asked for.
static func overlay(view: Vector2) -> Control:
	var over := Control.new()
	over.size = view
	over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	over.visible = false
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.03, 0.08, 0.7)
	shade.size = view
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	over.add_child(shade)
	var table := ControlsPanel.new()
	table.mouse_filter = Control.MOUSE_FILTER_IGNORE
	table.scale = Vector2.ONE * 1.6
	table.resized.connect(func() -> void: table.position = (view - table.size * table.scale) / 2.0)
	over.add_child(table)
	var hints := Control.new()
	hints.size = view
	hints.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hints.draw.connect(func() -> void:
		MenuArt.key_hints(hints, view.x / 2.0, view.y - 14.0, [["Esc / B", "Back"]], 9))
	over.add_child(hints)
	return over
