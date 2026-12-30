class_name Main
extends Node2D
## Game flow: menu -> level -> next level -> win, plus camera and score.

enum State { MENU, PLAYING, PAUSED, SWITCHING, WON }

var state := State.MENU
var level: Level
var level_index := 0
var kills := 0
var total_kills := 0
var total_time := 0.0
var deaths := 0
var time := 0.0

@onready var camera: Camera2D = $Camera
@onready var hud: Hud = $Hud


func _ready() -> void:
	Fx.camera = camera
	hud.level_chosen.connect(func(index: int) -> void:
		total_time = 0.0
		total_kills = 0
		deaths = 0
		go_to(index))
	hud.resume_pressed.connect(resume)
	hud.menu_pressed.connect(open_menu)
	open_menu()


func open_menu() -> void:
	get_tree().paused = false
	state = State.MENU
	load_level(0)
	level.process_mode = Node.PROCESS_MODE_DISABLED
	hud.info.text = ""
	hud.show_hint("")
	hud.show_menu()


func go_to(index: int) -> void:
	state = State.SWITCHING
	hud.wipe("%d. %s" % [index + 1, Levels.ALL[index].name], func() -> void:
		get_tree().paused = false
		hud.hide_panel()
		load_level(index)
		state = State.PLAYING)


func load_level(index: int) -> void:
	if level:
		level.queue_free()
	level_index = index
	kills = 0
	time = 0.0
	level = Level.new()
	level.process_mode = Node.PROCESS_MODE_PAUSABLE
	Fx.world = level
	add_child(level)
	level.build(Levels.ALL[index])
	for child in level.get_children():
		if child is Enemy:
			child.popped.connect(_on_enemy_popped)
	level.player.died.connect(_on_player_died)
	hud.player = level.player
	hud.show_hint(Levels.ALL[index].hint)
	camera.position = Vector2(640, _camera_y())


func resume() -> void:
	get_tree().paused = false
	hud.hide_panel()
	state = State.PLAYING


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	if event.keycode == KEY_ESCAPE:
		if state == State.PLAYING:
			state = State.PAUSED
			get_tree().paused = true
			hud.show_pause()
		elif state == State.PAUSED:
			resume()
	elif event.keycode == KEY_R and state in [State.PLAYING, State.PAUSED]:
		go_to(level_index)


func _camera_y() -> float:
	var ahead := clampf(level.player.velocity.y * 0.22, -90.0, 190.0)
	return clampf(level.player.position.y + ahead - 40.0, 360.0, maxf(360.0, level.height - 360.0))


func _process(delta: float) -> void:
	camera.position.y = lerpf(camera.position.y, _camera_y(), 1.0 - exp(-7.0 * delta))
	if state != State.PLAYING:
		return
	time += delta
	hud.info.text = "%s     Pops %d     %.1f s" % [Levels.ALL[level_index].name, kills, time]
	if level.player.hp > 0 and level.player.position.distance_to(level.exit_pos) < 52.0:
		_finish_level()


func _finish_level() -> void:
	state = State.SWITCHING
	total_time += time
	total_kills += kills
	Fx.sound("win")
	Fx.shake(0.4)
	Fx.pop(level.exit_pos, level.player.figure.poly, Player.COLOR)
	Fx.ring(level.exit_pos, Color(0.7, 1.8, 1.4), 260.0)
	Fx.text(level.exit_pos + Vector2(0, -50), "LEVEL CLEAR!", Player.COLOR, 44)
	level.player.hide()
	level.player.process_mode = Node.PROCESS_MODE_DISABLED
	for child in level.get_children():
		if child is Enemy or child is Pellet:
			child.process_mode = Node.PROCESS_MODE_DISABLED
	await _wait(1.1)
	if level_index + 1 < Levels.ALL.size():
		go_to(level_index + 1)
	else:
		state = State.WON
		hud.show_win("Pops: %d     Deaths: %d     Time: %.1f s" % [total_kills, deaths, total_time])


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _on_enemy_popped(enemy: Enemy) -> void:
	kills += 1
	var player := level.player
	if player.hp <= 0:
		return
	player.combo += 1
	player.refill()
	Fx.sound("pop", 0.9 + 0.12 * minf(player.combo, 8.0))
	var message := "POP!" if player.combo == 1 else "x%d" % player.combo
	Fx.text(enemy.global_position, message, enemy.figure.color.lightened(0.3), 28 + 6 * mini(player.combo, 6))


func _on_player_died() -> void:
	deaths += 1
	state = State.SWITCHING
	await _wait(0.9)
	go_to(level_index)
