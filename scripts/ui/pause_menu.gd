class_name PauseMenu
extends Control
## The in-fight pause overlay: pauses the game tree while open and offers Resume, Settings and Quit to
## character select. Any player can drive it: Up/Down picks a row, Punch / Enter picks it, Esc / Kick /
## Start resumes. Runs while the tree is paused (and so does the SettingsMenu it opens).

signal closed

const VIEW_SIZE := Vector2(640, 360)
const PANEL_SIZE := Vector2(200, 112)
const ROWS := ["resume", "settings", "quit"]
const LABELS := {"resume": "Resume", "settings": "Settings", "quit": "Quit to Select"}
const GOLD := Color("f2c94c")

var _row := 0
var _opened_frame := 0
var _settings: SettingsMenu
var _settings_closed_frame := -1
var _items: Array[Label] = []
var _panel: Panel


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

	_panel = Panel.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.1, 0.16, 0.95)
	style.border_color = GOLD
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	_panel.add_theme_stylebox_override("panel", style)
	_panel.position = (VIEW_SIZE - PANEL_SIZE) / 2.0
	_panel.size = PANEL_SIZE
	add_child(_panel)

	var title := _label("PAUSED", 16, GOLD)
	title.add_theme_font_override("font", SuburbArt.heading_font())
	title.add_theme_color_override("font_outline_color", Color("1f4fa8"))
	title.add_theme_constant_override("outline_size", 6)
	title.position = Vector2(0, 6)
	title.size = Vector2(PANEL_SIZE.x, 20)
	_panel.add_child(title)

	for i in ROWS.size():
		var item := _label(LABELS[ROWS[i]], 10, Color.WHITE)
		item.position = Vector2(0, 34.0 + i * 20.0)
		item.size = Vector2(PANEL_SIZE.x, 16)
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
		_panel.add_child(item)
		_items.append(item)
	_refresh()


func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 3)
	return label


func _refresh() -> void:
	for i in _items.size():
		var on := i == _row
		_items[i].text = ("> %s <" if on else "%s") % LABELS[ROWS[i]]
		_items[i].add_theme_color_override("font_color", GOLD if on else Color.WHITE)


# --- Input ------------------------------------------------------------------

func _process(_delta: float) -> void:
	var frame := Engine.get_process_frames()
	if _settings or frame == _opened_frame or frame == _settings_closed_frame:
		return   # the settings menu has the input, or this press opened / closed something
	if _pressed("ui_cancel", "kick"):
		_resume()
	elif _pressed("ui_up", "up"):
		_move(-1)
	elif _pressed("ui_down", "down"):
		_move(1)
	elif _pressed("ui_accept", "attack"):
		_choose()


func _unhandled_input(event: InputEvent) -> void:
	var button := event as InputEventJoypadButton
	if not _settings and Engine.get_process_frames() != _opened_frame \
			and button and button.pressed and button.button_index == JOY_BUTTON_START:
		get_viewport().set_input_as_handled()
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
		"settings":
			_open_settings()
		"quit":
			Audio.play("ui_back")
			get_tree().paused = false
			Audio.muffle_music(false)
			Game.go_to_select()


func _open_settings() -> void:
	Audio.play("ui_confirm")
	_panel.visible = false
	_settings = SettingsMenu.new()
	_settings.closed.connect(func() -> void:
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
