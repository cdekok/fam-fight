class_name VictoryPodium
extends Control
## The final ranking in the match finale: everybody on a gold, silver, bronze or wooden block, by rounds won. The blocks
## rise one place after another, last place first, and the winner gets a crown. Equal wins share a place (and a height).
## In a 2 vs 2 the winning pair stands in the middle with the other team on either side.

signal winner_shown

const VIEW_SIZE := Vector2(640, 360)
const FLOOR := 250.0          # the blocks stand on this line, just above the MatchMenu
const STEP := 104.0           # from block to block
const WIDTH := 96.0
const RISE := 0.45            # seconds a block takes to come up
const PAUSE := 0.4            # between one place and the next
const FIRST_AT := 0.3
const INK := MenuArt.INK
## Per place: the block's height and colour, how big its number and the fighter's portrait are.
const PLACES := [
	{"label": "1ST", "height": 90.0, "color": Color("f2c94c"), "text": 34, "portrait": 1.15},
	{"label": "2ND", "height": 70.0, "color": Color("bcc8d8"), "text": 24, "portrait": 1.0},
	{"label": "3RD", "height": 56.0, "color": Color("d08a4e"), "text": 17, "portrait": 0.95},
	{"label": "4TH", "height": 46.0, "color": Color("8a6f62"), "text": 11, "portrait": 0.85},
]

## [{"player", "name", "wins", "place" (0 = first), "x", "at" (when its block rises), "portrait", "head" (top of the
## hair, in portrait heights from the middle), "landed"}], from left to right.
var _spots: Array[Dictionary] = []
var _t := 0.0


## Everybody's place (0 = first) by rounds won: player index -> place. Players on one side share theirs.
static func places(players: Array, wins: Array) -> Dictionary:
	var best := {}   # side -> wins
	for p: int in players:
		best[Game.side_of(p)] = maxi(best.get(Game.side_of(p), 0), wins[p])
	var result := {}
	for p: int in players:
		result[p] = best.values().filter(func(w: int) -> bool: return w > best[Game.side_of(p)]).size()
	return result


func setup(fighters: Array[Fighter], wins: Array) -> void:
	size = VIEW_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	var place_of := places(fighters.map(func(f: Fighter) -> int: return f.player_index), wins)
	var ranked := fighters.duplicate()
	ranked.sort_custom(func(a: Fighter, b: Fighter) -> bool:
		return place_of[a.player_index] * 10 + a.player_index < place_of[b.player_index] * 10 + b.player_index)
	# Where the best, the second best, ... stand, in steps from the middle.
	var columns: Array = [0.0, -1.0, 1.0, 2.0]
	if Game.team_match:
		columns = [-0.5, 0.5, -1.5, 1.5]
	elif ranked.size() == 2:
		columns = [0.5, -0.5]
	var shown: Array = place_of.values()   # the places there are, last one first
	shown.sort()
	shown.reverse()
	for i in ranked.size():
		var f: Fighter = ranked[i]
		var place: int = place_of[f.player_index]
		var order := 0
		for k in range(1, shown.size()):
			if shown[k] != shown[k - 1] and shown[k] >= place:
				order += 1
		var portrait := FighterPortrait.new()
		portrait.fighter_id = f.fighter_id()
		portrait.bare = true
		portrait.show_behind_parent = true   # they stand behind their block
		portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
		portrait.size = Vector2(64, 52) * PLACES[place].portrait
		portrait.visible = false
		add_child(portrait)
		_spots.append({"player": f.player_index, "name": f.stats.display_name.to_upper(), "wins": wins[f.player_index],
				"place": place, "x": VIEW_SIZE.x / 2.0 + columns[i] * STEP, "at": FIRST_AT + order * PAUSE,
				"portrait": portrait, "head": _head_top(portrait), "landed": false})


## When the last block (the winner's) is up.
func reveal_time() -> float:
	return _spots.map(func(s: Dictionary) -> float: return s.at).max() + RISE


## How far the top of the hair is below the top of the picture, 0..1.
func _head_top(portrait: FighterPortrait) -> float:
	if portrait._sprite == null:
		return 0.1
	var image := portrait._sprite.get_image()
	if image.is_compressed():
		image.decompress()
	return float(image.get_used_rect().position.y) / image.get_height()


func _process(delta: float) -> void:
	_t += delta
	var won := false
	for spot in _spots:
		var place: Dictionary = PLACES[spot.place]
		var portrait: FighterPortrait = spot.portrait
		portrait.visible = _t >= spot.at
		# The picture is 58 high for a 52 high portrait, and hangs 3 lower (see FighterPortrait._draw).
		var bottom: float = 55.0 * place.portrait + 3.0
		portrait.position = Vector2(spot.x - portrait.size.x / 2.0, _top(spot) + 5.0 - bottom - _hop(spot))
		if not spot.landed and _t >= spot.at + RISE * 0.6:
			spot.landed = true
			Audio.play("land_heavy", -4.0, 0.85 + 0.12 * (3 - spot.place))
			won = won or spot.place == 0
	if won:
		winner_shown.emit()
	queue_redraw()


## The top of the block: it shoots up from the floor, a little too far, and settles.
func _top(spot: Dictionary) -> float:
	var k := clampf((_t - spot.at) / RISE, 0.0, 1.0) - 1.0
	return FLOOR - PLACES[spot.place].height * (1.0 + 2.2 * k * k * k + 1.2 * k * k)


## The winner can't stand still.
func _hop(spot: Dictionary) -> float:
	if spot.place > 0 or _t < spot.at + RISE:
		return 0.0
	return absf(sin((_t - spot.at - RISE) * 5.0)) * 4.0


func _draw() -> void:
	for spot in _spots:
		if _t >= spot.at:
			_draw_block(spot)
			if spot.place == 0:
				_draw_crown(spot)


func _draw_block(spot: Dictionary) -> void:
	var place: Dictionary = PLACES[spot.place]
	var col: Color = place.color
	var player: Color = Game.player_color(spot.player)
	var top := _top(spot)
	var r := Rect2(spot.x - WIDTH / 2.0, top, WIDTH, FLOOR - top)
	if r.size.y < 8.0:
		return
	draw_rect(r.grow(2), INK)
	var light := col.lightened(0.15)
	var dark := col.darkened(0.35)
	draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
			PackedColorArray([light, light, dark, dark]))
	draw_rect(Rect2(r.position, Vector2(3, r.size.y)), Color(1, 1, 1, 0.22))
	draw_rect(Rect2(r.end.x - 3, r.position.y, 3, r.size.y), Color(0, 0, 0, 0.18))
	if spot.place == 0:
		_draw_glint(r)
	# The step they stand on, a bit wider, and a band in the player's colour with their name.
	var lip := Rect2(r.position.x - 3, top - 1, WIDTH + 6, 5)
	draw_rect(lip.grow(1.5), INK)
	draw_rect(lip, col.lightened(0.35))
	draw_rect(Rect2(lip.position, Vector2(lip.size.x, 1.5)), Color(1, 1, 1, 0.55))
	if r.size.y < place.height * 0.9:
		return   # still on its way up: no room for the words yet
	var band := Rect2(r.position.x, top + 5.5, WIDTH, 13)
	draw_rect(band, player.darkened(0.25))
	draw_rect(Rect2(band.position + Vector2(0, 12), Vector2(WIDTH, 1)), INK)
	var tag := "CPU" if spot.player in Game.bots else "P%d" % (spot.player + 1)
	_text(Vector2(spot.x, band.position.y + 10), "%s  %s" % [spot.name, tag], 9, Color.WHITE, 3)
	# The place, in the middle of what is left above the pips.
	var size_px: int = place.text
	_text(Vector2(spot.x, (band.end.y + FLOOR - 10.0) / 2.0 + size_px * 0.36), place.label, size_px,
			col.lightened(0.6), maxi(3, size_px / 5))
	# The rounds they won.
	var step := 9.0
	var left: float = spot.x - (Settings.wins_to_win * step - 3.0) / 2.0
	for i in Settings.wins_to_win:
		var pip := Rect2(left + i * step, FLOOR - 8, 6, 4)
		draw_rect(pip.grow(1), INK)
		draw_rect(pip, MenuArt.GOLD_LIGHT if i < spot.wins else Color("3a3346"))


## A shine sweeping across the gold block now and then.
func _draw_glint(r: Rect2) -> void:
	var x := r.position.x + fmod(_t * 0.5, 1.6) * (WIDTH + 24.0) - 24.0
	var lean := 12.0
	var corners := PackedVector2Array([Vector2(x + lean, r.position.y), Vector2(x + lean + 12, r.position.y),
			Vector2(x + 12, r.end.y), Vector2(x, r.end.y)])
	if x < r.position.x or x + lean + 12 > r.end.x:
		return
	draw_colored_polygon(corners, Color(1, 1, 1, 0.3))


## The crown drops onto the winner's head once they are up, and hops along.
func _draw_crown(spot: Dictionary) -> void:
	var k := clampf((_t - spot.at - RISE) / 0.3, 0.0, 1.0)
	if k <= 0.0:
		return
	var portrait: FighterPortrait = spot.portrait
	var scale_by: float = PLACES[0].portrait
	var hair: float = portrait.position.y + portrait.size.y / 2.0 + 3.0 + (spot.head - 0.5) * 58.0 * scale_by
	var sink := 11.0 if portrait.fighter_id == "grandma" else 5.0   # her hairpin sticks out above her bun
	var at := Vector2(spot.x, hair + sink - (1.0 - k * k) * 40.0)
	var points := PackedVector2Array([Vector2(-12, 0), Vector2(-14, -11), Vector2(-7, -6), Vector2(0, -14),
			Vector2(7, -6), Vector2(14, -11), Vector2(12, 0)])
	draw_set_transform(at, sin(_t * 2.5) * 0.06, Vector2.ONE)
	var edge := points.duplicate()
	edge.append(points[0])
	edge.append(points[1])
	draw_polyline(edge, Color(INK, k), 4.0)
	draw_colored_polygon(points, Color(MenuArt.GOLD, k))
	draw_rect(Rect2(-12, -3, 24, 3), Color(MenuArt.GOLD_DARK, k))
	for gem: Array in [[Vector2(-14, -11), Color("ff5a5f")], [Vector2(0, -14), Color("4fc3ff")], [Vector2(14, -11), Color("ff5a5f")]]:
		draw_circle(gem[0], 2.6, Color(INK, k))
		draw_circle(gem[0], 1.7, Color(gem[1], k))
	draw_set_transform(Vector2.ZERO)


## Words centred on `at.x`, with their baseline on `at.y`.
func _text(at: Vector2, words: String, size_px: int, col: Color, outline: int) -> void:
	var font := SuburbArt.heading_font()
	var from := at - Vector2(font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x / 2.0, 0)
	draw_string_outline(font, from, words, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, outline, INK)
	draw_string(font, from, words, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, col)
