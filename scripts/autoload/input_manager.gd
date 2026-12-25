extends Node
## Creates per-player input actions at startup: p1_left, p1_jump, p2_attack, ...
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

const PAD_BUTTONS := {
	"jump": JOY_BUTTON_A, "attack": JOY_BUTTON_X, "kick": JOY_BUTTON_B,
	"pickup": JOY_BUTTON_Y, "block": JOY_BUTTON_RIGHT_SHOULDER, "special": JOY_BUTTON_LEFT_SHOULDER,
	"left": JOY_BUTTON_DPAD_LEFT, "right": JOY_BUTTON_DPAD_RIGHT,
	"up": JOY_BUTTON_DPAD_UP, "down": JOY_BUTTON_DPAD_DOWN,
}

## Picks things in the menus, next to Punch: A on a gamepad. An action of its own, as Jump is also Up on the keyboard.
const MENU_ACTION := "confirm"
## The same from any gamepad at all, also one without a player slot: Start and the D-pad work on those in the menus too.
const ANY_CONFIRM := "any_confirm"

const PAD_AXES := {
	"left": [JOY_AXIS_LEFT_X, -1.0], "right": [JOY_AXIS_LEFT_X, 1.0],
	"up": [JOY_AXIS_LEFT_Y, -1.0], "down": [JOY_AXIS_LEFT_Y, 1.0],
	"taunt": [JOY_AXIS_TRIGGER_RIGHT, 1.0],
}

const MAX_PLAYERS := 4
## Computer players press actions of their own (p5_..p8_), so they never drive the menus.
const BOT_SLOTS := 4

## The joypad device id driving each player slot, or -1 when that slot has no pad.
var _slot_device: Array[int] = [-1, -1, -1, -1]


func _ready() -> void:
	for p in MAX_PLAYERS:
		for action: String in ACTIONS:
			var action_name := action_for(p, action)
			if not InputMap.has_action(action_name):
				InputMap.add_action(action_name, 0.3)
			if p < KEYS.size() and KEYS[p].has(action):
				var key := InputEventKey.new()
				key.physical_keycode = KEYS[p][action]
				key.device = -1
				InputMap.action_add_event(action_name, key)
			if PAD_BUTTONS.has(action):
				var button := InputEventJoypadButton.new()
				button.button_index = PAD_BUTTONS[action]
				button.device = -2   # no device yet; set by _apply_pad()
				InputMap.action_add_event(action_name, button)
			if PAD_AXES.has(action):
				var motion := InputEventJoypadMotion.new()
				motion.axis = PAD_AXES[action][0]
				motion.axis_value = PAD_AXES[action][1]
				motion.device = -2
				InputMap.action_add_event(action_name, motion)
		var confirm := action_for(p, MENU_ACTION)
		if not InputMap.has_action(confirm):
			InputMap.add_action(confirm)
		var confirm_button := InputEventJoypadButton.new()
		confirm_button.button_index = JOY_BUTTON_A
		confirm_button.device = -2
		InputMap.action_add_event(confirm, confirm_button)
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


## A gamepad that is in use but has no slot (the system never announced it, or all slots were taken then) gets a free one.
func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.pressed and event.device >= 0 and not _slot_device.has(event.device):
		_on_joy_connection_changed(event.device, true)


func _on_joy_connection_changed(device: int, connected: bool) -> void:
	if connected:
		if _slot_device.has(device):
			return
		var slot := _slot_device.find(-1)
		if slot == -1:
			return   # more pads than players
		_slot_device[slot] = device
		_apply_pad(slot)
	else:
		var slot := _slot_device.find(device)
		if slot != -1:
			_slot_device[slot] = -1
			_apply_pad(slot)


## Points the player's gamepad events at the device in their slot (-2 matches nothing).
func _apply_pad(slot: int) -> void:
	var device := _slot_device[slot] if _slot_device[slot] != -1 else -2
	for action: String in ACTIONS + [MENU_ACTION]:
		for event in InputMap.action_get_events(action_for(slot, action)):
			if event is InputEventJoypadButton or event is InputEventJoypadMotion:
				event.device = device


## Whether this player slot has a gamepad of its own.
func has_pad(player_index: int) -> bool:
	return _slot_device[player_index] != -1


## Shake a player's gamepad: `weak` is the high buzz, `strong` the low thump (0..1).
func rumble(player_index: int, weak: float, strong: float, time: float) -> void:
	if Settings.rumble and player_index < MAX_PLAYERS and has_pad(player_index):
		Input.start_joy_vibration(_slot_device[player_index], clampf(weak, 0.0, 1.0), clampf(strong, 0.0, 1.0), time)


## Whether this player just picked something in a menu: Punch, or A on their gamepad.
func confirm_pressed(player_index: int) -> bool:
	return Input.is_action_just_pressed(action_for(player_index, "attack")) \
			or Input.is_action_just_pressed(action_for(player_index, MENU_ACTION))


## The same for anybody, on any gamepad, with Enter / Space too.
func anyone_confirmed() -> bool:
	return Input.is_action_just_pressed("ui_accept") or Input.is_action_just_pressed(ANY_CONFIRM) \
			or range(MAX_PLAYERS).any(confirm_pressed)


static func action_for(player_index: int, action: String) -> String:
	return "p%d_%s" % [player_index + 1, action]


## Two keyboard players are always available; more join with extra gamepads.
func player_count() -> int:
	return clampi(Input.get_connected_joypads().size(), 2, MAX_PLAYERS)
