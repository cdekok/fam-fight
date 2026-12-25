extends Control
## Character select: each player joins with Punch, picks with Left/Right, locks in with Punch
## and backs out with Kick. The match starts once 2+ players have joined and everyone is ready. A 2 vs 2 (Settings.teams)
## takes four.
## The keys follow the screen. Up from your fighter goes to the panels, to add computer players and pick their fighters
## (in a 2 vs 2 your team comes first); Down goes to the match setup along the bottom (SETUP). Left/Right goes along
## those, Punch changes the one you are on, Pickup takes it back a step, Kick returns to your fighter.
## The match starts by itself when everybody has locked in, or with FIGHT! (or Enter / Start).
## Top to bottom: a tall panel per player with their fighter standing in it, live (SelectPanel, FighterPodium), the
## roster, the match setup and the keys of whoever pressed something last. The chosen stage's picture fills the background.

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
## The match setup along the bottom, from left to right, with how wide each one is.
const SETUP := ["cpu", "stage", "mode", "silly", "rules", "fight"]
const SETUP_WIDTHS := {"cpu": 100.0, "stage": 200.0, "mode": 96.0, "silly": 100.0, "rules": 66.0, "fight": 84.0}
const SETUP_HELP := {
	"cpu": "Fill the empty seats with computer players",
	"mode": "Everybody for themselves, or two teams",
	"silly": "Wobbly heads, moon gravity... a surprise each round",
	"rules": "Rounds to win, weapons, ultimates and more",
	"fight": "Start with everybody who has joined",
}

var _cursor: Array[int] = []
var _joined: Array[bool] = []
var _locked_in: Array[bool] = []
var _cpu: Array[bool] = []        # slots the computer plays
var _filler: Array[bool] = []     # ... only to fill up a 2 vs 2 (Game.fillers)
var _focus: Array[String] = []    # which row each player is on ("seat2": at the panel of slot 2, "pick2": choosing its fighter)
var _tiles: Array[RosterTile] = []
var _slots: Array[SelectPanel] = []
var _podium: FighterPodium
var _title := TITLE
var _countdown := -1.0
var _settings: Control           # the open overlay: the menu (PauseMenu) or the RulesMenu
var _settings_closed_frame := -1
var _over: CanvasLayer           # on top of everything: the open overlay and the table of keys
var _stage_panel: StagePanel
var _cpu_button: SettingBar
var _mode_button: SettingBar
var _silly_button: SettingBar
var _backdrop: Backdrop
var _header: Control
var _controls: Control           # the table of keys, shown with Tab or a click of a stick
var _bars := {}                  # an id from SETUP -> its bar
var _lead := 0                   # who pressed something last: the keys along the bottom are theirs
var _starting := false
var _t := 0.0
var _title_bump := 0.0


func _ready() -> void:
	for p in MAX_PLAYERS:
		_cursor.append(p % _unlocked_count())
		_joined.append(false)
		_locked_in.append(false)
		_cpu.append(false)
		_filler.append(false)
		_focus.append("fighter")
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
				_filler[p] = p in Game.fillers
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
		slot.keys = InputManager.keys_for(p)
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
	_stage_panel.stage = _stage_ids().find(Game.level_id)
	if _stage_panel.stage < 0:
		_stage_panel.stage = _stage_ids().size() - 1
	_cpu_button = SettingBar.new()
	_cpu_button.title = "COMPUTER PLAYERS"
	_cpu_button.verb = "Add"
	_cpu_button.color = Color(0.16, 0.4, 0.3)
	_mode_button = SettingBar.new()
	_mode_button.title = "MODE"
	_mode_button.color = Color(0.62, 0.16, 0.16)
	_silly_button = SettingBar.new()
	_silly_button.title = "SILLY ROUNDS"
	_silly_button.color = Color(0.5, 0.2, 0.62)
	var rules := SettingBar.new()
	rules.title = "MORE"
	rules.value = "RULES"
	rules.color = Color(0.25, 0.3, 0.45)
	rules.cycles = false
	rules.verb = "Open"
	var fight := SettingBar.new()
	fight.value = "FIGHT!"
	fight.color = Color(0.9, 0.36, 0.06)
	fight.cycles = false
	fight.verb = "Go!"
	_bars = {"cpu": _cpu_button, "stage": _stage_panel, "mode": _mode_button, "silly": _silly_button, "rules": rules, "fight": fight}
	var x := 12.0
	for id: String in SETUP:
		var bar: Control = _bars[id]
		bar.position = Vector2(x, 299)
		bar.size = Vector2(SETUP_WIDTHS[id], 38)
		bar.z_index = 2   # its flags go over the lifted roster tiles
		add_child(bar)
		x += SETUP_WIDTHS[id] - 6.0
	_backdrop.show_stage(_stage_ids()[_stage_panel.stage])

	var cinema := Cinema.new()
	add_child(cinema)
	cinema.look("menu")

	var over := CanvasLayer.new()
	over.layer = 3
	add_child(over)
	_over = over
	_controls = ControlsPanel.overlay(VIEW_SIZE)
	over.add_child(_controls)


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
		var k := clampf(_countdown / _start_delay(), 0.0, 1.0)
		ci.draw_rect(Rect2(VIEW_SIZE.x / 2.0 - 90, 26, 180, 3), Color(MenuArt.INK, 0.8))
		ci.draw_rect(Rect2(VIEW_SIZE.x / 2.0 - 90 * k, 26, 180 * k, 3), MenuArt.GOLD)
	_draw_hints(ci)


## What the keys do right now for whoever pressed something last (or how to join), with their own keys.
func _draw_hints(ci: Control) -> void:
	var p := _lead
	if not _joined[p] or _cpu[p]:
		p = range(MAX_PLAYERS).find_custom(func(q: int) -> bool: return _joined[q] and not _cpu[q])
	var y := 352.0
	if p < 0:
		MenuArt.key_hints(ci, VIEW_SIZE.x / 2.0, y, [["%s / %s" % [_keys(0).punch, _keys(1).punch], "Join"],
				["Enter / Start", "Quick fight"], ["%s / %s" % [_keys(0).kick, _keys(1).kick], "Title screen"],
				["Tab / Stick click", "Controls"], ["Esc / Select", "Menu"]])
		return
	var keys := _keys(p)
	var hints := []
	var help := ""
	if _focus[p] in SETUP:
		hints = [[keys.sides, "Move"]]
		match _focus[p]:
			"cpu":
				hints += [[keys.punch, "Add"], [keys.pickup, "Remove"]]
			"rules":
				hints.append([keys.punch, "Open"])
			"fight":
				hints.append([keys.punch, "Fight!"])
			_:
				hints += [[keys.punch, "Next"], [keys.pickup, "Previous"]]
		hints.append([keys.kick, "Back"])
		help = _stage_panel.blurb() if _focus[p] == "stage" else SETUP_HELP[_focus[p]]
	elif _focus[p] == "team":
		hints = [[keys.sides, "Switch team"], [keys.down, "Your fighter"]]
	elif _focus[p].begins_with("pick"):
		hints = [[keys.sides, "Pick the computer's fighter"], [keys.punch, "Done"]]
	elif _focus[p].begins_with("seat"):
		hints = [[keys.sides, "Other seat"], [keys.punch, "Pick its fighter" if _cpu[_seat_of(p)] else "Add a computer player"]]
		if _cpu[_seat_of(p)]:
			hints.append([keys.pickup, "Remove"])
		hints.append([keys.kick, "Back"])
	else:
		if _locked_in[p]:
			hints = [[keys.kick, "Change fighter"]]
		else:
			hints = [[keys.sides, "Pick fighter"], [keys.punch, "Ready"], [keys.kick, "Leave"]]
		if Settings.teams and not _locked_in[p]:
			hints.append([keys.up, "Team"])
		elif range(MAX_PLAYERS).any(_is_open_seat):
			hints.append([keys.up, "Computer players"])
		hints.append([keys.down, "Match setup"])
		var pad := InputManager.using_pad(p)
		hints += [["Stick click" if pad else "Tab", "Controls"], ["Select" if pad else "Esc", "Menu"]]
	var font := SuburbArt.heading_font()
	var flag := Rect2(12, 342, 20, 12)
	MenuArt.panel(ci, flag, MenuArt.INK, Game.player_color(p), 1.0)
	ci.draw_string_outline(font, Vector2(12, y - 0.5), "P%d" % (p + 1), HORIZONTAL_ALIGNMENT_CENTER, 20, 8, 3, MenuArt.INK)
	ci.draw_string(font, Vector2(12, y - 0.5), "P%d" % (p + 1), HORIZONTAL_ALIGNMENT_CENTER, 20, 8, Color.WHITE)
	var x := 40.0
	for h: Array in hints:
		x += MenuArt.key_hint(ci, Vector2(x, y), h[0], h[1]) + 12.0
	if help != "":
		ci.draw_string_outline(font, Vector2(x, y), help, HORIZONTAL_ALIGNMENT_RIGHT, 628.0 - x, 8, 3, MenuArt.INK)
		ci.draw_string(font, Vector2(x, y), help, HORIZONTAL_ALIGNMENT_RIGHT, 628.0 - x, 8, Color("a8d8ff"))


func _keys(p: int) -> Dictionary:
	return InputManager.keys_for(p)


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
## With nobody there P1 and P2 are added, so two keyboard players can start right away; somebody on their own gets a
## computer player to fight. In a 2 vs 2 the computer takes the empty seats.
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
		var menu := PauseMenu.new()
		menu.on_select = true
		_open_settings(menu)
		get_viewport().set_input_as_handled()
		return
	var start_key := key and key.pressed and not key.echo and not key.alt_pressed and \
			key.physical_keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE] and not InputManager.is_menu_key(key.physical_keycode)
	var start_button := button and button.pressed and button.button_index == JOY_BUTTON_START
	if (start_key or start_button) and not _controls.visible:
		_fight_now()


func _fight_now() -> void:
	if Settings.teams:
		if _joined.count(true) == 0:
			_joined[0] = true
		while _joined.has(false):
			_add_cpu()
	elif _joined.count(true) == 0:
		_joined[0] = true
		_joined[1] = true
	elif _joined.count(true) < MIN_PLAYERS:
		_add_cpu()
	for p in MAX_PLAYERS:
		if _joined[p] and Game.ROSTER[_cursor[p]].get("locked", false):
			_cursor[p] = p % _unlocked_count()   # can't fight as a locked fighter yet
		_locked_in[p] = _joined[p]
	_refresh()
	_start()


## The mouse: the left half of a bar of the match setup goes back, the right half forward (right-click always goes
## back), and so do the computer players' panels. An empty panel gets a computer player. The roster picks P1's fighter;
## a second click locks it in. In _input, as the screen's Controls would swallow the click.
func _input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if _settings or not click or not click.pressed \
			or click.button_index not in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		return
	var view := get_viewport()   # FIGHT! leaves this scene at once
	if _controls.visible:
		_controls.visible = false
		Audio.play("ui_back")
	elif not _click(click.position, click.button_index == MOUSE_BUTTON_RIGHT):
		return
	view.set_input_as_handled()


func _click(at: Vector2, right_button: bool) -> bool:
	for id: String in SETUP:
		var bar: Control = _bars[id]
		if bar.has_point_on(at - bar.position):
			_change_setup(id, -1 if right_button or at.x < bar.position.x + bar.size.x / 2.0 else 1)
			if id != "fight":
				_refresh()
			return true
	for i in _tiles.size():
		if Rect2(_tiles[i].position, _tiles[i].size).has_point(at):
			_click_fighter(i)
			_refresh()
			return true
	for p in MAX_PLAYERS:
		var seat := Rect2(_slots[p].position, _slots[p].size)
		if not seat.has_point(at) or not _is_open_seat(p):
			continue
		if _cpu[p]:
			_change_cpu_fighter(p, -1 if right_button or at.x < seat.get_center().x else 1)
		elif _people() > 0:
			_add_cpu(p)
		else:
			_joined[0] = true
			Audio.play("ui_join")
		_refresh()
		return true
	return false


func _click_fighter(i: int) -> void:
	if _cpu[0]:
		_remove_cpu(0)
	_lead = 0
	_focus[0] = "fighter"
	if _joined[0] and _cursor[0] == i and not _locked_in[0]:
		_lock_in(0)
		return
	_joined[0] = true
	_locked_in[0] = false
	_cursor[0] = i
	_tiles[i].bump()
	Audio.play("ui_move")


func _open_settings(menu: Control) -> void:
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
	_over.add_child(_settings)   # above the lifted roster tiles, whatever their z_index


func _process(delta: float) -> void:
	_t += delta
	_title_bump = maxf(_title_bump - delta * 4.0, 0.0)
	_header.queue_redraw()
	_name_keys()
	# While the settings are open (and on the frame they close) the players' presses belong to them.
	if _settings or _starting or Engine.get_process_frames() == _settings_closed_frame:
		return
	if _controls.visible:   # so nobody changes anything behind it
		if InputManager.anyone_confirmed() or range(MAX_PLAYERS).any(func(p: int) -> bool:
				return Input.is_action_just_pressed(InputManager.menu_action(p, "kick"))):
			_controls.visible = false
			Audio.play("ui_back")
		return
	# Any player can open the match rules, joined or not: Taunt (E, L, RT).
	for p in MAX_PLAYERS:
		if _available(p) and Input.is_action_just_pressed(InputManager.menu_action(p, "taunt")):
			_open_settings(RulesMenu.new())
			return
	# A shortcut on the gamepads, joined or not: RB and LB change the stage.
	for p in MAX_PLAYERS:
		if not _available(p) or not InputManager.using_pad(p):
			continue
		var step := 0
		if Input.is_action_just_pressed(InputManager.menu_action(p, "special")):
			step = -1
		elif Input.is_action_just_pressed(InputManager.menu_action(p, "block")):
			step = 1
		if step != 0:
			_cycle_stage(step)
			break
	var changed := false
	for p in MAX_PLAYERS:
		if _cpu[p]:
			if _available(p) and InputManager.confirm_pressed(p):
				_remove_cpu(p)   # a person takes the seat
				_joined[p] = true
				_lead = p
				Audio.play("ui_join")
				changed = true
		elif _available(p):
			if _handle_player(p):
				_lead = p
				changed = true
			if _settings or _starting:
				return   # they opened the rules or started the match
		elif _joined[p]:
			_joined[p] = false   # their gamepad was unplugged
			_locked_in[p] = false
			_focus[p] = "fighter"
			changed = true
	if changed:
		_refresh()
	if _countdown >= 0.0:
		_countdown -= delta
		if _countdown < 0.0:
			_start()


func _handle_player(p: int) -> bool:
	var pressed := func(action: String) -> bool:
		return Input.is_action_just_pressed(InputManager.menu_action(p, action))
	if not _joined[p]:
		if pressed.call("attack") or pressed.call("jump"):
			_joined[p] = true
			Audio.play("ui_join")
			return true
		if pressed.call("kick") and _people() == 0 and _t > 0.3:
			_starting = true
			Audio.play("ui_back")
			Game.go_to_title()
		return false
	# (Before the jump check: on the keyboard Up is also Jump.)
	if pressed.call("up"):
		return _move_focus(p, -1)
	if pressed.call("down"):
		return _move_focus(p, 1)
	if _focus[p].begins_with("seat"):
		if pressed.call("left"):
			return _move_seat(p, -1)
		if pressed.call("right"):
			return _move_seat(p, 1)
		if pressed.call("attack") or pressed.call("jump"):
			return _activate_seat(p)
		var seat := _seat_of(p)
		if pressed.call("pickup") and _cpu[seat] and not _focus.has("pick%d" % seat):
			_remove_cpu(seat)
			Audio.play("ui_back")
			return true
	if _focus[p].begins_with("pick") and pressed.call("kick"):
		_focus[p] = "seat%d" % _seat_of(p)
		Audio.play("ui_back")
		return true
	if _focus[p] in SETUP:
		if pressed.call("left") or pressed.call("right"):
			var step := 1 if pressed.call("right") else -1
			_focus[p] = SETUP[wrapi(SETUP.find(_focus[p]) + step, 0, SETUP.size())]
			Audio.play("ui_move", 0.0, 0.9)
			return true
		if pressed.call("attack") or pressed.call("jump"):
			_change_setup(_focus[p], 1)
			return true
		if pressed.call("pickup") and _focus[p] not in ["rules", "fight"]:
			_change_setup(_focus[p], -1)
			return true
	elif _focus[p] != "fighter":   # their team, or a computer player's fighter
		if pressed.call("left") or pressed.call("right"):
			if _focus[p] == "team":
				return _switch_team(p)
			_change_cpu_fighter(_seat_of(p), 1 if pressed.call("right") else -1)
			return true
	if _focus[p] != "fighter":
		if pressed.call("attack") or pressed.call("jump") or pressed.call("kick"):
			_focus[p] = "fighter"   # done here
			Audio.play("ui_confirm")
			return true
		return false
	if _locked_in[p]:
		if pressed.call("kick"):
			_locked_in[p] = false
			Audio.play("ui_back")
			return true
		if pressed.call("left"):
			return _move_seat(p, -1)
		if pressed.call("right"):
			return _move_seat(p, 1)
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
		_lock_in(p)
		return true
	if pressed.call("kick"):
		_joined[p] = false
		Audio.play("ui_back", 0.0, 0.85)
		return true
	return false


func _lock_in(p: int) -> void:
	_locked_in[p] = true
	_podium.flourish(p)
	_tiles[_cursor[p]].bump()
	Audio.play("ui_confirm")


## Up or down a row, in the order they are on the screen. Only somebody who is still choosing can go to their team.
func _move_focus(p: int, dir: int) -> bool:
	var rows := ["fighter", "setup"]
	if Settings.teams and not _locked_in[p]:
		rows.push_front("team")
	if range(MAX_PLAYERS).any(_is_open_seat):
		rows.push_front("seats")
	var from := "seats" if _seat_of(p) >= 0 else ("setup" if _focus[p] in SETUP else _focus[p])
	var to: String = rows[clampi(rows.find(from) + dir, 0, rows.size() - 1)]
	if to == from:
		return false
	if to == "seats":
		return _move_seat(p, 1)
	if to == "setup":   # straight to FIGHT! when everybody is ready
		to = "fight" if _everybody_ready() else "cpu"
	_focus[p] = to
	Audio.play("ui_move", 0.0, 0.9)
	return true


## Change one of the match setup's bars, a step on or back.
func _change_setup(id: String, step: int) -> void:
	match id:
		"cpu":
			if step < 0:
				_drop_cpu()
			elif _people() == 0 or not _add_cpu():
				_cpu_button.shake()
				Audio.play("ui_back", 0.0, 0.7)
		"stage":
			_cycle_stage(step)
		"mode":
			_switch_mode()
		"silly":
			_change_silly(step)
		"rules":
			_open_settings(RulesMenu.new())
		"fight":
			_fight_now()


## A panel without a person: a computer player's or an empty one.
func _is_open_seat(q: int) -> bool:
	return _cpu[q] or not _joined[q]


## The slot whose panel player `p` is at or choosing for, or -1.
func _seat_of(p: int) -> int:
	return _focus[p].right(1).to_int() if _focus[p].begins_with("seat") or _focus[p].begins_with("pick") else -1


## To the next open seat, starting from the player's own panel.
func _move_seat(p: int, step: int) -> bool:
	var q := _seat_of(p) if _seat_of(p) >= 0 else p
	for i in MAX_PLAYERS:
		q = wrapi(q + step, 0, MAX_PLAYERS)
		if _is_open_seat(q):
			break
	if not _is_open_seat(q) or _focus[p] == "seat%d" % q:
		return false
	_focus[p] = "seat%d" % q
	Audio.play("ui_move", 0.0, 0.9)
	return true


## Start choosing the fighter of the seat player `p` is at, with a new computer player if it is empty. One at a time.
func _activate_seat(p: int) -> bool:
	var q := _seat_of(p)
	if _focus.has("pick%d" % q):
		_slots[q].shake()
		Audio.play("ui_back", 0.0, 0.7)
		return false
	if _cpu[q]:
		Audio.play("ui_confirm")
	else:
		_add_cpu(q)
	_focus[p] = "pick%d" % q
	return true


## Give the computer player in slot `p` the next or previous fighter, skipping the locked ones.
func _change_cpu_fighter(p: int, step: int) -> void:
	_cursor[p] = wrapi(_cursor[p] + step, 0, Game.ROSTER.size())
	while Game.ROSTER[_cursor[p]].get("locked", false):
		_cursor[p] = wrapi(_cursor[p] + step, 0, Game.ROSTER.size())
	_tiles[_cursor[p]].bump()
	_countdown = CPU_START_DELAY   # time to keep looking
	Audio.play("ui_move", 0.0, 1.0 + 0.05 * step)


func _switch_mode() -> void:
	Settings.teams = not Settings.teams
	Settings.save()
	Audio.play("ui_confirm")


## Rounds with a random daft effect: never, now and then, always, or two or three at a time (see SillyRounds).
func _change_silly(step: int) -> void:
	var choices := Settings.SILLY_CHOICES
	Settings.silly_rounds = choices[wrapi(choices.find(Settings.silly_rounds) + step, 0, choices.size())]
	Settings.save()
	Audio.play("ui_move" if Settings.silly_rounds == "off" else "boing", -4.0)


## To the other team, trading places with somebody there: an empty seat if there is one, else a computer player, else
## somebody who is still choosing. Not with somebody who has locked in.
func _switch_team(p: int) -> bool:
	var best := -1
	var best_rank := 3
	for q in MAX_PLAYERS:
		if Game.teams[q] == Game.teams[p]:
			continue
		var rank := 0
		if _joined[q]:
			rank = 1 if _cpu[q] else (3 if _locked_in[q] else 2)
		if rank < best_rank:
			best = q
			best_rank = rank
	if best < 0:
		_slots[p].shake()
		Audio.play("ui_back", 0.0, 0.7)
		return false
	var mine := Game.teams[p]
	Game.teams[p] = Game.teams[best]
	Game.teams[best] = mine
	Audio.play("ui_move", 0.0, 1.3)
	return true


## Seat a computer player in `slot` (-1: the first empty one), with a fighter nobody has picked yet.
func _add_cpu(slot := -1) -> bool:
	if slot < 0:
		slot = _joined.find(false)
	if slot < 0:
		return false
	var free := range(Game.ROSTER.size()).filter(func(i: int) -> bool:
		return not Game.ROSTER[i].get("locked", false) \
				and not range(MAX_PLAYERS).any(func(q: int) -> bool: return _joined[q] and _cursor[q] == i))
	_cursor[slot] = free.pick_random()
	_joined[slot] = true
	_locked_in[slot] = true
	_cpu[slot] = true
	_filler[slot] = Settings.teams
	_tiles[_cursor[slot]].bump()
	_countdown = CPU_START_DELAY   # time to add another
	Audio.play("ui_join", 0.0, 0.8)
	return true


## The last computer player leaves.
func _drop_cpu() -> bool:
	var p := _cpu.rfind(true)
	if p < 0:
		return false
	_remove_cpu(p)
	Audio.play("ui_back")
	return true


func _remove_cpu(p: int) -> void:
	_cpu[p] = false
	_filler[p] = false
	_joined[p] = false
	_locked_in[p] = false


## P1 and P2 always have a keyboard half; P3 and P4 need their own gamepad.
func _available(p: int) -> bool:
	return p < 2 or InputManager.has_pad(p)


# --- State ------------------------------------------------------------------

func _refresh() -> void:
	Game.team_match = Settings.teams
	if not Settings.teams:
		for p in MAX_PLAYERS:
			if _filler[p]:
				_remove_cpu(p)
			if _focus[p] == "team":
				_focus[p] = "fighter"
	for p in MAX_PLAYERS:
		var seat := _seat_of(p)
		if seat >= 0 and not _is_open_seat(seat):
			_focus[p] = "fighter"   # a person took it
		elif seat >= 0 and not _cpu[seat]:
			_focus[p] = "seat%d" % seat   # the computer player left
	_cpu_button.value = str(_cpu.count(true))
	for id: String in SETUP:
		_bars[id].focus = _players_on(id)
	_mode_button.value = "2 VS 2" if Settings.teams else "FREE FOR ALL"
	_silly_button.value = Settings.SILLY_NAMES[Settings.silly_rounds].to_upper()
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
		slot.choosing = _focus.has("pick%d" % p)
		slot.seat_focus = _players_on(("pick%d" if slot.choosing else "seat%d") % p)
		slot.team = Game.teams[p] if Settings.teams else -1
		slot.team_focus = _focus[p] == "team"
		slot.offer_cpu = _people() > 0
		slot.joined = _joined[p]
		slot.is_ready = _locked_in[p] and not slot.choosing
		slot.entry = Game.ROSTER[_cursor[p]]
		_podium.present(p, Game.ROSTER[_cursor[p]].stats if _joined[p] else null)

	_name_keys()

	var joined := _joined.count(true)
	var needed := Game.TEAM_PLAYERS if Settings.teams else MIN_PLAYERS
	var all_ready := _everybody_ready()
	_bars.fight.glow = all_ready
	var busy := _focus.find_custom(func(row: String) -> bool: return row != "fighter")
	if all_ready and busy >= 0:
		_countdown = -1.0   # somebody is still setting things up
		_set_title("READY WHEN YOU ARE!" if _focus[busy] in SETUP
				else "PRESS [%s] WHEN YOU'RE DONE" % _keys(busy)["punch" if _focus[busy].begins_with("pick") else "kick"])
		return
	if all_ready:
		if _countdown < 0.0:
			_countdown = _start_delay()
		_set_title("GET READY!")
		return
	_countdown = -1.0
	# Tell everyone what's still missing. Each panel shows its player's own keys.
	var waiting := PackedStringArray()
	for p in MAX_PLAYERS:
		if _joined[p] and not _locked_in[p]:
			waiting.append("P%d" % (p + 1))
	if _people() == 0 or not _person_locked_in():
		_set_title("2 VS 2:  " + TITLE if Settings.teams else TITLE)
	elif joined < needed:
		_set_title("2 VS 2:  %d MORE!  UP ADDS A CPU" % (needed - joined) if Settings.teams else "WHO JOINS?  UP ADDS A CPU")
	else:
		_set_title("WAITING FOR " + " & ".join(waiting))


## Enough players, at least one of them a person, and everybody has locked in.
func _everybody_ready() -> bool:
	return _joined.count(true) >= (Game.TEAM_PLAYERS if Settings.teams else MIN_PLAYERS) and _people() > 0 \
			and range(MAX_PLAYERS).all(func(p: int) -> bool: return _locked_in[p] or not _joined[p])


## The players' own keys on the panels and bars. They change when somebody swaps the keyboard for a gamepad.
func _name_keys() -> void:
	for slot in _slots:
		slot.keys = _keys(slot.player_index)
		if slot.seat_focus:
			slot.seat_keys = _keys(slot.seat_focus[0])
	for bar: Control in _bars.values():
		if bar.focus:
			bar.focus_key = _keys(bar.focus[0]).punch


func _players_on(row: String) -> Array[int]:
	var on: Array[int] = []
	for p in MAX_PLAYERS:
		if _joined[p] and _focus[p] == row:
			on.append(p)
	return on


## Longer while there are seats a computer player could take, so there is time to go there.
func _start_delay() -> float:
	return START_DELAY if _people() == MAX_PLAYERS else CPU_START_DELAY


## How many people have joined.
func _people() -> int:
	return _joined.count(true) - _cpu.count(true)


func _person_locked_in() -> bool:
	return range(MAX_PLAYERS).any(func(p: int) -> bool: return _locked_in[p] and not _cpu[p])


func _start() -> void:
	if _starting:
		return
	_starting = true
	Audio.play("ui_start")
	var picks := {}
	for p in MAX_PLAYERS:
		if _joined[p] and _locked_in[p]:
			picks[p] = Game.ROSTER[_cursor[p]].stats
	var computer: Array[int] = []
	for p in MAX_PLAYERS:
		if _cpu[p] and picks.has(p):
			computer.append(p)
	var extra: Array[int] = []
	extra.assign(computer.filter(func(p: int) -> bool: return _filler[p]))
	Game.start_match(picks, computer, extra)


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
			edge = Game.player_color(tags[0].x)
			SuburbArt.soft(self, size / 2.0, size * 0.85, Color(edge, 0.55 + 0.2 * sin(_t * 5.0)))
		draw_colored_polygon(_quad(0, size.y, 3.0 if picked else 2.0), MenuArt.INK)
		# With more than one player on it, the edge is shared between their colours.
		for i in maxi(tags.size(), 1):
			var c: Color = Game.player_color(tags[i].x) if picked else edge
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
			var col: Color = Game.player_color(tags[i].x)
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


# --- Computer players and mode ----------------------------------------------

## A leaning button in the match setup. It says which key changes it for the player who is on it; under the mouse it
## shows an arrow for each half that can be clicked.
class SettingBar extends Control:
	const LEAN := 10.0
	var title := ""
	var verb := "Next"             # what Punch does here
	var cycles := true              # has a value to go through; else it just does something
	var glow := false
	var focus_key := ""             # what the first player on it presses
	var value := "":
		set(v):
			if v != value:
				_bump = 1.0
			value = v
	var color := Color.WHITE
	var focus: Array[int] = []      # the players who are on it
	var _bump := 0.0
	var _shake := 0.0
	var _t := 0.0

	func shake() -> void:
		_shake = 0.25

	func has_point_on(at: Vector2) -> bool:
		return Geometry2D.is_point_in_polygon(at, _slab(0.0))

	func _process(delta: float) -> void:
		_t += delta
		_shake = maxf(_shake - delta, 0.0)
		_bump = maxf(_bump - delta * 4.0, 0.0)
		queue_redraw()

	func _slab(grow: float) -> PackedVector2Array:
		return PackedVector2Array([Vector2(LEAN - grow, -grow), Vector2(size.x + grow, -grow),
				Vector2(size.x - LEAN + grow, size.y + grow), Vector2(-grow, size.y + grow)])

	func _draw() -> void:
		var hover := has_point_on(get_local_mouse_position())
		draw_set_transform(Vector2(sin(_shake * 80.0) * 10.0 * _shake, 0.0))
		if glow:
			SuburbArt.soft(self, size / 2.0, size * Vector2(0.8, 1.1), Color(MenuArt.GOLD_LIGHT, 0.5 + 0.3 * sin(_t * 5.0)))
		draw_colored_polygon(_slab(5.5 if focus else 2.5), MenuArt.INK)
		draw_colored_polygon(_slab(4.0 if focus else 1.0), Color.WHITE if hover and not focus else focus_edge(focus, _t))
		var c := color.lightened(0.12 if hover or focus else 0.0)
		draw_polygon(_slab(0.0), PackedColorArray([c.lightened(0.08), c, c.darkened(0.45), c.darkened(0.4)]))
		_text(Vector2(0, 10), title, 7, Color("ffe6d8"), 3)
		var room := size.x - (38.0 if hover and cycles else 20.0)
		var fs := 15 if cycles else 17
		while fs > 8 and SuburbArt.heading_font().get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > room:
			fs -= 1
		_text(Vector2(0, 24.5), value, fs + roundi(2.0 * _bump), MenuArt.GOLD, 5)
		if focus:
			draw_key(self, focus_key, verb, size.x / 2.0)
		if hover and cycles:
			for dir: float in [-1.0, 1.0]:
				var tip := Vector2(size.x / 2.0 + dir * (size.x / 2.0 - 10.0), size.y / 2.0)
				draw_colored_polygon(PackedVector2Array([tip + Vector2(dir * 1.5, 0), tip + Vector2(-dir * 7, -6),
						tip + Vector2(-dir * 7, 6)]), MenuArt.INK)
				draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-dir * 6, -4), tip + Vector2(-dir * 6, 4)]), MenuArt.GOLD)
		draw_flags(self, focus)
		draw_set_transform(Vector2.ZERO)

	## The key to press, along the bottom of a bar.
	static func draw_key(ci: Control, key: String, text: String, center_x: float) -> void:
		MenuArt.key_hints(ci, center_x, 35.0, [[key, text]], 7)

	func _text(at: Vector2, text: String, fs: int, col: Color, outline: int) -> void:
		var font := SuburbArt.heading_font()
		draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, outline, MenuArt.INK)
		draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, col)

	## The edge of a bar: gold, or pulsing in the colour of the player who is on it.
	static func focus_edge(players: Array[int], t: float) -> Color:
		if players.is_empty():
			return MenuArt.GOLD
		return Game.player_color(players[0]).lerp(Color.WHITE, 0.35 + 0.3 * sin(t * 6.0))

	## The flags of the players who are on a bar, along its top edge.
	static func draw_flags(ci: Control, players: Array[int]) -> void:
		var font := SuburbArt.heading_font()
		for i in players.size():
			var r := Rect2(LEAN + 4.0 + i * 20.0, -9.0, 18.0, 11.0)
			MenuArt.panel(ci, r, MenuArt.INK, Game.player_color(players[i]), 1.0)
			ci.draw_string_outline(font, r.position + Vector2(0, 8.6), "P%d" % (players[i] + 1), HORIZONTAL_ALIGNMENT_CENTER,
					r.size.x, 8, 3, MenuArt.INK)
			ci.draw_string(font, r.position + Vector2(0, 8.6), "P%d" % (players[i] + 1), HORIZONTAL_ALIGNMENT_CENTER,
					r.size.x, 8, Color.WHITE)


# --- Stage picker -----------------------------------------------------------

## The stage picker: a leaning bar with the stage's picture and name, that works like a SettingBar. The pictures come from scripts/debug/stage_thumb.gd.
class StagePanel extends Control:
	const LEAN := 10.0
	var stage := 0
	var focus: Array[int] = []      # the players who are on it
	var focus_key := ""
	var _pictures := {}   # stage id -> Texture2D
	var _bump := 0.0
	var _t := 0.0

	func bump() -> void:
		_bump = 1.0

	func has_point_on(at: Vector2) -> bool:
		return Geometry2D.is_point_in_polygon(at, _slab(0, size.x - LEAN))

	func blurb() -> String:
		for e: Dictionary in Game.LEVELS:
			if e.id == Game.stage_ids()[stage]:
				return e.blurb
		return "A surprise every match!"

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
		draw_colored_polygon(_slab(0, w, 5.5 if focus else 2.5), MenuArt.INK)
		var hover := has_point_on(get_local_mouse_position())
		draw_colored_polygon(_slab(0, w, 4.0 if focus else 1.0), Color.WHITE if hover and not focus else SettingBar.focus_edge(focus, _t))
		var blue := Color(0.12, 0.2, 0.5)
		draw_polygon(_slab(0, w), PackedColorArray([blue.lightened(0.08), blue.darkened(0.2), blue.darkened(0.6), blue.darkened(0.5)]))
		# The picture in a leaning window.
		var pic := _slab(0, 72)
		var uvs := PackedVector2Array([Vector2(0.09, 0.32), Vector2(0.77, 0.32), Vector2(0.68, 0.94), Vector2(0.0, 0.94)])
		var picture := _picture(id)
		if picture:
			draw_polygon(pic, PackedColorArray([Color.WHITE.lerp(Color(1.6, 1.6, 1.6), _bump)]), uvs, picture)
		else:
			draw_colored_polygon(pic, Color("3a4a9a"))
			_text(font, Vector2(0, 29), "?", 72 + LEAN, 30, MenuArt.GOLD, 8, HORIZONTAL_ALIGNMENT_CENTER)
		draw_line(pic[0], pic[3], MenuArt.GOLD, 1.5)
		draw_line(pic[1], pic[2], MenuArt.GOLD, 1.5)
		var tx := 86.0
		var room := size.x - tx - 14.0
		var text := Game.level_name(id).to_upper()
		var fs := 15
		while fs > 8 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > room:
			fs -= 1
		_text(font, Vector2(tx, 10), "STAGE  %d / %d" % [stage + 1, ids.size()], -1, 7, Color("a8d8ff"), 3)
		_text(font, Vector2(tx + 6.0 * _bump, 24.5), text, -1, fs, MenuArt.GOLD, 5)
		if focus:
			SettingBar.draw_key(self, focus_key, "Next", tx + 50.0)
		if hover:
			_arrow(Vector2(12, size.y / 2.0), -1.0)
			_arrow(Vector2(size.x - 9, size.y / 2.0), 1.0)
		SettingBar.draw_flags(self, focus)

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
