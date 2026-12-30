class_name Player
extends CharacterBody2D
## The cube. It cannot walk: every movement is shotgun recoil.

signal died

const GRAVITY := 1400.0
const MAX_FALL := 900.0
const RECOIL := 820.0
const FRICTION := 1800.0
const COOLDOWN := 0.22
const RELOAD := 0.2
const AIR_RELOAD := 1.2  ## per shell; below ~1.17 s the cube could fly forever
const PELLETS := 14
const SPREAD := 0.5
const DROP_TIME := 0.15
const ONE_WAY_LAYER := 4
const MAX_HP := 3
const MAX_SHELLS := 2
const COLOR := Color(1.0, 0.76, 0.2)

var hp := MAX_HP
var shells := MAX_SHELLS
var aim := Vector2.DOWN
var bot := false  ## tests steer `aim` and `trigger()` themselves
var combo := 0
var air_reload := 0.0  ## 0..1 progress of the next shell, shown by the HUD

var _buffer := 0.0
var _cooldown := 0.0
var _reload := 0.0
var _invulnerable := 0.0
var _drop := 0.0
var _gun_kick := 0.0
var _trail := Line2D.new()

@onready var figure: Figure = $Figure
@onready var gun: Node2D = $Gun


func _ready() -> void:
	figure.poly = [Vector2(-20, -20), Vector2(20, -20), Vector2(20, 20), Vector2(-20, 20)]
	figure.color = COLOR
	figure.angry = false
	_trail.top_level = true
	_trail.width = 26.0
	_trail.width_curve = Curve.new()
	_trail.width_curve.add_point(Vector2(0, 0))
	_trail.width_curve.add_point(Vector2(1, 1))
	_trail.default_color = Color(COLOR, 0.25)
	add_child(_trail)


func _unhandled_input(event: InputEvent) -> void:
	if not bot and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		trigger()


## The click is remembered briefly, so shooting a moment too early still works.
func trigger() -> void:
	_buffer = 0.12


func _physics_process(delta: float) -> void:
	if not bot:
		var to_mouse := get_global_mouse_position() - global_position
		if to_mouse.length() > 1.0:
			aim = to_mouse.normalized()
	_cooldown -= delta
	_invulnerable -= delta
	_buffer -= delta
	_drop -= delta
	set_collision_mask_value(ONE_WAY_LAYER, _drop <= 0.0)
	if _buffer > 0.0 and _cooldown <= 0.0:
		_buffer = 0.0
		_fire()
	var falling := velocity.y
	var was_on_floor := is_on_floor()
	move(delta)
	if is_on_floor():
		if not was_on_floor:
			_land(falling)
		_reload -= delta
		if _reload <= 0.0 and shells < MAX_SHELLS:
			refill()
	else:
		_reload = RELOAD
		_load_in_air(delta)
	for i in get_slide_collision_count():
		var other := get_slide_collision(i)
		if other.get_collider().is_in_group("spikes"):
			hit(1, other.get_normal())
			break


func move(delta: float) -> void:
	var before := velocity
	velocity.y = minf(velocity.y + GRAVITY * delta, MAX_FALL)
	if is_on_floor():
		velocity.x = move_toward(velocity.x, 0.0, FRICTION * delta)
	else:
		velocity.x -= velocity.x * 0.4 * delta
	move_and_slide()
	if is_on_wall() and absf(before.x) > 200.0:
		velocity.x = -before.x * 0.45


## Speed along the shot is replaced, not added: shots feel equally strong and cannot stack into a rocket.
func recoil(dir: Vector2) -> void:
	velocity -= dir * (velocity.dot(dir) + RECOIL)


func _load_in_air(delta: float) -> void:
	if shells >= MAX_SHELLS:
		air_reload = 0.0
		return
	air_reload += delta / AIR_RELOAD
	if air_reload >= 1.0:
		air_reload = 0.0
		shells += 1
		Fx.sound("reload", 1.2, -4.0)


func refill() -> void:
	shells = MAX_SHELLS
	air_reload = 0.0
	Fx.sound("reload")


func hit(damage: int, dir: Vector2) -> void:
	if _invulnerable > 0.0 or hp <= 0:
		return
	hp -= damage
	_invulnerable = 1.2
	velocity = dir * 640.0
	shells = MAX_SHELLS
	figure.flash = 1.0
	figure.punch(-0.45, dir)
	Fx.shake(0.7, dir * 14.0)
	Fx.hit_stop(0.1)
	Fx.sound("hurt")
	Fx.burst(global_position, Color(2.0, 0.4, 0.4), 18, 480.0, dir, 70.0)
	if hp <= 0:
		Fx.pop(global_position, figure.poly, COLOR)
		Fx.sound("shot", 0.6)
		hide()
		set_physics_process(false)
		died.emit()


func _fire() -> void:
	if shells <= 0:
		Fx.sound("empty")
		Fx.text(global_position + Vector2(0, -40), "EMPTY", Color(0.7, 0.75, 0.9), 18)
		return
	shells -= 1
	_cooldown = COOLDOWN
	_reload = RELOAD
	if is_on_floor() and aim.y < -0.5:  # recoil pushes the cube down through a one-way platform
		_drop = DROP_TIME
		set_collision_mask_value(ONE_WAY_LAYER, false)
	recoil(aim)
	var muzzle := global_position + aim * 46.0
	for i in PELLETS:
		var angle := lerpf(-SPREAD, SPREAD, i / float(PELLETS - 1)) * 0.5 + randf_range(-0.03, 0.03)
		Pellet.spawn(get_parent(), global_position, aim.rotated(angle) * randf_range(1500, 1900))
	figure.punch(-0.42, aim)
	_gun_kick = 1.0
	Fx.shake(0.32, -aim * 16.0)
	Fx.sound("shot")
	Fx.burst(muzzle, Color(2.2, 1.5, 0.5), 14, 700.0, aim, 28.0, 9.0, 0.25)
	Fx.burst(muzzle, Color(0.7, 0.7, 0.8, 0.5), 8, 240.0, aim, 40.0, 16.0, 0.5)
	Fx.burst(global_position, Color(1.3, 0.25, 0.2), 1, 420.0, Vector2(-aim.x, -1.5).normalized(), 15.0, 11.0, 0.8)
	Fx.ring(muzzle, Color(2.0, 1.5, 0.7), 34.0)


func _land(speed: float) -> void:
	combo = 0
	if speed < 120.0:
		return
	var power := clampf(speed / MAX_FALL, 0.2, 1.0)
	figure.punch(-0.5 * power)
	Fx.shake(0.22 * power, Vector2(0, 8.0 * power))
	Fx.sound("land", 1.3 - power * 0.4)
	Fx.burst(global_position + Vector2(0, 20), Color(0.7, 0.72, 0.9), int(12 * power) + 2, 260.0, Vector2.UP, 85.0, 7.0, 0.4)


func _process(delta: float) -> void:
	if hp <= 0:
		_trail.clear_points()
		return
	figure.look = aim
	if is_on_floor():
		figure.spin = lerp_angle(figure.spin, 0.0, 1.0 - exp(-18.0 * delta))
	else:
		figure.spin = wrapf(figure.spin + velocity.x * 0.012 * delta, -PI, PI)
	_gun_kick = lerpf(_gun_kick, 0.0, 1.0 - exp(-12.0 * delta))
	gun.rotation = aim.angle() - _gun_kick * 0.5 * signf(aim.x)
	gun.scale.y = -1.0 if aim.x < 0.0 else 1.0
	gun.position = -aim * 16.0 * _gun_kick
	modulate.a = 0.35 if _invulnerable > 0.0 and fmod(_invulnerable, 0.2) > 0.1 else 1.0
	_trail.add_point(global_position)
	if _trail.get_point_count() > 14:
		_trail.remove_point(0)
