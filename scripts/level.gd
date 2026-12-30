class_name Level
extends Node2D
## Builds one level from its text map (see levels.gd for the legend).

const TILE := 64
const ENEMIES := {c = "circle", t = "triangle", d = "diamond", p = "pentagon", s = "star", h = "hexagon"}
const PLAYER := preload("res://scenes/player.tscn")

var player: Player
var exit_pos := Vector2.ZERO
var height := 0.0
var enemy_count := 0
var color := Color.WHITE
var flood_speed := 0.0
var flood_y := INF

var _solid: Array[Rect2] = []
var _thin: Array[Rect2] = []
var _spikes: Array[Vector2] = []
var _backdrop: Array[Dictionary] = []


class Overlay extends Node2D:
	## Animated parts, kept apart so the static tiles are drawn only once.
	var level: Level
	var time := 0.0

	func _process(delta: float) -> void:
		time += delta
		queue_redraw()

	func _draw() -> void:
		for i in 3:
			var size := 30.0 + 13.0 * i + sin(time * 4.0 - i) * 4.0
			draw_set_transform(level.exit_pos, time * (1.6 - i * 1.1))
			draw_rect(Rect2(-size / 2, -size / 2, size, size), Color(0.7, 1.7, 1.4, 1.0 - i * 0.28), false, 5.0)
		draw_set_transform(Vector2.ZERO)
		if level.flood_speed > 0.0:
			var wave := PackedVector2Array()
			for x in range(0, 1281, 32):
				wave.append(Vector2(x, level.flood_y + sin(time * 3.0 + x * 0.02) * 8.0))
			var body := wave.duplicate()
			body.append(Vector2(1280, level.height + 1500))
			body.append(Vector2(0, level.height + 1500))
			draw_colored_polygon(body, Color(0.95, 0.25, 0.2, 0.8))
			draw_polyline(wave, Color(2.2, 1.0, 0.4), 7.0)


class Backdrop extends Node2D:
	var level: Level
	var time := 0.0

	func _process(delta: float) -> void:
		time += delta
		queue_redraw()

	func _draw() -> void:
		var top := get_viewport().get_camera_2d().global_position.y - 360.0
		for item in level._backdrop:
			var y := fposmod(item.y - top * item.depth, 1100.0) - 190.0 + top
			draw_set_transform(Vector2(item.x, y), time * item.turn)
			draw_colored_polygon(item.poly, Color(level.color, item.depth * 0.13))


func build(data: Dictionary) -> void:
	var map: Array = data.map
	height = map.size() * TILE
	color = Color.from_hsv(data.hue, 0.55, 0.85)
	flood_speed = data.get("flood", 0.0)
	flood_y = height + 260.0
	var backdrop := Backdrop.new()
	backdrop.level = self
	backdrop.z_index = -10
	add_child(backdrop)
	for i in 26:
		_backdrop.append({x = randf() * 1280, y = randf() * 1100, depth = randf_range(0.2, 0.7), turn = randf_range(-0.4, 0.4),
			poly = Figure.regular([3, 4, 5, 6, 24].pick_random(), randf_range(24, 95))})
	player = PLAYER.instantiate()
	add_child(player)
	for y in map.size():
		for x in map[y].length():
			_place(map[y][x], Vector2(x + 0.5, y + 0.5) * TILE)
	_solid = _merge(map, "#")
	for rect in _solid:
		_body(rect, 1)
	for run in _merge(map, "="):
		# A stack of '=' rows is still separate platforms.
		for row in int(run.size.y / TILE):
			var thin := Rect2(run.position + Vector2(0, row * TILE), Vector2(run.size.x, 16))
			_thin.append(thin)
			_body(thin, 8)
	var overlay := Overlay.new()
	overlay.level = self
	overlay.z_index = 7
	add_child(overlay)


func _place(symbol: String, at: Vector2) -> void:
	match symbol:
		"P": player.position = at + Vector2(0, TILE / 2.0 - 20)
		"E": exit_pos = at
		"^":
			_spikes.append(at)
			_body(Rect2(at - Vector2(28, 2), Vector2(56, 34)), 1).add_to_group("spikes")
		"%":
			var block := Block.new()
			block.position = at
			block.color = color.lightened(0.2)
			_add_shape(block, Rect2(-32, -32, 64, 64))
			add_child(block)
		_:
			if symbol in ENEMIES:
				enemy_count += 1
				Enemy.spawn(self, ENEMIES[symbol], at, player)


## Joins equal neighbours into big rectangles, so bodies never catch on tile seams.
func _merge(map: Array, symbol: String) -> Array[Rect2]:
	var done := {}
	var rects: Array[Rect2] = []
	for y in map.size():
		for x in map[y].length():
			if map[y][x] != symbol or Vector2i(x, y) in done:
				continue
			var w := 1
			while x + w < map[y].length() and map[y][x + w] == symbol and Vector2i(x + w, y) not in done:
				w += 1
			var h := 1
			while y + h < map.size() and range(x, x + w).all(func(i: int) -> bool: return map[y + h][i] == symbol and Vector2i(i, y + h) not in done):
				h += 1
			for i in w:
				for j in h:
					done[Vector2i(x + i, y + j)] = true
			rects.append(Rect2(x * TILE, y * TILE, w * TILE, h * TILE))
	return rects


func _body(rect: Rect2, layer: int) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.collision_layer = layer
	_add_shape(body, rect, layer == 8)
	add_child(body)
	return body


func _add_shape(body: StaticBody2D, rect: Rect2, one_way := false) -> void:
	var shape := CollisionShape2D.new()
	shape.shape = RectangleShape2D.new()
	shape.shape.size = rect.size
	shape.position = rect.get_center()
	shape.one_way_collision = one_way
	body.add_child(shape)


func _physics_process(delta: float) -> void:
	if flood_speed <= 0.0 or player.hp <= 0:
		return
	flood_y = minf(flood_y - flood_speed * delta, player.position.y + 620.0)
	flood_y = maxf(flood_y, exit_pos.y + 190.0)  # never swallows the exit
	if player.position.y + 12.0 > flood_y:
		player.hit(1, Vector2.UP)
		player.velocity.y = -900.0
	for enemy in get_children():
		if enemy is Enemy and enemy.position.y > flood_y + 20.0:
			Fx.burst(enemy.position, enemy.figure.color, 12, 400.0)
			enemy.queue_free()


func _draw() -> void:
	var fill := color.darkened(0.72)
	for rect in _solid:
		draw_rect(rect, fill)
		draw_rect(rect.grow(-2), color.darkened(0.35), false, 4.0)
	for rect in _thin:
		draw_rect(rect, color.darkened(0.3))
		draw_rect(Rect2(rect.position, Vector2(rect.size.x, 5)), color.lightened(0.3))
	for at in _spikes:
		for i in 3:
			var x := at.x - 32 + i * 21.3
			draw_colored_polygon([Vector2(x, at.y + 32), Vector2(x + 10.7, at.y - 6), Vector2(x + 21.3, at.y + 32)], Color(1.0, 0.35, 0.35))
