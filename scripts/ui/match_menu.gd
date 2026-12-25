class_name MatchMenu
extends Control
## The menu after a match: the same fighters on the next stage, a rematch on the same stage, or back to the character
## select. Any player can drive it: Up/Down picks a row, Punch / Enter picks it. The game is paused underneath, so the
## winner doesn't punch along.

const VIEW_SIZE := Vector2(640, 360)
const PANEL_SIZE := Vector2(280, 95)
const PANEL_TOP := 261.0     # under the winner and "WINS THE MATCH!"
const ROW_TOP := 29.0
const ROW_STEP := 20.0
const ROWS := ["next", "rematch", "fighters"]
const DEAF_TIME := 0.4      # ignores presses for a moment: people are still mashing Punch
const GOLD := Color("f2c94c")

## The id of the stage that was just played.
var stage := ""
## Somebody picked another stage in the pause menu during the match: the rematch goes there.
var stage_repicked := false

var _row := 0
var _age := 0.0
var _chosen := false
var _items: Array[Label] = []
var _panel: MenuCard


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = true
	size = VIEW_SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.03, 0.08, 0.15)
	shade.size = VIEW_SIZE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)

	_panel = MenuCard.new()
	_panel.title = "AGAIN?"
	_panel.position = Vector2((VIEW_SIZE.x - PANEL_SIZE.x) / 2.0, PANEL_TOP)
	_panel.size = PANEL_SIZE
	add_child(_panel)
	var labels := {
		"rematch": "Rematch" if not stage_repicked else "Rematch: %s" % Game.level_name(Game.level_id),
		"next": "Next Stage: %s" % Game.level_name(Game.stage_after(stage)),
		"fighters": "Change Fighters",
	}
	for i in ROWS.size():
		var item := Label.new()
		item.text = labels[ROWS[i]]
		item.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		item.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		MenuCard.style_label(item, 12, Color.WHITE)
		_panel.add_child(item)   # before sizing it: outside the tree it is measured in the default font size
		item.position = Vector2(0, ROW_TOP + i * ROW_STEP)
		item.size = Vector2(PANEL_SIZE.x, ROW_STEP - 2.0)
		item.mouse_filter = Control.MOUSE_FILTER_STOP
		item.mouse_entered.connect(func() -> void:
			if _row != i:
				_move(i - _row))
		item.gui_input.connect(func(event: InputEvent) -> void:
			var click := event as InputEventMouseButton
			if click and click.pressed and click.button_index == MOUSE_BUTTON_LEFT and _age > DEAF_TIME:
				_row = i
				_choose())
		_items.append(item)
	_refresh()


func _refresh() -> void:
	for i in _items.size():
		_items[i].add_theme_color_override("font_color", GOLD if i == _row else Color.WHITE)
	_panel.selected = Rect2(24, ROW_TOP + _row * ROW_STEP, PANEL_SIZE.x - 48, ROW_STEP - 2.0)


func _process(delta: float) -> void:
	_age += delta
	if _age < DEAF_TIME or _chosen:
		return
	if _pressed("ui_up", "up"):
		_move(-1)
	elif _pressed("ui_down", "down"):
		_move(1)
	elif InputManager.anyone_confirmed():
		_choose()


## Start picks the row too, like Enter.
func _unhandled_input(event: InputEvent) -> void:
	var button := event as InputEventJoypadButton
	if button and button.pressed and button.button_index == JOY_BUTTON_START and _age > DEAF_TIME:
		get_viewport().set_input_as_handled()
		_choose()


## True if the built-in UI action or any player's version of `action` was just pressed.
func _pressed(ui_action: String, action: String) -> bool:
	if Input.is_action_just_pressed(ui_action):
		return true
	for p in InputManager.MAX_PLAYERS:
		if Input.is_action_just_pressed(InputManager.menu_action(p, action)):
			return true
	return false


func _move(by: int) -> void:
	_row = wrapi(_row + by, 0, ROWS.size())
	Audio.play("ui_move")
	_refresh()


func _choose() -> void:
	if _chosen:
		return
	_chosen = true
	get_tree().paused = false
	match ROWS[_row]:
		"rematch":
			Audio.play("ui_start")
			Game.rematch("" if stage_repicked else stage, stage_repicked)
		"next":
			Audio.play("ui_start")
			Game.rematch(Game.stage_after(stage), true)
		"fighters":
			Audio.play("ui_back")
			Game.go_to_select()
