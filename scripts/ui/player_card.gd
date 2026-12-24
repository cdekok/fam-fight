class_name PlayerCard
extends Control
## One player's card in the top HUD bar, like the concepts: portrait, "NAME (P1)", an HP bar in the
## player's colour (with a white trail that shows the damage just taken) and round-win pips.

const SIZE := Vector2(152, 30)
const OUTLINE := Color("1e1820")
const GOLD := Color("f2c94c")
const BAR := Rect2(32, 13, 116, 8)
## The FAM meter strip, beside the round-win pips under the HP bar.
const METER := Rect2(72, 24, 74, 4)
const PORTRAIT_AT := Vector2(2, 2)
const SLANT := 7.0          # the card leans, like the match intro's panels

var player_index := 0
var fighter: Fighter
var wins := 0

var _portrait: FighterPortrait
var _shown_hp := 1.0     # 0..1, follows the real HP
var _trail_hp := 1.0     # 0..1, lags behind to show recent damage
var _shake := 0.0
var _state := []
var _shown_meter := 0.0  # 0..1, eases toward the real meter


func _ready() -> void:
	custom_minimum_size = SIZE
	size = SIZE
	_portrait = FighterPortrait.new()
	_portrait.position = PORTRAIT_AT
	_portrait.size = Vector2(26, 26)
	_portrait.clip_contents = true
	add_child(_portrait)


func set_fighter(f: Fighter, fighter_id: String) -> void:
	fighter = f
	_portrait.fighter_id = fighter_id
	_shown_hp = 1.0
	_trail_hp = 1.0
	_state = []
	queue_redraw()


func _process(delta: float) -> void:
	if fighter == null or not is_instance_valid(fighter):
		return
	var target := fighter.hp / fighter.stats.max_hp if fighter.alive else 0.0
	if target < _shown_hp - 0.001:
		_shake = 0.2
	_shown_hp = target
	_trail_hp = move_toward(_trail_hp, _shown_hp, delta * (0.6 if _trail_hp - _shown_hp < 0.3 else 1.2))
	if _trail_hp < _shown_hp:
		_trail_hp = _shown_hp
	_shake = maxf(_shake - delta, 0.0)
	_shown_meter = move_toward(_shown_meter, fighter.meter / Fighter.METER_MAX, delta * 1.5)
	_portrait.knocked_out = not fighter.alive
	if _shake > 0.0 or _portrait.position != PORTRAIT_AT:
		_portrait.position = PORTRAIT_AT + Vector2(randf_range(-1, 1), randf_range(-1, 1)) * (_shake * 10.0)
	# Redrawn only when something on it changed or pulses: text is the slowest thing the HUD draws.
	var state := [_shown_hp, _trail_hp, _shown_meter, wins, fighter.alive, fighter.weapon,
			fighter.ultimate != null and fighter.ultimate.is_running()]
	var pulsing := (fighter.alive and _shown_hp <= 0.25) or fighter.meter_full()
	if pulsing or state != _state:
		_state = state
		queue_redraw()


func _draw() -> void:
	var col: Color = Game.PLAYER_COLORS[player_index]
	if fighter == null:
		return
	var font := SuburbArt.heading_font()
	# panel: a leaning slab with an ink edge and a drop shadow, the player's colour fading into navy
	var low := fighter.alive and _shown_hp <= 0.25
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 120.0)
	var edge := OUTLINE.lerp(Color(1.0, 0.2, 0.2), (0.4 + 0.6 * pulse) if low else 0.0)
	draw_colored_polygon(_slab(1.5, Vector2(1.5, 2.5)), Color(0.02, 0.02, 0.08, 0.4))
	draw_colored_polygon(_slab(1.5), edge)
	var dark := Color(0.09, 0.09, 0.18, 0.96)
	var tint := Color(col.darkened(0.35), 0.98)
	draw_polygon(_slab(0.0), PackedColorArray([tint, dark, dark, tint]))
	draw_rect(Rect2(0, 0, SIZE.x, 1), Color(1, 1, 1, 0.3))
	draw_rect(Rect2(1, 1, 28, 28), Color(col, 0.35))
	SuburbArt.frame(self, Rect2(1, 1, 28, 28), col.lightened(0.2))   # portrait border
	# name + (P1)
	var name_text := fighter.stats.display_name.to_upper()
	var at := Vector2(BAR.position.x, 10)
	draw_string_outline(font, at, name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, 3, OUTLINE)
	draw_string(font, at, name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, GOLD)
	var tag_at := at + Vector2(font.get_string_size(name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x + 3, 0)
	var tag := "(CPU)" if player_index in Game.bots else "(P%d)" % (player_index + 1)
	draw_string_outline(font, tag_at, tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, 3, OUTLINE)
	draw_string(font, tag_at, tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, col.lightened(0.15))
	# held weapon, small and to the right
	if fighter.weapon:
		var w := fighter.weapon.weapon_name
		draw_string_outline(font, Vector2(0, 10), w, HORIZONTAL_ALIGNMENT_RIGHT, SIZE.x - 4, 7, 2, OUTLINE)
		draw_string(font, Vector2(0, 10), w, HORIZONTAL_ALIGNMENT_RIGHT, SIZE.x - 4, 7, Color("a8d8ff"))
	# HP bar: frame, trail, fill with a highlight, then the number
	var bar := BAR
	# A transformation's own HP pool (Snowball's snow tiger) shows in its own colour.
	var ult := fighter.ultimate
	var bar_col := col
	if fighter.alive and ult and ult.is_running() and ult.hp_bar_color.a > 0.0:
		bar_col = ult.hp_bar_color
	draw_colored_polygon(_lean(bar.grow(1.5)), OUTLINE)
	draw_colored_polygon(_lean(bar), Color("2a2230"))
	var trail := Rect2(bar.position, Vector2(bar.size.x * _trail_hp, bar.size.y))
	if trail.size.x > 3.0:
		draw_colored_polygon(_lean(trail), Color("fff2d6"))
	var fill := Rect2(bar.position, Vector2(bar.size.x * _shown_hp, bar.size.y))
	var fill_col := bar_col if _shown_hp > 0.25 or fmod(Time.get_ticks_msec() / 150.0, 2.0) < 1.0 \
			else bar_col.lightened(0.4)
	if fill.size.x > 3.0:
		var top := fill_col.lightened(0.28)
		var bottom := fill_col.darkened(0.22)
		draw_polygon(_lean(fill), PackedColorArray([top, top, bottom, bottom]))
		draw_colored_polygon(_lean(Rect2(fill.position + Vector2(0, 1), Vector2(fill.size.x, 2))), Color(1, 1, 1, 0.38))
	var hp_text := "KO" if not fighter.alive else "%d HP" % ceili(fighter.hp)
	draw_string_outline(font, bar.position + Vector2(0, 7), hp_text, HORIZONTAL_ALIGNMENT_CENTER, bar.size.x, 7, 2, OUTLINE)
	draw_string(font, bar.position + Vector2(0, 7), hp_text, HORIZONTAL_ALIGNMENT_CENTER, bar.size.x, 7,
			Color("ff6b6b") if not fighter.alive else Color.WHITE)
	# round-win pips
	var step := minf(7.0, 38.0 / Settings.wins_to_win)   # seven of them squeeze up to stay clear of the meter
	for i in Settings.wins_to_win:
		var pip := Rect2(BAR.position.x + i * step, 24, step - 2.0, 4)
		draw_rect(pip.grow(1), OUTLINE)
		draw_rect(pip, GOLD if i < wins else Color("3a3346"))
		if i < wins:
			draw_rect(Rect2(pip.position, Vector2(pip.size.x, 1)), GOLD.lightened(0.5))
	_draw_meter()


## The card's outline: square on the portrait's side, leaning at the far end.
func _slab(grow: float, shift := Vector2.ZERO) -> PackedVector2Array:
	return PackedVector2Array([Vector2(-grow, -grow) + shift, Vector2(SIZE.x + grow + 1.0, -grow) + shift,
			Vector2(SIZE.x - SLANT + grow, SIZE.y + grow) + shift, Vector2(-grow, SIZE.y + grow) + shift])


## A bar leaning the same way.
func _lean(r: Rect2) -> PackedVector2Array:
	var d := r.size.y * SLANT / SIZE.y
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), Vector2(r.end.x - d, r.end.y),
			Vector2(r.position.x, r.end.y)])


## The FAM meter: fills in the fighter's effect colour; when full it shimmers and says ULT.
func _draw_meter() -> void:
	if fighter.ultimate == null:
		return
	var vfx := fighter.stats.vfx_color
	draw_rect(METER.grow(1), OUTLINE)
	draw_rect(METER, Color("2a2230"))
	var full := fighter.meter_full()
	var fill := Rect2(METER.position, Vector2(roundf(METER.size.x * _shown_meter), METER.size.y))
	var fill_col := vfx
	var t := Time.get_ticks_msec() / 1000.0
	if full:
		fill_col = vfx.lerp(Color.WHITE, 0.25 + 0.25 * sin(t * 8.0))
	draw_rect(fill, fill_col)
	draw_rect(Rect2(fill.position, Vector2(fill.size.x, 1)), fill_col.lightened(0.45))
	# Tick marks every quarter.
	for q in range(1, 4):
		draw_rect(Rect2(METER.position.x + METER.size.x * q / 4.0, METER.position.y, 1, METER.size.y),
				Color(OUTLINE, 0.6))
	if full:
		# A highlight sweeping along the bar, a sparkle on the end and the word ULT.
		var sweep := fmod(t * 1.2, 1.4) - 0.2
		var x := METER.position.x + METER.size.x * sweep
		if sweep >= 0.0 and sweep <= 1.0:
			draw_rect(Rect2(x, METER.position.y, 3, METER.size.y), Color(1, 1, 1, 0.8))
		Vfx.draw_star(self, METER.end + Vector2(0, -METER.size.y / 2.0), 3.0 + sin(t * 10.0), GOLD, true)
		var font := SuburbArt.heading_font()
		var at := Vector2(METER.position.x, METER.position.y + 4)
		draw_string_outline(font, at, "ULT", HORIZONTAL_ALIGNMENT_CENTER, METER.size.x, 7, 3, OUTLINE)
		draw_string(font, at, "ULT", HORIZONTAL_ALIGNMENT_CENTER, METER.size.x, 7, GOLD)
