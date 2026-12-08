extends SceneTree
# KI gegen KI, nimmt nur die Momente um Schüsse auf (30 Bilder/s). Kamera: tv = normale Spielkamera,
# gk = nah am verteidigenden Torwart (schräg vorn). Aufruf: Godot --path . --fixed-fps 30 -s tests/watch.gd -- <ordner> <tv|gk> <max_schuesse>
var main
var f := 0
var out := "/tmp"
var cam_mode := "tv"
var maxn := 6
var win_end := -1
var win_start := -1
var shots_seen := 0
var n := 0
var gx := 0.0
var gdir := 1.0

class Cam extends Node:
	var tree
	func _process(_dt): tree._cam()

func _cam() -> void:
	if cam_mode != "gk" or win_end < 0: return
	var s = main.sim; var c: Camera3D = main.cam
	c.position = Vector3(gx + gdir * 4.2, 1.3, s.H / 2 + 2.6); c.look_at(Vector3(gx + gdir * 0.6, 0.45, s.H / 2)); c.fov = 38

func _initialize():
	var a = OS.get_cmdline_user_args()
	out = a[0]; cam_mode = a[1]; maxn = int(a[2])
	seed(4711)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	var cn = Cam.new(); cn.tree = self; cn.process_priority = 1000; root.add_child(cn)

func _process(_dt):
	f += 1
	var s = main.sim
	if f == 5: main.ui._start(); s.ai_all = true
	if f < 30: RenderingServer.render_loop_enabled = f > 25; return false
	main.ui.visible = false; main.touch.visible = false
	var tot = s.shots[0] + s.shots[1]
	if tot > shots_seen and win_end < 0 and s.state == "play":
		shots_seen = tot
		var sh = s.ball.last_touch
		if sh != null:
			gx = s.opp_goal_x(sh.team); gdir = -s.team_dir(sh.team)
			win_start = f; win_end = f + 50; n += 1
	elif tot > shots_seen: shots_seen = tot
	var rec = win_end > 0 and f <= win_end
	RenderingServer.render_loop_enabled = rec or (win_end > 0 and f == win_end + 1)
	if rec and f > win_start + 1:
		root.get_viewport().get_texture().get_image().save_jpg("%s/s%02d_%03d.jpg" % [out, n, f - win_start], 0.9)
	if win_end > 0 and f > win_end:
		win_end = -1
		if n >= maxn: return true
	if f > 30 * 60 * 6: return true
	return false
