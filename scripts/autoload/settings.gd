extends Node
## Player settings (display mode, resolution, vsync, music and volume), saved to user://settings.cfg and applied at startup.
## The game always lays out at 640x360 and renders at the window's native size (stretch mode
## canvas_items), so "resolution" is the window size in windowed mode. Fullscreen fills the monitor, but can draw
## fewer pixels than it has (render_height), stretched to fit: a 4K laptop screen is a lot for a small graphics chip.
## F11 or Alt+Enter toggles fullscreen from anywhere.
## Godot 4.8 has its own Alt+Enter toggle, which doesn't save the choice. It is turned off in the project settings
## (enable_toggle_fullscreen_shortcut) so that one press doesn't toggle twice.

## Emitted when the effects level (or the automatic fallback) changes.
signal graphics_changed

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
## How many lines fullscreen is drawn with: RENDER_AUTO (the monitor's own, or AUTO_HEIGHT when that turns out too slow),
## RENDER_FULL (always the monitor's own) or the height of one of the RESOLUTIONS.
var render_height := RENDER_AUTO
const RENDER_AUTO := 0
const RENDER_FULL := -1
const AUTO_HEIGHT := 1080
const LAYOUT := Vector2(640, 360)
## The part of the screen's pixels (per side) the game is drawn with now. 1 = all of them.
var render_scale := 1.0
var _auto_lowered := false
var vsync := true
## "auto" (the default) starts on high and steps down by itself when the game can't hold 60 fps; or a fixed level.
var effects_pick := "auto"
## The level in use: "high" (everything), "medium" (no bloom, softer fighter edges) or "low" (no film pass at all).
var effects := "high"
const EFFECTS := ["auto", "high", "medium", "low"]
## Full-screen flashes and impact frames. Off for players who are sensitive to them.
var flashes := true:
	set(v):
		flashes = v
		graphics_changed.emit()
## How hard the camera shakes, 0..1.
var shake := 1.0
## Controller vibration.
var rumble := true
## Fighters drawn as toon-shaded 3D puppets (Puppet3D) instead of 2D pixel-art cut-outs.
var fighters_3d := true
## The match rules, set in the RulesMenu on the character select or in the pause menu. The mode counts from the next match on, the
## others at once.
const WINS_CHOICES: Array[int] = [1, 3, 5, 7]
## How the sky drops behave: `every` stretches the time between them, `most` is how many can lie around.
const WEAPON_DROPS := {
	"off": {"every": 0.0, "most": 0},
	"few": {"every": 2.0, "most": 2},
	"normal": {"every": 1.0, "most": 3},
	"lots": {"every": 0.4, "most": 6},
}
## Seconds before a round goes into sudden death. 0 = never.
const SUDDEN_DEATH_CHOICES: Array[int] = [0, 45, 60, 90, 120]
## How good the computer players are (Bot.skill).
const CPU_SKILL := {"easy": 0.1, "normal": 0.6, "hard": 1.0}
## Two against two (with four players, see Game.teams) instead of everybody for themselves.
var teams := false
## In a team match: whether you can hurt your own teammate. Off: hits go straight through them.
var friendly_fire := false
var wins_to_win := 5
var weapon_drops := "normal"
var ultimates := true
## A golden weapon for whoever keeps losing (see ComebackGift).
var comeback_gift := true
var sudden_death := 60
## Rounds with a random daft effect (see SillyRounds): none, about every other one, all of them, or two or three effects at a time.
const SILLY_CHOICES := ["off", "some", "every", "double", "triple"]
const SILLY_NAMES := {"off": "Off", "some": "Now and Then", "every": "Every Round", "double": "Two at Once", "triple": "Three at Once"}
var silly_rounds := "off"
var cpu_level := "normal"
## Volumes, 0..1, and the fight music ("shuffle" or a song file); these live on the Audio autoload.
var music_volume: float:
	get: return Audio.music_volume
	set(v): Audio.music_volume = v
var sfx_volume: float:
	get: return Audio.sfx_volume
	set(v): Audio.sfx_volume = v
var fight_song: String:
	get: return Audio.fight_song
	set(v): Audio.fight_song = v


func _ready() -> void:
	_load()
	get_window().size_changed.connect(_apply_render_size)
	if "--2d-fighters" in OS.get_cmdline_user_args():   # debug renders: compare with the 2D sprites
		fighters_3d = false


func _load() -> void:
	# Debug tools pass --resolution on the command line; don't override it with saved settings.
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		music_volume = cfg.get_value("audio", "music_volume", music_volume)
		sfx_volume = cfg.get_value("audio", "sfx_volume", sfx_volume)
		fight_song = cfg.get_value("audio", "fight_song", fight_song)
		set_effects(cfg.get_value("graphics", "effects", effects_pick))
		flashes = cfg.get_value("graphics", "flashes", flashes)
		shake = clampf(cfg.get_value("graphics", "shake", shake), 0.0, 1.0)
		rumble = cfg.get_value("input", "rumble", rumble)
		var controls: Variant = cfg.get_value("input", "controls", {})
		InputManager.load_controls(controls if controls is Dictionary else {})
		if DisplayServer.get_name() != "headless":   # the sims always fight by the standard rules
			_load_rules(cfg)
		if fight_song != Audio.SHUFFLE and fight_song not in Audio.fight_songs:
			fight_song = Audio.SHUFFLE
	if not FileAccess.file_exists(PATH) or "--resolution" in OS.get_cmdline_args():
		resolution = get_window().size
		return
	display_mode = cfg.get_value("display", "mode", display_mode)
	if display_mode not in DISPLAY_MODES:
		display_mode = "windowed"
	resolution = cfg.get_value("display", "resolution", resolution)
	set_render_height(cfg.get_value("display", "render_height", render_height))
	vsync = cfg.get_value("display", "vsync", vsync)
	fighters_3d = cfg.get_value("graphics", "fighters_3d", fighters_3d)
	apply.call_deferred()


## Anything that isn't one of the choices (an edited or older file) keeps the standard rule.
func _load_rules(cfg: ConfigFile) -> void:
	var pick := func(key: String, choices: Array, standard: Variant) -> Variant:
		var value: Variant = cfg.get_value("match", key, standard)
		return value if value in choices else standard
	teams = pick.call("teams", [true, false], teams)
	friendly_fire = pick.call("friendly_fire", [true, false], friendly_fire)
	wins_to_win = pick.call("wins_to_win", WINS_CHOICES, wins_to_win)
	weapon_drops = pick.call("weapon_drops", WEAPON_DROPS.keys(), weapon_drops)
	ultimates = pick.call("ultimates", [true, false], ultimates)
	comeback_gift = pick.call("comeback_gift", [true, false], comeback_gift)
	sudden_death = pick.call("sudden_death", SUDDEN_DEATH_CHOICES, sudden_death)
	silly_rounds = pick.call("silly_rounds", SILLY_CHOICES, silly_rounds)
	cpu_level = pick.call("cpu_level", CPU_SKILL.keys(), cpu_level)


func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("display", "mode", display_mode)
	cfg.set_value("display", "resolution", resolution)
	cfg.set_value("display", "render_height", render_height)
	cfg.set_value("display", "vsync", vsync)
	cfg.set_value("graphics", "fighters_3d", fighters_3d)
	cfg.set_value("graphics", "effects", effects_pick)
	cfg.set_value("graphics", "flashes", flashes)
	cfg.set_value("graphics", "shake", shake)
	cfg.set_value("input", "rumble", rumble)
	cfg.set_value("input", "controls", InputManager.changed_controls())
	cfg.set_value("match", "teams", teams)
	cfg.set_value("match", "friendly_fire", friendly_fire)
	cfg.set_value("match", "wins_to_win", wins_to_win)
	cfg.set_value("match", "weapon_drops", weapon_drops)
	cfg.set_value("match", "ultimates", ultimates)
	cfg.set_value("match", "comeback_gift", comeback_gift)
	cfg.set_value("match", "sudden_death", sudden_death)
	cfg.set_value("match", "silly_rounds", silly_rounds)
	cfg.set_value("match", "cpu_level", cpu_level)
	cfg.set_value("audio", "music_volume", music_volume)
	cfg.set_value("audio", "sfx_volume", sfx_volume)
	cfg.set_value("audio", "fight_song", fight_song)
	cfg.save(PATH)


func set_effects(pick: String) -> void:
	effects_pick = pick if pick in EFFECTS else "auto"
	_use_effects("high" if effects_pick == "auto" else effects_pick)


func _use_effects(level: String) -> void:
	effects = level
	_slow = 0.0
	graphics_changed.emit()


# --- Automatic resolution and effects level ----------------------------------------------------

const SLOW_FRAME := 1.0 / 52.0     # slower than this misses 60 fps
const SLOW_LIMIT := 2.5            # seconds' worth of slow frames (they drain away while it runs well)
var _slow := 0.0
var _last_us := 0


## When the game keeps missing 60 fps: on an automatic resolution, first draws a big screen at AUTO_HEIGHT. After that, on
## "auto" effects, steps those down a level at a time. It only ever steps down (until the next start), so it can't flip
## back and forth. A single hitch (loading, dragging the window) hardly counts.
func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var frame := (now - _last_us) / 1000000.0
	_last_us = now
	var can_lower := _can_lower_resolution()
	var can_step := effects_pick == "auto" and effects != "low"
	if not (can_lower or can_step) or frame > 0.25 or get_tree().paused:
		return
	_slow = maxf(_slow + (frame if frame > _slow_frame() else -frame * 0.5), 0.0)
	if _slow <= SLOW_LIMIT:
		return
	if can_lower:
		_slow = 0.0
		_auto_lowered = true
		_apply_render_size()
	else:
		_use_effects("medium" if effects == "high" else "low")


## A screen or frame limit below 60 (a Steam Deck set to 40 Hz) is a choice, not a slow machine.
func _slow_frame() -> float:
	var target := DisplayServer.screen_get_refresh_rate()
	if Engine.max_fps > 0:
		target = minf(target, Engine.max_fps) if target > 0.0 else float(Engine.max_fps)
	return maxf(SLOW_FRAME, 1.15 / target) if target > 0.0 else SLOW_FRAME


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
	_apply_render_size()


# --- Drawing fewer pixels than the screen has -------------------------------------

func set_render_height(height: Variant) -> void:
	render_height = height if height is int and height in _render_heights() else RENDER_AUTO
	_auto_lowered = false
	_slow = 0.0


func _render_heights() -> Array[int]:
	var list: Array[int] = [RENDER_AUTO, RENDER_FULL]
	for i in range(RESOLUTIONS.size() - 1, -1, -1):
		list.append(RESOLUTIONS[i].y)
	return list


## What render_height can be on this monitor: automatic, everything, and then the lower ones from high to low.
func render_choices() -> Array[int]:
	var full := full_size().y
	return _render_heights().filter(func(h: int) -> bool: return h < full)


## The pixels of the window the game covers (without the black bars of a screen that isn't 16:9).
func full_size() -> Vector2i:
	var window := Vector2(get_window().size)
	return Vector2i((LAYOUT * minf(window.x / LAYOUT.x, window.y / LAYOUT.y)).round())


## A window is as big as you make it, so there only the automatic part counts.
func _is_auto_resolution() -> bool:
	return render_height == RENDER_AUTO or not is_fullscreen()


func _can_lower_resolution() -> bool:
	return _is_auto_resolution() and not _auto_lowered and full_size().y > AUTO_HEIGHT


## Godot can only do this for 3D (scaling_3d_scale), so it goes around the Window: only the renderer hears that the picture is
## smaller. The nodes, the layout and the mouse keep working in the window's own size, and the renderer stretches the
## picture over the window. The Window sets the full size again whenever its own size changes, right before size_changed.
func _apply_render_size() -> void:
	var window := get_window()
	var full := full_size()
	if full.x < 1 or full.y < 1:   # minimized
		return
	var height := full.y
	if not _is_auto_resolution():
		height = full.y if render_height == RENDER_FULL else mini(render_height, full.y)
	elif _auto_lowered:
		height = mini(AUTO_HEIGHT, full.y)
	var was := render_scale
	render_scale = float(height) / full.y
	if render_scale == 1.0 and was == 1.0:
		return
	var drawn := current_size()
	window.oversampling_override = drawn.y / LAYOUT.y if render_scale < 1.0 else 0.0   # letters as big as they are drawn
	var view := window.get_viewport_rid()
	RenderingServer.viewport_set_size(view, drawn.x, drawn.y)
	RenderingServer.viewport_set_global_canvas_transform(view, Transform2D().scaled(Vector2(drawn) / LAYOUT))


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


## The size the game is actually drawn at right now.
func current_size() -> Vector2i:
	return Vector2i((Vector2(full_size()) * render_scale).round())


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
