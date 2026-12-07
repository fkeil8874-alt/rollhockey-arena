extends SceneTree
# Grafik-Last im Handy-Renderer messen: FPS, Draw-Calls, Dreiecke, Objekte.
var main
var f := 0
var t0 := 0
var n := 0
var dc := 0.0
var pr := 0.0
var ob := 0.0
func _initialize():
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
func _process(_dt):
	f += 1
	if f == 10: main.ui._start(); main.sim.ai_all = true
	if f == 240: t0 = Time.get_ticks_msec()
	if f > 240:
		var rs = RenderingServer
		dc += rs.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		pr += rs.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		ob += rs.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)
		n += 1
	if f == 600:
		root.get_viewport().get_texture().get_image().save_png(OS.get_environment("HOME") + "/Documents/RollhockeyArena/_to_delete/shots/gpu_low.png")
	if f == 840:
		var s = (Time.get_ticks_msec() - t0) / 1000.0
		print("Renderer: ", RenderingServer.get_current_rendering_method(), "  low_quality=", main.low_quality)
		print("FPS ungebremst: %.0f" % (n / s))
		print("Draw-Calls: %.0f  Dreiecke: %.0f  Objekte: %.0f" % [dc / n, pr / n, ob / n])
		return true
	return false
