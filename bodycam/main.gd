extends Node3D

const TOTAL := 8
var cam: Camera3D
var gun: Node3D
var flash: OmniLight3D
var door: Node3D
var ui: Control
var sub: Label
var hurt_mat: ShaderMaterial
var men: Array = []
var bars: Array = []
var cars: Array = []
var blocks: Array = []
var fingers := {}
var move := Vector2.ZERO
var yaw := 0.0
var pitch := 0.0
var hp := 100.0
var ammo := 17
var reloading := 0.0
var cool := 0.0
var kick := 0.0
var walk := 0.0
var time := 0.0
var crouch := false
var state := "walk"
var kills := 0
var spawned := 0
var mats := {}
var aim := false
const TEX := {Color(0.07, 0.11, 0.05): "grass", Color(0.04, 0.04, 0.045): "asphalt", Color(0.25, 0.23, 0.2): "path", Color(0.5, 0.44, 0.35): "wall", Color(0.18, 0.08, 0.03): "wood", Color(0.16, 0.06, 0.05): "roof"}

# GitHub build zamanı endirilən Poly Haven teksturaları
func texture(m: StandardMaterial3D, n: String) -> void:
	# Prefer downloaded Poly Haven maps, but keep the shipped procedural maps
	# as a deterministic offline fallback.
	var base = "res://assets/dl/%s_" % n
	if not ResourceLoader.exists(base + "diff.jpg"):
		base = "res://assets/generated/%s_" % n
	if not ResourceLoader.exists(base + "diff.jpg"):
		return
	m.albedo_color = Color(0.82, 0.79, 0.75)
	m.albedo_texture = load(base + "diff.jpg")
	if ResourceLoader.exists(base + "nor.jpg"):
		m.normal_enabled = true
		m.normal_scale = 0.72
		m.normal_texture = load(base + "nor.jpg")
	if ResourceLoader.exists(base + "rough.jpg"):
		m.roughness = 1.0
		m.roughness_texture = load(base + "rough.jpg")
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * 0.42

func sparks(pos: Vector3, c: Color, n := 14, speed := 3.0) -> void:
	var p = CPUParticles3D.new()
	var m = BoxMesh.new()
	m.size = Vector3.ONE * 0.025
	p.mesh = m
	p.material_override = mat(c)
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = n
	p.lifetime = 0.5
	p.spread = 180.0
	p.initial_velocity_min = speed * 0.3
	p.initial_velocity_max = speed
	p.position = pos
	add_child(p)
	p.emitting = true
	get_tree().create_timer(1.0).timeout.connect(p.queue_free)

func streak(a: Vector3, b: Vector3) -> void:
	var t = box(Vector3(0.015, 0.015, 1.2), Color.WHITE, a)
	var m = StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1, 0.8, 0.4)
	t.material_override = m
	t.look_at(b)
	var tw = create_tween()
	tw.tween_property(t, "position", b, a.distance_to(b) / 90.0)
	tw.tween_callback(t.queue_free)

func mat(c: Color, rough := 0.7, metal := 0.0) -> StandardMaterial3D:
	var k = [c, rough, metal]
	if not mats.has(k):
		var m = StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = rough
		m.metallic = metal
		if TEX.has(c):
			texture(m, TEX[c])
		mats[k] = m
	return mats[k]

func add(mesh: Mesh, m: Material, pos: Vector3, parent: Node = self) -> MeshInstance3D:
	var n = MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = m
	n.position = pos
	parent.add_child(n)
	return n

func box(s: Vector3, c, pos: Vector3, parent: Node = self, solid := false) -> MeshInstance3D:
	var b = BoxMesh.new()
	b.size = s
	var material: Material
	if c is Color:
		material = mat(c)
	else:
		material = c as Material
	var n = add(b, material, pos, parent)
	if solid:
		body(n, s, Vector3.ZERO)
	return n

func body(parent: Node, s: Vector3, pos: Vector3) -> StaticBody3D:
	var b = StaticBody3D.new()
	var c = CollisionShape3D.new()
	var sh = BoxShape3D.new()
	sh.size = s
	c.shape = sh
	b.add_child(c)
	b.position = pos
	parent.add_child(b)
	return b

func capsule(r: float, h: float, c: Color, pos: Vector3, parent: Node) -> MeshInstance3D:
	var m = CapsuleMesh.new()
	m.radius = r
	m.height = h
	m.radial_segments = 16
	m.rings = 8
	return add(m, mat(c), pos, parent)

func taper(top: float, bottom: float, h: float, material: Material, pos: Vector3, parent: Node) -> MeshInstance3D:
	var mesh = CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = h
	mesh.radial_segments = 16
	mesh.rings = 2
	return add(mesh, material, pos, parent)

func orb(size: Vector3, material: Material, pos: Vector3, parent: Node) -> MeshInstance3D:
	var mesh = SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 20
	mesh.rings = 12
	var node = add(mesh, material, pos, parent)
	node.scale = size
	return node

func cyl(r: float, h: float, m: Material, pos: Vector3, parent: Node) -> MeshInstance3D:
	var c = CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = h
	return add(c, m, pos, parent)

func tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> void:
	if (b - a).cross(c - a).dot(n) > 0:
		var t = b
		b = c
		c = t
	for v in [a, b, c]:
		st.set_normal(n)
		st.add_vertex(v)

# Yan profildən (z, y) verilmiş formanı enə doğru uzadır: maşın və silah gövdəsi
func prism(p: PackedVector2Array, w: float, m: Material, parent: Node, pos := Vector3.ZERO) -> MeshInstance3D:
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var area = 0.0
	for i in p.size():
		area += p[i].cross(p[(i + 1) % p.size()])
	var ids = Geometry2D.triangulate_polygon(p)
	var h = w / 2.0
	for x in [-h, h]:
		for i in range(0, ids.size(), 3):
			var v = []
			for j in 3:
				v.append(Vector3(x, p[ids[i + j]].y, p[ids[i + j]].x))
			tri(st, v[0], v[1], v[2], Vector3(sign(x), 0, 0))
	for i in p.size():
		var a = p[i]
		var b = p[(i + 1) % p.size()]
		var d = b - a
		var n = Vector3(0, -d.x, d.y).normalized() * sign(area)
		var v0 = Vector3(-h, a.y, a.x)
		var v1 = Vector3(h, a.y, a.x)
		var v2 = Vector3(h, b.y, b.x)
		var v3 = Vector3(-h, b.y, b.x)
		tri(st, v0, v1, v2, n)
		tri(st, v0, v2, v3, n)
	return add(st.commit(), m, pos, parent)

# assets/ qovluğuna .glb qoysan, hazır formanın əvəzinə o yüklənir
func custom(file: String, parent: Node) -> bool:
	var path = "res://assets/%s.glb" % file
	if not ResourceLoader.exists(path):
		return false
	var packed = load(path) as PackedScene
	if packed == null:
		push_warning("Model could not be loaded: " + path)
		return false
	var instance = packed.instantiate() as Node3D
	if instance == null:
		push_warning("Model root is not Node3D: " + path)
		return false
	parent.add_child(instance)
	# Normalize the service weapon to the camera's -Z firing direction.
	if file == "pistol":
		instance.rotation.y = PI
		instance.position = Vector3.ZERO
	elif file == "police_car":
		instance.position = Vector3.ZERO
	return true

func sfx(n: String, db := 0.0, at = null) -> Node:
	var stream = load("res://sounds/%s.wav" % n)
	if stream == null:
		push_warning("Missing sound: " + n)
		return null
	var p
	if at == null:
		p = AudioStreamPlayer.new()
	else:
		p = AudioStreamPlayer3D.new()
		p.unit_size = 8.0
		p.max_distance = 55.0
		p.position = at
	p.stream = stream
	p.volume_db = db
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)
	return p

func loop_sfx(n: String, db: float) -> void:
	var player = sfx(n, db)
	if player != null:
		player.finished.connect(loop_sfx.bind(n, db))

func say(en: String, az: String, radio := false) -> void:
	sub.text = az
	if radio:
		sfx("radio", -4)
	var v = DisplayServer.tts_get_voices_for_language("en")
	if v.size() > 0:
		DisplayServer.tts_speak(en, v[0], 80, 0.85 if radio else 1.0, 1.1)

func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout

func car(pos: Vector3, rot: float) -> Node3D:
	var g = Node3D.new()
	g.position = pos
	g.rotation.y = rot
	add_child(g)
	cars.append(g)
	body(g, Vector3(2.1, 1.9, 4.9), Vector3(0, 1.1, 0))
	var has_car_model = custom("police_car", g)
	if not has_car_model:
		var black = mat(Color(0.015, 0.017, 0.022), 0.18, 0.7)
		prism(PackedVector2Array([Vector2(-2.45, 0.5), Vector2(-2.45, 1.25), Vector2(-1.2, 1.35), Vector2(2.3, 1.3), Vector2(2.45, 0.9), Vector2(2.4, 0.45), Vector2(1.9, 0.45), Vector2(1.7, 0.85), Vector2(1.3, 0.85), Vector2(1.1, 0.45), Vector2(-1.1, 0.45), Vector2(-1.3, 0.85), Vector2(-1.7, 0.85), Vector2(-1.9, 0.45)]), 2.05, black, g)
		prism(PackedVector2Array([Vector2(-1.25, 1.32), Vector2(-0.6, 1.98), Vector2(2.1, 2.0), Vector2(2.32, 1.3)]), 1.9, mat(Color(0.05, 0.09, 0.13), 0.05, 0.9), g)
		box(Vector3(1.94, 0.09, 2.6), Color.WHITE, Vector3(0, 2.02, 0.75), g)
		box(Vector3(2.08, 0.6, 1.9), Color(0.85, 0.86, 0.88), Vector3(0, 0.93, 0.15), g)
		for x in [-0.98, 0.98]:
			for z in [-1.5, 1.5]:
				cyl(0.43, 0.32, mat(Color(0.02, 0.02, 0.02), 0.9), Vector3(x, 0.43, z), g).rotation.z = PI / 2
				cyl(0.25, 0.34, mat(Color(0.55, 0.57, 0.6), 0.25, 0.9), Vector3(x, 0.43, z), g).rotation.z = PI / 2
			box(Vector3(0.45, 0.18, 0.05), Color(1, 0.95, 0.8), Vector3(x * 0.7, 1.05, -2.46), g)
		var l = Label3D.new()
		l.text = "POLICE"
		l.font_size = 96
		l.pixel_size = 0.004
		for s in [-1, 1]:
			var d = l.duplicate()
			d.position = Vector3(s * 1.05, 0.95, 0.15)
			d.rotation.y = s * PI / 2
			d.modulate = Color(0.03, 0.05, 0.15)
			g.add_child(d)
		l.free()
	for i in 2:
		var c = Color(1, 0.03, 0.02) if i == 0 else Color(0.02, 0.15, 1)
		var m = StandardMaterial3D.new()
		m.albedo_color = c
		m.emission_enabled = true
		m.emission = c
		var b = BoxMesh.new()
		b.size = Vector3(0.22, 0.07, 0.18) if has_car_model else Vector3(0.75, 0.15, 0.35)
		var lamp_x = -0.22 + i * 0.44 if has_car_model else -0.4 + i * 0.8
		var lamp_y = 1.68 if has_car_model else 2.15
		add(b, m, Vector3(lamp_x, lamp_y, 0.2), g)
		var o = OmniLight3D.new()
		o.light_color = c
		o.omni_range = 9.0
		o.position = Vector3(-0.22 + i * 0.44, 1.82 if has_car_model else 2.6, 0.2)
		g.add_child(o)
		bars.append([o, m, i])
	return g

func joint(parent: Node, pos: Vector3) -> Node3D:
	var n = Node3D.new()
	n.position = pos
	parent.add_child(n)
	return n

func add_slung_rifle(parent: Node3D) -> void:
	# A compact, low-detail weapon prop is carried across the chest. The character
	# itself stays on a real skinned/animated GLB; this prop avoids floating primitives.
	var rifle = joint(parent, Vector3(0.035, 1.18, 0.28))
	rifle.rotation = Vector3(-0.16, 0.0, -0.10)
	var steel = mat(Color(0.025, 0.029, 0.035), 0.34, 0.78)
	var polymer = mat(Color(0.045, 0.052, 0.06), 0.82)
	box(Vector3(0.065, 0.07, 0.58), steel, Vector3(0, 0.02, 0.08), rifle)
	box(Vector3(0.085, 0.075, 0.20), polymer, Vector3(0, 0.0, -0.27), rifle)
	box(Vector3(0.055, 0.16, 0.12), polymer, Vector3(0, -0.11, -0.11), rifle)
	cyl(0.014, 0.34, steel, Vector3(0, 0.025, 0.49), rifle).rotation.x = PI / 2
	box(Vector3(0.10, 0.016, 0.18), polymer, Vector3(0, 0.078, 0.16), rifle)

func man(pos: Vector3, shirt: Color, skin: Color, cop := false) -> Dictionary:
	var g = joint(self, pos)
	var d = {"g": g, "legs": [], "knees": [], "arms": [], "elbows": [], "hp": 3, "t": randf_range(1.0, 2.0), "dead": false, "cop": cop, "goal": pos, "flinch": 0.0, "anim_state": ""}
	var model = joint(g, Vector3.ZERO)
	var model_name = "officer" if cop else "suspect"
	if not cop and men.size() % 2 == 1 and ResourceLoader.exists("res://assets/suspect_alt.glb"):
		model_name = "suspect_alt"
	var has_model = custom(model_name, model)
	if has_model:
		# Imported GLBs are metre-scale, textured and already carry Idle/Walk/Run clips.
		model.scale = Vector3.ONE
		add_slung_rifle(model)
	else:
		# Offline fallback: shaped limbs, layered uniform, belt equipment and
		# face details. This intentionally avoids the old capsule-only toy look.
		var pants_color = Color(0.055, 0.065, 0.085) if cop else Color(0.075, 0.085, 0.10)
		var shirt_color = Color(0.035, 0.055, 0.095) if cop else shirt
		var vest_color = Color(0.025, 0.032, 0.043) if cop else Color(0.11, 0.12, 0.13)
		var dark = mat(Color(0.018, 0.021, 0.027), 0.82)
		var trim = mat(Color(0.12, 0.14, 0.17), 0.55, 0.15)
		var fabric = mat(shirt_color, 0.93)
		var pants = mat(pants_color, 0.94)
		var vest = mat(vest_color, 0.82)
		var skin_mat = mat(skin, 0.78)
		var hair_mat = mat(Color(0.035, 0.028, 0.024), 0.9)
		var boot_mat = mat(Color(0.018, 0.02, 0.024), 0.48, 0.08)
		var metal = mat(Color(0.19, 0.21, 0.23), 0.28, 0.72)

		# Legs and boots, with joint pivots so the local fallback still animates.
		for x in [-0.13, 0.13]:
			var hip = joint(model, Vector3(x, 0.94, 0))
			taper(0.105, 0.13, 0.48, pants, Vector3(0, -0.23, 0), hip)
			var knee = joint(hip, Vector3(0, -0.45, 0))
			orb(Vector3(0.19, 0.16, 0.16), pants, Vector3(0, 0, 0.005), knee)
			taper(0.075, 0.092, 0.43, pants, Vector3(0, -0.22, 0), knee)
			box(Vector3(0.17, 0.055, 0.25), dark.albedo_color, Vector3(0, -0.44, 0.045), knee)
			var boot = box(Vector3(0.17, 0.13, 0.29), boot_mat.albedo_color, Vector3(0, -0.48, 0.07), knee)
			boot.material_override = boot_mat
			box(Vector3(0.18, 0.035, 0.31), Color(0.008, 0.009, 0.012), Vector3(0, -0.55, 0.07), knee)
			if cop:
				box(Vector3(0.19, 0.12, 0.19), vest_color, Vector3(0, -0.05, 0.01), knee)
			d.legs.append(hip)
			d.knees.append(knee)

		# Torso and shoulder silhouette.
		var torso = capsule(0.245, 0.72, shirt_color, Vector3(0, 1.31, 0), model)
		torso.scale = Vector3(1.08, 1.0, 0.78)
		for x in [-0.205, 0.205]:
			var shoulder = orb(Vector3(0.24, 0.22, 0.22), fabric, Vector3(x, 1.53, 0), model)
			shoulder.rotation.z = -x * 0.3

		# Ballistic carrier / outer jacket with stitched panels and MOLLE details.
		var chest = box(Vector3(0.43, 0.43, 0.105), vest, Vector3(0, 1.34, 0.17), model)
		chest.rotation.x = -0.035
		box(Vector3(0.11, 0.46, 0.075), vest_color, Vector3(-0.17, 1.36, 0.12), model)
		box(Vector3(0.11, 0.46, 0.075), vest_color, Vector3(0.17, 1.36, 0.12), model)
		for y in [1.20, 1.31, 1.42, 1.52]:
			box(Vector3(0.34, 0.018, 0.018), trim, Vector3(0, y, 0.232), model)
		for x in [-0.125, 0.125]:
			box(Vector3(0.115, 0.115, 0.025), vest_color, Vector3(x, 1.22, 0.235), model)
			box(Vector3(0.105, 0.012, 0.012), trim, Vector3(x, 1.28, 0.255), model)
		# Chest radio, antenna, body camera and subdued identification patches.
		box(Vector3(0.09, 0.14, 0.055), dark, Vector3(-0.22, 1.53, 0.115), model)
		cyl(0.008, 0.11, metal, Vector3(-0.24, 1.66, 0.12), model)
		box(Vector3(0.075, 0.075, 0.026), dark, Vector3(0.08, 1.58, 0.236), model)
		box(Vector3(0.035, 0.03, 0.012), metal, Vector3(0.08, 1.58, 0.254), model)
		if cop:
			var patch = mat(Color(0.035, 0.07, 0.14), 0.8)
			box(Vector3(0.105, 0.065, 0.018), patch, Vector3(-0.235, 1.43, 0.12), model)
			box(Vector3(0.105, 0.065, 0.018), patch, Vector3(0.235, 1.43, 0.12), model)
			box(Vector3(0.045, 0.032, 0.012), metal, Vector3(-0.235, 1.43, 0.133), model)
			box(Vector3(0.045, 0.032, 0.012), metal, Vector3(0.235, 1.43, 0.133), model)
		else:
			# Civilian jacket zipper and seams; no fake insignia.
			box(Vector3(0.012, 0.37, 0.014), trim, Vector3(0, 1.32, 0.235), model)

		# Duty belt, holster, utility pouches and handcuff pouch.
		box(Vector3(0.49, 0.095, 0.34), dark, Vector3(0, 0.96, 0), model)
		box(Vector3(0.075, 0.065, 0.035), metal, Vector3(0, 0.96, 0.178), model)
		for x in [-0.22, -0.12, 0.14, 0.23]:
			box(Vector3(0.075, 0.105, 0.075), dark, Vector3(x, 0.96, 0.18), model)
		box(Vector3(0.09, 0.18, 0.11), dark, Vector3(0.28, 0.90, -0.02), model)

		# Head, ears, hairline and readable facial silhouette.
		var head = capsule(0.135, 0.31, skin_mat.albedo_color, Vector3(0, 1.83, 0), model)
		head.scale = Vector3(0.91, 1.0, 0.88)
		orb(Vector3(0.245, 0.11, 0.22), hair_mat, Vector3(0, 1.965, -0.012), model)
		for x in [-0.135, 0.135]:
			orb(Vector3(0.055, 0.075, 0.055), skin_mat, Vector3(x, 1.83, 0.0), model)
		for x in [-0.052, 0.052]:
			orb(Vector3(0.026, 0.018, 0.012), dark, Vector3(x, 1.85, 0.119), model)
			box(Vector3(0.044, 0.012, 0.012), hair_mat, Vector3(x, 1.883, 0.119), model)
		orb(Vector3(0.035, 0.06, 0.04), skin_mat, Vector3(0, 1.81, 0.13), model)
		box(Vector3(0.065, 0.009, 0.012), dark, Vector3(0, 1.755, 0.12), model)
		if cop:
			# Low-profile patrol cap with a short brim.
			orb(Vector3(0.27, 0.085, 0.25), dark, Vector3(0, 2.01, -0.015), model)
			box(Vector3(0.19, 0.018, 0.11), dark, Vector3(0, 1.99, 0.105), model)

		# Articulated sleeves, forearms and gloves; shoulders remain anatomical.
		for x in [-1, 1]:
			var arm = joint(model, Vector3(x * 0.26, 1.52, 0))
			arm.rotation.z = -x * 0.10
			arm.rotation.x = -0.42
			taper(0.082, 0.095, 0.36, fabric, Vector3(0, -0.17, 0), arm)
			var elbow = joint(arm, Vector3(0, -0.32, 0.035))
			elbow.rotation.x = -0.70
			taper(0.065, 0.078, 0.34, fabric, Vector3(0, -0.16, 0), elbow)
			orb(Vector3(0.085, 0.09, 0.08), dark, Vector3(0, -0.34, 0.055), elbow)
			d.arms.append(arm)
			d.elbows.append(elbow)

		# Compact patrol rifle silhouette, attached across the chest.
		var rifle = joint(model, Vector3(0.035, 1.27, 0.35))
		rifle.rotation.x = -0.12
		var steel = mat(Color(0.028, 0.032, 0.038), 0.32, 0.82)
		var polymer = mat(Color(0.035, 0.042, 0.05), 0.78)
		box(Vector3(0.07, 0.075, 0.66), steel, Vector3(0, 0.02, 0.06), rifle)
		box(Vector3(0.09, 0.085, 0.22), polymer, Vector3(0, -0.01, -0.29), rifle)
		box(Vector3(0.055, 0.17, 0.12), polymer, Vector3(0, -0.115, -0.12), rifle)
		cyl(0.018, 0.42, steel, Vector3(0, 0.02, 0.52), rifle).rotation.x = PI / 2
		box(Vector3(0.11, 0.018, 0.22), polymer, Vector3(0, 0.075, 0.16), rifle)

	# Hit volumes are deliberately separate from the render mesh, so detailed
	# imported models preserve the existing hit/headshot gameplay.
	for part in [[Vector3(0.62, 1.55, 0.46), 0.87, false], [Vector3(0.32, 0.36, 0.32), 1.84, true]]:
		var hitbox = body(g, part[0], Vector3(0, part[1], 0))
		hitbox.set_meta("man", d)
		hitbox.set_meta("head", part[2])
	var players = model.find_children("*", "AnimationPlayer", true, false)
	d.anim = players[0] if players.size() > 0 else null
	d.model = model
	men.append(d)
	return d

func pistol() -> void:
	gun = joint(cam, Vector3(0.17, -0.19, -0.45))
	if custom("pistol", gun):
		var moving_part = gun.find_child("slide", true, false)
		gun.set_meta("slide", moving_part if moving_part is Node3D else joint(gun, Vector3.ZERO))
		return
	var steel = mat(Color(0.055, 0.062, 0.073), 0.28, 0.86)
	var polymer = mat(Color(0.022, 0.026, 0.032), 0.74)
	var slide = prism(PackedVector2Array([Vector2(-0.2, 0.01), Vector2(-0.2, 0.055), Vector2(-0.18, 0.07), Vector2(0.06, 0.07), Vector2(0.075, 0.01)]), 0.052, steel, gun)
	gun.set_meta("slide", slide)
	prism(PackedVector2Array([Vector2(-0.19, 0.01), Vector2(0.08, 0.01), Vector2(0.12, -0.16), Vector2(0.05, -0.175), Vector2(0.015, -0.055), Vector2(-0.06, -0.05), Vector2(-0.075, -0.02), Vector2(-0.19, -0.015)]), 0.048, polymer, gun)
	cyl(0.012, 0.035, steel, Vector3(0, 0.043, -0.205), gun).rotation.x = PI / 2
	box(Vector3(0.018, 0.022, 0.012), Color(0.2, 1, 0.4), Vector3(0, 0.077, -0.18), gun)
	for side in [-1, 1]:
		box(Vector3(0.008, 0.012, 0.085), steel, Vector3(side * 0.027, 0.043, -0.075), gun)
		var grip = box(Vector3(0.055, 0.13, 0.09), polymer, Vector3(side * 0.015, -0.105, 0.075), gun)
		grip.rotation.x = -0.2
	var trigger = cyl(0.008, 0.055, steel, Vector3(0, -0.035, 0.065), gun)
	trigger.rotation.z = PI / 2
	var hand_color = Color(0.48, 0.31, 0.23)
	for side in [-1, 1]:
		var hand = capsule(0.032, 0.11, hand_color, Vector3(side * 0.025, -0.09, 0.075), gun)
		hand.rotation.x = -0.4
		var sleeve = capsule(0.047, 0.36, Color(0.035, 0.055, 0.10), Vector3(side * 0.09, -0.17, 0.24), gun)
		sleeve.rotation = Vector3(1.15, side * 0.4, 0)

func configure_performance() -> void:
	# Match the device refresh rate instead of forcing a low fixed frame cap.
	var hz = DisplayServer.screen_get_refresh_rate()
	Engine.max_fps = int(clamp(hz, 60.0, 90.0)) if hz > 0.0 else 60
	Engine.physics_ticks_per_second = 60
	Engine.max_physics_steps_per_frame = 8
	get_viewport().msaa_3d = Viewport.MSAA_2X

func build_environment_dressing() -> void:
	# Street and driveway detailing: broad silhouettes first, fine details close
	# to the bodycam view, with simple collision-free meshes for mobile rendering.
	var curb = mat(Color(0.31, 0.30, 0.28), 0.92)
	var concrete = mat(Color(0.25, 0.23, 0.2), 0.95)
	var glass = mat(Color(0.035, 0.065, 0.095), 0.13, 0.22)
	var metal = mat(Color(0.095, 0.105, 0.115), 0.42, 0.65)
	var trim = mat(Color(0.07, 0.065, 0.058), 0.8)
	var warm = mat(Color(1.0, 0.56, 0.23), 0.25, 0.0)
	warm.emission_enabled = true
	warm.emission = Color(1.0, 0.29, 0.08)
	warm.emission_energy_multiplier = 0.65

	# Pavement edge, broken lane paint and a shallow curb.
	box(Vector3(90, 0.14, 1.65), concrete, Vector3(0, 0.07, 3.0))
	box(Vector3(90, 0.19, 0.26), curb, Vector3(0, 0.095, 3.85))
	box(Vector3(90, 0.14, 1.25), concrete, Vector3(0, 0.07, 10.9))
	for i in range(18):
		box(Vector3(1.75, 0.012, 0.10), Color(0.65, 0.63, 0.55), Vector3(-40 + i * 4.7, 0.025, 7.0))
	for x in [-31.0, -20.0, -9.0, 2.0, 13.0, 24.0, 35.0]:
		box(Vector3(0.08, 0.014, 0.32), Color(0.75, 0.72, 0.63), Vector3(x, 0.025, 6.3))

	# Porch, step nosings, door hardware and realistic window assemblies.
	box(Vector3(4.8, 0.18, 2.15), concrete, Vector3(0, 0.18, -10.62))
	box(Vector3(2.0, 0.17, 0.52), curb, Vector3(0, 0.085, -9.25))
	box(Vector3(1.76, 0.08, 0.18), trim, Vector3(-0.7, 1.22, -11.88))
	cyl(0.035, 0.045, metal, Vector3(0.48, 1.25, -11.88), self)
	for x in [-2.15, 2.15]:
		box(Vector3(0.18, 3.05, 0.18), trim, Vector3(x, 1.53, -10.8))
		box(Vector3(0.29, 0.12, 0.29), curb, Vector3(x, 3.08, -10.8))
	for x in [-4.0, 4.0]:
		box(Vector3(2.0, 1.08, 0.08), glass, Vector3(x, 2.15, -11.78))
		for dx in [-1.03, 1.03]:
			box(Vector3(0.075, 1.22, 0.14), trim, Vector3(x + dx, 2.15, -11.72))
		for y in [1.56, 2.74]:
			box(Vector3(2.15, 0.075, 0.14), trim, Vector3(x, y, -11.72))
		box(Vector3(0.045, 1.05, 0.07), metal, Vector3(x, 2.15, -11.66))
		box(Vector3(1.98, 0.035, 0.07), metal, Vector3(x, 2.15, -11.66))
		box(Vector3(2.22, 0.09, 0.22), curb, Vector3(x, 2.83, -11.72))
	# Address plaque and warm porch light.
	box(Vector3(0.28, 0.16, 0.035), darken(Color(0.03, 0.04, 0.055)), Vector3(0.9, 2.35, -11.78))
	var address = Label3D.new()
	address.text = "14"
	address.font_size = 88
	address.pixel_size = 0.0022
	address.position = Vector3(0.9, 2.30, -11.70)
	address.modulate = Color(0.86, 0.84, 0.75)
	add_child(address)
	box(Vector3(0.36, 0.09, 0.18), trim, Vector3(0.0, 2.95, -10.55))
	box(Vector3(0.20, 0.12, 0.12), warm, Vector3(0.0, 2.87, -10.55))
	var porch_light = OmniLight3D.new()
	porch_light.light_color = Color(1.0, 0.55, 0.29)
	porch_light.light_energy = 0.55
	porch_light.omni_range = 6.0
	porch_light.position = Vector3(0.0, 2.72, -10.1)
	add_child(porch_light)

	# Yard fence: weathered posts and rails, kept sparse to preserve visibility.
	var fence_wood = mat(Color(0.20, 0.13, 0.085), 0.9)
	for side in [-1, 1]:
		for i in range(7):
			var x = side * (7.4 + i * 1.05)
			box(Vector3(0.11, 1.05, 0.12), fence_wood, Vector3(x, 0.52, -5.0))
		for y in [0.32, 0.76]:
			box(Vector3(7.0, 0.09, 0.11), fence_wood, Vector3(side * 10.55, y, -5.0))

	# Mailbox, trash bins and a drain close to the sidewalk.
	var bin_mat = mat(Color(0.055, 0.075, 0.08), 0.78)
	box(Vector3(0.42, 0.52, 0.42), bin_mat, Vector3(6.4, 0.28, -2.6))
	box(Vector3(0.46, 0.07, 0.46), metal, Vector3(6.4, 0.56, -2.6))
	box(Vector3(0.34, 0.40, 0.32), bin_mat, Vector3(7.0, 0.22, -2.65))
	cyl(0.045, 1.15, metal, Vector3(-7.1, 0.57, -3.2), self)
	box(Vector3(0.42, 0.23, 0.34), metal, Vector3(-7.1, 1.08, -3.2))
	box(Vector3(0.48, 0.035, 0.39), trim, Vector3(-7.1, 1.21, -3.2))
	box(Vector3(0.48, 0.035, 0.39), trim, Vector3(-7.1, 0.94, -3.2))

	# Streetlamp with a modest warm pool of light.
	cyl(0.055, 6.0, metal, Vector3(12.5, 3.0, 2.7), self)
	var arm = cyl(0.035, 1.1, metal, Vector3(12.0, 5.8, 2.7), self)
	arm.rotation.z = PI / 2
	box(Vector3(0.5, 0.13, 0.25), trim, Vector3(11.45, 5.76, 2.7))
	var lamp = OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.71, 0.45)
	lamp.light_energy = 0.75
	lamp.omni_range = 9.0
	lamp.position = Vector3(11.45, 5.55, 2.7)
	add_child(lamp)

func darken(c: Color) -> Color:
	return Color(c.r * 0.8, c.g * 0.8, c.b * 0.8, c.a)

func animation_clip(player: AnimationPlayer, wanted: String) -> StringName:
	for clip in player.get_animation_list():
		if String(clip).to_lower() == wanted:
			return clip
	for clip in player.get_animation_list():
		if String(clip).to_lower().contains(wanted):
			return clip
	if wanted == "walk":
		for clip in player.get_animation_list():
			if String(clip).to_lower().contains("run"):
				return clip
	return &""

func _ready() -> void:
	configure_performance()
	var env = Environment.new()
	var sky = Sky.new()
	var sm = ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.08, 0.1, 0.25)
	sm.sky_horizon_color = Color(0.85, 0.42, 0.25)
	sm.ground_horizon_color = Color(0.35, 0.22, 0.22)
	sky.sky_material = sm
	if ResourceLoader.exists("res://assets/dl/sky.hdr"):
		var pano = PanoramaSkyMaterial.new()
		pano.panorama = load("res://assets/dl/sky.hdr")
		sky.sky_material = pano
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = false # cheaper on mobile GL Compatibility; keep contrast from tone mapping.
	env.fog_enabled = true
	env.fog_light_color = Color(0.36, 0.32, 0.30)
	env.fog_density = 0.006
	env.fog_depth_begin = 14.0
	env.fog_depth_end = 62.0
	env.adjustment_enabled = true
	env.adjustment_brightness = 0.98
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 0.88
	var we = WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-18, 35, 0)
	sun.light_color = Color(1, 0.62, 0.35)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 38.0
	sun.shadow_bias = 0.045
	add_child(sun)
	box(Vector3(90, 0.1, 90), Color(0.07, 0.11, 0.05), Vector3(0, -0.05, 0))
	box(Vector3(90, 0.02, 7), Color(0.04, 0.04, 0.045), Vector3(0, 0.01, 7))
	box(Vector3(2, 0.02, 15), Color(0.25, 0.23, 0.2), Vector3(0, 0.02, -4))
	var wall = Color(0.5, 0.44, 0.35)
	for w in [[-6.0, 2.0], [-1.85, 2.3], [1.85, 2.3], [6.0, 2.0]]:
		box(Vector3(w[1], 3.6, 0.3), wall, Vector3(w[0], 1.8, -12), self, true)
	for x in [-4.0, 4.0]:
		box(Vector3(2, 1, 0.3), wall, Vector3(x, 0.5, -12), self, true)
		box(Vector3(2, 1.2, 0.3), wall, Vector3(x, 3, -12), self, true)
		box(Vector3(2.2, 0.1, 0.45), Color.WHITE, Vector3(x, 1.02, -11.95))
	for i in 17:
		box(Vector3(14.2, 0.025, 0.04), Color(0.38, 0.33, 0.27), Vector3(0, 3.62 + i * 0.001, -11.83 - i * 0.001))
	box(Vector3(1.4, 1.1, 0.3), wall, Vector3(0, 3.05, -12), self, true)
	box(Vector3(14, 3.6, 0.3), Color(0.03, 0.025, 0.02), Vector3(0, 1.8, -15), self, true)
	prism(PackedVector2Array([Vector2(-16, 3.55), Vector2(-13.5, 5.4), Vector2(-11.2, 3.55)]), 15, mat(Color(0.16, 0.06, 0.05), 0.9), self)
	door = joint(self, Vector3(-0.7, 0, -12))
	box(Vector3(1.4, 2.5, 0.1), Color(0.18, 0.08, 0.03), Vector3(0.7, 1.25, 0), door, true)
	for x in [-15, -10, 11, 17]:
		cyl(0.2, 3, mat(Color(0.1, 0.06, 0.03)), Vector3(x, 1.5, -9), self)
		for i in 3:
			capsule(1.3 - i * 0.2, 2.6 - i * 0.3, Color(0.04, 0.09, 0.04), Vector3(x + (i - 1) * 0.6, 3.4 + i * 0.5, -9), self)
	build_environment_dressing()
	car(Vector3(-3.8, 0, -0.5), PI / 2 + 0.15)
	blocks.append(Rect2(-6.7, -2.2, 5.8, 3.4))
	cam = Camera3D.new()
	cam.fov = 92
	cam.current = true
	cam.rotation_order = EULER_ORDER_YXZ
	cam.position = Vector3(0.5, 1.7, 6)
	add_child(cam)
	pistol()
	flash = OmniLight3D.new()
	flash.light_color = Color(1, 0.7, 0.3)
	flash.position.z = -0.8
	flash.light_energy = 0
	cam.add_child(flash)
	var layer = CanvasLayer.new()
	add_child(layer)
	var fx = ColorRect.new()
	var sh = Shader.new()
	sh.code = """shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, filter_linear;
uniform float hurt;
void fragment(){
	vec2 c = SCREEN_UV - 0.5; float r = dot(c, c);
	vec2 u = 0.5 + c * (1.0 + 0.22 * r) / 1.11; vec2 a = c * r * 0.02;
	vec3 k = vec3(texture(screen, u + a).r, texture(screen, u).g, texture(screen, u - a).b);
	k = mix(vec3(dot(k, vec3(0.3, 0.59, 0.11))), k, 0.85);
	k += (fract(sin(dot(UV * 913.0 + fract(TIME), vec2(12.9, 78.2))) * 43758.5) - 0.5) * 0.07;
	k *= 1.0 - smoothstep(0.15, 0.55, r) * 0.8;
	COLOR = vec4(mix(k, vec3(0.5, 0.0, 0.0), hurt * smoothstep(0.0, 0.4, r)), 1.0);
}"""
	hurt_mat = ShaderMaterial.new()
	hurt_mat.shader = sh
	fx.material = hurt_mat
	ui = Control.new()
	sub = Label.new()
	for n in [fx, ui]:
		n.set_anchors_preset(Control.PRESET_FULL_RECT)
		n.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(n)
	sub.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	sub.offset_top = 90
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 28)
	sub.add_theme_constant_override("outline_size", 8)
	layer.add_child(sub)
	ui.draw.connect(hud)
	loop_sfx("ambient", 0)
	await wait(1)
	say("Unit twelve, shots reported at fourteen Maple Street.", "Dispetçer: Maple küçəsi 14-də atəş səsi xəbəri var.", true)
	await wait(5)
	say("Unit twelve on scene. Approaching the house.", "Xəbər gələn evə gəldik, yaxınlaşırıq. Roger!")

func buttons() -> Dictionary:
	var s = ui.size
	var b = {"fire": [s - Vector2(150, 190), 80.0, "ATƏŞ"], "rel": [s - Vector2(330, 100), 55.0, "DARAQ"], "crouch": [s - Vector2(110, 380), 55.0, "ƏYİL"], "aim": [s - Vector2(290, 260), 55.0, "NİŞAN"]}
	if state == "walk" and Vector2(cam.position.x, cam.position.z + 11).length() < 2.5:
		b["knock"] = [Vector2(s.x / 2, s.y - 110), 80.0, "DÖY"]
	if state == "over":
		b = {"again": [s / 2 + Vector2(0, 90), 100.0, "YENİDƏN"]}
	return b

func hud() -> void:
	var f = ThemeDB.fallback_font
	var s = ui.size
	for b in buttons().values():
		ui.draw_circle(b[0], b[1], Color(0, 0, 0, 0.4))
		ui.draw_arc(b[0], b[1], 0, TAU, 40, Color(1, 1, 1, 0.6), 3)
		ui.draw_string(f, b[0] + Vector2(-b[1], 8), b[2], HORIZONTAL_ALIGNMENT_CENTER, b[1] * 2, 24)
	ui.draw_circle(s / 2, 3, Color(1, 1, 1, 0.6))
	ui.draw_arc(Vector2(170, s.y - 170), 90, 0, TAU, 40, Color(1, 1, 1, 0.3), 3)
	ui.draw_circle(Vector2(170, s.y - 170) + move * 60, 32, Color(1, 1, 1, 0.4))
	var stamp = Time.get_datetime_dict_from_system()
	var stamp_text = "%04d-%02d-%02d  %02d:%02d:%02d" % [stamp.year, stamp.month, stamp.day, stamp.hour, stamp.minute, stamp.second]
	ui.draw_circle(Vector2(s.x - 455, 42), 7, Color(0.92, 0.08, 0.055))
	ui.draw_string(f, Vector2(s.x - 438, 49), "REC  BODYCAM  " + stamp_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20)
	ui.draw_string(f, Vector2(30, 45), "CAN %d   GÜLLƏ %s   %d/%d" % [int(hp), "..." if reloading > 0 else str(ammo), kills, TOTAL], HORIZONTAL_ALIGNMENT_LEFT, -1, 26)

func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if not e.pressed:
			if fingers.get(e.index, "") == "move":
				move = Vector2.ZERO
			fingers.erase(e.index)
			return
		var p = make_input_local_ui(e.position)
		var role = "move" if p.x < ui.size.x * 0.4 else "look"
		var b = buttons()
		for k in b:
			if p.distance_to(b[k][0]) < b[k][1]:
				role = k
		fingers[e.index] = role
		if role == "rel":
			reload()
		elif role == "crouch":
			crouch = not crouch
		elif role == "aim":
			aim = not aim
		elif role == "knock":
			knock()
		elif role == "again":
			get_tree().reload_current_scene()
	elif e is InputEventScreenDrag:
		var role = fingers.get(e.index, "")
		if role == "move":
			move = ((make_input_local_ui(e.position) - Vector2(170, ui.size.y - 170)) / 80.0).limit_length(1)
		elif role == "look" or role == "fire":
			yaw -= e.relative.x * 0.005
			pitch = clamp(pitch - e.relative.y * 0.004, -1.0, 1.0)

func make_input_local_ui(p: Vector2) -> Vector2:
	return ui.get_global_transform_with_canvas().affine_inverse() * p

func knock() -> void:
	state = "knock"
	sfx("knock")
	await wait(0.8)
	say("Police department! Sir! Sir!", "Polis! Cənab! Cənab!")
	await wait(3)
	sfx("knock")
	say("Is anybody home? Open the door!", "Kimsə var? Qapını açın!")
	await wait(3.5)
	state = "open"
	create_tween().tween_property(door, "rotation:y", -1.9, 0.5)
	spawn(Vector3(0, 0, -12.7))
	await wait(0.6)
	say("Gun! Gun! Get back!", "Silah! Geri çəkil!")
	create_tween().tween_property(cam, "position", Vector3(0.3, cam.position.y, -6), 1.0)
	await wait(1.2)
	if state == "open":
		state = "fight"
	say("Shots fired! Shoot! Fire! Requesting backup!", "Atəş! ATƏŞ AÇ! Dəstək lazımdır!", true)

func spawn(pos: Vector3) -> void:
	var skin = [Color(0.2, 0.1, 0.06), Color(0.6, 0.4, 0.28), Color(0.36, 0.2, 0.12)][spawned % 3]
	var shirt = [Color(0.05, 0.05, 0.05), Color(0.2, 0.03, 0.03), Color(0.08, 0.12, 0.07)][spawned % 3]
	man(pos, shirt, skin).slot = pos
	spawned += 1

func ray(from: Vector3, to: Vector3) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to))

func reload() -> void:
	if reloading <= 0 and ammo < 17:
		reloading = 1.6
		sfx("reload")

func shoot() -> void:
	if cool > 0 or reloading > 0 or state in ["walk", "knock", "over"]:
		return
	if ammo == 0:
		reload()
		return
	ammo -= 1
	cool = 0.18
	kick = 1.0
	flash.light_energy = 4
	sfx("pistol")
	Input.vibrate_handheld(40)
	var fire_at = gun.to_global(Vector3(0, 0.043, -0.25))
	sparks(fire_at, Color(1, 0.75, 0.3), 8, 1.2)
	var from = cam.global_position
	var h = ray(from, from - cam.global_transform.basis.z * 60)
	var fwd = -cam.global_transform.basis.z
	pitch += 0.014
	yaw += randf_range(-0.006, 0.006)
	var casing = cyl(0.006, 0.022, mat(Color(0.8, 0.6, 0.2), 0.3, 1), cam.to_global(Vector3(0.19, -0.13, -0.45)), self)
	var tw = create_tween()
	tw.tween_property(casing, "position", casing.position + cam.global_transform.basis.x * 0.8 - Vector3(0, 1.5, 0), 0.6).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(casing.queue_free)
	if h.is_empty():
		return
	if h.collider.has_meta("man"):
		var d = h.collider.get_meta("man")
		if not d.cop:
			damage(d, 3 if h.collider.get_meta("head") else 1)
		sparks(h.position, Color(0.35, 0.01, 0.01), 16, 2.0)
	else:
		var impact = box(Vector3.ONE * 0.05, Color(0.035, 0.032, 0.028), h.position - fwd * 0.01)
		get_tree().create_timer(12.0).timeout.connect(impact.queue_free)
		sparks(h.position, Color(0.6, 0.55, 0.45))

func damage(d: Dictionary, n: int) -> void:
	if d.dead:
		return
	d.hp -= n
	d.flinch = 0.3
	if d.hp > 0:
		return
	d.dead = true
	if d.anim != null:
		d.anim.stop()
	kills += 1
	for c in d.g.get_children():
		if c is StaticBody3D:
			c.queue_free()
	var tw = create_tween()
	tw.tween_property(d.g, "rotation:x", -PI / 2, 0.7).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.parallel().tween_property(d.g, "position:y", 0.15, 0.7)
	say("Suspect down!", "Şübhəli vuruldu!", true)
	if kills == 3:
		backup()
	if kills == TOTAL:
		finish("Ərazi təmizdir. Tapşırıq tamamlandı!")

func finish(t: String) -> void:
	state = "over"
	await wait(0.5)
	sub.text = t

func backup() -> void:
	say("Backup arriving on scene!", "Dəstək gəlir!", true)
	sfx("siren", -6)
	for s in [-1, 1]:
		var g = car(Vector3(s * 35, 0, 5), s * PI / 2)
		create_tween().tween_property(g, "position:x", s * 8.0, 3.0).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	await wait(3)
	sfx("siren", -10)
	for s in [-1, 1]:
		var d = man(Vector3(s * 8, 0, 3), Color(0.03, 0.05, 0.14), Color(0.6, 0.4, 0.28), true)
		d.goal = Vector3(s * 6, 0, -1)

func animate(d: Dictionary, delta: float) -> void:
	var g = d.g
	var to = d.goal - g.position
	var moving = to.length() > 0.1
	if moving:
		g.position += to.normalized() * min(2.5 * delta, to.length())
	var phase = time * 9.0
	for i in d.legs.size():
		var a = sin(phase + i * PI) if moving else 0.0
		d.legs[i].rotation.x = a * 0.6
		d.knees[i].rotation.x = max(0.0, -a) * 0.9
	if d.anim == null:
		d.model.position.y = abs(sin(phase)) * 0.035 if moving else sin(time * 2.0) * 0.006
	d.flinch = max(0.0, d.flinch - delta)
	d.model.rotation.x = -d.flinch
	if d.anim:
		var wanted = "walk" if moving else "idle"
		var clip = animation_clip(d.anim, wanted)
		if clip != &"" and d.get("anim_state", "") != String(clip):
			d.anim.play(clip, 0.16)
			d.anim_state = String(clip)
	else:
		for i in d.arms.size():
			var sway = sin(phase + i * PI) * (0.08 if moving else 0.025)
			d.arms[i].rotation.x = -0.42 + sway
			d.elbows[i].rotation.x = -0.70 - abs(sway) * 0.2

func _process(delta: float) -> void:
	time += delta
	cool -= delta
	kick = move_toward(kick, 0, delta * 7)
	flash.light_energy = move_toward(flash.light_energy, 0, delta * 40)
	for b in bars:
		var on = (int(time * 7) + b[2] * 2) % 4 < 2 and int(time * 28) % 2 == 0
		var near_camera = cam.global_position.distance_to(b[0].global_position) < 28.0
		b[0].visible = near_camera
		b[0].light_energy = 2.0 if on and near_camera else 0.0
		b[1].emission_energy_multiplier = 5.0 if on else 0.2
	if reloading > 0:
		reloading -= delta
		if reloading <= 0:
			ammo = 17
	var lift = sin(PI * clamp(1.0 - reloading / 1.6, 0.0, 1.0)) if reloading > 0 else 0.0
	gun.position = Vector3(0.17 + cos(walk / 2) * 0.012, -0.19 + sin(walk) * 0.009 - lift * 0.1, -0.45 + kick * 0.07)
	if aim and reloading <= 0:
		gun.position = Vector3(0, -0.085 + kick * 0.015, -0.4 + kick * 0.07)
	cam.fov = lerp(cam.fov, 55.0 if aim else 80.0, delta * 10)
	gun.rotation = Vector3(kick * 0.22 + lift * 0.5, 0, lift * 0.9)
	gun.get_meta("slide").position.z = kick * 0.05
	hurt_mat.set_shader_parameter("hurt", clamp((100.0 - hp) / 100.0, 0.0, 0.8))
	ui.queue_redraw()
	if state == "over":
		return
	if "fire" in fingers.values():
		shoot()
	var step = Vector3(move.x, 0, move.y).rotated(Vector3.UP, yaw) * (1.8 if crouch else 3.4) * delta
	var p = cam.position + step
	p.x = clamp(p.x, -14.0, 14.0)
	p.z = clamp(p.z, -10.6, 11.0)
	var blocked = false
	for r in blocks:
		blocked = blocked or r.has_point(Vector2(p.x, p.z))
	if not blocked:
		cam.position.x = p.x
		cam.position.z = p.z
	var before = sin(walk)
	walk += move.length() * delta * 9
	if before > 0 and sin(walk) <= 0:
		sfx("step", -8)
	cam.position.y = lerp(cam.position.y, (1.05 if crouch else 1.7) + sin(walk) * (0.025 if move.length() > 0.1 else 0.004), delta * 10)
	cam.rotation = Vector3(pitch, yaw, sin(walk / 2) * 0.012)
	var alive = men.filter(func(d): return not d.dead and not d.cop)
	if state == "fight" and spawned < TOTAL and alive.size() < min(3, kills + 1):
		var slots = [Vector3(0, 0, -12.7), Vector3(-4, 0, -12.7), Vector3(4, 0, -12.7), Vector3(-8.6, 0, -11), Vector3(8.6, 0, -11)]
		var free = slots.filter(func(s): return not alive.any(func(d): return d.slot == s))
		spawn(free.pick_random())
	for d in men:
		if d.dead:
			continue
		animate(d, delta)
		var foes = alive if d.cop else []
		if d.cop and foes.is_empty():
			continue
		var target = foes[0].g.position + Vector3(0, 1.3, 0) if d.cop else cam.position
		var look = target - d.g.position
		d.g.rotation.y = atan2(look.x, look.z)
		d.t -= delta
		if d.t > 0 or state != "fight":
			continue
		d.t = randf_range(1.0, 2.4)
		var from = d.g.position + Vector3(0, 1.35, 0) + Vector3(look.x, 0, look.z).normalized() * 0.7
		sfx("rifle", -3, from)
		var light = OmniLight3D.new()
		light.light_color = Color(1, 0.7, 0.3)
		light.light_energy = 4
		light.position = from
		add_child(light)
		get_tree().create_timer(0.07).timeout.connect(light.queue_free)
		streak(from, target + Vector3(randf_range(-0.4, 0.4), randf_range(-0.4, 0.2), 0))
		if d.cop:
			if randf() < 0.3:
				damage(foes[0], 1)
		else:
			var h = ray(from, cam.position)
			if (h.is_empty() or h.collider.has_meta("man")) and randf() < (0.25 if crouch else 0.45):
				hp -= 9
				Input.vibrate_handheld(120)
				pitch += randf_range(-0.04, 0.05)
				if hp <= 0:
					finish("Vuruldun.")
	if state == "fight" and hp > 0:
		hp = min(100.0, hp + delta * 2)
