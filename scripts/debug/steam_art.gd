extends SceneTree
## Makes the Steam library pictures of the game (for a non-Steam shortcut, on the Steam Deck or elsewhere) in
## tools/art/steam/: the real fighters, caught in the middle of a move and stuck on a sunburst like the app icon's.
## Run it after changing the fighters' looks or the logo (not headless):
##   godot --path . --quit-after 3000 --script res://scripts/debug/steam_art.gd [-- <what> [<out folder>]]
## <what>: "capsule", "wide", "hero" or "logo" (default: all of them).
## The game's classes are loaded while running: a --script is compiled before the autoloads they need exist.

const OUT := "res://tools/art/steam"
const SIZES := {"capsule": Vector2i(600, 900), "wide": Vector2i(920, 430), "hero": Vector2i(3840, 1240),
	"logo": Vector2i(1280, 720)}
const DRAWN_AT := {"capsule": 2, "wide": 2, "hero": 1, "logo": 1}   # drawn this much bigger, then scaled down
const HERO_STAGE := "thuis"
const HERO_TOP := 740        # how far down the stage the strip starts

## When each act is at its best, in physics ticks after it starts. They all start so that they peak together.
const PEAK := {"punch": 14, "punch_up": 14, "kick": 24, "jump_punch": 38, "taunt": 95, "cheer": 150}
const LAST_TICK := 215
const JUMPED := 24           # ticks from the jump to the punch
const DETAIL := 12.0         # texels per game unit of the cut-outs
const INK_WIDTH := 0.5       # the outlines, in game units
const STICKER_WIDTH := 1.5
const HAZE := 0.2            # the logo: anything fainter than this is left-over haze, not an edge

## Who is in which picture, back to front: fighter, act, where the middle of the body goes, pixels per game unit,
## tilt in radians, and whether they face left.
const CAST := {
	"capsule": [
		["janna", "cheer", Vector2(210, 505), 5.2, -0.05, false],
		["johan", "punch_up", Vector2(400, 505), 5.2, 0.05, true],
		["grandma", "taunt", Vector2(75, 545), 5.6, -0.05, false],
		["jan", "punch_up", Vector2(530, 545), 5.6, 0.05, true],
		["ivar", "cheer", Vector2(304, 610), 6.0, 0.0, false],
		["chris", "punch", Vector2(110, 700), 7.0, -0.08, false],
		["philas", "kick", Vector2(500, 700), 7.0, 0.05, true],
		["kai", "jump_punch", Vector2(245, 755), 8.2, -0.1, false],
		["snowball", "punch", Vector2(440, 815), 8.0, -0.05, true],
	],
	"wide": [
		["janna", "cheer", Vector2(240, 178), 4.0, 0.0, false],
		["johan", "punch_up", Vector2(695, 178), 4.0, 0.0, true],
		["grandma", "taunt", Vector2(50, 210), 4.2, -0.05, false],
		["jan", "punch_up", Vector2(872, 215), 4.2, 0.05, true],
		["chris", "punch", Vector2(105, 292), 5.4, -0.05, false],
		["philas", "kick", Vector2(795, 285), 5.4, 0.05, true],
		["kai", "jump_punch", Vector2(228, 350), 5.6, -0.1, false],
		["ivar", "cheer", Vector2(668, 345), 5.2, 0.0, true],
		["snowball", "punch", Vector2(490, 362), 5.4, 0.0, true],
	],
	"hero": [
		["grandma", "taunt", Vector2(1290, 828), 11.0, 0.0, false],
		["johan", "punch_up", Vector2(3370, 868), 11.0, 0.0, true],
		["janna", "cheer", Vector2(1690, 862), 11.0, 0.0, false],
		["jan", "punch_up", Vector2(2930, 852), 11.5, 0.0, true],
		["chris", "punch", Vector2(1960, 818), 13.0, 0.0, false],
		["philas", "kick", Vector2(2660, 818), 13.0, 0.0, true],
		["ivar", "cheer", Vector2(3160, 945), 12.0, 0.0, true],
		["kai", "jump_punch", Vector2(2290, 640), 13.0, -0.15, false],
		["snowball", "punch", Vector2(2330, 935), 13.0, 0.0, true],
	],
	"logo": [],
}

## An ink outline and a wide white edge round it, like a sticker. The game's own outline shader takes too few samples for
## an edge this wide: hair and whiskers come out ragged.
const STICKER := "shader_type canvas_item;
render_mode blend_premul_alpha;
uniform float width;
uniform float sticker_width;
float spread(sampler2D tex, vec2 uv, vec2 px, float radius) {
	float most = 0.0;
	for (int ring = 1; ring <= 4; ring++) {
		for (int i = 0; i < 40; i++) {
			float a = float(i) * TAU / 40.0;
			most = max(most, textureLod(tex, uv + vec2(cos(a), sin(a)) * px * radius * float(ring) / 4.0, 0.0).a);
		}
	}
	return most;
}
void fragment() {
	vec2 px = 1.0 / vec2(textureSize(TEXTURE, 0));
	vec4 c = texture(TEXTURE, UV);
	float ink = max(c.a, spread(TEXTURE, UV, px, width));
	float edge = max(ink, spread(TEXTURE, UV, px, sticker_width));
	COLOR = vec4(c.rgb + vec3(0.094, 0.078, 0.11) * (ink - c.a) + vec3(edge - ink), edge);
}
"

var _sticker_shader := Shader.new()
var _art: GDScript           # MenuArt
var _cutouts := {}           # "id act" -> ImageTexture, the body's middle in the centre


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var all := args.is_empty() or args[0] == "all"
	var names: Array = SIZES.keys() if all else [args[0]]
	var out := args[1] if args.size() > 1 else ProjectSettings.globalize_path(OUT)
	DirAccess.make_dir_recursive_absolute(out)
	root.get_node("Settings").fighters_3d = true
	root.get_node("Settings").effects = "high"
	root.get_node("Audio").hush_world = true
	_sticker_shader.code = STICKER
	_art = load("res://scripts/ui/menu_art.gd")
	await _cut_out(names)
	for what: String in names:
		var image: Image
		if what == "logo":
			image = _see_through(await _picture(what, Color.BLACK), await _picture(what, Color.WHITE))
		else:
			image = await _picture(what)
		image.save_png(out.path_join(what + ".png"))
		print("saved ", what, " ", image.get_size())
	quit()


# --- The fighters -------------------------------------------------------------------

## Plays everybody's act, stops the clock at the peak and keeps a big render of each.
func _cut_out(names: Array) -> void:
	var lanes := _viewport(Vector2i(64, 64))
	lanes.canvas_transform = Transform2D(0.0, Vector2.ONE, 0.0, Vector2.ZERO)   # small while they move
	var fighters := {}
	for what: String in names:
		for c: Array in CAST[what]:
			var key := "%s %s" % [c[0], c[1]]
			if not fighters.has(key):
				fighters[key] = _fighter(lanes, c[0], Vector2(fighters.size() * 600.0, 0))
	if fighters.is_empty():
		return
	for tick in LAST_TICK:
		await physics_frame
		for key: String in fighters:
			var act := key.get_slice(" ", 1)
			_act(fighters[key], act, tick - (LAST_TICK - 1 - int(PEAK[act])))
	paused = true
	lanes.canvas_transform = Transform2D(0.0, Vector2.ONE * DETAIL, 0.0, Vector2.ZERO)
	for f: Node2D in fighters.values():
		f.puppet.tight = false
		f.puppet._sync(0.0)   # picks up the new resolution
	await process_frame
	await RenderingServer.frame_post_draw
	for key: String in fighters:
		var image: Image = fighters[key].puppet._viewport.get_texture().get_image()
		image.generate_mipmaps()
		_cutouts[key] = ImageTexture.create_from_image(image)
	lanes.queue_free()
	paused = false


func _fighter(lanes: Node, id: String, at: Vector2) -> Node2D:
	var ground := StaticBody2D.new()
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2(500, 20)
	shape.shape = box
	ground.add_child(shape)
	ground.position = at + Vector2(0, 10)
	lanes.add_child(ground)
	var stats: Resource = load("res://data/fighters/%s.tres" % id)
	var f: Node2D = load("res://scripts/fighter/%s.gd" % ("cat_fighter" if stats.rig == "cat" else "fighter")).new()
	f.stats = stats
	f.input_slot = 4   # nobody's keys
	f.facing = 1
	f.position = at + Vector2(0, -34)
	lanes.add_child(f)
	f.show_marker = false
	return f


func _act(f: Node2D, act: String, tick: int) -> void:
	if tick == 0:
		match act:
			"punch":
				f._start_move("punch", 0.0)
			"punch_up":
				f._start_move("punch", -1.0)
			"kick":
				f._start_move("kick", 0.0)
			"jump_punch":
				f.launch_up(330.0)
			"taunt", "cheer":
				f.start_taunt()
	elif tick == JUMPED and act == "jump_punch":
		f._start_move("punch", 0.0)


# --- The pictures -------------------------------------------------------------------

func _viewport(size: Vector2i) -> SubViewport:
	var view := SubViewport.new()
	view.size = size
	view.world_2d = World2D.new()
	view.transparent_bg = true
	view.msaa_2d = Viewport.MSAA_8X
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	return view


func _picture(what: String, paper := Color.BLACK) -> Image:
	var size := Vector2(SIZES[what])
	var k: int = DRAWN_AT[what]
	var view := _viewport(SIZES[what] * k)
	var page := Node2D.new()
	page.scale = Vector2.ONE * k
	page.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	view.add_child(page)
	_layer(page, func(ci: Node2D) -> void: ci.draw_rect(Rect2(Vector2.ZERO, size), paper))
	if what == "hero":
		var stage := Sprite2D.new()
		stage.texture = ImageTexture.create_from_image(await _stage(SIZES[what]))
		stage.centered = false
		page.add_child(stage)
	_layer(page, _draw_back.bind(what, size))
	for c: Array in CAST[what]:
		page.add_child(_sticker(c))
	_layer(page, _draw_front.bind(what, size))
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := view.get_texture().get_image()
	view.queue_free()
	image.convert(Image.FORMAT_RGB8)
	if k > 1:
		image.resize(SIZES[what].x, SIZES[what].y, Image.INTERPOLATE_LANCZOS)
	return image


## The same picture on black and on white, back to a see-through one. (Drawn straight on a clear background, the faint
## edges of the many layers of ink add up to solid boxes around the letters.)
func _see_through(on_black: Image, on_white: Image) -> Image:
	var image := Image.create(on_black.get_width(), on_black.get_height(), false, Image.FORMAT_RGBA8)
	for y in image.get_height():
		for x in image.get_width():
			var c := on_black.get_pixel(x, y)
			var alpha := clampf(1.0 - (on_white.get_pixel(x, y).g - c.g), 0.0, 1.0)
			if alpha > HAZE:
				image.set_pixel(x, y, Color(minf(c.r / alpha, 1.0), minf(c.g / alpha, 1.0), minf(c.b / alpha, 1.0),
						(alpha - HAZE) / (1.0 - HAZE)))
	return image


func _layer(page: Node2D, painter: Callable) -> void:
	var layer := Node2D.new()
	layer.draw.connect(func() -> void: painter.call(layer))
	page.add_child(layer)


func _sticker(c: Array) -> Sprite2D:
	var look := ShaderMaterial.new()
	look.shader = _sticker_shader
	look.set_shader_parameter("width", INK_WIDTH * DETAIL)
	look.set_shader_parameter("sticker_width", STICKER_WIDTH * DETAIL)
	var sprite := Sprite2D.new()
	sprite.texture = _cutouts["%s %s" % [c[0], c[1]]]
	sprite.material = look
	sprite.position = c[2]
	sprite.rotation = c[4]
	sprite.scale = Vector2(-1.0 if c[5] else 1.0, 1.0) * float(c[3]) / DETAIL
	return sprite


## One of the game's stages without anybody in it, as wide as the picture. Its layers only line up on the game's own screen, so
## that is what gets drawn; the picture is a strip of it.
func _stage(size: Vector2i) -> Image:
	root.get_node("Game").level_id = HERO_STAGE
	var view := _viewport(Vector2i(size.x, size.x * 9 / 16))
	view.size_2d_override = Vector2i(640, 360)   # the game's own screen: parallax counts in its pixels
	view.size_2d_override_stretch = true
	var arena: Node = load("res://scenes/levels/test_arena.tscn").instantiate()
	view.add_child(arena)
	for i in 40:
		await process_frame
		arena.spawn_weapons = false
		arena._hud_layer.visible = false
		arena.set_process(false)
		for f: Node2D in arena.fighters:
			f.visible = false
		var seen: Rect2 = arena.level.view_rect
		arena._camera.zoom = Vector2.ONE * 640.0 / seen.size.x
		arena._camera.position = seen.get_center()
		arena._camera.offset = Vector2.ZERO
		arena._camera.rotation = 0.0
	await RenderingServer.frame_post_draw
	var image := view.get_texture().get_image()
	view.queue_free()
	return image.get_region(Rect2i(Vector2i(0, HERO_TOP), size))


func _draw_back(ci: Node2D, what: String, size: Vector2) -> void:
	if what not in ["capsule", "wide"]:
		return
	var middle := size * (Vector2(0.5, 0.42) if what == "capsule" else Vector2(0.5, 0.5))
	ci.draw_rect(Rect2(Vector2.ZERO, size), Color("173c8c"))
	_art.sunburst(ci, middle, size.length(), 28, 0.06, Color("1f4fa8"), Color("3576d8"))
	for i in 24:   # light behind the logo
		ci.draw_circle(middle, size.y * 0.42 * (1.0 - i / 24.0), Color(0.65, 0.86, 1.0, 0.03))
	# Comic dots coming up from the bottom, and down from the top.
	var step := 13.0
	for row in 14:
		var r := step * 0.48 * (1.0 - row / 14.0)
		var x := step * 0.5 * (row % 2)
		while x < size.x + step:
			ci.draw_circle(Vector2(x, size.y - row * step * 0.7), r, Color("0f2a66"))
			ci.draw_circle(Vector2(x, row * step * 0.7), r * 0.8, Color("0f2a66"))
			x += step


func _draw_front(ci: Node2D, what: String, size: Vector2) -> void:
	match what:
		"capsule":
			_logo(ci, Vector2(300, 190), 175.0)
		"wide":
			_logo(ci, Vector2(460, 150), 118.0)
		"logo":
			_logo(ci, size / 2.0 - Vector2(0, 14), 310.0)


## The title screen's logo: FAM over FIGHT!, `tall` pixels a letter, on a solid block of ink.
func _logo(ci: Node2D, at: Vector2, tall: float) -> void:
	var k := tall / 66.0
	ci.draw_set_transform(at, -0.045, Vector2.ONE)
	var words := [["FAM", Vector2(0, -28) * k, int(62 * k), 0.4, _art.LOGO_BLUE],
			["FIGHT!", Vector2(0, 28) * k, int(tall), 1.1, Color("c0392b")]]
	for w: Array in words:
		_ink_block(ci, w[1], w[0], w[2], w[3], 2.0 * k)
	for w: Array in words:
		_art.logo_text(ci, w[1], w[0], w[2], w[3], 2.0 * k, -1.0, _art.GOLD, w[4])
	ci.draw_set_transform(Vector2.ZERO)


## Solid ink behind and under a word of MenuArt.logo_text (the same sums, so the letters line up).
func _ink_block(ci: Node2D, center: Vector2, text: String, size: int, t: float, bob: float) -> void:
	var font: Font = load("res://assets/fonts/LilitaOne-Regular.ttf")
	var x := center.x - font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x / 2.0
	var outline := maxi(3, size / 5)
	for i in text.length():
		var at := Vector2(x, center.y + size * 0.35 + sin(t * 4.0 + i * 0.6) * bob)
		for step in 9:
			for side in 12:   # a bit wider than the outline (one thick stroke gets clipped at the logo's size)
				var off := Vector2.from_angle(side * TAU / 12.0) * outline * 0.2 + Vector2(0, outline * 0.1 * step)
				ci.draw_string_outline(font, at + off, text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline * 2, _art.INK)
		x += font.get_string_size(text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
