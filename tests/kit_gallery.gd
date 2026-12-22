extends Node3D
## Kit gallery: the hand-painted desert crypt kit (models/painted/desert_crypt) under the game's
## camera, as a small composed ruin around the hero and as a labelled lineup of every piece.
## Open the scene and run it (F6) to look around; or, for screenshots, run it windowed:
##   Godot --path . --resolution 1600x900 res://tests/kit_gallery.tscn -- --no-save
##       --screenshots=/absolute/folder [--lighting=game|painted]
## --check (headless) only checks that every piece loads with its mesh and painted texture, then
## quits with code 0 or 1.
## lighting: "game" is the run's current night (main.tscn); "painted" (the default) is a calmer,
## warmer night that leaves the painted colors alone, a preview of the coming lighting pass.

const KIT := "res://models/painted/desert_crypt/%s.gltf"
const PIECES: Array[String] = ["column", "column_broken_tall", "column_broken_short", "column_drum", "wall",
		"wall_broken", "arch", "rubble_pile", "rock_large", "rock_medium", "rock_small", "urn", "urn_broken",
		"brazier", "sarcophagus", "obelisk_broken", "floor_tile", "floor_tile_cracked", "floor_tile_broken"]
const SAND_SHADER := preload("res://shaders/painted_sand.gdshader")
const FIRE_COLOR := Color(1.0, 0.6, 0.3)
## Where the lineup stands, well away from the ruin.
const LINEUP_ORIGIN := Vector3(80.0, 0.0, 0.0)
## (target, distance, pitch, yaw) of each screenshot: the game's camera, a closer look, the lineup.
const SHOTS := [
	["ruin_game_camera", Vector3(0.0, 0.0, -3.0), 24.0, 55.0, 0.0],
	["ruin_close", Vector3(0.0, 1.0, -5.0), 13.0, 32.0, -25.0],
	["lineup", LINEUP_ORIGIN + Vector3(0.0, 0.0, 2.5), 40.0, 50.0, 0.0],
]

var _rng := RandomNumberGenerator.new()
var _rig: Node3D
var _camera: Camera3D
var _shots_folder := ""
var _lighting := "painted"
var _frames := 0
var _shot := 0


func _ready() -> void:
	_rng.seed = 7
	if "--check" in OS.get_cmdline_user_args():
		_check()
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshots="):
			_shots_folder = arg.trim_prefix("--screenshots=")
		elif arg.begins_with("--lighting="):
			_lighting = arg.trim_prefix("--lighting=")
	_build_world()
	_build_ruin()
	_build_lineup()
	_rig = Node3D.new()
	add_child(_rig)
	_camera = Camera3D.new()
	_camera.fov = 45.0
	_rig.add_child(_camera)
	_aim(SHOTS[0])


## Every piece loads, has a mesh, and shows a painted texture (or glows).
func _check() -> void:
	var failures: Array[String] = []
	for piece in PIECES:
		var scene := load(KIT % piece) as PackedScene
		if scene == null:
			failures.append("%s doesn't load" % piece)
			continue
		var node := scene.instantiate()
		var meshes := node.find_children("*", "MeshInstance3D", true, false)
		if meshes.is_empty():
			failures.append("%s has no mesh" % piece)
		for mesh: MeshInstance3D in meshes:
			var material := mesh.mesh.surface_get_material(0) as StandardMaterial3D
			if material == null or (material.albedo_texture == null and not material.emission_enabled):
				failures.append("%s: %s has no painted texture" % [piece, mesh.name])
		node.free()
	for failure in failures:
		print("  ✗ " + failure)
	print(("PASSED — kit: %d pieces load with their painted textures" % PIECES.size()) if failures.is_empty()
			else "FAILED — kit: %d problems" % failures.size())
	get_tree().quit(0 if failures.is_empty() else 1)


func _process(_delta: float) -> void:
	if _shots_folder.is_empty():
		return
	_frames += 1
	# Give the sand's noise texture time to generate, then a few frames per shot.
	if _frames < 30 or _frames % 8 != 0:
		return
	var shot: Array = SHOTS[_shot]
	get_viewport().get_texture().get_image().save_png(_shots_folder.path_join("kit_%s_%s.png" % [shot[0], _lighting]))
	_shot += 1
	if _shot >= SHOTS.size():
		get_tree().quit()
	else:
		_aim(SHOTS[_shot])


func _aim(shot: Array) -> void:
	_rig.position = shot[1]
	_rig.rotation_degrees = Vector3(0.0, shot[4], 0.0)
	var pitch := deg_to_rad(shot[3])
	_camera.position = Vector3(0.0, sin(pitch), cos(pitch)) * float(shot[2])
	_camera.rotation = Vector3(-pitch, 0.0, 0.0)
	_camera.make_current()


func _build_world() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.glow_enabled = true
	environment.glow_intensity = 0.9
	environment.glow_bloom = 0.05
	environment.fog_enabled = true
	environment.fog_density = 0.006
	var moon := DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-50, -35, 0)
	moon.shadow_enabled = true
	moon.directional_shadow_max_distance = 60.0
	if _lighting == "game":
		environment.background_color = Color(0.02, 0.02, 0.03)
		environment.ambient_light_color = Color(0.32, 0.34, 0.45)
		environment.ambient_light_energy = 0.55
		environment.fog_light_color = Color(0.04, 0.04, 0.07)
		moon.light_color = Color(0.55, 0.62, 0.85)
		moon.light_energy = 0.7
	else:
		environment.background_color = Color(0.03, 0.025, 0.04)
		environment.ambient_light_color = Color(0.56, 0.51, 0.48)
		environment.ambient_light_energy = 0.7
		environment.fog_light_color = Color(0.06, 0.05, 0.08)
		moon.light_color = Color(0.86, 0.86, 0.95)
		moon.light_energy = 0.75
		moon.shadow_opacity = 0.8
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	add_child(moon)
	var noise := FastNoiseLite.new()
	noise.seed = 1909
	noise.frequency = 0.012
	noise.fractal_octaves = 3
	var noise_texture := NoiseTexture2D.new()
	noise_texture.width = 512
	noise_texture.height = 512
	noise_texture.seamless = true
	noise_texture.normalize = true
	noise_texture.noise = noise
	var sand := ShaderMaterial.new()
	sand.shader = SAND_SHADER
	sand.set_shader_parameter("noise", noise_texture)
	var plane := PlaneMesh.new()
	plane.size = Vector2(240.0, 240.0)
	var ground := MeshInstance3D.new()
	ground.mesh = plane
	ground.material_override = sand
	ground.position = Vector3(40.0, 0.0, 0.0)
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ground)


## A corner of the crypt: a floor patch, a colonnade, a wall corner, an arch, lit braziers, the
## dead's belongings and rubble, with the hero in the middle for scale.
func _build_ruin() -> void:
	for column in range(-3, 3):
		for row in range(-3, 2):
			var edge := maxf(absf(column + 0.5) / 3.0, absf(row + 1.0) / 2.5)
			var roll := _rng.randf()
			if roll < 0.08 + 0.35 * edge * edge:
				continue
			var piece := "floor_tile"
			if roll < 0.25 + 0.3 * edge:
				piece = "floor_tile_cracked"
			if roll < 0.12 + 0.45 * edge * edge:
				piece = "floor_tile_broken"
			_put(piece, Vector3(column * 2.0 + 1.0, 0.02, row * 2.0 + 1.0), _rng.randi_range(0, 3) * 90.0)
	# The colonnade along the back of the floor.
	_put("column", Vector3(-6.0, 0.0, -9.0), 8.0)
	_put("column_broken_tall", Vector3(-2.0, 0.0, -9.0), 40.0)
	_put("column", Vector3(2.0, 0.0, -9.0), -12.0)
	_put("column_broken_short", Vector3(6.0, 0.0, -9.0), 70.0)
	_put("column_drum", Vector3(8.2, 0.0, -6.4), 35.0)
	# A wall corner on the left.
	for i in 3:
		_put("wall", Vector3(-11.0, 0.0, -9.0 + i * 4.0), 90.0)
	_put("wall_broken", Vector3(-11.0, 0.0, 3.0), 90.0)
	_put("wall", Vector3(-9.0, 0.0, -11.0), 0.0)
	_put("wall_broken", Vector3(-5.0, 0.0, -11.0), 180.0)
	# The arch and the obelisk on the right.
	_put("arch", Vector3(12.0, 0.0, -12.0), -20.0)
	_put("obelisk_broken", Vector3(13.0, 0.0, -2.0), 15.0)
	# Braziers flanking the floor, with their fire.
	for x: float in [-4.0, 4.0]:
		_put("brazier", Vector3(x, 0.0, -5.5), 0.0)
		var fire := OmniLight3D.new()
		fire.light_color = FIRE_COLOR
		fire.light_energy = 2.4
		fire.omni_range = 8.0
		fire.position = Vector3(x, 1.8, -5.5)
		add_child(fire)
	_put("sarcophagus", Vector3(7.0, 0.0, 2.5), -15.0)
	_put("urn", Vector3(-9.3, 0.0, -6.0), 0.0)
	_put("urn", Vector3(-9.0, 0.0, -7.2), 40.0)
	_put("urn_broken", Vector3(-8.6, 0.0, -4.6), 120.0)
	_put("rubble_pile", Vector3(-8.0, 0.0, 4.5), 30.0)
	_put("rubble_pile", Vector3(10.0, 0.0, -8.5), 200.0)
	for i in 10:
		var size: String = ["rock_large", "rock_medium", "rock_small", "rock_small"][i % 4]
		var angle := _rng.randf() * TAU
		var distance := _rng.randf_range(9.0, 15.0)
		_put(size, Vector3(cos(angle) * distance, 0.0, sin(angle) * distance * 0.7 - 2.0), _rng.randf() * 360.0)
	# The hero, for scale, with the torch the player carries.
	var hero := Player.MODEL_SCENE.instantiate() as Node3D
	hero.scale = Vector3.ONE * Player.MODEL_SCALE
	hero.position = Vector3(0.0, 0.0, -1.0)
	add_child(hero)
	Player.dress(hero)
	var player := hero.get_node("AnimationPlayer") as AnimationPlayer
	player.get_animation(&"Idle").loop_mode = Animation.LOOP_LINEAR
	player.play(&"Idle")
	var torch := OmniLight3D.new()
	torch.light_color = Color(1.0, 0.78, 0.55)
	torch.light_energy = 2.2
	torch.omni_range = 12.0
	torch.position = Vector3(0.0, 3.0, -1.0)
	add_child(torch)


## Every piece in rows with its name, for a look at each one.
func _build_lineup() -> void:
	for i in PIECES.size():
		var at := LINEUP_ORIGIN + Vector3((i % 7) * 6.5 - 19.5, 0.0, (i / 7) * 6.5 - 7.0)
		_put(PIECES[i], at, -20.0)
		var label := Label3D.new()
		label.text = PIECES[i].replace("_", " ")
		label.font_size = 52
		label.pixel_size = 0.01
		label.outline_size = 12
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.position = at + Vector3(0.0, 0.15, 2.0)
		add_child(label)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.85, 0.7)
	light.light_energy = 1.5
	light.omni_range = 30.0
	light.position = LINEUP_ORIGIN + Vector3(0.0, 9.0, 4.0)
	add_child(light)


func _put(piece: String, at: Vector3, yaw_degrees: float) -> Node3D:
	var node := (load(KIT % piece) as PackedScene).instantiate() as Node3D
	node.position = at
	node.rotation_degrees.y = yaw_degrees
	add_child(node)
	# Painted textures carry their own shading: soften the lighting on them and drop the shine.
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		for surface in mesh.mesh.get_surface_count():
			var material := mesh.mesh.surface_get_material(surface) as StandardMaterial3D
			if material and material.emission_enabled == false:
				material.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
				material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return node
