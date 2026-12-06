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
var _stage_panel: StagePanel
var _fx: Control                 # the sunburst behind the cards
var _t := 0.0
var _card_bump: Array[float] = []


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
	_fx = Control.new()
	_fx.size = VIEW_SIZE
	_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx.draw.connect(func() -> void:
		_fx.draw_rect(Rect2(Vector2.ZERO, VIEW_SIZE), Color(0.06, 0.08, 0.2, 0.3))
		MenuArt.sunburst(_fx, Vector2(VIEW_SIZE.x / 2.0, 70), 420.0, 28, _t * 0.1, Color(0, 0, 0, 0),
				Color(1.0, 0.92, 0.55, 0.1)))
	add_child(_fx)
	var shade := ColorRect.new()
	shade.color = Color(0.05, 0.06, 0.12, 0.6)
	shade.position = Vector2(0, 134)
	shade.size = Vector2(VIEW_SIZE.x, VIEW_SIZE.y - 134)
	add_child(shade)
	var band := ColorRect.new()   # a gold trim along the top of the dark band
	band.color = Color(MenuArt.GOLD, 0.8)
	band.position = Vector2(0, 133)
	band.size = Vector2(VIEW_SIZE.x, 1)
	add_child(band)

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
		card.pivot_offset = CARD_SIZE / 2.0
		add_child(card)
		_cards.append(card)
		_card_bump.append(0.0)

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

	var controls_size := controls.get_combined_minimum_size()
	_stage_panel = StagePanel.new()
	_stage_panel.position = Vector2(controls.position.x + controls_size.x + 8, controls.position.y)
	_stage_panel.size = Vector2(VIEW_SIZE.x - 12 - _stage_panel.position.x, controls_size.y)
	_stage_panel.stage = _stage_ids().find(Game.level_id)
	if _stage_panel.stage < 0:
		_stage_panel.stage = _stage_ids().size() - 1
	add_child(_stage_panel)


func _stage_ids() -> Array:
	return Game.stage_ids()


func _cycle_stage(step: int) -> void:
	var ids := _stage_ids()
	_stage_panel.stage = wrapi(_stage_panel.stage + step, 0, ids.size())
	Game.level_id = ids[_stage_panel.stage]
	_stage_panel.bump()
	Audio.play("ui_move", 0.0, 1.2)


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


func _open_settings() -> void:
	_countdown = -1.0
	Audio.play("ui_confirm")
	_settings = SettingsMenu.new()
	_settings.closed.connect(func() -> void:
		_settings = null
		_settings_closed_frame = Engine.get_process_frames()
		_stage_panel.stage = maxi(_stage_ids().find(Game.level_id), 0)
		_refresh())
	add_child(_settings)


func _process(delta: float) -> void:
	_t += delta
	_fx.queue_redraw()
	for i in _cards.size():
		_card_bump[i] = maxf(_card_bump[i] - delta * 4.0, 0.0)
		var hovered := false
		for p in MAX_PLAYERS:
			hovered = hovered or (_joined[p] and _cursor[p] == i)
		var k := _card_bump[i]
		var s := (1.04 if hovered else 1.0) + 0.12 * k * k
		_cards[i].scale = Vector2(s, s)
		_cards[i].position.y = 36.0 + (sin(_t * 4.0 + i) * 1.5 if hovered else 0.0)
		_cards[i].rotation = sin(k * 12.0) * 0.06 * k
	# While the settings are open (and on the frame they close) the players' presses belong to them.
	if _settings or Engine.get_process_frames() == _settings_closed_frame:
		return
	# Any player can change the stage, joined or not.
	for p in MAX_PLAYERS:
		if _available(p) and Input.is_action_just_pressed(InputManager.action_for(p, "pickup")):
			_cycle_stage(1)
			break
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
		_card_bump[_cursor[p]] = 1.0
		Audio.play("ui_move", 0.0, 0.95)
		return true
	if pressed.call("right"):
		_cursor[p] = wrapi(_cursor[p] + 1, 0, Game.ROSTER.size())
		_card_bump[_cursor[p]] = 1.0
		Audio.play("ui_move", 0.0, 1.05)
		return true
	if pressed.call("attack") or pressed.call("jump"):
		if Game.ROSTER[_cursor[p]].get("locked", false):
			_slots[p].shake()
			Audio.play("ui_back", 0.0, 0.7)
			return false
		_locked_in[p] = true
		_card_bump[_cursor[p]] = 1.0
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
		style.bg_color = Color(0.08, 0.09, 0.16, 0.92)
		style.set_corner_radius_all(4)
		style.shadow_color = Color(0, 0, 0, 0.4)
		style.shadow_size = 4
		style.shadow_offset = Vector2(0, 3)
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


# --- Stage panel ------------------------------------------------------------

## The stage picker: a little painted preview of the stage, its name and blurb, and the keys to change it.
class StagePanel extends Control:
	var stage := 0
	var _bump := 0.0
	var _t := 0.0

	func bump() -> void:
		_bump = 1.0

	func _process(delta: float) -> void:
		_t += delta
		_bump = maxf(_bump - delta * 4.0, 0.0)
		queue_redraw()

	func _draw() -> void:
		var font := SuburbArt.heading_font()
		MenuArt.panel(self, Rect2(Vector2.ZERO, size), MenuArt.GOLD, Color(0.08, 0.1, 0.16, 0.9), 1.0)
		var ids: Array = Game.LEVELS.map(func(e: Dictionary) -> String: return e.id)
		ids.append("random")
		var id: String = ids[clampi(stage, 0, ids.size() - 1)]
		var thumb := Rect2(8, 20, 128, 72)
		var k := _bump
		draw_set_transform(thumb.get_center(), sin(k * 14.0) * 0.05 * k, Vector2.ONE * (1.0 + 0.08 * k))
		var local := Rect2(-thumb.size / 2.0, thumb.size)
		_paint_thumb(id, local)
		SuburbArt.frame(self, local.grow(1), Color.WHITE)
		SuburbArt.frame(self, local.grow(2), MenuArt.INK)
		draw_set_transform(Vector2.ZERO)
		_text(font, Vector2(8, 12), "STAGE", 9, MenuArt.GOLD)
		var name_text := Game.level_name(id).to_upper()
		var blurb := "A surprise every match!"
		for e: Dictionary in Game.LEVELS:
			if e.id == id:
				blurb = e.blurb
		var tx := thumb.end.x + 8
		var arrows := 2.0 * sin(_t * 6.0)
		_text(font, Vector2(tx, 30), "< " + name_text + " >", 11, Color.WHITE)
		draw_string(ThemeDB.fallback_font, Vector2(tx, 44), blurb, HORIZONTAL_ALIGNMENT_LEFT, size.x - tx - 6, 8,
				Color("a8d8ff"))
		_text(ThemeDB.fallback_font, Vector2(tx + arrows * 0.0, 58), "[R] [,] [Y] / click: change stage", 8, MenuArt.GOLD)
		var help := ["Punch [F] [.] [X]: join, then lock in", "Left / Right: choose   Kick: back out",
				"[Enter] [Space] [Start]: fight now!", "[Esc] [Tab] [Select]: menu"]
		for i in help.size():
			draw_string(ThemeDB.fallback_font, Vector2(tx, 77 + i * 9), help[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 7,
					Color(1, 1, 1, 0.75))

	func _text(font: Font, at: Vector2, text: String, font_size: int, color: Color) -> void:
		draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 3, MenuArt.INK)
		draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

	## A tiny painted preview of each stage.
	func _paint_thumb(id: String, r: Rect2) -> void:
		match id:
			"suburb":
				SuburbArt.bands(self, Rect2(r.position, Vector2(r.size.x, r.size.y * 0.6)), Color("63b7ea"), Color("cdeefa"), 5)
				draw_rect(Rect2(r.position.x, r.position.y + r.size.y * 0.55, r.size.x, r.size.y * 0.45), Color("7cc36a"))
				for i in 4:
					var hx := r.position.x + 6 + i * 27
					var base := r.position.y + 36
					SuburbArt.house(self, hx, base, 18, 12, i, i, 0.5)
				draw_rect(Rect2(r.position.x, r.position.y + 40, r.size.x, 12), Color("5d6068"))
				for i in 6:
					draw_rect(Rect2(r.position.x + 3 + i * 19, r.position.y + 45, 8, 1), Color("e8c84a"))
				SuburbArt.deck(self, Rect2(r.position.x + 18, r.position.y + 47, r.size.x - 36, 6), 1)
				SuburbArt.deck(self, Rect2(r.position.x + 40, r.position.y + 18, 32, 4), 2)
			"backyard":
				SuburbArt.bands(self, Rect2(r.position, Vector2(r.size.x, r.size.y * 0.45)), Color("2e2f6e"), Color("f59a55"), 5)
				draw_circle(r.position + Vector2(r.size.x * 0.7, r.size.y * 0.36), 9, Color("fff4c8"))
				draw_rect(Rect2(r.position.x, r.position.y + 32, r.size.x, r.size.y - 32), Color("a86a42"))
				for i in 16:
					draw_rect(Rect2(r.position.x + i * 8, r.position.y + 32, 1, r.size.y - 32), Color("8a5232"))
				draw_rect(Rect2(r.position.x, r.position.y + 57, r.size.x * 0.42, 15), Color("5e9e44"))
				draw_rect(Rect2(r.position.x + r.size.x * 0.58, r.position.y + 57, r.size.x * 0.42, 15), Color("c4b49a"))
				draw_rect(Rect2(r.position.x + r.size.x * 0.42, r.position.y + 60, r.size.x * 0.16, 12), Color("38b6e0"))
				draw_rect(Rect2(r.position.x + 70, r.position.y + 49, 12, 8), Color("c0392b"))
				for i in 9:
					var p := r.position + Vector2(6 + i * 13, 26 + sin(i * 0.9) * 3)
					draw_circle(p, 1.5, Color.from_hsv(fmod(i * 0.17, 1.0), 0.5, 1.0))
			_:
				draw_rect(r, Color("2a2f5a"))
				MenuArt.sunburst(self, r.get_center(), 60, 12, _t * 0.8, Color(0, 0, 0, 0), Color(1, 1, 1, 0.08))
				var font := SuburbArt.heading_font()
				draw_string_outline(font, r.position + Vector2(0, 46), "?", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 40, 8,
						MenuArt.LOGO_BLUE)
				draw_string(font, r.position + Vector2(0, 46), "?", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 40, MenuArt.GOLD)
