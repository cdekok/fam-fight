class_name ControlsMenu
extends Control
## The overlay to change the controls, opened from the SettingsMenu: a row per action, with a column for P1's keys, P2's keys and
## the gamepad buttons (the same for every gamepad). Any player can drive it: the directions pick a cell, Punch / Enter / A
## changes it and then the next key or button is the new one. One that was in use already swaps places
## (InputManager.set_key / set_button). Kick or Esc closes it. The mouse works too. Changes are saved at once.

signal closed

const VIEW_SIZE := Vector2(640, 360)
const PANEL_SIZE := Vector2(430, 306)
const LABELS := {"left": "Left", "right": "Right", "up": "Up / aim up", "down": "Duck / aim down", "jump": "Jump",
		"attack": "Punch / use weapon", "kick": "Kick", "pickup": "Pick up / throw", "block": "Block",
		"special": "Special", "taunt": "Taunt", "standard": "Standard Controls", "back": "Back"}
const COLUMNS := ["P1 keys", "P2 keys", "Gamepad"]
const PAD := 2                # the gamepad's column
const HEAD_Y := 29.0
const ROW_TOP := 43.0
const ROW_STEP := 16.0
const COLUMN_X := 150.0
const COLUMN_STEP := 88.0
const GOLD := Color("f2c94c")
const BLUE := Color("a8d8ff")
const LONGEST_PRESS := 1000   # msec to wait for the new key to be let go

var _rows: Array = InputManager.ACTIONS + ["standard", "back"]
var _row := 0
var _column := 0
var _cells: Array = []        # per cell in _card.rows: [row, column]
var _names: Array[Label] = []
var _values: Array = []       # per action: a label per column
var _note: Label
var _card: MenuCard
var _message := ""
var _listening := false
var _caught := 0              # the new key or button, until it is let go
var _caught_at := 0
var _busy_frame := 0          # the frame of a press that was dealt with already


func _ready() -> void:
	_busy_frame = Engine.get_process_frames()
	size = VIEW_SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.03, 0.08, 0.7)
	shade.size = VIEW_SIZE
	add_child(shade)
	_card = MenuCard.new()
	_card.title = "CONTROLS"
	_card.position = (VIEW_SIZE - PANEL_SIZE) / 2.0
	_card.size = PANEL_SIZE
	add_child(_card)
	for c in COLUMNS.size():
		_label(COLUMNS[c], 9, Vector2(COLUMN_X + c * COLUMN_STEP, HEAD_Y), COLUMN_STEP, HORIZONTAL_ALIGNMENT_CENTER) \
				.add_theme_color_override("font_color", GOLD)
	for i in _rows.size():
		var y := ROW_TOP + i * ROW_STEP
		_names.append(_label(LABELS[_rows[i]], 10, Vector2(24, y), 126, HORIZONTAL_ALIGNMENT_LEFT))
		if not _is_action(i):
			_cells.append([i, 0])
			continue
		var values: Array[Label] = []
		for c in COLUMNS.size():
			var value := _label("", 10, Vector2(COLUMN_X + c * COLUMN_STEP, y), COLUMN_STEP, HORIZONTAL_ALIGNMENT_CENTER)
			value.clip_text = true
			values.append(value)
			_cells.append([i, c])
		_values.append(values)
	for cell: Array in _cells:
		_card.rows.append(_rect(cell[0], cell[1]))
	_card.value_x = PANEL_SIZE.x   # (no left halves: a click is a click)
	_card.row_hovered.connect(func(i: int) -> void:
		if not _listening and _cells[i] != [_row, _column] and (_is_action(_cells[i][0]) or _cells[i][0] != _row):
			_go(_cells[i][0], _cells[i][1]))
	_card.row_clicked.connect(func(i: int, _dir: int) -> void:
		if _listening:
			_stop_listening()
			return
		_go(_cells[i][0], _cells[i][1])
		_choose())
	_note = _label("", 8, Vector2(0, PANEL_SIZE.y - 39), PANEL_SIZE.x, HORIZONTAL_ALIGNMENT_CENTER)
	_note.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
	_refresh()


func _label(text: String, font_size: int, at: Vector2, width: float, align: HorizontalAlignment) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = align
	MenuCard.style_label(label, font_size, Color.WHITE)
	_card.add_child(label)   # first: outside the tree it is measured in the default font size
	label.position = at
	label.size = Vector2(width, 14)
	return label


func _is_action(row: int) -> bool:
	return row < InputManager.ACTIONS.size()


func _rect(row: int, column: int) -> Rect2:
	var y := ROW_TOP + row * ROW_STEP - 1.0
	if _is_action(row):
		return Rect2(COLUMN_X + column * COLUMN_STEP + 6.0, y, COLUMN_STEP - 12.0, ROW_STEP - 1.0)
	return Rect2(14, y, PANEL_SIZE.x - 28, ROW_STEP - 1.0)


# --- Input ------------------------------------------------------------------

func _process(_delta: float) -> void:
	if _listening:
		if _caught and Time.get_ticks_msec() - _caught_at > LONGEST_PRESS:
			_use_caught()
		return
	if Engine.get_process_frames() == _busy_frame:
		return
	if _pressed("ui_cancel", "kick"):
		_close()
	elif _pressed("ui_up", "up"):
		_go(wrapi(_row - 1, 0, _rows.size()), _column)
	elif _pressed("ui_down", "down"):
		_go(wrapi(_row + 1, 0, _rows.size()), _column)
	elif _pressed("ui_left", "left") and _is_action(_row):
		_go(_row, wrapi(_column - 1, 0, COLUMNS.size()))
	elif _pressed("ui_right", "right") and _is_action(_row):
		_go(_row, wrapi(_column + 1, 0, COLUMNS.size()))
	elif InputManager.anyone_confirmed():
		_choose()


func _pressed(ui_action: String, action: String) -> bool:
	return Input.is_action_just_pressed(ui_action) or InputManager.menu_pressed(action)


## While it listens every key and button comes here first. The new one only counts once it is let go: changing what a
## key does while it is down would leave the old action pressed.
func _input(event: InputEvent) -> void:
	if not _listening or event is InputEventMouse:
		return
	get_viewport().set_input_as_handled()
	var key := event as InputEventKey
	var button := event as InputEventJoypadButton
	var motion := event as InputEventJoypadMotion
	var code := 0
	var down := false
	if key and not key.echo:
		code = key.physical_keycode
		down = key.pressed
	elif button:
		code = button.button_index + InputManager.PAD_BASE
		down = button.pressed
	elif motion and motion.axis in InputManager.TRIGGERS and (motion.axis_value > 0.6 or motion.axis_value < 0.3):
		code = InputManager.TRIGGER_BASE + motion.axis
		down = motion.axis_value > 0.6
	else:
		return
	if _caught:
		if not down and code == _caught:
			_use_caught()
		return
	if not down:
		return
	if (key and code == KEY_ESCAPE) or (button and (_column != PAD or button.button_index == JOY_BUTTON_START)):
		_stop_listening()
	elif key and _column == PAD:
		_say("Press a button on a gamepad, or Esc to keep it")
	elif motion and _column != PAD:
		return
	elif not (InputManager.can_use_key(code) if key else InputManager.can_use_button(code)):
		_say("The menus need that one. Try another")
	else:
		_caught = code
		_caught_at = Time.get_ticks_msec()


func _choose() -> void:
	match _rows[_row]:
		"back":
			_close()
		"standard":
			InputManager.standard_controls()
			Settings.save()
			Audio.play("ui_confirm")
			_say("Everything is back the way it was")
		var action:
			if _column == PAD and action not in InputManager.PAD_BUTTONS:
				Audio.play("ui_back")
				_say("The left stick and the D-pad always do this")
				return
			_listening = true
			_caught = 0
			Audio.play("ui_confirm")
			_say("")


func _use_caught() -> void:
	var action: String = _rows[_row]
	var swapped: Array[String] = InputManager.set_button(action, _caught) if _column == PAD \
			else InputManager.set_key(_column, action, _caught)
	Settings.save()
	Audio.play("ui_confirm", 0.0, 1.2)
	_message = "Swapped with %s" % " and ".join(swapped.map(_describe)) if swapped else ""
	_stop_listening()


## "1 kick" (player and action) or "kick" in the menu's words.
func _describe(what: String) -> String:
	var parts := what.split(" ")
	return LABELS[what] if parts.size() == 1 else "P%s %s" % [parts[0], LABELS[parts[1]]]


func _stop_listening() -> void:
	_listening = false
	_caught = 0
	_busy_frame = Engine.get_process_frames()
	_refresh()


func _say(text: String) -> void:
	_message = text
	_refresh()


func _go(row: int, column: int) -> void:
	_row = row
	_column = column
	_message = ""
	Audio.play("ui_move")
	_refresh()


func _close() -> void:
	Audio.play("ui_back")
	closed.emit()
	queue_free()


# --- Display ----------------------------------------------------------------

func _refresh() -> void:
	for i in _rows.size():
		_names[i].add_theme_color_override("font_color", GOLD if i == _row else Color.WHITE)
		if not _is_action(i):
			continue
		var action: String = _rows[i]
		for c in COLUMNS.size():
			var on := i == _row and c == _column
			var fixed := c == PAD and action not in InputManager.PAD_BUTTONS
			_values[i][c].text = "..." if on and _listening else (InputManager.button_name(action) if c == PAD
					else InputManager.key_name(c, action))
			_values[i][c].add_theme_color_override("font_color", GOLD if on else (Color(BLUE, 0.45) if fixed else BLUE))
	_card.selected = _rect(_row, _column)
	if _message != "":
		_note.text = _message
	elif _listening:
		_note.text = "Press the new %s for %s" % ["button" if _column == PAD else "key", LABELS[_rows[_row]]]
	else:
		_note.text = "Every gamepad uses these in a fight. In the menus it is always A and B" if _column == PAD and _is_action(_row) else ""
	_card.hints = [["Esc", "Keep the old one"]] if _listening \
			else [["Arrows", "Choose"], ["Enter / A", "Change"], ["Esc / B", "Back"]]
