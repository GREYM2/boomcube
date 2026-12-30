class_name Block
extends StaticBody2D
## Cracked tile the shotgun can break.

var health := 3
var color := Color.WHITE
var _wobble := 0.0


func hit(damage: int, dir: Vector2) -> void:
	if health <= 0:
		return
	health -= damage
	_wobble = 1.0
	if health <= 0:
		Fx.burst(global_position, color, 16, 420.0, dir, 90.0, 16.0)
		Fx.shake(0.12)
		Fx.sound("land", 1.6)
		queue_free()


func _process(delta: float) -> void:
	if _wobble > 0.0:
		_wobble = maxf(_wobble - delta * 6.0, 0.0)
		queue_redraw()


func _draw() -> void:
	draw_set_transform(Vector2(sin(_wobble * 20.0) * 4.0 * _wobble, 0))
	draw_rect(Rect2(-30, -30, 60, 60), color.darkened(0.45))
	draw_rect(Rect2(-30, -30, 60, 60), color, false, 3.0)
	draw_polyline([Vector2(-30, -8), Vector2(-8, 2), Vector2(-2, -14), Vector2(12, -30)], color, 3.0)
	draw_polyline([Vector2(-8, 2), Vector2(6, 14), Vector2(2, 30)], color, 3.0)
	draw_line(Vector2(6, 14), Vector2(30, 6), color, 3.0)
