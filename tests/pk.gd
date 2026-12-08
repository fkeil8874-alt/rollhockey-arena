extends SceneTree
# Strafstoß-Duell: Schütze (eigenes Team), Torwart (Gegner schießt), Frühstart des Torwarts, Penaltyschießen.
# Aufruf: Godot --path . -s tests/pk.gd -- <ordner>
var main
var f := 0
var dir := ""
var s
var log_res := []

func _initialize():
	var a = OS.get_cmdline_user_args(); dir = a[0] if a.size() > 0 else "/tmp"
	main = load("res://main.tscn").instantiate()
	root.add_child(main)

func _shot(name: String) -> void:
	root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, name])

func _opp_field():
	for p in s.players:
		if p.team == 1 and not p.is_goalie: return p

func _process(_dt):
	f += 1
	if f == 10: main.ui._start(); s = main.sim
	if f < 50: return false
	main.replay_wait = 0.0
	if s.pkd != null and f % 15 == 0:
		print("f=", f, " state=", s.state, " role=", s.pkd.role, " t=", snappedf(s.pkd.t, 0.01), " res=", s.pkd.res, " cell=", s.pkd.cell, " gk=", s.pkd.gk_cell)
	# --- A: eigener Strafstoß, Ziel oben rechts, Schuss halb geladen
	if f == 50: s.penalty(s.controlled, "Test", 5.4)
	if f == 75: _shot("a1_vor_pfiff")
	if f == 128: s.on_cell(8)
	if f == 132: _shot("a2_ziel")
	if f == 133: s.on_shoot_down("slap")
	if f == 146: _shot("a3_laden")
	if f == 148: s.on_shoot_up("slap")
	if f >= 150 and f <= 168 and f % 3 == 0: _shot("a4_flug_%d" % f)
	# --- B: Gegner schießt, man hält
	if f == 200: s.state = "play"; s.reset_positions(0)
	if f == 240: s.penalty(_opp_field(), "Test", 5.4)
	if f == 270: _shot("b1_tw_vor_pfiff")
	if f == 322: main.touch.move = Vector2(-1, 0)       # Ecke wählen (aus Torwartsicht links)
	if f == 330: _shot("b2_tw_auswahl")
	if f == 331: main.touch.move = Vector2.ZERO
	if f > 331 and f < 400 and s.pkd != null and s.pkd.fired and s.pkd.commit_t < 0: s.on_shoot_down("slap")
	if f >= 335 and f <= 380 and f % 5 == 0: _shot("b3_tw_%d" % f)
	# --- C: Torwart bewegt sich vor dem Pfiff -> Gelb + Wiederholung
	if f == 420: s.state = "play"; s.reset_positions(0)
	if f == 425: s.penalty(_opp_field(), "Test", 5.4)
	if f == 440: s.on_shoot_down("slap"); print("C: frueh -> pkd neu? ", s.pkd != null, " state=", s.state)
	if f == 446: _shot("c1_gelb")
	if f == 450: return true
	# --- D: Penaltyschießen
	if f == 520: s.state = "play"; s.start_shootout()
	if f == 520 + 90 + 80 + 30: _shot("d1_so_uhr")
	if f == 760: print("SO: ", s.so.goals, " taken ", s.so.taken)
	if f == 780: return true
	return false
