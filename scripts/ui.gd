extends Control
## Menüs (Hauptmenü, Pause, Spielende) und HUD (Spielstand, Zeit, Teamfouls, Strafbank, Einblendungen, Popups).

const TeamsDB = preload("res://scripts/teams.gd")

var game
var sim
var paused = false
var menu: Control
var pause_box: Control
var end_box: Control
var hud: Control
var score_lbl: Label
var info_lbl: Label
var big_lbl: Label
var sub_lbl: Label
var big_t = 0.0
# TV-Einblendungen
var bug: PanelContainer
var bug_h: Label; var bug_hs: Label; var bug_a: Label; var bug_as: Label; var bug_clk: Label
var bug_hc: ColorRect; var bug_ac: ColorRect
var lt: PanelContainer
var lt_title: Label; var lt_sub: Label; var lt_bar: ColorRect
var lt_t := 0.0
var popups = []          # {pos, text, col, t, label}
var home_opt: OptionButton
var away_opt: OptionButton
var diff_opt: OptionButton
var mins_opt: OptionButton
var def_opt: OptionButton
var att_opt: OptionButton
var end_title: Label
var end_score: Label

func setup(g, s) -> void:
	game = g; sim = s
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_hud()
	_build_menu()
	_build_pause()
	_build_end()

func _panel(w: float) -> PanelContainer:
	var pc = PanelContainer.new()
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color("#111a2e"); sb.border_color = Color("#27365a"); sb.set_border_width_all(2)
	sb.set_corner_radius_all(18); sb.set_content_margin_all(22)
	pc.add_theme_stylebox_override("panel", sb)
	pc.custom_minimum_size = Vector2(w, 0)
	pc.set_anchors_preset(Control.PRESET_CENTER)
	return pc

func _label(t: String, size: int, col := Color.WHITE) -> Label:
	var l = Label.new(); l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color("#0b1020"))
	l.add_theme_constant_override("outline_size", maxi(4, size / 6))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l

func _button(t: String, cb: Callable, big := true) -> Button:
	var b = Button.new(); b.text = t
	b.add_theme_font_size_override("font_size", 30 if big else 24)
	b.custom_minimum_size = Vector2(0, 64 if big else 52)
	b.pressed.connect(cb)
	return b

func _opt(items: Array, sel: int) -> OptionButton:
	var o = OptionButton.new()
	for it in items: o.add_item(it)
	o.selected = sel
	o.add_theme_font_size_override("font_size", 24)
	o.custom_minimum_size = Vector2(0, 52)
	return o

func _row(lbl: String, ctrl: Control) -> HBoxContainer:
	var h = HBoxContainer.new()
	var l = _label(lbl, 22, Color("#9fb3d9")); l.custom_minimum_size = Vector2(150, 0); l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	h.add_child(l); ctrl.size_flags_horizontal = Control.SIZE_EXPAND_FILL; h.add_child(ctrl)
	return h

func _center(c: Control) -> CenterContainer:
	var cc = CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	cc.add_child(c)
	var bg = ColorRect.new(); bg.color = Color(0.02, 0.04, 0.08, 0.72); bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	var root = Control.new(); root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg); root.add_child(cc)
	add_child(root)
	return cc

func _build_menu() -> void:
	var pc = _panel(560)
	var v = VBoxContainer.new(); v.add_theme_constant_override("separation", 10)
	pc.add_child(v)
	v.add_child(_label("ROLLHOCKEY ARENA", 52, Color("#4cc9f0")))
	v.add_child(_label("1. Bundesliga & Liga Placard · Kader 2026/27", 18, Color("#9fb3d9")))
	var names = []
	for T in TeamsDB.TEAMS: names.append(T.name)
	home_opt = _opt(names, 0); away_opt = _opt(names, 1)
	diff_opt = _opt(["Leicht", "Mittel", "Schwer"], 1)
	mins_opt = _opt(["2 × 1 Min.", "2 × 2 Min.", "2 × 3 Min.", "2 × 5 Min.", "2 × 25 Min. (wie echt)"], 1)
	def_opt = _opt(["Zone", "Manndeckung", "Pressing"], 0)
	att_opt = _opt(["Raute", "Quadrat"], 0)
	v.add_child(_row("Dein Team", home_opt))
	v.add_child(_row("Gegner", away_opt))
	v.add_child(_row("Schwierigkeit", diff_opt))
	v.add_child(_row("Spielzeit", mins_opt))
	v.add_child(_row("Abwehr", def_opt))
	v.add_child(_row("Angriff", att_opt))
	v.add_child(_button("Anpfiff", _start))
	v.add_child(_label("Handy: links Joystick, rechts Knöpfe · Mac: WASD, J Schuss, K Schlenzen, L Pass, U Trick, Shift Sprint", 15, Color("#7d8fb3")))
	menu = _center(pc).get_parent()

func _start() -> void:
	sim.settings.home = home_opt.selected
	sim.settings.away = away_opt.selected if away_opt.selected != home_opt.selected else (home_opt.selected + 1) % TeamsDB.TEAMS.size()
	sim.settings.diff = diff_opt.selected
	sim.settings.mins = [2, 4, 6, 10, 50][mins_opt.selected]
	sim.settings.tdef = ["zone", "man", "press"][def_opt.selected]
	sim.settings.tatt = ["rombo", "square"][att_opt.selected]
	paused = false
	game.start_game()

func _build_pause() -> void:
	var pc = _panel(420)
	var v = VBoxContainer.new(); v.add_theme_constant_override("separation", 12); pc.add_child(v)
	v.add_child(_label("Pause", 44))
	v.add_child(_button("Weiter", toggle_pause))
	v.add_child(_button("Neu starten", func(): paused = false; game.start_game(), false))
	v.add_child(_button("Hauptmenü", func(): paused = false; show_menu(), false))
	pause_box = _center(pc).get_parent()
	pause_box.visible = false

func _build_end() -> void:
	var pc = _panel(460)
	var v = VBoxContainer.new(); v.add_theme_constant_override("separation", 12); pc.add_child(v)
	end_title = _label("Sieg!", 52, Color("#4ade80"))
	end_score = _label("0 : 0", 64)
	v.add_child(end_title); v.add_child(end_score)
	v.add_child(_button("Nochmal", func(): game.start_game()))
	v.add_child(_button("Hauptmenü", show_menu, false))
	end_box = _center(pc).get_parent()
	end_box.visible = false

func _build_hud() -> void:
	hud = Control.new(); hud.set_anchors_preset(Control.PRESET_FULL_RECT); hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hud)
	score_lbl = _label("", 38)
	score_lbl.set_anchors_preset(Control.PRESET_CENTER_TOP); score_lbl.position = Vector2(-260, 8); score_lbl.custom_minimum_size = Vector2(520, 0)
	var sb = StyleBoxFlat.new(); sb.bg_color = Color(0.03, 0.05, 0.1, 0.78); sb.set_corner_radius_all(14); sb.content_margin_top = 2; sb.content_margin_bottom = 4
	score_lbl.add_theme_stylebox_override("normal", sb)
	hud.add_child(score_lbl)
	score_lbl.visible = false
	_build_bug()
	_build_lower_third()
	info_lbl = _label("", 16, Color("#cbd5e1"))
	info_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	info_lbl.position = Vector2(20, 66); info_lbl.custom_minimum_size = Vector2(600, 0)
	hud.add_child(info_lbl)
	big_lbl = _label("", 96, Color("#4cc9f0"))
	big_lbl.set_anchors_preset(Control.PRESET_CENTER); big_lbl.position = Vector2(-500, -110); big_lbl.custom_minimum_size = Vector2(1000, 0)
	hud.add_child(big_lbl)
	sub_lbl = _label("", 24)
	sub_lbl.set_anchors_preset(Control.PRESET_CENTER); sub_lbl.position = Vector2(-500, 10); sub_lbl.custom_minimum_size = Vector2(1000, 0)
	sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hud.add_child(sub_lbl)
	var pb = _button("II", toggle_pause, false)
	pb.set_anchors_preset(Control.PRESET_TOP_RIGHT); pb.position = Vector2(-80, 12); pb.custom_minimum_size = Vector2(60, 52)
	hud.add_child(pb)

func _sb(c: Color, r := 0) -> StyleBoxFlat:
	var b := StyleBoxFlat.new(); b.bg_color = c; b.set_corner_radius_all(r)
	b.content_margin_left = 10; b.content_margin_right = 10; b.content_margin_top = 2; b.content_margin_bottom = 2
	return b

func _bug_lbl(t: String, size: int, col := Color.WHITE, bg = null) -> Label:
	var l := Label.new(); l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if bg != null: l.add_theme_stylebox_override("normal", _sb(bg))
	return l

## Spielstand-Balken oben links wie bei TV-Übertragungen
func _build_bug() -> void:
	bug = PanelContainer.new(); bug.position = Vector2(18, 14)
	var pb := _sb(Color(0.04, 0.05, 0.08, 0.92), 6); pb.content_margin_left = 0; pb.content_margin_right = 0; pb.content_margin_top = 0; pb.content_margin_bottom = 0
	pb.shadow_color = Color(0, 0, 0, 0.45); pb.shadow_size = 6
	bug.add_theme_stylebox_override("panel", pb)
	var hb := HBoxContainer.new(); hb.add_theme_constant_override("separation", 0); bug.add_child(hb)
	bug_hc = ColorRect.new(); bug_hc.custom_minimum_size = Vector2(8, 44); hb.add_child(bug_hc)
	bug_h = _bug_lbl("HOM", 24); bug_h.custom_minimum_size = Vector2(78, 44); hb.add_child(bug_h)
	bug_hs = _bug_lbl("0", 28, Color.WHITE, Color(1, 1, 1, 0.12)); bug_hs.custom_minimum_size = Vector2(44, 44); hb.add_child(bug_hs)
	bug_as = _bug_lbl("0", 28, Color.WHITE, Color(1, 1, 1, 0.12)); bug_as.custom_minimum_size = Vector2(44, 44); hb.add_child(bug_as)
	bug_a = _bug_lbl("AWY", 24); bug_a.custom_minimum_size = Vector2(78, 44); hb.add_child(bug_a)
	bug_ac = ColorRect.new(); bug_ac.custom_minimum_size = Vector2(8, 44); hb.add_child(bug_ac)
	bug_clk = _bug_lbl("1. HZ 0:00", 20, Color("#ffd60a"), Color(0.11, 0.13, 0.19, 1)); bug_clk.custom_minimum_size = Vector2(132, 44); hb.add_child(bug_clk)
	hud.add_child(bug)

## Bauchbinde unten (Tor, Karten): Band in Vereinsfarbe, schiebt sich von links ein
func _build_lower_third() -> void:
	lt = PanelContainer.new()
	var pb := _sb(Color(0.04, 0.05, 0.08, 0.94), 4); pb.content_margin_left = 0; pb.content_margin_right = 18
	lt.add_theme_stylebox_override("panel", pb)
	var hb := HBoxContainer.new(); hb.add_theme_constant_override("separation", 16); lt.add_child(hb)
	lt_bar = ColorRect.new(); lt_bar.custom_minimum_size = Vector2(14, 78); hb.add_child(lt_bar)
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", -4); hb.add_child(vb)
	lt_title = _bug_lbl("", 38); lt_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT; vb.add_child(lt_title)
	lt_sub = _bug_lbl("", 20, Color("#cbd5e1")); lt_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT; vb.add_child(lt_sub)
	lt.visible = false
	hud.add_child(lt)

func lower_third(title: String, sub: String, col: Color, d := 3.4) -> void:
	lt_title.text = title; lt_sub.text = sub; lt_bar.color = col
	lt_t = d; lt.visible = true

func show_menu() -> void:
	sim.state = "menu"
	menu.visible = true; pause_box.visible = false; end_box.visible = false; hud.visible = false
	game.touch.enabled = false

func show_hud() -> void:
	menu.visible = false; pause_box.visible = false; end_box.visible = false; hud.visible = true
	game.touch.enabled = true
	big_t = 0

func toggle_pause() -> void:
	if sim.state == "menu" or sim.state == "end": return
	paused = not paused
	pause_box.visible = paused
	game.touch.enabled = not paused

func show_end(d: Dictionary) -> void:
	var s = d.score
	end_title.text = "Sieg!" if s[0] > s[1] else ("Niederlage" if s[0] < s[1] else "Unentschieden")
	end_title.add_theme_color_override("font_color", Color("#4ade80") if s[0] > s[1] else Color("#ef476f"))
	end_score.text = "%s  %d : %d  %s" % [sim.team(0).id, s[0], s[1], sim.team(1).id]
	if d.get("so") != null:
		var w = 0 if d.so[0] > d.so[1] else 1
		end_title.text = "Sieg im Penaltyschießen!" if w == 0 else "Niederlage im Penaltyschießen"
		end_title.add_theme_color_override("font_color", Color("#4ade80") if w == 0 else Color("#ef476f"))
		end_score.text += "\nn. P. %d : %d" % [d.so[0], d.so[1]]
	elif d.get("period", 2) > 2: end_score.text += "\nn. V."
	end_box.visible = true; hud.visible = false
	game.touch.enabled = false

func big(t: String, sub: String, d := 2.4) -> void:
	big_lbl.text = t; sub_lbl.text = sub; big_t = d

func goal(t: int, scorer) -> void:
	var who = ""
	if scorer != null: who = "#" + str(scorer.num) + " " + scorer.name
	lower_third("TOR  ·  " + sim.team(t).name.to_upper(), (who + "     " if who != "" else "") + "%s %d : %d %s" % [sim.team(0).id, sim.score[0], sim.score[1], sim.team(1).id], Color(sim.team(t).c1))

func popup(pos: Vector3, text: String, col: String) -> void:
	var l = _label(text, 26, Color(col))
	add_child(l)
	popups.append({"pos": pos, "t": 1.2, "label": l})

func update_hud(dt: float) -> void:
	if hud.visible and sim.state != "menu":
		var t = ceil(sim.time_left)
		var per = ["", "1. HZ", "2. HZ", "VERL. 1", "VERL. 2"][clampi(sim.period, 1, 4)]
		var clock = "%s %d:%02d" % [per, int(t) / 60, int(t) % 60]
		if sim.so != null: clock = "PENALTYS %d : %d" % [sim.so.goals[0], sim.so.goals[1]]
		score_lbl.text = "%s  %d : %d  %s     %s" % [sim.team(0).id, sim.score[0], sim.score[1], sim.team(1).id, clock]
		bug_h.text = sim.team(0).id; bug_a.text = sim.team(1).id
		bug_hs.text = str(sim.score[0]); bug_as.text = str(sim.score[1]); bug_clk.text = clock
		bug_hc.color = Color(sim.team(0).c1); bug_ac.color = Color(sim.team(1).c1)
		var parts = []
		for k in 2:
			var tf = "TF %s %d" % [sim.team(k).id, sim.team_fouls[k]]
			if sim.direct_next(k): tf += " ⚠"
			parts.append(tf)
		var extra = ""
		for k in 2:
			if not sim.inf[k].is_empty():
				extra += "   ▼ %s Unterzahl %ds" % [sim.team(k).id, ceil(sim.inf[k][0])] + (" (+%d)" % (sim.inf[k].size() - 1) if sim.inf[k].size() > 1 else "")
		var ang = ""
		if sim.so == null and sim.poss_team >= 0:
			ang = "   45s: %d" % int(max(0, 45 - sim.poss_t))
			if sim.dz_on: ang += "   eigene Hälfte: %d" % int(max(0.0, sim.dz_lim - sim.dz_t) + 0.99)
		info_lbl.text = "%s     %s%s%s" % [parts[0], parts[1], ang, extra]
	big_t -= dt
	big_lbl.visible = big_t > 0; sub_lbl.visible = big_t > 0
	# Bauchbinde einschieben / ausblenden
	if lt_t > 0:
		lt_t -= dt
		var vs := get_viewport_rect().size
		var slide: float = clamp((3.4 - lt_t) / 0.35, 0.0, 1.0) if lt_t > 0.4 else clamp(lt_t / 0.4, 0.0, 1.0)
		var e := 1.0 - pow(1.0 - slide, 3.0)
		lt.position = Vector2(lerpf(-lt.size.x - 20, 40.0, e), vs.y - lt.size.y - 34)
		lt.modulate.a = e
		if lt_t <= 0: lt.visible = false
	var cam: Camera3D = game.cam
	var keep = []
	for p in popups:
		p.t -= dt
		if p.t <= 0: p.label.queue_free(); continue
		var wp: Vector3 = p.pos + Vector3(0, (1.2 - p.t) * 0.8, 0)
		if cam.is_position_behind(wp): p.label.visible = false
		else:
			p.label.visible = true
			var sp = cam.unproject_position(wp)
			p.label.position = sp - p.label.size / 2
			p.label.modulate.a = clamp(p.t / 0.4, 0.0, 1.0)
		keep.append(p)
	popups = keep
