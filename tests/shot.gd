extends SceneTree
# Fotografiert Spieler im Moment des Schusses (Durchschwung) von schräg vorn: <ordner>/shot0..3.png
var main
var t := 0.0
var out_dir := "/tmp"
var n := 0
var wait := -1
var cur = null
var cool := 0.0

func _initialize():
	var a = OS.get_cmdline_user_args()
	if a.size() > 0: out_dir = a[0]
	main = load("res://main.tscn").instantiate()
	root.add_child(main)

func _process(dt):
	t += dt
	if t > 0.3 and main.sim.state == "menu":
		main.ui._start(); main.sim.ai_all = true
		return false
	if wait > 0:
		wait -= 1; _aim(); return false
	if wait == 0:
		root.get_viewport().get_texture().get_image().save_png("%s/shot%d.png" % [out_dir, n])
		print("shot ", n)
		n += 1; wait = -1; main.set_process(true); cool = t + 1.0
		return n >= 4
	if t < cool or t < 3.0: return false
	for p in main.models:
		var m = main.models[p]
		if not p.is_goalie and m.swing > 0.55 and m.swing < 0.8:
			cur = p; main.set_process(false); wait = 2; _aim(); break
	if t > 200: return true
	return false

func _aim() -> void:
	var m = main.models[cur]
	var c: Camera3D = main.cam
	var dir = (m.F * 0.8 + m.R * 0.6).normalized()
	c.position = Vector3(cur.x, 1.1, cur.y) + dir * 3.4
	c.look_at(Vector3(cur.x, 0.75, cur.y))
