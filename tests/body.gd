extends SceneTree
func _initialize():
	var sc = load("res://models/player.glb").instantiate()
	root.add_child(sc)
	var sk = sc.find_children("*", "Skeleton3D", true, false)[0]
	for mi in sk.get_children():
		if not (mi is MeshInstance3D): continue
		var m = mi.mesh
		var a = m.surface_get_arrays(0)
		var v = a[Mesh.ARRAY_VERTEX]; var b = a[Mesh.ARRAY_BONES]; var w = a[Mesh.ARRAY_WEIGHTS]
		var per = b.size() / v.size()
		var cnt = {}
		for i in v.size():
			var best = 0; var bw = 0.0
			for k in per:
				if w[i*per+k] > bw: bw = w[i*per+k]; best = b[i*per+k]
			var nm = mi.skin.get_bind_name(best) if mi.skin.get_bind_name(best) != "" else sk.get_bone_name(mi.skin.get_bind_bone(best))
			cnt[nm] = cnt.get(nm, 0) + 1
		print(mi.name, " verts ", v.size(), " surfaces ", m.get_surface_count(), " blend ", m.get_blend_shape_count(), " per ", per)
		var keys = cnt.keys(); keys.sort_custom(func(x, y): return cnt[x] > cnt[y])
		print("   ", keys.slice(0, 14).map(func(k): return k + ":" + str(cnt[k])))
	quit()
