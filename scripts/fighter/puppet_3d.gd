class_name Puppet3D
extends Node2D
## Draws a fighter as a little 3D toy instead of 2D cut-outs. The physics stay 2D: every frame each body part's
## Art node (its 2D transform, with the facing flip and the squash) is copied onto a 3D part built from rounded
## primitives, cel-shaded and ink-edged (toon.gdshader). The fighter is rendered in its own SubViewport, centred
## on the torso, at a bit over the screen's own resolution (following the window size and the camera zoom) with
## MSAA, and shown in the level with a smooth ink outline (puppet_smooth.gdshader), so the 2D camera, z order,
## shake and zoom all work as before. Each part turns a little toward the camera (a 3/4 view), so you see faces
## and chests instead of flat profiles. The faces are built from parts too (eyes, brows, mouth) and change with
## the fighter's expression (PuppetFace). PuppetMotion adds the acting: planted feet, weight, follow-through. Hair, skirts and
## drawstrings hang on springs (_loose). Settings.fighters_3d switches between this and the 2D sprites.

const TOON := preload("res://scripts/fighter/toon.gdshader")
const SMOOTH := preload("res://scripts/fighter/puppet_smooth.gdshader")
const EXTENT := 150.0      # game units of the world the viewport sees (a square, centred on the torso)
const SUPERSAMPLE := 1.4   # render texels per screen pixel: a little over 1 keeps it sharp when filtered down
const MAX_TEXELS := 1800   # the render never gets bigger than this square (extreme close-ups)
const MIN_DENSITY := 1.0   # ... or smaller than this many texels per game unit
const OUTLINE := 0.45      # the outer ink outline, in game units
const HALO := 0.55         # the light edge outside it, in the player's colour
const INK_UNITS := 0.32    # each part's own ink edge, in game units per unit of a material's "ink"
const CROP_MARGIN := 27.0  # how far hair, ears, hands and shoes stick out from the parts' centres, at body scale 1
const VIEW_STEP := 15.0     # the render's size goes in steps of this many game units ...
const VIEW_PAD := 2.0       # ... with room for the outline shader to look around
const SHRINK_MSEC := 1000   # ... and get smaller only when this long didn't need them
const TURN := 0.6          # radians: how far each part turns toward the camera
const HEAD_TURN := 0.9     # ... and the head a bit more, so both eyes show
const INK := Color("18141c")
const MOUTH_INSIDE := Color("5a1e24")
const TONGUE := Color("e0606e")
const SWEAT := Color("8fd3ff")
const BACK_SHADE := 0.86   # the limbs on the far side are a little darker, like the 2D art
## A cat with her fur on end: how much bigger each part gets.
const PUFFS := {"Torso": Vector3(1.1, 1.4, 1.35), "Head": Vector3(1.15, 1.15, 1.15), "Tail1": Vector3(2.0, 1.1, 2.0),
		"Tail2": Vector3(2.4, 1.15, 2.4)}
const FLASH_MSEC := 45        # real time
static var _mesh_cache := {}

var fighter: Fighter
var _viewport: SubViewport
var _camera: Camera3D
var _sprite: Sprite2D
var _pixels: ShaderMaterial
var _density := 3.0
var _texels := 1.0          # per game unit: _density, rounded so that EXTENT is a whole number of them
var _view := Vector2.ZERO   # the size of the part of EXTENT that is rendered, in game units
var _recent := Vector2.ZERO # the most it needed since _recent_from: what it shrinks to
var _recent_from := 0
## Off: always renders the whole EXTENT with the torso in the middle (for the tools that use the render itself).
var tight := true
var _nodes := {}                       # part name -> Node3D
var _materials: Array[ShaderMaterial] = []
var _mat_cache := {}
var _motion: PuppetMotion
var _feet := {}                        # side -> the foot's Node3D, turning at the ankle
var _fists := {}                       # side -> the fist's Node3D
var _hang: Array[Dictionary] = []      # things on springs (see _loose)
var _cat := false
var _eyes: Array[Dictionary] = []
var _brows: Array[Dictionary] = []
var _mouth := {}
var _jaw: Node3D             # the chin and the mouth: drops open
var _cheeks: Array[Dictionary] = []
var _neck: Node3D            # only seen when a hit stretches it
var _loser: Node3D           # the finger and thumb of the L on the forehead: only seen during that taunt
var _prop: Node3D            # what a taunt needs: a slipper, a paintbrush, handlebars, a football, the gleam on a bald head
var _ears: Array[Dictionary] = []
var _claws: Array[Node3D] = []
var _sweat: Node3D
var _welt: Node3D
var _hips: Node3D             # what swells and jiggles when a towel snaps the butt
var _hips_scale := Vector3.ONE
var _welt_mat: ShaderMaterial
var _welt_age := -1.0         # seconds since the butt got snapped (-1: no welt)
var _sick := 0.0              # how green the face is (a hit in the groin, or Mom's UNOX soup)
var _last_welt_time := 0.0
var _acting: PuppetFace
var _facing := 0
var _flash := -1.0
var _hits_flashed := 0
var _hit_at := 0
var _grey := -1.0
var _scorch := -1.0
var _wet := -1.0
var _tufts: Array[Dictionary] = []     # hair that sticks out, and where it hangs when wet: {node, dry, wet}
var _strands: Array[Node3D] = []       # wet hair plastered over the forehead: only seen when soaked
var _t := 0.0
var _reach := Rect2()       # around the parts' centres
var _movers: Array[Node3D] = []         # every node that ever moves or hides (for the replay)
var _light := Vector3(-0.5, 0.8, 0.6)
var _ambient := Color.WHITE
var _rim := Color(1.0, 0.96, 0.82)
var _rim_strength := 0.35


func _init(owner_fighter: Fighter) -> void:
	fighter = owner_fighter
	name = "Puppet3D"


func _ready() -> void:
	_cat = fighter is CatFighter
	_motion = PuppetMotion.new(fighter)
	top_level = true
	var level: Level = fighter.get_parent().get("level") if fighter.get_parent() else null
	if level:
		_light = Vector3(level.light_dir.x, -level.light_dir.y, 0.9).normalized()
		_ambient = level.ambient
		_rim = level.rim_color
		_rim_strength = level.rim_strength
	# Rendered at about the screen's resolution (see _update_resolution), anti-aliased.
	_density = Fighter.SPRITE_DENSITY
	_viewport = SubViewport.new()
	_viewport.transparent_bg = true
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_viewport)
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.size = EXTENT
	_camera.near = 1.0
	_camera.far = 400.0
	_camera.position = Vector3(0, 0, 200)
	_viewport.add_child(_camera)
	if _cat and fighter.stats.fur_pattern == "tiger":
		_build_tiger()
	elif _cat:
		_build_cat()
	else:
		_build_human()
	_acting = PuppetFace.new(fighter, _motion)
	_acting.eyes = _eyes
	_acting.brows = _brows
	_acting.mouth = _mouth
	_acting.jaw = _jaw
	_acting.cheeks = _cheeks
	_acting.ears = _ears
	_acting.sweat = _sweat
	_sprite = Sprite2D.new()
	_sprite.texture = _viewport.get_texture()
	_sprite.centered = false
	_sprite.region_enabled = true
	_sprite.scale = Vector2.ONE / _density
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_pixels = ShaderMaterial.new()
	_pixels.shader = SMOOTH
	_pixels.set_shader_parameter("ink", INK)
	_pixels.set_shader_parameter("halo", Color(fighter.color.lightened(0.55), 0.8))
	Settings.graphics_changed.connect(_apply_quality)
	_apply_quality()
	_sprite.material = _pixels
	add_child(_sprite)
	z_as_relative = true
	_apply_density()
	_sync(0.0)


func _process(delta: float) -> void:
	_t += delta
	_sync(delta)


func _apply_quality() -> void:
	_viewport.msaa_3d = Viewport.MSAA_4X if Settings.effects == "high" else Viewport.MSAA_2X


# --- Following the 2D body --------------------------------------------------------

func _sync(delta: float) -> void:
	if fighter.torso == null or not is_instance_valid(fighter.torso):
		return
	var shown := fighter.is_visible_in_tree()
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if shown else SubViewport.UPDATE_DISABLED
	if not shown:
		return
	_update_resolution()
	# Snap the centre to the viewport's texel grid, so the sprite never gets resampled between texels.
	var anchor := (fighter.torso.global_position * _density).round() / _density
	global_position = anchor
	if not fighter.is_frozen():   # (frozen solid: caught in the middle of whatever they were doing)
		_motion.update(delta)
	var off := fighter.torso.global_position - anchor
	var mirror := Transform3D(Basis.from_scale(Vector3(_motion.side, 1, 1)), Vector3(off.x, -off.y, 0))
	var reach := Rect2()          # the parts' centres, to crop the sprite to the body
	for part_name: String in _nodes:
		if not _motion.pose.has(part_name):
			continue
		var at: Transform3D = mirror * (_motion.pose[part_name] as Transform3D)
		if _cat and (fighter as CatFighter).puff() > 0.0 and PUFFS.has(part_name):
			at.basis = at.basis.scaled_local(Vector3.ONE.lerp(PUFFS[part_name], (fighter as CatFighter).puff()))
		(_nodes[part_name] as Node3D).transform = at
		reach = reach.expand(Vector2(at.origin.x, -at.origin.y))
	for side: String in _feet:
		(_feet[side] as Node3D).rotation.z = _motion.ankles[side]
		(_fists[side] as Node3D).scale = Vector3.ONE * (1.0 + 0.3 * float(_motion.fists[side]))
	_update_loose(delta)
	_reach = reach
	_crop(reach)
	_acting.update(delta)
	if _neck:
		_neck.visible = _motion.neck_out() > 1.0
	if _loser:
		_loser.visible = _motion._dancing() > 0.4
	if _prop:
		_prop.visible = _motion.prop_shown()
	_update_welt()
	_update_sick()
	_update_tints()
	if _motion.side != _facing:
		_facing = _motion.side
		_color_cat_eyes()
	if not _claws.is_empty():
		var claws_out: bool = fighter.get("_claws_out")
		for claw in _claws:
			claw.visible = claws_out


## Where the head is drawn, in the level: puts a point in the head's own space (y up, at body scale 1) on the screen
## plane. The acting moves the head well away from the ragdoll's, so what sits on it has to follow this one.
func head_point(at: Vector3) -> Vector2:
	var p: Vector3 = (_nodes["Head"] as Node3D).transform * at
	return global_position + Vector2(p.x, -p.y)


## How the head is drawn: turned, squashed and stretched. x: a unit across it (to the right when upright), y: a unit
## down it. `front` in the third place says how far the face points along x (-1 to 1: 0 is right at the camera).
func head_axes() -> Array:
	var b := (_nodes["Head"] as Node3D).transform.basis
	var down := Vector2(-b.y.x, b.y.y)
	var across := down.normalized().orthogonal()
	across = -across if across.cross(down) < 0.0 else across
	var flat := Vector3(across.x, -across.y, 0.0)
	var reach := Vector3(b.x.dot(flat), b.y.dot(flat), b.z.dot(flat))   # how wide a unit ball in it comes out
	return [across * reach.length(), down, b.x.dot(flat) / b.x.length()]


## Renders only the surroundings of the body, and shows only the part it is in. The outline shader takes dozens of
## samples for every pixel around the figure, and most of EXTENT is empty.
func _crop(reach: Rect2) -> void:
	var full := Rect2(Vector2.ONE * -EXTENT * 0.5, Vector2.ONE * EXTENT)
	var r := reach.grow(CROP_MARGIN * maxf(fighter.stats.body_scale, fighter.stats.head_scale * fighter.head_boost)).intersection(full)
	var px := _texels
	var from := ((r.position - full.position) * px).floor()
	var to := ((r.end - full.position) * px).ceil()
	var corner := _fit_view(from, to)
	_sprite.region_rect = Rect2(from - corner, to - from)
	_sprite.position = from / px + full.position


## Makes the render big enough for the texels `from`..`to` of the whole EXTENT, and returns the texel it starts at. The
## torso stays in the middle, as moving the camera would change the shading a little (the shader's VIEW), and what is
## left off each side is an even number of texels, as fwidth() works on blocks of 2 x 2.
func _fit_view(from: Vector2, to: Vector2) -> Vector2:
	var whole := Vector2.ONE * roundf(EXTENT * _texels)
	var need := Vector2.ONE * EXTENT
	if tight:
		var half := (whole * 0.5 - from).max(to - whole * 0.5) / _texels + Vector2.ONE * VIEW_PAD
		need = ((half * 2.0 / VIEW_STEP).ceil() * VIEW_STEP).min(need)
	# Changing the size makes new textures, so it grows at once but shrinks lazily.
	var now := Time.get_ticks_msec()
	_view = _view.max(need)
	_recent = _recent.max(need)
	if now - _recent_from > SHRINK_MSEC:
		_view = _recent
		_recent = need
		_recent_from = now
	var corner := (((whole - _view * _texels) / 4.0).floor() * 2.0).max(Vector2.ZERO)
	var size := whole - corner * 2.0
	if _viewport.size != Vector2i(size):
		_viewport.size = Vector2i(size)
	_camera.size = size.y / _texels   # (its height; the width follows)
	return corner


## Follows how many screen pixels a game unit covers (window size times camera zoom), in quarter-octave steps
## so a smooth camera zoom only rarely resizes the render: grows as soon as it is needed, shrinks lazily.
func _update_resolution() -> void:
	var px := (get_viewport().get_final_transform() * get_canvas_transform()).get_scale().x
	if get_viewport() == get_window():
		px *= Settings.render_scale
	var want := px * (SUPERSAMPLE if Settings.effects == "high" else 1.0)
	var cap := MAX_TEXELS / EXTENT
	var level := clampf(pow(2.0, ceilf(log(maxf(want, 0.01)) / log(2.0) * 4.0) / 4.0), MIN_DENSITY, cap)
	if level > _density + 0.01 or level < _density / 1.7:
		_density = level
		_apply_density()


func _apply_density() -> void:
	_texels = ceilf(EXTENT * _density / 2.0) * 2.0 / EXTENT   # (_crop sizes the render)
	_sprite.scale = Vector2.ONE / _texels
	_pixels.set_shader_parameter("width", OUTLINE * _density)
	_pixels.set_shader_parameter("halo_width", (OUTLINE + HALO) * _density)
	for m in _materials:
		m.set_shader_parameter("ink_scale", INK_UNITS * _density)


func _update_tints() -> void:
	# A hit only blinks white: the hit-stop has to show the face. (Struck by lightning, it flickers all through.)
	if _motion.hit_count != _hits_flashed:
		_hits_flashed = _motion.hit_count
		_hit_at = Time.get_ticks_msec()
	var blink := Time.get_ticks_msec() - _hit_at < FLASH_MSEC or fighter._xray_time > 0.0
	var flash := 1.0 if fighter._flash > 0.0 and blink else 0.0
	var grey := 0.0 if fighter.alive else 1.0
	var scorch := clampf(fighter._scorch_time, 0.0, 1.0) * 0.7
	_tint(flash, grey, scorch, snappedf(fighter.wetness(), 0.05))


func _tint(flash: float, grey: float, scorch: float, wet: float) -> void:
	if wet != _wet:
		_wet = wet
		_flatten_hair(wet)
		for m in _materials:
			m.set_shader_parameter("wet", wet)
	if flash == _flash and grey == _grey and is_equal_approx(scorch, _scorch):
		return
	_flash = flash
	_grey = grey
	_scorch = scorch
	for m in _materials:
		m.set_shader_parameter("flash", flash)
		m.set_shader_parameter("grey", grey)
		m.set_shader_parameter("scorch", scorch)


## Wet hair: the tufts droop against the head and a few strands stick to the forehead.
func _flatten_hair(wet: float) -> void:
	for t in _tufts:
		(t.node as Node3D).transform = (t.dry as Transform3D).interpolate_with(t.wet, wet)
	for strand in _strands:
		strand.visible = wet > 0.6


# --- Hanging things ---------------------------------------------------------------

## Something soft (a ponytail, a skirt, a drawstring) that swings from `at` on a spring: add its meshes to the node
## this returns, placed as if it weren't there. `amount`: how far it swings; `hz`: how quickly; `limit` in radians.
func _loose(parent: Node3D, at: Vector3, amount: float, hz: float, limit := 0.9) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = at
	parent.add_child(pivot)
	var holder := Node3D.new()
	holder.position = -at
	pivot.add_child(holder)
	_hang.append({"pivot": pivot, "amount": amount, "limit": limit, "x": PuppetMotion.Spring.new(hz, 0.32),
			"z": PuppetMotion.Spring.new(hz * 1.2, 0.3), "head": parent == _nodes.get("Head")})
	return holder


## They trail behind the way the body moves, and swing on past when it stops.
func _update_loose(delta: float) -> void:
	for h: Dictionary in _hang:
		var v: Vector2 = _motion.head_velocity if h.head else _motion.body_velocity
		var amount: float = h.amount
		var limit: float = h.limit
		# Moving forward (or falling) swings the loose end back and up.
		var target := clampf((-v.x * 0.0042 + v.y * 0.0012) * amount, -limit, limit)
		var ripple := sin(_t * 11.0) * 0.07 * amount * clampf(v.length() / 150.0, 0.0, 1.0)
		var back: float = (h.z as PuppetMotion.Spring).to(target + ripple, delta)
		var roll: float = (h.x as PuppetMotion.Spring).to(sin(_t * 1.6) * 0.03 * amount, delta)
		(h.pivot as Node3D).rotation = Vector3(roll, 0.0, clampf(back, -limit, limit))


# --- The replay -------------------------------------------------------------------

## Everything it takes to draw this exact pose again with show_pose().
func snapshot() -> Array:
	if _movers.is_empty():
		_find_movers([_nodes, _feet, _fists, _hang, _eyes, _brows, _mouth, _jaw, _cheeks, _neck, _loser, _prop, _ears,
				_claws, _sweat, _welt, _hips, _tufts, _strands])
	var places: Array[Transform3D] = []
	var shown := PackedByteArray()
	places.resize(_movers.size())
	shown.resize(_movers.size())
	for i in _movers.size():
		places[i] = _movers[i].transform
		shown[i] = 1 if _movers[i].visible else 0
	return [places, shown, _reach, [_flash, _grey, _scorch, _wet]]


func _find_movers(from: Variant) -> void:
	if from is Dictionary:
		_find_movers(from.values())
	elif from is Array:
		for item: Variant in from:
			_find_movers(item)
	elif from is Node3D and from not in _movers:
		_movers.append(from)


## Draws a pose between two snapshots. (While a replay is on, _process doesn't run.)
func show_pose(a: Array, b: Array, k: float) -> void:
	var shown := fighter.is_visible_in_tree()
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if shown else SubViewport.UPDATE_DISABLED
	if not shown:
		return
	_update_resolution()
	for i in _movers.size():
		var node := _movers[i]
		node.visible = a[1][i] == 1
		var from: Transform3D = a[0][i]
		var to: Transform3D = b[0][i]
		if from != to:
			var p := from.basis
			var q := to.basis
			if p.x.dot(q.x) < 0.0:   # turning round is a flip, not a turn
				from = from if k < 0.5 else to
			else:
				from = Transform3D(p.x.lerp(q.x, k), p.y.lerp(q.y, k), p.z.lerp(q.z, k), from.origin.lerp(to.origin, k))
		if node.transform != from:
			node.transform = from
	_reach = (a[2] as Rect2).merge(b[2])
	_crop(_reach)
	_tint(a[3][0], a[3][1], a[3][2], a[3][3])


# --- Materials and shapes -----------------------------------------------------------

## A toon material in `col` (cached per look). Options: back (the far-side shade), gloss, emit, stripes
## (density) with stripe_axis, or with stripe_mode and part (the mesh's transform in its part), outline (default
## true) and ink (the outline's width, in texels-ish; default 2).
func _mat(col: Color, opts := {}) -> ShaderMaterial:
	var key := str(col) + str(opts)
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := ShaderMaterial.new()
	m.shader = TOON
	var c := col
	if opts.get("back", false):
		c = Color(col.r * BACK_SHADE, col.g * BACK_SHADE, col.b * (BACK_SHADE + 0.06), col.a)
	m.set_shader_parameter("albedo", c)
	m.set_shader_parameter("light_world", _light)
	m.set_shader_parameter("ambient", _ambient)
	m.set_shader_parameter("rim_color", _rim)
	m.set_shader_parameter("rim_strength", _rim_strength)
	m.set_shader_parameter("gloss", opts.get("gloss", 0.0))
	m.set_shader_parameter("emit", opts.get("emit", 0.0))
	if opts.has("stripes"):
		m.set_shader_parameter("stripes", opts["stripes"])
		m.set_shader_parameter("stripe_axis", opts.get("stripe_axis", Vector3.RIGHT))
		m.set_shader_parameter("stripe_color", fighter.stats.hair_color)
		if opts.has("part"):   # stripes laid out in the part's space (see toon.gdshader's stripe_mode)
			var at: Transform3D = opts["part"]
			m.set_shader_parameter("stripe_mode", opts.get("stripe_mode", 0))
			m.set_shader_parameter("stripe_cut", opts.get("stripe_cut", 0.5))
			m.set_shader_parameter("part_basis", at.basis)
			m.set_shader_parameter("part_offset", at.origin)
	if opts.get("outline", true):
		m.set_shader_parameter("ink_edge", opts.get("ink", 2.0))
		m.set_shader_parameter("ink_scale", INK_UNITS * _density)
		m.set_shader_parameter("ink", INK)
	_materials.append(m)
	_mat_cache[key] = m
	return m


static func _mesh(kind: String, a := 1.0, b := 1.0) -> Mesh:
	var key := "%s:%s:%s" % [kind, a, b]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var mesh: Mesh
	match kind:
		"sphere":
			var s := SphereMesh.new()
			s.radius = 1.0
			s.height = 2.0
			s.radial_segments = 40
			s.rings = 20
			mesh = s
		"capsule":   # a = radius, b = height
			var c := CapsuleMesh.new()
			c.radius = a
			c.height = maxf(b, 2.0 * a)
			c.radial_segments = 32
			c.rings = 8
			mesh = c
		"cylinder":   # a = radius, b = height
			var c := CylinderMesh.new()
			c.top_radius = a
			c.bottom_radius = a
			c.height = b
			c.radial_segments = 32
			c.rings = 1
			mesh = c
		"cone":   # a = base radius, b = height (points along +y)
			var c := CylinderMesh.new()
			c.top_radius = 0.0
			c.bottom_radius = a
			c.height = b
			c.radial_segments = 20
			c.rings = 1
			mesh = c
		"flare":   # a = top radius, b = bottom radius, height 1 (a lampshade, e.g. a skirt)
			var c := CylinderMesh.new()
			c.top_radius = a
			c.bottom_radius = b
			c.height = 1.0
			c.radial_segments = 32
			c.rings = 2
			mesh = c
		"torus":   # a = inner radius, b = outer radius
			var t := TorusMesh.new()
			t.inner_radius = a
			t.outer_radius = b
			t.rings = 32
			t.ring_segments = 12
			mesh = t
	_mesh_cache[key] = mesh
	return mesh


func _add(parent: Node3D, mesh: Mesh, mat: Material, at: Vector3, basis := Basis.IDENTITY) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.transform = Transform3D(basis, at)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## An ellipsoid with these radii, turned by `rot` (Euler angles, radians).
func _ball(parent: Node3D, at: Vector3, radii: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	return _add(parent, _mesh("sphere"), mat, at, Basis.from_euler(rot) * Basis.from_scale(radii))


## A capsule along y (or turned by `rot`), squashed in depth by `depth`.
func _pill(parent: Node3D, at: Vector3, radius: float, height: float, mat: Material, rot := Vector3.ZERO,
		depth := 1.0) -> MeshInstance3D:
	return _add(parent, _mesh("capsule", radius, height), mat, at,
			Basis.from_euler(rot) * Basis.from_scale(Vector3(1, 1, depth)))


func _tube(parent: Node3D, at: Vector3, radius: float, height: float, mat: Material, depth := 1.0) -> MeshInstance3D:
	return _add(parent, _mesh("cylinder", radius, height), mat, at, Basis.from_scale(Vector3(1, 1, depth)))


## A cone from `base` pointing along `dir`.
func _spike(parent: Node3D, base: Vector3, dir: Vector3, radius: float, length: float, mat: Material) -> MeshInstance3D:
	dir = dir.normalized()
	var basis := Basis(Quaternion(Vector3.UP, dir)) if dir.dot(Vector3.UP) > -0.999 else Basis(Vector3.RIGHT, PI)
	return _add(parent, _mesh("cone", radius, length), mat, base + dir * length * 0.5, basis)


## A node on the surface of an ellipsoid (centre, radii), at yaw (toward +z, the near side) and pitch (up),
## in degrees. Its +x points out of the surface, +y up and +z sideways, so features can be laid on it.
func _on_surface(parent: Node3D, center: Vector3, radii: Vector3, yaw: float, pitch: float) -> Node3D:
	var y := deg_to_rad(yaw)
	var p := deg_to_rad(pitch)
	var dir := Vector3(cos(p) * cos(y), sin(p), cos(p) * sin(y))
	var normal := Vector3(dir.x / radii.x, dir.y / radii.y, dir.z / radii.z).normalized()
	var up := (Vector3.UP - normal * normal.y).normalized()
	var node := Node3D.new()
	node.transform = Transform3D(Basis(normal, up, normal.cross(up)), center + dir * radii)
	parent.add_child(node)
	return node


func _part(part_name: String) -> Node3D:
	var node := Node3D.new()
	node.name = part_name
	_viewport.add_child(node)
	_nodes[part_name] = node
	return node


# --- The humans ---------------------------------------------------------------------
# Built at body scale 1 in each part's own space (the Art node's: facing +x), with y up and +z toward the camera.

func _build_human() -> void:
	var st := fighter.stats
	_build_head(_part("Head"))
	_build_torso(_part("Torso"))
	if st.taunt == "loser":
		_loser = _part("Loser")
		var skin := _mat(st.skin_color)
		_pill(_loser, Vector3(0, 4.0, 0), 1.15, 7.0, skin)
		_pill(_loser, Vector3(3.2, 0.2, 0), 1.15, 5.6, skin, Vector3(0, 0, PI / 2.0))
		_loser.visible = false
	elif st.taunt in ["slipper", "paint", "shine", "moto", "goal"]:
		_build_prop(_part("Prop"))
	for side: String in ["L", "R"]:
		var back := side == "L"
		_build_upper_arm(_part("UpperArm" + side), back)
		_build_lower_arm(_part("LowerArm" + side), back)
		_build_upper_leg(_part("UpperLeg" + side), back)
		_build_lower_leg(_part("LowerLeg" + side), back)


## A round bar from `a` to `b`.
func _rod(node: Node3D, a: Vector3, b: Vector3, radius: float, mat: Material) -> void:
	_add(node, _mesh("cylinder", radius, a.distance_to(b)), mat, (a + b) / 2.0, Basis(Quaternion(Vector3.UP, (b - a).normalized())))


func _build_prop(node: Node3D) -> void:
	var st := fighter.stats
	_prop = node
	node.visible = false
	match st.taunt:
		"slipper":   # held by the heel, the sole down
			_ball(node, Vector3(5.2, 0, 0), Vector3(5.6, 0.9, 2.3), _mat(st.shoe_accent))
			_ball(node, Vector3(7.0, 1.1, 0), Vector3(3.4, 1.5, 2.2), _mat(st.vfx_color))
		"paint":   # along +x, the bristles 7 ahead of the fist
			_pill(node, Vector3(0.6, 0, 0), 0.65, 9.0, _mat(Color("b5793e")), Vector3(0, 0, PI / 2.0))
			_pill(node, Vector3(4.6, 0, 0), 0.85, 2.4, _mat(Color("c9ced8"), {"gloss": 0.6}), Vector3(0, 0, PI / 2.0))
			_ball(node, Vector3(6.4, 0, 0), Vector3(1.9, 1.15, 1.0), _mat(st.vfx_color))
		"moto":   # handlebars, their middle here and the grips at Taunts.BAR, with the lamp in front
			var chrome := _mat(Color("c9ced8"), {"gloss": 0.8})
			var black := _mat(Color("2a2830"))
			for side: float in [-1.0, 1.0]:
				var grip: Vector3 = Taunts.BAR * side
				var inner := Vector3(1.6, -1.6, 0) + Taunts.BAR * 0.35 * side
				_rod(node, inner, grip, 0.75, chrome)
				_rod(node, grip * 0.72, grip * 1.3, 1.15, black)
				_rod(node, grip * 0.75, grip * 0.85 + Vector3(0.6, 5.0, 0), 0.4, chrome)
				_ball(node, grip * 0.85 + Vector3(0.6, 6.0, 0), Vector3(1.9, 1.5, 1.6), black)   # a mirror
			_rod(node, Vector3(1.6, -1.6, 0) + Taunts.BAR * 0.35, Vector3(1.6, -1.6, 0) - Taunts.BAR * 0.35, 0.75, chrome)
			_rod(node, Vector3(1.6, -1.6, 0), Vector3(3.6, -8.0, 0), 1.0, chrome)   # the end of the fork
			_ball(node, Vector3(4.6, -2.0, 1.0), Vector3(3.0, 3.1, 3.0), chrome)
			_ball(node, Vector3(6.0, -2.0, 1.9), Vector3(2.2, 2.6, 2.4), _mat(Color("ffe98a"), {"emit": 0.9}))
		"goal":   # a football
			_ball(node, Vector3.ZERO, Vector3.ONE * 4.2, _mat(Color("f6f4ee"), {"gloss": 0.4}))
			var patch := _mat(Color("2a2830"), {"outline": false})
			for dir: Vector3 in [Vector3(0.2, 0.3, 1), Vector3(1, 0.5, 0.2), Vector3(-0.9, 0.7, 0.35), Vector3(0.4, -1, 0.4), Vector3(-0.8, -0.6, 0.5),
					Vector3(-0.2, -0.3, -1)]:
				var turn := Basis(Quaternion(Vector3.BACK, dir.normalized()))
				_add(node, _mesh("sphere"), patch, dir.normalized() * 3.7, turn * Basis.from_scale(Vector3(1.6, 1.6, 0.7)))
		"shine":   # a four-pointed star
			var white := _mat(Color.WHITE, {"emit": 1.0, "outline": false})
			for long in [Vector3(4.6, 0.6, 0.3), Vector3(0.6, 4.6, 0.3)]:
				_ball(node, Vector3.ZERO, long, white)
			_ball(node, Vector3.ZERO, Vector3(1.3, 1.3, 0.4), white)


func _build_torso(node: Node3D) -> void:
	var st := fighter.stats
	var top := _mat(st.top_color)
	var top_dark := _mat(st.top_color.darkened(0.12))
	var pants := _mat(st.pants_color)
	_tube(node, Vector3(0.6, 9.2, 0), 1.9, 3.0, _mat(st.skin_color))   # neck
	_hips = _ball(node, Vector3(0, -6.4, 0), Vector3(4.9, 3.8, 4.0), pants)   # hips
	_hips_scale = _hips.scale
	_pill(node, Vector3(0, 0.6, 0), 5.0, 16.5, top, Vector3.ZERO, 0.84)
	_ball(node, Vector3(0, 5.4, 0), Vector3(5.6, 3.4, 4.6), top)      # shoulders
	_ball(node, Vector3(0, -3.9, 0), Vector3(5.25, 1.5, 4.5), top_dark)   # ribbed hem
	match st.outfit:
		"hoodie":
			_hood(node, st.top_color)
			_ball(node, Vector3(4.0, -1.4, 0), Vector3(1.3, 2.2, 3.2), _mat(st.top_color.darkened(0.22)))   # pocket
			_ball(node, Vector3(4.55, 3.6, 0.4), Vector3(0.55, 1.0, 1.7), _mat(st.top_accent, {"emit": 1.0, "outline": false}))
			for z in [-1.1, 1.1]:   # drawstrings
				_pill(_loose(node, Vector3(4.6, 7.2, z), 0.8, 3.0), Vector3(4.6, 5.6, z), 0.3, 3.6, _mat(Color("d8d8dc"), {"outline": false}))
		"sweater":
			_add(node, _mesh("torus", 1.7, 3.0), _mat(st.top_color.darkened(0.08)), Vector3(0.4, 8.4, 0))   # crew neck
			for z in [-2.4, 0.0, 2.4]:   # knit cables down the front
				_ball(node, Vector3(4.55, 1.6, z), Vector3(0.6, 4.6, 0.55), _mat(st.top_accent, {"outline": false}))
		"zip_hoodie":
			_hood(node, st.top_color)
			_ball(node, Vector3(3.9, 1.4, 0), Vector3(1.7, 6.6, 2.2), _mat(st.top_accent))   # the tee
			for z in [-2.4, 2.4]:   # the open zip
				_ball(node, Vector3(4.0, 1.2, z), Vector3(1.6, 6.8, 0.5), _mat(st.top_color.darkened(0.08)))
		"jacket":
			# A short zip jacket worn open over a tee (`top_accent`): a turn-down collar, the open zip edges,
			# slanted side pockets and a ribbed waistband.
			var tee := _mat(st.top_accent)
			_ball(node, Vector3(3.9, 1.6, 0), Vector3(1.75, 6.8, 2.3), tee)                  # the tee
			_add(node, _mesh("torus", 1.6, 2.6), tee, Vector3(0.6, 8.3, 0))                  # its crew neck
			var edge := _mat(st.top_color.darkened(0.1))
			for z in [-2.5, 2.5]:   # the open zip
				_ball(node, Vector3(4.05, 1.0, z), Vector3(1.6, 6.6, 0.55), edge)
				_ball(node, Vector3(4.2, -1.8, z * 1.45), Vector3(0.4, 1.6, 0.3), _mat(st.top_color.darkened(0.35), {"outline": false}),
						Vector3(z * 0.08, 0, 0))   # slanted pocket
			var collar := _mat(st.top_color.lightened(0.06))
			_ball(node, Vector3(-1.2, 8.6, 0), Vector3(3.6, 1.6, 4.6), collar)               # collar round the back
			for z in [-1.0, 1.0]:   # its points turned down at the front
				_ball(node, Vector3(2.6, 7.6, z * 3.0), Vector3(2.0, 1.4, 1.2), collar, Vector3(0, z * 0.3, -0.4))
			_ball(node, Vector3(0, -4.0, 0), Vector3(5.35, 1.6, 4.6), _mat(st.top_color.darkened(0.2)))   # ribbed waistband
		"jumper":
			_add(node, _mesh("torus", 1.8, 3.1), _mat(st.top_accent), Vector3(0.4, 8.3, 0))   # ribbed crew neck
			_ball(node, Vector3(0, -3.9, 0), Vector3(5.35, 1.6, 4.6), _mat(st.top_accent))   # ribbed hem
		"crewneck":
			_add(node, _mesh("torus", 1.8, 3.1), _mat(st.top_accent), Vector3(0.4, 8.3, 0))   # ribbed crew neck
			_ball(node, Vector3(1.6, -1.2, 0), Vector3(4.4, 4.6, 4.3), top)                    # a round belly
			_ball(node, Vector3(2.6, 0.6, 1.6), Vector3(1.8, 1.4, 1.6), _mat(st.top_color.lightened(0.1), {"outline": false}))
			_ball(node, Vector3(0.4, -4.4, 0), Vector3(5.7, 1.6, 4.7), _mat(st.top_accent))   # ribbed hem under it
		"raglan_tee":
			# A tee with contrasting raglan sleeves: the sleeve colour runs up over the shoulders to the collar,
			# and a stripe goes across the chest.
			var sleeve := _mat(st.sleeve_color)
			_ball(node, Vector3(-0.2, 5.9, 0), Vector3(5.7, 2.9, 4.75), sleeve)              # raglan shoulders
			_add(node, _mesh("torus", 1.7, 2.9), sleeve, Vector3(0.4, 8.2, 0))              # crew neck
			var stripe := _mat(st.top_accent, {"outline": false})
			_ball(node, Vector3(2.2, 1.3, 0), Vector3(3.1, 0.75, 4.25), stripe)              # the chest stripe
			_ball(node, Vector3(2.4, 0.2, 0), Vector3(3.0, 0.3, 4.2), _mat(st.top_accent.darkened(0.2), {"outline": false}))
			_ball(node, Vector3(0, -3.9, 0), Vector3(5.3, 1.45, 4.55), top)                  # a plain hem
		"dress":
			# A skater dress: the bodice is the torso itself; a sash round the waist, a round collar, and a
			# skirt that flares out over the hips and the top of the leggings.
			_hips.material_override = top
			var accent := _mat(st.top_accent)
			_ball(node, Vector3(0, -3.7, 0), Vector3(5.3, 1.25, 4.55), accent)               # the sash
			_ball(node, Vector3(-5.0, -3.4, 0), Vector3(1.2, 1.5, 2.2), accent)              # its bow at the back
			_add(node, _mesh("torus", 1.7, 3.0), accent, Vector3(0.4, 8.2, 0))               # round collar
			# The skirt: a lampshade flaring out from the waist, a little deeper front to back than a circle.
			var depth := Basis.from_scale(Vector3(1.0, 1.0, 0.86))
			var skirt := _loose(node, Vector3(0, -4.0, 0), 0.35, 2.4, 0.3)
			_add(skirt, _mesh("flare", 5.1, 7.6), top, Vector3(0.3, -8.2, 0), depth * Basis.from_scale(Vector3(1, 8.0, 1)))
			_add(skirt, _mesh("flare", 7.45, 7.75), _mat(st.top_color.darkened(0.15)), Vector3(0.3, -11.7, 0),
					depth * Basis.from_scale(Vector3(1, 1.1, 1)))   # the hem
			for a in [-0.7, 0.0, 0.7]:   # soft pleats down the front
				var dir := Vector3(cos(a), 0, sin(a) * 0.86)
				_add(skirt, _mesh("flare", 0.25, 0.7), _mat(st.top_color.lightened(0.1), {"outline": false}),
						Vector3(0.3, -8.0, 0) + dir * 6.3, Basis.from_scale(Vector3(1, 6.6, 1)))
	_build_welt(node, Vector3(-6.6 if st.outfit == "dress" else -4.4, -7.0, 0), 1.0)
	if not is_equal_approx(st.girth, 1.0):   # a rounder (or slimmer) body: widen everything on the torso
		var widen := Transform3D(Basis.from_scale(Vector3(st.girth, 1.0, st.girth)), Vector3.ZERO)
		for child in node.get_children():
			(child as Node3D).transform = widen * (child as Node3D).transform
		_hips_scale = _hips.scale


## The towel-snap welt: two big, shiny, glowing-red cheeks on the back of the hips (hidden until a snap).
func _build_welt(node: Node3D, at: Vector3, size: float) -> void:
	_welt = Node3D.new()
	_welt.position = at
	node.add_child(_welt)
	_welt_mat = _mat(Color("f0384e"), {"emit": 0.2, "gloss": 0.8, "welt": true})   # its own: it pulses
	var shine := _mat(Color("ffd0d8"), {"emit": 1.0, "outline": false})
	for z in [-1.0, 1.0]:
		var cheek := Vector3(-0.8, 0.0, z * 2.2) * size
		_ball(_welt, cheek, Vector3(3.1, 3.3, 2.7) * size, _welt_mat)
		_ball(_welt, cheek + Vector3(-1.9, 1.4, 0.6) * size, Vector3(0.8, 0.65, 0.7) * size, shine)
	_welt.visible = false


## Animates the welt: it pops out with an elastic overshoot, throbs like a heartbeat (glowing hotter on each
## beat), the whole bum swells and wobbles like jelly, and it all shrinks away as the welt wears off.
func _update_welt() -> void:
	if _welt == null:
		return
	var wt: float = fighter._welt_time
	if wt > _last_welt_time + 0.01:
		_welt_age = 0.0   # a fresh snap (or another one on top)
	_last_welt_time = wt
	if wt <= 0.0 or not fighter.alive:
		if _welt_age >= 0.0:
			_welt_age = -1.0
			_welt.visible = false
			_hips.scale = _hips_scale
		return
	_welt_age += get_process_delta_time()
	var a := _welt_age
	var pop := 1.0 - exp(-a * 8.0) * cos(a * 24.0)           # 0 -> ~1.4 -> settles at 1
	var beat := pow(absf(sin(a * 5.5)), 8.0)                  # a throb about twice a second
	var fade := clampf(wt / 0.5, 0.0, 1.0)
	_welt.visible = true
	_welt.scale = Vector3.ONE * maxf(pop * (1.0 + 0.2 * beat) * fade, 0.01)
	_welt_mat.set_shader_parameter("emit", 0.15 + 0.5 * beat)
	var jiggle := exp(-a * 3.0) * sin(a * 28.0) * 0.25
	var swell := 1.0 + (0.28 + 0.06 * beat) * fade
	_hips.scale = _hips_scale * Vector3(swell * (1.0 + jiggle), swell * (1.0 - jiggle), swell * (1.0 + jiggle * 0.5))


## The face goes green after a hit in the groin: it creeps in, holds, and drains away at the end.
func _update_sick() -> void:
	var nt: float = fighter._nut_time
	var sick := 0.0
	if nt > 0.0 and fighter.alive:
		sick = 0.85 * clampf((Fighter.NUT_TIME - nt) / 0.6, 0.0, 1.0) * clampf(nt / 0.5, 0.0, 1.0)
	sick = maxf(sick, fighter.sickness())
	if is_equal_approx(sick, _sick):
		return
	_sick = sick
	var head: Node3D = _nodes.get("Head")
	if head:
		_tint_tree(head, sick)


## Only the skin (or the cat's fur) goes green, not the hair, eyes or mouth.
func _tint_tree(node: Node, sick: float) -> void:
	var skin := fighter.stats.skin_color
	for child in node.get_children():
		if child is MeshInstance3D:
			var m := (child as MeshInstance3D).material_override as ShaderMaterial
			var c: Color = m.get_shader_parameter("albedo") if m else Color.BLACK
			if absf(c.r - skin.r) + absf(c.g - skin.g) + absf(c.b - skin.b) < 0.2:
				(child as MeshInstance3D).set_instance_shader_parameter("sick", sick)
		_tint_tree(child, sick)


func _hood(node: Node3D, top: Color) -> void:
	_ball(node, Vector3(-3.2, 8.2, 0), Vector3(3.3, 2.9, 4.3), _mat(top.darkened(0.1)))


func _build_head(node: Node3D) -> void:
	var st := fighter.stats
	var bald := st.hair_style in ["bald", "fringe"]
	var skin := _mat(st.skin_color, {"gloss": 0.55} if bald else {})
	var skull := Vector3(0, 0.3, 0)
	var radii := Vector3(6.0, 6.3, 5.6)
	_ball(node, skull, radii, skin)
	# The jaw: a touch of stubble on the bald dad.
	var jaw := Vector3(2.0, -2.5, 0)
	var jaw_r := Vector3(3.9, 3.1, 4.3)
	_jaw = Node3D.new()
	node.add_child(_jaw)
	_ball(_jaw, jaw, jaw_r, _mat(st.skin_color.darkened(0.06)) if bald else skin)
	var bare := _mat(st.skin_color, {"outline": false})   # no ink inside the face: shading only, like the 2D art
	_ball(node, Vector3(6.0, -0.4, 0), Vector3(1.1, 1.25, 0.95), bare)                 # nose
	for z in [-5.3, 5.3]:
		_ball(node, Vector3(-0.6, -0.3, z), Vector3(1.4, 1.9, 0.8), bare)                # ears
	_ball(node, Vector3(3.6, -1.4, 3.6), Vector3(1.3, 0.9, 0.6), _mat(st.skin_color.lerp(Color(1, 0.5, 0.5), 0.3), {"outline": false}))   # cheek
	_build_eyes(node, skull, radii, 23.0, 7.0, false)
	for z in [-1.0, 1.0]:   # puffed up when the wind goes out of them
		var puff := _ball(node, Vector3(3.0, -2.5, z * 3.5), Vector3.ONE, _mat(st.skin_color.lerp(Color(1, 0.5, 0.5), 0.16), {"ink": 0.8}))
		puff.visible = false
		_cheeks.append({"node": puff})
	_neck = _part("Neck")
	_add(_neck, _mesh("cylinder", 1.7, 1.0), _mat(st.skin_color.darkened(0.08)), Vector3.ZERO)
	_neck.visible = false
	_build_mouth(_jaw, jaw, jaw_r, -2.0, false)   # on the jaw, which sticks out past the skull there
	_build_hair(node, st)
	if st.beard:
		_build_beard(node, st)
	_sweat = _ball(node, Vector3(1.6, 4.5, 4.8), Vector3(0.7, 1.15, 0.6), _mat(SWEAT, {"emit": 0.4, "ink": 0.8}))
	_sweat.visible = false


func _build_hair(node: Node3D, st: FighterStats) -> void:
	var hair := _mat(st.hair_color)
	var lit := _mat(st.hair_color.lightened(0.18))
	var brow := _mat(st.hair_color.darkened(0.15), {"outline": false})
	for i in _eyes.size():   # eyebrows, above each eye
		var eye: Dictionary = _eyes[i]
		var b := _ball(eye.node, Vector3(0.3, 2.1, 0), Vector3(0.45, 0.5, 1.6), brow)
		_brows.append({"mesh": b, "side": eye.side})
	match st.hair_style:
		"messy", "spiky":
			var cap := Vector3(-1.1, 1.4, 0)
			var cap_r := Vector3(6.3, 5.9, 6.1)
			_ball(node, cap, cap_r, hair)
			# Tufts sticking out every which way: [yaw, pitch, length, radius].
			var tufts := [[0, 80, 3.4, 2.3], [50, 65, 3.2, 2.2], [-50, 65, 3.2, 2.2], [140, 60, 3.6, 2.3],
					[-140, 60, 3.6, 2.3], [180, 35, 3.6, 2.4], [115, 25, 3.0, 2.2], [-115, 25, 3.0, 2.2],
					[95, 50, 3.0, 2.2], [-95, 50, 3.0, 2.2], [180, 0, 3.0, 2.3], [25, 50, 2.8, 2.1],
					[-25, 50, 2.8, 2.1], [150, 10, 2.8, 2.1], [-150, 10, 2.8, 2.1], [70, 35, 2.6, 2.0]]
			if st.hair_style == "spiky":
				tufts = [[0, 80, 4.6, 1.6], [70, 60, 4.2, 1.5], [-70, 60, 4.2, 1.5], [160, 50, 4.6, 1.6],
						[-160, 50, 4.6, 1.6], [180, 15, 4.0, 1.6], [110, 25, 3.6, 1.5], [-110, 25, 3.6, 1.5]]
			for i in tufts.size():
				var t: Array = tufts[i]
				var y := deg_to_rad(t[0])
				var p := deg_to_rad(t[1])
				var dir := Vector3(cos(p) * cos(y), sin(p), cos(p) * sin(y))
				var base := cap + dir * cap_r * 0.8
				dir = (dir + Vector3(-0.35, 0.2, 0)).normalized()   # swept back a little
				var tuft := _spike(node, base, dir, t[3], t[2], lit if i % 5 == 2 else hair)
				# Wet, it lies down along the head instead, a little sunk in.
				var flat := _spike(node, base * 0.94, Vector3(dir.x * 0.35, -1.0, dir.z * 0.35), t[3], t[2], hair)
				_tufts.append({"node": tuft, "dry": tuft.transform, "wet": flat.transform})
				flat.free()
			# Bangs falling over the forehead, down to the brows.
			for z in [-2.4, 0.0, 2.4]:
				_spike(node, Vector3(3.0, 4.8, z), Vector3(0.9, -0.35, z * 0.1), 1.5, 2.6, hair)
		"long":
			var cap := Vector3(-0.9, 1.1, 0)
			var cap_r := Vector3(6.35, 6.0, 6.15)
			_ball(node, cap, cap_r, hair)
			var back := _loose(node, Vector3(-3.4, 2.0, 0), 0.7, 1.9, 0.6)
			_ball(back, Vector3(-3.8, -6.0, 0), Vector3(3.0, 9.0, 5.6), hair, Vector3(0, 0, -0.12))   # down the back
			for z in [-4.6, 4.6]:   # falling past the ears
				_ball(_loose(node, Vector3(-1.6, 1.0, z), 0.5, 2.3, 0.4), Vector3(-1.6, -3.0, z), Vector3(2.4, 5.0, 1.4), hair, Vector3(0, 0, -0.1))
			_ball(node, Vector3(3.2, 4.4, 0.6), Vector3(3.0, 1.7, 4.6), hair, Vector3(0, 0, -0.35))   # side-swept fringe
			_ball(node, Vector3(-2.0, 5.2, 2.8), Vector3(2.6, 0.9, 1.6), lit, Vector3(0, 0, 0.3))       # shine
		"bun":
			# Pinned up: a snug cap swept back from the face, a big twisted bun at the back with a hairpin
			# through it, and a few loose wisps by the ears.
			var cap := Vector3(-1.0, 1.3, 0)
			var cap_r := Vector3(6.3, 6.0, 6.15)
			_ball(node, cap, cap_r, hair)
			_ball(node, Vector3(3.4, 4.6, 0), Vector3(2.6, 1.6, 4.8), hair, Vector3(0, 0, -0.45))   # swept-back front
			var bun := Vector3(-7.6, 4.6, 0)   # far enough back to show past the skull in the 3/4 view
			var knot := _loose(node, Vector3(-4.0, 3.0, 0), 0.25, 4.0, 0.2)
			_ball(knot, bun, Vector3(3.9, 3.7, 3.6), hair)
			_add(knot, _mesh("torus", 1.0, 2.0), lit, bun + Vector3(-1.4, 0.2, 0), Basis(Vector3.BACK, PI / 2) * Basis(Vector3.UP, 0.3))   # the twist
			var pin := _mat(Color("8c8a94"), {"gloss": 0.6})
			_pill(knot, bun + Vector3(0.6, 1.4, 1.2), 0.32, 9.0, pin, Vector3(0, 0, -0.75))
			_ball(knot, bun + Vector3(3.6, 4.6, 1.2), Vector3(0.75, 0.75, 0.75), pin)   # the pin's bead
			for z in [-5.2, 5.2]:   # wisps
				_spike(node, Vector3(0.6, 0.6, z), Vector3(0.25, -1.0, z * 0.02), 0.7, 3.4, hair)
			_ball(node, Vector3(-1.6, 6.4, 2.6), Vector3(2.4, 0.9, 1.5), lit, Vector3(0, 0, 0.3))   # shine
		"fringe":
			# Bald on top (the shine comes from the gloss), with a fluffy grey horseshoe of hair from temple to
			# temple round the back of the head, puffing out over the ears.
			_ball(node, Vector3(-3.4, 0.2, 0), Vector3(3.4, 3.5, 5.4), hair)                    # round the back
			for z in [-1.0, 1.0]:
				_ball(node, Vector3(-1.4, 1.5, z * 4.9), Vector3(2.9, 2.1, 1.35), hair, Vector3(z * 0.15, 0, 0.1))
				_ball(node, Vector3(0.9, 1.1, z * 4.95), Vector3(1.6, 1.5, 1.0), hair)           # at the temple
				_ball(node, Vector3(-1.8, 2.3, z * 5.2), Vector3(1.6, 0.8, 0.7), lit)            # a fluffy highlight
				for k in 2:   # wispy tufts sticking out
					_spike(node, Vector3(-0.8 - k * 1.8, 2.2 - k * 0.4, z * 5.4), Vector3(-0.2, 0.4, z), 0.7, 0.9, hair)
			_ball(node, Vector3(-6.2, 1.6, 0), Vector3(0.9, 1.4, 3.0), lit)
		"buzz":
			# Clipped short all over: a snug cap hugging the skull, with a straight hairline over the forehead
			# and a soft sheen on top.
			var cap := Vector3(-0.9, 1.5, 0)
			var cap_r := Vector3(6.25, 5.75, 5.95)
			_ball(node, cap, cap_r, hair)
			_ball(node, Vector3(2.6, 4.1, 0), Vector3(2.8, 1.4, 4.7), _mat(st.hair_color, {"outline": false}),
					Vector3(0, 0, -0.35))   # the hairline
			for z in [-1.0, 1.0]:   # short sideburns down to the ear
				_ball(node, Vector3(1.2, 0.6, z * 5.0), Vector3(1.2, 1.8, 0.8), hair)
			_ball(node, Vector3(-1.4, 6.0, 2.4), Vector3(2.6, 0.9, 1.8), lit, Vector3(0, 0, 0.3))   # sheen
			_ball(node, Vector3(-4.6, 3.6, 2.8), Vector3(1.3, 1.0, 1.0), lit)
		"short":
			# Short, combed-over hair: a snug cap, a soft side-swept front, and a thinning patch on the crown
			# (bare skin with a shine).
			var cap := Vector3(-1.1, 1.6, 0)
			var cap_r := Vector3(6.3, 5.8, 6.0)
			_ball(node, cap, cap_r, hair)
			_ball(node, Vector3(2.8, 4.6, 0.6), Vector3(2.6, 1.7, 3.6), hair, Vector3(0, 0, -0.4))   # the front, swept
			_ball(node, Vector3(3.2, 5.6, 1.4), Vector3(1.4, 0.7, 2.0), lit, Vector3(0, 0, -0.4))
			for z in [-1.0, 1.0]:   # short sideburns
				_ball(node, Vector3(1.0, 0.8, z * 5.0), Vector3(1.3, 1.9, 0.8), hair)
			_ball(node, Vector3(-4.4, 5.4, 0), Vector3(2.4, 1.2, 2.4), _mat(st.skin_color, {"gloss": 0.5, "outline": false}),
					Vector3(0, 0, 0.7))   # the thin crown
			_ball(node, Vector3(-1.0, 6.4, 2.6), Vector3(2.2, 0.8, 1.4), lit, Vector3(0, 0, 0.3))   # sheen
		"ponytail":
			# Swept back from a side fringe and tied up high at the back with a red scrunchie; the tail falls
			# down behind in a few tapering lobes.
			var cap := Vector3(-0.9, 1.3, 0)
			var cap_r := Vector3(6.3, 6.0, 6.15)
			_ball(node, cap, cap_r, hair)
			_ball(node, Vector3(3.3, 4.5, 0.8), Vector3(2.8, 1.6, 4.8), hair, Vector3(0, 0, -0.45))   # swept fringe
			for z in [-5.2, 5.2]:   # loose wisps by the ears
				_spike(node, Vector3(0.8, 0.8, z), Vector3(0.3, -1.0, z * 0.02), 0.65, 3.2, hair)
			var tie := Vector3(-6.4, 4.6, 0)
			var tail := _loose(node, tie, 1.5, 2.0, 1.3)
			_add(node, _mesh("torus", 1.0, 2.1), _mat(Color("e0344a")), tie, Basis(Vector3.BACK, PI / 2 - 0.5))   # scrunchie
			_ball(tail, tie + Vector3(-1.4, 0.6, 0), Vector3(2.4, 2.0, 2.2), hair)
			_ball(tail, tie + Vector3(-3.0, -2.4, 0), Vector3(2.3, 3.4, 2.2), hair, Vector3(0, 0, -0.5))
			_ball(tail, tie + Vector3(-3.4, -6.4, 0), Vector3(1.8, 3.0, 1.8), hair, Vector3(0, 0, -0.2))
			_ball(tail, tie + Vector3(-3.0, -9.4, 0), Vector3(1.1, 2.0, 1.1), hair, Vector3(0, 0, 0.25))
			_ball(tail, tie + Vector3(-2.4, -2.0, 1.6), Vector3(0.8, 2.6, 0.6), lit, Vector3(0, 0, -0.5))   # shine
			_ball(node, Vector3(-1.8, 6.2, 2.6), Vector3(2.4, 0.9, 1.5), lit, Vector3(0, 0, 0.3))
		_:   # bald: the famous shine comes from the gloss
			pass
	if st.hair_style not in ["bald", "fringe", "buzz"]:
		for z: float in [-2.6, 0.2, 2.9]:
			var strand := _spike(node, Vector3(4.6, 4.9, z), Vector3(0.32, -1.0, z * 0.05), 0.95, 5.2 - absf(z) * 0.5, hair)
			strand.visible = false
			_strands.append(strand)
	if st.glasses:
		_build_glasses(node)


## A short, trimmed beard round the jaw, joined to the hair at the ears, and a moustache over the smile
## (the mouth stays visible in the gap between them).
func _build_beard(node: Node3D, st: FighterStats) -> void:
	var beard := _mat(st.hair_color, {"ink": 1.4})
	var lit := _mat(st.hair_color.lightened(0.18), {"outline": false})
	_ball(_jaw, Vector3(2.0, -4.4, 0), Vector3(3.95, 2.5, 4.55), beard)                 # round the chin
	for z in [-1.0, 1.0]:
		_ball(node, Vector3(0.6, -1.6, z * 4.2), Vector3(2.6, 3.0, 1.2), beard)         # along the cheek
		_ball(node, Vector3(-0.4, 0.6, z * 4.9), Vector3(1.5, 2.0, 1.0), beard)         # up to the sideburn
		_ball(node, Vector3(5.95, -1.45, z * 1.0), Vector3(0.7, 0.42, 1.35), beard, Vector3(z * -0.3, 0, 0))   # moustache
	_ball(_jaw, Vector3(4.4, -5.8, 1.6), Vector3(1.4, 0.7, 1.4), lit)


## Round wire-rimmed glasses: a rim around each eye, a bridge over the nose and the near temple arm.
func _build_glasses(node: Node3D) -> void:
	var wire := _mat(Color("6e6a76"), {"gloss": 0.7, "ink": 0.5})
	var glint := _mat(Color.WHITE, {"emit": 1.0, "outline": false})
	var centers: Array[Vector3] = []
	for eye: Dictionary in _eyes:
		var e: Node3D = eye.node
		# The torus lies in its own xz plane: turn it to face out of the head (+x on the eye's surface node).
		_add(e, _mesh("torus", 1.65, 2.0), wire, Vector3(1.0, 0.0, 0.0), Basis(Vector3.BACK, PI / 2))
		_ball(e, Vector3(1.15, 0.8, 0.8 * eye.side), Vector3(0.12, 0.32, 0.28), glint)
		centers.append(e.position + e.transform.basis.x * 1.0)
	if centers.size() == 2:
		var a := centers[0]
		var b := centers[1]
		var mid := (a + b) * 0.5 + Vector3(0.5, 0.2, 0)
		var dir := (b - a).normalized()
		_add(node, _mesh("capsule", 0.22, a.distance_to(b) * 0.45), wire, mid, Basis(Quaternion(Vector3.UP, dir)))
		var near := a if a.z > b.z else b
		var ear := Vector3(-0.6, 0.6, near.z + 0.4)
		var to_ear := near + (ear - near).normalized() * 2.0
		_add(node, _mesh("capsule", 0.2, near.distance_to(ear)), wire, (to_ear + ear) * 0.5,
				Basis(Quaternion(Vector3.UP, (ear - near).normalized())))


## Two eyes on the head's surface at ±yaw (degrees). `cat`: big irises with slit pupils.
func _build_eyes(node: Node3D, center: Vector3, radii: Vector3, yaw: float, pitch: float, cat: bool) -> void:
	var st := fighter.stats
	var white := _mat(Color("fbfaf6"), {"ink": 0.9})
	var ink := _mat(INK, {"outline": false})
	var glint := _mat(Color.WHITE, {"emit": 1.0, "outline": false})
	for side in [-1.0, 1.0]:
		var e := _on_surface(node, center, radii, yaw * side, pitch)
		var eye := {"node": e, "side": side}
		if cat:
			eye.white = _ball(e, Vector3(-0.2, 0, 0), Vector3(0.6, 1.55, 1.4), _mat(st.eye_color, {"ink": 0.9}))
			eye.pupil = _ball(e, Vector3(0.3, 0, 0), Vector3(0.4, 1.1, 0.33), ink)
		else:
			eye.white = _ball(e, Vector3(-0.15, 0, 0), Vector3(0.55, 1.45, 1.15), white)
			eye.pupil = _ball(e, Vector3(0.3, -0.1, 0), Vector3(0.4, 0.95, 0.75), _mat(st.eye_color.darkened(0.35), {"outline": false}))
		eye.white_at = eye.white.position
		eye.pupil_at = eye.pupil.position
		eye.pupil_scale = eye.pupil.scale
		eye.white_scale = eye.white.scale
		eye.glint = _ball(e, Vector3(0.62, 0.45, 0.3 * side), Vector3(0.3, 0.32, 0.3), glint)
		eye.lid = _ball(e, Vector3(0.25, -0.1, 0), Vector3(0.3, 0.28, 1.3), ink)
		# x_x and >_<: two short strokes each, turned in the eye's plane.
		eye.marks = [_ball(e, Vector3(0.25, 0, 0), Vector3(0.3, 0.26, 1.2), ink),
				_ball(e, Vector3(0.25, 0, 0), Vector3(0.3, 0.26, 1.2), ink)]
		eye.hood = _ball(e, Vector3.ZERO, Vector3.ONE, _mat(st.skin_color.darkened(0.1), {"ink": 0.9}))
		eye.hood.visible = false
		eye.swirl = _build_swirl(e, ink)
		eye.tears = []
		for i in 3:
			var drop := _ball(e, Vector3.ZERO, Vector3.ONE, _mat(SWEAT, {"emit": 0.6, "outline": false}))
			drop.visible = false
			eye.tears.append(drop)
		_eyes.append(eye)


## The spiral of a dizzy eye, lying on the eyeball (which is about 1.45 across here).
func _build_swirl(eye: Node3D, ink: Material) -> Node3D:
	var swirl := Node3D.new()
	eye.add_child(swirl)
	var last := Vector3.ZERO
	for i in range(1, 15):
		var a := i * 0.72
		var p := Vector3(0, sin(a), cos(a)) * i * 0.082
		p.x = -0.25 * p.length_squared()   # hugging the ball
		_add(swirl, _mesh("capsule", 0.16, last.distance_to(p) + 0.3), ink, (last + p) * 0.5,
				Basis(Quaternion(Vector3.UP, (p - last).normalized())))
		last = p
	swirl.visible = false
	return swirl


func _build_mouth(node: Node3D, center: Vector3, radii: Vector3, pitch: float, cat: bool) -> void:
	var st := fighter.stats
	var m := _on_surface(node, center, radii, 0.0, pitch)
	var holder := Node3D.new()   # lifted a hair off the surface, so nothing of the mouth sinks into the face
	holder.position = Vector3(0.15, 0, 0)
	m.add_child(holder)
	m = holder
	var lip_col := Color("b8485a") if st.hair_style in ["long", "ponytail"] else st.skin_color.darkened(0.45)
	if cat:
		lip_col = Color("6a5a66")
	var lip := _mat(lip_col, {"outline": false, "emit": 1.0})   # flat, so the smile reads as one drawn line
	var inside := _mat(MOUTH_INSIDE, {"ink": 1.4})
	var white := _mat(Color.WHITE, {"outline": false})
	_mouth = {"node": m}
	# The smile: a curve of three strokes (the cat's little "w" is the same, tighter).
	var smile := Node3D.new()
	m.add_child(smile)
	var w := 0.7 if cat else 1.0
	# A smooth arc of short strokes, curling up at the corners (tighter on the cat).
	var half := 1.9 * w
	var curl := 0.9 if cat else 0.6
	var steps := 8
	for i in steps:
		var z0 := lerpf(-half, half, float(i) / steps)
		var z1 := lerpf(-half, half, float(i + 1) / steps)
		var p0 := Vector3(-0.08 * absf(z0), curl * pow(z0 / half, 2.0), z0)
		var p1 := Vector3(-0.08 * absf(z1), curl * pow(z1 / half, 2.0), z1)
		var dir := (p1 - p0).normalized()
		_add(smile, _mesh("capsule", 0.26, p0.distance_to(p1) + 0.52), lip, (p0 + p1) * 0.5, Basis(Quaternion(Vector3.UP, dir)))
	_mouth.smile = smile
	# A wobbly line, for the queasy and the dizzy.
	var wave := Node3D.new()
	m.add_child(wave)
	var from := Vector3(0, 0, -half)
	for i in range(1, 13):
		var to := Vector3(0, 0.42 * w * sin(i / 12.0 * TAU * 1.5), lerpf(-half, half, i / 12.0))
		to.x = -0.08 * absf(to.z)
		_add(wave, _mesh("capsule", 0.26, from.distance_to(to) + 0.5), lip, (from + to) * 0.5,
				Basis(Quaternion(Vector3.UP, (to - from).normalized())))
		from = to
	wave.visible = false
	_mouth.wave = wave
	var open := Node3D.new()
	m.add_child(open)
	_mouth.hole = _ball(open, Vector3(0.05, 0, 0), Vector3(0.45, 1.0, 1.0), inside)
	_mouth.teeth = _ball(open, Vector3(0.2, 0.55, 0), Vector3(0.35, 0.35, 1.0), white)
	_mouth.tongue = _ball(open, Vector3(0.22, -0.55, 0), Vector3(0.35, 0.45, 0.65), _mat(TONGUE, {"outline": false}))
	if cat:   # fangs
		_mouth.fangs = [_spike(open, Vector3(0.25, 0.9, 0.6), Vector3.DOWN, 0.3, 0.9, white),
				_spike(open, Vector3(0.25, 0.9, -0.6), Vector3.DOWN, 0.3, 0.9, white)]
	_mouth.open = open
	# Clenched teeth: a white slab with the lines between them.
	var grit := Node3D.new()
	m.add_child(grit)
	_ball(grit, Vector3(0.1, 0, 0), Vector3(0.4, 0.75, 1.8), _mat(Color.WHITE, {"ink": 1.2}))
	_ball(grit, Vector3(0.46, 0, 0), Vector3(0.1, 0.09, 1.55), inside)
	for z in [-1.1, -0.4, 0.3, 1.0]:
		_ball(grit, Vector3(0.44, 0, z), Vector3(0.1, 0.55, 0.07), inside)
	_mouth.grit = grit
	_mouth.gap = _ball(m, Vector3.ZERO, Vector3(0.2, 0.34, 0.34), _mat(MOUTH_INSIDE, {"outline": false}))
	# The tongue that lolls out: two flat pieces hanging from the lip.
	var loll := Node3D.new()
	m.add_child(loll)
	var wet := _mat(TONGUE, {"ink": 1.0, "gloss": 0.5})
	_ball(loll, Vector3(0, -0.8, 0), Vector3(0.42, 1.1, 0.85), wet)
	var tip := Node3D.new()
	tip.position = Vector3(0, -1.5, 0)
	loll.add_child(tip)
	_ball(tip, Vector3(0, -0.6, 0), Vector3(0.45, 1.05, 0.95), wet)
	_mouth.loll = loll
	_mouth.tip = tip


func _build_upper_arm(node: Node3D, back: bool) -> void:
	var st := fighter.stats
	if st.outfit in ["raglan_tee", "dress"]:   # a short sleeve over a bare arm
		_pill(node, Vector3(0, -0.4, 0), 2.0, 11.0, _mat(st.skin_color, {"back": back}))
		if st.outfit == "dress":   # a short puffed sleeve
			_ball(node, Vector3(0, 3.6, 0), Vector3(3.0, 3.4, 3.0), _mat(st.sleeve_color, {"back": back}))
			return
		_pill(node, Vector3(0, 2.4, 0), 2.6, 6.6, _mat(st.sleeve_color, {"back": back}))
		_tube(node, Vector3(0, -0.6, 0), 2.65, 1.1, _mat(st.sleeve_color.darkened(0.18), {"back": back}))   # hem
		return
	_pill(node, Vector3.ZERO, 2.35, 11.6, _mat(st.top_color, {"back": back}))


func _build_lower_arm(node: Node3D, back: bool) -> void:
	var st := fighter.stats
	var skin := _mat(st.skin_color, {"back": back})
	if st.outfit in ["raglan_tee", "dress"]:   # a bare forearm
		_pill(node, Vector3(0, 0.6, 0), 1.85, 8.4, skin)
	else:
		_pill(node, Vector3(0, 1.0, 0), 2.15, 8.2, _mat(st.top_color, {"back": back}))
		_tube(node, Vector3(0, -2.4, 0), 2.35, 1.8, _mat(st.top_color.darkened(0.14), {"back": back}))   # cuff
	if st.watch and not back:
		_tube(node, Vector3(0, -2.3, 0), 2.1, 1.2, _mat(Color("5a3e2c"), {"back": back}))           # the strap
		_ball(node, Vector3(1.9, -2.3, 0.4), Vector3(0.6, 0.9, 0.9), _mat(Color("8c96a4"), {"gloss": 0.7}))   # the face
	var fist := Node3D.new()
	fist.position = Vector3(0.2, -4.7, 0)
	node.add_child(fist)
	_fists["L" if back else "R"] = fist
	_ball(fist, Vector3.ZERO, Vector3(2.4, 2.6, 2.2), skin)
	_ball(fist, Vector3(1.6, 0.8, 1.0), Vector3(0.9, 1.2, 0.9), skin)  # thumb


func _build_upper_leg(node: Node3D, back: bool) -> void:
	_pill(node, Vector3.ZERO, 2.85, 12.6, _mat(fighter.stats.pants_color, {"back": back}))


func _build_lower_leg(node: Node3D, back: bool) -> void:
	var st := fighter.stats
	_pill(node, Vector3(0, 1.0, 0), 2.6, 10.0, _mat(st.pants_color, {"back": back}))
	if st.outfit == "hoodie":   # jogger cuffs gathered at the ankle
		_tube(node, Vector3(0, -3.4, 0), 2.75, 1.6, _mat(st.pants_color.darkened(0.22), {"back": back}))
	elif st.outfit in ["jumper", "raglan_tee"]:   # trousers rolled up at the ankle
		_tube(node, Vector3(0, -3.3, 0), 3.0, 1.9, _mat(st.pants_color.lightened(0.1), {"back": back}))
	var shoe := _mat(st.shoe_color, {"back": back, "gloss": 0.35})
	var ankle := Vector3(0, -4.0, 0)   # everything below turns at the ankle
	var foot := Node3D.new()
	foot.position = ankle
	node.add_child(foot)
	_feet["L" if back else "R"] = foot
	node = Node3D.new()
	node.position = -ankle
	foot.add_child(node)
	match st.shoe_style:
		"slip_on":
			_ball(node, Vector3(1.3, -5.7, 0), Vector3(4.2, 1.8, 2.5), shoe)
			_ball(node, Vector3(1.4, -6.8, 0), Vector3(4.5, 0.75, 2.65), _mat(st.shoe_accent, {"back": back}))
		"oxford":
			# A rounded leather lace-up with a dark sole and a little heel.
			_ball(node, Vector3(1.4, -5.5, 0), Vector3(4.2, 2.1, 2.6), shoe)
			_ball(node, Vector3(1.5, -6.8, 0), Vector3(4.45, 0.75, 2.7), _mat(st.shoe_accent, {"back": back}))
			_ball(node, Vector3(-2.0, -7.0, 0), Vector3(1.6, 0.9, 2.3), _mat(st.shoe_accent, {"back": back}))   # heel
			_ball(node, Vector3(2.4, -3.9, 0), Vector3(1.5, 0.55, 1.4), _mat(st.shoe_color.lightened(0.3), {"back": back}))   # laces
			_ball(node, Vector3(4.3, -5.0, 0), Vector3(1.1, 0.8, 1.6), _mat(st.shoe_color.lightened(0.18), {"back": back, "gloss": 0.6}))   # toe shine
		"light_up":
			_ball(node, Vector3(1.5, -5.3, 0), Vector3(4.4, 2.5, 2.8), shoe)
			_ball(node, Vector3(1.6, -6.7, 0), Vector3(4.7, 1.0, 2.9), _mat(st.shoe_color.darkened(0.35), {"back": back}))
			_ball(node, Vector3(2.8, -3.6, 0), Vector3(1.5, 0.6, 1.5), _mat(st.shoe_color.lightened(0.45), {"back": back}))   # laces
			var glow := _mat(st.shoe_accent, {"emit": 1.0, "outline": false})
			for x in [-1.6, 1.0, 3.6]:
				for z in [-2.75, 2.75]:
					_ball(node, Vector3(x, -6.4, z), Vector3(0.55, 0.55, 0.3), glow)
		_:
			_ball(node, Vector3(1.4, -5.5, 0), Vector3(4.3, 2.2, 2.6), shoe)
			_ball(node, Vector3(1.5, -6.8, 0), Vector3(4.6, 0.9, 2.75), _mat(Color("ececf0"), {"back": back}))
			_ball(node, Vector3(2.6, -3.9, 0), Vector3(1.4, 0.5, 1.4), _mat(st.shoe_color.lightened(0.5), {"back": back}))   # laces
			for z in [-2.45, 2.45]:   # the coloured side patch
				_ball(node, Vector3(-0.4, -5.4, z), Vector3(1.6, 0.9, 0.3), _mat(st.shoe_accent, {"back": back, "outline": false}))


# --- Snowball ------------------------------------------------------------------------

func _fur(back := false, stripe_axis := Vector3.ZERO, density := 0.9) -> ShaderMaterial:
	var opts := {"back": back}
	if fighter.stats.fur_pattern == "tiger" and stripe_axis != Vector3.ZERO:
		opts.stripes = density
		opts.stripe_axis = stripe_axis
	return _mat(fighter.stats.skin_color, opts)


func _build_cat() -> void:
	var st := fighter.stats
	# The body: lying flat along x, fuller at the chest and the rump.
	var body := _part("Torso")
	var fur := _fur(false, Vector3.RIGHT, 0.95)
	_pill(body, Vector3(0.4, 0, 0), 4.8, 19.0, fur, Vector3(0, 0, PI / 2), 0.95)
	_ball(body, Vector3(7.2, -1.4, 0), Vector3(3.6, 4.0, 4.2), fur)    # chest fluff
	_hips = _ball(body, Vector3(-6.0, 0.4, 0), Vector3(5.2, 5.0, 4.7), fur)    # rump
	_hips_scale = _hips.scale
	_build_welt(body, Vector3(-9.6, 0.6, 0), 0.9)

	var head := _part("Head")
	var hfur := _fur(false, Vector3.BACK, 1.4)
	var skull := Vector3.ZERO
	var radii := Vector3(5.3, 5.0, 5.2)
	_ball(head, skull, radii, hfur)
	_ball(head, Vector3(4.1, -1.7, 0), Vector3(2.6, 2.1, 2.7), _fur())             # muzzle
	_ball(head, Vector3(6.5, -0.6, 0), Vector3(0.6, 0.55, 0.8), _mat(st.top_accent.darkened(0.1)))   # nose
	for z in [-3.3, 3.3]:
		_ball(head, Vector3(-3.4, -2.4, z), Vector3(2.6, 2.0, 2.1), _fur())         # cheek fluff
	_ball(head, Vector3(-0.4, 4.5, 0), Vector3(2.6, 1.1, 2.4), _mat(st.hair_color))   # the grey patch
	var pink := _mat(st.top_accent, {"outline": false})
	for side in [-1.0, 1.0]:
		var ear := Node3D.new()
		ear.position = Vector3(0.4, 3.6, 2.9 * side)
		head.add_child(ear)
		_spike(ear, Vector3.ZERO, Vector3(0.15, 1.0, 0.3 * side), 2.3, 4.6, _fur())
		_ball(ear, Vector3(0.95, 1.6, 0.35 * side), Vector3(0.35, 1.5, 0.9), pink, Vector3(0, 0, -0.15))
		_ears.append({"node": ear, "side": side})
	var whisker := _mat(Color(0.75, 0.73, 0.8), {"outline": false})
	for side in [-1.0, 1.0]:
		for tilt in [0.12, -0.12]:
			var dir := Vector3(0.75, tilt, 0.65 * side)
			_add(head, _mesh("cylinder", 0.12, 5.0), whisker, Vector3(5.2, -1.9 + tilt * 4.0, 2.0 * side) + dir.normalized() * 2.5,
					Basis(Quaternion(Vector3.UP, dir.normalized())))
	_build_eyes(head, skull, radii, 30.0, 12.0, true)
	_build_mouth(head, Vector3(4.1, -1.7, 0), Vector3(2.6, 2.1, 2.7), -35.0, true)
	_sweat = _ball(head, Vector3(-2.0, 5.0, 3.0), Vector3(0.7, 1.0, 0.5), _mat(SWEAT, {"emit": 0.4}))
	_sweat.visible = false

	for side: String in ["L", "R"]:
		var back := side == "L"
		var leg := _fur(back, Vector3.UP, 1.5)
		_pill(_part("UpperArm" + side), Vector3(0, 0.2, 0), 2.1, 9.0, leg)
		var paw := _part("LowerArm" + side)
		_pill(paw, Vector3(0, 0.6, 0), 1.9, 8.0, leg)
		_ball(paw, Vector3(0.9, -3.9, 0), Vector3(2.4, 1.5, 2.1), _fur(back))
		var claw := _mat(Color.WHITE)
		for z in [-1.0, 0.0, 1.0]:
			_claws.append(_spike(paw, Vector3(2.8, -3.9, z), Vector3(1.0, -0.35, 0), 0.4, 2.0, claw))
		_ball(_part("UpperLeg" + side), Vector3(0, 0.3, 0), Vector3(3.3, 5.6, 3.1), leg)   # thigh
		var hind := _part("LowerLeg" + side)
		_pill(hind, Vector3(0, 0.6, 0), 1.9, 8.5, leg)
		_ball(hind, Vector3(0.9, -4.2, 0), Vector3(2.4, 1.5, 2.1), _fur(back))
	for i in 2:
		_pill(_part("Tail%d" % (i + 1)), Vector3.ZERO, 1.8 - 0.15 * i, 10.0, _fur(false, Vector3.UP, 1.6))


# --- The snow tiger (Snowball's ultimate) -----------------------------------------------------------
# Same rig as the cat, but a predator: a long muscled body with a shoulder hump and shaggy belly fur, a broad
# head with a heavy brow, a white muzzle and a spiky cheek ruff, short round dark-tipped ears, glowing ice eyes
# under a scowl, fangs over the lip, a frost mark on the forehead and ice claws. Stripes taper like a real
# tiger's (toon.gdshader stripe_mode 1 and 2).

## A fur mesh striped in its part's space: re-materials `mi` once it is placed. Mode 0 bands run along y.
func _tiger_fur(mi: MeshInstance3D, mode: int, density: float, back := false) -> MeshInstance3D:
	mi.material_override = _mat(fighter.stats.skin_color, {"stripes": density, "stripe_mode": mode, "part": mi.transform,
			"stripe_axis": Vector3.UP, "stripe_cut": 0.25 if mode == 0 else 0.5, "back": back})
	return mi


func _build_tiger() -> void:
	var st := fighter.stats
	var fur := _mat(st.skin_color)
	var white := _mat(Color("fbfdff"))
	var dark := _mat(st.hair_color)
	var ice := _mat(st.eye_color, {"emit": 0.85, "ink": 1.0})

	var body := _part("Torso")
	_tiger_fur(_pill(body, Vector3(0.4, 0, 0), 5.0, 19.5, fur, Vector3(0, 0, PI / 2), 0.95), 1, 1.15)
	_tiger_fur(_ball(body, Vector3(6.2, 0.7, 0), Vector3(4.8, 5.1, 4.6), fur), 1, 1.15)    # shoulders
	_hips = _tiger_fur(_ball(body, Vector3(-6.0, 0.6, 0), Vector3(5.4, 5.2, 4.8), fur), 1, 1.15)
	_hips_scale = _hips.scale
	_ball(body, Vector3(8.6, -2.6, 0), Vector3(2.5, 3.0, 3.4), white)               # chest ruff
	for x in [-6.0, -2.5, 1.0, 4.5]:                                                  # shaggy belly fur
		for z in [-2.6, 2.6]:
			_spike(body, Vector3(x, -3.6, z), Vector3(-0.25, -1.0, 0.35 * signf(z)), 1.3, 2.6, white)
	_build_welt(body, Vector3(-9.8, 0.8, 0), 0.9)

	var head := _part("Head")
	var skull := Vector3.ZERO
	var radii := Vector3(5.4, 5.0, 5.6)
	_tiger_fur(_ball(head, skull, radii, fur), 2, 1.0)
	_tiger_fur(_ball(head, Vector3(1.6, 2.5, 0), Vector3(3.6, 1.9, 4.6), fur), 2, 1.0)   # the heavy brow
	var snout := Vector3(4.3, -1.9, 0)
	var snout_r := Vector3(3.0, 2.4, 3.1)
	_ball(head, snout, snout_r, fur)
	for z in [-1.3, 1.3]:
		_ball(head, Vector3(5.5, -2.2, z), Vector3(1.7, 1.4, 1.5), white)             # muzzle pads
	_ball(head, Vector3(3.4, -3.9, 0), Vector3(2.2, 1.3, 2.2), white)                # chin
	_ball(head, Vector3(7.0, -0.8, 0), Vector3(0.85, 0.75, 1.3), _mat(Color("2a3046"), {"gloss": 0.5}))   # nose
	for side in [-1.0, 1.0]:   # the cheek ruff: a fluffy base and spikes sweeping back and down
		var cheek := Vector3(-3.0, -2.0, 3.6 * side)
		_tiger_fur(_ball(head, cheek, Vector3(3.0, 2.7, 2.4), fur), 2, 1.0)
		for dir: Vector3 in [Vector3(-1.0, 0.1, 0.4), Vector3(-0.8, -0.6, 0.4), Vector3(-0.2, -1.0, 0.4)]:
			_spike(head, cheek + Vector3(-1.2, -0.4, 0.6 * side), Vector3(dir.x, dir.y, dir.z * side), 1.5, 3.4, fur)
	var inner := _mat(st.top_accent, {"outline": false})
	for side in [-1.0, 1.0]:   # short, round ears with dark tips
		var ear := Node3D.new()
		ear.position = Vector3(-0.6, 3.6, 3.1 * side)
		head.add_child(ear)
		_ball(ear, Vector3(0, 1.2, 0), Vector3(1.9, 1.8, 0.9), fur, Vector3(0, 0, 0.3))
		_ball(ear, Vector3(-0.4, 2.2, 0), Vector3(1.6, 0.9, 1.0), dark, Vector3(0, 0, 0.3))
		_ball(ear, Vector3(0.75, 0.9, 0.3 * side), Vector3(0.75, 0.95, 0.55), inner, Vector3(0, 0, 0.3))
		_ears.append({"node": ear, "side": side})
	var whisker := _mat(Color("f4f8ff"), {"outline": false})
	for side in [-1.0, 1.0]:
		for tilt in [0.18, 0.0, -0.18]:
			var dir := Vector3(0.7, tilt, 0.7 * side).normalized()
			_add(head, _mesh("cylinder", 0.07, 3.8), whisker, Vector3(5.6, -2.0 + tilt * 4.0, 2.2 * side) + dir * 1.9,
					Basis(Quaternion(Vector3.UP, dir)))
	_build_eyes(head, skull, radii, 30.0, 12.0, true)
	for eye in _eyes:   # narrower eyes, hooded by a permanent scowl
		eye.white_scale *= Vector3(1.0, 0.8, 0.95)
		eye.pupil_scale *= Vector3(1.0, 0.85, 0.8)
		var b := _ball(eye.node, Vector3(0.45, 1.3, 0), Vector3(0.5, 0.6, 2.0), dark)
		_brows.append({"mesh": b, "side": eye.side, "tilt": 0.35, "y": 1.3})
	# A glowing frost mark on the brow: a little diamond.
	var mark := _on_surface(head, Vector3(1.6, 2.5, 0), Vector3(3.6, 1.9, 4.6), 0.0, 50.0)
	_spike(mark, Vector3.ZERO, Vector3.UP, 0.55, 1.3, ice)
	_spike(mark, Vector3.ZERO, Vector3.DOWN, 0.55, 0.9, ice)
	_build_mouth(head, snout, snout_r, -35.0, true)
	for z in [-0.9, 0.9]:   # fangs hanging over the lip
		_spike(head, Vector3(5.6, -3.2, z), Vector3(0.15, -1.0, 0), 0.38, 1.5, white)
	_sweat = _ball(head, Vector3(-2.0, 5.0, 3.0), Vector3(0.7, 1.0, 0.5), _mat(SWEAT, {"emit": 0.4}))
	_sweat.visible = false

	var claw := _mat(st.eye_color, {"emit": 0.6, "ink": 1.0})
	for side: String in ["L", "R"]:
		var back := side == "L"
		var fur_side := _mat(st.skin_color, {"back": back})
		_tiger_fur(_pill(_part("UpperArm" + side), Vector3(0, 0.2, 0), 2.5, 9.5, fur_side), 0, 1.3, back)
		var paw := _part("LowerArm" + side)
		_tiger_fur(_pill(paw, Vector3(0, 0.6, 0), 2.2, 8.2, fur_side), 0, 1.3, back)
		_ball(paw, Vector3(1.1, -3.9, 0), Vector3(2.9, 1.7, 2.5), _mat(st.skin_color, {"back": back}))
		for z in [-1.2, 0.0, 1.2]:
			_claws.append(_spike(paw, Vector3(3.4, -4.1, z), Vector3(1.0, -0.5, 0), 0.45, 2.6, claw))
		_tiger_fur(_ball(_part("UpperLeg" + side), Vector3(0, 0.3, 0), Vector3(3.9, 6.0, 3.5), fur_side), 0, 1.1, back)
		var hind := _part("LowerLeg" + side)
		_tiger_fur(_pill(hind, Vector3(0, 0.6, 0), 2.2, 8.7, fur_side), 0, 1.3, back)
		_ball(hind, Vector3(1.1, -4.2, 0), Vector3(2.9, 1.7, 2.5), _mat(st.skin_color, {"back": back}))
	for i in 2:
		var tail := _part("Tail%d" % (i + 1))
		_tiger_fur(_pill(tail, Vector3.ZERO, 2.1 - 0.2 * i, 10.5, fur), 0, 1.4)
		if i == 1:   # a dark tuft at the tip
			_ball(tail, Vector3(0, -4.6, 0), Vector3(2.0, 2.4, 2.0), dark)


## Her eyes are odd: amber is her right eye, blue her left. The one nearer the camera is the one the 2D art shows.
func _color_cat_eyes() -> void:
	if not _cat:
		return
	var st := fighter.stats
	for eye in _eyes:
		var near: bool = eye.side > 0.0
		var amber := near == (_facing > 0)
		var glow := {"emit": 0.7} if st.fur_pattern == "tiger" else {}
		(eye.white as MeshInstance3D).material_override = _mat(st.eye_color if amber else st.shoe_accent, glow)
