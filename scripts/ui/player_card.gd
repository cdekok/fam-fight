class_name PlayerCard
extends Control
## One player's card in the top HUD bar, like the concepts: portrait, "NAME (P1)", an HP bar in the
## player's colour (with a white trail that shows the damage just taken) and round-win pips.

const SIZE := Vector2(152, 30)
const OUTLINE := Color("1e1820")
const GOLD := Color("f2c94c")
const WINS_TO_WIN := 5
const BAR := Rect2(32, 13, 116, 8)

var player_index := 0
var fighter: Fighter
var wins := 0

var _portrait: FighterPortrait
var _shown_hp := 1.0     # 0..1, follows the real HP
var _trail_hp := 1.0     # 0..1, lags behind to show recent damage
var _shake := 0.0


func _ready() -> void:
	custom_minimum_size = SIZE
	size = SIZE
	_portrait = FighterPortrait.new()
	_portrait.position = Vector2(2, 2)
	_portrait.size = Vector2(26, 26)
	_portrait.clip_contents = true
	add_child(_portrait)


func set_fighter(f: Fighter, fighter_id: String) -> void:
	fighter = f
	_portrait.fighter_id = fighter_id
	_shown_hp = 1.0
	_trail_hp = 1.0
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
	_portrait.knocked_out = not fighter.alive
	_portrait.position = Vector2(2, 2) + Vector2(randf_range(-1, 1), randf_range(-1, 1)) * (_shake * 10.0)
	queue_redraw()


func _draw() -> void:
	var col: Color = Game.PLAYER_COLORS[player_index]
	if fighter == null:
		return
	var font := SuburbArt.heading_font()
	# panel
	draw_rect(Rect2(Vector2.ZERO, SIZE), Color(0.07, 0.08, 0.14, 0.78))
	draw_rect(Rect2(0, 0, SIZE.x, 1), Color(1, 1, 1, 0.18))
	SuburbArt.frame(self, Rect2(Vector2.ZERO, SIZE), OUTLINE)
	SuburbArt.frame(self, Rect2(1, 1, 28, 28), col)   # portrait border
	# name + (P1)
	var name_text := fighter.stats.display_name.to_upper()
	var at := Vector2(BAR.position.x, 10)
	draw_string_outline(font, at, name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, 3, OUTLINE)
	draw_string(font, at, name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, GOLD)
	var tag_at := at + Vector2(font.get_string_size(name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x + 3, 0)
	var tag := "(P%d)" % (player_index + 1)
	draw_string_outline(font, tag_at, tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, 3, OUTLINE)
	draw_string(font, tag_at, tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, col.lightened(0.15))
	# held weapon, small and to the right
	if fighter.weapon:
		var w := fighter.weapon.weapon_name
		draw_string_outline(font, Vector2(0, 10), w, HORIZONTAL_ALIGNMENT_RIGHT, SIZE.x - 4, 7, 2, OUTLINE)
		draw_string(font, Vector2(0, 10), w, HORIZONTAL_ALIGNMENT_RIGHT, SIZE.x - 4, 7, Color("a8d8ff"))
	# HP bar: frame, trail, fill with a highlight, then the number
	var bar := BAR
	draw_rect(bar.grow(1), OUTLINE)
	draw_rect(bar, Color("2a2230"))
	draw_rect(Rect2(bar.position, Vector2(roundf(bar.size.x * _trail_hp), bar.size.y)), Color("fff2d6"))
	var fill := Rect2(bar.position, Vector2(roundf(bar.size.x * _shown_hp), bar.size.y))
	var fill_col := col if _shown_hp > 0.25 or fmod(Time.get_ticks_msec() / 150.0, 2.0) < 1.0 else col.lightened(0.4)
	draw_rect(fill, fill_col)
	draw_rect(Rect2(fill.position, Vector2(fill.size.x, 2)), fill_col.lightened(0.35))
	draw_rect(Rect2(fill.position.x, fill.end.y - 2, fill.size.x, 2), fill_col.darkened(0.3))
	var hp_text := "KO" if not fighter.alive else "%d HP" % ceili(fighter.hp)
	draw_string_outline(font, bar.position + Vector2(0, 7), hp_text, HORIZONTAL_ALIGNMENT_CENTER, bar.size.x, 7, 2, OUTLINE)
	draw_string(font, bar.position + Vector2(0, 7), hp_text, HORIZONTAL_ALIGNMENT_CENTER, bar.size.x, 7,
			Color("ff6b6b") if not fighter.alive else Color.WHITE)
	# round-win pips
	for i in WINS_TO_WIN:
		var pip := Rect2(BAR.position.x + i * 7, 24, 5, 4)
		draw_rect(pip.grow(1), OUTLINE)
		draw_rect(pip, GOLD if i < wins else Color("3a3346"))
		if i < wins:
			draw_rect(Rect2(pip.position, Vector2(pip.size.x, 1)), GOLD.lightened(0.5))
