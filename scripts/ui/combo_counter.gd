class_name ComboCounter
extends Control
## Counts each player's hits in a row (on anyone, as long as they don't get hit themselves) and shows the count under
## their HUD card with a title that gets sillier as it grows. Runs on game time.

const WINDOW := 1.6           # seconds to land the next hit
const SHOW_FROM := 3
const TITLES := {3: "RUDE!", 5: "NO DESSERT!", 7: "GO TO YOUR ROOM!", 9: "FAMILY MEETING!", 12: "CALL GRANDMA!",
		16: "OUT OF THE WILL!"}

var _count := [0, 0, 0, 0]
var _best := [0, 0, 0, 0]
var _time := [0.0, 0.0, 0.0, 0.0]
var _pop := [0.0, 0.0, 0.0, 0.0]
var _shown := [0, 0, 0, 0]     # what is still on screen while it fades
var _title := ["", "", "", ""]


func _ready() -> void:
	size = Vector2(640, 360)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func reset() -> void:
	for i in 4:
		_count[i] = 0
		_time[i] = 0.0
	queue_redraw()


## The longest combo each player has made this match.
func best(player: int) -> int:
	return _best[player]


func hit(attacker: Fighter, victim: Fighter) -> void:
	_count[victim.player_index] = 0
	if attacker == null or attacker == victim or attacker.is_ally(victim):
		return
	var p := attacker.player_index
	_count[p] = _count[p] + 1 if _time[p] > 0.0 else 1
	_best[p] = maxi(_best[p], _count[p])
	_time[p] = WINDOW
	if _count[p] < SHOW_FROM:
		return
	_shown[p] = _count[p]
	_pop[p] = 1.0
	if _count[p] == SHOW_FROM:
		_title[p] = ""
	if TITLES.has(_count[p]):
		_title[p] = TITLES[_count[p]]
		Audio.play("sparkle", -8.0, 1.0 + _count[p] * 0.03)


func _process(delta: float) -> void:
	for i in 4:
		if _time[i] <= 0.0 and _pop[i] <= 0.0:
			continue
		_time[i] -= delta
		_pop[i] = maxf(_pop[i] - delta * 6.0, 0.0)
		if _time[i] <= 0.0:
			_count[i] = 0
		queue_redraw()


func _draw() -> void:
	var font := SuburbArt.heading_font()
	var seats := Game.seat_order()
	for i in 4:
		if _time[i] <= 0.0 or _shown[i] < SHOW_FROM or (_count[i] == 0 and _time[i] < WINDOW - 0.4):
			continue
		var fade := clampf(_time[i] / 0.35, 0.0, 1.0)
		var col: Color = Game.player_color(i)
		var at := Vector2(10 + seats.find(i) * (PlayerCard.SIZE.x + 6), PlayerCard.SIZE.y + 20)
		var heat := clampf((_shown[i] - SHOW_FROM) / 9.0, 0.0, 1.0)
		draw_set_transform(at, -0.06, Vector2.ONE * (1.0 + 0.45 * _pop[i] + 0.25 * heat))
		var text := "%d HITS" % _shown[i]
		draw_string_outline(font, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 7, Color(MenuArt.INK, fade))
		draw_string(font, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15,
				Color(MenuArt.GOLD.lerp(Color("ff5a3c"), heat), fade))
		if _title[i] != "":
			draw_string_outline(font, Vector2(2, 12), _title[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, 5, Color(MenuArt.INK, fade))
			draw_string(font, Vector2(2, 12), _title[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(col.lightened(0.45), fade))
	draw_set_transform(Vector2.ZERO)
