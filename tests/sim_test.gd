extends SceneTree
# KI gegen KI, mehrere Spiele ohne Grafik: Tore, Schüsse, Fouls, Fehler prüfen.
func _initialize():
	var Sim = load("res://scripts/sim.gd")
	var tot = {"goals": 0, "shots": 0, "fouls": 0, "pk": 0, "cards": 0, "tricks": 0, "subs": 0, "games": 0}
	for g in 4:
		var s = Sim.new()
		root.add_child(s)
		s.settings.home = g % 6; s.settings.away = (g + 1) % 6
		s.ai_all = true
		var ev = {"setpiece": 0, "card": 0, "popup_tricks": 0, "sub": 0, "pk": 0}
		s.event.connect(func(k, d):
			if k == "setpiece":
				ev.setpiece += 1
				if d.text == "STRAFSTOSS" or d.text == "DIREKTER FREISTOSS": ev.pk += 1
			if k == "card": ev.card += 1
			if k == "sub": ev.sub += 1
			if k == "popup" and d.text.ends_with("!") and d.col == "#c084fc": ev.popup_tricks += 1)
		s.start_match()
		var steps = 0
		while s.state != "end" and steps < 60 * 60 * 8:
			s.update(1.0 / 60.0); steps += 1
		print("Spiel ", g, ": ", s.score, " Schüsse ", s.shots, " Standards ", ev.setpiece, " Penalty/Direkt ", ev.pk, " Karten ", ev.card, " Tricks ", ev.popup_tricks, " Wechsel ", ev.sub, " Teamfouls ", s.team_fouls, " Zustand ", s.state, " Zeit ", snapped(steps / 60.0, 0.1))
		tot.goals += s.score[0] + s.score[1]; tot.shots += s.shots[0] + s.shots[1]; tot.games += 1
		s.queue_free()
	print("Schnitt Tore/Spiel ", float(tot.goals) / tot.games, " Schüsse/Spiel ", float(tot.shots) / tot.games)
	quit()
