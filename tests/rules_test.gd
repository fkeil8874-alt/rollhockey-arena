extends SceneTree
# Regel-Test: KI gegen KI, zählt alle Schiri-Entscheidungen und prüft Regel-Invarianten.
func _initialize():
	var Sim = load("res://scripts/sim.gd")
	var calls = {}
	var errors = []
	var refs = {}
	for g in 8:
		var s = Sim.new()
		root.add_child(s)
		s.settings.home = g % 6; s.settings.away = (g + 3) % 6
		s.settings.mins = [4, 10][g % 2]
		s.ai_all = true
		var log = []
		s.event.connect(func(k, d):
			if k == "ref": refs[d.kind] = refs.get(d.kind, 0) + 1
			if k == "setpiece" or k == "banner": log.append(d.text))
		s.start_match()
		var steps = 0; var last = ""; var periods = {}
		var max_field = [0, 0]
		while s.state != "end" and steps < 60 * 60 * 30:
			s.update(1.0 / 60.0); steps += 1
			periods[s.period] = true
			if s.last_call != last and s.last_call != "":
				calls[s.last_call] = calls.get(s.last_call, 0) + 1
			last = s.last_call
			if s.state == "play" and s.so == null:
				for t in 2:
					var n = 0
					for p in s.players:
						if p.team == t and not p.is_goalie: n += 1
					var want = 4 - (1 if not s.inf[t].is_empty() else 0)
					max_field[t] = max(max_field[t], n)
					if n > 4: errors.append("Team %d mit %d Feldspielern" % [t, n])
					if n < 3: errors.append("Team %d nur %d Feldspieler" % [t, n])
			if s.state == "setpiece" and s.pk_shooter != null and s.so == null:
				var v = s.pk_shooter
				for q in s.players:
					if q == v or q.is_goalie: continue
					if not s.in_penalty_area(q.x, q.y, v.team): errors.append("Spieler #%d nicht im Strafraum der anderen Hälfte beim Strafstoß" % q.num); break
		var so = s.so.goals if s.so != null else null
		print("Spiel %d (%d Min): %s  Penaltys %s  Perioden %s  Teamfouls %s  Zeit %.0f s  %s" % [g, s.settings.mins, s.score, so, periods.keys(), s.team_fouls, steps / 60.0, s.state])
		s.queue_free()
	print("Entscheidungen: ", calls)
	print("Schiri-Gesten: ", refs)
	print("Fehler: ", errors.size(), " ", errors.slice(0, 6))
	quit()
