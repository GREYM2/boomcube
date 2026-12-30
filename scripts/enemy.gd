class_name Enemy
extends CharacterBody2D
## Every enemy figure. The shape tells the player what it will do.

signal popped(enemy: Enemy)

enum State { IDLE, CHASE, WINDUP, ATTACK }

const SCENE := preload("res://scenes/enemy.tscn")
const GRAVITY := 1400.0
const WAKE_DISTANCE := 560.0
const KINDS := {
	"circle": {hp = 3, radius = 21.0, color = Color(1.0, 0.33, 0.4)},       # rolls at you
	"triangle": {hp = 3, radius = 26.0, color = Color(0.3, 0.9, 0.55)},      # hops at you
	"diamond": {hp = 3, radius = 24.0, color = Color(0.35, 0.75, 1.0)},      # floats after you
	"pentagon": {hp = 5, radius = 26.0, color = Color(0.75, 0.45, 1.0)},     # stays and shoots
	"star": {hp = 4, radius = 28.0, color = Color(1.0, 0.5, 0.85)},          # winds up and dashes
	"hexagon": {hp = 10, radius = 38.0, color = Color(1.0, 0.55, 0.25)},     # slow, splits into circles
}

var kind := "circle"
var hp := 1
var radius := 20.0
var target: Player
var state := State.IDLE

var _timer := 0.0
var _age := randf() * TAU
var _dash := Vector2.ZERO

@onready var figure: Figure = $Figure


static func spawn(parent: Node, kind_name: String, at: Vector2, player: Player) -> Enemy:
	var enemy: Enemy = SCENE.instantiate()
	enemy.kind = kind_name
	enemy.target = player
	enemy.position = at
	parent.add_child(enemy)
	return enemy


func _ready() -> void:
	var stats: Dictionary = KINDS[kind]
	hp = stats.hp
	radius = stats.radius
	figure.color = stats.color
	match kind:
		"circle": figure.poly = Figure.regular(24, radius)
		"triangle": figure.poly = Figure.regular(3, radius)
		"diamond": figure.poly = Figure.regular(4, radius)
		"pentagon": figure.poly = Figure.regular(5, radius)
		"star": figure.poly = Figure.regular(5, radius, 0.55)
		"hexagon": figure.poly = Figure.regular(6, radius)
	var shape := CircleShape2D.new()
	shape.radius = radius * (0.55 if kind == "triangle" else 0.9)
	$Shape.shape = shape


func _physics_process(delta: float) -> void:
	if not is_instance_valid(target) or target.hp <= 0:
		return
	var to := target.global_position - global_position
	figure.look = to.normalized()
	_age += delta
	_timer -= delta
	if state == State.IDLE:
		if kind in ["circle", "triangle", "hexagon"]:
			_fall(delta)
		if to.length() < WAKE_DISTANCE:
			state = State.CHASE
			_timer = randf_range(0.5, 0.9)
			figure.punch(0.4)
			Fx.text(global_position + Vector2(0, -radius - 14), "!", figure.color, 34)
		return
	match kind:
		"circle": _roll(to, delta)
		"triangle": _hop(to, delta)
		"diamond": _float_after(to, delta)
		"pentagon": _shoot(to)
		"star": _charge(to, delta)
		"hexagon": _march(to, delta)
	if to.length() < radius * 0.85 + 20.0:
		target.hit(1, (to.normalized() + Vector2.UP * 0.7).normalized())


func _fall(delta: float) -> void:
	velocity.y = minf(velocity.y + GRAVITY * delta, 900.0)
	move_and_slide()


func _roll(to: Vector2, delta: float) -> void:
	velocity.x = move_toward(velocity.x, signf(to.x) * 270.0, 420.0 * delta)
	var before := velocity.x
	_fall(delta)
	if is_on_wall() and absf(before) > 60.0:
		velocity.x = -before * 0.6
		figure.punch(-0.3, Vector2.RIGHT)
	figure.spin += velocity.x / radius * delta


func _hop(to: Vector2, delta: float) -> void:
	if is_on_floor():
		if state == State.ATTACK:
			state = State.CHASE
			_timer = randf_range(0.7, 1.1)
			figure.punch(-0.4)
		velocity.x = 0.0
		if state == State.CHASE and _timer < 0.3:
			state = State.WINDUP
			figure.hold = -0.35
		elif state == State.WINDUP and _timer <= 0.0:
			state = State.ATTACK
			figure.hold = 0.0
			figure.punch(0.45)
			velocity = Vector2(clampf(to.x * 1.1, -300.0, 300.0), -740.0 if to.y < 60.0 else -480.0)
			Fx.sound("boing", 1.0, -6.0)
	_fall(delta)


func _float_after(to: Vector2, delta: float) -> void:
	var wave := to.normalized().orthogonal() * sin(_age * 4.0) * 90.0
	velocity = velocity.lerp(to.normalized() * 135.0 + wave, 3.0 * delta)
	figure.spin = sin(_age * 4.0) * 0.25
	move_and_slide()


func _shoot(to: Vector2) -> void:
	figure.spin = sin(_age * 2.0) * 0.15
	if state == State.CHASE and _timer < 0.45:
		state = State.WINDUP
		figure.hold = -0.3
	elif state == State.WINDUP and _timer <= 0.0:
		state = State.CHASE
		_timer = 1.9
		figure.hold = 0.0
		figure.punch(0.5, to.normalized())
		var bullet := Pellet.spawn(get_parent(), global_position + to.normalized() * radius, to.normalized() * 310.0)
		bullet.mask = 3  # solid + player
		bullet.life = 4.0
		bullet.drag = 0.0
		bullet.radius = 8.0
		bullet.color = figure.color * 1.6
		Fx.sound("zap", 1.0, -4.0)


func _charge(to: Vector2, delta: float) -> void:
	match state:
		State.CHASE:
			velocity = velocity.lerp(Vector2(0, sin(_age * 3.0) * 30.0), 4.0 * delta)
			figure.spin += delta
			if _timer <= 0.0 and to.length() < 460.0:
				state = State.WINDUP
				_timer = 0.6
				_dash = to.normalized()
				figure.hold = -0.3
		State.WINDUP:
			velocity = -_dash * 70.0
			figure.spin += delta * 22.0
			if _timer <= 0.0:
				state = State.ATTACK
				_timer = 0.5
				figure.hold = 0.0
				figure.punch(0.6, _dash)
				Fx.sound("zap", 0.6, -2.0)
		State.ATTACK:
			velocity = _dash * 880.0
			figure.spin += delta * 30.0
			if _timer <= 0.0 or is_on_wall() or is_on_floor() or is_on_ceiling():
				state = State.CHASE
				_timer = 1.3
	move_and_slide()


func _march(to: Vector2, delta: float) -> void:
	velocity.x = move_toward(velocity.x, signf(to.x) * 75.0, 300.0 * delta)
	if is_on_floor() and not _floor_ahead(signf(velocity.x)):
		velocity.x = 0.0
	figure.spin = sin(_age * 6.0) * 0.12
	_fall(delta)


## Keeps the hexagon on its platform: it is too wide for a one-tile hole and would jam there.
func _floor_ahead(side: float) -> bool:
	var from := global_position + Vector2(side * radius, 0)
	var query := PhysicsRayQueryParameters2D.create(from, from + Vector2(0, radius + 20.0), collision_mask)
	return not get_world_2d().direct_space_state.intersect_ray(query).is_empty()


func hit(damage: int, dir: Vector2) -> void:
	if hp <= 0:
		return
	hp -= damage
	figure.flash = 1.0
	figure.punch(-0.35, dir)
	if kind != "pentagon":
		velocity += dir * (30.0 if kind == "hexagon" else 110.0)
	Fx.sound("hit", 1.0, -8.0)
	if state == State.IDLE:
		state = State.CHASE
	if hp <= 0:
		_pop(dir)


func _pop(dir: Vector2) -> void:
	Fx.pop(global_position, figure.poly, figure.color, dir)
	Fx.shake(0.3 if kind != "hexagon" else 0.6)
	Fx.hit_stop(0.05)
	if kind == "hexagon":
		for i in 3:
			var child := Enemy.spawn(get_parent(), "circle", global_position, target)
			child.velocity = Vector2((i - 1) * 260.0, -420.0)
			child.state = State.CHASE
			for link in popped.get_connections():
				child.popped.connect(link.callable)
	popped.emit(self)
	queue_free()
