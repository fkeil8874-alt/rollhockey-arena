extends SceneTree
# Welche Objekte kosten Draw-Calls und Dreiecke? Gruppiert nach Eltern-Knoten.
var main
var f := 0
var grp := {}
func _initialize():
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
func _tris(m: Mesh) -> int:
	var t := 0
	for s in m.get_surface_count():
		var a = m.surface_get_arrays(s)
		var idx = a[Mesh.ARRAY_INDEX]
		t += (idx.size() if idx != null and idx.size() > 0 else a[Mesh.ARRAY_VERTEX].size()) / 3
	return t
func _key(n: Node) -> String:
	var p = n.get_parent()
	var k = p.name if p else "?"
	if p and p.get_parent() and p.get_parent() != main: k = p.get_parent().name + "/" + k
	return k
func _walk(n: Node):
	if n is MeshInstance3D and n.mesh and n.is_visible_in_tree():
		var k = _key(n)
		if not grp.has(k): grp[k] = [0, 0, 0]
		grp[k][0] += 1; grp[k][1] += n.mesh.get_surface_count(); grp[k][2] += _tris(n.mesh)
	elif n is MultiMeshInstance3D and n.multimesh and n.is_visible_in_tree():
		var k = "MM:" + _key(n)
		if not grp.has(k): grp[k] = [0, 0, 0]
		var mm = n.multimesh
		grp[k][0] += 1; grp[k][1] += 1; grp[k][2] += _tris(mm.mesh) * mm.visible_instance_count if mm.visible_instance_count >= 0 else _tris(mm.mesh) * mm.instance_count
	for c in n.get_children(): _walk(c)
func _process(_dt):
	f += 1
	if f == 10: main.ui._start()
	if f == 200:
		print("low_quality=", main.low_quality)
		_walk(main)
		var ks = grp.keys(); ks.sort_custom(func(a, b): return grp[a][1] > grp[b][1])
		var T = [0, 0, 0]
		for k in ks:
			T[0] += grp[k][0]; T[1] += grp[k][1]; T[2] += grp[k][2]
		print("GESAMT Objekte %d  Flächen(Draws) %d  Dreiecke %d" % T)
		for k in ks.slice(0, 30): print("%-40s obj %4d  draws %4d  tris %7d" % [k, grp[k][0], grp[k][1], grp[k][2]])
		return true
	return false
