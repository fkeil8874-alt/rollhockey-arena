extends SceneTree
func _initialize():
	var sc = load("res://models/player.glb").instantiate()
	root.add_child(sc)
	var sk = sc.find_children("*", "Skeleton3D", true, false)[0]
	for s in ["Left", "Right"]:
		var h = sk.find_bone(s + "Hand")
		var g = sk.get_bone_global_rest(h)
		var m = sk.get_bone_global_rest(sk.find_bone(s + "HandMiddle1")).origin
		var t = sk.get_bone_global_rest(sk.find_bone(s + "HandThumb1")).origin
		print(s, " hand ", g.origin, " mid ", m, " thumb ", t, " basis ", g.basis)
	var names = []
	for i in sk.get_bone_count():
		if "LeftHand" in sk.get_bone_name(i): names.append(sk.get_bone_name(i))
	print(names)
	quit()
