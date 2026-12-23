class_name AttractBrawl
extends Node2D
## The title screen's street brawl: three of the family (driven by Bots) slugging it out behind the menu. Whoever is
## knocked out is swapped for somebody else after a moment. World sounds are hushed so the menu music has the floor.

const COUNT := 3
const RESPAWN := 1.6

var floor_y := 138.0
var half_width := 230.0
var _fighters: Array[Fighter] = []
var _wait: Array[float] = []
var _bag: Array = []


func _ready() -> void:
	Audio.hush_world = true
	_wall(Vector2(0, floor_y + 20.0), Vector2(half_width * 2.0 + 200.0, 40.0))
	for side: float in [-1.0, 1.0]:
		_wall(Vector2(side * (half_width + 20.0), floor_y - 200.0), Vector2(40.0, 500.0))
	for i in COUNT:
		_fighters.append(null)
		_wait.append(0.0)
		_spawn(i, Vector2((i - 1) * 110.0, floor_y - 34.0))


func _exit_tree() -> void:
	Audio.hush_world = false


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


func _next_pick() -> FighterStats:
	if _bag.is_empty():
		_bag = Game.ROSTER.map(func(e: Dictionary) -> FighterStats: return e.stats)
		_bag.shuffle()
	return _bag.pop_back()


func _spawn(i: int, at: Vector2) -> void:
	var pick := _next_pick()
	var f: Fighter = CatFighter.new() if pick.rig == "cat" else Fighter.new()
	f.player_index = i
	f.input_slot = InputManager.MAX_PLAYERS + i
	f.stats = pick
	f.color = Game.PLAYER_COLORS[i]
	f.position = at
	f.facing = 1 if at.x < 0.0 else -1
	add_child(f)
	f.show_marker = false
	f.hit_landed.connect(func(strength: float, where: Vector2, col: Color) -> void:
		Vfx.burst(self, where, col, strength))
	var bot := Bot.new()
	bot.use_ultimate = false
	f.add_child(bot)
	_fighters[i] = f


func _physics_process(delta: float) -> void:
	for i in COUNT:
		var f := _fighters[i]
		if f.alive and absf(f.torso.global_position.x) < half_width + 60.0:
			_wait[i] = RESPAWN
			continue
		_wait[i] -= delta
		if _wait[i] <= 0.0:
			Vfx.smoke(self, f.torso.global_position, 10)
			f.queue_free()
			_spawn(i, Vector2(randf_range(-half_width * 0.8, half_width * 0.8), floor_y - 210.0))
