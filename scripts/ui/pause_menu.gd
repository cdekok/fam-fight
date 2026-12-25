class_name PauseMenu
extends Control
## The in-fight pause overlay: pauses the game tree while open and offers Resume, Controls (the table
## of buttons), Match Rules, Settings and Quit to character select. Any player can drive it: Up/Down picks a row, Punch / Enter picks it, Esc / Kick /
## Start resumes. Runs while the tree is paused (and so do the RulesMenu and SettingsMenu it opens).

signal closed

const VIEW_SIZE := Vector2(640, 360)
const PANEL_SIZE := Vector2(200, 166)
const TABLE_SCALE := 1.6
const ROW_TOP := 34.0
const ROW_STEP := 22.0
const ROWS := ["resume", "controls", "rules", "settings", "quit"]
const LABELS := {"resume": "Resume", "controls": "Controls", "rules": "Match Rules", "settings": "Settings", "quit": "Quit to Select"}
const GOLD := Color("f2c94c")

var _row := 0
var _opened_frame := 0
var _settings: Control          # the open overlay: the SettingsMenu or the RulesMenu
var _settings_closed_frame := -1
var _items: Array[Label] = []
var _panel: MenuCard
var _controls: Control          # the table of buttons, while it is open


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_opened_frame = Engine.get_process_frames()
	get_tree().paused = true
	Audio.muffle_music(true)
	size = VIEW_SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.03, 0.08, 0.6)
	shade.size = VIEW_SIZE
	add_child(shade)

	_panel = MenuCard.new()
	_panel.title = "PAUSED"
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
	table.position = (VIEW_SIZE - table.get_combined_minimum_size() * TABLE_SCALE) / 2.0
	var back := _label("Esc / Kick / Start: back", 8, Color(1, 1, 1, 0.6))
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.position = Vector2(0, VIEW_SIZE.y - 24)
	back.size = Vector2(VIEW_SIZE.x, 12)
	_controls.add_child(back)

	for i in ROWS.size():
		var item := _label(LABELS[ROWS[i]], 12, Color.WHITE)
		_panel.add_child(item)   # before sizing it: outside the tree it is measured in the default font size
		item.position = Vector2(0, ROW_TOP + i * ROW_STEP)
		item.size = Vector2(PANEL_SIZE.x, ROW_STEP - 2.0)
		item.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		item.mouse_filter = Control.MOUSE_FILTER_STOP
		item.mouse_entered.connect(func() -> void:
			if not _settings and _row != i:
				_row = i
				Audio.play("ui_move")
				_refresh())
		item.gui_input.connect(func(event: InputEvent) -> void:
			var click := event as InputEventMouseButton
			if not _settings and click and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
				_row = i
				_choose())
		_items.append(item)
	var hint := _label("Esc / Kick / Start: resume", 8, Color(1, 1, 1, 0.6))
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.position = Vector2(0, PANEL_SIZE.y - 19)
	hint.size = Vector2(PANEL_SIZE.x, 12)
	_panel.add_child(hint)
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
			and button and button.pressed and button.button_index == JOY_BUTTON_START:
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
		if Input.is_action_just_pressed(InputManager.action_for(p, action)):
			return true
	return false


func _move(dir: int) -> void:
	_row = wrapi(_row + dir, 0, ROWS.size())
	Audio.play("ui_move")
	_refresh()


func _choose() -> void:
	match ROWS[_row]:
		"resume":
			_resume()
		"controls":
			_show_controls(true)
		"rules":
			var rules := RulesMenu.new()
			rules.in_fight = true
			_open_settings(rules)
		"settings":
			_open_settings(SettingsMenu.new())
		"quit":
			Audio.play("ui_back")
			get_tree().paused = false
			Audio.muffle_music(false)
			Game.go_to_select()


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
		Audio.muffle_music(true))
	add_child(_settings)


func _resume() -> void:
	Audio.play("ui_back")
	Audio.muffle_music(false)
	# Unpause after this frame's processing, so the press that resumed doesn't also reach the fighters.
	get_tree().set_deferred("paused", false)
	closed.emit()
	queue_free()
