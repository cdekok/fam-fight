extends Control
## The title screen: the suburb drifting by, a spinning sunburst behind the bouncing FAM FIGHT logo,
## the family sliding in underneath and a blinking "PRESS ANY BUTTON". Any key or button goes on to
## the character select; Esc / Tab / Select opens the menu (stage, settings, quit).

const VIEW_SIZE := Vector2(640, 360)
const FAMILY := ["kai", "chris", "philas", "snowball"]
const PORTRAIT_SIZE := Vector2(76, 62)

var _t := 0.0
var _backdrop: SuburbBackdrop
var _art: Control
var _portraits: Array[FighterPortrait] = []
var _leaving := false
var _frames: Control
var _menu: SettingsMenu


func _ready() -> void:
	_backdrop = SuburbBackdrop.new()
	_backdrop.parallax = false
	_backdrop.position = VIEW_SIZE / 2.0 + Vector2(0, -60)
	add_child(_backdrop)
	_art = Control.new()
	_art.size = VIEW_SIZE
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art.draw.connect(_draw_art)
	add_child(_art)
	var row := FAMILY.size() * PORTRAIT_SIZE.x + (FAMILY.size() - 1) * 10.0
	for i in FAMILY.size():
		var p := FighterPortrait.new()
		p.fighter_id = FAMILY[i]
		p.size = PORTRAIT_SIZE
		p.clip_contents = true
		p.pivot_offset = PORTRAIT_SIZE / 2.0
		var target := Vector2((VIEW_SIZE.x - row) / 2.0 + i * (PORTRAIT_SIZE.x + 10.0), 196)
		p.position = target + Vector2(0, 220)
		add_child(p)
		_portraits.append(p)
		var tween := p.create_tween()
		tween.tween_interval(0.35 + i * 0.12)
		tween.tween_property(p, "position", target, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.parallel().tween_property(p, "rotation", 0.0, 0.6).from(randf_range(-0.5, 0.5)) \
				.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	_frames = Control.new()
	_frames.size = VIEW_SIZE
	_frames.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frames.draw.connect(_draw_frames.bind(_frames))
	add_child(_frames)
	Audio.play_music("menu")


func _process(delta: float) -> void:
	_t += delta
	_backdrop.position.x = VIEW_SIZE.x / 2.0 + sin(_t * 0.08) * 120.0
	for i in _portraits.size():
		if _t > 1.2:
			_portraits[i].scale = Vector2.ONE * (1.0 + 0.03 * sin(_t * 3.0 + i * 1.3))
	_art.queue_redraw()
	_frames.queue_redraw()


func _draw_art() -> void:
	# Darken the sky a touch behind the logo, then the sunburst and the logo.
	_art.draw_rect(Rect2(Vector2.ZERO, VIEW_SIZE), Color(0.06, 0.08, 0.2, 0.38))
	var c := Vector2(VIEW_SIZE.x / 2.0, 84)
	var grow := clampf(_t / 0.6, 0.0, 1.0)
	MenuArt.sunburst(_art, c, 330.0 * grow, 24, _t * 0.15, Color(1.0, 0.85, 0.4, 0.0), Color(1.0, 0.92, 0.55, 0.13))
	for k in 4:
		_art.draw_circle(c, (110.0 - k * 22.0) * grow, Color(1.0, 0.95, 0.7, 0.08))
	# The logo drops in with a squash, then the letters bob.
	var drop := clampf((_t - 0.1) / 0.45, 0.0, 1.0)
	var y := lerpf(-80.0, 0.0, 1.0 - pow(1.0 - drop, 3.0))
	var squash := 0.0
	if drop >= 1.0:
		squash = 0.18 * exp(-(_t - 0.55) * 7.0) * cos((_t - 0.55) * 22.0)
	_art.draw_set_transform(c + Vector2(0, y), sin(_t * 0.9) * 0.025, Vector2(1.0 + squash, 1.0 - squash))
	var shine := fmod(_t * 0.45, 1.6) - 0.3
	MenuArt.logo_text(_art, Vector2(0, -16), "FAM", 50, _t, 2.0, shine)
	MenuArt.logo_text(_art, Vector2(0, 30), "FIGHT!", 50, _t + 0.7, 2.0, shine - 0.15, MenuArt.GOLD, Color("c0392b"))
	_art.draw_set_transform(Vector2.ZERO)
	var font := SuburbArt.heading_font()
	_art.draw_string_outline(font, Vector2(0, 176), "A FAMILY BRAWLER  ~  2 TO 4 PLAYERS", HORIZONTAL_ALIGNMENT_CENTER,
			VIEW_SIZE.x, 9, 4, MenuArt.INK)
	_art.draw_string(font, Vector2(0, 176), "A FAMILY BRAWLER  ~  2 TO 4 PLAYERS", HORIZONTAL_ALIGNMENT_CENTER,
			VIEW_SIZE.x, 9, Color("a8d8ff"))


## Drawn over the portraits: their name plates and the blinking prompt.
func _draw_frames(ci: Control) -> void:
	var font := SuburbArt.heading_font()
	for i in _portraits.size():
		var p := _portraits[i]
		var r := Rect2(p.position, PORTRAIT_SIZE)
		SuburbArt.frame(ci, r.grow(1), Color.WHITE)
		SuburbArt.frame(ci, r.grow(2), MenuArt.INK)
		var name_text: String = (Game.ROSTER[i].stats as FighterStats).display_name.to_upper()
		var at := Vector2(r.position.x, r.end.y + 12)
		ci.draw_string_outline(font, at, name_text, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 10, 4, MenuArt.INK)
		ci.draw_string(font, at, name_text, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 10, Game.PLAYER_COLORS[i].lightened(0.35))
	if _t > 1.2 and fmod(_t, 1.0) < 0.65:
		var text := "PRESS ANY BUTTON"
		var y := 344.0
		ci.draw_string_outline(font, Vector2(0, y), text, HORIZONTAL_ALIGNMENT_CENTER, VIEW_SIZE.x, 14, 6, MenuArt.LOGO_BLUE)
		ci.draw_string(font, Vector2(0, y), text, HORIZONTAL_ALIGNMENT_CENTER, VIEW_SIZE.x, 14, MenuArt.GOLD)
	if _t > 1.2:
		ci.draw_string(ThemeDB.fallback_font, Vector2(0, VIEW_SIZE.y - 4), "[Esc] [Tab] [Select]: menu   ",
				HORIZONTAL_ALIGNMENT_RIGHT, VIEW_SIZE.x, 8, Color(1, 1, 1, 0.7))


func _unhandled_input(event: InputEvent) -> void:
	if _leaving or _menu or _t < 0.5:
		return
	var key := event as InputEventKey
	var button := event as InputEventJoypadButton
	var mouse := event as InputEventMouseButton
	if (key and key.pressed and not key.echo and key.physical_keycode in [KEY_ESCAPE, KEY_TAB]) \
			or (button and button.pressed and button.button_index == JOY_BUTTON_BACK):
		get_viewport().set_input_as_handled()
		Audio.play("ui_confirm")
		_menu = SettingsMenu.new()
		_menu.closed.connect(func() -> void: _menu = null)
		add_child(_menu)
		return
	if (key and key.pressed and not key.echo and key.physical_keycode != KEY_F11 and not key.alt_pressed) \
			or (button and button.pressed) or (mouse and mouse.pressed):
		_leaving = true
		Audio.play("ui_start")
		var flash := ColorRect.new()
		flash.size = VIEW_SIZE
		flash.color = Color(1, 1, 1, 0)
		add_child(flash)
		var tween := flash.create_tween()
		tween.tween_property(flash, "color:a", 1.0, 0.18)
		tween.tween_callback(Game.go_to_select)
