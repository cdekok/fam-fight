extends Control
## Character select: each player joins with Punch, picks with Left/Right, locks in with Punch
## and backs out with Kick. The match starts once 2+ players have joined and everyone is ready.
## Top to bottom: a tall panel per player with their fighter standing in it, live (SelectPanel, FighterPodium), the
## roster, the stage picker and the keys. The chosen stage's picture fills the background.

const VIEW_SIZE := Vector2(640, 360)
const MAX_PLAYERS := 4
const MIN_PLAYERS := 2
const START_DELAY := 1.2
const CPU_START_DELAY := 2.4
const PANEL_SIZE := Vector2(162, 197)
const PANEL_TOP := 32.0
const PANEL_STEP := 153.0
const TILE_SIZE := Vector2(60, 46)
const TILE_STEP := 58.0
const TILE_TOP := 246.0
const WORLD_ZOOM := 2.1      # how big the fighters stand in their panels
const TITLE := "CHOOSE YOUR FIGHTER"
## What each player presses, for the on-screen hints. P1 and P2 also work on gamepads 1 and 2.
const KEY_HINTS := [
	{"punch": "F", "kick": "G", "move": "A D"},
	{"punch": ".", "kick": "/", "move": "Left Right"},
	{"punch": "X", "kick": "B", "move": "Stick"},
	{"punch": "X", "kick": "B", "move": "Stick"},
]

var _cursor: Array[int] = []
var _joined: Array[bool] = []
var _locked_in: Array[bool] = []
var _cpu: Array[bool] = []        # slots the computer plays: a locked-in player adds them with Down, removes with Up
var _tiles: Array[RosterTile] = []
var _slots: Array[SelectPanel] = []
var _podium: FighterPodium
var _title := TITLE
var _countdown := -1.0
var _settings: Control           # the open overlay: the SettingsMenu or the RulesMenu
var _settings_closed_frame := -1
var _stage_panel: StagePanel
var _backdrop: Backdrop
var _header: Control
var _controls: Control           # the table of keys, shown with Tab or a click of a stick
var _t := 0.0
var _title_bump := 0.0


func _ready() -> void:
	for p in MAX_PLAYERS:
		_cursor.append(p % _unlocked_count())
		_joined.append(false)
		_locked_in.append(false)
		_cpu.append(false)
	_restore_picks()
	_build()
	_refresh()
	Audio.play_music("menu")


## Back from a match: everyone still sits where they were, on the fighter they had, and only has to lock in (or pick
## another). The computer players are ready.
func _restore_picks() -> void:
	for p: int in Game.picks:
		for i in Game.ROSTER.size():
			if Game.ROSTER[i].stats == Game.picks[p]:
				_cursor[p] = i
				_joined[p] = true
				_cpu[p] = p in Game.bots
				_locked_in[p] = _cpu[p]


# --- Layout -----------------------------------------------------------------

func _build() -> void:
	var behind := CanvasLayer.new()   # the background and the panels' back halves
	behind.layer = -2
	add_child(behind)
	_backdrop = Backdrop.new()
	_backdrop.size = VIEW_SIZE
	behind.add_child(_backdrop)
	var world := CanvasLayer.new()    # the fighters, zoomed in; physics don't notice the zoom
	world.layer = -1
	world.scale = Vector2.ONE * WORLD_ZOOM
	add_child(world)
	_podium = FighterPodium.new()
	for p in MAX_PLAYERS:
		var slot := SelectPanel.new()
		slot.player_index = p
		slot.keys = KEY_HINTS[p]
		slot.position = Vector2((VIEW_SIZE.x - PANEL_STEP * (MAX_PLAYERS - 1) - PANEL_SIZE.x) / 2.0 + p * PANEL_STEP, PANEL_TOP)
		slot.size = PANEL_SIZE
		behind.add_child(slot.back)
		add_child(slot)
		_slots.append(slot)
		_podium.spots.append((slot.position + Vector2(PANEL_SIZE.x * 0.5, SelectPanel.FLOOR)) / WORLD_ZOOM)
	world.add_child(_podium)

	_header = Control.new()
	_header.size = VIEW_SIZE
	_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header.draw.connect(_draw_header)
	add_child(_header)

	var count := Game.ROSTER.size()
	var left := (VIEW_SIZE.x - TILE_STEP * (count - 1) - TILE_SIZE.x) / 2.0
	for i in count:
		var tile := RosterTile.new()
		tile.entry = Game.ROSTER[i]
		tile.label = _fighter_name(i).to_upper()
		tile.position = Vector2(left + i * TILE_STEP, TILE_TOP)
		tile.size = TILE_SIZE
		tile.pivot_offset = TILE_SIZE / 2.0
		add_child(tile)
		_tiles.append(tile)

	_stage_panel = StagePanel.new()
	_stage_panel.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_stage_panel.position = Vector2(56, 299)
	_stage_panel.size = Vector2(VIEW_SIZE.x - 112, 38)
	_stage_panel.stage = _stage_ids().find(Game.level_id)
	if _stage_panel.stage < 0:
		_stage_panel.stage = _stage_ids().size() - 1
	add_child(_stage_panel)
	_backdrop.show_stage(_stage_ids()[_stage_panel.stage])

	var cinema := Cinema.new()
	add_child(cinema)
	cinema.look("menu")

	var over := CanvasLayer.new()
	over.layer = 3
	add_child(over)
	_controls = Control.new()
	_controls.size = VIEW_SIZE
	_controls.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_controls.visible = false
	over.add_child(_controls)
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.03, 0.08, 0.7)
	shade.size = VIEW_SIZE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_controls.add_child(shade)
	var table := ControlsPanel.new()
	_controls.add_child(table)
	table.position = (VIEW_SIZE - table.get_combined_minimum_size() * 1.6) / 2.0
	table.scale = Vector2.ONE * 1.6


## The title bar along the top (it doubles as the "what now" line), and the keys along the bottom.
func _draw_header() -> void:
	var ci := _header
	var ready := _countdown >= 0.0
	var top := Color(0.66, 0.14, 0.12, 0.95) if ready else Color(0.05, 0.08, 0.24, 0.95)
	var low := Color(top, 0.0)
	ci.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(VIEW_SIZE.x, 0), Vector2(VIEW_SIZE.x, 40), Vector2(0, 40)]),
			PackedColorArray([top, top, low, low]))
	var foot := Color(0.03, 0.04, 0.12, 0.92)
	ci.draw_polygon(PackedVector2Array([Vector2(0, 232), Vector2(VIEW_SIZE.x, 232), Vector2(VIEW_SIZE.x, 290), Vector2(0, 290)]),
			PackedColorArray([Color(foot, 0.0), Color(foot, 0.0), foot, foot]))
	ci.draw_rect(Rect2(0, 290, VIEW_SIZE.x, 70), foot)
	var s := 1.0 + 0.16 * sin(_title_bump * PI)
	ci.draw_set_transform(Vector2(VIEW_SIZE.x / 2.0, 14), 0.0, Vector2.ONE * s)
	MenuArt.logo_text(ci, Vector2.ZERO, _title, 19, _t, 0.8, fmod(_t * 0.4, 1.8) - 0.3)
	ci.draw_set_transform(Vector2.ZERO)
	if ready:   # the time left to change your mind
		var k := clampf(_countdown / START_DELAY, 0.0, 1.0)
		ci.draw_rect(Rect2(VIEW_SIZE.x / 2.0 - 90, 26, 180, 3), Color(MenuArt.INK, 0.8))
		ci.draw_rect(Rect2(VIEW_SIZE.x / 2.0 - 90 * k, 26, 180 * k, 3), MenuArt.GOLD)
	_draw_hints(ci)


func _draw_hints(ci: Control) -> void:
	var font := SuburbArt.heading_font()
	var hints := [["Left / Right", "Choose"], ["Punch", "Join / lock in"], ["Kick", "Back"], ["Enter / Start", "Fight now"],
			["E / L / RT", "Rules"], ["Tab / Stick click", "Controls"], ["Esc / Select", "Settings"]]
	var fs := 8
	var total := -14.0
	for h: Array in hints:
		total += _width(font, h[0], fs) + _width(font, h[1], fs) + 26.0
	var x := (VIEW_SIZE.x - total) / 2.0
	for h: Array in hints:
		var w := _width(font, h[0], fs) + 8.0
		var cap := Rect2(x, 343, w, 11)
		ci.draw_rect(Rect2(cap.position + Vector2(0, 1.5), cap.size), Color("6a7490"))
		ci.draw_rect(cap, Color("e4e8f4"))
		ci.draw_string(font, Vector2(x + 4, 351.5), h[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, MenuArt.INK)
		x += w + 4.0
		ci.draw_string_outline(font, Vector2(x, 351.5), h[1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 3, MenuArt.INK)
		ci.draw_string(font, Vector2(x, 351.5), h[1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
		x += _width(font, h[1], fs) + 14.0


static func _width(font: Font, text: String, fs: int) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x


func _set_title(text: String) -> void:
	if text != _title:
		_title = text
		_title_bump = 1.0


func _stage_ids() -> Array:
	return Game.stage_ids()


func _cycle_stage(step: int) -> void:
	var ids := _stage_ids()
	_stage_panel.stage = wrapi(_stage_panel.stage + step, 0, ids.size())
	Game.level_id = ids[_stage_panel.stage]
	_stage_panel.bump()
	_backdrop.show_stage(Game.level_id)
	Audio.play("ui_move", 0.0, 1.2)


# --- Input ------------------------------------------------------------------

## Enter / Space / Start skips the lock-in: everyone who joined fights with their current pick.
## With fewer than 2 joined, P1 and P2 are added so two keyboard players can start right away.
func _unhandled_input(event: InputEvent) -> void:
	if _settings:
		return
	var key := event as InputEventKey
	var button := event as InputEventJoypadButton
	var table_key := key and key.pressed and not key.echo and key.physical_keycode == KEY_TAB
	var table_button := button and button.pressed and button.button_index in [JOY_BUTTON_LEFT_STICK, JOY_BUTTON_RIGHT_STICK]
	var close_table := _controls.visible and key and key.pressed and not key.echo and key.physical_keycode == KEY_ESCAPE
	if table_key or table_button or close_table:
		_controls.visible = not _controls.visible
		Audio.play("ui_confirm" if _controls.visible else "ui_back")
		get_viewport().set_input_as_handled()
		return
	var settings_key := key and key.pressed and not key.echo and key.physical_keycode == KEY_ESCAPE
	var settings_button := button and button.pressed and button.button_index == JOY_BUTTON_BACK
	if settings_key or settings_button:
		_open_settings()
		get_viewport().set_input_as_handled()
		return
	var start_key := key and key.pressed and not key.echo and not key.alt_pressed and \
			key.physical_keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]
	var start_button := button and button.pressed and button.button_index == JOY_BUTTON_START
	if not (start_key or start_button):
		return
	if _joined.count(true) < MIN_PLAYERS:
		_joined[0] = true
		_joined[1] = true
	for p in MAX_PLAYERS:
		if _joined[p] and Game.ROSTER[_cursor[p]].get("locked", false):
			_cursor[p] = p % _unlocked_count()   # can't fight as a locked fighter yet
		_locked_in[p] = _joined[p]
	_refresh()
	_start()


## Clicking the stage panel changes the stage: the left half goes back, the right half forward
## (right-click always goes back). In _input, as the screen's Controls would swallow the click.
func _input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if _settings or not click or not click.pressed \
			or click.button_index not in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		return
	var rect := Rect2(_stage_panel.position, _stage_panel.size)
	if not rect.has_point(click.position):
		return
	var back := click.button_index == MOUSE_BUTTON_RIGHT or click.position.x < rect.get_center().x
	_cycle_stage(-1 if back else 1)
	get_viewport().set_input_as_handled()


func _open_settings(menu: Control = SettingsMenu.new()) -> void:
	_countdown = -1.0
	_controls.visible = false
	Audio.play("ui_confirm")
	_settings = menu
	_settings.connect("closed", func() -> void:
		_settings = null
		_settings_closed_frame = Engine.get_process_frames()
		_stage_panel.stage = maxi(_stage_ids().find(Game.level_id), 0)
		_backdrop.show_stage(_stage_ids()[_stage_panel.stage])
		_refresh())
	add_child(_settings)


func _process(delta: float) -> void:
	_t += delta
	_title_bump = maxf(_title_bump - delta * 4.0, 0.0)
	_header.queue_redraw()
	# While the settings are open (and on the frame they close) the players' presses belong to them.
	if _settings or Engine.get_process_frames() == _settings_closed_frame:
		return
	# Any player can open the match rules, joined or not: Taunt (E, L, RT).
	for p in MAX_PLAYERS:
		if _available(p) and Input.is_action_just_pressed(InputManager.action_for(p, "taunt")):
			_open_settings(RulesMenu.new())
			return
	# Any player can change the stage, joined or not: Pickup (R , Y) or RB goes forward, LB goes back.
	for p in MAX_PLAYERS:
		if not _available(p):
			continue
		var step := 0
		if Input.is_action_just_pressed(InputManager.action_for(p, "special")):
			step = -1
		elif Input.is_action_just_pressed(InputManager.action_for(p, "pickup")) \
				or Input.is_action_just_pressed(InputManager.action_for(p, "block")):
			step = 1
		if step != 0:
			_cycle_stage(step)
			break
	var changed := false
	for p in MAX_PLAYERS:
		if _cpu[p]:
			if _available(p) and Input.is_action_just_pressed(InputManager.action_for(p, "attack")):
				_remove_cpu(p)   # a person takes the seat
				_joined[p] = true
				Audio.play("ui_join")
				changed = true
		elif _available(p):
			changed = _handle_player(p) or changed
		elif _joined[p]:
			_joined[p] = false   # their gamepad was unplugged
			_locked_in[p] = false
			changed = true
	if changed:
		_refresh()
	if _countdown >= 0.0:
		_countdown -= delta
		if _countdown < 0.0:
			_start()


func _handle_player(p: int) -> bool:
	var pressed := func(action: String) -> bool:
		return Input.is_action_just_pressed(InputManager.action_for(p, action))
	if not _joined[p]:
		if pressed.call("attack") or pressed.call("jump"):
			_joined[p] = true
			Audio.play("ui_join")
			return true
		return false
	if _locked_in[p]:
		if pressed.call("down"):
			return _add_cpu()
		if pressed.call("up"):
			for q in range(MAX_PLAYERS - 1, -1, -1):
				if _cpu[q]:
					_remove_cpu(q)
					Audio.play("ui_back")
					return true
			return false
		if pressed.call("kick"):
			_locked_in[p] = false
			Audio.play("ui_back")
			return true
		return false
	if pressed.call("left"):
		_cursor[p] = wrapi(_cursor[p] - 1, 0, Game.ROSTER.size())
		_tiles[_cursor[p]].bump()
		Audio.play("ui_move", 0.0, 0.95)
		return true
	if pressed.call("right"):
		_cursor[p] = wrapi(_cursor[p] + 1, 0, Game.ROSTER.size())
		_tiles[_cursor[p]].bump()
		Audio.play("ui_move", 0.0, 1.05)
		return true
	if pressed.call("attack") or pressed.call("jump"):
		if Game.ROSTER[_cursor[p]].get("locked", false):
			_slots[p].shake()
			Audio.play("ui_back", 0.0, 0.7)
			return false
		_locked_in[p] = true
		_podium.flourish(p)
		_tiles[_cursor[p]].bump()
		Audio.play("ui_confirm")
		return true
	if pressed.call("kick"):
		_joined[p] = false
		Audio.play("ui_back", 0.0, 0.85)
		return true
	return false


## Seat a computer player in the first empty slot, with a fighter nobody has picked yet.
func _add_cpu() -> bool:
	var slot := _joined.find(false)
	if slot < 0:
		return false
	var free := range(Game.ROSTER.size()).filter(func(i: int) -> bool:
		return not Game.ROSTER[i].get("locked", false) \
				and not range(MAX_PLAYERS).any(func(q: int) -> bool: return _joined[q] and _cursor[q] == i))
	_cursor[slot] = free.pick_random()
	_joined[slot] = true
	_locked_in[slot] = true
	_cpu[slot] = true
	_tiles[_cursor[slot]].bump()
	_countdown = CPU_START_DELAY   # time to add another
	Audio.play("ui_join", 0.0, 0.8)
	return true


func _remove_cpu(p: int) -> void:
	_cpu[p] = false
	_joined[p] = false
	_locked_in[p] = false


## P1 and P2 always have a keyboard half; P3 and P4 need their own gamepad.
func _available(p: int) -> bool:
	return p < 2 or InputManager.has_pad(p)


# --- State ------------------------------------------------------------------

func _refresh() -> void:
	for i in _tiles.size():
		var tags: Array[Vector2i] = []   # (player, locked in)
		for p in MAX_PLAYERS:
			if _joined[p] and _cursor[p] == i:
				tags.append(Vector2i(p, 1 if _locked_in[p] else 0))
		_tiles[i].tags = tags
	for p in MAX_PLAYERS:
		var slot := _slots[p]
		slot.available = _available(p) or _cpu[p]
		slot.is_cpu = _cpu[p]
		slot.offer_cpu = _person_locked_in()
		slot.joined = _joined[p]
		slot.is_ready = _locked_in[p]
		slot.entry = Game.ROSTER[_cursor[p]]
		_podium.present(p, Game.ROSTER[_cursor[p]].stats if _joined[p] else null)

	var joined := _joined.count(true)
	var all_ready := joined >= MIN_PLAYERS
	for p in MAX_PLAYERS:
		if _joined[p] and not _locked_in[p]:
			all_ready = false
	if all_ready:
		if _countdown < 0.0:
			_countdown = START_DELAY
		_set_title("GET READY!")
		return
	_countdown = -1.0
	# Tell everyone what's still missing, with the actual keys to press.
	var waiting := PackedStringArray()
	for p in MAX_PLAYERS:
		if _joined[p] and not _locked_in[p]:
			waiting.append("P%d [%s]" % [p + 1, KEY_HINTS[p].punch])
	if joined == 0:
		_set_title(TITLE)
	elif joined < MIN_PLAYERS:
		var other := 1 if _joined[0] else 0
		if _person_locked_in():
			_set_title("P%d: [%s] JOINS,  OR DOWN ADDS A CPU" % [other + 1, KEY_HINTS[other].punch])
		else:
			_set_title("P%d: PRESS [%s] TO JOIN" % [other + 1, KEY_HINTS[other].punch])
	else:
		_set_title("LOCK IN: " + "  ".join(waiting))


## Only a person who has locked in can add computer players.
func _person_locked_in() -> bool:
	return range(MAX_PLAYERS).any(func(p: int) -> bool: return _locked_in[p] and not _cpu[p])


func _start() -> void:
	Audio.play("ui_start")
	var picks := {}
	for p in MAX_PLAYERS:
		if _joined[p] and _locked_in[p]:
			picks[p] = Game.ROSTER[_cursor[p]].stats
	var computer: Array[int] = []
	for p in MAX_PLAYERS:
		if _cpu[p] and picks.has(p):
			computer.append(p)
	Game.start_match(picks, computer)


func _unlocked_count() -> int:
	return Game.ROSTER.filter(func(e: Dictionary) -> bool: return not e.get("locked", false)).size()


func _fighter_name(i: int) -> String:
	var entry: Dictionary = Game.ROSTER[i]
	return entry.stats.display_name if entry.stats else entry.get("name", "???")


# --- Background -------------------------------------------------------------

## The chosen stage's picture filling the screen, toned down to dusk, sliding slowly; it cross-fades when the stage
## changes. A turning sunburst for a random stage.
class Backdrop extends Control:
	var _now: Texture2D
	var _was: Texture2D
	var _fade := 1.0
	var _t := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR

	func show_stage(id: String) -> void:
		var path := "res://assets/ui/stages/%s.png" % id
		_was = _now
		_now = load(path) if ResourceLoader.exists(path) else null
		_fade = 0.0

	func _process(delta: float) -> void:
		_t += delta
		_fade = minf(_fade + delta * 3.0, 1.0)
		queue_redraw()

	func _draw() -> void:
		_paint(_was, 1.0)
		_paint(_now, _fade)
		var top := Color(0.1, 0.12, 0.4, 0.35)
		var low := Color(0.03, 0.03, 0.14, 0.75)
		draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)]), PackedColorArray([top, top, low, low]))

	func _paint(picture: Texture2D, alpha: float) -> void:
		if picture:
			var grow := size * 0.05
			var slide := Vector2(sin(_t * 0.12), cos(_t * 0.1) * 0.5) * grow * 0.45
			draw_texture_rect(picture, Rect2(-grow * 0.5 + slide, size + grow), false, Color(0.62, 0.64, 0.86, alpha))
			return
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.13, 0.2, 0.52, alpha))
		MenuArt.sunburst(self, size / 2.0 + Vector2(0, -40), 460.0, 24, _t * 0.1, Color(0, 0, 0, 0), Color(1.0, 0.92, 0.55, 0.1 * alpha))


# --- Roster -----------------------------------------------------------------

## One fighter in the roster: a leaning tile with their picture and name. It lifts, lights up and gets the flags of the
## players pointing at it; a locked-in player's flag is gold-rimmed.
class RosterTile extends Control:
	const LEAN := 8.0
	const PILL := Vector2(18, 11)
	var entry := {}
	var label := ""
	var tags: Array[Vector2i] = []      # (player, locked in)
	var _picture: Texture2D
	var _t := 0.0
	var _bump := 0.0
	var _lift := 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var path := "res://assets/sprites/fighters/%s/portrait.png" % entry.id
		_picture = load(path) if ResourceLoader.exists(path) else null

	func bump() -> void:
		_bump = 1.0

	func _process(delta: float) -> void:
		_t += delta
		_bump = maxf(_bump - delta * 4.0, 0.0)
		_lift = lerpf(_lift, 0.0 if tags.is_empty() else 1.0, 1.0 - exp(-delta * 16.0))
		scale = Vector2.ONE * (1.0 + 0.07 * _lift + 0.12 * _bump * _bump)
		z_index = 0 if tags.is_empty() else 1
		queue_redraw()

	func _quad(y0: float, y1: float, grow := 0.0) -> PackedVector2Array:
		var a := LEAN * (1.0 - y0 / size.y)
		var b := LEAN * (1.0 - y1 / size.y)
		var w := size.x - LEAN - 2.0
		return PackedVector2Array([Vector2(a - grow, y0 - grow), Vector2(a + w + grow, y0 - grow), Vector2(b + w + grow, y1 + grow),
				Vector2(b - grow, y1 + grow)])

	func _draw() -> void:
		var col: Color = FighterPortrait.LOOKS.get(entry.id, FighterPortrait.LOOKS.kai)[0]
		var picked := not tags.is_empty()
		var edge := Color(0.75, 0.82, 1.0, 0.7)
		if picked:
			edge = Game.PLAYER_COLORS[tags[0].x]
			SuburbArt.soft(self, size / 2.0, size * 0.85, Color(edge, 0.55 + 0.2 * sin(_t * 5.0)))
		draw_colored_polygon(_quad(0, size.y, 3.0 if picked else 2.0), MenuArt.INK)
		# With more than one player on it, the edge is shared between their colours.
		for i in maxi(tags.size(), 1):
			var c: Color = Game.PLAYER_COLORS[tags[i].x] if picked else edge
			var n := maxi(tags.size(), 1)
			var y0 := size.y * i / n
			var y1 := size.y * (i + 1) / n
			draw_colored_polygon(_quad(y0, y1, 2.0 if picked else 1.0), c)
		var hi := col.lightened(0.1 if picked else 0.0)
		draw_polygon(_quad(0, size.y), PackedColorArray([hi, hi, col.darkened(0.6), col.darkened(0.6)]))
		if _picture:
			var face := _quad(0, size.y)
			var uvs := PackedVector2Array()
			for p in face:
				uvs.append(Vector2((p.x + (_picture.get_width() - size.x) / 2.0) / _picture.get_width(), (p.y + 1.0) / _picture.get_height()))
			var tint := Color.WHITE if picked else Color(0.86, 0.87, 0.94)
			if entry.get("locked", false):
				tint = Color(0.1, 0.1, 0.16)
			draw_polygon(face, PackedColorArray([tint]), uvs, _picture)
		var strip := _quad(size.y - 12.0, size.y)
		var dark := Color(0.04, 0.05, 0.14, 0.9)
		draw_polygon(strip, PackedColorArray([Color(dark, 0.55), Color(dark, 0.55), dark, dark]))
		var font := SuburbArt.heading_font()
		var fs := 9
		while fs > 6 and font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > size.x - 14.0:
			fs -= 1
		var at := Vector2(0, size.y - 2.8)
		draw_string_outline(font, at, label, HORIZONTAL_ALIGNMENT_CENTER, size.x - 2.0, fs, 4, MenuArt.INK)
		draw_string(font, at, label, HORIZONTAL_ALIGNMENT_CENTER, size.x - 2.0, fs, MenuArt.GOLD if picked else Color.WHITE)
		_draw_flags(font)

	func _draw_flags(font: Font) -> void:
		var gap := minf(1.0, (size.x + 6.0 - tags.size() * PILL.x) / maxf(tags.size() - 1, 1))
		var x := (size.x - tags.size() * PILL.x - (tags.size() - 1) * gap) / 2.0
		for i in tags.size():
			var ready := tags[i].y == 1
			var col: Color = Game.PLAYER_COLORS[tags[i].x]
			var bob := 0.0 if ready else sin(_t * 7.0 + i * 1.7) * 1.2
			var r := Rect2(x, -9.0 + bob, PILL.x, PILL.y)
			var rim := MenuArt.GOLD if ready else MenuArt.INK
			var tip := Vector2(r.get_center().x, r.end.y)
			draw_colored_polygon(PackedVector2Array([tip + Vector2(-5, -1), tip + Vector2(5, -1), tip + Vector2(0, 5)]), rim)
			MenuArt.panel(self, r, rim, col, 1.0)
			draw_colored_polygon(PackedVector2Array([tip + Vector2(-3, -1), tip + Vector2(3, -1), tip + Vector2(0, 2.6)]), col)
			var text := "P%d" % (tags[i].x + 1)
			draw_string_outline(font, Vector2(r.position.x, r.position.y + 8.6), text, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 8, 3, MenuArt.INK)
			draw_string(font, Vector2(r.position.x, r.position.y + 8.6), text, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 8, Color.WHITE)
			x += PILL.x + gap


# --- Stage picker -----------------------------------------------------------

## The stage picker: a leaning bar with the stage's picture, name and blurb, an arrow at each end and the keys that
## change it. The pictures come from scripts/debug/stage_thumb.gd.
class StagePanel extends Control:
	const LEAN := 10.0
	var stage := 0
	var _pictures := {}   # stage id -> Texture2D
	var _bump := 0.0
	var _t := 0.0

	func bump() -> void:
		_bump = 1.0

	func _process(delta: float) -> void:
		_t += delta
		_bump = maxf(_bump - delta * 4.0, 0.0)
		queue_redraw()

	func _slab(x0: float, x1: float, grow := 0.0) -> PackedVector2Array:
		return PackedVector2Array([Vector2(x0 + LEAN - grow, -grow), Vector2(x1 + LEAN + grow, -grow), Vector2(x1 + grow, size.y + grow),
				Vector2(x0 - grow, size.y + grow)])

	func _draw() -> void:
		var font := SuburbArt.heading_font()
		var ids: Array = Game.stage_ids()
		var id: String = ids[clampi(stage, 0, ids.size() - 1)]
		var w := size.x - LEAN
		draw_colored_polygon(_slab(0, w, 2.5), MenuArt.INK)
		draw_colored_polygon(_slab(0, w, 1.0), MenuArt.GOLD)
		var blue := Color(0.12, 0.2, 0.5)
		draw_polygon(_slab(0, w), PackedColorArray([blue.lightened(0.08), blue.darkened(0.2), blue.darkened(0.6), blue.darkened(0.5)]))
		# The picture in a leaning window.
		var pic := _slab(26, 26 + 96)
		var uvs := PackedVector2Array([Vector2(0.09, 0.32), Vector2(0.99, 0.32), Vector2(0.9, 0.94), Vector2(0.0, 0.94)])
		var picture := _picture(id)
		if picture:
			draw_polygon(pic, PackedColorArray([Color.WHITE.lerp(Color(1.6, 1.6, 1.6), _bump)]), uvs, picture)
		else:
			draw_colored_polygon(pic, Color("3a4a9a"))
			_text(font, Vector2(26, 29), "?", 96 + LEAN, 30, MenuArt.GOLD, 8, HORIZONTAL_ALIGNMENT_CENTER)
		draw_line(pic[0], pic[3], MenuArt.GOLD, 1.5)
		draw_line(pic[1], pic[2], MenuArt.GOLD, 1.5)
		var blurb := "A surprise every match!"
		for e: Dictionary in Game.LEVELS:
			if e.id == id:
				blurb = e.blurb
		var tx := 142.0 + 8.0 * _bump
		_text(font, Vector2(tx, 10), "STAGE  %d / %d" % [stage + 1, ids.size()], -1, 7, Color("a8d8ff"), 3)
		_text(font, Vector2(tx, 24), Game.level_name(id).to_upper(), -1, 15, MenuArt.GOLD, 5)
		_text(font, Vector2(tx, 34), blurb, -1, 8, Color.WHITE, 3)
		_text(font, Vector2(0, 16), "Press R, LB / RB", size.x - 40.0, 8, Color(1, 1, 1, 0.85), 3, HORIZONTAL_ALIGNMENT_RIGHT)
		_text(font, Vector2(0, 28), "or click to change", size.x - 40.0, 8, Color(1, 1, 1, 0.6), 3, HORIZONTAL_ALIGNMENT_RIGHT)
		var nudge := sin(_t * 5.0) * 1.5
		var mid := size.y / 2.0
		_arrow(Vector2(10 - nudge, mid), -1.0)
		_arrow(Vector2(size.x - 12 + nudge, mid), 1.0)

	func _arrow(tip: Vector2, dir: float) -> void:
		draw_colored_polygon(PackedVector2Array([tip + Vector2(dir * 2, 0), tip + Vector2(-dir * 11, -10), tip + Vector2(-dir * 11, 10)]), MenuArt.INK)
		draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-dir * 9, -7), tip + Vector2(-dir * 9, 7)]), MenuArt.GOLD)

	func _text(font: Font, at: Vector2, text: String, width: float, fs: int, col: Color, outline: int,
			align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
		draw_string_outline(font, at, text, align, width, fs, outline, MenuArt.INK)
		draw_string(font, at, text, align, width, fs, col)

	func _picture(id: String) -> Texture2D:
		if not _pictures.has(id):
			var path := "res://assets/ui/stages/%s.png" % id
			_pictures[id] = load(path) if ResourceLoader.exists(path) else null
		return _pictures[id]
