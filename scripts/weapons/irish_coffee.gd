class_name IrishCoffee
extends Soup
## A glass of Oma's Irish coffee, with a good head of whipped cream. It works like her soup (drink it with the attack
## button, throw it with the pick-up button), but it gives another boost: you run faster, jump higher and hardly get
## knocked back for a while (Fighter.coffee_up), with a hic now and then.

const COFFEE := Color("5a3220")
const COFFEE_LIGHT := Color("c98a4b")
const CREAM := Color("fff6e4")
const CREAM_SHADE := Color("e6d5b8")
const GLASS := Color("cfe6ee")


func _init() -> void:
	super()
	weapon_name = "Irish Coffee"
	moms = false   # Mom stays away from this one
	mass = 0.5


func _build() -> void:
	var box := RectangleShape2D.new()
	box.size = Vector2(11, 17)
	_add_shape(box, Vector2(0, -2))
	for bar: Rect2 in [Rect2(4, -5, 4, 1.5), Rect2(6.5, -5, 1.5, 6), Rect2(4, -0.5, 4, 1.5)]:   # the handle
		_add_poly(rect_points(bar.position, bar.end), GLASS)
	_add_poly(rect_points(Vector2(-1, 2), Vector2(1, 5)), GLASS)   # a stem and a foot
	_add_poly(rect_points(Vector2(-4, 4.5), Vector2(4, 6.5)), GLASS, 1)
	_add_poly(PackedVector2Array([Vector2(-5, -8), Vector2(5, -8), Vector2(4, 1.5), Vector2(2.5, 3), Vector2(-2.5, 3),
			Vector2(-4, 1.5)]), COFFEE, 1)
	_add_poly(rect_points(Vector2(-3.6, -4), Vector2(-2.4, 0.5)), COFFEE_LIGHT, 2, false)   # light on the glass
	_add_poly(PackedVector2Array([Vector2(-5.5, -6), Vector2(-5.5, -9), Vector2(-3, -11), Vector2(-0.5, -12.5),
			Vector2(2.5, -11), Vector2(5.5, -9), Vector2(5.5, -6)]), CREAM, 2)
	_add_poly(rect_points(Vector2(-5, -7.2), Vector2(5, -6.2)), CREAM_SHADE, 3, false)
	for bean: Vector2 in [Vector2(-2, -9.5), Vector2(1.5, -10)]:   # grated chocolate
		_add_poly(rect_points(bean, bean + Vector2(1.4, 1)), COFFEE, 3, false)


func _soup_color() -> Color:
	return COFFEE


func _pot_color() -> Color:
	return CREAM


func _drunk(eater: Fighter, at: Vector2) -> void:
	eater.coffee_up()
	Vfx.sparks(get_parent(), at, CREAM, 14, 170.0, Vector2.UP)
	Vfx.shockwave(get_parent(), eater.torso.global_position, 0.8)
	Vfx.comic_word(get_parent(), at + Vector2(0, -12), "PROOST!", COFFEE_LIGHT, true)
