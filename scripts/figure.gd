class_name Figure
extends Node2D
## A springy polygon with eyes. Purely visual: squashing it never touches collision.

var poly := PackedVector2Array()
var color := Color.WHITE
var angry := true
var look := Vector2.RIGHT
var spin := 0.0
var flash := 0.0
var hold := 0.0  ## squash the spring settles on (used for wind-ups)

var _axis := 0.0
var _squash := 0.0
var _speed := 0.0


static func regular(sides: int, radius: float, star := 1.0) -> PackedVector2Array:
	var points := PackedVector2Array()
	var count := sides if star == 1.0 else sides * 2
	for i in count:
		var r := radius if i % 2 == 0 else radius * star
		points.append(Vector2.UP.rotated(TAU * i / count) * r)
	return points


## Positive stretches along `direction`, negative squashes.
func punch(amount: float, direction := Vector2.DOWN) -> void:
	_axis = direction.angle()
	_squash = amount
	_speed = 0.0


func _process(delta: float) -> void:
	delta = minf(delta, 0.03)
	_speed += ((hold - _squash) * 420.0 - _speed * 15.0) * delta
	_squash = clampf(_squash + _speed * delta, -0.6, 0.9)
	flash = move_toward(flash, 0.0, delta * 8.0)
	var stretch := 1.0 + _squash
	transform = Transform2D(_axis, Vector2.ZERO) \
		* Transform2D(0.0, Vector2(stretch, 1.0 / stretch), 0.0, Vector2.ZERO) \
		* Transform2D(spin - _axis, Vector2.ZERO)
	queue_redraw()


func _draw() -> void:
	if poly.is_empty():
		return
	var closed := poly.duplicate()
	closed.append(poly[0])
	draw_colored_polygon(poly, color.lerp(Color(2, 2, 2), flash))
	draw_polyline(closed, color.lightened(0.45), 3.0, true)
	var eye := look.rotated(-spin) * 2.6
	for side: float in [-1.0, 1.0]:
		var at := Vector2(side * 7.0, -2.0) + eye * 0.8
		draw_circle(at, 5.0, Color.WHITE)
		draw_circle(at + eye * 0.8, 2.6, Color(0.05, 0.05, 0.1))
		if angry:
			draw_line(at + Vector2(side * 6.0, -7.0), at + Vector2(-side * 4.0, -3.5), Color(0.05, 0.05, 0.1), 3.0)
