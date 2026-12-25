# 실루엣 마스크 생성(데모 손님), 부호 거리장, 머리 위치, 얼굴 텍스처
extends RefCounted

const POSES := {
	"manse": {"la": 2.65, "lf": 0.0, "ra": 2.65, "rf": 0.0, "ll": 0.12, "rl": 0.12},
	"tpose": {"la": 1.57, "lf": 0.0, "ra": 1.57, "rf": 0.0, "ll": 0.08, "rl": 0.08},
	"heart": {"la": 2.6, "lf": 1.9, "ra": 2.6, "rf": 1.9, "ll": 0.08, "rl": 0.08},
	"wave": {"la": 0.2, "lf": 0.0, "ra": 2.5, "rf": 0.5, "ll": 0.08, "rl": 0.08},
	"star": {"la": 2.2, "lf": 0.0, "ra": 2.2, "rf": 0.0, "ll": 0.4, "rl": 0.4},
	"flex": {"la": 1.45, "lf": 1.7, "ra": 1.45, "rf": 1.7, "ll": 0.16, "rl": 0.16},
	"hips": {"la": 0.9, "lf": -1.9, "ra": 0.9, "rf": -1.9, "ll": 0.12, "rl": 0.12},
	"dance": {"la": 2.6, "lf": 0.3, "ra": 0.9, "rf": -1.9, "ll": 0.38, "rl": -0.05},
}
const STYLES := ["plain", "skirt", "pony", "cap", "bun", "pig"]
const MAX_LOBES := 80


static func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	var t := 0.0
	if l2 > 0.0:
		t = clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	return p.distance_to(a + ab * t)


# 도형 = [a, b, 반지름] 캡슐 (a == b 이면 원)
static func person_shapes(cx: float, foot: float, h: float, p: Dictionary, style: String) -> Array:
	var s := []
	var hr := h * 0.095
	var head := Vector2(cx, foot - h + hr)
	var sh_y := head.y + hr + h * 0.035
	var hip_y := foot - h * 0.47
	s.append([head, head, hr])
	match style:
		"pony":
			s.append([head + Vector2(hr * 0.95, 0.0), head + Vector2(hr * 1.1, hr * 0.6), hr * 0.38])
		"bun":
			s.append([head - Vector2(0, hr * 1.05), head - Vector2(0, hr * 1.05), hr * 0.45])
		"pig":
			s.append([head + Vector2(-hr * 1.15, hr * 0.1), head + Vector2(-hr * 1.15, hr * 0.1), hr * 0.42])
			s.append([head + Vector2(hr * 1.15, hr * 0.1), head + Vector2(hr * 1.15, hr * 0.1), hr * 0.42])
		"cap":
			s.append([head + Vector2(0, -hr * 0.6), head + Vector2(hr * 1.5, -hr * 0.6), hr * 0.17])
	s.append([head, Vector2(cx, sh_y + h * 0.02), h * 0.05])
	s.append([Vector2(cx, sh_y + h * 0.08), Vector2(cx, hip_y), h * 0.12])
	s.append([Vector2(cx - h * 0.06, sh_y + h * 0.03), Vector2(cx + h * 0.06, sh_y + h * 0.03), h * 0.045])
	if style == "skirt":
		s.append([Vector2(cx - h * 0.1, hip_y + h * 0.06), Vector2(cx + h * 0.1, hip_y + h * 0.06), h * 0.07])
	for side: float in [-1.0, 1.0]:
		var la: float = p["ll"] if side < 0 else p["rl"]
		var hip := Vector2(cx + side * h * 0.05, hip_y)
		s.append([hip, hip + Vector2(side * sin(la), cos(la)) * h * 0.45, h * 0.06])
		var a1: float = p["la"] if side < 0 else p["ra"]
		var a2: float = a1 + (p["lf"] if side < 0 else p["rf"])
		var sp := Vector2(cx + side * h * 0.1, sh_y + h * 0.02)
		var ep := sp + Vector2(side * sin(a1), cos(a1)) * h * 0.16
		var hp := ep + Vector2(side * sin(a2), cos(a2)) * h * 0.155
		s.append([sp, ep, h * 0.042])
		s.append([ep, hp, h * 0.042])
		s.append([hp, hp, h * 0.05])
	return s


static func blob_shapes(w: int, h: int) -> Array:
	var s := []
	var base_y := h * 0.72
	s.append([Vector2(w * 0.2, base_y), Vector2(w * 0.8, base_y), h * 0.16])
	var n := randi_range(3, 5)
	for i in n:
		var f := float(i) / float(n - 1)
		var r := h * randf_range(0.2, 0.3) * (1.0 - absf(f - 0.5) * 0.6)
		var c := Vector2(w * (0.22 + 0.56 * f) + randf_range(-2, 2), base_y - r * 0.6)
		s.append([c, c, r])
	return s


static func rasterize(shapes: Array, w: int, h: int) -> PackedByteArray:
	var m := PackedByteArray()
	m.resize(w * h)
	for y in h:
		for x in w:
			var p := Vector2(x + 0.5, y + 0.5)
			for sh in shapes:
				if _seg_dist(p, sh[0], sh[1]) <= sh[2]:
					m[y * w + x] = 1
					break
	return m


static func _chamfer(region: PackedByteArray, w: int, h: int, border: float) -> PackedFloat32Array:
	var big := 1e6
	var d := PackedFloat32Array()
	d.resize(w * h)
	for i in w * h:
		d[i] = big if region[i] else 0.0
	for y in h:
		for x in w:
			var i := y * w + x
			if d[i] == 0.0:
				continue
			var v := d[i]
			v = minf(v, (d[i - 1] if x > 0 else border) + 1.0)
			v = minf(v, (d[i - w] if y > 0 else border) + 1.0)
			v = minf(v, (d[i - w - 1] if x > 0 and y > 0 else border) + 1.414)
			v = minf(v, (d[i - w + 1] if x < w - 1 and y > 0 else border) + 1.414)
			d[i] = v
	for y in range(h - 1, -1, -1):
		for x in range(w - 1, -1, -1):
			var i := y * w + x
			if d[i] == 0.0:
				continue
			var v := d[i]
			v = minf(v, (d[i + 1] if x < w - 1 else border) + 1.0)
			v = minf(v, (d[i + w] if y < h - 1 else border) + 1.0)
			v = minf(v, (d[i + w + 1] if x < w - 1 and y < h - 1 else border) + 1.414)
			v = minf(v, (d[i + w - 1] if x > 0 and y < h - 1 else border) + 1.414)
			d[i] = v
	return d


# 마스크 → {tex: 부호 거리 텍스처, w, h, maxd, faces: [{pos, r}]}
static func build(mask: PackedByteArray, w: int, h: int, pad: int = 6) -> Dictionary:
	var x0 := w
	var y0 := h
	var x1 := -1
	var y1 := -1
	for y in h:
		for x in w:
			if mask[y * w + x]:
				x0 = mini(x0, x); x1 = maxi(x1, x); y0 = mini(y0, y); y1 = maxi(y1, y)
	if x1 < 0:
		return {}
	var cw := x1 - x0 + 1 + pad * 2
	var ch := y1 - y0 + 1 + pad * 2
	var n := cw * ch
	var B := PackedByteArray()
	B.resize(n)
	var NB := PackedByteArray()
	NB.resize(n)
	for y in ch:
		for x in cw:
			var sx := x + x0 - pad
			var sy := y + y0 - pad
			var v := 0
			if sx >= 0 and sy >= 0 and sx < w and sy < h and mask[sy * w + sx]:
				v = 1
			B[y * cw + x] = v
			NB[y * cw + x] = 1 - v
	var din := _chamfer(B, cw, ch, 0.0)
	var dout := _chamfer(NB, cw, ch, 1e6)
	var img := Image.create_empty(cw, ch, false, Image.FORMAT_RF)
	var maxd := 0.0
	for y in ch:
		for x in cw:
			var i := y * cw + x
			var sd: float = (din[i] - 0.5) if B[i] else -(dout[i] - 0.5)
			maxd = maxf(maxd, sd)
			img.set_pixel(x, y, Color(sd, 0, 0, 1))

	# 사람 덩어리별 머리 찾기: 몸통 → 중심선 따라 위로 → 머리 꼭대기 근처 가장 통통한 곳
	var lab := PackedInt32Array()
	lab.resize(n)
	lab.fill(-1)
	var comps := []
	for i in n:
		if B[i] == 0 or lab[i] >= 0:
			continue
		var id := comps.size()
		var cells := PackedInt32Array()
		var q := [i]
		var qi := 0
		lab[i] = id
		while qi < q.size():
			var j: int = q[qi]
			qi += 1
			cells.append(j)
			for nb: int in [j - 1, j + 1, j - cw, j + cw]:
				if nb >= 0 and nb < n and B[nb] and lab[nb] < 0:
					lab[nb] = id
					q.append(nb)
		comps.append(cells)
	var biggest := 0
	for c: PackedInt32Array in comps:
		biggest = maxi(biggest, c.size())
	var faces := []
	for ci in comps.size():
		var cells: PackedInt32Array = comps[ci]
		if cells.size() < biggest * 0.25:
			continue
		var cy0 := ch
		var cy1 := 0
		for j: int in cells:
			cy0 = mini(cy0, j / cw); cy1 = maxi(cy1, j / cw)
		var lim := cy0 + (cy1 - cy0) * 0.6
		var best := -1.0
		var bj := cells[0]
		for j: int in cells:
			if j / cw <= lim and din[j] > best:
				best = din[j]; bj = j
		var hcell := cy1 - cy0 + 1
		var hx := bj % cw
		var hy := bj / cw
		while hy > 0 and lab[(hy - 1) * cw + hx] == ci:
			hy -= 1
			var l := hx
			var r := hx
			while l > 0 and lab[hy * cw + l - 1] == ci:
				l -= 1
			while r < cw - 1 and lab[hy * cw + r + 1] == ci:
				r += 1
			if r - l < hcell * 0.3:
				hx = (l + r) / 2
		var band := maxf(3.0, hcell * 0.1)
		var hb := -1.0
		var hj := -1
		for j: int in cells:
			var x := j % cw
			var y := j / cw
			if y >= hy and y <= hy + hcell * 0.2 and absf(x - hx) <= band and din[j] > hb:
				hb = din[j]; hj = j
		if hj >= 0 and hb >= 1.5:
			bj = hj; best = hb
		faces.append({"pos": Vector2(bj % cw, bj / cw), "r": maxf(2.0, best)})
	# 실루엣을 큰 공(로브)으로 채우기: 가장 통통한 곳부터 공을 놓고, 덮인 곳은 건너뜀
	var cand := []
	for i in n:
		if B[i] and din[i] >= 1.2:
			cand.append(i)
	cand.sort_custom(func(a, b): return din[a] > din[b])
	var covered := PackedByteArray()
	covered.resize(n)
	var lobes: Array[Vector4] = []
	var rmax := 0.0
	for i: int in cand:
		if covered[i]:
			continue
		if lobes.size() >= MAX_LOBES - 4:
			break
		var x := i % cw
		var y := i / cw
		var r: float = din[i] * 1.2 + 0.6
		rmax = maxf(rmax, r)
		lobes.append(Vector4(x + 0.5 - cw * 0.5, ch * 0.5 - (y + 0.5), randf_range(-0.12, 0.12) * r, r))
		var cr := r * 1.05
		var ri := int(ceil(cr))
		for yy in range(maxi(0, y - ri), mini(ch, y + ri + 1)):
			for xx in range(maxi(0, x - ri), mini(cw, x + ri + 1)):
				if Vector2(xx - x, yy - y).length() <= cr:
					covered[yy * cw + xx] = 1
	# 몸통 앞쪽에 몽글한 혹 몇 개 (입체감)
	var extra: Array[Vector4] = []
	for L in lobes:
		if L.w >= rmax * 0.7 and extra.size() < 3:
			extra.append(Vector4(L.x + randf_range(-0.3, 0.3) * L.w, L.y - randf_range(0.0, 0.35) * L.w, L.z + L.w * 0.45, L.w * 0.6))
	lobes.append_array(extra)
	# 얼굴: 머리 위치에서 가장 가까운 로브 앞면
	var face_lobes := []
	for f: Dictionary in faces:
		var fp: Vector2 = f["pos"]
		var hp := Vector2(fp.x + 0.5 - cw * 0.5, ch * 0.5 - (fp.y + 0.5))
		var best_i := 0
		var best_d := 1e9
		for li in lobes.size():
			var d := Vector2(lobes[li].x, lobes[li].y).distance_to(hp)
			if d < best_d:
				best_d = d
				best_i = li
		face_lobes.append(lobes[best_i])
	return {"tex": ImageTexture.create_from_image(img), "w": cw, "h": ch, "maxd": maxd, "faces": faces, "lobes": lobes, "face_lobes": face_lobes, "ox": x0 - pad, "oy": y0 - pad}


# 배경용 동글동글 구름 (월드 단위)
static func blob_lobes() -> Array[Vector4]:
	var L: Array[Vector4] = []
	L.append(Vector4(0, 0.15, 0, 1.0))
	for sd: float in [-1.0, 1.0]:
		L.append(Vector4(sd * randf_range(0.8, 1.0), -0.1, randf_range(-0.1, 0.1), randf_range(0.68, 0.8)))
		L.append(Vector4(sd * randf_range(1.5, 1.75), -0.3, randf_range(-0.1, 0.1), randf_range(0.48, 0.58)))
	L.append(Vector4(randf_range(-0.5, 0.3), -0.35, 0.5, randf_range(0.55, 0.68)))
	L.append(Vector4(randf_range(0.3, 0.6), 0.55, -0.1, randf_range(0.6, 0.72)))
	return L


# ---------- 얼굴 텍스처 ----------
static func _over(dst: Color, src: Color) -> Color:
	var a := src.a + dst.a * (1.0 - src.a)
	if a <= 0.0:
		return dst
	var r := (src.r * src.a + dst.r * dst.a * (1.0 - src.a)) / a
	var g := (src.g * src.a + dst.g * dst.a * (1.0 - src.a)) / a
	var b := (src.b * src.a + dst.b * dst.a * (1.0 - src.a)) / a
	return Color(r, g, b, a)


static func _arc_dist(p: Vector2, c: Vector2, rad: float, a0: float, a1: float) -> float:
	var v := p - c
	var ang := atan2(v.y, v.x)
	if ang < 0.0:
		ang += TAU
	if ang >= a0 and ang <= a1:
		return absf(v.length() - rad)
	var e0 := c + Vector2(cos(a0), sin(a0)) * rad
	var e1 := c + Vector2(cos(a1), sin(a1)) * rad
	return minf(p.distance_to(e0), p.distance_to(e1))


static func make_face(closed: bool, mouth: int) -> ImageTexture:
	# 반짝이는 까만 눈 + 분홍 볼 + ω 입
	var S := 128
	var img := Image.create_empty(S, S, false, Image.FORMAT_RGBA8)
	var r := 55.0
	var c := Vector2(S * 0.5, S * 0.5)
	var ink := Color("1f1b26")
	var th := r * 0.07 * 0.5
	for y in S:
		for x in S:
			var p := Vector2(x + 0.5, y + 0.5) - c
			var col := Color(ink, 0.0)
			for sd: float in [-1.0, 1.0]:
				var q := (p - Vector2(sd * r * 0.64, r * 0.2)) / Vector2(r * 0.18, r * 0.115)
				col = _over(col, Color(1.0, 0.6, 0.62, clampf((1.0 - q.length()) * r * 0.1, 0.0, 1.0) * 0.6))
			for sd: float in [-1.0, 1.0]:
				var e := Vector2(sd * r * 0.37, -r * 0.03)
				if closed:
					var d := _arc_dist(p, e + Vector2(0, r * 0.05), r * 0.11, PI * 1.15, PI * 1.85)
					col = _over(col, Color(ink, clampf(th + 0.5 - d, 0.0, 1.0)))
				else:
					col = _over(col, Color(ink, clampf(r * 0.12 - p.distance_to(e) + 0.5, 0.0, 1.0)))
					col = _over(col, Color(1, 1, 1, clampf(r * 0.04 - p.distance_to(e + Vector2(r * 0.04, -r * 0.045)) + 0.5, 0.0, 1.0)))
			var md := 0.0
			if mouth == 1:
				md = _arc_dist(p, Vector2(0, r * 0.12), r * 0.13, PI * 0.15, PI * 0.85) - th
			else:
				md = minf(_arc_dist(p, Vector2(-r * 0.075, r * 0.15), r * 0.075, 0.0, PI),
					_arc_dist(p, Vector2(r * 0.075, r * 0.15), r * 0.075, 0.0, PI)) - th
			col = _over(col, Color(ink, clampf(0.5 - md, 0.0, 1.0)))
			img.set_pixel(x, y, col)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
