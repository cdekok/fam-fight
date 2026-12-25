class_name Destructible
extends StaticBody2D
## A solid prop that can be smashed: a crate, a trash bin, a picket fence or a flower pot. You stand on it, it
## blocks you, and weapons clatter onto it. Enough damage breaks it into debris. Props belong to the level, so
## Level.reset_round() puts them back at the start of every round (restore()).
## The solid body is on the world layer. Attacks find the prop through a slightly bigger Hurtbox on PROP_LAYER,
## so a punch at chest height still connects with a crate that only comes up to the chest.
## HP is in the same units as fighter damage. What deals it:
##   struck()  a punch or kick (fighter.gd's limb hitboxes also look on PROP_LAYER)
##   damage()  a weapon swing or throw, a blast (Level.blast) and a launched fighter crashing into it (below)
## Spec flags: "solid": false makes a prop you walk and slide through (it can still be hit and smashed);
## "custom": true leaves the drawing to the level (it listens to `smashed` / `restored` and reads wobble()).

const PROP_LAYER := 8
const HURT_MARGIN := 6.0        # the hurtbox reaches this far past the solid shape
const CRASH_SPEED := 380.0      # a fighter flung into the prop this fast smashes it (running tops out at ~170) ...
const CRASH_DAMAGE := 0.1       # ... for this much damage per px/s
const CRASH_CARRY := 0.75       # if that breaks it, the fighter flies on through at this share of their speed
const THROW_DAMAGE := 2.0       # a thrown weapon does this many times its throw damage
const DEBRIS_LIFE := 1.6
const DEBRIS_GRAVITY := 900.0

signal smashed(dir: Vector2, by: Node)
signal restored

enum Kind { CRATE, BIN, FENCE, POT, SCHOOLBAG, LOST_BOX, EXTINGUISHER, BRICKS, SNOWMAN, PRESENT, TREE, CONE,
		FIRE_BASKET, SLEDGE }

const SPECS := {
	Kind.CRATE: {"dim": Vector2(24, 24), "hp": 40.0, "word": "CRASH!", "color": Color("c8935a"),
			"hit": "clunk", "break": "crack", "loot": 0.6},
	Kind.BIN: {"dim": Vector2(18, 26), "hp": 30.0, "word": "CLANG!", "color": Color("9aa3ad"),
			"hit": "bonk", "break": "clatter", "loot": 0.0},
	Kind.FENCE: {"dim": Vector2(30, 18), "hp": 20.0, "word": "SNAP!", "color": Color("f4f1e6"),
			"hit": "crack", "break": "crack", "loot": 0.0},
	Kind.POT: {"dim": Vector2(14, 14), "hp": 8.0, "word": "SMASH!", "color": Color("c8643c"),
			"hit": "clatter", "break": "clatter", "loot": 0.0},
	# The school props. A bag and the lost-property box are weapon piñatas; the extinguisher and the brick ruins
	# hurt whoever is close when they go (see "burst").
	Kind.SCHOOLBAG: {"dim": Vector2(16, 18), "hp": 10.0, "word": "RIITS!", "color": Color("3f7fe0"),
			"hit": "bonk", "break": "slap", "loot": 0.75},
	Kind.LOST_BOX: {"dim": Vector2(26, 20), "hp": 14.0, "word": "RIP!", "color": Color("c8a46a"),
			"hit": "clunk", "break": "clatter", "loot": 1.0},
	Kind.EXTINGUISHER: {"dim": Vector2(10, 24), "hp": 12.0, "word": "PSSSHHH!", "color": Color("d8312c"),
			"hit": "bonk", "break": "hiss", "loot": 0.0,
			"burst": {"radius": 84.0, "damage": 12.0, "knock": 470.0, "cone": true, "fx": Color("f4f8ff")}},
	Kind.BRICKS: {"dim": Vector2(30, 22), "hp": 45.0, "word": "CRUMBLE!", "color": Color("b0603e"),
			"hit": "crack", "break": "crack", "loot": 0.0,
			"burst": {"radius": 56.0, "damage": 10.0, "knock": 400.0, "cone": false, "fx": Color("c87a52")}},
	# The ice rink. A snowman falls apart into a heap of snowballs ("snowballs" of them pop out); a Christmas
	# present always has a weapon inside.
	Kind.SNOWMAN: {"dim": Vector2(20, 34), "hp": 16.0, "word": "PLOF!", "color": Color("f6faff"),
			"hit": "frost_poof", "break": "frost_poof", "loot": 0.0, "snowballs": 3},
	Kind.PRESENT: {"dim": Vector2(18, 16), "hp": 10.0, "word": "CADEAU!", "color": Color("d83a4a"),
			"hit": "slap", "break": "clatter", "loot": 1.0},
	# The Christmas tree in the middle of the rink: tough, and you skate right through it. Smashed, it topples
	# over onto the ice (the level draws it and does the fall, see IjsbaanVenhuizen), shedding baubles, snow and
	# a present.
	Kind.TREE: {"dim": Vector2(64, 140), "hp": 90.0, "word": "TIMBER!", "color": Color("3f8a4a"),
			"hit": "brush_swish", "break": "crack", "loot": 1.0, "snowballs": 2, "solid": false, "custom": true},
	# Orange cones on the ice: you slide through them, one hit sends them flying.
	Kind.CONE: {"dim": Vector2(9, 11), "hp": 3.0, "word": "TOK!", "color": Color("f0682a"),
			"hit": "bonk", "break": "bonk", "loot": 0.0, "solid": false},
	# A "vuurkorf": an iron fire basket on legs. It goes up in a shower of embers that burns whoever's close.
	Kind.FIRE_BASKET: {"dim": Vector2(16, 22), "hp": 22.0, "word": "FWOOSH!", "color": Color("ff8a2a"),
			"hit": "clunk", "break": "sizzle", "loot": 0.0, "animated": true,
			"burst": {"radius": 62.0, "damage": 11.0, "knock": 430.0, "cone": false, "fx": Color("ffb03a")}},
	# A wooden sledge loaded with presents: a weapon piñata you can stand on.
	Kind.SLEDGE: {"dim": Vector2(30, 16), "hp": 18.0, "word": "KRAK!", "color": Color("a8703e"),
			"hit": "clunk", "break": "crack", "loot": 1.0},
}

const CRATE_WOOD := Color("c8935a")
const BIN_METAL := Color("9aa3ad")
const POT_CLAY := Color("c8643c")
const BAG_BLUE := Color("3f7fe0")
const CARDBOARD := Color("c8a46a")
const EXT_RED := Color("d8312c")
const BRICK := Color("b0603e")
const SNOW := Color("f6faff")
const SNOW_SHADE := Color("c4dcef")
const GIFT_RED := Color("d83a4a")
const GIFT_GOLD := Color("f2c94c")
const NEEDLES := Color("2f6a3a")
const CONE_ORANGE := Color("f0682a")
const IRON := Color("2e2a2c")
const SLED_WOOD := Color("a8703e")
const BURST_SHAKE := 2.2

var kind := Kind.CRATE
var size := Vector2(24, 24)
var max_hp := 40.0
var hp := 40.0
var broken := false
## Debris only lands on the floor between these world x (a fence at a ledge drops its pickets over the edge).
var floor_span := Vector2(-INF, INF)
var level: Level

var _shape: CollisionShape2D
var _hurt_shape: CollisionShape2D
var _art: Node2D
var _debris: Node2D
var _chunks: Array[Dictionary] = []
var _shake := 0.0
var _flash := 0.0
var _hit_dir := 1.0
var _last_velocity := {}         # Fighter -> torso velocity last physics frame
var _crash_cooldown := {}        # Fighter -> seconds
var _seed := 0
var _breaker: Node                # who dealt the last hit (gets the credit for a burst, and is spared by it)


## A prop of `kind` standing on the floor at `base` (the middle of its bottom edge).
static func make(prop_kind: Kind, base: Vector2, owner_level: Level) -> Destructible:
	var prop := Destructible.new()
	prop.kind = prop_kind
	prop.level = owner_level
	prop.size = SPECS[prop_kind].dim
	prop.position = base - Vector2(0, prop.size.y / 2.0)
	return prop


func _ready() -> void:
	collision_layer = Fighter.WORLD_LAYER if SPECS[kind].get("solid", true) else 0
	collision_mask = 0
	max_hp = SPECS[kind].hp
	hp = max_hp
	_seed = int(absf(position.x)) * 7 + int(kind)
	_shape = CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = size
	_shape.shape = box
	add_child(_shape)
	var hurtbox := Hurtbox.new()
	hurtbox.prop = self
	hurtbox.collision_layer = PROP_LAYER
	hurtbox.collision_mask = 0
	_hurt_shape = CollisionShape2D.new()
	var hurt_box := RectangleShape2D.new()
	hurt_box.size = size + Vector2(HURT_MARGIN * 2.0, HURT_MARGIN)
	_hurt_shape.shape = hurt_box
	_hurt_shape.position = Vector2(0, -HURT_MARGIN / 2.0)   # it doesn't reach below the floor
	hurtbox.add_child(_hurt_shape)
	add_child(hurtbox)
	_art = Node2D.new()
	_art.z_index = -3
	if not SPECS[kind].get("custom", false):
		_art.draw.connect(_paint)
	add_child(_art)
	_debris = Node2D.new()
	_debris.z_index = 8
	_debris.draw.connect(_paint_debris)
	add_child(_debris)


## What attacks touch: a body on PROP_LAYER only (nothing collides with it), passing hits on to the prop.
class Hurtbox extends StaticBody2D:
	var prop: Destructible

	func struck(by: Fighter, dir: Vector2, move: Dictionary) -> void:
		prop.struck(by, dir, move)

	func damage(amount: float, dir: Vector2, by: Node = null) -> void:
		prop.damage(amount, dir, by)


func rect() -> Rect2:
	return Rect2(global_position - size / 2.0, size)


## How far it is shaking right now (px, sideways) and whether it is flashing from a hit, for a level that draws
## a "custom" prop itself.
func wobble() -> float:
	return sin(Time.get_ticks_msec() / 18.0) * _shake * 2.0


func flashing() -> bool:
	return _flash > 0.0


# --- Taking damage --------------------------------------------------------------

## A fighter's punch or kick landed on it (the same hook Kai's BOOM crate uses).
func struck(by: Fighter, dir: Vector2, move: Dictionary) -> void:
	damage(by.stats.punch_damage * float(move.get("damage", 1.0)) * (Fighter.SOUP_DAMAGE if by.hits_harder() else 1.0), dir, by)


## `dir` is the direction of the blow (it decides which way the bits fly).
func damage(amount: float, dir: Vector2, by: Node = null) -> void:
	if broken or amount <= 0.0:
		return
	if by:
		_breaker = by
	hp -= amount
	_hit_dir = signf(dir.x) if absf(dir.x) > 0.01 else _hit_dir
	if hp <= 0.0:
		_break(dir)
		return
	_shake = 1.0
	_flash = 0.07
	var spec: Dictionary = SPECS[kind]
	var at := global_position + Vector2(-_hit_dir * size.x * 0.3, randf_range(-0.25, 0.1) * size.y)
	Vfx.sparks(level, at, spec.color, 4, 160.0, Vector2(_hit_dir, -0.4))
	Audio.play_at(spec.hit, at, -3.0, 0.85 if kind in [Kind.CRATE, Kind.BRICKS] else 1.0)
	_art.queue_redraw()


func _break(dir: Vector2) -> void:
	broken = true
	hp = 0.0
	_shape.set_deferred("disabled", true)
	_hurt_shape.set_deferred("disabled", true)
	_art.visible = false
	var spec: Dictionary = SPECS[kind]
	var center := global_position
	_spawn_debris(dir)
	Vfx.dust(level, center + Vector2(0, size.y / 2.0), 8, 1.4)
	Vfx.sparks(level, center, spec.color, 10, 260.0, Vector2(_hit_dir, -0.6))
	Vfx.comic_word(level, center + Vector2(0, -size.y / 2.0 - 6), spec.word, spec.color.lightened(0.2), true)
	Audio.play_at(spec["break"], center)
	Audio.play_at("land_heavy", center, -6.0)
	level.impact(0.6 + size.length() / 40.0, center, spec.color)   # a shake and a short hit-stop, no white flash
	# Anything resting on it falls.
	for node in get_tree().get_nodes_in_group("weapons"):
		var w := node as RigidBody2D
		if w and rect().grow(12.0).has_point(w.global_position):
			w.sleeping = false
	if randf() < float(spec.loot):
		_drop_loot.call_deferred()   # not in the middle of a collision
	for i in int(spec.get("snowballs", 0)):
		_drop_snowball.call_deferred(i)
	if spec.has("burst"):
		_burst(spec.burst)
	smashed.emit(dir, _breaker)


## The extinguisher blows a cone of foam the way it was hit; the brick ruins rain bricks all round. Either way
## everyone close (except whoever smashed it) is hurt and launched, and nearby props take the blow too.
func _burst(b: Dictionary) -> void:
	var center := global_position
	var radius: float = b.radius
	var cone: bool = b.cone
	var by := _breaker as Fighter
	for f: Fighter in level.fighters():
		if not is_instance_valid(f) or f.torso == null or not f.alive or f == by or (by and by.spares(f)):
			continue
		var part := _nearest_part(f, center)
		var offset := part.global_position - center
		var dist := offset.length()
		if dist > radius:
			continue
		if cone and offset.x * _hit_dir < -10.0:
			continue   # behind the nozzle
		var k := lerpf(1.0, 0.6, dist / radius)
		var away := signf(offset.x) if absf(offset.x) > 2.0 else _hit_dir
		var push := _hit_dir if cone else away
		var knock := Vector2(push * float(b.knock) * 0.8, -float(b.knock) * 0.75) * k
		f.take_hit(float(b.damage) * k, knock, part, true, by, Fighter.Guard.HALF)
		Vfx.sparks(level, part.global_position, b.fx, 8, 200.0, Vector2(push, -0.5))
	level.blast(center, radius * 0.8, float(b.damage) * 2.0, _breaker)
	var fx: Color = b.fx
	if cone:
		for i in 7:   # a jet of foam along the blow
			Vfx.smoke(level, center + Vector2(_hit_dir * (8.0 + i * 11.0), randf_range(-10, 4)), 2, Color(fx, 0.85))
		Vfx.sparks(level, center, fx, 22, 380.0, Vector2(_hit_dir, -0.15))
		Audio.play_at("whoosh_big", center, -4.0, 1.4)
	else:
		Vfx.dust(level, center + Vector2(0, size.y / 2.0), 14, 2.4)
		Vfx.sparks(level, center + Vector2(0, -size.y), fx, 18, 240.0, Vector2.UP)
		Audio.play_at("land_heavy", center, -2.0, 0.8)
	level.impact(BURST_SHAKE, center, fx)


func _nearest_part(f: Fighter, at: Vector2) -> RigidBody2D:
	var best: RigidBody2D = f.torso
	for part: RigidBody2D in f.parts.values():
		if part.global_position.distance_squared_to(at) < best.global_position.distance_squared_to(at):
			best = part
	return best


## A weapon tumbles out of a smashed crate.
func _drop_loot() -> void:
	var arena := level.arena
	if arena == null or not arena.has_method("spawn_weapon") or not arena.get("spawn_weapons"):
		return
	var types: Array = arena.get_script().get_script_constant_map().get("WEAPON_TYPES", [])
	if types.is_empty():
		return
	var w: Weapon = arena.spawn_weapon(types.pick_random(), global_position + Vector2(0, -4))
	w.linear_velocity = Vector2(randf_range(-80, 80), -260)
	Vfx.comic_word(level, global_position + Vector2(0, -size.y), "LOOT!", Color("ffd34a"), false)


## A snowball pops out of the snowman's remains (load(): the weapon scripts refer back to this class).
func _drop_snowball(i: int) -> void:
	var arena := level.arena
	if arena == null:
		return
	var w: Weapon = load("res://scripts/weapons/snowball_weapon.gd").new()
	w.position = global_position + Vector2((i - 1) * 6.0, -6)
	w.linear_velocity = Vector2((i - 1) * 90.0 + randf_range(-30, 30), randf_range(-280, -200))
	arena.add_child(w)
	if arena.has_method("_on_hit_landed"):
		w.hit_landed.connect(arena._on_hit_landed)


## Put it back together for a new round.
func restore() -> void:
	broken = false
	hp = max_hp
	_breaker = null
	_shake = 0.0
	_flash = 0.0
	_shape.set_deferred("disabled", false)
	_hurt_shape.set_deferred("disabled", false)
	_art.visible = true
	_chunks.clear()
	_crash_cooldown.clear()
	_last_velocity.clear()
	_art.queue_redraw()
	_debris.queue_redraw()
	restored.emit()


## For the replay (see Replay): what the drawing needs, so a crate that got smashed is whole again until the hit.
## (A prop the level draws itself isn't in it: the level knows how that one falls.)
func replay_state() -> Array:
	return [broken, hp, _shake, _flash, _chunks.duplicate(true)]


func show_replay(state: Array) -> void:
	if SPECS[kind].get("custom", false):
		return
	var redraw: bool = hp != state[1] or _shake != state[2] or _flash != state[3]
	broken = state[0]
	hp = state[1]
	_shake = state[2]
	_flash = state[3]
	_art.visible = not broken
	if redraw:
		_art.queue_redraw()
	if not _chunks.is_empty() or not state[4].is_empty():
		_chunks.assign(state[4].duplicate(true))
		_debris.queue_redraw()


## A fighter flung into it smashes it, and flies on through if it breaks. Sideways speed always counts; a fall
## only while ragdolled (so landing on a crate from a double jump doesn't break it).
func _physics_process(delta: float) -> void:
	if broken or level == null:
		return
	var zone := rect()
	for f: Fighter in level.fighters():
		if not is_instance_valid(f) or f.torso == null:
			continue
		var last: Vector2 = _last_velocity.get(f, Vector2.ZERO)
		_last_velocity[f] = f.torso.linear_velocity
		_crash_cooldown[f] = float(_crash_cooldown.get(f, 0.0)) - delta
		var ragdolled: bool = f.stun_time > 0.0 or f._flail_time > 0.0
		var speed := last.length() if ragdolled else absf(last.x)
		if _crash_cooldown[f] > 0.0 or speed < CRASH_SPEED:
			continue
		var torso := f.torso.global_position
		if not zone.grow(14.0 * f._s).has_point(torso):
			continue
		if last.dot(zone.get_center() - torso) <= 0.0:
			continue   # moving away from it
		_crash_cooldown[f] = 0.4
		damage(speed * CRASH_DAMAGE, last, f)
		if broken:
			f.set_velocity(last * CRASH_CARRY)
			return


func _process(delta: float) -> void:
	if _shake > 0.0 or _flash > 0.0:
		_shake = move_toward(_shake, 0.0, delta * 6.0)
		_flash -= delta
		_art.queue_redraw()
	elif not broken and SPECS[kind].get("animated", false):
		level.redraw_ambient([_art])
	if not _chunks.is_empty():
		_update_debris(delta)


# --- Debris -----------------------------------------------------------------------

func _spawn_debris(dir: Vector2) -> void:
	_chunks.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed + Time.get_ticks_msec()
	var push := Vector2(signf(dir.x) if absf(dir.x) > 0.01 else _hit_dir, 0.0) * minf(dir.length(), 600.0) * 0.25
	var count := {Kind.CRATE: 12, Kind.BIN: 12, Kind.FENCE: 7, Kind.POT: 8, Kind.SCHOOLBAG: 9, Kind.LOST_BOX: 12,
			Kind.EXTINGUISHER: 8, Kind.BRICKS: 14, Kind.SNOWMAN: 12, Kind.PRESENT: 10, Kind.TREE: 22, Kind.CONE: 5,
			Kind.FIRE_BASKET: 14, Kind.SLEDGE: 12}[kind] as int
	for i in count:
		var chunk := _chunk_look(i, rng)
		chunk.p = Vector2(rng.randf_range(-0.4, 0.4) * size.x, rng.randf_range(-0.4, 0.3) * size.y)
		chunk.v = Vector2(rng.randf_range(-120, 120), rng.randf_range(-320, -120)) + push
		chunk.rot = rng.randf_range(-PI, PI)
		chunk.spin = rng.randf_range(-14, 14)
		chunk.life = DEBRIS_LIFE * rng.randf_range(0.8, 1.2)
		_chunks.append(chunk)


## What chunk `i` looks like: a size and colour per kind.
func _chunk_look(i: int, rng: RandomNumberGenerator) -> Dictionary:
	match kind:
		Kind.CRATE:
			var wood := CRATE_WOOD if i % 3 else CRATE_WOOD.darkened(0.3)
			return {"dim": Vector2(rng.randf_range(8, 14), 3) if i < 6 else Vector2(3, 2), "col": wood}
		Kind.BIN:
			if i == 0:   # the lid
				return {"dim": Vector2(size.x + 2, 3), "col": BIN_METAL.lightened(0.15)}
			var trash := [Color("f4f1e6"), Color("f2c94c"), Color("6aae5a"), Color("b25c43"), Color("8a8f99")]
			return {"dim": Vector2(rng.randf_range(3, 6), rng.randf_range(2, 4)),
					"col": BIN_METAL.darkened(0.1) if i < 4 else trash[i % trash.size()]}
		Kind.FENCE:
			return {"dim": Vector2(3, rng.randf_range(10, 16)), "col": SPECS[Kind.FENCE].color}
		Kind.SCHOOLBAG:   # the bag's flaps, then pencils, a lunchbox and exercise books
			var stuff := [Color("f2c94c"), Color("6aae5a"), Color("f4f1e6"), Color("e04040"), Color("ff9ad0")]
			return {"dim": Vector2(rng.randf_range(4, 8), rng.randf_range(2, 5)),
					"col": BAG_BLUE if i < 3 else stuff[i % stuff.size()]}
		Kind.LOST_BOX:    # cardboard flaps, then odd gloves, a sock, a beanie, a water bottle
			var lost := [Color("e04040"), Color("3fbf5f"), Color("e8c23a"), Color("8a5ac8"), Color("4ab8e8")]
			return {"dim": Vector2(rng.randf_range(6, 12), 2) if i < 5 else Vector2(rng.randf_range(3, 6), rng.randf_range(3, 5)),
					"col": CARDBOARD if i < 5 else lost[i % lost.size()]}
		Kind.EXTINGUISHER:
			return {"dim": Vector2(rng.randf_range(3, 6), rng.randf_range(3, 6)),
					"col": EXT_RED if i % 3 else Color("2a2a30")}
		Kind.BRICKS:
			return {"dim": Vector2(7, 3) if i % 4 else Vector2(3, 2),
					"col": BRICK if i % 3 else BRICK.darkened(0.25)}
		Kind.SNOWMAN:     # clumps of snow, the carrot, the coal eyes, the scarf and the hat
			var bits := [Color("f08a2a"), Color("1e1820"), Color("d83a34"), Color("2a2a30")]
			return {"dim": Vector2(rng.randf_range(3, 6), rng.randf_range(3, 5)) if i >= 4 else Vector2(4, 3),
					"col": bits[i] if i < 4 else (SNOW if i % 2 else SNOW_SHADE)}
		Kind.PRESENT:     # wrapping paper and ribbon
			return {"dim": Vector2(rng.randf_range(4, 8), rng.randf_range(2, 5)),
					"col": GIFT_GOLD if i % 3 == 0 else GIFT_RED}
		Kind.TREE:        # baubles, then sprigs of needles and clumps of snow
			var baubles := [Color("d83a34"), Color("f2c94c"), Color("4aa8ff"), Color("c8c8d8"), Color("ff8ad8")]
			if i < 5:
				return {"dim": Vector2(4, 4), "col": baubles[i]}
			return {"dim": Vector2(rng.randf_range(5, 10), rng.randf_range(2, 4)),
					"col": (NEEDLES if i % 3 else NEEDLES.lightened(0.2)) if i % 4 else SNOW}
		Kind.CONE:        # the orange shell in bits and the white band
			return {"dim": Vector2(rng.randf_range(3, 5), rng.randf_range(2, 4)), "col": Color.WHITE if i == 0 else CONE_ORANGE}
		Kind.FIRE_BASKET: # iron bars, then glowing logs and embers
			if i < 5:
				return {"dim": Vector2(rng.randf_range(6, 10), 2), "col": IRON}
			return {"dim": Vector2(rng.randf_range(3, 6), rng.randf_range(2, 3)),
					"col": [Color("ffcf4a"), Color("ff7a2a"), Color("5a3a24")][i % 3]}
		Kind.SLEDGE:      # slats and runners, then wrapping paper
			if i < 7:
				return {"dim": Vector2(rng.randf_range(8, 14), 2), "col": SLED_WOOD if i % 3 else Color("c4cad0")}
			return {"dim": Vector2(rng.randf_range(4, 7), rng.randf_range(2, 4)),
					"col": [GIFT_RED, Color("3f8a3c"), GIFT_GOLD][i % 3]}
		_:
			return {"dim": Vector2(rng.randf_range(3, 5), rng.randf_range(2, 4)),
					"col": POT_CLAY if i % 3 else Color("5a3a24")}


func _update_debris(delta: float) -> void:
	var floor_y := size.y / 2.0
	var span := Vector2(floor_span.x - global_position.x, floor_span.y - global_position.x)
	for c in _chunks:
		c.life -= delta
		c.v.y += DEBRIS_GRAVITY * delta
		c.p += c.v * delta
		c.rot += c.spin * delta
		var rest: float = floor_y - c.dim.y / 2.0
		if c.p.y > rest and c.p.x > span.x and c.p.x < span.y and c.p.y < rest + 10.0:
			c.p.y = rest
			c.v.y = -absf(c.v.y) * 0.3 if absf(c.v.y) > 60.0 else 0.0
			c.v.x *= 0.6
			c.spin *= 0.5
	_chunks = _chunks.filter(func(c: Dictionary) -> bool: return c.life > 0.0)
	_debris.queue_redraw()


func _paint_debris() -> void:
	for c in _chunks:
		var fade := clampf(c.life / 0.4, 0.0, 1.0)
		_debris.draw_set_transform(c.p, c.rot)
		var r := Rect2(-c.dim / 2.0, c.dim)
		_debris.draw_rect(r.grow(0.75), Color(SuburbArt.OUTLINE, fade))
		_debris.draw_rect(r, Color(c.col, fade))
	_debris.draw_set_transform(Vector2.ZERO)


# --- Art ----------------------------------------------------------------------------

var _wobble := 0.0   # how far the prop leans to the side right now, shaking from a hit


func _paint() -> void:
	_wobble = sin(Time.get_ticks_msec() / 18.0) * _shake * 2.0
	_art.draw_set_transform(Vector2(_wobble, 0), _wobble * 0.02)
	# A soft contact shadow on the floor.
	_art.draw_rect(Rect2(-size.x / 2.0 + 2, size.y / 2.0 - 1, size.x - 4, 3), Color(0.1, 0.08, 0.2, 0.25))
	var r := Rect2(-size / 2.0, size)
	var wear := 1.0 - hp / max_hp
	match kind:
		Kind.CRATE: _paint_crate(r, wear)
		Kind.BIN: _paint_bin(r, wear)
		Kind.FENCE: _paint_fence(r, wear)
		Kind.POT: _paint_pot(r, wear)
		Kind.SCHOOLBAG: _paint_bag(r, wear)
		Kind.LOST_BOX: _paint_lost_box(r, wear)
		Kind.EXTINGUISHER: _paint_extinguisher(r, wear)
		Kind.BRICKS: _paint_bricks(r, wear)
		Kind.SNOWMAN: _paint_snowman(r, wear)
		Kind.PRESENT: _paint_present(r, wear)
		Kind.CONE: _paint_cone(r, wear)
		Kind.FIRE_BASKET: _paint_fire_basket(r, wear)
		Kind.SLEDGE: _paint_sledge(r, wear)
	if _flash > 0.0:
		_art.draw_rect(r, Color(1, 1, 1, 0.6))
	_art.draw_set_transform(Vector2.ZERO)


func _paint_crate(r: Rect2, wear: float) -> void:
	var ink := SuburbArt.OUTLINE
	_art.draw_rect(r, ink)
	var inner := r.grow(-1)
	_art.draw_rect(inner, CRATE_WOOD)
	for k in [1, 2]:   # planks
		var y: float = inner.position.y + inner.size.y * k / 3.0
		_art.draw_rect(Rect2(inner.position.x, y, inner.size.x, 1), CRATE_WOOD.darkened(0.35))
	_art.draw_rect(Rect2(inner.position, Vector2(inner.size.x, 2)), CRATE_WOOD.lightened(0.2))
	# The frame and the diagonal brace.
	_art.draw_rect(Rect2(inner.position, Vector2(3, inner.size.y)), CRATE_WOOD.darkened(0.2))
	_art.draw_rect(Rect2(inner.end.x - 3, inner.position.y, 3, inner.size.y), CRATE_WOOD.darkened(0.2))
	_art.draw_line(inner.position + Vector2(3, inner.size.y - 1), inner.position + Vector2(inner.size.x - 3, 1),
			CRATE_WOOD.darkened(0.2), 3.0)
	_art.draw_line(inner.position + Vector2(3, inner.size.y - 1), inner.position + Vector2(inner.size.x - 3, 1),
			CRATE_WOOD.darkened(0.45), 1.0)
	_paint_cracks(r, wear, ink)


func _paint_bin(r: Rect2, wear: float) -> void:
	var ink := SuburbArt.OUTLINE
	var lid_h := 4.0
	var body := Rect2(r.position.x + 1, r.position.y + lid_h, r.size.x - 2, r.size.y - lid_h)
	var taper := 2.0
	var pts := PackedVector2Array([body.position, Vector2(body.end.x, body.position.y),
			Vector2(body.end.x - taper, body.end.y), Vector2(body.position.x + taper, body.end.y)])
	SuburbArt.poly(_art, pts, BIN_METAL, ink)
	var x := body.position.x + 4
	while x < body.end.x - 3:   # ridges
		_art.draw_rect(Rect2(x, body.position.y + 2, 1, body.size.y - 4), BIN_METAL.darkened(0.25))
		x += 4.0
	_art.draw_rect(Rect2(body.position.x + 1, body.position.y + 1, 2, body.size.y - 3), BIN_METAL.lightened(0.25))
	# Dents as it takes a beating.
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed
	for i in int(wear * 5.0):
		var p := Vector2(rng.randf_range(body.position.x + 2, body.end.x - 6), rng.randf_range(body.position.y + 3, body.end.y - 6))
		_art.draw_rect(Rect2(p, Vector2(4, 3)), BIN_METAL.darkened(0.4))
	# The lid tilts open a little more with every hit.
	var tilt := -wear * 0.5 * _hit_dir
	_art.draw_set_transform(Vector2(0, r.position.y + lid_h), tilt)
	SuburbArt.box(_art, Rect2(-r.size.x / 2.0, -lid_h, r.size.x, lid_h), BIN_METAL.lightened(0.15), ink)
	SuburbArt.box(_art, Rect2(-3, -lid_h - 2, 6, 3), BIN_METAL.darkened(0.2), ink)
	_art.draw_set_transform(Vector2.ZERO)


func _paint_fence(r: Rect2, wear: float) -> void:
	var col: Color = SPECS[Kind.FENCE].color
	var shade := col.darkened(0.25)
	var ink := SuburbArt.OUTLINE
	# Two posts and two rails.
	for x in [r.position.x, r.end.x - 4]:
		SuburbArt.box(_art, Rect2(x, r.position.y - 1, 4, r.size.y + 1), shade, ink)
	for y in [r.position.y + r.size.y * 0.3, r.position.y + r.size.y * 0.7]:
		_art.draw_rect(Rect2(r.position.x + 4, y, r.size.x - 8, 2), shade.darkened(0.15))
	# The pickets: some get knocked loose (lean over) or snap off as it wears down.
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed
	var x := r.position.x + 5
	while x < r.end.x - 6:
		var fate := rng.randf()
		if fate < wear * 0.6:
			x += 5.0
			continue   # snapped off
		var lean := (rng.randf_range(0.2, 0.5) * _hit_dir) if fate < wear else 0.0
		_art.draw_set_transform(Vector2(x + 1.5, r.end.y), lean)
		var h := r.size.y
		var pts := PackedVector2Array([Vector2(-1.5, 0), Vector2(-1.5, -h + 2), Vector2(0, -h), Vector2(1.5, -h + 2),
				Vector2(1.5, 0)])
		SuburbArt.poly(_art, pts, col, shade.darkened(0.3))
		_art.draw_set_transform(Vector2.ZERO)
		x += 5.0


func _paint_pot(r: Rect2, wear: float) -> void:
	var ink := SuburbArt.OUTLINE
	# A little flowering plant.
	var top := r.position.y + 4
	for a in [-0.6, 0.0, 0.6]:
		var tip := Vector2(r.get_center().x + a * 9.0, top - 8.0 + absf(a) * 4.0)
		_art.draw_line(Vector2(r.get_center().x, top), tip, Color("3f7a32"), 2.0)
		_art.draw_circle(tip, 2.5, Color("5f9e3e"))
	_art.draw_circle(Vector2(r.get_center().x, top - 9), 2.5, Color("ff7a9a"))
	_art.draw_circle(Vector2(r.get_center().x, top - 9), 1.0, Color("ffd34a"))
	# The pot: a rim and a tapered body.
	var pts := PackedVector2Array([Vector2(r.position.x + 1, top), Vector2(r.end.x - 1, top),
			Vector2(r.end.x - 3, r.end.y), Vector2(r.position.x + 3, r.end.y)])
	SuburbArt.poly(_art, pts, POT_CLAY, ink)
	SuburbArt.box(_art, Rect2(r.position.x, r.position.y + 1, r.size.x, 4), POT_CLAY.lightened(0.15), ink)
	_paint_cracks(Rect2(r.position.x + 2, top, r.size.x - 4, r.end.y - top), wear, ink)


## A kid's backpack slumped on the floor: blue, a yellow reflector strip and a dangling keychain.
func _paint_bag(r: Rect2, wear: float) -> void:
	var ink := SuburbArt.OUTLINE
	var body := Rect2(r.position.x + 1, r.position.y + 3, r.size.x - 2, r.size.y - 3)
	SuburbArt.box(_art, body, BAG_BLUE, ink)
	_art.draw_arc(Vector2(r.get_center().x, r.position.y + 4), 4, PI, TAU, 8, ink, 1.5)   # the handle loop
	SuburbArt.box(_art, Rect2(body.position.x + 2, body.position.y + 8, body.size.x - 4, 7), BAG_BLUE.darkened(0.2), ink)
	_art.draw_rect(Rect2(body.position.x + 1, body.position.y + 3, body.size.x - 2, 1), Color("f2e84c"))
	_art.draw_rect(Rect2(body.position.x + 3, body.position.y + 9, body.size.x - 6, 1), Color("d8dee4"))   # the zip
	# The front pocket gapes open as it takes hits.
	if wear > 0.3:
		_art.draw_rect(Rect2(body.position.x + 3, body.position.y + 10, body.size.x - 6, 2.0 + wear * 2.0), Color("1a2240"))
	_art.draw_line(Vector2(body.end.x - 2, body.position.y + 9), Vector2(body.end.x + 1, body.position.y + 14), ink, 1.0)
	_art.draw_circle(Vector2(body.end.x + 1, body.position.y + 15), 1.5, Color("ff6a9a"))


## A cardboard "GEVONDEN VOORWERPEN" box, a glove and a scarf sticking out of the top.
func _paint_lost_box(r: Rect2, wear: float) -> void:
	var ink := SuburbArt.OUTLINE
	_art.draw_line(Vector2(r.position.x + 6, r.position.y + 1), Vector2(r.position.x + 4, r.position.y - 4), Color("e04040"), 3.0)
	_art.draw_circle(Vector2(r.end.x - 8, r.position.y), 3, Color("3fbf5f"))
	SuburbArt.box(_art, r, CARDBOARD, ink)
	_art.draw_rect(Rect2(r.position.x + 1, r.position.y + 1, r.size.x - 2, 2), CARDBOARD.lightened(0.2))
	_art.draw_rect(Rect2(r.get_center().x - 1, r.position.y + 1, 2, r.size.y - 2), Color("d8c49a"))   # tape
	var label := Rect2(r.position.x + 3, r.position.y + 7, r.size.x - 6, 9)
	_art.draw_rect(label, Color("f4f1e6"))
	# Too small for the font's smallest size: written twice as big on a half-size canvas.
	_art.draw_set_transform(label.get_center() + Vector2(_wobble, 0), _wobble * 0.02, Vector2(0.5, 0.5))
	SuburbArt.sign_text(_art, Rect2(-label.size + Vector2(1, 0), label.size * 2.0 - Vector2(2, 0)), PackedStringArray(["GEVONDEN", "VOORWERPEN"]), ink, 8)
	_art.draw_set_transform(Vector2(_wobble, 0), _wobble * 0.02)
	_paint_cracks(r, wear, CARDBOARD.darkened(0.45))


## A red fire extinguisher: a black hose and nozzle, a pressure gauge whose needle drops as it gets dented.
func _paint_extinguisher(r: Rect2, wear: float) -> void:
	var ink := SuburbArt.OUTLINE
	var body := Rect2(r.position.x, r.position.y + 6, r.size.x, r.size.y - 6)
	SuburbArt.box(_art, body, EXT_RED, ink)
	_art.draw_rect(Rect2(body.position.x + 1, body.position.y + 1, 2, body.size.y - 2), EXT_RED.lightened(0.3))
	_art.draw_rect(Rect2(body.position.x + 1, body.position.y + 8, body.size.x - 2, 6), Color("f4f1e6"))   # the label
	_art.draw_rect(Rect2(body.position.x + 2, body.position.y + 10, body.size.x - 4, 1), EXT_RED)
	SuburbArt.box(_art, Rect2(r.get_center().x - 2, r.position.y + 2, 4, 5), Color("2a2a30"), ink)   # the valve
	SuburbArt.box(_art, Rect2(r.get_center().x - 1, r.position.y, 6, 2), Color("2a2a30"), ink)       # the handle
	var gauge := Vector2(r.get_center().x - 3, r.position.y + 4)
	_art.draw_circle(gauge, 2.0, Color("f4f1e6"))
	_art.draw_line(gauge, gauge + Vector2.from_angle(-PI * 0.8 + PI * 0.6 * (1.0 - wear)) * 2.0, Color("d8312c"), 1.0)
	_art.draw_polyline(PackedVector2Array([Vector2(r.get_center().x + 2, r.position.y + 4),
			Vector2(r.end.x + 3, r.position.y + 8), Vector2(r.end.x + 2, r.position.y + 18)]), Color("1a1a1e"), 1.5)
	# Hissing foam leaks out once it's badly dented.
	if wear > 0.5 and int(Time.get_ticks_msec() / 90) % 2 == 0:
		_art.draw_circle(Vector2(r.end.x + 2, r.position.y + 19), 1.5, Color("f4f8ff"))
	_paint_cracks(body, wear, ink)


## A chunk of the old brick ruins on the playground: rough courses of bricks, a few missing.
func _paint_bricks(r: Rect2, wear: float) -> void:
	var ink := SuburbArt.OUTLINE
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed
	var top := PackedVector2Array([r.position + Vector2(0, 5), r.position + Vector2(5, 1), r.position + Vector2(12, 3),
			r.position + Vector2(20, 0), Vector2(r.end.x - 3, r.position.y + 4), Vector2(r.end.x, r.position.y + 8),
			r.end, Vector2(r.position.x, r.end.y)])
	SuburbArt.poly(_art, top, Color("8a7466"), ink)   # mortar
	var y := r.position.y + 2.0
	var row := 0
	while y < r.end.y - 1.0:
		var x := r.position.x + (0.0 if row % 2 else -3.0)
		while x < r.end.x:
			var b := Rect2(x + 0.5, y + 0.5, 6, 3).intersection(r.grow(-1))
			if b.size.x > 1.0 and Geometry2D.is_point_in_polygon(b.position + Vector2(1, 1), top) \
					and rng.randf() > wear * 0.35:
				_art.draw_rect(b, BRICK.darkened(rng.randf_range(-0.1, 0.25)))
			x += 7.0
		y += 4.0
		row += 1
	_paint_cracks(r, wear, ink)


## A snowman: two snowballs, coal eyes, a carrot nose, a red scarf and a little black hat. Hits knock chunks off.
func _paint_snowman(r: Rect2, wear: float) -> void:
	var ink := SuburbArt.OUTLINE
	var cx := r.get_center().x
	var base := Vector2(cx, r.end.y - 9)
	var head := Vector2(cx, r.position.y + 13)
	for ball: Array in [[base, 9.5], [head, 6.5]]:
		_art.draw_circle(ball[0], ball[1] + 1.0, ink)
		_art.draw_circle(ball[0], ball[1], SNOW)
		_art.draw_circle(ball[0] + Vector2(2, 2), ball[1] * 0.6, Color(SNOW_SHADE, 0.6))
	# Bites taken out of it as it's hit.
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed
	for i in int(wear * 5.0):
		var at := base + Vector2.from_angle(rng.randf_range(-PI, 0.3)) * 9.0
		_art.draw_circle(at, 2.5, Color("a8c4dc"))
	_art.draw_rect(Rect2(cx - 3, base.y - 6, 1.5, 1.5), ink)   # coal buttons
	_art.draw_rect(Rect2(cx - 3, base.y - 1, 1.5, 1.5), ink)
	_art.draw_rect(Rect2(head.x - 3, head.y - 2, 1.5, 1.5), ink)
	_art.draw_rect(Rect2(head.x + 1.5, head.y - 2, 1.5, 1.5), ink)
	SuburbArt.poly(_art, PackedVector2Array([head + Vector2(0, 0), head + Vector2(7, 1.5), head + Vector2(0, 2)]),
			Color("f08a2a"), ink)
	SuburbArt.box(_art, Rect2(head.x - 7, head.y + 5, 14, 3), Color("d83a34"), ink)   # the scarf
	SuburbArt.box(_art, Rect2(head.x - 6, head.y + 6, 3, 7), Color("d83a34"), ink)
	SuburbArt.box(_art, Rect2(head.x - 6, head.y - 7, 12, 2), Color("2a2a30"), ink)   # the hat
	SuburbArt.box(_art, Rect2(head.x - 4, head.y - 13, 8, 6), Color("2a2a30"), ink)
	# Twig arms.
	_art.draw_line(base + Vector2(-8, -5), base + Vector2(-15, -12), Color("5a3a24"), 1.0)
	_art.draw_line(base + Vector2(8, -5), base + Vector2(15, -11), Color("5a3a24"), 1.0)


## A Christmas present: red paper, a gold ribbon and a bow. The paper tears as it's hit.
func _paint_present(r: Rect2, wear: float) -> void:
	var ink := SuburbArt.OUTLINE
	var box := Rect2(r.position.x, r.position.y + 4, r.size.x, r.size.y - 4)
	SuburbArt.box(_art, box, GIFT_RED, ink)
	for k in 3:   # little white stars on the paper
		_art.draw_rect(Rect2(box.position.x + 3 + k * 5, box.position.y + 3 + (k % 2) * 6, 1, 1), Color.WHITE)
	_art.draw_rect(Rect2(box.get_center().x - 1.5, box.position.y, 3, box.size.y), GIFT_GOLD)
	_art.draw_rect(Rect2(box.position.x, box.get_center().y - 1, box.size.x, 3), GIFT_GOLD)
	var bow := Vector2(box.get_center().x, box.position.y)
	SuburbArt.poly(_art, PackedVector2Array([bow, bow + Vector2(-6, -4), bow + Vector2(-5, 1)]), GIFT_GOLD, ink)
	SuburbArt.poly(_art, PackedVector2Array([bow, bow + Vector2(6, -4), bow + Vector2(5, 1)]), GIFT_GOLD, ink)
	_paint_cracks(box, wear, GIFT_RED.darkened(0.5))


## An orange traffic cone with a white reflective band; it tips over further with every knock.
func _paint_cone(r: Rect2, wear: float) -> void:
	var ink := SuburbArt.OUTLINE
	_art.draw_set_transform(Vector2(0, r.end.y), wear * 0.5 * _hit_dir)
	SuburbArt.box(_art, Rect2(-r.size.x / 2.0 - 1, -2, r.size.x + 2, 2), CONE_ORANGE.darkened(0.2), ink)
	SuburbArt.poly(_art, PackedVector2Array([Vector2(-r.size.x / 2.0 + 0.5, -2), Vector2(-1, -r.size.y),
			Vector2(1, -r.size.y), Vector2(r.size.x / 2.0 - 0.5, -2)]), CONE_ORANGE, ink)
	_art.draw_rect(Rect2(-2.5, -r.size.y * 0.6, 5, 1.5), Color.WHITE)
	_art.draw_set_transform(Vector2.ZERO)


## A vuurkorf: a round iron basket of bars on three legs, logs burning in it, flames licking up and a warm glow.
func _paint_fire_basket(r: Rect2, wear: float) -> void:
	var ink := SuburbArt.OUTLINE
	var t := Time.get_ticks_msec() / 1000.0
	var bowl := Rect2(r.position.x, r.position.y + 6, r.size.x, 9)
	# The glow on the snow around it, and the flames (shorter as it gets battered).
	var c := Vector2(r.get_center().x, bowl.position.y)
	_art.draw_circle(c, 22.0 + sin(t * 7.0) * 1.5, Color(1.0, 0.6, 0.2, 0.12))
	_art.draw_circle(c, 13.0, Color(1.0, 0.7, 0.3, 0.14))
	var flame := 1.0 - wear * 0.5
	for k in 3:
		var fx := c.x - 4.0 + k * 4.0
		var h := (9.0 + sin(t * 11.0 + k * 2.1) * 2.5 + (2.0 if k == 1 else 0.0)) * flame
		var sway := sin(t * 6.0 + k) * 1.5
		_art.draw_colored_polygon(PackedVector2Array([Vector2(fx - 3, c.y + 2), Vector2(fx + sway, c.y - h),
				Vector2(fx + 3, c.y + 2)]), Color("ff7a2a"))
		_art.draw_colored_polygon(PackedVector2Array([Vector2(fx - 1.5, c.y + 2), Vector2(fx + sway * 0.6, c.y - h * 0.6),
				Vector2(fx + 1.5, c.y + 2)]), Color("ffd84a"))
	# Sparks drifting up.
	for k in 2:
		var life := fmod(t * 0.9 + k * 0.5, 1.0)
		_art.draw_rect(Rect2(c.x - 3.0 + k * 6.0 + sin(t * 3.0 + k) * 3.0, c.y - 6.0 - life * 16.0, 1, 1),
				Color(1.0, 0.8, 0.3, 1.0 - life))
	# Three legs.
	for lx: float in [bowl.position.x + 2, r.get_center().x, bowl.end.x - 2]:
		_art.draw_line(Vector2(lx, bowl.end.y - 1), Vector2(lx + (lx - r.get_center().x) * 0.3, r.end.y), IRON, 2.0)
	# The basket: glowing coals behind a cage of bars.
	SuburbArt.poly(_art, PackedVector2Array([bowl.position, Vector2(bowl.end.x, bowl.position.y),
			Vector2(bowl.end.x - 3, bowl.end.y), Vector2(bowl.position.x + 3, bowl.end.y)]), Color("c8401a"), ink)
	_art.draw_rect(Rect2(bowl.position.x + 2, bowl.position.y + 1, bowl.size.x - 4, 2), Color("ffb03a"))
	var x := bowl.position.x + 2.0
	while x < bowl.end.x - 1.0:
		_art.draw_line(Vector2(x, bowl.position.y), Vector2(x + (r.get_center().x - x) * 0.2, bowl.end.y), IRON, 1.5)
		x += 3.5
	_art.draw_rect(Rect2(bowl.position.x - 1, bowl.position.y - 1, bowl.size.x + 2, 2), IRON)
	_art.draw_rect(Rect2(bowl.position.x + 2, bowl.end.y - 1, bowl.size.x - 4, 1.5), IRON)
	_paint_cracks(bowl, wear, Color("1a1416"))


## An old wooden sledge with curled runners, piled with presents and tied down with a red rope.
func _paint_sledge(r: Rect2, wear: float) -> void:
	var ink := SuburbArt.OUTLINE
	var deck_y := r.end.y - 5.0
	# The presents on top: a red one, a green one and a small gold one.
	SuburbArt.box(_art, Rect2(r.position.x + 4, r.position.y + 2, 10, deck_y - r.position.y - 2), GIFT_RED, ink)
	_art.draw_rect(Rect2(r.position.x + 8, r.position.y + 2, 2, deck_y - r.position.y - 2), GIFT_GOLD)
	SuburbArt.box(_art, Rect2(r.position.x + 14, r.position.y + 5, 9, deck_y - r.position.y - 5), Color("3f8a3c"), ink)
	_art.draw_rect(Rect2(r.position.x + 14, r.position.y + 8, 9, 1.5), Color("f4f1e6"))
	SuburbArt.box(_art, Rect2(r.position.x + 23, r.position.y + 7, 5, deck_y - r.position.y - 7), GIFT_GOLD, ink)
	_art.draw_line(Vector2(r.position.x + 3, r.position.y + 6), Vector2(r.end.x - 2, deck_y - 1), Color("d83a34"), 1.0)
	# The slatted deck, the struts and the steel-shod runners curling up at the front.
	SuburbArt.box(_art, Rect2(r.position.x + 1, deck_y, r.size.x - 4, 2.5), SLED_WOOD, ink)
	for sx: float in [r.position.x + 4, r.get_center().x, r.end.x - 7]:
		_art.draw_rect(Rect2(sx, deck_y + 2.5, 2, 2), SLED_WOOD.darkened(0.3))
	_art.draw_line(Vector2(r.position.x, r.end.y - 0.5), Vector2(r.end.x - 4, r.end.y - 0.5), Color("c4cad0"), 1.5)
	_art.draw_arc(Vector2(r.end.x - 4, r.end.y - 3.5), 3.0, -PI * 0.5, PI * 0.5, 6, Color("c4cad0"), 1.5)
	_art.draw_rect(Rect2(r.position.x + 2, deck_y - 1, r.size.x - 6, 1), SNOW)
	_paint_cracks(Rect2(r.position.x + 1, r.position.y + 2, r.size.x - 4, r.size.y - 2), wear, ink)


## Dark cracks that grow in from the edges as the prop's HP drops. The same cracks every time (seeded), they
## only get longer and more numerous, so each hit visibly adds to the damage.
func _paint_cracks(r: Rect2, wear: float, ink: Color) -> void:
	if wear <= 0.05:
		return
	const CRACKS := 3
	const STEPS := 5
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed
	var inner := r.grow(-1.0)
	for i in CRACKS:
		# Start on an edge (left, right or top) and zigzag toward the middle.
		var p: Vector2
		match i % 3:
			0: p = Vector2(inner.position.x, rng.randf_range(inner.position.y, inner.end.y))
			1: p = Vector2(inner.end.x, rng.randf_range(inner.position.y, inner.end.y))
			_: p = Vector2(rng.randf_range(inner.position.x, inner.end.x), inner.position.y)
		var pts := PackedVector2Array([p])
		for s in STEPS:
			var toward := (inner.get_center() - p).normalized()
			p += toward * rng.randf_range(3.0, 5.0) + toward.orthogonal() * rng.randf_range(-3.0, 3.0)
			pts.append(p.clamp(inner.position, inner.end))
		# Crack i shows up once wear passes i / CRACKS and grows to full length.
		var grown := clampf((wear - float(i) / CRACKS) * CRACKS * 1.5, 0.0, 1.0)
		var shown := int(round(grown * STEPS)) + 1
		if shown < 2:
			continue
		pts = pts.slice(0, shown)
		var lit := pts.duplicate()
		for k in lit.size():
			lit[k] += Vector2(0.75, 0.75)
		_art.draw_polyline(lit, Color(1, 1, 1, 0.35), 1.0)   # a lit edge makes it read as a split, not a line
		_art.draw_polyline(pts, ink, 1.5)
