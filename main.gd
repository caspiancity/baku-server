extends Node3D

const WALK_SPEED := 4.4
const SPRINT_SPEED := 6.8
const JUMP_VELOCITY := 4.5
const LOOK_SENS := 0.0018

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var player: CharacterBody3D
var camera: Camera3D
var pitch := 0.0
var yaw := 0.0
var weapon: Node3D
var hud: Label
var fire_cooldown := 0.0
var recoil := 0.0
var elapsed := 0.0

func _ready() -> void:
	_build_world()
	_build_player()
	_build_hud()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if not OS.has_feature("android") else Input.MOUSE_MODE_VISIBLE

func _build_world() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	e.sky = Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.13, 0.18, 0.24)
	sky_mat.sky_horizon_color = Color(0.55, 0.58, 0.57)
	sky_mat.ground_bottom_color = Color(0.12, 0.12, 0.11)
	sky_mat.ground_horizon_color = Color(0.38, 0.37, 0.33)
	e.sky.sky_material = sky_mat
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.tonemap_exposure = 1.0
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.52, 0.55, 0.58)
	e.ambient_light_energy = 0.55
	e.fog_enabled = true
	e.fog_light_color = Color(0.55, 0.58, 0.58)
	e.fog_density = 0.0018
	env.environment = e
	add_child(env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, -28, 0)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	add_child(sun)

	var ground := _box(Vector3(0, -0.2, 0), Vector3(90, 0.4, 90), Color(0.19, 0.20, 0.18))
	add_child(ground)
	for i in range(12):
		var z := -28.0 + float(i) * 5.0
		_add_building(Vector3(-13.0, 0, z), Vector3(8.0, randf_range(5.0, 11.0), 4.2))
		_add_building(Vector3(13.0, 0, z + 2.0), Vector3(7.0, randf_range(6.0, 13.0), 4.2))
	_add_road_markings()

func _add_building(pos: Vector3, size: Vector3) -> void:
	var colors := [Color(0.36,0.34,0.30), Color(0.40,0.39,0.35), Color(0.31,0.33,0.34)]
	var b := _box(pos + Vector3(0, size.y * 0.5, 0), size, colors[randi() % colors.size()])
	add_child(b)
	for floor_i in range(maxi(1, int(size.y / 2.5))):
		for side in [-1.0, 1.0]:
			var win := _box(pos + Vector3(side * (size.x * 0.5 + 0.012), 1.2 + floor_i * 2.4, 0), Vector3(0.035, 0.85, 0.75), Color(0.10,0.16,0.19))
			add_child(win)

func _add_road_markings() -> void:
	for i in range(15):
		var mark := _box(Vector3(0, 0.012, -34.0 + i * 4.8), Vector3(0.12, 0.025, 2.2), Color(0.72,0.70,0.62))
		add_child(mark)

func _build_player() -> void:
	player = CharacterBody3D.new()
	player.position = Vector3(0, 1.0, 8)
	add_child(player)
	var col := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.32
	capsule.height = 1.75
	col.shape = capsule
	col.position.y = 0.85
	player.add_child(col)
	camera = Camera3D.new()
	camera.position.y = 1.55
	camera.fov = 82
	player.add_child(camera)
	weapon = Node3D.new()
	weapon.position = Vector3(0.28, -0.25, -0.48)
	camera.add_child(weapon)
	var body := _box(Vector3.ZERO, Vector3(0.12,0.16,0.42), Color(0.10,0.11,0.11))
	weapon.add_child(body)
	var slide := _box(Vector3(0,0.075,-0.03), Vector3(0.105,0.07,0.27), Color(0.25,0.26,0.25))
	weapon.add_child(slide)

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Label.new()
	hud.position = Vector2(24, 18)
	hud.add_theme_font_size_override("font_size", 16)
	hud.add_theme_color_override("font_color", Color(0.85,0.91,0.87))
	layer.add_child(hud)
	var cross := Label.new()
	cross.text = "+"
	cross.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	cross.position = Vector2(-5,-13)
	cross.add_theme_font_size_override("font_size", 22)
	cross.add_theme_color_override("font_color", Color(0.9,0.92,0.88))
	layer.add_child(cross)

func _box(pos: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	m.mesh = mesh
	m.position = pos
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.82
	mat.metallic = 0.08
	m.material_override = mat
	return m

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= event.relative.x * LOOK_SENS
		pitch = clampf(pitch - event.relative.y * LOOK_SENS, -1.35, 1.35)
		player.rotation.y = yaw
		camera.rotation.x = pitch
	if event is InputEventMouseButton and event.pressed and not OS.has_feature("android"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if event.is_action_pressed("fire"):
		_fire()

func _physics_process(delta: float) -> void:
	elapsed += delta
	fire_cooldown = maxf(0.0, fire_cooldown - delta)
	recoil = lerpf(recoil, 0.0, delta * 9.0)
	weapon.rotation.x = -recoil
	var input_dir := Vector2(
		Input.get_action_strength("move_right") - Input.get_action_strength("move_left"),
		Input.get_action_strength("move_back") - Input.get_action_strength("move_forward")
	)
	var direction := (player.transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	var speed := SPRINT_SPEED if Input.is_key_pressed(KEY_SHIFT) else WALK_SPEED
	if direction:
		player.velocity.x = direction.x * speed
		player.velocity.z = direction.z * speed
	else:
		player.velocity.x = move_toward(player.velocity.x, 0, speed * 5 * delta)
		player.velocity.z = move_toward(player.velocity.z, 0, speed * 5 * delta)
	if not player.is_on_floor():
		player.velocity.y -= gravity * delta
	elif Input.is_action_just_pressed("jump"):
		player.velocity.y = JUMP_VELOCITY
	player.move_and_slide()
	hud.text = "BODYCAM  |  REC  ●\n%02d:%02d:%02d   |   FPS %d" % [int(elapsed/3600), int(elapsed/60)%60, int(elapsed)%60, Engine.get_frames_per_second()]

func _fire() -> void:
	if fire_cooldown > 0.0:
		return
	fire_cooldown = 0.16
	recoil = 0.12
	var from := camera.global_position
	var to := from - camera.global_transform.basis.z * 90.0
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [player.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		var decal := _box(hit.position, Vector3(0.035,0.035,0.035), Color(0.04,0.04,0.035))
		add_child(decal)
