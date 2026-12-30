extends Node
## Proves every level can be finished with recoil alone, then lets a bot play it.
##   godot --headless --path . res://tests/test.tscn
##   godot --path . res://tests/test.tscn -- shots=<folder>   (also saves screenshots)
## Add `level=2` after `--` for one level only, `level=6` for the menu/pause/death flow: parts can run in parallel.

const ANGLES := 24
const DELAYS := [0.24, 0.42, 0.62, 0.85]

var player: Player
var level: Level
var shots := ""
var only := 0
var random_seed := 7
var flow_failed := false
var player_seen: Player


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("shots="):
			shots = arg.trim_prefix("shots=")
		if arg.begins_with("level="):
			only = int(arg.trim_prefix("level="))
		if arg.begins_with("seed="):
			random_seed = int(arg.trim_prefix("seed="))
	Fx.sound_on = false
	seed(random_seed)
	var failed := false
	var main: Main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	if shots:
		await get_tree().create_timer(0.5).timeout
		await _shot("menu")
	if only in [0, 6]:
		await _flow(main)
		failed = flow_failed
	main.state = Main.State.PLAYING
	main.hud.hide_panel()
	for index in Levels.ALL.size():
		if only and index + 1 != only:
			continue
		for row: String in Levels.ALL[index].map:
			assert(row.length() == 20, "level %d has a row of wrong width: %s" % [index + 1, row])
		var route := await _solve(main, index)
		print("level %d: %s" % [index + 1, "route of %d jumps" % (route.size() - 1) if route else "NO ROUTE"])
		if route.is_empty():
			failed = true
			continue
		if not await _play(main, index, route):
			failed = true
	print("FAILED" if failed else "ALL OK")
	get_tree().quit(1 if failed else 0)


func _load(main: Main, index: int) -> void:
	main.state = Main.State.SWITCHING  # keeps the flow from reacting to the solver
	main.load_level(index)
	level = main.level
	player = level.player
	player.bot = true


## Best-first search over places where the cube can stand. Enemies and cracked blocks are removed.
func _solve(main: Main, index: int) -> Array[Vector2]:
	_load(main, index)
	for child in level.get_children():
		if child is Enemy or child is Block:
			child.free()
	level.set_physics_process(false)
	player.set_physics_process(false)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var start := _settle(player.position)
	var parent := {_key(start): null}
	var open := [start]
	while open:
		open.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_to(level.exit_pos) > b.distance_to(level.exit_pos))
		var at: Vector2 = open.pop_back()
		for action in _actions():
			var end := _simulate(at, action)
			if end == Vector2.INF or _key(end) in parent:
				continue
			parent[_key(end)] = at
			if end.distance_to(level.exit_pos) < 52.0:
				var route: Array[Vector2] = [end]
				while parent[_key(route[0])] != null:
					route.push_front(parent[_key(route[0])])
				return route
			open.append(end)
		await get_tree().physics_frame
	return []


func _key(at: Vector2) -> Vector2i:
	return Vector2i((at / 48.0).round())


func _settle(at: Vector2) -> Vector2:
	player.position = at
	player.velocity = Vector2.ZERO
	for i in 200:
		player.move(1 / 120.0)
		if player.is_on_floor():
			break
	return player.position


func _actions() -> Array:
	var result := []
	for i in ANGLES:
		result.append([Vector2.from_angle(TAU * i / ANGLES)])
		for delay: float in DELAYS:
			for j in ANGLES:
				result.append([Vector2.from_angle(TAU * i / ANGLES), delay, Vector2.from_angle(TAU * j / ANGLES)])
	return result


## Where the cube comes to rest (or the exit), INF when it hits spikes.
func _simulate(from: Vector2, action: Array) -> Vector2:
	player.position = from
	player.velocity = Vector2.ZERO
	player.move(1 / 120.0)
	player.recoil(action[0])
	for step in 420:
		if action.size() == 3 and step == int(action[1] * 120):
			player.recoil(action[2])
		player.move(1 / 120.0)
		if player.position.distance_to(level.exit_pos) < 50.0:
			return player.position
		for i in player.get_slide_collision_count():
			if player.get_slide_collision(i).get_collider().is_in_group("spikes"):
				return Vector2.INF
		if player.is_on_floor() and absf(player.velocity.x) < 5.0 and (action.size() == 1 or step > action[1] * 120):
			return player.position
	return Vector2.INF


## The bot follows the route in the real game. It cannot run out of hearts, so it only reports damage.
func _play(main: Main, index: int, route: Array[Vector2]) -> bool:
	_load(main, index)
	var damage := 0
	var hearts := player.hp
	await _wait(3.0)
	if player.hp < hearts:
		print("  UNFAIR START: hurt while standing still")
		return false
	if shots:
		await _shot("%d_start" % (index + 1))
	var elapsed := 3.0
	var next_shot := 0.6
	var picture := 1
	while elapsed < 150.0:
		await get_tree().physics_frame
		elapsed += get_physics_process_delta_time()
		if player.hp < hearts:
			damage += 1
			player.hp = Player.MAX_HP
		if player.position.distance_to(level.exit_pos) < 52.0:
			print("  bot finished in %.0f s, %d pops of %d enemies, %d hits taken" % [elapsed, main.kills, level.enemy_count, damage])
			main.state = Main.State.PLAYING
			await get_tree().process_frame
			await get_tree().process_frame
			assert(main.state == Main.State.SWITCHING, "reaching the exit must finish the level")
			main.state = Main.State.WON  # the pending level switch is replaced by the test's own
			await get_tree().create_timer(0.15).timeout
			if shots:
				await _shot("%d_clear" % (index + 1))
			main.process_mode = Node.PROCESS_MODE_DISABLED
			await get_tree().create_timer(1.3).timeout
			main.process_mode = Node.PROCESS_MODE_ALWAYS
			main.get_node("Hud").hide_panel()
			return true
		if level.flood_speed > 0.0 and not player.is_on_floor() and player.shells > 0 and player.velocity.y > 0.0 and player.position.y > level.flood_y - 250.0:
			_pull(player.position - level.exit_pos)  # thrown up by lava: recoil toward the exit
			elapsed += await _wait(0.3)
			continue
		if player.is_on_floor() and player.shells == Player.MAX_SHELLS and absf(player.velocity.x) < 5.0:
			var enemy := _enemy_in_range()
			if enemy and randf() < 0.75:
				_pull(enemy.position - player.position)
				elapsed += await _wait(0.3)
				continue
			var action := _plan(route)
			_pull(action[0])
			if shots and picture <= 6 and randf() < 0.6:
				elapsed += await _wait(0.05)
				await _shot("%d_%d" % [index + 1, picture])
				picture += 1
			if action.size() == 3:
				elapsed += await _wait(action[1])
				_pull(action[2])
			elapsed += await _wait(0.1)
	print("  BOT STUCK at %s, exit %s" % [player.position, level.exit_pos])
	if shots:
		await _shot("%d_stuck" % (index + 1))
	return false


func _pull(dir: Vector2) -> void:
	player.aim = dir.normalized()
	player.trigger()


func _wait(seconds: float) -> float:
	for i in int(seconds * 120):
		await get_tree().physics_frame
	return seconds


func _enemy_in_range() -> Enemy:
	for child in level.get_children():
		if child is Enemy and child.position.distance_to(player.position) < 260.0:
			return child
	return null


## Tries random actions from here and keeps the one that lands furthest along the route.
func _plan(route: Array[Vector2]) -> Array:
	var from := player.position
	var best: Array = []
	var best_score := -INF
	var here := _progress(route, from)
	var actions := _actions()
	for i in 260:
		var action: Array = actions.pick_random()
		var end := _simulate(from, action)
		if end != Vector2.INF and _progress(route, end) > best_score:
			best_score = _progress(route, end)
			best = action
	player.position = from
	player.velocity = Vector2.ZERO
	player.move(1 / 120.0)
	if best_score <= here + 0.3 or best.is_empty():
		var block := _nearest_block()
		if block and randf() < 0.8:
			return [block.position - from]
	return best if best else [Vector2.DOWN]


func _progress(route: Array[Vector2], at: Vector2) -> float:
	var best := 0
	for i in route.size():
		if route[i].distance_to(at) < route[best].distance_to(at):
			best = i
	return best - minf(route[best].distance_to(at) / 400.0, 5.0)


func _nearest_block() -> Block:
	var best: Block = null
	for child in level.get_children():
		if child is Block and (not best or child.position.distance_to(player.position) < best.position.distance_to(player.position)):
			best = child
	return best


func _shot(id: String) -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	image.linear_to_srgb()  # an HDR 2D viewport is stored in linear colour
	image.save_png("%s/%s.png" % [shots, id])


## Menu click, shot, pause, death and restart, final screen: driven by real input events.
func _flow(main: Main) -> void:
	await get_tree().create_timer(0.3).timeout
	var first: Button = main.hud._box.get_child(2)
	await _click(first.get_global_rect().get_center())
	await get_tree().create_timer(1.6, true, false, true).timeout
	_check(main.state == Main.State.PLAYING, "menu click starts the level")
	await _click(Vector2(640, 700))
	_check(main.level.player.shells == 1, "click fires")
	await _press(KEY_ESCAPE)
	_check(main.state == Main.State.PAUSED and get_tree().paused, "Esc pauses")
	if shots:
		await _shot("pause")
	await _press(KEY_ESCAPE)
	_check(main.state == Main.State.PLAYING and not get_tree().paused, "Esc resumes")
	var cube := main.level.player
	cube.bot = true
	player_seen = cube
	for child in main.level.get_children():
		if child is Enemy:
			child.free()  # a kill would reload the shells
	await _wait(0.5)  # lets the drop from the earlier click run out
	cube.position = Vector2(448, 1259)  # on a one-way platform
	cube.velocity = Vector2.ZERO
	await _wait(0.5)
	_check(cube.is_on_floor() and absf(cube.position.y - 1260.0) < 2.0, "cube stands on the platform")
	cube.aim = Vector2.UP
	cube.trigger()
	await _wait(0.3)
	_check(cube.position.y > 1320.0, "shooting up drops through the platform")
	cube.position = Vector2(100, 1500)
	cube.velocity = Vector2(0, -900)
	cube.shells = 0
	while cube.shells == 0 and (cube.velocity.y < 0.0 or not cube.is_on_floor()):
		await get_tree().physics_frame
	_check(cube.shells == 1 and not cube.is_on_floor(), "a shell reloads in the air")
	var old := main.level.player
	for i in Player.MAX_HP:
		old._invulnerable = 0.0
		old.hit(1, Vector2.UP)
	await get_tree().create_timer(2.6, true, false, true).timeout
	_check(main.deaths == 1 and main.level.player.hp == Player.MAX_HP and main.state == Main.State.PLAYING, "death restarts the level")
	_check(Engine.time_scale == 1.0, "hit-stop ends")
	main.load_level(Levels.ALL.size() - 1)
	await _check_hexagon(main.level)
	main.level.player.position = main.level.exit_pos
	await get_tree().create_timer(1.6, true, false, true).timeout
	_check(main.state == Main.State.WON, "the last exit shows the win screen")
	if shots:
		await _shot("win")


## The hexagon must stay on its arena while the cube tempts it across the broken floor.
func _check_hexagon(arena: Level) -> void:
	var hexagon: Enemy
	var blocks: Array[Block] = []
	for child in arena.get_children():
		if child is Enemy:
			if child.kind == "hexagon":
				hexagon = child
			else:
				child.free()
		elif child is Block:
			blocks.append(child)
	blocks.sort_custom(func(a: Block, b: Block) -> bool: return a.position.x > b.position.x)
	arena.player.bot = true
	arena.player._invulnerable = 1000.0
	hexagon.position.x = blocks[0].position.x + 140.0
	await _wait(0.5)
	var floor_y := hexagon.position.y
	for block in [blocks[0], blocks[1]]:  # one-tile hole, then a wider one
		block.free()
		arena.player.position = Vector2(100, floor_y)
		await _wait(2.5)
		_check(absf(hexagon.position.y - floor_y) < 3.0, "hexagon stays out of the hole")
	var stopped := hexagon.position.x
	if shots:
		await _shot("arena")
	arena.player.position = Vector2(1100, floor_y)
	await _wait(1.5)
	_check(hexagon.position.x > stopped + 40.0, "hexagon walks away from the edge again")


func _check(ok: bool, what: String) -> void:
	print("  %s: %s" % ["ok" if ok else "FAIL", what])
	if not ok and is_instance_valid(player_seen):
		print("    at %s, velocity %s, shells %d, floor %s, hp %d" % [player_seen.position, player_seen.velocity, player_seen.shells, player_seen.is_on_floor(), player_seen.hp])
	flow_failed = flow_failed or not ok


func _click(at: Vector2) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = at
		event.global_position = at
		event.pressed = pressed
		get_viewport().push_input(event, true)
		for i in 4:
			await get_tree().physics_frame


func _press(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	get_viewport().push_input(event)
	await get_tree().process_frame
