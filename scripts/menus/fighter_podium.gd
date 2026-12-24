class_name FighterPodium
extends Node2D
## The live fighters on the character select: one real fighter per player, standing in their panel. Each has a floor
## and two walls of its own. `present` swaps who is standing there; `flourish` has them throw a punch or a kick.
## They press input actions of their own (the computer players' p5_..p8_), so the players' keys don't move them.

const SLOTS := 4
const HALF := 21.0       # from the middle of a spot to its walls

var spots: Array[Vector2] = []      # where each player's fighter stands (this node's units)
var _fighters: Array[Fighter] = [null, null, null, null]
var _shown: Array[String] = ["", "", "", ""]
var _held := {}                     # action -> seconds left to hold it


func _ready() -> void:
	Audio.hush_world = true
	for at in spots:
		_wall(at + Vector2(0, 20), Vector2(HALF * 2.0 + 20.0, 40))
		for side: float in [-1.0, 1.0]:
			_wall(at + Vector2(side * (HALF + 4.0), -100), Vector2(8, 280))


func _exit_tree() -> void:
	Audio.hush_world = false
	for action: StringName in _held:
		Input.action_release(action)


func _wall(at: Vector2, extent: Vector2) -> void:
	var body := StaticBody2D.new()
	body.position = at
	body.collision_layer = Fighter.WORLD_LAYER
	body.collision_mask = 0
	var shape := RectangleShape2D.new()
	shape.size = extent
	var collision := CollisionShape2D.new()
	collision.shape = shape
	body.add_child(collision)
	add_child(body)


## Puts the fighter with these stats on player `p`'s spot, or nobody (null).
func present(p: int, stats: FighterStats) -> void:
	var id := MatchIntro._id(stats) if stats else ""
	if id == _shown[p]:
		return
	_shown[p] = id
	if _fighters[p]:
		_fighters[p].queue_free()
		_fighters[p] = null
	if stats == null:
		return
	var f: Fighter = CatFighter.new() if stats.rig == "cat" else Fighter.new()
	f.player_index = p
	f.input_slot = InputManager.MAX_PLAYERS + p
	f.stats = stats
	f.color = Game.PLAYER_COLORS[p]
	f.position = spots[p] + Vector2(0, -34)
	f.facing = 1 if p < 2 else -1
	add_child(f)
	f.show_marker = false
	_fighters[p] = f


func flourish(p: int) -> void:
	if _fighters[p]:
		_press(p, "attack" if randf() < 0.6 else "kick")


func _press(p: int, action: String) -> void:
	var action_name := StringName(InputManager.action_for(InputManager.MAX_PLAYERS + p, action))
	Input.action_press(action_name)
	_held[action_name] = 0.06


func _physics_process(delta: float) -> void:
	for action: StringName in _held.keys():
		_held[action] -= delta
		if _held[action] <= 0.0:
			_held.erase(action)
			Input.action_release(action)
