extends SceneTree
func _initialize():
	var sc = load("res://models/player.glb").instantiate()
	root.add_child(sc)
	_walk(sc, 0)
	var sk = sc.find_children("*", "Skeleton3D", true, false)[0]
	print("skel global scale ", sk.global_transform.basis.get_scale(), " bones ", sk.get_bone_count())
	for n in ["Hips","Spine","LeftUpLeg","LeftLeg","LeftFoot","LeftArm","LeftHand","Head"]:
		var i = sk.find_bone(n)
		print(n, " idx ", i, " rest ", sk.get_bone_rest(i).origin, " glob ", (sk.global_transform * sk.get_bone_global_pose(i)).origin)
	quit()
func _walk(n, d):
	var s = "  ".repeat(d) + n.name + " (" + n.get_class() + ")"
	if n is MeshInstance3D:
		s += " mesh mats: "
		for i in n.mesh.get_surface_count(): s += str(n.mesh.surface_get_material(i).resource_name) + " "
		s += " blend " + str(n.mesh.get_blend_shape_count())
	if n is Node3D and d < 3: s += " xf " + str(n.transform.basis.get_scale()) + " rot " + str(n.rotation_degrees)
	if not (n is BoneAttachment3D): print(s)
	if n is Skeleton3D:
		for c in n.get_children(): _walk(c, d + 1)
		return
	for c in n.get_children(): _walk(c, d + 1)
