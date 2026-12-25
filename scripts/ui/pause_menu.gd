class_name PauseMenu
extends Control
## The in-fight pause overlay: pauses the game tree while open and offers Resume, Controls (the table
## of buttons), Match Rules, Settings and Change Fighters (back to the character select) and Quit Game (which asks for a second press). Any player can drive it: Up/Down picks a row, Punch / Enter picks it, Esc / Kick /
## Start resumes. The character select has it too (on_select), with Back to Start Menu in place of Change Fighters. Runs while the tree is paused (and so do the RulesMenu and SettingsMenu it opens).

signal closed

const VIEW_SIZE := Vector2(640, 360)
const PANEL_SIZE := Vector2(200, 188)
const TABLE_SCALE := 1.6
const ROW_TOP := 34.0
const ROW_STEP := 22.0
const FIGHT_ROWS := ["resume", "controls", "rules", "settings", "select", "quit"]
const SELECT_ROWS := ["resume", "controls", "rules", "settings", "title", "quit"]
const LABELS := {"resume": "Resume", "controls": "Controls", "rules": "Match Rules", "settings": "Settings", "select": "Change Fighters", "title": "Back to Start Menu", "quit": "Quit Game"}
const GOLD := Color("f2c94c")

## Opened on the character select: there is no fight to pause.
var on_select := false

var _rows: Array = FIGHT_ROWS
var _row := 0
var _quit_armed := false
var _opened_frame := 0
var _settings: Control          # the open overlay: the SettingsMenu or the RulesMenu
var _settings_closed_frame := -1
var _items: Array[Label] = []
var _panel: MenuCard
var _controls: Control          # the table of buttons, while it is open


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_opened_frame = Engine.get_process_frames()
	if on_select:
		_rows = SELECT_ROWS
	else:
		get_tree().paused = true
		Audio.muffle_music(true)
	size = VIEW_SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.03, 0.08, 0.6)
	shade.size = VIEW_SIZE
	add_child(shade)

	_panel = MenuCard.new()
	_panel.title = "MENU" if on_select else "PAUSED"
	_panel.position = (VIEW_SIZE - PANEL_SIZE) / 2.0
	_panel.size = PANEL_SIZE
	add_child(_panel)

	_controls = Control.new()
	_controls.size = VIEW_SIZE
	_controls.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_controls.visible = false
	add_child(_controls)
	var table := ControlsPanel.new()
	_controls.add_child(table)
	table.scale = Vector2.ONE * TABLE_SCALE
	var center := func() -> void: table.position = (VIEW_SIZE - table.get_combined_minimum_size() * TABLE_SCALE) / 2.0
	center.call()
	table.resized.connect(center)
	_controls.draw.connect(func() -> void:
		MenuArt.key_hints(_controls, VIEW_SIZE.x / 2.0, VIEW_SIZE.y - 14.0, [["Esc / B", "Back"]], 9))

	for i in _rows.size():
		var item := _label(LABELS[_rows[i]], 12, Color.WHITE)
		_panel.add_child(item)   # before sizing it: outside the tree it is measured in the default font size
		item.position = Vector2(0, ROW_TOP + i * ROW_STEP)
		item.size = Vector2(PANEL_SIZE.x, ROW_STEP - 2.0)
		item.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		item.mouse_filter = Control.MOUSE_FILTER_STOP
		item.mouse_entered.connect(func() -> void:
			if not _settings and _row != i:
				_move(i - _row))
		item.gui_input.connect(func(event: InputEvent) -> void:
			var click := event as InputEventMouseButton
			if not _settings and click and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
				if _row != i:
					_move(i - _row)
				_choose())
		_items.append(item)
	_panel.hints = [["Enter / A", "Choose"], ["Esc / B", "Resume"]]
	_refresh()


func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	MenuCard.style_label(label, font_size, color)
	return label


func _refresh() -> void:
	for i in _items.size():
		var on := i == _row
		if _rows[i] == "quit":
			_items[i].text = "Press again to quit!" if _quit_armed else LABELS.quit
		_items[i].add_theme_color_override("font_color", GOLD if on else Color.WHITE)
	_panel.selected = Rect2(34, ROW_TOP + _row * ROW_STEP, PANEL_SIZE.x - 68, ROW_STEP - 2.0)


# --- Input ------------------------------------------------------------------

func _process(_delta: float) -> void:
	var frame := Engine.get_process_frames()
	if _settings or frame == _opened_frame or frame == _settings_closed_frame:
		return   # the settings menu has the input, or this press opened / closed something
	if _controls.visible:
		if _pressed("ui_cancel", "kick") or InputManager.anyone_confirmed():
			_show_controls(false)
		return
	if _pressed("ui_cancel", "kick"):
		_resume()
	elif _pressed("ui_up", "up"):
		_move(-1)
	elif _pressed("ui_down", "down"):
		_move(1)
	elif InputManager.anyone_confirmed():
		_choose()


func _unhandled_input(event: InputEvent) -> void:
	var button := event as InputEventJoypadButton
	if not _settings and Engine.get_process_frames() != _opened_frame \
			and button and button.pressed and (button.button_index == JOY_BUTTON_START
			or (on_select and button.button_index == JOY_BUTTON_BACK)):
		get_viewport().set_input_as_handled()
		if _controls.visible:
			_show_controls(false)
		else:
			_resume()


## True if the built-in UI action or any player's version of `action` was just pressed.
func _pressed(ui_action: String, action: String) -> bool:
	if Input.is_action_just_pressed(ui_action):
		return true
	for p in InputManager.MAX_PLAYERS:
		if Input.is_action_just_pressed(InputManager.menu_action(p, action)):
			return true
	return false


func _move(dir: int) -> void:
	_quit_armed = false
	_row = wrapi(_row + dir, 0, _rows.size())
	Audio.play("ui_move")
	_refresh()


func _choose() -> void:
	match _rows[_row]:
		"resume":
			_resume()
		"controls":
			_show_controls(true)
		"rules":
			var rules := RulesMenu.new()
			rules.in_fight = not on_select
			_open_settings(rules)
		"settings":
			_open_settings(SettingsMenu.new())
		"title":
			Audio.play("ui_back")
			Game.go_to_title()
		"quit":
			_quit()
		"select":
			Audio.play("ui_back")
			get_tree().paused = false
			Audio.muffle_music(false)
			Game.go_to_select()


## The first press arms it, the second quits (as in the SettingsMenu).
func _quit() -> void:
	if not _quit_armed:
		_quit_armed = true
		Audio.play("ui_confirm")
		_refresh()
		return
	Audio.play("ui_back")
	get_tree().quit()


func _show_controls(on: bool) -> void:
	Audio.play("ui_confirm" if on else "ui_back")
	_controls.visible = on
	_panel.visible = not on


func _open_settings(menu: Control) -> void:
	Audio.play("ui_confirm")
	_panel.visible = false
	_settings = menu
	_settings.connect("closed", func() -> void:
		_settings = null
		_settings_closed_frame = Engine.get_process_frames()
		_panel.visible = true
		if not on_select:
			Audio.muffle_music(true))
	add_child(_settings)


func _resume() -> void:
	Audio.play("ui_back")
	if not on_select:
		Audio.muffle_music(false)
		# Unpause after this frame's processing, so the press that resumed doesn't also reach the fighters.
		get_tree().set_deferred("paused", false)
	closed.emit()
	queue_free()
