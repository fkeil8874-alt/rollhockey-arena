extends SceneTree
func _initialize():
	var sc = load("res://models/rb/Sports_Male_04.glb").instantiate()
	root.add_child(sc)
	await process_frame
	var sk = sc.find_children("*", "Skeleton3D", true, false)[0]
	var mi = sk.get_children().filter(func(c): return c is MeshInstance3D)[0]
	print("mi xf ", sc.global_transform.affine_inverse() * mi.global_transform)
	var v = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var mn = Vector3(1e9,1e9,1e9); var mx = -mn
	for x in v: mn = mn.min(x); mx = mx.max(x)
	print("aabb ", mn, mx)
	quit()
