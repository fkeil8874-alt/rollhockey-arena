extends SceneTree
# Gezielte Regelfälle – jeder Fall baut eine Situation und prüft die Entscheidung.
var Sim
var ok := 0
var bad := 0

func mk():
	var s = Sim.new()
	root.add_child(s)
	s.settings.home = 0; s.settings.away = 1; s.settings.mins = 10
	s.ai_all = true
	s.start_match()
	s.state = "play"
	return s

func field(s, t, i := 0):
	var n := 0
	for p in s.players:
		if p.team == t and not p.is_goalie:
			if n == i: return p
			n += 1
	return null

func gk(s, t):
	for p in s.players:
		if p.team == t and p.is_goalie: return p

func check(name: String, cond: bool, info := "") -> void:
	if cond: ok += 1; print("  OK   ", name)
	else: bad += 1; print("  FEHLER ", name, "  ", info)

func run(s, sec: float) -> void:
	for i in int(sec * 60): s.update(1.0 / 60.0)

func freeze_ai(s) -> void:
	for p in s.players: p.pk_lock = true

func _initialize():
	Sim = load("res://scripts/sim.gd")
	print("Regelfälle:")
	# 1) Strafraum-Geometrie
	var s = mk()
	check("Strafraum: 5,40 m vor der Torlinie gehört dazu (Linie inklusive)", s.in_penalty_area(3.0 + 5.45, 10, 0))
	check("Strafraum: hinter dem Tor gehört NICHT dazu", not s.in_penalty_area(1.5, 10, 0))
	check("Strafraum: 9 m breit", s.in_penalty_area(5, 10 + 4.5, 0) and not s.in_penalty_area(5, 10 + 4.8, 0))
	s.queue_free()
	# 2) Foul im Strafraum -> Penalty, alle anderen in den anderen Strafraum
	s = mk()
	var a = field(s, 1); var d = field(s, 0)
	a.x = 5.5; a.y = 9; d.x = 5.9; d.y = 9.5
	s.ball.owner = null
	s.call_foul(d, a, "minor")
	check("Foul im eigenen Strafraum -> Penalty", s.last_call == "penalty", s.last_call)
	check("Foul im Strafraum zählt nicht als Teamfoul (Art. 23.7)", s.team_fouls[0] == 0)
	check("Ball auf dem Penaltypunkt 5,40 m", absf(abs(s.ball.x - s.opp_goal_x(1)) - 5.4) < 0.05, str(s.ball.x))
	var g0 = gk(s, 0)
	check("Torwart steht an der Torlinie", absf(g0.x - s.own_goal_x(0)) < 0.5, str(g0.x))
	var allin = true
	for q in s.players:
		if q == s.pk_shooter or q.is_goalie: continue
		if not s.in_penalty_area(q.x, q.y, 1): allin = false
	check("Alle anderen im Strafraum der anderen Hälfte (Art. 30.4)", allin)
	s.queue_free()
	# 3) Foul hinter dem Tor -> indirekter Freistoß von der unteren Ecke
	s = mk()
	a = field(s, 1); d = field(s, 0)
	a.x = 1.6; a.y = 12; d.x = 1.8; d.y = 11.6
	s.ball.owner = null
	s.call_foul(d, a, "minor")
	check("Foul hinter dem Tor -> Freistoß, kein Penalty", s.last_call == "freistoss", s.last_call)
	check("Ausführung an der unteren Strafraumecke", absf(s.ball.x - 3.0) < 0.3 and absf(absf(s.ball.y - 10) - 4.5) < 0.3, "%s %s" % [s.ball.x, s.ball.y])
	s.queue_free()
	# 4) Teamfouls: 10. -> direkter Freistoß
	s = mk()
	s.team_fouls[0] = 9
	a = field(s, 1); d = field(s, 0)
	a.x = 20; a.y = 5; d.x = 20.3; d.y = 5.2; s.ball.owner = null
	s.call_foul(d, a, "minor")
	check("10. Teamfoul -> direkter Freistoß 7,40 m", s.last_call == "direkter_tf" and absf(abs(s.ball.x - s.opp_goal_x(1)) - 7.4) < 0.05, s.last_call)
	s.queue_free()
	# 5) Vorteil bei Teamfoul in der Angriffshälfte
	s = mk()
	a = field(s, 0); d = field(s, 1)
	a.x = 28; a.y = 3; d.x = 28.3; d.y = 3.3; s.ball.owner = a
	s.call_foul(d, a, "minor")
	check("Vorteil: Spiel läuft weiter, Teamfoul wird notiert", s.state == "play" and s.team_fouls[1] == 1, "%s %s" % [s.state, s.team_fouls])
	s.queue_free()
	# 6) Klare Torchance -> direkter Freistoß + blaue Karte -> Unterzahl
	s = mk()
	a = field(s, 0); d = field(s, 1)
	for q in s.players:
		if q.team == 1 and not q.is_goalie: q.x = 15; q.y = 3
	a.x = 30; a.y = 10; d.x = 29.5; d.y = 10.3; s.ball.owner = null; s.ball.x = 30.6; s.ball.y = 10; s.ball.last_touch = a
	s.call_foul(d, a, "blue")
	check("Torchance verhindert -> direkter Freistoß", s.last_call == "direkter", s.last_call)
	var n1 = 0
	for q in s.players:
		if q.team == 1 and not q.is_goalie: n1 += 1
	check("Blaue Karte -> Unterzahl (3 Feldspieler)", n1 == 3 and s.inf[1].size() == 1, str(n1))
	# zweite Karte: Ersatz kommt, zweite Unterzahl wird angehängt
	var d2 = field(s, 1)
	s.give_card(d2, "blue")
	n1 = 0
	for q in s.players:
		if q.team == 1 and not q.is_goalie: n1 += 1
	check("2. Karte: nie weniger als 3 + 1, zweite Unterzahl folgt danach (Art. 31.8)", n1 == 3 and s.inf[1].size() == 2, "%d %s" % [n1, s.inf[1]])
	s.queue_free()
	# 7) Direktes Tor aus indirektem Freistoß zählt nicht
	s = mk()
	var t0 = field(s, 0)
	s.ifh(0, 33, 10, "TEST")
	s.state = "play"
	freeze_ai(s); gk(s, 1).x = 39; gk(s, 1).y = 2
	s.shoot(t0, 1, 0, 18)
	run(s, 1.0)
	check("Indirekter Freistoß direkt ins Tor -> kein Tor", s.score[0] == 0 and s.last_call == "kein_tor", "%s %s" % [s.score, s.last_call])
	s.queue_free()
	# 8) Tor mit dem Körper abgefälscht zählt nicht
	s = mk()
	freeze_ai(s)
	var sh = field(s, 0, 0); var fw = field(s, 0, 1)
	gk(s, 1).x = 39; gk(s, 1).y = 2
	sh.x = 30; sh.y = 10; fw.x = 35.2; fw.y = 10.0; fw.vx = 0; fw.vy = 0
	for q in s.players:
		if q.team == 1 and not q.is_goalie: q.x = 15; q.y = 2
	s.no_direct = null
	s.ball.owner = sh; s.shoot(sh, 1, 0, 16)
	run(s, 1.0)
	check("Mit dem Körper abgefälscht -> kein Tor (Art. 7.3a)", s.score[0] == 0, "%s %s" % [s.score, s.last_call])
	s.queue_free()
	# 9) Normales Tor zählt
	s = mk()
	freeze_ai(s)
	sh = field(s, 0, 0); gk(s, 1).x = 39; gk(s, 1).y = 2
	for q in s.players:
		if q != sh and not q.is_goalie: q.x = 15; q.y = 2 + q.num % 5
	sh.x = 32; sh.y = 10; s.no_direct = null; s.ball.owner = sh
	s.shoot(sh, 1, 0, 16)
	run(s, 1.0)
	check("Normaler Schuss -> Tor", s.score[0] == 1, str(s.score))
	s.queue_free()
	# 10) 45 Sekunden
	s = mk()
	freeze_ai(s)
	var h = field(s, 0); h.x = 24; h.y = 10; s.ball.owner = h; s.poss_team = 0; s.poss_t = 39.0; s.dz_on = false
	run(s, 1.5)
	check("Bei 40 s: Warnung (Arme hoch)", s.warn45)
	run(s, 5.0)
	check("Nach 45 s: Freistoß für den Gegner", s.last_call == "45s" and s.ball.owner != null and s.ball.owner.team == 1, s.last_call)
	s.queue_free()
	# 11) 10 Sekunden in der eigenen Hälfte
	s = mk()
	freeze_ai(s)
	h = field(s, 0); h.x = 12; h.y = 4; s.ball.owner = h; s.poss_team = 0; s.poss_t = 0; s.dz_next = 10.0; s.dz_on = false
	run(s, 10.5)
	check("10 s in der eigenen Hälfte -> Freistoß Gegner (Art. 4.2)", s.last_call == "10s", s.last_call)
	s.queue_free()
	# 12) Ball über 1,50 m
	s = mk()
	freeze_ai(s)
	h = field(s, 0); h.x = 26; h.y = 4; s.ball.owner = h
	s.shoot(h, 1, 0, 9, "wrist", 6.5)
	run(s, 1.0)
	check("Ball über 1,50 m -> Freistoß Gegner", s.last_call == "hoch", s.last_call)
	s.queue_free()
	# 13) Angreifer im Torwartschutzraum
	s = mk()
	freeze_ai(s)
	h = field(s, 0); h.x = s.opp_goal_x(0) - 0.5; h.y = 10.1; s.ball.owner = field(s, 0, 1)
	run(s, 1.0)
	check("Angreifer ohne Ball im Schutzraum -> Freistoß Abwehr", s.last_call == "schutzraum", s.last_call)
	s.queue_free()
	# 14) Halbzeit: Seitenwechsel, Heim stößt an
	s = mk()
	s.time_left = 0.02
	run(s, 0.1)
	check("Halbzeit-Pause", s.state == "break", s.state)
	run(s, 4.0)
	check("2. Halbzeit: Seiten getauscht", s.period == 2 and s.swapped and s.own_goal_x(0) == 37.0, "%d %s" % [s.period, s.swapped])
	check("2. Halbzeit: Heimteam stößt an (Art. 5.3)", s.ball.owner != null and s.ball.owner.team == 0)
	s.queue_free()
	# 15) Anstoß direkt ins Tor zählt nicht
	s = mk()
	s.reset_positions(0); s.state = "play"
	freeze_ai(s); gk(s, 1).x = 39; gk(s, 1).y = 2
	for q in s.players:
		if q.team == 1 and not q.is_goalie: q.y = 1
	var k = s.ball.owner
	s.shoot(k, 1, 0, 25, "slap", 0.2)
	run(s, 2.0)
	check("Anstoß direkt ins Tor -> kein Tor (Art. 5.8)", s.score[0] == 0, str(s.score))
	s.queue_free()
	print("Ergebnis: %d OK, %d Fehler" % [ok, bad])
	quit()
