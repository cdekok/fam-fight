class_name SillyRounds
extends Node
## Silly rounds (Settings.silly_rounds): every round, or some of them, gets a random daft effect that counts for
## everybody: wobbly heads, ice, hiccups... The arena asks it to `pick` at the start of a round and to `dress` every
## new fighter. The effects only turn knobs that Fighter, FighterStats and the arena have anyway.
## Debug: `-- --silly big_heads,tiny` (after the scene args) forces these effects every round.

## Every effect: the banner, the line under it, and what it changes.
## head: how much bigger the heads are. size: the whole body. speed / jump: times the fighter's own. gravity: times the
## usual. grip: the most grip any floor gives (see Fighter.floor_grip). knockback: how much further everybody flies.
## bounce: ragdolls bounce off the scenery. voice: the pitch. hiccups: seconds between them.
## only / every / most: nothing but this weapon falls, this often, with this many lying about.
const LIST := {
	"big_heads": {"title": "WOBBLY HEADS!", "text": "Somebody's been told they're clever too often", "head": 2.1, "voice": 0.8},
	"tiny": {"title": "SHRUNK IN THE WASH!", "text": "Who put the family on 90 degrees?", "size": 0.62, "voice": 1.5},
	"moon": {"title": "MOON GRAVITY!", "text": "What goes up takes its time", "gravity": 0.45, "jump": 0.85},
	"ice": {"title": "ICE AGE!", "text": "Somebody left the freezer open", "grip": 0.15},
	"hiccups": {"title": "HICCUPS!", "text": "Drink some water upside down", "hiccups": Vector2(1.6, 3.6)},
	"pinball": {"title": "PINBALL!", "text": "Everybody bounces", "knockback": 1.8, "bounce": 0.7},
	"coffee": {"title": "TOO MUCH COFFEE!", "text": "Nobody is sleeping tonight", "speed": 1.65, "jump": 1.08, "voice": 1.2},
	"slippers": {"title": "SLIPPER STORM!", "text": "Every slipper Philas ever threw is coming back", "only": preload("res://scripts/weapons/slipper.gd"),
			"every": Vector2(0.5, 1.1), "most": 10},
}
## No fun together: one knockout after the other.
const NEVER_BOTH := [["moon", "pinball"]]
const HIC_SPEED := 235.0

## The ids of this round's effects (none in an ordinary round).
var active: Array[String] = []
var arena: Node2D
var _bag: Array = []              # what is still to come, so that everything gets a turn
var _plain := false               # the last round was an ordinary one
var _next_hic := {}               # fighter -> seconds until the next one
var _coat: IceCoat                # the frozen floors of an ice round
var _forced: PackedStringArray = []


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var at := args.find("--silly")
	if at >= 0 and at + 1 < args.size():
		_forced = args[at + 1].split(",")


func _exit_tree() -> void:
	_set_gravity(1.0)   # (the menus share this world)


## A new round: choose its effects.
func pick() -> void:
	active.clear()
	_next_hic.clear()
	if not _forced.is_empty():
		active.assign(Array(_forced).filter(func(id: String) -> bool: return LIST.has(id)))
	else:
		var count: int = {"some": 1, "every": 1, "double": 2, "triple": 3}.get(Settings.silly_rounds, 0)
		if Settings.silly_rounds == "some" and not _plain and randf() < 0.5:
			count = 0
		_plain = count == 0
		for i in count:
			var id := _draw()
			if id != "":
				active.append(id)
	_set_gravity(product("gravity"))
	if _coat:
		_coat.queue_free()
		_coat = null
	if "ice" in active:
		_coat = IceCoat.new()
		_coat.level = arena.level
		arena.add_child(_coat)


## The next effect from the bag that suits the rules, the stage and what is already on. "" if there is none.
func _draw() -> String:
	for turn in 2:
		for id: String in _bag:
			if _suits(id):
				_bag.erase(id)
				return id
		var fresh := LIST.keys().filter(func(id: String) -> bool: return id not in _bag)
		fresh.shuffle()
		_bag.append_array(fresh)
	return ""


func _suits(id: String) -> bool:
	if id in active:
		return false
	if id == "slippers" and Settings.weapon_drops == "off":
		return false
	if id == "ice" and Game.id_of_script(arena.level.get_script()) == "ijsbaan":
		return false   # it already is
	return not NEVER_BOTH.any(func(pair: Array) -> bool:
		return id in pair and active.any(func(other: String) -> bool: return other in pair))


## What the active effects make of a number, multiplied together (1 = nothing special).
func product(key: String) -> float:
	var k := 1.0
	for id in active:
		k *= float(LIST[id].get(key, 1.0))
	return k


## The value of the first active effect that has this one, or `standard`.
func value(key: String, standard: Variant) -> Variant:
	for id in active:
		if LIST[id].has(key):
			return LIST[id][key]
	return standard


## Give a fighter this round's effects. Call it after setting its stats, before it enters the tree.
func dress(f: Fighter) -> void:
	if active.is_empty():
		return
	var size := product("size")
	var st: FighterStats = f.stats.duplicate()   # (the original is shared by every match)
	st.body_scale *= size
	st.head_scale *= size
	st.move_speed *= product("speed")
	st.ground_accel *= product("speed")
	st.air_accel *= product("speed")
	st.jump_speed *= product("jump")
	f.stats = st
	f.head_boost = product("head")
	f.arm_length = size
	f.gravity_factor = product("gravity")
	f.grip_limit = product("grip")
	f.bounce = value("bounce", 0.0)
	f.voice_pitch = product("voice")
	f.knockback_scale = product("knockback")


## The banner's two lines. Three names don't fit in big letters, so then they go underneath.
func title() -> String:
	return names() if active.size() < 3 else "TRIPLE TROUBLE!"


## What is on, all of it (also for the reminder in the corner).
func names() -> String:
	return " + ".join(active.map(func(id: String) -> String: return LIST[id].title.trim_suffix("!"))) + "!"


func line() -> String:
	match active.size():
		1: return LIST[active[0]].text
		2: return "Both at once. Good luck!"
	return names()


func _physics_process(delta: float) -> void:
	var gap: Variant = value("hiccups", null)
	if gap == null or arena.round_over:
		return
	for f: Fighter in arena.fighters:
		if not _next_hic.has(f):
			_next_hic[f] = randf_range(gap.x, gap.y) + 1.0
		_next_hic[f] -= delta
		if _next_hic[f] <= 0.0:
			_next_hic[f] = randf_range(gap.x, gap.y)
			f.hiccup(HIC_SPEED)


## Everything falls slower, weapons and props too.
func _set_gravity(k: float) -> void:
	var usual: float = ProjectSettings.get_setting("physics/2d/default_gravity", 980.0)
	PhysicsServer2D.area_set_param(arena.get_world_2d().space, PhysicsServer2D.AREA_PARAM_GRAVITY, usual * k)
