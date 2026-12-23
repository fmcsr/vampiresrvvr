extends Node3D
## Benchmark: a crowd of the game's own enemies closing in on the hero in a real run, on its map, under its
## lights and camera. Prints frame times (median, average, percentiles, worst), render times, draw calls and
## triangles, then quits. Run it windowed, since rendering is most of what it measures
## (G = Godot.app/Contents/MacOS/Godot):
##   G --path . --resolution 1920x1080 res://tests/perf_test.tscn -- --no-save --count=200
## --fall=60       that many of them die at once after the warm-up; it measures from then on, and also
##                 prints the slowest frames right after (DeathFx)
## --way=steel     what kills them: steel, heavy, fire, ice, spirit or storm
## --seconds=5     how long it measures
## --screenshot=/absolute/file.png  saves a picture at the end

## The horde's mix, by its kinds' places in the spawner's list: soldiers, rogues, giants.
const MIX := [0, 1, 0, 0, 2, 0, 1, 0, 0]
const NEAR := 3.0
const FAR := 9.0
const WARMUP_SECONDS := 2.0
const WAYS := {"steel": Enemy.Element.STEEL, "heavy": Enemy.Element.STEEL, "fire": Enemy.Element.FIRE, "ice": Enemy.Element.ICE,
		"spirit": Enemy.Element.SPIRIT, "storm": Enemy.Element.STORM}
const PUSH := 6.0
## The frames right after the deaths: how many are looked at one by one.
const FIRST_FRAMES := 30

var _count := 200
var _fall := 0
var _way := "heavy"
var _seconds := 5.0
var _screenshot := ""
var _main: Node
var _player: Player
var _elapsed := 0.0
var _has_fallen := false
var _last_usec := 0
var _frame_ms: PackedFloat32Array = []
var _render_cpu_ms: PackedFloat32Array = []
var _render_gpu_ms: PackedFloat32Array = []


func _ready() -> void:
	if Profile.persist:
		print("Run the benchmark with --no-save so it never touches the real save.")
		get_tree().quit(2)
		return
	Audio.silence(true)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--count="):
			_count = int(arg.trim_prefix("--count="))
		elif arg.begins_with("--fall="):
			_fall = int(arg.trim_prefix("--fall="))
		elif arg.begins_with("--way="):
			_way = arg.trim_prefix("--way=")
		elif arg.begins_with("--seconds="):
			_seconds = float(arg.trim_prefix("--seconds="))
		elif arg.begins_with("--screenshot="):
			_screenshot = arg.trim_prefix("--screenshot=")
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	seed(7)
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(_main)
	# The hero stands there and takes it; nobody else comes.
	_player = _main.get_node("Player") as Player
	_player.aims_with_mouse = false
	_player.max_health = 1.0e9
	_player.health = 1.0e9
	Game.spawner.intensity = 0.0
	for i in _count:
		var angle := TAU * i / _count + randf_range(-0.2, 0.2)
		var point := _player.global_position + Vector3(cos(angle) * 1.25, 0.0, sin(angle) * 0.8) * randf_range(NEAR, FAR)
		Game.spawner.spawn_one(Game.spawner.enemy_types[MIX[i % MIX.size()]], point)


func _process(delta: float) -> void:
	_elapsed += delta
	var now := Time.get_ticks_usec()
	var frame := (now - _last_usec) / 1000.0
	_last_usec = now
	if _elapsed < WARMUP_SECONDS:
		return
	if _fall > 0 and not _has_fallen:
		_has_fallen = true
		_kill(_fall)
		# The next frame measured is this one, with the kills in it.
		return
	var viewport := get_viewport().get_viewport_rid()
	_frame_ms.append(frame)
	_render_cpu_ms.append(RenderingServer.viewport_get_measured_render_time_cpu(viewport) + RenderingServer.get_frame_setup_time_cpu())
	_render_gpu_ms.append(RenderingServer.viewport_get_measured_render_time_gpu(viewport))
	if _elapsed >= WARMUP_SECONDS + _seconds:
		_report()


func _kill(count: int) -> void:
	for enemy: Enemy in Game.enemies.slice(0, count):
		var push := (enemy.global_position - _player.global_position).normalized() * PUSH
		enemy.take_damage(enemy.health, push, true, Color.WHITE, WAYS[_way], _way == "heavy")


func _report() -> void:
	print("count=%d%s | frame median %.2f ms, average %.2f, p95 %.2f, p99 %.2f, worst %.2f (%d fps) | render cpu %.2f, gpu %.2f ms | draw calls %d, triangles %d" % [
			_count, " fall=%d way=%s" % [_fall, _way] if _fall > 0 else "", _percentile(_frame_ms, 0.5), _average(_frame_ms),
			_percentile(_frame_ms, 0.95), _percentile(_frame_ms, 0.99), _percentile(_frame_ms, 1.0), roundi(1000.0 / _average(_frame_ms)),
			_average(_render_cpu_ms), _average(_render_gpu_ms), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
	if _fall > 0:
		var first := []
		for ms in _frame_ms.slice(0, FIRST_FRAMES):
			first.append("%.1f" % ms)
		print("the %d frames after the deaths (ms): %s" % [first.size(), " ".join(first)])
	if _screenshot != "":
		get_viewport().get_texture().get_image().save_png(_screenshot)
		print("saved %s" % _screenshot)
	_main.queue_free()
	get_tree().quit()


static func _average(values: PackedFloat32Array) -> float:
	var total := 0.0
	for value in values:
		total += value
	return total / maxf(values.size(), 1.0)


static func _percentile(values: PackedFloat32Array, ratio: float) -> float:
	var sorted := values.duplicate()
	sorted.sort()
	return sorted[clampi(int(sorted.size() * ratio), 0, sorted.size() - 1)] if not sorted.is_empty() else 0.0
