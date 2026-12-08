extends SceneTree
# Balance des Strafstoß-Duells (ohne Grafik): Trefferquoten als Schütze und als Torwart mit verschiedenen Strategien.
const N := 120
var s

func _field(t):
	for p in s.players:
		if p.team == t and not p.is_goalie: return p

func _run(shooter_team: int, strat: String) -> Dictionary:
	var r = {"goal": 0, "save": 0, "miss": 0, "none": 0}
	for i in N:
		s.state = "play"; s.reset_positions(0); s.pkd = null
		var v = _field(shooter_team)
		s.penalty(v, "", 5.4)
		var cell = randi() % 9; var typ = "slap" if randi() % 2 == 0 else "wrist"
		var hold = randi_range(6, 60); var held := -1; var committed = false
		var goal := false
		for f in 60 * 12:
			s.update(1.0 / 60.0)
			var pk = s.pkd
			if s.state == "goal": goal = true; break
			if pk == null: break
			if s.state != "play": continue
			if pk.role == "shoot":
				if held < 0 and pk.t > 0.3: s.on_cell(cell); s.on_shoot_down(typ); held = 0
				elif held >= 0 and not pk.fired:
					held += 1
					if held >= hold: s.on_shoot_up(typ)
			elif not committed:
				var c = randi() % 9
				match strat:
					"stehen": committed = true
					"frueh": if pk.t > 0.2: s.on_cell(c); committed = true
					"timing": if pk.fired and pk.t >= pk.release_t: s.on_cell(c); committed = true
					"spaet": if pk.fired and pk.t >= pk.release_t + 0.12: s.on_cell(c); committed = true
					"richtig": if pk.fired and pk.t >= pk.release_t: s.on_cell(pk.cell); committed = true
			if pk.res != "" and pk.res_t > 1.0: break
		var res = "goal" if goal else (s.pkd.res if s.pkd != null and s.pkd.res != "" else "none")
		r[res] += 1
	return r

func _initialize():
	s = load("res://scripts/sim.gd").new()
	root.add_child(s)
	s.start_match()
	print("Schütze (zufälliges Feld/Kraft): ", _run(0, ""))
	for st in ["stehen", "frueh", "timing", "spaet", "richtig"]:
		print("Torwart ", st, ": ", _run(1, st))
	quit()
