# 구름 하나: 로브(공) SDF 박스 + 얼굴 스프라이트 + 부풀기/떠오르기/떠다니기 애니메이션
extends Node3D

const RISE := 8.0
const GROW := 1.8

var mat: ShaderMaterial
var faces: Array[Sprite3D] = []
var state := "grow"
var t := 0.0
var start_pos := Vector3.ZERO
var target_pos := Vector3.ZERO
var start_scale := 1.0
var target_scale := 0.5
var drift := 0.2
var phase := 0.0
var tex_open: Texture2D
var tex_closed: Texture2D
var blink_t := 3.0
var face_a := 0.0


# lobes: 로컬(월드 단위) Vector4(x, y, z, 반지름)
func setup(lobes: Array[Vector4], face_lobes: Array, shader: Shader, noise: Texture3D, face_pair: Array, sun_dir: Vector3) -> void:
	phase = randf() * TAU
	blink_t = randf_range(1.5, 4.0)
	var ext := Vector3.ZERO
	var rmin := 1e9
	for L in lobes:
		ext.x = maxf(ext.x, absf(L.x) + L.w * 1.15)
		ext.y = maxf(ext.y, absf(L.y) + L.w * 1.15)
		ext.z = maxf(ext.z, absf(L.z) + L.w * 1.15)
		rmin = minf(rmin, L.w)
	var size := ext * 2.0 + Vector3.ONE * 0.15
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mat = ShaderMaterial.new()
	mat.shader = shader
	var arr := PackedVector4Array()
	arr.resize(80)
	for i in mini(lobes.size(), 80):
		arr[i] = lobes[i]
	mat.set_shader_parameter("lobes", arr)
	mat.set_shader_parameter("lobe_count", mini(lobes.size(), 80))
	mat.set_shader_parameter("box_size", size)
	mat.set_shader_parameter("noise_tex", noise)
	mat.set_shader_parameter("sun_dir", sun_dir)
	mat.set_shader_parameter("blend_k", clampf(rmin * 0.9, 0.06, 0.3))
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	tex_open = face_pair[0]
	tex_closed = face_pair[1]
	for L: Vector4 in face_lobes:
		var sp := Sprite3D.new()
		sp.texture = tex_open
		sp.pixel_size = L.w * 1.2 / 55.0
		sp.position = Vector3(L.x, L.y, L.z + L.w + 0.04)
		sp.shaded = false
		sp.no_depth_test = true
		sp.render_priority = 10
		add_child(sp)
		faces.append(sp)
	set_alpha(0.0)


func set_alpha(a: float) -> void:
	mat.set_shader_parameter("alpha_mul", a)
	for sp in faces:
		sp.modulate.a = a * face_a


func leave() -> void:
	state = "leave"
	t = 0.0


func _process(delta: float) -> void:
	t += delta
	match state:
		"grow":
			var u := minf(t / GROW, 1.0)
			mat.set_shader_parameter("grow", u)
			face_a = clampf((u - 0.55) * 3.0, 0.0, 1.0)
			set_alpha(1.0)
			if u >= 1.0:
				state = "rise"
				t = 0.0
		"rise":
			var u := minf(t / RISE, 1.0)
			var e := u * u * (3.0 - 2.0 * u)
			position = start_pos.lerp(target_pos, e) + Vector3(sin(t * 1.6) * 0.5 * (1.0 - u), 0, 0)
			scale = Vector3.ONE * lerpf(start_scale, target_scale, e)
			rotation.z = sin(t * 1.3) * 0.07 * (1.0 - u)
			if u >= 1.0:
				state = "float"
				t = 0.0
		"float", "leave":
			var now := Time.get_ticks_msec() / 1000.0
			position.x += drift * delta
			position.y = target_pos.y + sin(now * 0.6 + phase) * 0.15 + (t * 0.4 if state == "leave" else 0.0)
			rotation.z = sin(now * 0.5 + phase) * 0.03
			var lim := 16.0 + absf(position.z) * 0.6
			if position.x > lim:
				position.x = -lim
			elif position.x < -lim:
				position.x = lim
			if state == "leave":
				set_alpha(maxf(0.0, 1.0 - t / 3.0))
				if t >= 3.0:
					queue_free()
	if not faces.is_empty():
		blink_t -= delta
		var closed := blink_t < 0.0
		for sp in faces:
			sp.texture = tex_closed if closed else tex_open
		if blink_t < -0.13:
			blink_t = randf_range(2.5, 5.0)
