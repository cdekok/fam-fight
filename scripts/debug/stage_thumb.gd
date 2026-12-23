extends SceneTree
## Renders one stage's picture for the stage picker into assets/ui/stages/<id>.png. Run it after changing a stage's art
## (once per stage, not headless), then import:
##   godot --path . --resolution 1280x720 --script res://scripts/debug/stage_thumb.gd -- --level thuis

const SIZE := Vector2i(512, 288)

var _scene: Node
var _frames := 0


func _initialize() -> void:
	_scene = load("res://scenes/levels/test_arena.tscn").instantiate()
	root.add_child.call_deferred(_scene)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 5:
		return false
	_scene.spawn_weapons = false
	_scene._hud_layer.visible = false
	_scene.set_process(false)
	for f: Node2D in _scene.fighters:
		f.visible = false
	var view: Rect2 = _scene.level.view_rect
	_scene._camera.zoom = Vector2.ONE * 0.86
	_scene._camera.position = Vector2(view.get_center().x, view.end.y - 180.0 / 0.86)
	_scene._camera.offset = Vector2.ZERO
	_scene._camera.rotation = 0.0
	if _frames < 60:
		return false
	var image := root.get_texture().get_image()
	image.resize(SIZE.x, SIZE.y, Image.INTERPOLATE_LANCZOS)
	image.save_png("res://assets/ui/stages/%s.png" % root.get_node("Game").level_id)
	return true
