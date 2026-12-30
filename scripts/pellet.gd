class_name Pellet
extends Node2D
## Swept projectile: shotgun pellets and enemy bullets differ only in numbers.

var velocity := Vector2.ZERO
var mask := 5  ## solid + enemy
var life := 0.7
var drag := 1.2
var radius := 3.0
var color := Color(2.0, 1.6, 0.7)


static func spawn(parent: Node, at: Vector2, speed: Vector2) -> Pellet:
	var pellet := Pellet.new()
	pellet.position = at
	pellet.velocity = speed
	parent.add_child(pellet)
	return pellet


func _physics_process(delta: float) -> void:
	life -= delta
	if life <= 0.0:
		queue_free()
		return
	velocity -= velocity * drag * delta
	var query := PhysicsRayQueryParameters2D.create(global_position, global_position + velocity * delta, mask)
	query.hit_from_inside = true
	var found := get_world_2d().direct_space_state.intersect_ray(query)
	if found:
		var dir := velocity.normalized()
		Fx.burst(found.position, color, 4, 260.0, -dir, 60.0, 5.0, 0.3)
		if found.collider.has_method("hit"):
			found.collider.hit(1, dir)
		queue_free()
		return
	position += velocity * delta
	queue_redraw()


func _draw() -> void:
	draw_line(-velocity * 0.022, Vector2.ZERO, Color(color, 0.5), radius * 1.6)
	draw_circle(Vector2.ZERO, radius, color)
