extends SceneTree
func _initialize():
	var sc = load("res://models/rb/Sports_Male_02.glb").instantiate()
	root.add_child(sc)
	await process_frame
	var sk = sc.find_children("*", "Skeleton3D", true, false)[0]
	var M = sc.global_transform.affine_inverse() * sk.global_transform
	print("M ", M)
	for n in ["Bip01 Pelvis", "Bip01 Spine", "Bip01 Spine2", "Bip01 Head", "Bip01 L Clavicle", "Bip01 L Hand", "Bip01 L Foot", "Bip01 L Toe0", "Bip01 L Finger2", "Bip01 L Finger0", "Bip01 HeadNub", "Bip01 L Finger21", "Bip01 L Finger22"]:
		var i = sk.find_bone(n)
		print(n, " ", i, " parent ", sk.get_bone_name(sk.get_bone_parent(i)) if i >= 0 else "-", " model ", (M * sk.get_bone_global_rest(i)).origin if i >= 0 else "")
	for mi in sk.get_children():
		if mi is MeshInstance3D:
			print(mi.name, " surf ", mi.mesh.get_surface_count(), " binds ", mi.skin.get_bind_count(), " n0 '", mi.skin.get_bind_name(0), "' b0 ", mi.skin.get_bind_bone(0))
			for s in mi.mesh.get_surface_count(): print("  mat ", mi.mesh.surface_get_material(s).resource_name if mi.mesh.surface_get_material(s) else null)
	var names = []
	for i in sk.get_bone_count(): names.append(sk.get_bone_name(i))
	print(names)
	quit()
