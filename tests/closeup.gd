extends SceneTree
# Nahaufnahme der Figuren zur Kontrolle der Haltung
var main
var t := 0.0
var n := 0
func _initialize():
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
func _process(dt):
	t += dt
	if t > 0.3 and main.sim.state == "menu":
		main.ui._start(); main.sim.ai_all = true
	if t > 3.0 and main.sim.state != "menu":
		var b = main.sim.ball
		var o = b.owner if b.owner != null else main.sim.controlled
		main.set_process(false)
		main._render(dt)
		var c: Camera3D = main.cam
		var ang = n * 1.3
		c.position = Vector3(o.x + cos(ang) * 3.2, 1.6, o.y + sin(ang) * 3.2)
		c.look_at(Vector3(o.x, 0.8, o.y))
		main.sim.update(1.0 / 60.0); main._sync_models(); main._render(1.0/60.0)
		c.position = Vector3(o.x + cos(ang) * 3.2, 1.6, o.y + sin(ang) * 3.2)
		c.look_at(Vector3(o.x, 0.8, o.y))
		if int(t * 10) % 8 == 0 and n < 4:
			await process_frame
			root.get_viewport().get_texture().get_image().save_png("/tmp/c%d.png" % n); n += 1
			print("close ", n)
		if n >= 4: quit()
	return false
