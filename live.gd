# 웹캠 연결: sender.py가 UDP로 보내는 128x96 사람 마스크를 받아
# 웹 시안과 같은 '발 위치 판정 + 멈춤 감지'를 하고, 멈추면 captured 신호를 보냄
extends Node3D

signal captured(bin: PackedByteArray)

const MW := 128
const MH := 96
const N := MW * MH
const CELL := 0.05
const CFG_PATH := "user://cloudme.cfg"

var cfg := {"hold": 2.5, "move_thr": 0.14, "mask_thr": 0.5, "stand_on": true, "stand_min": 0.74, "stand_max": 0.92, "mirror": false, "port": 4242}

var udp := PacketPeerUDP.new()
var last_packet := -100.0
var packets := 0
var mask := PackedFloat32Array()
var bin := PackedByteArray()
var all_bin := PackedByteArray()
var ref := PackedByteArray()
var lab := PackedInt32Array()
var q := PackedInt32Array()
var ghost_bytes := PackedByteArray()

var present := false
var others := false
var area := 0
var ratio := 0.0
var still := 0.0
var need_move := false
var cooldown := 0.0
var idle_t := 999.0
var top := Vector2.ZERO
var flash := 0.0
var since := 0.0

var ghost: MeshInstance3D
var ghost_mat: ShaderMaterial
var ghost_img: Image
var ghost_tex: ImageTexture
var count_label: Label3D
var hint: Label
var dbg_rect: TextureRect
var dbg_label: Label
var debug := false


func _ready() -> void:
	_load_cfg()
	debug = "--debug" in OS.get_cmdline_user_args()
	mask.resize(N)
	bin.resize(N)
	all_bin.resize(N)
	lab.resize(N)
	q.resize(N)
	ghost_bytes.resize(N)
	var err := udp.bind(int(cfg["port"]))
	if err != OK:
		push_warning("UDP %d 포트를 열 수 없어요 (%d)" % [cfg["port"], err])

	ghost_img = Image.create_empty(MW, MH, false, Image.FORMAT_L8)
	ghost_tex = ImageTexture.create_from_image(ghost_img)
	ghost = MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(MW * CELL, MH * CELL)
	ghost.mesh = qm
	ghost_mat = ShaderMaterial.new()
	ghost_mat.shader = preload("res://ghost.gdshader")
	ghost_mat.set_shader_parameter("mask_tex", ghost_tex)
	ghost.material_override = ghost_mat
	ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ghost)
	_place_ghost()

	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Malgun Gothic", "맑은 고딕", "Apple SD Gothic Neo", "Noto Sans CJK KR", "Noto Sans KR", "sans-serif"])
	font.font_weight = 700
	count_label = Label3D.new()
	count_label.font = font
	count_label.font_size = 220
	count_label.outline_size = 60
	count_label.modulate = Color(1, 1, 1)
	count_label.outline_modulate = Color(0.35, 0.6, 0.95)
	count_label.pixel_size = 0.006
	count_label.alpha_cut = Label3D.ALPHA_CUT_DISCARD  # 깊이를 써야 배경 흐림(DOF)에 안 묻힘
	count_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	count_label.visible = false
	add_child(count_label)

	var layer := CanvasLayer.new()
	add_child(layer)
	hint = Label.new()
	hint.add_theme_font_override("font", font)
	hint.add_theme_font_size_override("font_size", 34)
	hint.add_theme_color_override("font_color", Color(1, 1, 1))
	hint.add_theme_color_override("font_outline_color", Color(0.3, 0.55, 0.9))
	hint.add_theme_constant_override("outline_size", 14)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	hint.offset_left = -700
	hint.offset_right = 700
	hint.offset_top = -90
	hint.offset_bottom = -40
	hint.visible = false
	layer.add_child(hint)
	dbg_rect = TextureRect.new()
	dbg_rect.texture = ghost_tex
	dbg_rect.position = Vector2(16, 16)
	dbg_rect.size = Vector2(MW * 2, MH * 2)
	dbg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	dbg_rect.visible = false
	layer.add_child(dbg_rect)
	dbg_label = Label.new()
	dbg_label.position = Vector2(16, 16 + MH * 2 + 6)
	dbg_label.add_theme_color_override("font_color", Color(0.1, 0.2, 0.4))
	dbg_label.visible = false
	layer.add_child(dbg_label)


func _load_cfg() -> void:
	var cf := ConfigFile.new()
	if cf.load(CFG_PATH) == OK:
		for k in cfg.keys():
			cfg[k] = cf.get_value("live", k, cfg[k])


func _save_cfg() -> void:
	var cf := ConfigFile.new()
	for k in cfg.keys():
		cf.set_value("live", k, cfg[k])
	cf.save(CFG_PATH)


func foot_y() -> float:
	return (float(cfg["stand_min"]) + float(cfg["stand_max"])) * 0.5 * MH


# 마스크 칸 좌표(왼쪽 위 0,0) → 월드 좌표. 서는 위치 띠 가운데가 땅(y=0)
func cell_to_world(p: Vector2) -> Vector3:
	return Vector3((p.x - MW * 0.5) * CELL, (foot_y() - p.y) * CELL, 0.0)


func _place_ghost() -> void:
	ghost.position = cell_to_world(Vector2(MW * 0.5, MH * 0.5)) + Vector3(0, 0, 0.3)


func is_live() -> bool:
	return Time.get_ticks_msec() / 1000.0 - last_packet < 2.0


func _process(delta: float) -> void:
	since += delta
	var raw := PackedByteArray()
	while udp.get_available_packet_count() > 0:
		var p := udp.get_packet()
		if p.size() == 5 + N and p[0] == 67 and p[1] == 77 and p[2] == 49:
			raw = p
	if not raw.is_empty():
		last_packet = Time.get_ticks_msec() / 1000.0
		packets += 1
		var mir: bool = cfg["mirror"]
		for y in MH:
			var row := y * MW
			for x in MW:
				var sx := MW - 1 - x if mir else x
				var i := row + x
				mask[i] = mask[i] * 0.45 + raw[5 + row + sx] / 255.0 * 0.55
		_analyze(since)
		since = 0.0
	var live := is_live()
	ghost.visible = live
	flash = maxf(0.0, flash - delta * 1.5)
	var prog := clampf(still / float(cfg["hold"]), 0.0, 1.0)
	ghost_mat.set_shader_parameter("glow", 0.7 + prog * 0.55 + flash * 1.5)
	var show_count := live and present and still > 0.15 and not need_move and cooldown <= 0.0
	count_label.visible = show_count
	if show_count:
		count_label.text = str(maxi(1, ceili(float(cfg["hold"]) - still)))
		count_label.position = cell_to_world(top) + Vector3(0, 1.0, 0.8)
		count_label.scale = Vector3.ONE * (1.0 + 0.12 * sin(still * TAU * 2.0))
	_update_hint(live)
	dbg_rect.visible = debug
	dbg_label.visible = debug
	if debug:
		dbg_label.text = "%s  패킷 %d  면적 %d  Δ %.3f  멈춤 %.1f/%.1f  띠 %.2f~%.2f%s%s" % [
			"LIVE" if live else "신호 없음", packets, area, ratio, still, cfg["hold"],
			cfg["stand_min"], cfg["stand_max"], "  (발 판정 끔)" if not cfg["stand_on"] else "", "  거울" if cfg["mirror"] else ""]


func _update_hint(live: bool) -> void:
	var t := ""
	if live:
		if present and (need_move or cooldown > 0.0):
			t = "구름이 하늘로 올라가요! 다른 포즈도 해볼까요?"
		elif present:
			t = "그대로 멈춰요! 구름이 만들어지고 있어요…" if still > 0.25 else "좋아요! 포즈를 잡고 잠깐 멈춰보세요"
		elif others:
			t = "벽 가까이, 발자국 자리에 서 주세요"
		else:
			t = "벽 앞에 서면 내 모양 구름이 생겨요!"
	hint.visible = t != ""
	hint.text = t


# 마스크 → 이진화 → 발 위치 판정 → 멈춤 감지
func _analyze(dt: float) -> void:
	var thr: float = cfg["mask_thr"]
	var raw_area := 0
	for i in N:
		var v := 1 if mask[i] > thr else 0
		bin[i] = v
		all_bin[i] = v
		raw_area += v
	idle_t = 0.0 if raw_area > N * 0.012 else idle_t + dt
	_foot_filter()
	area = 0
	var y0 := MH
	for i in N:
		if bin[i]:
			area += 1
			y0 = mini(y0, i / MW)
	# 빛 안개용 마스크: 인정된 사람은 밝게, 띠 밖 사람은 흐리게
	for i in N:
		var m := clampf(mask[i], 0.0, 1.0)
		ghost_bytes[i] = int(m * (255.0 if bin[i] or not all_bin[i] else 70.0))
	ghost_img.set_data(MW, MH, false, Image.FORMAT_L8, ghost_bytes)
	ghost_tex.update(ghost_img)

	present = area > N * 0.012
	cooldown = maxf(0.0, cooldown - dt)
	if not present:
		still = 0.0
		need_move = false
		ref = PackedByteArray()
		return
	var sx := 0.0
	var c := 0
	for y in range(y0, mini(MH, y0 + 3)):
		for x in MW:
			if bin[y * MW + x]:
				sx += x
				c += 1
	top = Vector2(sx / maxi(c, 1) + 0.5, y0)
	if ref.is_empty():
		ref = bin.duplicate()
		still = 0.0
	var diff := 0
	for i in N:
		diff += bin[i] ^ ref[i]
	ratio = float(diff) / area
	if ratio > float(cfg["move_thr"]):
		ref = bin.duplicate()
		still = 0.0
		need_move = false
	elif not need_move and cooldown <= 0.0:
		still += dt
		if still >= float(cfg["hold"]):
			_capture()


func _capture() -> void:
	still = 0.0
	need_move = true
	cooldown = 1.5
	flash = 1.0
	captured.emit(bin.duplicate())


# 사람 덩어리마다 발(가장 아래 줄)이 서는 위치 띠 안에 있는지 판정, 밖이면 지움
func _foot_filter() -> void:
	lab.fill(-1)
	others = false
	var ok_ids := []
	var min_c := int(N * 0.004)
	for i in N:
		if not bin[i] or lab[i] >= 0:
			continue
		var id := ok_ids.size()
		var h := 0
		var t := 0
		var by := -1
		q[t] = i
		t += 1
		lab[i] = id
		while h < t:
			var j := q[h]
			h += 1
			var x := j % MW
			var y := j / MW
			by = maxi(by, y)
			if x > 0 and bin[j - 1] and lab[j - 1] < 0:
				lab[j - 1] = id; q[t] = j - 1; t += 1
			if x < MW - 1 and bin[j + 1] and lab[j + 1] < 0:
				lab[j + 1] = id; q[t] = j + 1; t += 1
			if y > 0 and bin[j - MW] and lab[j - MW] < 0:
				lab[j - MW] = id; q[t] = j - MW; t += 1
			if y < MH - 1 and bin[j + MW] and lab[j + MW] < 0:
				lab[j + MW] = id; q[t] = j + MW; t += 1
		var fy := float(by + 1) / MH
		var ok: bool = not cfg["stand_on"] or (fy >= float(cfg["stand_min"]) and fy <= float(cfg["stand_max"]))
		ok_ids.append(ok)
		if t >= min_c and not ok:
			others = true
	for i in N:
		if bin[i] and not ok_ids[lab[i]]:
			bin[i] = 0


# P: 지금 서 있는 가장 큰 사람의 발 위치로 '서는 위치' 띠를 맞춤
func calibrate() -> void:
	lab.fill(-1)
	var best := 0
	var best_by := -1
	for i in N:
		if not all_bin[i] or lab[i] >= 0:
			continue
		var h := 0
		var t := 0
		var by := -1
		q[t] = i
		t += 1
		lab[i] = 0
		while h < t:
			var j := q[h]
			h += 1
			var x := j % MW
			by = maxi(by, j / MW)
			for nb: int in [j - 1, j + 1, j - MW, j + MW]:
				if nb < 0 or nb >= N or (nb == j - 1 and x == 0) or (nb == j + 1 and x == MW - 1):
					continue
				if all_bin[nb] and lab[nb] < 0:
					lab[nb] = 0; q[t] = nb; t += 1
		if t > best:
			best = t
			best_by = by
	if best_by < 0:
		return
	var fy := float(best_by + 1) / MH
	cfg["stand_min"] = clampf(fy - 0.08, 0.0, 1.0)
	cfg["stand_max"] = clampf(fy + 0.06, 0.0, 1.02)
	_save_cfg()
	_place_ghost()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.keycode:
		KEY_P:
			calibrate()
		KEY_D:
			debug = not debug
		KEY_M:
			cfg["mirror"] = not cfg["mirror"]
			_save_cfg()
		KEY_Z:
			cfg["stand_on"] = not cfg["stand_on"]
			_save_cfg()
		KEY_C:
			if present:
				_capture()
