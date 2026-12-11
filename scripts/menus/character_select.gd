extends Control
## Character select: each player joins with Punch, picks with Left/Right, locks in with Punch
## and backs out with Kick. The match starts once 2+ players have joined and everyone is ready.

const VIEW_SIZE := Vector2(640, 360)
const MAX_PLAYERS := 4
const MIN_PLAYERS := 2
const START_DELAY := 1.2
const CARD_SIZE := Vector2(72, 92)
const CARD_GAP := 6.0
const SLOT_SIZE := Vector2(148, 92)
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
var _card_tags: Array[CardTags] = []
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

		var tags := CardTags.new()
		tags.size = Vector2(CARD_SIZE.x, 16)
		tags.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_card_tags.append(tags)

		var name_text := _fighter_name(i).to_upper()
		var name_size := 10
		while name_size > 7 and SuburbArt.heading_font().get_string_size(name_text, HORIZONTAL_ALIGNMENT_LEFT, -1,
				name_size).x > CARD_SIZE.x - 6:
			name_size -= 1   # long names shrink to fit the card
		var name_label := _label(name_text, name_size, GOLD, Color.BLACK, 4)
		name_label.add_theme_font_override("font", SuburbArt.heading_font())
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_label.clip_text = true   # keeps the rect the card's width, so the name stays centred
		name_label.position = Vector2(0, 64)
		name_label.size = Vector2(CARD_SIZE.x, 14)
		card.add_child(name_label)

		var role := _label("COMING SOON" if entry.get("locked", false) else entry.role, 8,
				Color("a8d8ff"), Color.BLACK, 2)
		role.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		role.position = Vector2(0, 77)
		role.size = Vector2(CARD_SIZE.x, 12)
		card.add_child(role)
		card.add_child(tags)

	for p in MAX_PLAYERS:
		var slot := PlayerSlot.new()
		slot.player_index = p
		slot.position = Vector2(12 + p * (SLOT_SIZE.x + SLOT_GAP), 139)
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
	return p < 2 or InputManager.has_pad(p)


# --- State ------------------------------------------------------------------

func _refresh() -> void:
	for i in _cards.size():
		var tags: Array[Vector2i] = []   # (player, locked in)
		var first_color := Color.TRANSPARENT
		for p in MAX_PLAYERS:
			if _joined[p] and _cursor[p] == i:
				tags.append(Vector2i(p, 1 if _locked_in[p] else 0))
				if first_color.a == 0.0:
					first_color = Game.PLAYER_COLORS[p]
		_card_tags[i].tags = tags
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.08, 0.09, 0.16, 0.92)
		style.set_corner_radius_all(4)
		style.shadow_color = Color(0, 0, 0, 0.4)
		style.shadow_size = 4
		style.shadow_offset = Vector2(0, 3)
		style.border_color = first_color if first_color.a > 0.0 else Color(0, 0, 0, 0.6)
		style.set_border_width_all(3 if first_color.a > 0.0 else 1)
		if first_color.a > 0.0:   # a glow in the (first) hovering player's colour
			style.shadow_color = Color(first_color, 0.55)
			style.shadow_size = 8
			style.shadow_offset = Vector2.ZERO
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


# --- Card tags --------------------------------------------------------------

## The bobbing "P1" / "P2" flags on top of a roster card, one per player pointing at it.
## A player who has locked in gets a gold-rimmed flag with a star.
class CardTags extends Control:
	const PILL := Vector2(20, 11)
	var tags: Array[Vector2i] = []:
		set(value):
			tags = value
			queue_redraw()
	var _t := 0.0

	func _process(delta: float) -> void:
		_t += delta
		if not tags.is_empty():
			queue_redraw()

	func _draw() -> void:
		var font := SuburbArt.heading_font()
		var gap := 2.0
		var total := tags.size() * PILL.x + (tags.size() - 1) * gap
		var x := (size.x - total) / 2.0
		for i in tags.size():
			var p := tags[i].x
			var ready := tags[i].y == 1
			var color: Color = Game.PLAYER_COLORS[p]
			var bob := 0.0 if ready else roundf(sin(_t * 7.0 + i * 1.7) * 1.5)
			var r := Rect2(x, 1 + bob, PILL.x, PILL.y)
			var tip := Vector2(r.get_center().x, r.end.y + 4)
			var outline := MenuArt.GOLD if ready else MenuArt.INK
			draw_colored_polygon(PackedVector2Array([Vector2(tip.x - 4, r.end.y - 1),
					Vector2(tip.x + 4, r.end.y - 1), tip + Vector2(0, 1)]), outline)
			draw_colored_polygon(PackedVector2Array([Vector2(tip.x - 3, r.end.y - 1),
					Vector2(tip.x + 3, r.end.y - 1), tip - Vector2(0, 1)]), color)
			MenuArt.panel(self, r, outline, color, 1.0)
			draw_rect(Rect2(r.position + Vector2(2, 1), Vector2(r.size.x - 4, 2)), Color(1, 1, 1, 0.25))
			var label := ("P%d" % (p + 1))
			var at := Vector2(r.position.x, r.position.y + 9)
			draw_string_outline(font, at, label, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 8, 3, MenuArt.INK)
			draw_string(font, at, label, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 8, Color.WHITE)
			x += PILL.x + gap


# --- Player slot ------------------------------------------------------------

## One player's box under the roster. Empty: a pulsing "press [key] to join". Joined: a big portrait of
## their pick, chunky stat pips and what to press next. Locked in: a READY! stamp slams onto it.
class PlayerSlot extends Control:
	const PIPS := 8
	## Pips are scaled against the strongest value in the plan's roster.
	const STAT_MAX := {"HP": 120.0, "SPD": 150.0, "POW": 14.0, "JMP": 3.0}
	const HEADER := 16.0
	const PORTRAIT := Rect2(5, 20, 46, 46)
	const FOOTER := 74.0

	var player_index := 0
	var available := true
	var joined := false:
		set(value):
			if value and not joined:
				_pop = 1.0
			joined = value
	var is_ready := false:
		set(value):
			if value and not is_ready:
				_stamp = 1.0
				_pop = 1.0
			is_ready = value
	var entry: Dictionary = {}:
		set(value):
			if value != entry and joined:
				_pop = maxf(_pop, 0.5)
			entry = value
			if _portrait:
				_portrait.fighter_id = value.get("id", "kai")
				_portrait.locked = value.get("locked", false)
	var _shake := 0.0
	var _pop := 0.0
	var _stamp := 0.0
	var _t := 0.0
	var _base_x := NAN
	var _portrait: FighterPortrait
	var _overlay: Control

	func _ready() -> void:
		pivot_offset = size / 2.0
		_portrait = FighterPortrait.new()
		_portrait.position = PORTRAIT.position
		_portrait.size = PORTRAIT.size
		_portrait.clip_contents = true
		_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_portrait)
		entry = entry
		_overlay = Control.new()
		_overlay.size = size
		_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_overlay.draw.connect(_draw_overlay)
		add_child(_overlay)

	func shake() -> void:
		_shake = 0.25

	func _process(delta: float) -> void:
		_t += delta
		if is_nan(_base_x):
			_base_x = position.x
		_shake = maxf(_shake - delta, 0.0)
		_pop = maxf(_pop - delta * 5.0, 0.0)
		_stamp = maxf(_stamp - delta * 6.0, 0.0)
		position.x = _base_x + sin(_shake * 80.0) * 3.0 * _shake / 0.25
		var s := 1.0 + 0.07 * sin(_pop * PI) * _pop
		scale = Vector2(s, s)
		_portrait.visible = joined and available
		queue_redraw()
		_overlay.queue_redraw()

	func _draw() -> void:
		var color: Color = Game.PLAYER_COLORS[player_index]
		var heading := SuburbArt.heading_font()
		var font := ThemeDB.fallback_font
		var box := Rect2(Vector2.ZERO, size)

		if not available or not joined:
			_draw_empty(color, heading, font)
			return

		# Body: the player's colour, darkened, with slowly sliding diagonal stripes.
		MenuArt.panel(self, box, color.lightened(0.2) if is_ready else color, color.darkened(0.72), 2.0)
		var inner := box.grow(-3)
		var slide := fmod(_t * 10.0, 14.0)
		var x := inner.position.x - inner.size.y - 14.0 + slide
		while x < inner.end.x:
			var a := Vector2(x, inner.end.y)
			var pts := PackedVector2Array([a, a + Vector2(6, 0), a + Vector2(6 + inner.size.y, -inner.size.y),
					a + Vector2(inner.size.y, -inner.size.y)])
			for k in pts.size():
				pts[k].x = clampf(pts[k].x, inner.position.x, inner.end.x)
			draw_colored_polygon(pts, Color(color, 0.1))
			x += 14.0

		# Header: a slanted P-number badge, then the fighter's name.
		draw_rect(Rect2(2, 2, size.x - 4, HEADER - 2), color.darkened(0.25))
		draw_colored_polygon(PackedVector2Array([Vector2(2, 2), Vector2(34, 2), Vector2(28, HEADER),
				Vector2(2, HEADER)]), color.lightened(0.15))
		draw_rect(Rect2(2, HEADER, size.x - 4, 1), MenuArt.INK)
		_text(heading, Vector2(6, 13), "P%d" % (player_index + 1), 12, Color.WHITE, 4)
		var stats: FighterStats = entry.get("stats")
		var fighter_name: String = stats.display_name if stats else entry.get("name", "???")
		_text(heading, Vector2(34, 12.5), fighter_name.to_upper(), 10, MenuArt.GOLD, 4)

		if stats:
			var values := {"HP": stats.max_hp, "SPD": stats.move_speed,
					"POW": stats.punch_damage, "JMP": float(stats.max_jumps)}
			var y := 21.0
			for key: String in values:
				_text(font, Vector2(56, y + 6), key, 7, Color.WHITE, 2)
				var filled := ceili(clampf(values[key] / STAT_MAX[key], 0.0, 1.0) * PIPS)
				for i in PIPS:
					var pip := Rect2(76 + i * 8, y, 7, 6)
					draw_rect(pip, MenuArt.INK)
					if i < filled:
						var lit := color.lightened(0.15 + 0.04 * i)
						draw_rect(pip.grow(-1), lit)
						draw_rect(Rect2(pip.position + Vector2(1, 1), Vector2(5, 1)), lit.lightened(0.5))
					else:
						draw_rect(pip.grow(-1), Color(1, 1, 1, 0.08))
				y += 10.0
			_text(font, Vector2(56, 68), "★ " + entry.get("special", ""), 8, Color("a8d8ff"), 2)
		else:
			_centered(heading, Vector2(28, 46), "COMING SOON!", 10, MenuArt.GOLD, 4, size.x - 28)

		# Footer: what to press next, as little key caps.
		draw_rect(Rect2(2, FOOTER, size.x - 4, size.y - FOOTER - 2), Color(0, 0, 0, 0.35))
		var keys: Dictionary = KEY_HINTS[player_index]
		if is_ready:
			_key_row(font, size.y - 6, [[keys.kick, true], ["change", false]])
		else:
			_key_row(font, size.y - 6, [[keys.move, true], ["pick", false], [keys.punch, true], ["LOCK IN!", false]])

	## Not joined (or no gamepad): a dashed border marching in the player's colour, a huge faded P-number
	## and a bouncing key cap to press.
	func _draw_empty(color: Color, heading: Font, font: Font) -> void:
		var box := Rect2(Vector2.ZERO, size)
		var dim := 0.35 if available else 0.75
		MenuArt.panel(self, box, Color(0, 0, 0, 0), Color(color.darkened(0.8), 0.7), 0.0)
		_dashed(box.grow(-1), color.darkened(dim), fmod(_t * (12.0 if available else 0.0), 8.0))
		var big := "P%d" % (player_index + 1)
		draw_string(heading, Vector2(0, 66), big, HORIZONTAL_ALIGNMENT_CENTER, size.x, 56, Color(color, 0.16 if available else 0.08))
		if not available:
			# A little gamepad.
			var c := Vector2(size.x / 2.0, 40)
			var pad := Rect2(c - Vector2(18, 9), Vector2(36, 18))
			var grey := Color(1, 1, 1, 0.3)
			MenuArt.panel(self, pad, grey, Color(0.1, 0.1, 0.16, 0.9), 1.0)
			draw_rect(Rect2(c + Vector2(-13, -1), Vector2(8, 2)), grey)
			draw_rect(Rect2(c + Vector2(-10, -4), Vector2(2, 8)), grey)
			draw_circle(c + Vector2(9, -2), 2, grey)
			draw_circle(c + Vector2(13, 2), 2, grey)
			_centered(heading, Vector2(0, 70), "PLUG IN A GAMEPAD", 8, Color(1, 1, 1, 0.45), 3)
			return
		var keys: Dictionary = KEY_HINTS[player_index]
		var pulse := 0.5 + 0.5 * sin(_t * 5.0 + player_index)
		_centered(heading, Vector2(0, 28), "PRESS", 10, Color.WHITE, 4)
		var bounce := -absf(sin(_t * 4.0 + player_index * 0.8)) * 4.0
		var cap := Rect2(size.x / 2.0 - 13, 34 + bounce, 26, 22)
		draw_rect(Rect2(cap.position + Vector2(0, 3), cap.size), MenuArt.INK)
		MenuArt.panel(self, cap, MenuArt.INK, color.lerp(Color.WHITE, 0.15 * pulse), 1.0)
		draw_rect(Rect2(cap.position + Vector2(3, 2), Vector2(cap.size.x - 6, 3)), Color(1, 1, 1, 0.3))
		_centered(heading, Vector2(cap.position.x, cap.position.y + 17), keys.punch, 14, Color.WHITE, 4, cap.size.x)
		_centered(heading, Vector2(0, 72), "TO JOIN!", 11, MenuArt.GOLD.lerp(Color.WHITE, pulse * 0.4), 4)
		if player_index < 2:
			_centered(font, Vector2(0, 85), "or (X) on a gamepad", 7, Color(1, 1, 1, 0.55), 2)

	## Over the portrait: its frame, and the READY! stamp.
	func _draw_overlay() -> void:
		if not (joined and available):
			return
		SuburbArt.frame(_overlay, PORTRAIT.grow(1), Color.WHITE)
		SuburbArt.frame(_overlay, PORTRAIT.grow(2), MenuArt.INK)
		if not is_ready:
			return
		var heading := SuburbArt.heading_font()
		var k := _stamp
		var s := 1.0 + 1.4 * k * k
		_overlay.draw_set_transform(Vector2(size.x / 2.0 + 2, 46), -0.16, Vector2(s, s))
		var r := Rect2(-46, -14, 92, 26)
		var a := 1.0 - k
		_overlay.draw_rect(r.grow(2), Color(MenuArt.INK, 0.85 * a))
		_overlay.draw_rect(r, Color(MenuArt.GOLD, a), false, 2.0)
		_overlay.draw_rect(r.grow(-3), Color(MenuArt.GOLD, a), false, 1.0)
		_overlay.draw_string_outline(heading, Vector2(r.position.x, 8), "READY!", HORIZONTAL_ALIGNMENT_CENTER,
				r.size.x, 20, 6, Color(Color("c0392b"), a))
		_overlay.draw_string(heading, Vector2(r.position.x, 8), "READY!", HORIZONTAL_ALIGNMENT_CENTER,
				r.size.x, 20, Color(MenuArt.GOLD_LIGHT, a))
		_overlay.draw_set_transform(Vector2.ZERO)

	## A row of key caps ([text, true]) and words ([text, false]), centred on the slot.
	func _key_row(font: Font, baseline: float, parts: Array) -> void:
		var widths: Array[float] = []
		var total := 0.0
		for part: Array in parts:
			var w := font.get_string_size(part[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 7).x + (6.0 if part[1] else 0.0)
			widths.append(w)
			total += w + 4.0
		var x := (size.x - total + 4.0) / 2.0
		for i in parts.size():
			var part: Array = parts[i]
			if part[1]:
				var cap := Rect2(x, baseline - 8, widths[i], 11)
				draw_rect(Rect2(cap.position + Vector2(0, 1), cap.size), MenuArt.INK)
				draw_rect(cap, Color(0.85, 0.87, 0.95))
				draw_string(font, Vector2(x + 3, baseline), part[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 7, MenuArt.INK)
			else:
				var col := MenuArt.GOLD if part[0].ends_with("!") else Color.WHITE
				_text(font, Vector2(x, baseline), part[0], 7, col, 2)
			x += widths[i] + 4.0

	func _dashed(r: Rect2, color: Color, offset: float) -> void:
		var corners := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y), r.position]
		for e in 4:
			var a: Vector2 = corners[e]
			var b: Vector2 = corners[e + 1]
			var length := a.distance_to(b)
			var dir := (b - a) / length
			var d := offset - 8.0
			while d < length:
				var from := maxf(d, 0.0)
				var to := minf(d + 4.0, length)
				if to > from:
					draw_line(a + dir * from, a + dir * to, color, 2.0)
				d += 8.0

	func _text(font: Font, at: Vector2, text: String, font_size: int, color: Color, outline := 2) -> void:
		draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, outline, MenuArt.INK)
		draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

	func _centered(font: Font, at: Vector2, text: String, font_size: int, color: Color, outline := 2,
			width := -1.0) -> void:
		var w := size.x if width < 0.0 else width
		draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, w, font_size, outline, MenuArt.INK)
		draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, w, font_size, color)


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
		_text(ThemeDB.fallback_font, Vector2(tx + arrows * 0.0, 58), "[R] [,] [Y] [LB] [RB] / click: stage", 8, MenuArt.GOLD)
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
			"mizo":
				draw_rect(r, Color("8fc4ec"))
				# The orange tiled roof, the white facade on the left and the red dining room cut open on the right.
				draw_colored_polygon(PackedVector2Array([r.position + Vector2(2, 26), r.position + Vector2(r.size.x - 2, 26),
						r.position + Vector2(r.size.x - 10, 8), r.position + Vector2(10, 8)]), Color("d4623a"))
				draw_rect(Rect2(r.position.x + 4, r.position.y + 26, 40, 38), Color("f2f0ea"))
				draw_rect(Rect2(r.position.x + 44, r.position.y + 26, r.size.x - 48, 38), Color("a8442c"))
				draw_rect(Rect2(r.position.x + 94, r.position.y + 30, 30, 34), Color("e4e6e8"))
				draw_rect(Rect2(r.position.x, r.position.y + 64, r.size.x, 8), Color("7a3e2c"))
				draw_rect(Rect2(r.position.x + 8, r.position.y + 46, 10, 8), Color("e8a060"))
				draw_rect(Rect2(r.position.x + 7, r.position.y + 44, 12, 2), Color("2a3550"))
				draw_rect(Rect2(r.position.x + 26, r.position.y + 48, 6, 16), Color("3a4446"))
				draw_circle(r.position + Vector2(32, 36), 6, Color("1a1a1e"))   # the oval Mizo sign
				draw_rect(Rect2(r.position.x + 29, r.position.y + 35, 5, 2), Color("ee5a1c"))
				draw_rect(Rect2(r.position.x + 56, r.position.y + 54, 34, 10), Color("1f8a8a"))   # the sushi bar
				for i in 5:
					draw_rect(Rect2(r.position.x + 58 + i * 7, r.position.y + 51, 4, 3), [Color("f08a4a"), Color("d83a4a"), Color("ee5a1c")][i % 3])
				draw_line(r.position + Vector2(56, 40), r.position + Vector2(68, 30), Color("241a18"), 2.0)   # the logo
				draw_line(r.position + Vector2(68, 30), r.position + Vector2(74, 42), Color("241a18"), 2.0)
				draw_line(r.position + Vector2(76, 40), r.position + Vector2(92, 34), Color("241a18"), 1.0)
				var flame := 0.5 + 0.5 * sin(_t * 4.0)
				draw_colored_polygon(PackedVector2Array([r.position + Vector2(104, 58), r.position + Vector2(109, 36 - 6 * flame),
						r.position + Vector2(114, 58)]), Color("ff8a3a"))
			"padland":
				SuburbArt.bands(self, Rect2(r.position, Vector2(r.size.x, 44)), Color("2f7fd8"), Color("bfe0f6"), 4)
				draw_circle(r.position + Vector2(70, 14), 7, Color.WHITE)
				draw_circle(r.position + Vector2(80, 12), 8, Color.WHITE)
				draw_rect(Rect2(r.position.x, r.position.y + 62, 50, 10), Color("b4b6b8"))   # tiles, then sand
				draw_rect(Rect2(r.position.x + 50, r.position.y + 62, r.size.x - 50, 10), Color("d8c8a4"))
				draw_rect(Rect2(r.position.x, r.position.y + 34, 40, 28), Color("a4553c"))   # the school
				draw_rect(Rect2(r.position.x, r.position.y + 32, 40, 5), Color("1f2a48"))
				draw_rect(Rect2(r.position.x + 5, r.position.y + 42, 28, 12), Color("e8ecf0"))
				draw_colored_polygon(PackedVector2Array([r.position + Vector2(40, 62), r.position + Vector2(40, 22),
						r.position + Vector2(48, 18), r.position + Vector2(62, 26), r.position + Vector2(62, 62)]), Color("1f2a48"))
				draw_rect(Rect2(r.position.x + 46, r.position.y + 48, 8, 14), Color("1a1e26"))
				draw_rect(Rect2(r.position.x + 47, r.position.y + 50, 2, 2), Color("e04040"))
				draw_rect(Rect2(r.position.x + 51, r.position.y + 53, 2, 2), Color("f2c94c"))
				# The climbing frame and the kiln tower.
				draw_rect(Rect2(r.position.x + 74, r.position.y + 50, 14, 3), Color("d83a34"))
				draw_rect(Rect2(r.position.x + 74, r.position.y + 50, 2, 12), Color("3a3e44"))
				draw_rect(Rect2(r.position.x + 86, r.position.y + 40, 2, 22), Color("3a3e44"))
				draw_rect(Rect2(r.position.x + 84, r.position.y + 38, 10, 3), Color("f2c23a"))
				draw_rect(Rect2(r.position.x + 104, r.position.y + 52, 22, 10), Color("8a6a5a"))
				draw_colored_polygon(PackedVector2Array([r.position + Vector2(108, 52), r.position + Vector2(115, 26),
						r.position + Vector2(122, 52)]), Color("a4553c"))
				var ball_x := r.position.x + fmod(_t * 40.0, r.size.x)
				draw_circle(Vector2(ball_x, r.position.y + 58 - absf(sin(_t * 6.0)) * 10.0), 2.5, Color.WHITE)
			"klas":
				draw_rect(r, Color("f2ecdc"))
				draw_rect(Rect2(r.position.x, r.position.y, 34, r.size.y), Color("e8dcc0"))   # the hallway
				draw_rect(Rect2(r.position.x + 34, r.position.y, 3, r.size.y - 22), Color("c8bca8"))
				for k in 4:
					draw_rect(Rect2(r.position.x + 4 + k * 7, r.position.y + 36, 6, 28), [Color("3f7fe0"), Color("e8c23a"), Color("3fbf5f"), Color("e04040")][k])
				draw_rect(Rect2(r.position.x + 70, r.position.y + 10, 34, 18), Color("2f6ad8"))   # the digibord
				draw_rect(Rect2(r.position.x + 46, r.position.y + 10, 18, 16), Color("8fc4ec"))   # a window
				for k in 3:
					draw_rect(Rect2(r.position.x + 44 + k * 26, r.position.y + 54, 20, 2), Color("e8dcc0"))
					draw_rect(Rect2(r.position.x + 44 + k * 26, r.position.y + 56, 1, 8), Color("8a929c"))
				draw_rect(Rect2(r.position.x, r.position.y + 64, r.size.x, 8), Color("b08a5a"))
				draw_rect(Rect2(r.position.x + 22, r.position.y + 56, 4, 8), Color("d8312c"))   # an extinguisher
				# A TL lamp swinging down on one chain.
				var swing := 0.6 + 0.5 * sin(_t * 3.0)
				var hinge := r.position + Vector2(56, 36)
				draw_line(r.position + Vector2(56, 0), hinge, Color("6a727c"), 1.0)
				draw_line(hinge, hinge + Vector2(cos(swing), sin(swing)) * 26.0, Color("e8ecf0"), 3.0)
			"ijsbaan":
				SuburbArt.bands(self, Rect2(r.position, Vector2(r.size.x, 46)), Color("9aa6b4"), Color("dfe3e8"), 4)
				draw_rect(Rect2(r.position.x, r.position.y + 46, r.size.x, 26), Color("e8edf2"))
				draw_colored_polygon(PackedVector2Array([r.position + Vector2(10, 44), r.position + Vector2(14, 12),
						r.position + Vector2(18, 44)]), Color("3a3e4a"))   # the church spire
				draw_rect(Rect2(r.position.x, r.position.y + 50, 22, 22), Color("f4f7fb"))   # the banks and the ice
				draw_rect(Rect2(r.position.x + r.size.x - 22, r.position.y + 50, 22, 22), Color("f4f7fb"))
				draw_rect(Rect2(r.position.x + 22, r.position.y + 54, r.size.x - 44, 18), Color("b8cad6"))
				for k in 5:
					draw_rect(Rect2(r.position.x + 28 + k * 17, r.position.y + 57 + (k % 2) * 4, 10, 1), Color(1, 1, 1, 0.7))
				var tree_x := r.get_center().x
				for k in 3:
					var y := r.position.y + 52 - k * 11
					draw_colored_polygon(PackedVector2Array([Vector2(tree_x - 14 + k * 3, y), Vector2(tree_x, y - 16),
							Vector2(tree_x + 14 - k * 3, y)]), Color("2f6a3a"))
				Vfx.draw_star(self, Vector2(tree_x, r.position.y + 18), 4.0, Color("f8d24a"))
				for k in 7:
					draw_circle(Vector2(tree_x - 9 + k * 3, r.position.y + 48 - (k % 3) * 10),
							1.0, [Color("ff4a4a"), Color("ffd34a"), Color("4aa8ff")][(k + int(_t * 3.0)) % 3])
				# A snowball flying across, and the snow.
				var bx := r.position.x + fmod(_t * 50.0, r.size.x)
				draw_circle(Vector2(bx, r.position.y + 44 - sin(fmod(_t * 50.0, r.size.x) / r.size.x * PI) * 16.0), 2.5, Color.WHITE)
				for k in 14:
					var fy := r.position.y + fmod(k * 13.0 + _t * 14.0, r.size.y)
					draw_rect(Rect2(r.position.x + fmod(k * 37.0, r.size.x), fy, 1, 1), Color.WHITE)
			"oma":
				SuburbArt.bands(self, Rect2(r.position, Vector2(r.size.x, 50)), Color("8f9cb2"), Color("f0dcd0"), 4)
				draw_rect(Rect2(r.position.x, r.position.y + 50, r.size.x, 22), Color("f4f7fb"))
				# Grandma's house: brick downstairs, green boards and the white gable upstairs, a lit window.
				var h := r.position + Vector2(8, 0)
				draw_rect(Rect2(h.x, h.y + 40, 40, 14), Color("8e4a3a"))
				draw_colored_polygon(PackedVector2Array([h + Vector2(0, 40), h + Vector2(0, 26), h + Vector2(20, 8),
						h + Vector2(40, 26), h + Vector2(40, 40)]), Color("2f5e48"))
				draw_polyline(PackedVector2Array([h + Vector2(-3, 28), h + Vector2(20, 6), h + Vector2(43, 28)]), Color("f4f7fb"), 3.0)
				draw_rect(Rect2(h.x + 8, h.y + 43, 18, 8), Color("f2c46a"))
				draw_rect(Rect2(h.x + 13, h.y + 28, 14, 8), Color("4a5a6a"))
				for k in 4:   # the candle arch
					draw_rect(Rect2(h.x + 14 + k * 3, h.y + 30 - (1 if k in [1, 2] else 0), 1, 2), Color("fff2c8"))
				# The frozen ditch, and the sled zooming down the snow heap.
				draw_rect(Rect2(r.position.x + 56, r.position.y + 58, 26, 14), Color("b8cad6"))
				draw_colored_polygon(PackedVector2Array([r.position + Vector2(96, 54), r.position + Vector2(r.size.x, 34),
						r.position + Vector2(r.size.x, 54)]), Color("f4f7fb"))
				var run := fmod(_t * 0.5, 1.0)
				var sled := r.position + Vector2(r.size.x - 6, 36).lerp(Vector2(52, 58), run)
				draw_line(sled + Vector2(-6, 0), sled + Vector2(6, 0), Color("6e4424"), 1.5)
				draw_rect(Rect2(sled.x - 5, sled.y - 3, 9, 2), Color("a8703e"))
				draw_rect(Rect2(sled.x - 2, sled.y - 9, 4, 6), Color("e04040"))
				draw_circle(sled + Vector2(0, -11), 2.0, Color("f0c8a8"))
				for k in 14:
					var fy := r.position.y + fmod(k * 13.0 + _t * 14.0, r.size.y)
					draw_rect(Rect2(r.position.x + fmod(k * 37.0, r.size.x), fy, 1, 1), Color.WHITE)
			_:
				draw_rect(r, Color("2a2f5a"))
				MenuArt.sunburst(self, r.get_center(), 60, 12, _t * 0.8, Color(0, 0, 0, 0), Color(1, 1, 1, 0.08))
				var font := SuburbArt.heading_font()
				draw_string_outline(font, r.position + Vector2(0, 46), "?", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 40, 8,
						MenuArt.LOGO_BLUE)
				draw_string(font, r.position + Vector2(0, 46), "?", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 40, MenuArt.GOLD)
