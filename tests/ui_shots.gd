extends SceneTree
# Screenshots aller Bildschirme: Menü, Spiel, Pause, Ende. Ordner = erstes Argument nach "--".
var main
var f := 0
var dir := ""
func _initialize():
	var a = OS.get_cmdline_user_args()
	dir = a[0] if a.size() > 0 and not a[0].begins_with("--") else "/tmp"
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
func _shot(n: String):
	root.get_viewport().get_texture().get_image().save_png(dir + "/" + n + ".png")
func _process(_dt):
	f += 1
	if f == 90: _shot("ui1_menu")
	if f == 95: main.ui._cycle_team(0, 2); main.ui._cycle_chip("mins")
	if f == 110: _shot("ui2_menu_andere")
	if f == 115: main.ui._start(); main.sim.ai_all = true
	if f == 420:
		main.ui.lower_third("TOR  ·  IGR REMSCHEID", "#9 H. Kulmer     REM 1 : 0 CRO", Color("#f97316"), 5.0)
	if f == 450: _shot("ui3_spiel")
	if f == 460: main.ui.toggle_pause()
	if f == 470: _shot("ui4_pause")
	if f == 475: main.ui.toggle_pause(); main.ui.show_end({"score": [3, 2], "shots": [10, 8], "period": 2})
	if f == 490: _shot("ui5_ende"); return true
	return false
