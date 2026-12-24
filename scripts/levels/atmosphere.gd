class_name Atmosphere
extends Node2D
## The air in a stage, for depth: a bank of mist between the backdrop and the stage, so the houses and trees behind
## the fight sit back from it, and small things floating close to the camera (pollen outdoors in summer, dust in the
## light indoors, big soft snowflakes in winter) that slide by faster than the stage.

const MIST := {"sunny": Color(0.88, 0.96, 1.0, 0.34), "winter": Color(0.98, 0.93, 0.94, 0.5), "cosy": Color(1.0, 0.95, 0.88, 0.3)}
const COUNT := {"sunny": 26, "winter": 22, "cosy": 24}
const NEAR := 1.25       # how much faster than the stage the near things move

var mood := "sunny"
var outdoors := true
var view_rect := Rect2(-512, -396, 1024, 576)
var _motes: Node2D
var _t := 0.0


func _ready() -> void:
	var mist := Parallax2D.new()
	mist.scroll_scale = Vector2(0.85, 0.85)
	mist.z_index = -26
	add_child(mist)
	var bank := Node2D.new()
	BakedArt.connect_painter(bank, _paint_mist)
	mist.add_child(bank)
	var near := Parallax2D.new()
	near.scroll_scale = Vector2.ONE * (NEAR if outdoors else 1.0)
	near.z_index = 23 if outdoors else 13
	add_child(near)
	_motes = Node2D.new()
	_motes.draw.connect(_draw_motes)
	near.add_child(_motes)


func _process(delta: float) -> void:
	_t += delta
	if Settings.effects != "low":
		_motes.queue_redraw()
	_motes.visible = Settings.effects != "low"


func _paint_mist(ci) -> void:
	var col: Color = MIST.get(mood, MIST.sunny)
	SuburbArt.gradient(ci, Rect2(-1400, 0, 2800, 170), [[0.0, Color(col, 0.0)], [0.6, col], [0.75, Color(col, col.a * 0.7)],
			[1.0, Color(col, 0.0)]])


func _draw_motes() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 47
	var area := view_rect.grow(60)
	for i in int(COUNT.get(mood, 20)):
		var x := rng.randf_range(0, area.size.x)
		var y := rng.randf_range(0, area.size.y)
		var phase := rng.randf() * TAU
		var size := rng.randf_range(0.7, 1.7)
		match mood:
			"winter":
				x += sin(_t * 0.7 + phase) * 16.0 - _t * 11.0
				y += _t * rng.randf_range(38, 62)
				SuburbArt.soft(_motes, _wrapped(area, x, y), Vector2.ONE * size * 3.4, Color(1, 1, 1, 0.75))
			"cosy":
				x += sin(_t * 0.25 + phase) * 22.0
				y += cos(_t * 0.2 + phase) * 14.0 + _t * 2.0
				var twinkle := 0.5 + 0.5 * sin(_t * 0.9 + phase * 3.0)
				SuburbArt.soft(_motes, _wrapped(area, x, y), Vector2.ONE * size * 1.6, Color(1.0, 0.92, 0.7, 0.5 * twinkle))
			_:
				x += sin(_t * 0.4 + phase) * 26.0 + _t * 7.0
				y += cos(_t * 0.5 + phase) * 12.0 + _t * 3.0
				var glint := 0.45 + 0.55 * sin(_t * 1.3 + phase * 2.0)
				SuburbArt.soft(_motes, _wrapped(area, x, y), Vector2.ONE * size * 2.0, Color(1.0, 0.98, 0.78, 0.6 * maxf(glint, 0.1)))


func _wrapped(area: Rect2, x: float, y: float) -> Vector2:
	return area.position + Vector2(fposmod(x, area.size.x), fposmod(y, area.size.y))
