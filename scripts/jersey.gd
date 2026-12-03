extends RefCounted
## Baut ein eng anliegendes Rollhockey-Trikot (Rumpf + lange Ärmel) als eigenes, am Skelett hängendes Mesh.
## Ersetzt das Sakko-Oberteil des Avatars. Wird einmal erzeugt und für alle Spieler geteilt.

static var cache := {}

static func build(sk: Skeleton3D) -> Array:
	if cache.has("m"): return [cache.m, cache.s]
	var st := SurfaceTool.new()
	st.set_skin_weight_count(SurfaceTool.SKIN_4_WEIGHTS)
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var skin := Skin.new()
	var bind := {}
	var bi = func(n: String) -> int:
		if not bind.has(n):
			var i = sk.find_bone(n)
			bind[n] = skin.get_bind_count()
			skin.add_named_bind(n, sk.get_bone_global_rest(i).affine_inverse())
		return bind[n]
	var P = func(n: String) -> Vector3: return sk.get_bone_global_rest(sk.find_bone(n)).origin
	var SEG := 18
	var rings := []    # je Ring: [Mittelpunkt, Achse-quer (x), Achse-tief (z), a, b, {bone: w}, exp]
	# ---- Rumpf ----
	var hips = P.call("Hips"); var sp = P.call("Spine"); var sp1 = P.call("Spine1"); var sp2 = P.call("Spine2"); var nk = P.call("Neck")
	var X := Vector3(1, 0, 0); var Z := Vector3(0, 0, 1)
	rings.append([hips + Vector3(0, -0.04, 0.005), X, Z, 0.168, 0.118, {"Hips": 1.0}, 0.75])
	rings.append([sp + Vector3(0, 0, 0.012), X, Z, 0.158, 0.112, {"Spine": 1.0}, 0.75])
	rings.append([sp1 + Vector3(0, 0, 0.018), X, Z, 0.165, 0.12, {"Spine1": 1.0}, 0.72])
	rings.append([sp2 + Vector3(0, 0, 0.015), X, Z, 0.182, 0.126, {"Spine2": 1.0}, 0.7])
	rings.append([sp2.lerp(nk, 0.62) + Vector3(0, 0, 0.0), X, Z, 0.195, 0.112, {"Spine2": 1.0}, 0.6])
	rings.append([sp2.lerp(nk, 0.92) + Vector3(0, 0, -0.004), X, Z, 0.15, 0.088, {"Spine2": 0.8, "Neck": 0.2}, 0.8])
	rings.append([nk + Vector3(0, 0.012, 0.012), X, Z, 0.064, 0.062, {"Neck": 0.6, "Spine2": 0.4}, 1.0])
	_tube(st, rings, SEG, bi, 0.0, 0.5)
	# ---- Ärmel ----
	for side in ["Left", "Right"]:
		var sh = P.call(side + "Arm"); var el = P.call(side + "ForeArm"); var wr = P.call(side + "Hand")
		var cl = P.call(side + "Shoulder")
		var d1 = (el - sh).normalized(); var d2 = (wr - el).normalized()
		var r := []
		var f = func(p: Vector3, d: Vector3, rad: float, w: Dictionary) -> Array:
			var u = d.cross(Vector3(0, 0, 1)).normalized()
			var v = u.cross(d).normalized()
			return [p, u, v, rad, rad * 0.95, w, 1.0]
		r.append(f.call(cl.lerp(sh, 0.55) - d1 * 0.01 + Vector3(0, -0.01, 0), d1, 0.072, {side + "Shoulder": 0.6, side + "Arm": 0.4}))
		r.append(f.call(sh, d1, 0.07, {side + "Arm": 0.75, side + "Shoulder": 0.25}))
		r.append(f.call(sh.lerp(el, 0.5), d1, 0.06, {side + "Arm": 1.0}))
		r.append(f.call(el, (d1 + d2).normalized(), 0.052, {side + "Arm": 0.5, side + "ForeArm": 0.5}))
		r.append(f.call(el.lerp(wr, 0.55), d2, 0.047, {side + "ForeArm": 1.0}))
		r.append(f.call(wr - d2 * 0.035, d2, 0.041, {side + "ForeArm": 0.75, side + "Hand": 0.25}))
		_tube(st, r, 14, bi, 0.5, 1.0)
	st.generate_normals()
	var mesh = st.commit()
	cache.m = mesh; cache.s = skin
	return [mesh, skin]

## Röhre aus Ringen (abgerundetes Rechteck-Profil), mit Skelett-Gewichten je Ring
static func _tube(st: SurfaceTool, rings: Array, seg: int, bi: Callable, u0: float, u1: float) -> void:
	var base := 0
	# SurfaceTool ohne Index: Dreiecke direkt
	var verts := []
	for k in rings.size():
		var R = rings[k]
		var row := []
		for i in seg + 1:
			var t := TAU * i / seg
			var c := cos(t); var s := sin(t)
			var e: float = R[6]
			var x = sign(c) * pow(abs(c), e) * R[3]
			var z = sign(s) * pow(abs(s), e) * R[4]
			var p: Vector3 = R[0] + R[1] * x + R[2] * z
			row.append([p, Vector2(lerpf(u0, u1, float(i) / seg), float(k) / (rings.size() - 1)), R[5]])
		verts.append(row)
	for k in rings.size() - 1:
		for i in seg:
			var a = verts[k][i]; var b = verts[k][i + 1]; var c2 = verts[k + 1][i]; var d = verts[k + 1][i + 1]
			for v in [a, c2, b, b, c2, d]:
				_vtx(st, v, bi)

static func _vtx(st: SurfaceTool, v: Array, bi: Callable) -> void:
	var w: Dictionary = v[2]
	var bones := PackedInt32Array(); var ws := PackedFloat32Array()
	for n in w:
		bones.append(bi.call(n)); ws.append(w[n])
	while bones.size() < 4: bones.append(0); ws.append(0.0)
	st.set_bones(bones); st.set_weights(ws)
	st.set_uv(v[1])
	st.add_vertex(v[0])
