class_name ControlsPanel
extends PanelContainer
## A table of every action with its keyboard keys (P1 / P2) and gamepad button.

const ROWS := [
	["Move / aim", "A D", "Left Right", "Left stick"],
	["Jump (hold = higher)", "W", "Up", "A"],
	["Duck (hold = lie down)", "S", "Down", "Stick down"],
	["Punch / use weapon", "F", ".", "X"],
	["Kick", "G", "/", "B"],
	["Pick up / throw (dizzy people too)", "R", ",", "Y"],
	["Block", "H", ";", "RB"],
	["Special (full meter)", "T", "'", "LB"],
	["Taunt", "E", "L", "RT"],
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
	for row: Array in ROWS:
		for i in row.size():
			grid.add_child(_cell(row[i], Color.WHITE if i == 0 else Color("a8d8ff"), i > 0))


func _cell(text: String, color: Color, centered: bool) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", FONT_SIZE)
	label.add_theme_color_override("font_color", color)
	if centered:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label
