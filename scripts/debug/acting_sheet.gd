extends SceneTree
## Contact sheets of the fighters' acting: one row per fighter, time running to the right. Run (not headless):
##   godot --path . --script res://scripts/debug/acting_sheet.gd -- <out.png> <what> [ids=kai,chris] [frames=10] [step=3] [heavy] [seen=96] [left]
## <what>: "walk" (setting off, then stopping), "loop" (steady walking), "head", "gut", "back" or "leg" (a hit there;
## "heavy" knocks them down), "launch" (sent flying), "nutshot", "taunt", "ko" or any other face ("dizzy", "twang"...).
## `seen` is how many game units a picture covers: "seen=34" is a close-up of the face.
## "left" turns them round to face left.
## `step` is in physics frames (1/60 s) between two pictures.

const IDS := "chris,philas,kai,grandma,jan,ivar,janna,johan,snowball"
const LANE := 110.0     # game units between the fighters' floors
const CELL := 170

var _fighters: Array = []


func _initialize() -> void:
	root.get_node("Settings").fighters_3d = true
	_run.call_deferred()


func _option(key: String, usual: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(key + "="):
			return arg.trim_prefix(key + "=")
	return usual


func _walk(on: bool) -> void:
	for p in ["p1", "p2", "p3", "p4"]:
		if on:
			Input.action_press(p + "_right")
		else:
			Input.action_release(p + "_right")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var what := args[1]
	var ids := _option("ids", IDS).split(",")
	var frames := int(_option("frames", "10"))
	var step := int(_option("step", "3"))
	var seen := float(_option("seen", "96"))   # how much of the world one picture shows
	var world := Node2D.new()
	root.add_child(world)
	_rect(world, Rect2(-2000, -1000, 6000, 4000), Color("cfd8e6"))
	for i in ids.size():
		var ground := StaticBody2D.new()
		var shape := CollisionShape2D.new()
		var box := RectangleShape2D.new()
		box.size = Vector2(6000, 20)
		shape.shape = box
		ground.add_child(shape)
		ground.position = Vector2(0, i * LANE + 10)
		world.add_child(ground)
		for k in 100:   # ticks on the floor, to see whether the feet skate
			_rect(world, Rect2(-1000 + k * 20, i * LANE, 20, 12), Color("8a8f9c") if k % 2 == 0 else Color("737885"))
		var stats: Resource = load("res://data/fighters/%s.tres" % ids[i])
		var f: Node2D = load("res://scripts/fighter/%s.gd" % ("cat_fighter" if stats.rig == "cat" else "fighter")).new()
		f.stats = stats
		f.player_index = i % 4
		f.facing = -1 if "left" in args else 1
		f.position = Vector2(0, i * LANE - 30)
		world.add_child(f)
		_fighters.append(f)
	var cam := Camera2D.new()
	cam.zoom = Vector2.ONE * root.get_visible_rect().size.y / (seen * 1.3)
	cam.process_mode = Node.PROCESS_MODE_ALWAYS
	world.add_child(cam)
	for k in 50:
		await physics_frame
	if what in ["walk", "loop"]:
		_walk(true)
		for k in (50 if what == "loop" else 0):
			await physics_frame
	else:
		_hit(what, "heavy" in args)
	var sheet := Image.create(CELL * frames, CELL * ids.size(), false, Image.FORMAT_RGBA8)
	for frame in frames:
		if what == "walk" and frame == frames - 4:
			_walk(false)
		paused = true   # everybody holds still while the camera goes round
		for i in ids.size():
			var middle := Vector2(_fighters[i].torso.global_position.x, i * LANE - 36.0)
			if seen < 60.0:   # a close-up of the face
				middle = _fighters[i].parts["Head"].global_position
			cam.position = middle
			cam.force_update_scroll()
			await process_frame
			await process_frame
			var shot := root.get_texture().get_image()
			shot.convert(Image.FORMAT_RGBA8)
			var to_screen := root.get_final_transform() * root.get_canvas_transform()
			var side := int(seen * to_screen.get_scale().y)
			var part := shot.get_region(Rect2i(Vector2i(to_screen * middle) - Vector2i.ONE * (side / 2), Vector2i.ONE * side))
			part.resize(CELL, CELL, Image.INTERPOLATE_LANCZOS)
			sheet.blit_rect(part, Rect2i(0, 0, CELL, CELL), Vector2i(frame, i) * CELL)
		paused = false
		for k in step:
			await physics_frame
	sheet.save_png(args[0])
	quit()


func _rect(parent: Node, at: Rect2, col: Color) -> void:
	var rect := ColorRect.new()
	rect.color = col
	rect.position = at.position
	rect.size = at.size
	rect.z_index = -10
	parent.add_child(rect)


func _hit(what: String, heavy: bool) -> void:
	for f in _fighters:
		match what:
			"head", "gut", "leg", "back":
				var part: String = {"head": "Head", "leg": "LowerLegR"}.get(what, "Torso")
				var side := 1.0 if what == "back" else -1.0
				f.take_hit(11.0 if heavy else 7.0, Vector2(side * (220 if heavy else 130), -60), f.parts[part], heavy)
			"launch":
				f.take_hit(14.0, Vector2(-420, -300), f.parts["Head"], true)
			"nutshot":
				f.nutshot(-1.0)
			"taunt":
				if f.stats.taunt != "":
					f.start_taunt()
			"ko":
				f.kill()
			_:
				f._set_face(what, 100.0)
				f._dizzy_time = 100.0 if what == "dizzy" else 0.0
