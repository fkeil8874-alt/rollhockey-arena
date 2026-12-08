extends SceneTree
# Durchgehende Spielszene KI gegen KI aufnehmen (30 Bilder/s). Kamera: game = normale Spielkamera,
# near = TV-nahe Kamera 7 m seitlich, folgt dem Ball. Aufruf: -- <ordner> <game|near> <start_s> <dauer_s>
var main
var f := 0
var out := "/tmp"
var mode := "game"
var t0 := 20.0
var dur := 8.0
var cx := 0.0
var cy := 0.0
class Cam extends Node:
	var tree
	func _process(_dt): tree._cam()
func _cam() -> void:
	if mode != "near": return
	var s = main.sim; var c: Camera3D = main.cam
	cx += (s.ball.x - cx) * 0.08; cy += (s.ball.y - cy) * 0.08
	c.position = Vector3(cx, 4.2, min(cy + 7.5, s.H + 1.5)); c.look_at(Vector3(cx, 0.6, cy)); c.fov = 45
func _initialize():
	var a = OS.get_cmdline_user_args()
	out = a[0]; mode = a[1]; t0 = float(a[2]); dur = float(a[3])
	seed(99)
	main = load("res://main.tscn").instantiate(); root.add_child(main)
	var cn = Cam.new(); cn.tree = self; cn.process_priority = 1000; root.add_child(cn)
func _process(_dt):
	f += 1
	var s = main.sim
	if f == 5: main.ui._start(); s.ai_all = true; cx = s.ball.x; cy = s.ball.y
	var st = int(t0 * 30); var en = st + int(dur * 30)
	RenderingServer.render_loop_enabled = f >= st - 2 or f < 6
	if f < st: return false
	main.ui.visible = false; main.touch.visible = false
	root.get_viewport().get_texture().get_image().save_jpg("%s/f%04d.jpg" % [out, f - st], 0.9)
	return f >= en
