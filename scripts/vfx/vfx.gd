class_name Vfx
extends Node2D
## Short-lived effects drawn with shapes: anime impact bursts in the attacker's colour, flying sparks,
## comic-book words ("POW!", "BONK!"), dust puffs, landing shockwaves, launch streaks, the big KO blast
## and victory confetti. Spawn them with the static helpers; each frees itself.
## Effects run on game time, so a hit-stop freezes the burst on its brightest frame.

enum Kind { BURST, DUST, STREAK, KO, RING, SNAP, SPARKS, WORD, SHOCKWAVE, AIR_RING, CONFETTI, SMOKE, FLASH, CLAWS,
		LIGHTNING, GHOST, NOTES, SPLINTERS, CHOMP, FUR, FANGS }

const INK := Color("1e1820")
const GRAVITY := 520.0
const CONFETTI_COLORS := [Color("f2c94c"), Color("ff5a5f"), Color("4ab8ff"), Color("5fd068"), Color("c77dff"),
		Color("ffffff")]
## Comic words for hits, by how hard the hit was.
const LIGHT_WORDS := ["POW!", "BAM!", "WHAP!"]
const HEAVY_WORDS := ["WHAM!", "KAPOW!", "SMASH!", "THWACK!"]
const NOTE_COLORS := [Color("ffe14d"), Color("ff7eb6"), Color("6fd6ff"), Color("8cf27a"), Color("ffffff")]

var kind := Kind.BURST
var color := Color.WHITE
var strength := 1.0
var direction := Vector2.RIGHT
var life := 0.3
var word := ""
var _t := 0.0
var _seed := 0
var _puffs: Array[Vector4] = []   # dust/smoke: x, y, vx, vy (in local space)
## Particles (sparks, confetti): position + velocity + (rotation, spin, size, colour index).
var _particles: Array[Dictionary] = []
var front := false                # snap: groin (true) or butt (false)
var follow: Fighter = null        # snap: stays on this fighter's butt / groin while they fly
var _dodge := Vector2.ZERO        # word bubbles: eased offset that keeps the bubble off every face
var _target := Vector2.ZERO       # lightning: where the bolt ends (local)
var _polys: Array[PackedVector2Array] = []   # afterimage: the body's silhouette (local)


static func burst(parent: Node, at: Vector2, col: Color, power: float) -> void:
	var fx := _make(parent, Kind.BURST, at, col, 0.22 + power * 0.04)
	fx.strength = clampf(power, 0.3, 4.0)
	fx.rotation = randf() * TAU
	fx.z_index = 20
	var ring := _make(parent, Kind.RING, at, col, 0.25)
	ring.strength = fx.strength
	ring.z_index = 19
	sparks(parent, at, col, 5 + int(power * 4.0), 140.0 + power * 60.0)


## Bright sparks spraying out of a hit and falling with gravity.
static func sparks(parent: Node, at: Vector2, col: Color, count: int, speed: float, dir := Vector2.ZERO) -> void:
	var fx := _make(parent, Kind.SPARKS, at, col, 0.45)
	fx.z_index = 21
	for i in count:
		var a := randf() * TAU
		var v := Vector2.from_angle(a) * speed * randf_range(0.4, 1.0)
		if dir != Vector2.ZERO:
			v = (dir.normalized().rotated(randf_range(-0.7, 0.7))) * speed * randf_range(0.5, 1.2)
		v.y -= speed * 0.25
		fx._particles.append({"p": Vector2.ZERO, "v": v, "w": randf_range(0.6, 1.0)})


## A comic-book word in a spiky bubble that pops up and drifts. Pass "" for a random hit word.
static func comic_word(parent: Node, at: Vector2, text: String, fill: Color, heavy := false) -> void:
	if text == "":
		text = (HEAVY_WORDS if heavy else LIGHT_WORDS).pick_random()
	var fx := _make(parent, Kind.WORD, at + Vector2(randf_range(-6, 6), -10), fill, 0.7 if heavy else 0.5)
	fx.word = text
	fx.strength = 1.25 if heavy else 0.9
	fx.direction = Vector2(randf_range(-1, 1), 0)
	fx.z_index = 26


static func dust(parent: Node, at: Vector2, amount: int, spread := 1.0) -> void:
	var fx := _make(parent, Kind.DUST, at, Color("efe6d2"), 0.45)
	fx.z_index = 5
	for i in amount:
		var side := -1.0 if i % 2 == 0 else 1.0
		fx._puffs.append(Vector4(side * randf_range(0, 3), randf_range(-1, 1),
				side * randf_range(25, 70) * spread, randf_range(-30, -8)))


## A rolling cloud of smoke that rises (KO'd fighters, big slams).
static func smoke(parent: Node, at: Vector2, amount: int, col := Color("e8e2d6")) -> void:
	var fx := _make(parent, Kind.SMOKE, at, col, 0.8)
	fx.z_index = 18
	for i in amount:
		var a := randf() * TAU
		fx._puffs.append(Vector4(cos(a) * 3.0, sin(a) * 3.0, cos(a) * randf_range(20, 60), sin(a) * randf_range(10, 40) - 25.0))


## A little wisp of steam curling up (off a freshly towel-snapped bum): small smoke puffs that rise and sway.
## `back`: the direction (-1 or 1) behind the fighter, which the steam drifts toward.
static func steam(parent: Node, at: Vector2, back: float) -> void:
	var fx := _make(parent, Kind.SMOKE, at, Color("ffe8ec"), 0.55)
	fx.z_index = 18
	fx.strength = 0.32
	fx._puffs.append(Vector4(0.0, 0.0, back * randf_range(45, 70), randf_range(-45, -25)))


## A flat ring that sweeps out along the ground from a hard landing.
static func shockwave(parent: Node, at: Vector2, power: float) -> void:
	var fx := _make(parent, Kind.SHOCKWAVE, at, Color("fff6dc"), 0.35)
	fx.strength = power
	fx.z_index = 4


## A puff ring under the feet for a mid-air jump.
static func air_ring(parent: Node, at: Vector2, col: Color) -> void:
	var fx := _make(parent, Kind.AIR_RING, at, col, 0.3)
	fx.z_index = 6


static func streak(parent: Node, at: Vector2, velocity: Vector2, col: Color) -> void:
	var fx := _make(parent, Kind.STREAK, at, col, 0.18)
	fx.direction = velocity
	fx.z_index = -3


## A blast at the edge of the screen where a fighter flew out. `toward` points back into the arena.
static func ko_blast(parent: Node, at: Vector2, toward: Vector2, col: Color) -> void:
	var fx := _make(parent, Kind.KO, at, col, 0.7)
	fx.direction = toward.normalized()
	fx.z_index = 30
	sparks(parent, at, col.lightened(0.3), 18, 320.0, toward)
	sparks(parent, at, Color.WHITE, 10, 260.0, toward)


## Confetti raining from the top of the screen for the round winner.
static func confetti(parent: Node, view: Rect2, count := 70, tint := Color.TRANSPARENT) -> void:
	var fx := _make(parent, Kind.CONFETTI, view.position, Color.WHITE, 3.2)
	fx.z_index = 35
	for i in count:
		var col: Color = CONFETTI_COLORS.pick_random()
		if tint.a > 0.0 and i % 3 == 0:
			col = tint
		# Two confetti cannons fire up from the bottom corners.
		var left := i % 2 == 0
		fx._particles.append({
			"p": Vector2(0.0 if left else view.size.x, view.size.y + 4.0),
			"v": Vector2(randf_range(60, 260) * (1.0 if left else -1.0), randf_range(-380, -200)),
			"r": randf() * TAU, "s": randf_range(-9, 9), "w": randf_range(2.0, 3.5), "c": col,
			"f": randf() * TAU})


## A towel cracking on a butt or a groin: whip-crack lines, a comic "THWAP!" / "OOF!" bubble
## popping up above the spot, and (groin only) little stars of pain.
static func towel_snap(parent: Node, victim: Fighter, dir: Vector2, groin: bool) -> void:
	var fx := _make(parent, Kind.SNAP, victim.pelvis_point(groin), Color.WHITE, 0.75)
	fx.direction = dir
	fx.front = groin
	fx.follow = victim
	fx.z_index = 25


## Three claw slashes raking down and forward (a cat's scratch).
static func claws(parent: Node, at: Vector2, col: Color, dir: Vector2) -> void:
	var fx := _make(parent, Kind.CLAWS, at, col, 0.4)
	fx.direction = Vector2(signf(dir.x) if dir.x != 0.0 else 1.0, 0.0)
	fx.z_index = 22


## A pair of cartoon jaws that snap shut on `at`, then wobble and fade (a cat's bite).
static func chomp(parent: Node, at: Vector2, col: Color, dir: Vector2, size := 1.0) -> void:
	var fx := _make(parent, Kind.CHOMP, at, col, 0.38)
	fx.direction = Vector2(signf(dir.x) if dir.x != 0.0 else 1.0, 0.0)
	fx.strength = size
	fx.z_index = 23


## A tiger's bite: four long icy fangs slam shut through `at` from above and below, leave two glowing
## crescent bite marks and a frosty flash, then the marks crack apart and fade (Snowball's snow tiger).
static func fangs(parent: Node, at: Vector2, col: Color, dir: Vector2, size := 1.0) -> void:
	var fx := _make(parent, Kind.FANGS, at, col, 0.5)
	fx.direction = Vector2(signf(dir.x) if dir.x != 0.0 else 1.0, 0.0)
	fx.strength = size
	fx.z_index = 24
	sparks(parent, at, col, int(8 * size), 220.0 * size)
	sparks(parent, at, Color.WHITE, int(5 * size), 160.0 * size, dir)


## Tufts of fur knocked loose by a scratch: they pop out and then drift down, swaying like feathers.
static func fur(parent: Node, at: Vector2, dir: Vector2, count: int) -> void:
	var fx := _make(parent, Kind.FUR, at, Color("f4efe8"), 0.9)
	fx.z_index = 21
	for i in count:
		var v := Vector2(dir.x * randf_range(30.0, 90.0), randf_range(-90.0, -30.0))
		fx._particles.append({"p": Vector2.ZERO, "v": v, "f": randf() * TAU, "r": randf() * TAU,
				"w": randf_range(1.6, 2.6)})


## A lightning bolt from `from` (high above) down to `to`, with a glow where it strikes. It flickers and re-forks.
static func lightning(parent: Node, from: Vector2, to: Vector2, col: Color, width := 1.0) -> void:
	var fx := _make(parent, Kind.LIGHTNING, from, col, 0.4)
	fx._target = to - from
	fx.strength = width
	fx.z_index = 32
	sparks(parent, to, col, 14, 260.0)
	sparks(parent, to, Color.WHITE, 8, 200.0, Vector2.UP)


## A fading copy of a fighter's silhouette left behind (Kai's speedrun dash).
static func afterimage(parent: Node, f: Fighter, col: Color) -> void:
	var fx := _make(parent, Kind.GHOST, Vector2.ZERO, col, 0.28)
	fx.z_index = -1
	for part: RigidBody2D in f.parts.values():
		var collision := part.get_child(0) as CollisionShape2D
		var xform := (parent as Node2D).get_global_transform().affine_inverse() * collision.global_transform
		fx._polys.append(xform * f._shape_polygon(collision.shape))


## Music notes popping out of `at` and floating up, wiggling (a guitar strum).
static func notes(parent: Node, at: Vector2, count := 3) -> void:
	var fx := _make(parent, Kind.NOTES, at, Color.WHITE, 1.1)
	fx.z_index = 24
	for i in count:
		fx._particles.append({"p": Vector2(randf_range(-4, 4), randf_range(-3, 3)),
				"v": Vector2(randf_range(-38, 38), randf_range(-70, -40)), "f": randf() * TAU,
				"c": NOTE_COLORS.pick_random(), "w": 1 if randf() < 0.5 else 2, "d": randf_range(0.0, 0.25)})


## A tooth or two knocked out, tumbling away with the blow.
static func teeth(parent: Node, at: Vector2, knockback: Vector2) -> void:
	var fx := _make(parent, Kind.SPLINTERS, at, Color("fffdf2"), 0.9)
	fx.z_index = 23
	for i in 2:
		fx._particles.append({"p": Vector2.ZERO, "v": Vector2(signf(knockback.x) * randf_range(50, 130), randf_range(-210, -130)),
				"r": randf() * TAU, "s": randf_range(-16, 16), "w": 2.6, "c": Color("fffdf2"), "f": 0.0})


## Chunks of a block of ice bursting off somebody.
static func shards(parent: Node, at: Vector2, count: int) -> void:
	var fx := _make(parent, Kind.SPLINTERS, at, Color("d8f4ff"), 0.9)
	fx.z_index = 23
	for i in count:
		fx._particles.append({"p": Vector2(randf_range(-8, 8), randf_range(-16, 14)),
				"v": Vector2(randf_range(-150, 150), randf_range(-240, -60)), "r": randf() * TAU, "s": randf_range(-14, 14),
				"w": randf_range(2.0, 4.5), "c": [Color("d8f4ff"), Color("9fdcff"), Color("ffffff")].pick_random(), "f": 0.0})


## Wooden splinters and a snapped string or two flying off a smashed guitar.
static func splinters(parent: Node, at: Vector2, col: Color, count: int) -> void:
	var fx := _make(parent, Kind.SPLINTERS, at, col, 0.9)
	fx.z_index = 23
	for i in count:
		var v := Vector2.from_angle(randf() * TAU) * randf_range(80, 220)
		v.y -= 120.0
		fx._particles.append({"p": Vector2.ZERO, "v": v, "r": randf() * TAU, "s": randf_range(-14, 14),
				"w": randf_range(1.5, 4.0), "c": col.darkened(randf_range(0.0, 0.35)), "f": 0.0})
	for i in 3:   # curly broken strings
		fx._particles.append({"p": Vector2.ZERO, "v": Vector2(randf_range(-90, 90), randf_range(-200, -120)),
				"r": randf() * TAU, "s": randf_range(-8, 8), "w": -1.0, "c": Color("e8e4dc"), "f": 0.0})


static func _make(parent: Node, k: Kind, at: Vector2, col: Color, duration: float) -> Vfx:
	var fx := Vfx.new()
	fx.kind = k
	fx.color = col
	fx.life = duration
	fx.position = at
	fx._seed = randi()
	if k == Kind.DUST or k == Kind.SMOKE:
		fx.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	parent.add_child(fx)
	return fx


func _process(delta: float) -> void:
	_t += delta
	if _t >= life:
		queue_free()
		return
	if follow and is_instance_valid(follow):
		position = follow.pelvis_point(front)
	match kind:
		Kind.DUST, Kind.SMOKE:
			var rise := -12.0 if kind == Kind.SMOKE else 0.0
			for i in _puffs.size():
				var p := _puffs[i]
				p.x += p.z * delta
				p.y += p.w * delta
				p.z *= 1.0 - 4.0 * delta
				p.w = p.w * (1.0 - 3.0 * delta) + rise * delta
				_puffs[i] = p
		Kind.SPARKS:
			for part in _particles:
				var v: Vector2 = part.v
				v.y += GRAVITY * delta
				v *= 1.0 - 1.5 * delta
				part.v = v
				part.p = (part.p as Vector2) + v * delta
		Kind.SPLINTERS:
			for part in _particles:
				var v: Vector2 = part.v
				v.y += GRAVITY * delta
				part.v = v
				part.p = (part.p as Vector2) + v * delta
				part.r = float(part.r) + float(part.s) * delta
		Kind.NOTES:
			for part in _particles:
				if _t < float(part.d):
					continue
				var v: Vector2 = part.v
				v *= 1.0 - 1.8 * delta
				v.y -= 12.0 * delta
				part.v = v
				part.f = float(part.f) + delta * 9.0
				part.p = (part.p as Vector2) + (v + Vector2(cos(float(part.f)) * 22.0, 0.0)) * delta
		Kind.FUR:
			for part in _particles:
				var v: Vector2 = part.v
				v.x *= 1.0 - 3.5 * delta
				v.y = minf(v.y + 200.0 * delta, 22.0)   # slow fall: fur floats
				part.v = v
				part.f = float(part.f) + delta * 7.0
				part.p = (part.p as Vector2) + Vector2(v.x + sin(float(part.f)) * 14.0, v.y) * delta
				part.r = sin(float(part.f)) * 0.8
		Kind.CONFETTI:
			for part in _particles:
				var v: Vector2 = part.v
				part.f = float(part.f) + delta * 5.0
				v.y = minf(v.y + 260.0 * delta, 60.0)
				v.x *= 1.0 - 1.6 * delta   # air drag: the paper slows and starts to flutter
				part.v = v
				var flutter := sin(float(part.f)) * 25.0 * clampf(v.y / 60.0, 0.0, 1.0)
				part.p = (part.p as Vector2) + Vector2(v.x + flutter, v.y) * delta
				part.r = float(part.r) + float(part.s) * delta
	queue_redraw()


func _draw() -> void:
	var k := _t / life   # 0 → 1 over the effect's life
	match kind:
		Kind.BURST:
			_draw_burst(k)
		Kind.RING:
			var r := (8.0 + 16.0 * strength) * ease(k, 0.4)
			draw_arc(Vector2.ZERO, r, 0, TAU, 24, Color(color, 1.0 - k), maxf(1.0, 3.0 * (1.0 - k)))
		Kind.DUST:
			for p in _puffs:
				var r := 4.0 * (1.0 - k) + 1.5
				_puff(Vector2(p.x, p.y), r + 1.2, Color(color, 1.0 - k * 0.9))
		Kind.SMOKE:
			for i in _puffs.size():
				var p := _puffs[i]
				var r := (3.0 + 6.0 * ease(k, 0.5) + (i % 3)) * strength
				var a := 1.0 - k
				_puff(Vector2(p.x, p.y), r + 1.2, Color(color, 0.95 * a))
		Kind.SPARKS:
			for part in _particles:
				var v: Vector2 = part.v
				var a := 1.0 - k
				var tail: Vector2 = v * 0.025 * float(part.w)
				draw_line(part.p, part.p - tail, Color(color, a), 2.0)
				draw_line(part.p, part.p - tail * 0.5, Color(1, 1, 0.9, a), 1.0)
		Kind.WORD:
			_draw_word(k)
		Kind.SHOCKWAVE:
			var w := (14.0 + 26.0 * strength) * ease(k, 0.35)
			var a := 1.0 - k
			draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.22))
			draw_arc(Vector2.ZERO, w, 0, TAU, 32, Color(color, 0.9 * a), 3.0 * a + 1.0)
			draw_arc(Vector2.ZERO, w * 0.7, 0, TAU, 32, Color(color, 0.4 * a), 1.5)
			draw_set_transform(Vector2.ZERO)
		Kind.AIR_RING:
			var a := 1.0 - k
			draw_set_transform(Vector2(0, 2.0 * k), 0.0, Vector2(1.0, 0.35))
			draw_arc(Vector2.ZERO, 5.0 + 12.0 * ease(k, 0.4), 0, TAU, 20, Color(1, 1, 1, a), 2.0 * a + 0.5)
			draw_arc(Vector2.ZERO, 3.0 + 8.0 * ease(k, 0.4), 0, TAU, 20, Color(color, 0.7 * a), 1.0)
			draw_set_transform(Vector2.ZERO)
		Kind.CONFETTI:
			var fade := clampf((1.0 - k) / 0.25, 0.0, 1.0)
			for part in _particles:
				var flip := absf(sin(part.f))   # the paper turning over as it flutters
				var col: Color = part.c
				col = col.darkened(0.3 * (1.0 - flip))
				draw_set_transform(part.p, part.r, Vector2(1.0, maxf(flip, 0.2)))
				draw_rect(Rect2(-part.w / 2.0, -1, part.w, 2), Color(col, fade))
			draw_set_transform(Vector2.ZERO)
		Kind.STREAK:
			var tail := -direction * 0.035
			draw_line(Vector2.ZERO, tail, Color(1, 1, 1, 0.8 * (1.0 - k)), 3.0 * (1.0 - k) + 1.0)
			draw_line(Vector2.ZERO, tail * 0.6, Color(color, 1.0 - k), 1.0)
		Kind.KO:
			_draw_ko(k)
		Kind.SNAP:
			_draw_snap(k)
		Kind.CLAWS:
			_draw_claws(k)
		Kind.CHOMP:
			_draw_chomp(k)
		Kind.FANGS:
			_draw_fangs(k)
		Kind.FUR:
			var fade := clampf((1.0 - k) / 0.4, 0.0, 1.0)
			for part in _particles:
				var w: float = part.w
				draw_set_transform(part.p, part.r, Vector2.ONE)
				# A little three-strand tuft.
				for j in 3:
					var a := Vector2((j - 1) * w * 0.5, 0)
					var b := a + Vector2((j - 1) * w * 0.6, -w * 1.6)
					draw_line(a, b, Color(INK, 0.6 * fade), 1.4)
					draw_line(a, b, Color(color, fade), 0.8)
			draw_set_transform(Vector2.ZERO)
		Kind.LIGHTNING:
			_draw_lightning(k)
		Kind.GHOST:
			for poly in _polys:
				draw_colored_polygon(poly, Color(color, 0.55 * (1.0 - k)))
		Kind.NOTES:
			for part in _particles:
				if _t < float(part.d):
					continue
				var pop := clampf((_t - float(part.d)) / 0.12, 0.0, 1.0)
				var fade := clampf((1.0 - k) / 0.35, 0.0, 1.0)
				draw_note(self, (part.p as Vector2).round(), int(part.w), Color(part.c, fade), 0.6 + 0.4 * pop,
						sin(float(part.f)) * 0.25)
		Kind.SPLINTERS:
			var fade := clampf((1.0 - k) / 0.3, 0.0, 1.0)
			for part in _particles:
				draw_set_transform(part.p, part.r, Vector2.ONE)
				if float(part.w) < 0.0:   # a curly snapped string
					var pts := PackedVector2Array()
					for i in 8:
						pts.append(Vector2(i * 1.2 - 4.0, sin(i * 1.6) * 1.5))
					draw_polyline(pts, Color(part.c, fade), 0.6)
				else:
					var w: float = part.w
					draw_rect(Rect2(-w / 2.0 - 0.5, -1.2, w + 1.0, 2.4), Color(INK, fade))
					draw_rect(Rect2(-w / 2.0, -0.7, w, 1.4), Color(part.c, fade))
			draw_set_transform(Vector2.ZERO)


## A cartoon puff: one textured quad (they all batch into a single draw call) with a soft ink rim, a shaded belly and
## a lit top.
func _puff(at: Vector2, r: float, col: Color) -> void:
	draw_texture_rect(_puff_texture(), Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0), false, col)


static var _puff_tex: ImageTexture

static func _puff_texture() -> ImageTexture:
	if _puff_tex == null:
		var n := 64
		var image := Image.create_empty(n, n, true, Image.FORMAT_RGBA8)
		for y in n:
			for x in n:
				var p := (Vector2(x, y) + Vector2(0.5, 0.5)) / (n * 0.5) - Vector2.ONE
				var d := p.length()
				var shade := lerpf(1.0, 0.72, smoothstep(0.35, 0.95, (p + Vector2(0.28, 0.32)).length()))
				var col := Color(shade, shade * 0.98, minf(shade * 1.04, 1.0))
				col = col.lerp(Color(0.32, 0.26, 0.32), smoothstep(0.8, 0.9, d))
				col.a = 1.0 - smoothstep(0.93, 1.0, d)
				image.set_pixel(x, y, col)
		image.generate_mipmaps()
		_puff_tex = ImageTexture.create_from_image(image)
	return _puff_tex


func _draw_lightning(k: float) -> void:
	var fade := 1.0 - k
	if k > 0.25 and fmod(_t, 0.08) < 0.03:
		return   # flicker
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed + int(_t * 25.0)   # re-jag the bolt a few times while it lasts
	var length := _target.length()
	var dir := _target / maxf(length, 1.0)
	var side := dir.orthogonal()
	var pts := PackedVector2Array([Vector2.ZERO])
	var steps := maxi(6, int(length / 16.0))
	for i in range(1, steps):
		var along := float(i) / steps
		pts.append(_target * along + side * rng.randf_range(-9.0, 9.0) * strength)
	pts.append(_target)
	# A fork or two splitting off the main bolt.
	for f in 2:
		var at := rng.randi_range(1, steps - 2)
		var fork := PackedVector2Array([pts[at]])
		var p := pts[at]
		for j in 3:
			p += (dir + side * rng.randf_range(-1.2, 1.2)).normalized() * rng.randf_range(8.0, 16.0)
			fork.append(p)
		draw_polyline(fork, Color(color, 0.7 * fade), 2.0)
		draw_polyline(fork, Color(1, 1, 1, fade), 0.8)
	draw_polyline(pts, Color(color, 0.35 * fade), 9.0 * strength)
	draw_polyline(pts, Color(color, fade), 4.0 * strength)
	draw_polyline(pts, Color(1, 1, 1, fade), 1.8 * strength)
	draw_circle(_target, 16.0 * strength * (1.0 - k * 0.5), Color(color, 0.45 * fade))
	draw_circle(_target, 8.0 * strength * (1.0 - k), Color(1, 1, 1, fade))


func _draw_claws(k: float) -> void:
	var grow := minf(k * 6.0, 1.0)
	var fade := clampf((1.0 - k) / 0.5, 0.0, 1.0)
	var along := Vector2(direction.x * 0.75, 1.0).normalized()
	var across := Vector2(-along.y, along.x)
	for i in 3:
		var a := across * (i - 1) * 3.4 - along * (7.0 - absf(i - 1) * 1.5)
		var b := a + along * (14.0 - absf(i - 1) * 3.0) * grow
		draw_line(a, b, Color(INK, fade), 3.2)
		draw_line(a, b, Color(color, fade), 2.0)
		draw_line(a.lerp(b, 0.2), b, Color(1, 1, 1, fade), 0.8)


func _draw_chomp(k: float) -> void:
	var s := strength
	var close := ease(clampf(k / 0.28, 0.0, 1.0), 2.4)   # slow open, then SNAP
	var gap := lerpf(9.0, 0.0, close) * s
	var shake := 0.0
	if k > 0.28:
		shake = sin(k * 90.0) * (1.0 - k) * 1.5   # a wobble on the clamp
	var fade := clampf((1.0 - k) / 0.35, 0.0, 1.0)
	var pop := 1.0 + 0.25 * maxf(0.0, 1.0 - absf(k - 0.3) / 0.08)   # swells at the moment of the bite
	draw_set_transform(Vector2(shake, 0), 0.0, Vector2(direction.x, 1.0) * pop)
	var half := 7.0 * s
	var teeth := 4
	for jaw: float in [-1.0, 1.0]:   # -1 = upper jaw, 1 = lower: the gums first, the teeth over both
		var edge := jaw * gap * 0.5
		var gum := PackedVector2Array()
		for i in 9:
			var a := PI * i / 8.0
			gum.append(Vector2(-half * cos(a), edge + jaw * 4.0 * s * sin(a)))
		draw_colored_polygon(gum, Color(color, fade))
		gum.append(gum[0])
		draw_polyline(gum, Color(INK, fade), 1.2)
	for jaw: float in [-1.0, 1.0]:
		var edge := jaw * gap * 0.5
		var width := 2.0 * half / teeth
		var shift := 0.0 if jaw < 0.0 else width * 0.5   # the rows interlock when the jaws shut
		for i in (teeth if jaw < 0.0 else teeth - 1):
			var x0 := -half + shift + width * i
			var x1 := x0 + width
			var tooth := PackedVector2Array([Vector2(x0, edge), Vector2(x1, edge),
					Vector2((x0 + x1) * 0.5, edge - jaw * 3.0 * s)])
			draw_colored_polygon(tooth, Color(1, 1, 1, fade))
			tooth.append(tooth[0])
			draw_polyline(tooth, Color(INK, fade), 0.8)
	draw_set_transform(Vector2.ZERO)


func _draw_fangs(k: float) -> void:
	var s := strength
	var snap := ease(clampf(k / 0.18, 0.0, 1.0), 2.8)   # the fangs drive in fast
	var fade := clampf((1.0 - k) / 0.45, 0.0, 1.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(direction.x, 1.0))
	# The frosty flash where the jaws meet.
	var flash := maxf(0.0, 1.0 - absf(k - 0.18) / 0.14)
	draw_circle(Vector2.ZERO, 16.0 * s * (0.6 + flash * 0.6), Color(color, 0.35 * flash))
	draw_circle(Vector2.ZERO, 7.0 * s * flash, Color(1, 1, 1, 0.9 * flash))
	# Two crescent bite marks, glowing once the fangs have met, then cracking apart.
	if k > 0.15:
		var split := ease(clampf((k - 0.3) / 0.7, 0.0, 1.0), 0.5) * 5.0 * s
		for jaw: float in [-1.0, 1.0]:
			var centre := Vector2(0, -jaw * (6.0 * s + split))
			var start := 0.25 * PI if jaw < 0.0 else 1.25 * PI
			draw_arc(centre, 9.0 * s, start, start + 0.5 * PI, 12, Color(INK, fade), 4.2 * s)
			draw_arc(centre, 9.0 * s, start, start + 0.5 * PI, 12, Color(color, fade), 2.8 * s)
			draw_arc(centre, 9.0 * s, start + 0.1, start + 0.5 * PI - 0.1, 10, Color(1, 1, 1, fade), 1.0 * s)
	# The fangs: two up, two down, long and curved, sliding in and lingering a moment before fading.
	var fang_fade := clampf((0.55 - k) / 0.25, 0.0, 1.0)
	if fang_fade > 0.0:
		for jaw: float in [-1.0, 1.0]:   # -1 = upper (comes down), 1 = lower (comes up)
			var travel := (1.0 - snap) * 14.0 * s * jaw
			for side: float in [-1.0, 1.0]:
				var root := Vector2(side * 5.5 * s, jaw * 10.0 * s + travel)
				var tip := Vector2(side * 4.0 * s + 1.5 * s, jaw * 1.0 * s + travel)
				var bulge := Vector2(side * 2.4 * s, 0)
				var fang := PackedVector2Array([root - bulge, root + bulge,
						tip.lerp(root + bulge, 0.35) + Vector2(1.2 * s, 0), tip])
				draw_colored_polygon(fang, Color(Color.WHITE.lerp(color, 0.25), fang_fade))
				fang.append(fang[0])
				draw_polyline(fang, Color(INK, fang_fade), 1.1)
				draw_line(root.lerp(tip, 0.15) - bulge * 0.4, root.lerp(tip, 0.7), Color(1, 1, 1, fang_fade), 0.8)
	draw_set_transform(Vector2.ZERO)


## A comic word bubble that pops (overshoots, settles), drifts up, then fades.
func _draw_word(k: float) -> void:
	var fade := clampf((1.0 - k) / 0.35, 0.0, 1.0)
	var pop := minf(k * 7.0, 1.0)
	var scale_k := (1.0 + 0.4 * sin(pop * PI) if pop < 1.0 else 1.0) * pop * strength
	var centre := Vector2(direction.x * 8.0 * k, -12.0 * k)
	centre = _clear_of_faces(centre, word, maxf(scale_k, 0.6 * strength))
	_word_bubble(centre, word, color, scale_k, fade, -0.15 + direction.x * 0.1)


## Half the size of a word bubble at scale 1 (spikes included).
static func _bubble_half(text: String) -> Vector2:
	var w := SuburbArt.heading_font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
	return Vector2(w * 0.5 + 8.0, 10.0) * 1.15


## Moves a word bubble (local `centre`) so it covers no fighter's face: up over the head or out to the side,
## whichever is the shorter push. The push is eased so the bubble slides instead of jumping.
func _clear_of_faces(centre: Vector2, text: String, scale_k: float) -> Vector2:
	var half := _bubble_half(text) * maxf(scale_k, 0.3)
	var at := centre + _dodge
	for pass_i in 2:   # a second pass in case the first push landed on another face
		for node in get_tree().get_nodes_in_group("fighters"):
			var f := node as Fighter
			if f == null or not f.alive:
				continue
			var face := to_local(f.face_point())
			var r := f.face_radius() + 2.0
			var d := at - face
			if absf(d.x) >= half.x + r or absf(d.y) >= half.y + r:
				continue
			var up := (face.y - r - half.y) - at.y
			var side_sign := signf(d.x) if absf(d.x) > 0.5 else (signf(direction.x) if direction.x != 0.0 else 1.0)
			var side := face.x + side_sign * (r + half.x) - at.x
			if absf(up) <= absf(side):
				at.y += up
			else:
				at.x += side
	var want := at - centre
	_dodge = want if _dodge == Vector2.ZERO else _dodge.lerp(want, 0.35)
	return centre + _dodge


func _word_bubble(centre: Vector2, text: String, fill: Color, scale_k: float, fade: float, tilt: float) -> void:
	var font := SuburbArt.heading_font()
	var size := 9
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var bubble := PackedVector2Array()
	var spikes := 14
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed
	for i in spikes * 2:
		var a := TAU * i / (spikes * 2)
		var r := Vector2(w * 0.5 + 8.0, 10.0) * (rng.randf_range(1.0, 1.15) if i % 2 == 0 else 0.72)
		bubble.append(centre + Vector2(cos(a) * r.x, sin(a) * r.y) * scale_k)
	draw_colored_polygon(bubble, Color(INK, fade))
	var inner := PackedVector2Array()
	for p in bubble:
		inner.append(centre + (p - centre) * 0.86)
	draw_colored_polygon(inner, Color(fill, fade))
	if scale_k > 0.4:
		draw_set_transform(centre, tilt, Vector2.ONE * scale_k)
		var pos := Vector2(-w * 0.5, size * 0.35)
		draw_string_outline(font, pos + Vector2(1, 1), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 3, Color(INK, fade))
		draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 3, Color(INK, fade))
		draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(1, 1, 1, fade))
		draw_set_transform(Vector2.ZERO)


## The towel snap. The crack lines flash out from the spot in the first quarter; the word bubble
## pops (overshoots, settles) and drifts up, then fades.
func _draw_snap(k: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed
	var fade := clampf((1.0 - k) / 0.35, 0.0, 1.0)
	# Crack lines: short zig-zags fanning back along the towel's direction.
	var crack := clampf(1.0 - k * 4.0, 0.0, 1.0)
	if crack > 0.0:
		for i in 5:
			var a := direction.angle() + PI + rng.randf_range(-1.1, 1.1)
			var d := Vector2.from_angle(a)
			var n := d.orthogonal() * rng.randf_range(-2.0, 2.0)
			var l := rng.randf_range(8.0, 14.0) * (1.4 - crack * 0.4)
			var pts := PackedVector2Array([d * 3.0, d * l * 0.5 + n, d * l])
			draw_polyline(pts, Color(1, 1, 1, crack), 1.5)
		draw_circle(Vector2.ZERO, 5.0 * crack, Color(1, 1, 0.85, crack))
	# Steam curling up off a stung bum.
	if not front:
		for i in 3:
			var x := (i - 1) * 3.5
			var rise := k * 14.0 + i * 2.0
			var wisp := PackedVector2Array()
			for j in 4:
				var y := -2.0 - rise - j * 2.5
				wisp.append(Vector2(x + sin(k * 12.0 + j * 1.6 + i) * 1.3, y))
			draw_polyline(wisp, Color(1, 1, 1, fade * 0.8), 1.0)
	# Pain stars circling the groin.
	if front:
		for i in 3:
			var a := TAU * i / 3.0 + k * 9.0
			var p := Vector2(cos(a) * 9.0, sin(a) * 3.5 - 4.0)
			draw_star(self, p, 2.5, Color("ffe14d", fade))
	var pop := minf(k * 6.0, 1.0)
	var scale_k := (1.0 + 0.35 * sin(pop * PI) if pop < 1.0 else 1.0) * pop
	var centre := Vector2(direction.x * 6.0, -16.0 - 10.0 * k)
	centre = _clear_of_faces(centre, "OOF!" if front else "THWAP!", maxf(scale_k, 0.6))
	_word_bubble(centre, "OOF!" if front else "THWAP!", Color("ff5a5f" if front else "ffd23f"), scale_k, fade,
			-0.12 * signf(direction.x if direction.x != 0.0 else 1.0))


## A music note: one (♪) or two joined (♫), inked, at `at` (its head), tilted by `tilt`.
static func draw_note(ci: CanvasItem, at: Vector2, heads: int, col: Color, size := 1.0, tilt := 0.0) -> void:
	ci.draw_set_transform(at, tilt, Vector2.ONE * size)
	var ink := Color(INK, col.a)
	var xs := [0.0] if heads == 1 else [0.0, 4.5]
	for x: float in xs:
		ci.draw_set_transform(at + Vector2(x, 0).rotated(tilt) * size, tilt - 0.35, Vector2(1.35, 1.0) * size)
		ci.draw_circle(Vector2.ZERO, 2.0, ink)
		ci.draw_circle(Vector2.ZERO, 1.3, col)
	ci.draw_set_transform(at, tilt, Vector2.ONE * size)
	for x: float in xs:
		ci.draw_line(Vector2(x + 1.6, -0.5), Vector2(x + 1.6, -8.0), ink, 1.6)
		ci.draw_line(Vector2(x + 1.6, -0.5), Vector2(x + 1.6, -7.5), col, 0.7)
	if heads == 1:   # the flag
		ci.draw_polyline(PackedVector2Array([Vector2(1.6, -8), Vector2(4.2, -5.8), Vector2(3.6, -3.6)]), ink, 1.6)
		ci.draw_polyline(PackedVector2Array([Vector2(1.6, -8), Vector2(4.2, -5.8), Vector2(3.6, -3.6)]), col, 0.7)
	else:   # the beam
		ci.draw_line(Vector2(1.6, -8), Vector2(6.1, -8), ink, 2.4)
		ci.draw_line(Vector2(1.6, -8), Vector2(6.1, -8), col, 1.1)
	ci.draw_set_transform(Vector2.ZERO)


static func draw_star(ci, at: Vector2, r: float, col: Color, outline := false) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		pts.append(at + Vector2.from_angle(-PI / 2.0 + TAU * i / 10.0) * (r if i % 2 == 0 else r * 0.45))
	if outline:
		var big := PackedVector2Array()
		for p in pts:
			big.append(at + (p - at) * 1.45)
		ci.draw_colored_polygon(big, Color(INK, col.a))
	ci.draw_colored_polygon(pts, col)


## A spiky starburst: an outer ring of spikes in the fighter's colour, a white core, and speed lines.
func _draw_burst(k: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed
	var grow := 0.6 + 0.6 * ease(k, 0.3)
	var fade := 1.0 - k * k
	var size := (7.0 + 4.0 * strength) * grow
	var spikes := 10
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	var ink := PackedVector2Array()
	for i in spikes * 2:
		var a := TAU * i / (spikes * 2)
		var r := size * (rng.randf_range(1.1, 1.6) if i % 2 == 0 else 0.45)
		outer.append(Vector2.from_angle(a) * r)
		ink.append(Vector2.from_angle(a) * (r + 1.5))
		inner.append(Vector2.from_angle(a) * r * 0.55)
	if k < 0.5:
		draw_colored_polygon(ink, Color(INK, fade * 0.8))   # a thin ink edge, comic style
	draw_colored_polygon(outer, Color(color, fade))
	draw_colored_polygon(inner, Color(1, 1, 0.9, fade))
	# The very first frame is a solid white flash disc.
	if k < 0.15:
		draw_circle(Vector2.ZERO, size * 0.9, Color(1, 1, 1, 1.0 - k / 0.15))
	# speed lines shooting outward
	for i in 6 + int(strength * 2):
		var dir := Vector2.from_angle(rng.randf() * TAU)
		var from := dir * size * (1.2 + k * 1.5)
		draw_line(from, from + dir * size * 0.9 * (1.0 - k), Color(color.lightened(0.4), fade), 1.0)


## The KO blast: a wide fan of light in the fighter's colour bursting back into the arena from the edge.
func _draw_ko(k: float) -> void:
	var fade := 1.0 - k
	var length := 220.0 * ease(minf(k * 2.5, 1.0), 0.3)
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed
	var base := direction.angle()
	for i in 9:
		var a := base + rng.randf_range(-0.55, 0.55)
		var w := rng.randf_range(0.03, 0.09)
		var l := length * rng.randf_range(0.5, 1.0)
		var pts := PackedVector2Array([Vector2.ZERO, Vector2.from_angle(a - w) * l, Vector2.from_angle(a + w) * l])
		draw_colored_polygon(pts, Color(color, 0.85 * fade))
	var core := PackedVector2Array([Vector2.ZERO, Vector2.from_angle(base - 0.18) * length * 0.7,
			Vector2.from_angle(base) * length * 0.85, Vector2.from_angle(base + 0.18) * length * 0.7])
	draw_colored_polygon(core, Color(1, 1, 1, fade))
	draw_circle(Vector2.ZERO, 26.0 * (1.0 - k * 0.5), Color(1, 1, 0.9, fade))
	draw_circle(Vector2.ZERO, 34.0 * (1.0 - k * 0.3), Color(color, 0.5 * fade))
	# Expanding double ring.
	var r := 20.0 + 90.0 * ease(k, 0.3)
	draw_arc(Vector2.ZERO, r, 0, TAU, 40, Color(1, 1, 1, fade), 4.0 * fade + 1.0)
	draw_arc(Vector2.ZERO, r * 0.75, 0, TAU, 40, Color(color, fade), 2.0)
