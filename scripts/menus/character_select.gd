extends Control
## Character select: each player joins with Punch, picks with Left/Right, locks in with Punch
## and backs out with Kick. The match starts once 2+ players have joined and everyone is ready.

const VIEW_SIZE := Vector2(640, 360)
const MAX_PLAYERS := 4
const MIN_PLAYERS := 2
const START_DELAY := 1.2
const CARD_SIZE := Vector2(80, 92)
const CARD_GAP := 10.0
const SLOT_SIZE := Vector2(148, 88)
const SLOT_GAP := 8.0
const GOLD := Color("f2c94c")
const LOGO_BLUE := Color("1f4fa8")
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
var _cards: Array[Panel] = []
var _card_tags: Array[Label] = []
var _slots: Array[PlayerSlot] = []
var _title: Label
var _countdown := -1.0
var _settings: SettingsMenu
var _settings_closed_frame := -1


func _ready() -> void:
	for p in MAX_PLAYERS:
		_cursor.append(p % _unlocked_count())
		_joined.append(false)
		_locked_in.append(false)
	_build()
	_refresh()
	Audio.play_music("menu")


# --- Layout -----------------------------------------------------------------

func _build() -> void:
	# The suburb from the arena, slightly zoomed out, with a dark band behind the panels.
	var backdrop := SuburbBackdrop.new()
	backdrop.parallax = false
	backdrop.position = VIEW_SIZE / 2.0 + Vector2(0, -100)
	add_child(backdrop)
	var shade := ColorRect.new()
	shade.color = Color(0.05, 0.06, 0.12, 0.55)
	shade.position = Vector2(0, 134)
	shade.size = Vector2(VIEW_SIZE.x, VIEW_SIZE.y - 134)
	add_child(shade)

	var title := _label(TITLE, 22, GOLD, LOGO_BLUE, 8)
	title.add_theme_font_override("font", SuburbArt.heading_font())
	title.add_theme_color_override("font_shadow_color", Color(0.05, 0.08, 0.2, 0.8))
	title.add_theme_constant_override("shadow_offset_y", 2)
	title.add_theme_constant_override("shadow_outline_size", 8)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.position = Vector2(0, 4)
	title.size = Vector2(VIEW_SIZE.x, 26)
	add_child(title)
	_title = title

	var row_width := Game.ROSTER.size() * CARD_SIZE.x + (Game.ROSTER.size() - 1) * CARD_GAP
	for i in Game.ROSTER.size():
		var entry: Dictionary = Game.ROSTER[i]
		var card := Panel.new()
		card.position = Vector2((VIEW_SIZE.x - row_width) / 2.0 + i * (CARD_SIZE.x + CARD_GAP), 36)
		card.size = CARD_SIZE
		add_child(card)
		_cards.append(card)

		var portrait := FighterPortrait.new()
		portrait.fighter_id = entry.id
		portrait.locked = entry.get("locked", false)
		portrait.position = Vector2(2, 12)
		portrait.size = Vector2(CARD_SIZE.x - 4, 52)
		portrait.clip_contents = true
		card.add_child(portrait)

		var tags := _label("", 8, Color.WHITE, Color.BLACK, 3)
		tags.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tags.position = Vector2(0, 0)
		tags.size = Vector2(CARD_SIZE.x, 12)
		card.add_child(tags)
		_card_tags.append(tags)

		var name_label := _label(_fighter_name(i).to_upper(), 10, GOLD, Color.BLACK, 4)
		name_label.add_theme_font_override("font", SuburbArt.heading_font())
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_label.position = Vector2(0, 64)
		name_label.size = Vector2(CARD_SIZE.x, 14)
		card.add_child(name_label)

		var role := _label("COMING SOON" if entry.get("locked", false) else entry.role, 8,
				Color("a8d8ff"), Color.BLACK, 2)
		role.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		role.position = Vector2(0, 77)
		role.size = Vector2(CARD_SIZE.x, 12)
		card.add_child(role)

	for p in MAX_PLAYERS:
		var slot := PlayerSlot.new()
		slot.player_index = p
		slot.position = Vector2(12 + p * (SLOT_SIZE.x + SLOT_GAP), 140)
		slot.size = SLOT_SIZE
		add_child(slot)
		_slots.append(slot)

	var controls := ControlsPanel.new()
	controls.position = Vector2(12, 236)
	add_child(controls)

	var help := PanelContainer.new()
	help.add_theme_stylebox_override("panel", controls.get_theme_stylebox("panel"))
	var controls_size := controls.get_combined_minimum_size()
	help.position = Vector2(controls.position.x + controls_size.x + 8, controls.position.y)
	help.custom_minimum_size = Vector2(VIEW_SIZE.x - 12 - help.position.x, controls_size.y)
	add_child(help)
	var help_text := _label("\n".join([
		"HOW TO PICK (2 to 4 players)",
		"Punch [F] [.] [X]: join, then lock in",
		"Left / Right: choose a fighter",
		"Kick [G] [/] [B]: back out",
		"[Enter] [Space] [Start]: fight now!",
		"[Esc] [Tab] [Select]: settings",
		"IN A MATCH",
		"Tab / Select: show the controls",
		"Esc / Start: back to this menu",
	]), 8, Color.WHITE, Color.BLACK, 0)
	help_text.add_theme_constant_override("line_spacing", -3)
	help.add_child(help_text)

func _label(text: String, font_size: int, color: Color, outline: Color, outline_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", outline)
	label.add_theme_constant_override("outline_size", outline_size)
	return label


# --- Input ------------------------------------------------------------------

## Enter / Space / Start skips the lock-in: everyone who joined fights with their current pick.
## With fewer than 2 joined, P1 and P2 are added so two keyboard players can start right away.
func _unhandled_input(event: InputEvent) -> void:
	if _settings:
		return
	var key := event as InputEventKey
	var button := event as InputEventJoypadButton
	var settings_key := key and key.pressed and not key.echo and key.physical_keycode in [KEY_ESCAPE, KEY_TAB]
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


func _open_settings() -> void:
	_countdown = -1.0
	Audio.play("ui_confirm")
	_settings = SettingsMenu.new()
	_settings.closed.connect(func() -> void:
		_settings = null
		_settings_closed_frame = Engine.get_process_frames()
		_refresh())
	add_child(_settings)


func _process(delta: float) -> void:
	# While the settings are open (and on the frame they close) the players' presses belong to them.
	if _settings or Engine.get_process_frames() == _settings_closed_frame:
		return
	var changed := false
	for p in MAX_PLAYERS:
		if _available(p):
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
		if pressed.call("kick"):
			_locked_in[p] = false
			Audio.play("ui_back")
			return true
		return false
	if pressed.call("left"):
		_cursor[p] = wrapi(_cursor[p] - 1, 0, Game.ROSTER.size())
		Audio.play("ui_move", 0.0, 0.95)
		return true
	if pressed.call("right"):
		_cursor[p] = wrapi(_cursor[p] + 1, 0, Game.ROSTER.size())
		Audio.play("ui_move", 0.0, 1.05)
		return true
	if pressed.call("attack") or pressed.call("jump"):
		if Game.ROSTER[_cursor[p]].get("locked", false):
			_slots[p].shake()
			Audio.play("ui_back", 0.0, 0.7)
			return false
		_locked_in[p] = true
		Audio.play("ui_confirm")
		return true
	if pressed.call("kick"):
		_joined[p] = false
		Audio.play("ui_back", 0.0, 0.85)
		return true
	return false


## P1 and P2 always have a keyboard half; P3 and P4 need their own gamepad.
func _available(p: int) -> bool:
	return p < 2 or Input.get_connected_joypads().has(p)


# --- State ------------------------------------------------------------------

func _refresh() -> void:
	for i in _cards.size():
		var tags := PackedStringArray()
		var first_color := Color.TRANSPARENT
		for p in MAX_PLAYERS:
			if _joined[p] and _cursor[p] == i:
				tags.append("P%d" % (p + 1))
				if first_color.a == 0.0:
					first_color = Game.PLAYER_COLORS[p]
		_card_tags[i].text = " ".join(tags)
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.08, 0.09, 0.16, 0.9)
		style.set_corner_radius_all(3)
		style.border_color = first_color if first_color.a > 0.0 else Color(0, 0, 0, 0.6)
		style.set_border_width_all(2 if first_color.a > 0.0 else 1)
		_cards[i].add_theme_stylebox_override("panel", style)

	for p in MAX_PLAYERS:
		var slot := _slots[p]
		slot.available = _available(p)
		slot.joined = _joined[p]
		slot.is_ready = _locked_in[p]
		slot.entry = Game.ROSTER[_cursor[p]]
		slot.queue_redraw()

	var joined := _joined.count(true)
	var all_ready := joined >= MIN_PLAYERS
	for p in MAX_PLAYERS:
		if _joined[p] and not _locked_in[p]:
			all_ready = false
	if all_ready:
		if _countdown < 0.0:
			_countdown = START_DELAY
		_title.text = "GET READY!"
		return
	_countdown = -1.0
	# Tell everyone what's still missing, with the actual keys to press.
	var waiting := PackedStringArray()
	for p in MAX_PLAYERS:
		if _joined[p] and not _locked_in[p]:
			waiting.append("P%d [%s]" % [p + 1, KEY_HINTS[p].punch])
	if joined == 0:
		_title.text = TITLE
	elif joined < MIN_PLAYERS:
		var other := 1 if _joined[0] else 0
		_title.text = "P%d: PRESS [%s] TO JOIN" % [other + 1, KEY_HINTS[other].punch]
	else:
		_title.text = "LOCK IN: " + "  ".join(waiting)


func _start() -> void:
	Audio.play("ui_start")
	var picks := {}
	for p in MAX_PLAYERS:
		if _joined[p] and _locked_in[p]:
			picks[p] = Game.ROSTER[_cursor[p]].stats
	Game.start_match(picks)


func _unlocked_count() -> int:
	return Game.ROSTER.filter(func(e: Dictionary) -> bool: return not e.get("locked", false)).size()


func _fighter_name(i: int) -> String:
	var entry: Dictionary = Game.ROSTER[i]
	return entry.stats.display_name if entry.stats else entry.get("name", "???")


# --- Player slot ------------------------------------------------------------

## One player's box under the roster: their pick, its stats and what to press next.
class PlayerSlot extends Control:
	const BAR_WIDTH := 70.0
	## Bars are scaled against the strongest value in the plan's roster.
	const STAT_MAX := {"HP": 120.0, "Speed": 150.0, "Power": 14.0, "Jumps": 3.0}

	var player_index := 0
	var available := true
	var joined := false
	var is_ready := false
	var entry: Dictionary = {}
	var _shake := 0.0

	func shake() -> void:
		_shake = 0.25

	func _process(delta: float) -> void:
		if _shake > 0.0:
			_shake = maxf(_shake - delta, 0.0)
			queue_redraw()

	func _draw() -> void:
		var color: Color = Game.PLAYER_COLORS[player_index]
		var font := ThemeDB.fallback_font
		var offset := Vector2(sin(_shake * 80.0) * 3.0 * _shake / 0.25, 0)
		var box := Rect2(offset, size)
		draw_rect(box, Color(0.08, 0.1, 0.16, 0.85 if joined else 0.5))
		draw_rect(box, color if joined else color.darkened(0.4), false, 2.0 if is_ready else 1.0)
		draw_rect(Rect2(offset, Vector2(size.x, 13)), color if joined else color.darkened(0.5))
		_text(font, offset + Vector2(5, 10), "P%d" % (player_index + 1), 9, Color.WHITE)

		if not available:
			_centered(font, offset + Vector2(0, 50), "Plug in a gamepad", 8, Color(1, 1, 1, 0.5))
			return
		var keys: Dictionary = KEY_HINTS[player_index]
		if not joined:
			_centered(font, offset + Vector2(0, 46), "Press [%s] to join" % keys.punch, 9, Color.WHITE)
			if player_index < 2:
				_centered(font, offset + Vector2(0, 58), "(or X on a gamepad)", 8, Color(1, 1, 1, 0.6))
			return

		var stats: FighterStats = entry.stats
		var fighter_name: String = stats.display_name if stats else entry.get("name", "???")
		_text(font, offset + Vector2(28, 10), fighter_name.to_upper(), 9, Color.WHITE)
		_text(font, offset + Vector2(5, 24), "Special: " + entry.special, 8, Color("a8d8ff"))
		if stats:
			var values := {"HP": stats.max_hp, "Speed": stats.move_speed,
					"Power": stats.punch_damage, "Jumps": float(stats.max_jumps)}
			var y := 30.0
			for key: String in values:
				_text(font, offset + Vector2(5, y + 7), key, 8, Color.WHITE)
				var bar := Rect2(offset + Vector2(42, y + 1), Vector2(BAR_WIDTH, 5))
				draw_rect(bar, Color(1, 1, 1, 0.15))
				bar.size.x *= clampf(values[key] / STAT_MAX[key], 0.0, 1.0)
				draw_rect(bar, color)
				y += 9.0
		else:
			_centered(font, offset + Vector2(0, 50), "Coming soon!", 10, Color("f2c94c"))

		if is_ready:
			_centered(font, offset + Vector2(0, 82), "READY!  [%s] change" % keys.kick, 9, Color("f2c94c"))
		else:
			_centered(font, offset + Vector2(0, 82), "[%s] pick   [%s] lock in" % [keys.move, keys.punch],
					8, Color.WHITE)

	func _text(font: Font, at: Vector2, text: String, font_size: int, color: Color) -> void:
		draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 2, Color.BLACK)
		draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

	func _centered(font: Font, at: Vector2, text: String, font_size: int, color: Color) -> void:
		draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, size.x, font_size, 2, Color.BLACK)
		draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, size.x, font_size, color)
