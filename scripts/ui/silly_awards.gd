class_name SillyAwards
extends RefCounted
## Counts the daft things everyone does during a match and hands out a silly award for them in the finale: one for
## every player, for whatever they did more than anybody else. Unlike Achievements nothing is saved: they are only
## there to laugh at. The arena feeds it (`watch` a fighter, `count` a thing), `hand_out` picks the winners.

## Every award, by what it counts. "min": the least it takes. "usual": what the most eager player does in an average
## round, so that very different counts can be compared (measured with `sim_runner.gd -- bots`, except where people do
## more than computer players: jumping, sushi and taunts). "unit" goes behind the
## number (else it's "x3").
const LIST := {
	"flights": {"title": "Frequent Flyer", "text": "Left the stage without saying goodbye", "min": 2, "usual": 0.6},
	"slips": {"title": "Nobody Even Pushed You", "text": "Fell off without any help", "min": 1, "usual": 0.2},
	"hurt": {"title": "Punching Bag", "text": "Took the most of everybody's punches", "min": 100, "usual": 100.0, "unit": " HP"},
	"floored": {"title": "Floor Inspector", "text": "Had a very close look at the floor", "min": 3, "usual": 2.0},
	"furniture": {"title": "Lost to the Furniture", "text": "Beaten up by the stage itself", "min": 2, "usual": 0.5},
	"own_goal": {"title": "Own Worst Enemy", "text": "Got hit by their own handiwork", "min": 1, "usual": 0.2},
	"jumps": {"title": "Kangaroo", "text": "Couldn't keep both feet on the ground", "min": 15, "usual": 12.0},
	"blocks": {"title": "Behind the Sofa", "text": "Hid behind their guard the most", "min": 4, "usual": 1.5},
	"taunts": {"title": "Show-Off", "text": "More dancing than fighting", "min": 2, "usual": 1.0},
	"taunt_time": {"title": "Dance Marathon", "text": "Danced the longest of the whole family", "min": 6, "usual": 3.0, "unit": " s"},
	"taunt_hit": {"title": "Not Now, I'm Dancing!", "text": "Got hit in the middle of a taunt", "min": 1, "usual": 0.3},
	"taunt_close": {"title": "Living Dangerously", "text": "Taunted right in somebody's face", "min": 2, "usual": 0.5},
	"gloats": {"title": "Sore Winner", "text": "Rubbed it in after the round was won", "min": 2, "usual": 0.4},
	"sushi": {"title": "Here for the Food", "text": "Came for the fight, stayed for the sushi", "min": 2, "usual": 0.2},
	"throws_family": {"title": "Removal Company", "text": "Threw the most family members", "min": 2, "usual": 0.5},
	"carried": {"title": "Hand Luggage", "text": "Got carried around the most", "min": 2, "usual": 0.5},
	"smashed": {"title": "Who's Paying for That?", "text": "Broke the most of somebody else's stuff", "min": 3, "usual": 1.5},
	"away": {"title": "Social Distancing", "text": "Kept well away from the family", "min": 10, "usual": 5.0, "unit": " s"},
}
## For whoever wasn't the best (or worst) at anything.
const CONSOLATIONS := [
	["Participation Trophy", "Was definitely also there"],
	["Suspiciously Normal", "Did nothing silly. We're watching you"],
	["Best Behaved", "Grandma's favourite, this time"],
	["Nice Try", "It's the thought that counts"],
]
## This far from everybody else counts as keeping away.
const AWAY := 260.0
## This close to somebody is a dangerous place to taunt.
const IN_YOUR_FACE := 60.0

var _counts := {}      # player index -> {id -> how much}


## Start counting for a fighter (a new one every round).
func watch(f: Fighter) -> void:
	f.did.connect(_on_did.bind(f))
	f.took_hit.connect(_on_took_hit)


func _on_did(what: String, f: Fighter) -> void:
	count(f, what)
	if what != "taunts":
		return
	var others := f.get_tree().get_nodes_in_group("fighters").filter(func(o: Fighter) -> bool:
		return o != f and not f.is_ally(o) and o.alive and o.torso != null and not o.is_queued_for_deletion())
	if others.is_empty():
		count(f, "gloats")
	elif others.any(func(o: Fighter) -> bool:
			return f.torso.global_position.distance_to(o.torso.global_position) < IN_YOUR_FACE):
		count(f, "taunt_close")


func count(f: Fighter, what: String, amount := 1.0) -> void:
	var mine: Dictionary = _counts.get_or_add(f.player_index, {})
	mine[what] = mine.get(what, 0.0) + amount


func counted(player: int, what: String) -> float:
	return _counts.get(player, {}).get(what, 0.0)


func _on_took_hit(f: Fighter, damage: float, _knockback: Vector2, _part: RigidBody2D, heavy: bool) -> void:
	count(f, "hurt", damage)
	if f.is_taunting():   # (the hit only breaks it off after this)
		count(f, "taunt_hit")
	if heavy:
		count(f, "floored")
	if f.hit_by == null:
		count(f, "furniture")
	elif f.hit_by == f:
		count(f, "own_goal")


## Flew (or fell) off the stage. Call it before the fighter is killed.
func flew_off(f: Fighter) -> void:
	count(f, "flights")
	if f.last_attacker() == null:
		count(f, "slips")


## Every physics frame: time spent taunting, and far away from everybody else.
func update(fighters: Array[Fighter], delta: float) -> void:
	for f in fighters:
		if not f.alive:
			continue
		if f.is_taunting():
			count(f, "taunt_time", delta)
		var nearest := INF
		for other in fighters:
			if other != f and other.alive:
				nearest = minf(nearest, f.torso.global_position.distance_to(other.torso.global_position))
		if nearest > AWAY and nearest < INF:
			count(f, "away", delta)


## One award for each of `players`, the most remarkable first: [{"id", "title", "text", "value", "player"}].
func hand_out(players: Array, rounds: int) -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	for id: String in LIST:
		var info: Dictionary = LIST[id]
		var values := players.map(func(p: int) -> float: return counted(p, id))
		var best: float = values.max()
		if best < info.min or values.count(best) > 1:
			continue   # nothing special, or a tie
		# A little luck, so that a rematch doesn't always give the same ones.
		var score: float = best / (info.usual * maxi(rounds, 1)) * randf_range(0.8, 1.25)
		options.append({"id": id, "title": info.title, "text": info.text, "player": players[values.find(best)],
				"value": "%d%s" % [roundi(best), info.unit] if info.has("unit") else "x%d" % roundi(best), "score": score})
	options.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.score > b.score)
	var awards: Array[Dictionary] = []
	var left := players.duplicate()
	for option in options:
		if option.player in left:
			left.erase(option.player)
			awards.append(option)
	var kind_words := CONSOLATIONS.duplicate()
	kind_words.shuffle()
	for player: int in left:
		var words: Array = kind_words.pop_back()
		awards.append({"id": "nothing", "title": words[0], "text": words[1], "value": "", "player": player})
	return awards


# --- Icons ------------------------------------------------------------------

const INK := Achievements.INK
const SKIN := Achievements.SKIN
const GOLD := Achievements.STAR
const RED := Color("e04040")
const BLUE := Color("6fb4ff")
const WOOD := Color("b5763c")
const GREEN := Color("63b357")


## The award's badge, on the same medallion as the achievements.
static func draw_icon(ci: CanvasItem, id: String, c: Vector2, r: float, alpha := 1.0) -> void:
	if r < 0.5:
		return
	Achievements.draw_icon(ci, "", c, r, alpha)   # just the medallion
	var u := r / 10.0   # laid out on a 20 x 20 grid, like the achievements
	var at := func(x: float, y: float) -> Vector2: return c + Vector2(x, y) * u
	var line := func(points: Array, col: Color, width: float) -> void:
		var path := PackedVector2Array()
		for p: Vector2 in points:
			path.append(c + p * u)
		ci.draw_polyline(path, Color(col, alpha), width * u)
	var dot := func(x: float, y: float, radius: float, col: Color) -> void:
		ci.draw_circle(at.call(x, y), radius * u, Color(col, alpha))
	var shape := func(points: Array, col: Color) -> void:   # filled, with an ink outline
		var path := PackedVector2Array()
		for p: Vector2 in points:
			path.append(c + p * u)
		ci.draw_colored_polygon(path, Color(col, alpha))
		path.append(path[0])
		ci.draw_polyline(path, Color(INK, alpha), 0.9 * u)
	match id:
		"flights":   # a paper plane and its loopy trail
			shape.call([Vector2(8, -6), Vector2(-5, -2), Vector2(-1, 1)], Color.WHITE)
			shape.call([Vector2(8, -6), Vector2(-1, 1), Vector2(2, 5)], Color("c9d8ee"))
			for p: Vector2 in [Vector2(-3, 3.5), Vector2(-5, 5.5), Vector2(-7.5, 4.5)]:
				dot.call(p.x, p.y, 0.7, Color.WHITE)
		"slips":   # a banana peel
			shape.call([Vector2(-1, -6), Vector2(1, -6), Vector2(2, -1), Vector2(7, 4), Vector2(2, 3), Vector2(0, 6.5),
					Vector2(-2, 3), Vector2(-7, 4), Vector2(-2, -1)], GOLD)
			line.call([Vector2(0, -4), Vector2(0, 3)], Color("b98a1c"), 0.8)
		"hurt":   # a black eye and a plaster
			dot.call(0, 0, 7.0, INK)
			dot.call(0, 0, 6.2, SKIN)
			dot.call(-2.5, -1, 2.3, Color("7d5aa6"))
			dot.call(-2.5, -1, 0.9, INK)
			dot.call(2.5, -1, 0.9, INK)
			line.call([Vector2(-2, 4), Vector2(0, 3), Vector2(2, 4)], INK, 0.9)
			line.call([Vector2(0.5, -5), Vector2(4.5, -3.2)], Color("fff1d6"), 1.9)
		"floored":   # a magnifying glass over the floorboards
			for y in [4.0, 6.5]:
				line.call([Vector2(-6.5, y), Vector2(6.5, y)], WOOD, 1.6)
			line.call([Vector2(2, 1), Vector2(6, 5)], INK, 2.6)
			dot.call(-1, -2, 5.0, INK)
			dot.call(-1, -2, 3.9, BLUE)
			line.call([Vector2(-3.2, -2.5), Vector2(-1.5, -4.4)], Color.WHITE, 0.9)
		"furniture":   # a chair with an attitude
			shape.call([Vector2(-5, -7), Vector2(-3, -7), Vector2(-3, 0), Vector2(5, 0), Vector2(5, 7), Vector2(3, 7),
					Vector2(3, 2.2), Vector2(-3, 2.2), Vector2(-3, 7), Vector2(-5, 7)], WOOD)
			line.call([Vector2(-1, -5), Vector2(1, -4)], RED, 1.0)
			line.call([Vector2(5, -5), Vector2(3, -4)], RED, 1.0)
			dot.call(0.5, -2.6, 0.9, Color.WHITE)
			dot.call(3.5, -2.6, 0.9, Color.WHITE)
		"own_goal":   # an arrow that turns round and comes back
			var curve := []
			for i in 13:
				curve.append(Vector2.from_angle(PI * 0.75 + PI * 1.4 * i / 12.0) * 5.0)
			line.call(curve, INK, 3.6)
			line.call(curve, RED, 2.2)
			shape.call([Vector2(1.6, 0.3), Vector2(8, 1.2), Vector2(4, 6)], RED)
		"jumps":   # a spring with a shoe on top
			line.call([Vector2(-3, 7), Vector2(3, 5.5), Vector2(-3, 3.5), Vector2(3, 2), Vector2(-3, 0.5), Vector2(3, -1)], INK, 2.4)
			line.call([Vector2(-3, 7), Vector2(3, 5.5), Vector2(-3, 3.5), Vector2(3, 2), Vector2(-3, 0.5), Vector2(3, -1)], Color("cfd6e2"), 1.2)
			shape.call([Vector2(-4, -7), Vector2(0, -7), Vector2(1, -4.5), Vector2(5.5, -3.5), Vector2(5.5, -1.5), Vector2(-4, -1.5)], RED)
		"blocks":   # two eyes over the back of a sofa
			for x in [-2.2, 2.2]:
				dot.call(x, -3.2, 2.2, INK)
				dot.call(x, -3.2, 1.6, Color.WHITE)
				dot.call(x, -2.8, 0.7, INK)
			shape.call([Vector2(-5.5, -1.5), Vector2(5.5, -1.5), Vector2(5.5, 1), Vector2(7.5, 1), Vector2(7.5, 6), Vector2(-7.5, 6),
					Vector2(-7.5, 1), Vector2(-5.5, 1)], GREEN)
			line.call([Vector2(0, -1), Vector2(0, 5.5)], GREEN.darkened(0.35), 0.7)
		"taunts":   # sunglasses and a sparkle
			line.call([Vector2(-7, -1.5), Vector2(7, -1.5)], INK, 1.6)
			shape.call([Vector2(-6.5, -1.5), Vector2(-0.8, -1.5), Vector2(-1.8, 3), Vector2(-5.2, 3)], BLUE)
			shape.call([Vector2(0.8, -1.5), Vector2(6.5, -1.5), Vector2(5.2, 3), Vector2(1.8, 3)], BLUE)
			line.call([Vector2(4, -7.5), Vector2(4, -3.5)], GOLD, 1.0)
			line.call([Vector2(2, -5.5), Vector2(6, -5.5)], GOLD, 1.0)
		"taunt_time":   # a music note
			for p: Vector2 in [Vector2(-3.8, 4.5), Vector2(3.4, 3)]:
				dot.call(p.x, p.y, 2.5, GOLD)
				line.call([p + Vector2(1.7, 0), p + Vector2(1.7, -9)], GOLD, 1.4)
			line.call([Vector2(-2.5, -4), Vector2(5.5, -5.6)], GOLD, 2.6)
		"taunt_hit":   # a note, cracked by a POW star
			var star := []
			for i in 16:
				star.append(Vector2(1, 0) + Vector2.from_angle(TAU * i / 16.0) * (7.5 if i % 2 == 0 else 4.2))
			shape.call(star, RED)
			dot.call(-0.8, 3, 2.0, Color.WHITE)
			line.call([Vector2(0.7, 3), Vector2(0.7, -3.5), Vector2(3.5, -1.8)], Color.WHITE, 1.2)
		"taunt_close":   # sticking out a tongue
			dot.call(0, 0, 6.8, INK)
			dot.call(0, 0, 6.0, GOLD)
			line.call([Vector2(-3.8, -2.6), Vector2(-1.6, -1.6), Vector2(-3.8, -0.6)], INK, 0.9)
			line.call([Vector2(3.8, -2.6), Vector2(1.6, -1.6), Vector2(3.8, -0.6)], INK, 0.9)
			line.call([Vector2(-3, 1.8), Vector2(3, 1.8)], INK, 0.9)
			shape.call([Vector2(-1.4, 2), Vector2(1.6, 2), Vector2(1.6, 5.6), Vector2(0.1, 6.8), Vector2(-1.4, 5.6)], Color("ff7a8c"))
		"gloats":   # a crown, a little crooked
			shape.call([Vector2(-6, -4), Vector2(-2.8, -0.5), Vector2(0.8, -6.5), Vector2(3, -0.8), Vector2(7, -3), Vector2(5.5, 4.5),
					Vector2(-5, 4.5)], GOLD)
			for x in [-2.5, 0.5, 3.5]:
				dot.call(x, 2.5, 0.9, RED)
		"sushi":   # a nigiri
			shape.call([Vector2(-6, 0), Vector2(6, 0), Vector2(6.5, 4.5), Vector2(-6.5, 4.5)], Sushi.RICE)
			shape.call([Vector2(-7, 0.8), Vector2(-5, -3.5), Vector2(4, -3.5), Vector2(7, 0.8)], Sushi.SALMON)
			for x in [-3.0, 3.0]:
				line.call([Vector2(x - 0.8, -2.7), Vector2(x + 0.6, 0.2)], Sushi.SALMON_STRIPE, 0.9)
			line.call([Vector2(0, -3.5), Vector2(0, 4.5)], Sushi.NORI, 2.0)
		"throws_family":   # somebody sailing off, arms and legs out
			for y in [-3.0, 0.5, 4.0]:
				line.call([Vector2(-7.5, y + 1.5), Vector2(-4, y)], Color.WHITE, 0.9)
			line.call([Vector2(-2, 3), Vector2(3, -1.5)], RED, 3.6)
			line.call([Vector2(3, -1.5), Vector2(3, -6)], SKIN, 1.5)
			line.call([Vector2(3, -1.5), Vector2(6.5, 1.5)], SKIN, 1.5)
			line.call([Vector2(-2, 3), Vector2(-4, 6)], BLUE, 1.7)
			line.call([Vector2(-2, 3), Vector2(1.5, 6)], BLUE, 1.7)
			dot.call(5.5, -4, 2.2, SKIN)
		"carried":   # a suitcase with a face
			line.call([Vector2(-2.5, -3), Vector2(-2.5, -6), Vector2(2.5, -6), Vector2(2.5, -3)], INK, 1.5)
			shape.call([Vector2(-7, -3.5), Vector2(7, -3.5), Vector2(7, 6), Vector2(-7, 6)], WOOD)
			for x in [-2.5, 2.5]:
				dot.call(x, 0, 1.3, Color.WHITE)
				dot.call(x, 0.3, 0.6, INK)
			line.call([Vector2(-2, 4), Vector2(0, 3), Vector2(2, 4)], INK, 0.9)
		"smashed":   # a vase in two halves
			shape.call([Vector2(-3, -6.5), Vector2(0, -6.5), Vector2(-1.5, -3), Vector2(0, 0), Vector2(-1.5, 3), Vector2(-0.5, 6),
					Vector2(-3.5, 6), Vector2(-6, 1), Vector2(-3.5, -3.5)], BLUE)
			shape.call([Vector2(2, -6), Vector2(4.5, -5.5), Vector2(4.5, -3), Vector2(6.5, 1.5), Vector2(3.5, 6.5), Vector2(1, 6.5),
					Vector2(0.3, 3), Vector2(1.8, 0), Vector2(0.3, -3)], BLUE)
		"away":   # two people with a gap between them
			for x in [-5.5, 5.5]:
				dot.call(x, -2.5, 1.8, SKIN)
				line.call([Vector2(x, 0), Vector2(x, 5)], RED if x < 0.0 else BLUE, 3.0)
			line.call([Vector2(-2.8, 1.5), Vector2(2.8, 1.5)], Color.WHITE, 0.9)
			line.call([Vector2(-1.3, 0), Vector2(-2.8, 1.5), Vector2(-1.3, 3)], Color.WHITE, 0.9)
			line.call([Vector2(1.3, 0), Vector2(2.8, 1.5), Vector2(1.3, 3)], Color.WHITE, 0.9)
		_:   # a very small cup
			line.call([Vector2(-4, -3), Vector2(-5.5, -1.5), Vector2(-2.5, 0.8)], GOLD, 0.9)
			line.call([Vector2(4, -3), Vector2(5.5, -1.5), Vector2(2.5, 0.8)], GOLD, 0.9)
			shape.call([Vector2(-3.5, -4), Vector2(3.5, -4), Vector2(2.5, 0.5), Vector2(0.8, 2), Vector2(0.8, 4), Vector2(3, 5.5),
					Vector2(-3, 5.5), Vector2(-0.8, 4), Vector2(-0.8, 2), Vector2(-2.5, 0.5)], GOLD)
