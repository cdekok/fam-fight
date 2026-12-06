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

const PROP_LAYER := 8
const HURT_MARGIN := 6.0        # the hurtbox reaches this far past the solid shape
const CRASH_SPEED := 380.0      # a fighter flung into the prop this fast smashes it (running tops out at ~170) ...
const CRASH_DAMAGE := 0.1       # ... for this much damage per px/s
const CRASH_CARRY := 0.75       # if that breaks it, the fighter flies on through at this share of their speed
const THROW_DAMAGE := 2.0       # a thrown weapon does this many times its throw damage
const DEBRIS_LIFE := 1.6
const DEBRIS_GRAVITY := 900.0

enum Kind { CRATE, BIN, FENCE, POT }

const SPECS := {
	Kind.CRATE: {"dim": Vector2(24, 24), "hp": 40.0, "word": "CRASH!", "color": Color("c8935a"),
			"hit": "clunk", "break": "crack", "loot": 0.6},
	Kind.BIN: {"dim": Vector2(18, 26), "hp": 30.0, "word": "CLANG!", "color": Color("9aa3ad"),
			"hit": "bonk", "break": "clatter", "loot": 0.0},
	Kind.FENCE: {"dim": Vector2(30, 18), "hp": 20.0, "word": "SNAP!", "color": Color("f4f1e6"),
			"hit": "crack", "break": "crack", "loot": 0.0},
	Kind.POT: {"dim": Vector2(14, 14), "hp": 8.0, "word": "SMASH!", "color": Color("c8643c"),
			"hit": "clatter", "break": "clatter", "loot": 0.0},
}

const CRATE_WOOD := Color("c8935a")
const BIN_METAL := Color("9aa3ad")
const POT_CLAY := Color("c8643c")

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


## A prop of `kind` standing on the floor at `base` (the middle of its bottom edge).
static func make(prop_kind: Kind, base: Vector2, owner_level: Level) -> Destructible:
	var prop := Destructible.new()
	prop.kind = prop_kind
	prop.level = owner_level
	prop.size = SPECS[prop_kind].dim
	prop.position = base - Vector2(0, prop.size.y / 2.0)
	return prop


func _ready() -> void:
	collision_layer = Fighter.WORLD_LAYER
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


# --- Taking damage --------------------------------------------------------------

## A fighter's punch or kick landed on it (the same hook Kai's BOOM crate uses).
func struck(by: Fighter, dir: Vector2, move: Dictionary) -> void:
	damage(by.stats.punch_damage * float(move.get("damage", 1.0)), dir, by)


## `dir` is the direction of the blow (it decides which way the bits fly).
func damage(amount: float, dir: Vector2, _by: Node = null) -> void:
	if broken or amount <= 0.0:
		return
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
	Audio.play_at(spec.hit, at, -3.0, 0.85 if kind == Kind.CRATE else 1.0)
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
		_drop_loot()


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


## Put it back together for a new round.
func restore() -> void:
	broken = false
	hp = max_hp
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
	if not _chunks.is_empty():
		_update_debris(delta)


# --- Debris -----------------------------------------------------------------------

func _spawn_debris(dir: Vector2) -> void:
	_chunks.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed + Time.get_ticks_msec()
	var push := Vector2(signf(dir.x) if absf(dir.x) > 0.01 else _hit_dir, 0.0) * minf(dir.length(), 600.0) * 0.25
	var count := {Kind.CRATE: 12, Kind.BIN: 12, Kind.FENCE: 7, Kind.POT: 8}[kind] as int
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

func _paint() -> void:
	var wobble := sin(Time.get_ticks_msec() / 18.0) * _shake * 2.0
	_art.draw_set_transform(Vector2(wobble, 0), wobble * 0.02)
	# A soft contact shadow on the floor.
	_art.draw_rect(Rect2(-size.x / 2.0 + 2, size.y / 2.0 - 1, size.x - 4, 3), Color(0.1, 0.08, 0.2, 0.25))
	var r := Rect2(-size / 2.0, size)
	var wear := 1.0 - hp / max_hp
	match kind:
		Kind.CRATE: _paint_crate(r, wear)
		Kind.BIN: _paint_bin(r, wear)
		Kind.FENCE: _paint_fence(r, wear)
		Kind.POT: _paint_pot(r, wear)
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
