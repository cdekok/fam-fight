extends SceneTree
## A close-up model sheet of the fighters, to check their art (3D puppets or 2D sprites) without playing.
## Run (not headless):
##   godot --path . --script res://scripts/debug/puppet_sheet.gd -- <out_prefix> [faces] [--2d]
## Saves <out_prefix>.png with all the fighters standing on a floor, zoomed in. With "faces", also saves
## <out_prefix>_<face>.png for every facial expression. "--2d" draws the 2D sprites instead, for comparison.
## "--tiger" turns Snowball into her ultimate's snow tiger (zoom in on her with "--close 3").

const IDS := ["chris", "philas", "kai", "snowball", "grandma", "jan", "ivar", "janna", "johan"]
const FACES := ["blink", "shout", "angry", "hurt", "wince", "launch", "dizzy", "sting_back", "ko"]

var _out := "user://sheet"
var _fighters: Array = []   # Fighter (not typed: this script compiles before the autoloads exist)


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	root.get_node("Settings").fighters_3d = not ("--2d" in args)
	var world := Node2D.new()
	root.add_child(world)
	var bg := ColorRect.new()
	bg.color = Color("cfd8e6")
	bg.position = Vector2(-400, -300)
	bg.size = Vector2(800, 600)
	bg.z_index = -10
	world.add_child(bg)
	var floor_body := StaticBody2D.new()
	floor_body.collision_layer = 1   # Fighter.WORLD_LAYER
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(800, 40)
	shape.shape = rect
	floor_body.add_child(shape)
	floor_body.position = Vector2(0, 20)
	world.add_child(floor_body)
	var ground := ColorRect.new()
	ground.color = Color("8a8f9c")
	ground.position = Vector2(-400, 0)
	ground.size = Vector2(800, 40)
	world.add_child(ground)
	for i in IDS.size():
		var stats: Resource = load("res://data/fighters/%s.tres" % IDS[i])
		if IDS[i] == "snowball" and "--tiger" in args:
			stats = load("res://scripts/fighter/ultimates/close_relative.gd").tiger_stats(stats)
		var script: GDScript = load("res://scripts/fighter/cat_fighter.gd" if stats.rig == "cat"
				else "res://scripts/fighter/fighter.gd")
		var f: Node2D = script.new()
		f.stats = stats
		f.player_index = i % 4
		f.facing = 1 if i % 2 == 0 else -1
		f.position = Vector2(-208 + i * 52, -30)
		world.add_child(f)
		_fighters.append(f)
	var cam := Camera2D.new()
	cam.zoom = Vector2.ONE * 1.35
	cam.position = Vector2(0, -26)
	var close := args.find("--close")   # zoom in on one fighter (0-8)
	if close != -1 and close + 1 < args.size():
		cam.zoom = Vector2.ONE * (5.0 if "--tiger" in args and int(args[close + 1]) == 3 else 8.0)
		cam.position = Vector2(-208 + int(args[close + 1]) * 52, -30)
	world.add_child(cam)
	_run.call_deferred(args)


func _run(args: PackedStringArray) -> void:
	await create_timer(1.6).timeout
	await _save(_out + ".png")
	if "faces" in args:
		for face: String in FACES:
			for f in _fighters:
				if face == "ko":
					f.alive = false
					f._face = ""
				else:
					f._set_face(face, 100.0)
					f._dizzy_time = 100.0 if face == "dizzy" else 0.0
			await create_timer(0.25).timeout
			await _save("%s_%s.png" % [_out, face])
	quit()


func _save(file: String) -> void:
	await process_frame
	await process_frame
	root.get_viewport().get_texture().get_image().save_png(file)
