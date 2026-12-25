class_name RulesMenu
extends Control
## The match rules overlay on the character select and in the pause menu: 2 vs 2 or everybody for themselves, silly rounds, how many rounds win the match, the weapon drops, ultimates, sudden
## death and how good the computer players are. Any player can drive it: Up/Down picks a row, Left/Right (or Punch)
## changes it, Kick, Taunt or Esc closes it. The mouse works too. Changes are saved at once and count for the next match.

signal closed

## Opened from the pause menu: the mode can't change halfway through a match.
var in_fight := false

const VIEW_SIZE := Vector2(640, 360)
const PANEL_SIZE := Vector2(320, 288)
const ROW_TOP := 34.0
const ROW_STEP := 20.0
const ROWS := ["teams", "friendly_fire", "silly_rounds", "wins_to_win", "weapon_drops", "ultimates", "comeback_gift", "sudden_death", "cpu_level", "standard", "back"]
const LABELS := {"teams": "Mode", "friendly_fire": "Friendly Fire", "silly_rounds": "Silly Rounds", "wins_to_win": "Rounds to Win", "weapon_drops": "Weapon Drops", "ultimates": "Ultimates",
		"comeback_gift": "Comeback Gift",
		"sudden_death": "Sudden Death", "cpu_level": "Computer Players", "standard": "Standard Rules", "back": "Back"}
const NOTES := {
	"teams": "2 vs 2: press Up on the character select to switch teams",
	"friendly_fire": "2 vs 2 only. On: you can hit your own teammate too",
	"silly_rounds": "Wobbly heads, hiccups, moon gravity... a surprise each round",
	"wins_to_win": "Win this many rounds to win the match",
	"weapon_drops": "How often weapons (and food) fall from the sky",
	"ultimates": "Off: fists, feet and slippers only",
	"comeback_gift": "Keep losing and Grandma sends you a golden weapon",
	"sudden_death": "Then it rains weapons, everyone flies further and gets hungry",
	"cpu_level": "How fast they react, attack and block",
	"standard": "Put everything back the way it was",
	"back": "",
}
const STANDARD := {"teams": false, "friendly_fire": false, "silly_rounds": "off", "wins_to_win": 5, "weapon_drops": "normal", "ultimates": true, "comeback_gift": true, "sudden_death": 60, "cpu_level": "normal"}
const GOLD := Color("f2c94c")

var _row := 0
var _opened_frame := 0
var _names: Array[Label] = []
var _values: Array[Label] = []
var _note: Label
var _card: MenuCard


func _ready() -> void:
	_opened_frame = Engine.get_process_frames()
	size = VIEW_SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.03, 0.08, 0.7)
	shade.size = VIEW_SIZE
	add_child(shade)
	_card = MenuCard.new()
	_card.title = "MATCH RULES"
	_card.position = (VIEW_SIZE - PANEL_SIZE) / 2.0
	_card.size = PANEL_SIZE
	add_child(_card)
	for i in ROWS.size():
		var y := ROW_TOP + i * ROW_STEP
		_names.append(_label(LABELS[ROWS[i]], 11, Vector2(26, y), 130, HORIZONTAL_ALIGNMENT_LEFT))
		_values.append(_label("", 11, Vector2(160, y), PANEL_SIZE.x - 184, HORIZONTAL_ALIGNMENT_CENTER))
	_note = _label("", 8, Vector2(0, PANEL_SIZE.y - 33), PANEL_SIZE.x, HORIZONTAL_ALIGNMENT_CENTER)
	_note.add_theme_color_override("font_color", Color(1, 1, 1, 0.6))
	_card.hints = [["Up / Down", "Choose"], ["Left / Right", "Change"], ["Esc / B", "Back"]]
	_card.value_x = 160.0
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


func _label(text: String, font_size: int, at: Vector2, width: float, align: HorizontalAlignment) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = align
	MenuCard.style_label(label, font_size, Color.WHITE)
	_card.add_child(label)   # first: outside the tree it is measured in the default font size
	label.position = at
	label.size = Vector2(width, 14)
	return label


func _process(_delta: float) -> void:
	if Engine.get_process_frames() == _opened_frame:
		return   # the press that opened the menu
	if _pressed("ui_cancel", "kick") or _pressed("", "taunt"):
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


## Punch / Enter / A or a click on the row.
func _choose(dir := 1) -> void:
	match ROWS[_row]:
		"back":
			_close()
		"standard":
			for key: String in STANDARD:
				Settings.set(key, STANDARD[key])
			Audio.play("ui_confirm")
			Settings.save()
			_refresh()
		_:
			_change(dir)


## True if the built-in UI action (if any) or any player's version of `action` was just pressed.
func _pressed(ui_action: String, action: String) -> bool:
	if ui_action != "" and Input.is_action_just_pressed(ui_action):
		return true
	for p in InputManager.MAX_PLAYERS:
		if Input.is_action_just_pressed(InputManager.menu_action(p, action)):
			return true
	return false


func _move(dir: int) -> void:
	_row = wrapi(_row + dir, 0, ROWS.size())
	Audio.play("ui_move")
	_refresh()


func _change(dir: int) -> void:
	var key: String = ROWS[_row]
	var choices: Array = {"wins_to_win": Settings.WINS_CHOICES, "weapon_drops": Settings.WEAPON_DROPS.keys(),
			"ultimates": [false, true], "teams": [false, true], "friendly_fire": [false, true],
			"comeback_gift": [false, true], "silly_rounds": Settings.SILLY_CHOICES,
			"sudden_death": Settings.SUDDEN_DEATH_CHOICES,
			"cpu_level": Settings.CPU_SKILL.keys()}.get(key, [])
	if choices.is_empty():
		return
	Settings.set(key, choices[wrapi(choices.find(Settings.get(key)) + dir, 0, choices.size())])
	Audio.play("ui_move", 0.0, 1.2)
	Settings.save()
	_refresh()


func _close() -> void:
	Audio.play("ui_back")
	closed.emit()
	queue_free()


func _refresh() -> void:
	var texts := {
		"teams": "2 vs 2" if Settings.teams else "Free for All",
		"friendly_fire": "On" if Settings.friendly_fire else "Off",
		"silly_rounds": Settings.SILLY_NAMES[Settings.silly_rounds],
		"wins_to_win": str(Settings.wins_to_win),
		"weapon_drops": Settings.weapon_drops.capitalize(),
		"ultimates": "On" if Settings.ultimates else "Off",
		"comeback_gift": "On" if Settings.comeback_gift else "Off",
		"sudden_death": "After %d s" % Settings.sudden_death if Settings.sudden_death > 0 else "Never",
		"cpu_level": Settings.cpu_level.capitalize(),
	}
	for i in ROWS.size():
		var on := i == _row
		var value: String = texts.get(ROWS[i], "")
		_names[i].add_theme_color_override("font_color", GOLD if on else Color.WHITE)
		_values[i].text = ("<  %s  >" % value) if on and value != "" else value
		_values[i].add_theme_color_override("font_color", GOLD if on else Color("a8d8ff"))
	_note.text = NOTES[ROWS[_row]]
	if in_fight and ROWS[_row] == "teams":
		_note.text = "Starts with the next match or rematch"
	_card.selected = Rect2(14, ROW_TOP + _row * ROW_STEP - 2.0, PANEL_SIZE.x - 28, ROW_STEP - 2.0)
