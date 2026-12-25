class_name SettingsMenu
extends Control
## The menu overlay: the stage for the next match, the fight music and volumes, display mode, resolution,
## vsync, the controls (ControlsMenu) and quitting the game.
## Any player can drive it: Up/Down picks a row, Left/Right (or Punch) changes it, Kick or Esc closes it. The mouse works too.
## Changes apply at once and are saved. Picking a song previews it until the menu closes. Quit asks for a
## second press before closing the game.

signal closed

const VIEW_SIZE := Vector2(640, 360)
const PANEL_SIZE := Vector2(340, 306)
const ROWS := ["stage", "music", "music_volume", "sfx_volume", "display", "resolution", "vsync", "effects",
		"flashes", "shake", "rumble", "controls", "quit", "back"]
const ROW_TOP := 32.0
const ROW_STEP := 16.0
const VOLUME_STEP := 0.1
const GOLD := Color("f2c94c")
const DIM := Color(1, 1, 1, 0.4)

var _row := 0
var _opened_frame := 0
var _values: Array[Label] = []
var _names: Array[Label] = []
var _note: Label
var _quit_armed := false
var _card: MenuCard
var _controls: ControlsMenu    # while it is open


func _ready() -> void:
	_opened_frame = Engine.get_process_frames()
	size = VIEW_SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.03, 0.08, 0.7)
	shade.size = VIEW_SIZE
	add_child(shade)

	_card = MenuCard.new()
	_card.title = "SETTINGS"
	_card.position = (VIEW_SIZE - PANEL_SIZE) / 2.0
	_card.size = PANEL_SIZE
	add_child(_card)

	var labels := {"stage": "Stage", "music": "Fight Music", "music_volume": "Music Volume",
			"sfx_volume": "Sound Volume", "display": "Display", "resolution": "Resolution", "vsync": "VSync",
			"effects": "Effects", "flashes": "Screen Flashes", "shake": "Camera Shake", "rumble": "Vibration", "controls": "Controls",
			"quit": "Quit Game", "back": "Back"}
	for i in ROWS.size():
		var y := ROW_TOP + i * ROW_STEP
		var name_label := _label(labels[ROWS[i]], 10, Color.WHITE)
		name_label.position = Vector2(24, y)
		name_label.size = Vector2(110, 14)
		_card.add_child(name_label)
		_names.append(name_label)
		var value := _label("", 10, Color("a8d8ff"))
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		value.position = Vector2(130, y)
		value.size = Vector2(PANEL_SIZE.x - 154, 14)
		_card.add_child(value)
		_values.append(value)

	_note = _label("", 8, DIM)
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_card.add_child(_note)   # before sizing it: outside the tree it is measured in the default font size
	_note.position = Vector2(0, PANEL_SIZE.y - 42)
	_note.size = Vector2(PANEL_SIZE.x, 12)

	_card.hints = [["Up / Down", "Choose"], ["Left / Right", "Change"], ["Esc / B", "Back"]]
	_card.value_x = 130.0
	for i in ROWS.size():
		_card.rows.append(Rect2(14, ROW_TOP + i * ROW_STEP - 2.0, PANEL_SIZE.x - 28, ROW_STEP))
	_card.row_hovered.connect(func(i: int) -> void:
		if i != _row:
			_move(i - _row))
	_card.row_clicked.connect(func(i: int, dir: int) -> void:
		if i != _row:
			_move(i - _row)
		_choose(dir))
	_refresh()


func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	MenuCard.style_label(label, font_size, color)
	return label


# --- Input ------------------------------------------------------------------

func _process(_delta: float) -> void:
	if Engine.get_process_frames() == _opened_frame:
		return   # the press that opened the menu (or closed the controls)
	if _controls:
		return
	if _pressed("ui_cancel", "kick"):
		_close()
	elif _pressed("ui_up", "up"):
		_move(-1)
	elif _pressed("ui_down", "down"):
		_move(1)
	elif _pressed("ui_left", "left"):
		_change(-1)
	elif _pressed("ui_right", "right"):
		_change(1)
	elif InputManager.anyone_confirmed():
		_choose()
	# The window can be resized or toggled with F11 while the menu is open.
	if Engine.get_process_frames() % 15 == 0:
		_refresh()


## Punch / Enter / A or a click on the row.
func _choose(dir := 1) -> void:
	match ROWS[_row]:
		"back":
			_close()
		"controls":
			_open_controls()
		"quit":
			_quit()
		_:
			_change(dir)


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
	_row = wrapi(_row + dir, 0, ROWS.size())
	Audio.play("ui_move")
	_refresh()


func _change(dir: int) -> void:
	match ROWS[_row]:
		"stage":
			var ids := Game.stage_ids()
			var i := maxi(ids.find(Game.level_id), 0)
			Game.level_id = ids[wrapi(i + dir, 0, ids.size())]
			Audio.play("ui_move", 0.0, 1.2)
			_refresh()
			return
		"display":
			var i := Settings.DISPLAY_MODES.find(Settings.display_mode)
			Settings.display_mode = Settings.DISPLAY_MODES[wrapi(i + dir, 0, Settings.DISPLAY_MODES.size())]
		"resolution" when Settings.is_fullscreen():
			var list := Settings.render_choices()
			var i := list.find(Settings.render_height)
			if i == -1:   # picked on a bigger monitor: the same as everything here
				i = list.find(Settings.RENDER_FULL)
			Settings.set_render_height(list[wrapi(i + dir, 0, list.size())])
		"resolution":
			var list := Settings.resolutions()
			var i := list.find(Settings.resolution)
			Settings.resolution = list[clampi(i + dir, 0, list.size() - 1)]
		"vsync":
			Settings.vsync = not Settings.vsync
		"effects", "flashes", "shake", "rumble":
			match ROWS[_row]:
				"effects":
					var i := Settings.EFFECTS.find(Settings.effects_pick)
					Settings.set_effects(Settings.EFFECTS[wrapi(i + dir, 0, Settings.EFFECTS.size())])
				"flashes":
					Settings.flashes = not Settings.flashes
				"shake":
					Settings.shake = snappedf(clampf(Settings.shake + dir * 0.25, 0.0, 1.0), 0.01)
				"rumble":
					Settings.rumble = not Settings.rumble
					for p in InputManager.MAX_PLAYERS:
						InputManager.rumble(p, 0.5, 0.5, 0.2)
			Audio.play("ui_move", 0.0, 1.2)
			Settings.save()
			_refresh()
			return
		"music":
			var picks: Array[String] = [Audio.SHUFFLE]
			picks.append_array(Audio.fight_songs)
			var i := maxi(picks.find(Settings.fight_song), 0)
			Settings.fight_song = picks[wrapi(i + dir, 0, picks.size())]
			if Settings.fight_song == Audio.SHUFFLE:
				Audio.restore_music()
			else:
				Audio.preview_song(Settings.fight_song)
			Audio.play("ui_move", 0.0, 1.2)
			Settings.save()
			_refresh()
			return
		"music_volume", "sfx_volume":
			var key: String = ROWS[_row]
			Settings.set(key, snappedf(clampf(Settings.get(key) + dir * VOLUME_STEP, 0.0, 1.0), 0.01))
			Audio.play("ui_move", 0.0, 1.2)
			Settings.save()
			_refresh()
			return
		_:
			return
	Audio.play("ui_confirm")
	Settings.apply()
	Settings.save()
	_refresh()


func _open_controls() -> void:
	Audio.play("ui_confirm")
	_card.visible = false
	_card.process_mode = Node.PROCESS_MODE_DISABLED   # (or it would still take the clicks)
	_controls = ControlsMenu.new()
	_controls.closed.connect(func() -> void:
		_controls = null
		_opened_frame = Engine.get_process_frames()
		_card.process_mode = Node.PROCESS_MODE_INHERIT
		_card.visible = true)
	add_child(_controls)


## The first press arms it, the second quits.
func _quit() -> void:
	if not _quit_armed:
		_quit_armed = true
		Audio.play("ui_confirm")
		_refresh()
		return
	Audio.play("ui_back")
	get_tree().quit()


func _close() -> void:
	Audio.play("ui_back")
	Audio.restore_music()
	closed.emit()
	queue_free()


# --- Display ----------------------------------------------------------------

func _refresh() -> void:
	var fullscreen := Settings.is_fullscreen()
	var drawn := Settings.current_size()
	var texts := {
		"stage": Game.level_name(Game.level_id),
		"display": Settings.DISPLAY_NAMES[Settings.display_mode],
		"resolution": ("Auto (%d x %d)" if Settings.render_height == Settings.RENDER_AUTO else "%d x %d") % [drawn.x, drawn.y] if fullscreen
				else "%d x %d" % [Settings.resolution.x, Settings.resolution.y],
		"vsync": "On" if Settings.vsync else "Off",
		"effects": Settings.effects_pick.capitalize(),
		"flashes": "On" if Settings.flashes else "Off",
		"shake": "%d%%" % roundi(Settings.shake * 100.0),
		"rumble": "On" if Settings.rumble else "Off",
		"music": Audio.song_title(Settings.fight_song),
		"music_volume": "%d%%" % roundi(Settings.music_volume * 100.0),
		"sfx_volume": "%d%%" % roundi(Settings.sfx_volume * 100.0),
		"controls": "Change...",
		"quit": "Press again to quit!" if _quit_armed else "",
		"back": "",
	}
	for i in ROWS.size():
		var selected: bool = i == _row
		var value: String = texts[ROWS[i]]
		var cycles: bool = ROWS[i] not in ["controls", "quit", "back"]
		_values[i].text = ("<  %s  >" % value) if selected and cycles and value != "" else value
		_values[i].add_theme_color_override("font_color",
				GOLD if selected else Color("a8d8ff"))
		_names[i].add_theme_color_override("font_color",
				GOLD if selected else Color.WHITE)
	_card.selected = Rect2(14, ROW_TOP + _row * ROW_STEP - 1.0, PANEL_SIZE.x - 28, ROW_STEP - 1.0)
	if ROWS[_row] in ["music", "music_volume", "sfx_volume"]:
		_note.text = ("Fights rotate through all %d songs" % Audio.fight_songs.size()) \
				if Settings.fight_song == Audio.SHUFFLE else "Every fight plays this song (previewing now)"
		return
	if ROWS[_row] in ["effects", "flashes", "shake", "rumble"]:
		_note.text = {"effects": "Auto turns effects down by itself if the game can't hold 60 fps",
				"flashes": "Turn off if bright flashes bother you", "shake": "How hard the camera shakes on big hits",
				"rumble": "Gamepads shake when you hit or get hit"}[ROWS[_row]]
		return
	if ROWS[_row] == "controls":
		_note.text = "Pick your own keys and gamepad buttons"
		return
	if ROWS[_row] == "resolution" and fullscreen:
		_note.text = "Lower is faster. Auto drops to 1080p if the game can't hold 60 fps"
		return
	_note.text = "F11 or Alt+Enter: back to a window" if fullscreen \
			else "Window size. F11 or Alt+Enter: fullscreen"
