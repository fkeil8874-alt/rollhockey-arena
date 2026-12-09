extends SceneTree
# misst die Rechenzeit der Schlägerlagen-Suche (_stick_comfort) aller Spieler: RH_PERF=1 setzen
var main
var f := 0
func _initialize():
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
func _process(_dt):
	f += 1
	if f == 10: main.ui._start(); main.sim.ai_all = true
	if f == 50: Engine.set_meta("sc_us", 0); Engine.set_meta("sc_n", 0)
	if f == 650:
		var us = Engine.get_meta("sc_us", 0); var n = max(1, Engine.get_meta("sc_n", 1))
		print("PERF Aufrufe=%d  je Aufruf %.1f us  je Bild %.2f ms" % [n, float(us) / n, float(us) / 600.0 / 1000.0])
	return f > 650
