# Cloud Me 3D — 구름 렌더링 시안 (데모 손님 실루엣이 말랑한 3D 구름이 되어 하늘로)
extends Node3D

const Silhouette := preload("res://silhouette.gd")
const Cloud := preload("res://cloud.gd")
const Live := preload("res://live.gd")
const CELL := 0.05
const SUN_DIR := Vector3(-0.35, 0.85, 0.4)
const MW := 128
const MH := 96

var shader: Shader = preload("res://cloud_soft.gdshader")
var grass: Shader = preload("res://grass.gdshader")
var noise_tex: NoiseTexture3D
var face_tex := []
var people: Array = []
var spawn_t := 0.4
var clock := 0.0
var shot_dir := ""
var shot_times := [1.0, 2.0, 4.0, 12.0, 20.0]
var live: Node3D


func _ready() -> void:
	randomize()
	noise_tex = NoiseTexture3D.new()
	noise_tex.width = 64
	noise_tex.height = 64
	noise_tex.depth = 64
	noise_tex.seamless = true
	var fn := FastNoiseLite.new()
	fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fn.frequency = 0.15
	fn.fractal_octaves = 2
	noise_tex.noise = fn
	_build_world()
	for m in [0, 0, 1]:
		face_tex.append([Silhouette.make_face(false, m), Silhouette.make_face(true, m)])
	for i in 8:
		_spawn_ambient()
	live = Live.new()
	add_child(live)
	live.captured.connect(_on_captured)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shot_dir = a.substr(8)
		elif a.begins_with("--shot-times="):
			shot_times = []
			for v in a.substr(13).split(","):
				shot_times.append(float(v))


func _grass_mat() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = grass
	return m


func _build_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ShaderMaterial.new()
	sm.shader = preload("res://sky.gdshader")
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.fog_enabled = true
	env.fog_light_color = Color(0.8, 0.9, 0.99)
	env.fog_density = 0.006
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	add_child(sun)
	sun.look_at_from_position(Vector3.ZERO, -SUN_DIR, Vector3.UP)
	sun.light_energy = 0.9
	sun.light_color = Color(1.0, 0.97, 0.92)

	var cam := Camera3D.new()
	add_child(cam)
	cam.fov = 52
	cam.look_at_from_position(Vector3(0, 1.7, 11.5), Vector3(0, 3.8, 0), Vector3.UP)
	cam.current = true
	var ca := CameraAttributesPractical.new()
	ca.dof_blur_far_enabled = true
	ca.dof_blur_far_distance = 24.0
	ca.dof_blur_far_transition = 18.0
	ca.dof_blur_amount = 0.07
	cam.attributes = ca

	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(400, 400)
	pm.subdivide_width = 4
	pm.subdivide_depth = 4
	ground.mesh = pm
	ground.material_override = _grass_mat()
	add_child(ground)
	var hills := [
		[Vector3(0, -12, -36), Vector3(60, 17, 14), Color(0.55, 0.78, 0.50), Color(0.66, 0.86, 0.58)],
		[Vector3(-24, -8, -26), Vector3(20, 13, 10), Color(0.50, 0.76, 0.42), Color(0.62, 0.85, 0.50)],
		[Vector3(13, -7, -15), Vector3(16, 11, 9), Color(0.42, 0.74, 0.32), Color(0.60, 0.86, 0.42)],
		[Vector3(-11, -6, -10), Vector3(14, 9.5, 8), Color(0.46, 0.78, 0.34), Color(0.66, 0.89, 0.44)],
	]
	for hl in hills:
		var hm := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = 1.0
		s.height = 2.0
		s.radial_segments = 64
		s.rings = 32
		hm.mesh = s
		var gm := _grass_mat()
		gm.set_shader_parameter("green_a", hl[2])
		gm.set_shader_parameter("green_b", hl[3])
		hm.material_override = gm
		hm.position = hl[0]
		hm.scale = hl[1]
		add_child(hm)


func _make_cloud(lobes: Array[Vector4], face_lobes: Array) -> Node3D:
	var c: Node3D = Cloud.new()
	add_child(c)
	c.setup(lobes, face_lobes, shader, noise_tex, face_tex.pick_random(), SUN_DIR)
	return c


func _spawn_ambient() -> void:
	var c := _make_cloud(Silhouette.blob_lobes(), [])
	var z := randf_range(-36.0, -14.0)
	c.position = Vector3(randf_range(-26.0, 26.0), randf_range(7.5, 12.0) + (-z - 14.0) * 0.3, z)
	c.scale = Vector3.ONE * randf_range(1.2, 2.0)
	c.target_pos = c.position
	c.drift = randf_range(0.12, 0.35)
	c.state = "float"
	c.mat.set_shader_parameter("grow", 1.0)
	c.set_alpha(1.0)


func _to_world(a: Array) -> Array[Vector4]:
	var out: Array[Vector4] = []
	for L: Vector4 in a:
		out.append(L * CELL)
	return out


func _spawn_person() -> void:
	var keys := Silhouette.POSES.keys()
	var two := randf() < 0.3
	var shapes := Silhouette.person_shapes(56.0 if two else 64.0, 90.0, MH * randf_range(0.66, 0.76), Silhouette.POSES[keys.pick_random()], Silhouette.STYLES.pick_random())
	if two:
		shapes.append_array(Silhouette.person_shapes(86.0, 90.0, MH * randf_range(0.42, 0.5), Silhouette.POSES[keys.pick_random()], Silhouette.STYLES.pick_random()))
	var data := Silhouette.build(Silhouette.rasterize(shapes, MW, MH), MW, MH, 6)
	if data.is_empty():
		return
	var lobes := _to_world(data["lobes"])
	var c := _make_cloud(lobes, _to_world(data["face_lobes"]))
	var bottom := 1e9
	for L in lobes:
		bottom = minf(bottom, L.y - L.w)
	c.start_pos = Vector3(randf_range(-2.5, 2.5), -bottom, 0.0)
	c.position = c.start_pos
	c.target_pos = Vector3(randf_range(-7.0, 7.0), randf_range(6.5, 9.5), randf_range(-9.0, -3.0))
	c.target_scale = randf_range(0.5, 0.65)
	c.drift = randf_range(0.12, 0.35) * (1.0 if randf() < 0.5 else -1.0)
	_add_person(c)


# 웹캠 손님이 멈췄을 때: 그 자리 그 모양 그대로 구름을 만들어 띄움
func _on_captured(bin: PackedByteArray) -> void:
	var data := Silhouette.build(bin, MW, MH, 6)
	if data.is_empty():
		return
	var c := _make_cloud(_to_world(data["lobes"]), _to_world(data["face_lobes"]))
	var center := Vector2(data["ox"] + data["w"] * 0.5, data["oy"] + data["h"] * 0.5)
	c.start_pos = live.cell_to_world(center)
	c.position = c.start_pos
	c.target_pos = Vector3(clampf(c.start_pos.x * 1.5, -7.0, 7.0) + randf_range(-1.5, 1.5), randf_range(6.5, 9.5), randf_range(-9.0, -3.0))
	c.target_scale = randf_range(0.5, 0.65)
	c.drift = randf_range(0.12, 0.35) * (1.0 if randf() < 0.5 else -1.0)
	_add_person(c)


func _add_person(c: Node3D) -> void:
	people.append(c)
	people = people.filter(func(o): return is_instance_valid(o))
	var alive := people.filter(func(o): return o.state != "leave")
	if alive.size() > 7:
		alive[0].leave()


func _process(delta: float) -> void:
	clock += delta
	# 웹캠이 연결돼 있으면 데모 손님은 쉬고, 25초 넘게 아무도 없을 때만 나옴
	var demo_ok: bool = not live.is_live() or live.idle_t > 25.0
	spawn_t -= delta
	if spawn_t <= 0.0 and demo_ok:
		_spawn_person()
		spawn_t = 7.0
	if shot_dir != "" and not shot_times.is_empty() and clock >= shot_times[0]:
		var at: float = shot_times.pop_front()
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(shot_dir.path_join("shot_%02d.png" % int(at)))
		if shot_times.is_empty():
			get_tree().quit()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_SPACE:
				_spawn_person()
			KEY_F:
				var fs := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if fs else DisplayServer.WINDOW_MODE_FULLSCREEN)
			KEY_ESCAPE:
				get_tree().quit()
