extends Control
## The title screen: the suburb drifting by, a spinning sunburst behind the bouncing FAM FIGHT logo,
## the family brawling in the street underneath (AttractBrawl) and the main menu: FIGHT!, the stage, SETTINGS and QUIT.
## Up/Down (any player, arrows or stick) picks an item, Left/Right changes the stage, Enter / Space /
## Punch / A / Start chooses. The mouse works too: hover to pick, click to choose (click the stage's
## left or right half to go back or forward). Esc / Tab / Select opens the settings.

const VIEW_SIZE := Vector2(640, 360)
const ITEMS := ["fight", "stage", "settings", "quit"]
const ITEM_TOP := 190.0
const ITEM_STEP := 19.0
const WORLD_ZOOM := 1.6
const FLOOR_Y := 344.0      # the street the brawl is on, on screen

var _t := 0.0
var _backdrop: SuburbBackdrop
var _art: Control
var _leaving := false
var _world: CanvasLayer
var _frames: Control
var _menu: SettingsMenu
var _menu_closed_frame := -1
var _item := 0
var _item_rects: Array[Rect2] = []
var _quit_armed := false
var _bump := 0.0


func _ready() -> void:
	# The street sits on a zoomed canvas of its own, under the menu; physics don't notice the zoom.
	_world = CanvasLayer.new()
	_world.layer = -1
	_world.scale = Vector2.ONE * WORLD_ZOOM
	add_child(_world)
	_backdrop = SuburbBackdrop.new()
	_backdrop.parallax = false
	_world.add_child(_backdrop)
	var brawl := AttractBrawl.new()
	brawl.half_width = VIEW_SIZE.x / WORLD_ZOOM / 2.0 - 12.0
	_world.offset = Vector2(VIEW_SIZE.x / 2.0, FLOOR_Y - brawl.floor_y * WORLD_ZOOM)
	_world.add_child(brawl)
	var cinema := Cinema.new()
	add_child(cinema)
	cinema.look("menu")
	_art = Control.new()
	_art.size = VIEW_SIZE
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art.draw.connect(_draw_art)
	add_child(_art)
	_frames = Control.new()
	_frames.size = VIEW_SIZE
	_frames.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frames.draw.connect(_draw_frames.bind(_frames))
	add_child(_frames)
	Audio.play_music("menu")


func _process(delta: float) -> void:
	_t += delta
	_bump = maxf(_bump - delta * 4.0, 0.0)
	_handle_keys()
	_backdrop.position.x = sin(_t * 0.08) * 70.0
	_art.queue_redraw()
	_frames.queue_redraw()


func _draw_art() -> void:
	# A deeper sky behind the logo and a soft shade behind the menu, then the sunburst and the logo.
	var top := Color(0.1, 0.16, 0.5, 0.5)
	var mid := Color(0.08, 0.1, 0.32, 0.3)
	var none := Color(0.08, 0.1, 0.3, 0.0)
	_art.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(VIEW_SIZE.x, 0), Vector2(VIEW_SIZE.x, 200), Vector2(0, 200)]),
			PackedColorArray([top, top, mid, mid]))
	_art.draw_polygon(PackedVector2Array([Vector2(0, 200), Vector2(VIEW_SIZE.x, 200), Vector2(VIEW_SIZE.x, 290), Vector2(0, 290)]),
			PackedColorArray([mid, mid, none, none]))
	var c := Vector2(VIEW_SIZE.x / 2.0, 84)
	var grow := clampf(_t / 0.6, 0.0, 1.0)
	MenuArt.sunburst(_art, c, 460.0 * grow, 24, _t * 0.15, Color(1.0, 0.85, 0.4, 0.0), Color(1.0, 0.92, 0.55, 0.11))
	for k in 4:
		_art.draw_circle(c, (110.0 - k * 22.0) * grow, Color(1.0, 0.95, 0.7, 0.08))
	# The logo drops in with a squash, then the letters bob.
	var drop := clampf((_t - 0.1) / 0.45, 0.0, 1.0)
	var y := lerpf(-80.0, 0.0, 1.0 - pow(1.0 - drop, 3.0))
	var squash := 0.0
	if drop >= 1.0:
		squash = 0.18 * exp(-(_t - 0.55) * 7.0) * cos((_t - 0.55) * 22.0)
	_art.draw_set_transform(c + Vector2(0, y), sin(_t * 0.9) * 0.025, Vector2(1.0 + squash, 1.0 - squash))
	var shine := fmod(_t * 0.45, 1.6) - 0.3
	MenuArt.logo_text(_art, Vector2(0, -20), "FAM", 62, _t, 2.0, shine)
	MenuArt.logo_text(_art, Vector2(0, 36), "FIGHT!", 66, _t + 0.7, 2.0, shine - 0.15, MenuArt.GOLD, Color("c0392b"))
	_art.draw_set_transform(Vector2.ZERO)
	var font := SuburbArt.heading_font()
	_art.draw_string_outline(font, Vector2(0, 167), "A FAMILY BRAWLER  ~  2 TO 4 PLAYERS", HORIZONTAL_ALIGNMENT_CENTER,
			VIEW_SIZE.x, 9, 4, MenuArt.INK)
	_art.draw_string(font, Vector2(0, 167), "A FAMILY BRAWLER  ~  2 TO 4 PLAYERS", HORIZONTAL_ALIGNMENT_CENTER,
			VIEW_SIZE.x, 9, Color("a8d8ff"))


func _draw_frames(ci: Control) -> void:
	_draw_items(ci, SuburbArt.heading_font())


## The main menu under the logo. Each item's rect is kept for the mouse.
func _draw_items(ci: Control, font: Font) -> void:
	_item_rects.clear()
	var appear := clampf((_t - 0.9) / 0.4, 0.0, 1.0)
	for i in ITEMS.size():
		var selected := i == _item
		var text := _item_text(ITEMS[i], selected)
		var font_size := 17 if selected else 14
		var y := ITEM_TOP + i * ITEM_STEP + (1.0 - appear) * 40.0
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		_item_rects.append(Rect2((VIEW_SIZE.x - maxf(w, 120.0)) / 2.0, ITEM_TOP + i * ITEM_STEP - 13.0,
				maxf(w, 120.0), ITEM_STEP))
		var scale := 1.0 + (0.12 * _bump if selected else 0.0) + (0.03 * sin(_t * 5.0) if selected else 0.0)
		ci.draw_set_transform(Vector2(VIEW_SIZE.x / 2.0, y - 5.0), 0.0, Vector2.ONE * scale)
		var at := Vector2(-VIEW_SIZE.x / 2.0, 5.0)
		if selected:   # a slanted ribbon behind the picked item
			var half := maxf(w * 0.5 + 22.0, 70.0)
			for layer: Array in [[2.5, MenuArt.INK], [1.0, MenuArt.GOLD], [0.0, Color("c0392b")]]:
				var g: float = layer[0]
				ci.draw_colored_polygon(PackedVector2Array([Vector2(-half - g + 6, -10 - g), Vector2(half + g + 6, -10 - g),
						Vector2(half + g - 6, 10 + g), Vector2(-half - g - 6, 10 + g)]), Color(layer[1], appear))
			ci.draw_colored_polygon(PackedVector2Array([Vector2(-half + 6, -10), Vector2(half + 6, -10),
					Vector2(half + 2.5, -4), Vector2(-half + 2.5, -4)]), Color(1, 1, 1, 0.18 * appear))
		var color: Color = MenuArt.GOLD if selected else Color(1, 1, 1, 0.85 * appear)
		var outline: Color = MenuArt.LOGO_BLUE if selected else Color(MenuArt.INK, appear)
		ci.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, VIEW_SIZE.x, font_size, 5, outline)
		ci.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, VIEW_SIZE.x, font_size, color)
	ci.draw_set_transform(Vector2.ZERO)
	if appear >= 1.0:
		ci.draw_string(ThemeDB.fallback_font, Vector2(0, VIEW_SIZE.y - 4),
				"Up/Down: choose   Left/Right: stage   Enter / Punch / A: select   Esc: settings   ",
				HORIZONTAL_ALIGNMENT_RIGHT, VIEW_SIZE.x, 8, Color(1, 1, 1, 0.7))


func _item_text(item: String, selected: bool) -> String:
	match item:
		"fight":
			return "FIGHT!"
		"stage":
			var stage_name := "STAGE: " + Game.level_name(Game.level_id).to_upper()
			return ("<  %s  >" % stage_name) if selected else stage_name
		"settings":
			return "SETTINGS"
		_:
			return "PRESS AGAIN TO QUIT!" if _quit_armed else "QUIT"


# --- Input ------------------------------------------------------------------

## Keyboard and gamepad, polled for every player (like the settings overlay).
func _handle_keys() -> void:
	if _leaving or _menu or _t < 0.9 or Engine.get_process_frames() == _menu_closed_frame:
		return
	if _pressed("ui_up", "up"):
		_select(_item - 1)
	elif _pressed("ui_down", "down"):
		_select(_item + 1)
	elif _pressed("ui_left", "left") and ITEMS[_item] == "stage":
		_cycle_stage(-1)
	elif _pressed("ui_right", "right") and ITEMS[_item] == "stage":
		_cycle_stage(1)
	elif InputManager.anyone_confirmed():
		_choose()


## True if the built-in UI action or any player's version of `action` was just pressed.
func _pressed(ui_action: String, action: String) -> bool:
	if Input.is_action_just_pressed(ui_action):
		return true
	for p in InputManager.MAX_PLAYERS:
		if Input.is_action_just_pressed(InputManager.action_for(p, action)):
			return true
	return false


func _unhandled_input(event: InputEvent) -> void:
	if _leaving or _menu or _t < 0.9:
		return
	var key := event as InputEventKey
	var button := event as InputEventJoypadButton
	if (key and key.pressed and not key.echo and key.physical_keycode in [KEY_ESCAPE, KEY_TAB]) \
			or (button and button.pressed and button.button_index == JOY_BUTTON_BACK):
		get_viewport().set_input_as_handled()
		_open_settings()
	elif button and button.pressed and button.button_index == JOY_BUTTON_START:
		_choose()


## The mouse, in _input: the screen's Controls would otherwise swallow clicks before _unhandled_input.
func _input(event: InputEvent) -> void:
	if _leaving or _menu or _t < 0.9:
		return
	if event is InputEventMouseMotion:
		var hit := _item_at((event as InputEventMouseMotion).position)
		if hit >= 0 and hit != _item:
			_select(hit)
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		var click := event as InputEventMouseButton
		var hit := _item_at(click.position)
		if hit < 0 or click.button_index not in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			return
		_item = hit
		if ITEMS[hit] == "stage":
			var back := click.button_index == MOUSE_BUTTON_RIGHT or click.position.x < VIEW_SIZE.x / 2.0
			_cycle_stage(-1 if back else 1)
		elif click.button_index == MOUSE_BUTTON_LEFT:
			_choose()


func _item_at(pos: Vector2) -> int:
	for i in _item_rects.size():
		if _item_rects[i].has_point(pos):
			return i
	return -1


func _select(index: int) -> void:
	_item = wrapi(index, 0, ITEMS.size())
	_quit_armed = false
	_bump = 1.0
	Audio.play("ui_move")


func _cycle_stage(step: int) -> void:
	var ids := Game.stage_ids()
	Game.level_id = ids[wrapi(maxi(ids.find(Game.level_id), 0) + step, 0, ids.size())]
	_bump = 1.0
	Audio.play("ui_move", 0.0, 1.2)


func _choose() -> void:
	match ITEMS[_item]:
		"fight":
			_start()
		"stage":
			_cycle_stage(1)
		"settings":
			_open_settings()
		"quit":
			if _quit_armed:
				Audio.play("ui_back")
				get_tree().quit()
			else:
				_quit_armed = true
				_bump = 1.0
				Audio.play("ui_confirm")


func _open_settings() -> void:
	Audio.play("ui_confirm")
	_menu = SettingsMenu.new()
	_menu.closed.connect(func() -> void:
		_menu = null
		_menu_closed_frame = Engine.get_process_frames())
	add_child(_menu)


func _start() -> void:
	_leaving = true
	Audio.play("ui_start")
	var flash := ColorRect.new()
	flash.size = VIEW_SIZE
	flash.color = Color(1, 1, 1, 0)
	add_child(flash)
	var tween := flash.create_tween()
	tween.tween_property(flash, "color:a", 1.0, 0.18)
	tween.tween_callback(Game.go_to_select)
