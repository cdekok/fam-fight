extends SceneTree
## Records a fighter walking, to check the walk cycle without playing.
## Run (not headless):
##   godot --path . --script res://scripts/debug/walk_strip.gd -- <out_prefix> [fighter_id] [--2d]
## Saves <out_prefix>_idle.png standing, <out_prefix>_00.png ... _29.png (one frame every 1/30 s of walking, the
## camera following) and <out_prefix>_stop.png after letting go.

var _out := "user://walk"
var _f: Node2D
var _cam: Camera2D


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	var id := args[1] if args.size() > 1 and not args[1].begins_with("--") else "chris"
	root.get_node("Settings").fighters_3d = not ("--2d" in args)
	Engine.set_meta("puppet_density", 7.0)
	var world := Node2D.new()
	root.add_child(world)
	var bg := ColorRect.new()
	bg.color = Color("cfd8e6")
	bg.position = Vector2(-600, -300)
	bg.size = Vector2(4000, 600)
	bg.z_index = -10
	world.add_child(bg)
	var floor_body := StaticBody2D.new()
	floor_body.collision_layer = 1
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(4000, 40)
	shape.shape = rect
	floor_body.add_child(shape)
	floor_body.position = Vector2(1400, 20)
	world.add_child(floor_body)
	for i in 80:   # ticks on the floor, to see whether the feet skate
		var tick := ColorRect.new()
		tick.color = Color("8a8f9c") if i % 2 == 0 else Color("737885")
		tick.position = Vector2(-400 + i * 20, 0)
		tick.size = Vector2(20, 40)
		world.add_child(tick)
	var stats: Resource = load("res://data/fighters/%s.tres" % id)
	var script: GDScript = load("res://scripts/fighter/cat_fighter.gd" if stats.rig == "cat"
			else "res://scripts/fighter/fighter.gd")
	_f = script.new()
	_f.stats = stats
	_f.player_index = 0
	_f.facing = 1
	_f.position = Vector2(0, -30)
	world.add_child(_f)
	_cam = Camera2D.new()
	_cam.zoom = Vector2.ONE * 3.0
	world.add_child(_cam)
	_run.call_deferred()


func _process(_delta: float) -> bool:
	if _f and _f.torso:
		_cam.position = Vector2(_f.torso.global_position.x, -20)
	return false


func _run() -> void:
	await create_timer(1.0).timeout
	await _save(_out + "_idle.png")
	Input.action_press("p1_right")
	await create_timer(1.2).timeout
	for i in 30:
		await _save("%s_%02d.png" % [_out, i])
		await create_timer(1.0 / 30.0).timeout
	Input.action_release("p1_right")
	await create_timer(0.6).timeout
	await _save(_out + "_stop.png")
	quit()


func _save(file: String) -> void:
	await process_frame
	root.get_viewport().get_texture().get_image().save_png(file)
