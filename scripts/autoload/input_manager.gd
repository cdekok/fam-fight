extends Node
## Creates per-player input actions: p1_left, p1_jump, p2_attack, ... The keys and buttons can be changed (ControlsMenu),
## which Settings saves. The menus use actions of their own (p1_menu_kick, see menu_action): on the keyboard those are the
## player's keys too, but on a gamepad always the standard buttons, so A picks and B goes back whatever the fight uses them for.
## P1 = WASD keys + gamepad 0 (the Steam Deck's built-in controls), P2 = arrow keys + gamepad 1,
## P3/P4 = gamepads 2/3. "Gamepad N" means the Nth pad to connect, not Godot's device id: those ids can
## have gaps (reconnects, Bluetooth on macOS), so each pad is given the first free player slot.

const ACTIONS := ["left", "right", "up", "down", "jump", "attack", "kick", "block", "pickup", "special", "taunt"]

const KEYS := [
	{"left": KEY_A, "right": KEY_D, "up": KEY_W, "down": KEY_S, "jump": KEY_W,
	 "attack": KEY_F, "kick": KEY_G, "pickup": KEY_R, "block": KEY_H, "special": KEY_T,
	 "taunt": KEY_E},
	{"left": KEY_LEFT, "right": KEY_RIGHT, "up": KEY_UP, "down": KEY_DOWN, "jump": KEY_UP,
	 "attack": KEY_PERIOD, "kick": KEY_SLASH, "pickup": KEY_COMMA, "block": KEY_SEMICOLON,
	 "special": KEY_APOSTROPHE, "taunt": KEY_L},
]

## A gamepad button or trigger is one number: PAD_BASE + the button, or TRIGGER_BASE + the axis (so none is ever a key's).
const PAD_BASE := 1 << 28
const TRIGGER_BASE := PAD_BASE + 1000
const TRIGGERS := [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]
const PAD_BUTTONS := {
	"jump": PAD_BASE + JOY_BUTTON_A, "attack": PAD_BASE + JOY_BUTTON_X, "kick": PAD_BASE + JOY_BUTTON_B,
	"pickup": PAD_BASE + JOY_BUTTON_Y, "block": PAD_BASE + JOY_BUTTON_RIGHT_SHOULDER,
	"special": PAD_BASE + JOY_BUTTON_LEFT_SHOULDER, "taunt": TRIGGER_BASE + JOY_AXIS_TRIGGER_RIGHT,
}
## KEYS and PAD_BUTTONS are the standard controls, which the player can change (ControlsMenu). These are always the same.
const PAD_MOVES := {
	"left": {"dpad": JOY_BUTTON_DPAD_LEFT, "stick": [JOY_AXIS_LEFT_X, -1.0]},
	"right": {"dpad": JOY_BUTTON_DPAD_RIGHT, "stick": [JOY_AXIS_LEFT_X, 1.0]},
	"up": {"dpad": JOY_BUTTON_DPAD_UP, "stick": [JOY_AXIS_LEFT_Y, -1.0]},
	"down": {"dpad": JOY_BUTTON_DPAD_DOWN, "stick": [JOY_AXIS_LEFT_Y, 1.0]},
}
## What the menus and the window need for themselves.
const MENU_KEYS := [KEY_ESCAPE, KEY_TAB, KEY_ENTER, KEY_KP_ENTER, KEY_F11]
const MENU_BUTTONS := [JOY_BUTTON_START, JOY_BUTTON_BACK, JOY_BUTTON_GUIDE, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN,
		JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]
const BUTTON_NAMES := {
	PAD_BASE + JOY_BUTTON_A: "A", PAD_BASE + JOY_BUTTON_B: "B", PAD_BASE + JOY_BUTTON_X: "X", PAD_BASE + JOY_BUTTON_Y: "Y",
	PAD_BASE + JOY_BUTTON_LEFT_SHOULDER: "LB", PAD_BASE + JOY_BUTTON_RIGHT_SHOULDER: "RB",
	PAD_BASE + JOY_BUTTON_LEFT_STICK: "L3", PAD_BASE + JOY_BUTTON_RIGHT_STICK: "R3",
	TRIGGER_BASE + JOY_AXIS_TRIGGER_LEFT: "LT", TRIGGER_BASE + JOY_AXIS_TRIGGER_RIGHT: "RT",
}

## Picks things in the menus, next to Punch: A on a gamepad. An action of its own, as Jump is also Up on the keyboard.
const MENU_ACTION := "confirm"
## The same from any gamepad at all, also one without a player slot: Start and the D-pad work on those in the menus too.
const ANY_CONFIRM := "any_confirm"

## What to call the buttons in the menus' hints (see keys_for).
const PAD_NAMES := {"punch": "A", "kick": "B", "pickup": "Y", "sides": "Left / Right", "up": "Up", "down": "Down"}

signal controls_changed

const MAX_PLAYERS := 4
## Computer players press actions of their own (p5_..p8_), so they never drive the menus.
const BOT_SLOTS := 4

## The keys of P1 and P2 (action -> physical keycode) and the buttons of every gamepad now.
var keys: Array = KEYS.duplicate(true)
var buttons: Dictionary = PAD_BUTTONS.duplicate()

## The joypad device id driving each player slot, or -1 when that slot has no pad.
var _slot_device: Array[int] = [-1, -1, -1, -1]
## Whether each player last used their gamepad, not the keyboard.
var _on_pad: Array[bool] = [false, false, true, true]


func _ready() -> void:
	standard_controls()
	if not InputMap.has_action(ANY_CONFIRM):
		InputMap.add_action(ANY_CONFIRM)
	var any_button := InputEventJoypadButton.new()
	any_button.button_index = JOY_BUTTON_A
	any_button.device = -1   # every device
	InputMap.action_add_event(ANY_CONFIRM, any_button)
	for p in range(MAX_PLAYERS, MAX_PLAYERS + BOT_SLOTS):
		for action: String in ACTIONS:
			if not InputMap.has_action(action_for(p, action)):
				InputMap.add_action(action_for(p, action), 0.3)
	var pads := Input.get_connected_joypads()
	pads.sort()
	for device in pads:
		_on_joy_connection_changed(device, true)
	Input.joy_connection_changed.connect(_on_joy_connection_changed)


# --- Which key does what ----------------------------------------------------------

## Makes every player's actions from `keys` and `buttons`: one for the fight (p1_kick) and one for the menus (p1_menu_kick).
func _build_actions() -> void:
	for p in MAX_PLAYERS:
		for action: String in ACTIONS:
			var events: Array[InputEvent] = []
			if p < keys.size():
				var key := InputEventKey.new()
				key.physical_keycode = keys[p][action]
				key.device = -1
				events.append(key)
			_set_action(action_for(p, action), events + _pad_events(action, buttons))
			_set_action(menu_action(p, action), events + _pad_events(action, PAD_BUTTONS))
		_set_action(action_for(p, MENU_ACTION), _pad_events("jump", PAD_BUTTONS))   # (A)
		_apply_pad(p)
	controls_changed.emit()


func _set_action(action_name: String, events: Array[InputEvent]) -> void:
	if InputMap.has_action(action_name):
		Input.action_release(action_name)
		InputMap.action_erase_events(action_name)
	else:
		InputMap.add_action(action_name, 0.3)
	for event in events:
		InputMap.action_add_event(action_name, event)


## What does `action` on a gamepad in this layout. (No device yet: _apply_pad sets it.)
func _pad_events(action: String, layout: Dictionary) -> Array[InputEvent]:
	var events: Array[InputEvent] = []
	var pushes: Array = []   # [axis, value]
	if PAD_MOVES.has(action):
		pushes.append(PAD_MOVES[action].stick)
		events.append(_button_event(PAD_MOVES[action].dpad))
	elif layout[action] >= TRIGGER_BASE:
		pushes.append([layout[action] - TRIGGER_BASE, 1.0])
	else:
		events.append(_button_event(layout[action] - PAD_BASE))
	for push: Array in pushes:
		var motion := InputEventJoypadMotion.new()
		motion.axis = push[0]
		motion.axis_value = push[1]
		motion.device = -2
		events.append(motion)
	return events


func _button_event(index: int) -> InputEventJoypadButton:
	var button := InputEventJoypadButton.new()
	button.button_index = index as JoyButton
	button.device = -2
	return button


func standard_controls() -> void:
	keys = KEYS.duplicate(true)
	buttons = PAD_BUTTONS.duplicate()
	_build_actions()


func can_use_key(code: int) -> bool:
	return code != KEY_NONE and code not in MENU_KEYS


func can_use_button(code: int) -> bool:
	if code >= TRIGGER_BASE:
		return code - TRIGGER_BASE in TRIGGERS
	return code >= PAD_BASE and code < PAD_BASE + JOY_BUTTON_SDL_MAX and code - PAD_BASE not in MENU_BUTTONS


## Gives a keyboard player's action another key. Whatever used it, of either player, gets the old one: those are returned,
## as "1 kick" (player and action). Only a player's own Up and Jump can be on one key, which they are to begin with.
func set_key(player_index: int, action: String, code: int) -> Array[String]:
	var swapped: Array[String] = []
	var old: int = keys[player_index][action]
	if code == old:
		return swapped
	var partner: String = {"up": "jump", "jump": "up"}.get(action, "")
	for p in keys.size():
		for other: String in ACTIONS:
			if keys[p][other] == code and not (p == player_index and other == partner):
				keys[p][other] = old
				swapped.append("%d %s" % [p + 1, other])
	if swapped and partner != "" and keys[player_index][partner] == old:
		keys[player_index][partner] = code   # the old key is taken now
	keys[player_index][action] = code
	_build_actions()
	return swapped


## The same for the gamepads, which all have the same buttons. Returns the actions it swapped with.
func set_button(action: String, code: int) -> Array[String]:
	var swapped: Array[String] = []
	for other: String in buttons:
		if other != action and buttons[other] == code:
			buttons[other] = buttons[action]
			swapped.append(other)
	buttons[action] = code
	_build_actions()
	return swapped


## What differs from the standard controls, for the settings file: "p1_kick" or "pad_kick" -> the key or button.
func changed_controls() -> Dictionary:
	var changed := {}
	for action: String in ACTIONS:
		for p in keys.size():
			if keys[p][action] != KEYS[p][action]:
				changed[action_for(p, action)] = keys[p][action]
		if buttons.has(action) and buttons[action] != PAD_BUTTONS[action]:
			changed["pad_" + action] = buttons[action]
	return changed


## A file that makes no sense (edited by hand: two things on one key) gives the standard controls.
func load_controls(changed: Dictionary) -> void:
	keys = KEYS.duplicate(true)
	buttons = PAD_BUTTONS.duplicate()
	for action: String in ACTIONS:
		for p in keys.size():
			var key: Variant = changed.get(action_for(p, action))
			if key is int and can_use_key(key):
				keys[p][action] = key
		var button: Variant = changed.get("pad_" + action)
		if buttons.has(action) and button is int and can_use_button(button):
			buttons[action] = button
	var used := {}
	var clash := false
	for p in keys.size():
		for action: String in ACTIONS:
			var by := "%d %s" % [p, "up" if action == "jump" else action]
			clash = clash or used.get(keys[p][action], by) != by
			used[keys[p][action]] = by
	for action: String in buttons:
		clash = clash or used.has(buttons[action])
		used[buttons[action]] = action
	if clash:
		keys = KEYS.duplicate(true)
		buttons = PAD_BUTTONS.duplicate()
	_build_actions()


## The name of a key as it is printed on this keyboard ("F", ".", "Left").
func key_name(player_index: int, action: String) -> String:
	var code: int = keys[player_index][action]
	if DisplayServer.get_name() != "headless":
		var printed := DisplayServer.keyboard_get_keycode_from_physical(code as Key)
		code = printed if printed != KEY_NONE else code
	return char(code) if code > KEY_SPACE and code < 127 else OS.get_keycode_string(code)


func button_name(action: String) -> String:
	if PAD_MOVES.has(action):
		return "Stick %s" % action
	var code: int = buttons[action]
	return BUTTON_NAMES.get(code, "Button %d" % (code - PAD_BASE))


## Whether a keyboard player uses this key to get around the menus.
func is_menu_key(code: int) -> bool:
	return keys.any(func(k: Dictionary) -> bool:
		return ["attack", "kick", "pickup", "taunt"].any(func(a: String) -> bool: return k[a] == code))


## A gamepad that is in use but has no slot (the system never announced it, or all slots were taken then) gets a free one.
func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.pressed and event.device >= 0 and not _slot_device.has(event.device):
		_on_joy_connection_changed(event.device, true)
	_note_device(event)


## Remember who is on a gamepad and who on the keyboard, for the hints.
func _note_device(event: InputEvent) -> void:
	var motion := event as InputEventJoypadMotion
	if event is InputEventJoypadButton or (motion and absf(motion.axis_value) > 0.5):
		var slot := _slot_device.find(event.device)
		if slot != -1:
			_on_pad[slot] = true
	elif event is InputEventKey and event.pressed:
		for p in keys.size():
			if (event as InputEventKey).physical_keycode in keys[p].values():
				_on_pad[p] = false


func _on_joy_connection_changed(device: int, connected: bool) -> void:
	if connected:
		if _slot_device.has(device):
			return
		var slot := _slot_device.find(-1)
		if slot == -1:
			return   # more pads than players
		_slot_device[slot] = device
		_on_pad[slot] = true
		_apply_pad(slot)
	else:
		var slot := _slot_device.find(device)
		if slot != -1:
			_slot_device[slot] = -1
			_on_pad[slot] = slot >= KEYS.size()
			_apply_pad(slot)


## Points the player's gamepad events at the device in their slot (-2 matches nothing).
func _apply_pad(slot: int) -> void:
	var device := _slot_device[slot] if _slot_device[slot] != -1 else -2
	var names := [action_for(slot, MENU_ACTION)]
	for action: String in ACTIONS:
		names += [action_for(slot, action), menu_action(slot, action)]
	for action_name: String in names:
		for event in InputMap.action_get_events(action_name):
			if event is InputEventJoypadButton or event is InputEventJoypadMotion:
				event.device = device


## Whether this player slot has a gamepad of its own.
func has_pad(player_index: int) -> bool:
	return _slot_device[player_index] != -1


## Whether this player is using their gamepad now (P1 and P2 can use the keyboard too).
func using_pad(player_index: int) -> bool:
	return _on_pad[player_index]


## What this player presses in the menus: the names of their keys, or of the buttons if they are on a gamepad.
func keys_for(player_index: int) -> Dictionary:
	return PAD_NAMES if using_pad(player_index) else key_names(player_index)


func key_names(player_index: int) -> Dictionary:
	var names := {"sides": "%s / %s" % [key_name(player_index, "left"), key_name(player_index, "right")]}
	for what: Array in [["punch", "attack"], ["kick", "kick"], ["pickup", "pickup"], ["up", "up"], ["down", "down"]]:
		names[what[0]] = key_name(player_index, what[1])
	return names


## Shake a player's gamepad: `weak` is the high buzz, `strong` the low thump (0..1).
func rumble(player_index: int, weak: float, strong: float, time: float) -> void:
	if Settings.rumble and player_index < MAX_PLAYERS and has_pad(player_index):
		Input.start_joy_vibration(_slot_device[player_index], clampf(weak, 0.0, 1.0), clampf(strong, 0.0, 1.0), time)


## Whether this player just picked something in a menu: Punch, or A on their gamepad.
func confirm_pressed(player_index: int) -> bool:
	return Input.is_action_just_pressed(menu_action(player_index, "attack")) \
			or Input.is_action_just_pressed(action_for(player_index, MENU_ACTION))


## The same for anybody, on any gamepad, with Enter / Space too.
func anyone_confirmed() -> bool:
	return Input.is_action_just_pressed("ui_accept") or Input.is_action_just_pressed(ANY_CONFIRM) \
			or range(MAX_PLAYERS).any(confirm_pressed)


static func action_for(player_index: int, action: String) -> String:
	return "p%d_%s" % [player_index + 1, action]


## The same for the menus.
static func menu_action(player_index: int, action: String) -> String:
	return "p%d_menu_%s" % [player_index + 1, action]


## Whether any player just pressed this in a menu.
func menu_pressed(action: String) -> bool:
	return range(MAX_PLAYERS).any(func(p: int) -> bool: return Input.is_action_just_pressed(menu_action(p, action)))


## Two keyboard players are always available; more join with extra gamepads.
func player_count() -> int:
	return clampi(Input.get_connected_joypads().size(), 2, MAX_PLAYERS)
