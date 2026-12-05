extends Node
## Creates per-player input actions at startup: p1_left, p1_jump, p2_attack, ...
## P1 = WASD keys + gamepad 0 (the Steam Deck's built-in controls), P2 = arrow keys + gamepad 1,
## P3/P4 = gamepads 2/3.

const ACTIONS := ["left", "right", "up", "down", "jump", "attack", "kick", "block", "pickup", "special"]

const KEYS := [
	{"left": KEY_A, "right": KEY_D, "up": KEY_W, "down": KEY_S, "jump": KEY_W,
	 "attack": KEY_F, "kick": KEY_G, "pickup": KEY_R, "block": KEY_H, "special": KEY_T},
	{"left": KEY_LEFT, "right": KEY_RIGHT, "up": KEY_UP, "down": KEY_DOWN, "jump": KEY_UP,
	 "attack": KEY_PERIOD, "kick": KEY_SLASH, "pickup": KEY_COMMA, "block": KEY_SEMICOLON,
	 "special": KEY_APOSTROPHE},
]

const PAD_BUTTONS := {
	"jump": JOY_BUTTON_A, "attack": JOY_BUTTON_X, "kick": JOY_BUTTON_B,
	"pickup": JOY_BUTTON_Y, "block": JOY_BUTTON_RIGHT_SHOULDER, "special": JOY_BUTTON_LEFT_SHOULDER,
	"left": JOY_BUTTON_DPAD_LEFT, "right": JOY_BUTTON_DPAD_RIGHT,
	"up": JOY_BUTTON_DPAD_UP, "down": JOY_BUTTON_DPAD_DOWN,
}

const PAD_AXES := {
	"left": [JOY_AXIS_LEFT_X, -1.0], "right": [JOY_AXIS_LEFT_X, 1.0],
	"up": [JOY_AXIS_LEFT_Y, -1.0], "down": [JOY_AXIS_LEFT_Y, 1.0],
}

const MAX_PLAYERS := 4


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
				button.device = p
				InputMap.action_add_event(action_name, button)
			if PAD_AXES.has(action):
				var motion := InputEventJoypadMotion.new()
				motion.axis = PAD_AXES[action][0]
				motion.axis_value = PAD_AXES[action][1]
				motion.device = p
				InputMap.action_add_event(action_name, motion)


static func action_for(player_index: int, action: String) -> String:
	return "p%d_%s" % [player_index + 1, action]


## Two keyboard players are always available; more join with extra gamepads.
func player_count() -> int:
	return clampi(Input.get_connected_joypads().size(), 2, MAX_PLAYERS)
