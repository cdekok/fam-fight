extends Node
## Player settings (display mode, resolution, vsync), saved to user://settings.cfg and applied at startup.
## The game always lays out at 640x360 and renders at the window's native size (stretch mode
## canvas_items), so "resolution" is the window size in windowed mode. Fullscreen uses the monitor's own
## resolution. F11 or Alt+Enter toggles fullscreen from anywhere.

const PATH := "user://settings.cfg"
const DISPLAY_MODES := ["windowed", "fullscreen", "exclusive"]
const DISPLAY_NAMES := {"windowed": "Windowed", "fullscreen": "Fullscreen", "exclusive": "Exclusive fullscreen"}
## 16:9 window sizes, offered when they fit on the current monitor.
const RESOLUTIONS: Array[Vector2i] = [
	Vector2i(640, 360), Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1600, 900),
	Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3200, 1800), Vector2i(3840, 2160),
	Vector2i(5120, 2880), Vector2i(7680, 4320),
]

var display_mode := "windowed"
var resolution := Vector2i(1280, 720)
var vsync := true
## Fighters drawn as toon-shaded 3D puppets (Puppet3D) instead of 2D pixel-art cut-outs.
var fighters_3d := true


func _ready() -> void:
	_load()
	if "--2d-fighters" in OS.get_cmdline_user_args():   # debug renders: compare with the 2D sprites
		fighters_3d = false


func _load() -> void:
	# Debug tools pass --resolution on the command line; don't override it with saved settings.
	if not FileAccess.file_exists(PATH) or "--resolution" in OS.get_cmdline_args():
		resolution = get_window().size
		return
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	display_mode = cfg.get_value("display", "mode", display_mode)
	if display_mode not in DISPLAY_MODES:
		display_mode = "windowed"
	resolution = cfg.get_value("display", "resolution", resolution)
	vsync = cfg.get_value("display", "vsync", vsync)
	fighters_3d = cfg.get_value("graphics", "fighters_3d", fighters_3d)
	apply.call_deferred()


func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("display", "mode", display_mode)
	cfg.set_value("display", "resolution", resolution)
	cfg.set_value("display", "vsync", vsync)
	cfg.set_value("graphics", "fighters_3d", fighters_3d)
	cfg.save(PATH)


func apply() -> void:
	DisplayServer.window_set_vsync_mode(
			DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	var window := get_window()
	match display_mode:
		"fullscreen":
			window.mode = Window.MODE_FULLSCREEN
		"exclusive":
			window.mode = Window.MODE_EXCLUSIVE_FULLSCREEN
		_:
			window.mode = Window.MODE_WINDOWED
			# Leaving fullscreen can animate (macOS); size the window once that has settled.
			await get_tree().process_frame
			window.size = _fit(resolution)
			window.move_to_center()


## The window sizes that fit on the monitor the game is on, plus the current one if it's custom.
func resolutions() -> Array[Vector2i]:
	var screen := DisplayServer.screen_get_usable_rect(get_window().current_screen).size
	var list: Array[Vector2i] = []
	for r in RESOLUTIONS:
		if r.x <= screen.x and r.y <= screen.y:
			list.append(r)
	if list.is_empty():
		list.append(RESOLUTIONS[0])
	if resolution not in list:
		list.append(resolution)
		list.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x * a.y < b.x * b.y)
	return list


func is_fullscreen() -> bool:
	return display_mode != "windowed"


## The size the game is actually drawn at right now (the monitor's resolution in fullscreen).
func current_size() -> Vector2i:
	return get_window().size


func _fit(r: Vector2i) -> Vector2i:
	var screen := DisplayServer.screen_get_usable_rect(get_window().current_screen).size
	return Vector2i(mini(r.x, screen.x), mini(r.y, screen.y))


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.keycode == KEY_F11 or (key.keycode in [KEY_ENTER, KEY_KP_ENTER] and key.alt_pressed):
		display_mode = "windowed" if is_fullscreen() else "fullscreen"
		apply()
		save()
		get_viewport().set_input_as_handled()
