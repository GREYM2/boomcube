extends Node
## All game feel in one place: shake, hit-stop, particles, pops, floating text, sound.

const RATE := 22050

var camera: Camera2D
var world: Node2D
var shake_on := true
var sound_on := true
var trauma := 0.0

var _kick := Vector2.ZERO
var _time := 0.0
var _stop_until := 0
var _last := 0
var _fade := Curve.new()
var _sounds := {}
var _voices: Array[AudioStreamPlayer] = []
var _next_voice := 0


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	_fade.add_point(Vector2(0, 1))
	_fade.add_point(Vector2(1, 0))
	for i in 16:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		_voices.append(voice)
	_make_sounds()


## Shake runs on real time so that hit-stop does not freeze the camera off-centre.
func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var dt := minf((now - _last) / 1_000_000.0, 0.05)
	_last = now
	if _stop_until > 0 and now >= _stop_until:
		_stop_until = 0
		Engine.time_scale = 1.0
	trauma = maxf(trauma - dt * 1.7, 0.0)
	_kick = _kick.lerp(Vector2.ZERO, 1.0 - exp(-14.0 * dt))
	_time += dt * 30.0
	if is_instance_valid(camera):
		var power := trauma * trauma if shake_on else 0.0
		camera.offset = Vector2(sin(_time * 1.7), sin(_time * 2.3)) * 20.0 * power
		camera.rotation = sin(_time * 1.1) * 0.03 * power
		if shake_on:
			camera.offset += _kick


func shake(amount: float, kick := Vector2.ZERO) -> void:
	trauma = minf(trauma + amount, 1.0)
	_kick += kick


func hit_stop(seconds: float) -> void:
	_stop_until = maxi(_stop_until, Time.get_ticks_usec() + int(seconds * 1_000_000))
	Engine.time_scale = 0.05


func burst(at: Vector2, color: Color, amount: int, speed: float, dir := Vector2.UP, spread := 180.0, size := 8.0, life := 0.6) -> void:
	var p := CPUParticles2D.new()
	p.position = at
	p.z_index = 6
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = amount
	p.lifetime = life
	p.direction = dir
	p.spread = spread
	p.initial_velocity_min = speed * 0.25
	p.initial_velocity_max = speed
	p.damping_min = speed * 0.5
	p.damping_max = speed
	p.gravity = Vector2(0, 700)
	p.angle_max = 360.0
	p.angular_velocity_min = -500.0
	p.angular_velocity_max = 500.0
	p.scale_amount_min = size * 0.4
	p.scale_amount_max = size
	p.scale_amount_curve = _fade
	p.color = color
	p.finished.connect(p.queue_free)
	world.add_child(p)
	p.emitting = true


func ring(at: Vector2, color: Color, radius: float) -> void:
	var line := Line2D.new()
	line.points = Figure.regular(32, radius)
	line.closed = true
	line.width = 10.0
	line.default_color = color
	line.position = at
	line.scale = Vector2.ONE * 0.2
	world.add_child(line)
	var tween := line.create_tween().set_parallel()
	tween.tween_property(line, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	tween.tween_property(line, "width", 0.0, 0.35)
	tween.chain().tween_callback(line.queue_free)


## Breaks a figure into its own slices.
func pop(at: Vector2, poly: PackedVector2Array, color: Color, push := Vector2.ZERO) -> void:
	var step := maxi(1, poly.size() / 8)
	for i in range(0, poly.size(), step):
		var a := poly[i]
		var b := poly[(i + step) % poly.size()]
		var middle := (a + b) / 3.0
		var slice := Polygon2D.new()
		slice.polygon = [-middle, a - middle, b - middle]
		slice.color = color
		slice.position = at + middle
		slice.z_index = 6
		world.add_child(slice)
		var target := slice.position + middle.normalized() * randf_range(60, 150) + push * randf_range(40, 110)
		var tween := slice.create_tween().set_parallel()
		tween.tween_property(slice, "position", target, 0.6).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		tween.tween_property(slice, "rotation", randf_range(-7, 7), 0.6)
		tween.tween_property(slice, "scale", Vector2.ZERO, 0.6).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
		tween.chain().tween_callback(slice.queue_free)
	burst(at, color * 1.4, 26, 620.0)
	burst(at, Color(1.6, 1.6, 1.6), 8, 380.0, Vector2.UP, 180.0, 5.0)
	ring(at, color * 1.5, 95.0)


func text(at: Vector2, message: String, color: Color, size := 26) -> void:
	var label := Label.new()
	label.text = message
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.04, 0.04, 0.08))
	label.add_theme_constant_override("outline_size", 10)
	label.z_index = 20
	world.add_child(label)
	label.reset_size()
	label.pivot_offset = label.size / 2
	label.position = at - label.size / 2
	label.scale = Vector2.ZERO
	var tween := label.create_tween()
	tween.tween_property(label, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(label, "position:y", label.position.y - 40, 0.7).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(label, "modulate:a", 0.0, 0.2)
	tween.tween_callback(label.queue_free)


func sound(id: String, pitch := 1.0, volume := 0.0) -> void:
	if not sound_on:
		return
	var voice := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % _voices.size()
	voice.stream = _sounds[id]
	voice.pitch_scale = pitch * randf_range(0.94, 1.06)
	voice.volume_db = volume - 6.0
	voice.play()


func _make_sounds() -> void:
	var low := [0.0]  # one-pole filter state, boxed so the lambda can change it
	var noise := func(amount: float) -> float:
		low[0] += (randf_range(-1, 1) - low[0]) * amount
		return low[0]
	_synth("shot", 0.45, func(t: float) -> float:
		return noise.call(0.55 * exp(-t * 9) + 0.04) * 1.6 * exp(-t * 11) + sin(TAU * (150 * t - 130 * t * t)) * 0.8 * exp(-t * 12))
	_synth("pop", 0.22, func(t: float) -> float:
		return sin(TAU * (260 * t + 1700 * t * t)) * 0.8 * exp(-t * 14) + noise.call(0.8) * 0.5 * exp(-t * 45))
	_synth("hit", 0.08, func(t: float) -> float:
		return (noise.call(0.7) + sin(TAU * 520 * t) * 0.4) * 0.6 * exp(-t * 50))
	_synth("land", 0.18, func(t: float) -> float:
		return sin(TAU * (120 * t - 180 * t * t)) * 0.8 * exp(-t * 22))
	_synth("boing", 0.2, func(t: float) -> float:
		return sin(TAU * (180 * t + 600 * t * t)) * 0.35 * exp(-t * 12))
	_synth("hurt", 0.4, func(t: float) -> float:
		return signf(sin(TAU * (330 * t - 300 * t * t))) * 0.35 * exp(-t * 8) + noise.call(0.4) * 0.6 * exp(-t * 18))
	_synth("reload", 0.16, func(t: float) -> float:
		return noise.call(0.9) * 0.6 * (exp(-t * 90) + (exp(-(t - 0.08) * 90) if t > 0.08 else 0.0)))
	_synth("empty", 0.05, func(t: float) -> float:
		return sin(TAU * 1400 * t) * 0.3 * exp(-t * 90))
	_synth("zap", 0.2, func(t: float) -> float:
		return signf(sin(TAU * (700 * t - 1300 * t * t))) * 0.2 * exp(-t * 14))
	_synth("win", 0.75, func(t: float) -> float:
		var note: float = [523.0, 659.0, 784.0, 1047.0][mini(int(t / 0.11), 3)]
		return sin(TAU * note * t) * 0.45 * exp(-maxf(t - 0.33, 0.0) * 7))


func _synth(id: String, seconds: float, wave: Callable) -> void:
	var data := PackedByteArray()
	var count := int(seconds * RATE)
	data.resize(count * 2)
	for i in count:
		var tail := minf(1.0, (count - i) / 200.0)  # avoids a click at the end
		var value: float = wave.call(float(i) / RATE) * tail
		data.encode_s16(i * 2, int(clampf(value, -1, 1) * 32000))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = data
	_sounds[id] = stream
