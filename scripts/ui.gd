extends Control
## Menüs (Hauptmenü, Pause, Spielende) und HUD (Spielstand, Zeit, Teamfouls, Strafbank, Einblendungen, Popups).

const TeamsDB = preload("res://scripts/teams.gd")

var game
var sim
var paused = false
var vibration := true   # Handy-Vibration bei Schuss, Pfosten, Tor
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
var end_title: Label
var end_score: Label
var end_stats: Label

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
	l.add_theme_font_override("font", F_DISPLAY if size >= 40 else F_BOLD)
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

# ---------- Designsystem "Arena" (angelehnt an EA SPORTS FC / NHL) ----------
# Schmale, kräftige Kursiv-Schrift in Großbuchstaben, schräge Flächen ohne Rundungen,
# fast schwarzer Grund, eine grelle Akzentfarbe (Volt) für alles, was man tippen soll.
const F_DISPLAY = preload("res://fonts/BarlowCondensed-BlackItalic.ttf")
const F_BOLD = preload("res://fonts/BarlowCondensed-Bold.ttf")
const F_BODY = preload("res://fonts/BarlowCondensed-SemiBold.ttf")
const C_PANEL = Color(0.075, 0.09, 0.115, 0.94)
const C_PANEL_HI = Color(0.13, 0.15, 0.19, 0.96)
const C_LINE = Color("#2a3140")
const C_TEXT = Color("#f4f6f8")
const C_MUTED = Color("#8c95a6")
const C_VOLT = Color("#d4ff00")
const SKEW = Vector2(0.18, 0)

func _txt(t: String, font: Font, size: int, col := C_TEXT, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new(); l.text = t
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.horizontal_alignment = align
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _skew_box(c: Color, border := Color(0, 0, 0, 0), left := 0, bottom := 0, pad := 14) -> StyleBoxFlat:
	var b := StyleBoxFlat.new(); b.bg_color = c; b.skew = SKEW
	b.border_color = border; b.border_width_left = left; b.border_width_bottom = bottom
	b.content_margin_left = pad + 8; b.content_margin_right = pad + 8; b.content_margin_top = pad * 0.5; b.content_margin_bottom = pad * 0.5
	b.anti_aliasing = true
	return b

## Knopf im Arena-Stil. primary = Volt-Fläche mit schwarzer Schrift
func _arena_button(t: String, cb: Callable, primary := false, size := 26) -> Button:
	var b := Button.new(); b.text = t
	b.add_theme_font_override("font", F_DISPLAY)
	b.add_theme_font_size_override("font_size", size)
	var bg := C_VOLT if primary else C_PANEL
	var fg := Color("#0a0c10") if primary else C_TEXT
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(k, fg)
	b.add_theme_stylebox_override("normal", _skew_box(bg, C_VOLT, 0 if primary else 0))
	b.add_theme_stylebox_override("hover", _skew_box(bg.lightened(0.1) if primary else C_PANEL_HI, C_VOLT, 0 if primary else 5))
	b.add_theme_stylebox_override("pressed", _skew_box(bg.darkened(0.2) if primary else C_PANEL_HI, C_VOLT, 0 if primary else 5))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.pressed.connect(cb)
	return b

func _overlay_screen(content: Control) -> Control:
	var root := Control.new(); root.set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new(); bg.color = Color(0.02, 0.025, 0.035, 0.86); bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	var cc := CenterContainer.new(); cc.set_anchors_preset(Control.PRESET_FULL_RECT); cc.add_child(content)
	root.add_child(cc)
	add_child(root)
	return root

# ---------- Hauptmenü "Anstoß" ----------
var home_i := 0
var away_i := 1
var diff_i := 1
var mins_i := 1
var def_i := 0
var att_i := 0
const DIFFS = ["Leicht", "Mittel", "Schwer"]
const MINS = ["2 × 1 Min.", "2 × 2 Min.", "2 × 3 Min.", "2 × 5 Min.", "2 × 25 Min."]
const DEFS = ["Zone", "Manndeckung", "Pressing"]
const ATTS = ["Raute", "Quadrat"]
var cards := []          # [panel, id_lbl, name_lbl, league_lbl, style]
var chips := {}          # key -> [button, value_label]

func _team_card(side: int) -> Control:
	var pc := PanelContainer.new(); pc.custom_minimum_size = Vector2(250, 300)
	var st := _skew_box(Color("#d62828"), Color.WHITE, 0, 6, 18)
	pc.add_theme_stylebox_override("panel", st)
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 0); pc.add_child(v)
	# Kennung HEIM / GAST als kleiner Volt-Streifen
	var tag := PanelContainer.new(); tag.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var tsb := _skew_box(C_VOLT if side == 0 else Color(0, 0, 0, 0.55), Color(), 0, 0, 4); tag.add_theme_stylebox_override("panel", tsb)
	tag.add_child(_txt("HEIM" if side == 0 else "GAST", F_DISPLAY, 18, Color("#0a0c10") if side == 0 else C_TEXT))
	v.add_child(tag)
	var sp := Control.new(); sp.size_flags_vertical = Control.SIZE_EXPAND_FILL; v.add_child(sp)
	var idl := _txt("WAL", F_DISPLAY, 112, Color.WHITE); v.add_child(idl)
	idl.add_theme_constant_override("line_spacing", -20)
	var nml := _txt("RESG WALSUM", F_BOLD, 26); nml.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; v.add_child(nml)
	var lgl := _txt("1. BUNDESLIGA", F_BOLD, 16, Color(1, 1, 1, 0.7)); v.add_child(lgl)
	var sp2 := Control.new(); sp2.custom_minimum_size = Vector2(0, 12); v.add_child(sp2)
	var arrows := HBoxContainer.new(); arrows.add_theme_constant_override("separation", 10)
	for d in [-1, 1]:
		var ab := _arena_button("‹" if d < 0 else "›", func(): _cycle_team(side, d), false, 34)
		ab.custom_minimum_size = Vector2(72, 50)
		ab.add_theme_stylebox_override("normal", _skew_box(Color(0, 0, 0, 0.42)))
		arrows.add_child(ab)
	v.add_child(arrows)
	cards.append([pc, idl, nml, lgl, st])
	return pc

func _cycle_team(side: int, d: int) -> void:
	var n := TeamsDB.TEAMS.size()
	if side == 0:
		home_i = (home_i + d + n) % n
		if home_i == away_i: home_i = (home_i + d + n) % n
	else:
		away_i = (away_i + d + n) % n
		if away_i == home_i: away_i = (away_i + d + n) % n
	_refresh_menu()

## Einstellungszeile wie in FC: Titel links grau, Wert rechts groß mit ‹ ›
func _chip(key: String, title: String) -> Button:
	var b := Button.new(); b.custom_minimum_size = Vector2(380, 58)
	b.add_theme_stylebox_override("normal", _skew_box(C_PANEL, C_VOLT, 0))
	b.add_theme_stylebox_override("hover", _skew_box(C_PANEL_HI, C_VOLT, 5))
	b.add_theme_stylebox_override("pressed", _skew_box(C_PANEL_HI, C_VOLT, 5))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.pressed.connect(func(): _cycle_chip(key))
	var m := MarginContainer.new(); m.set_anchors_preset(Control.PRESET_FULL_RECT); m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_theme_constant_override("margin_left", 26); m.add_theme_constant_override("margin_right", 26)
	var h := HBoxContainer.new(); h.mouse_filter = Control.MOUSE_FILTER_IGNORE; m.add_child(h)
	var t := _txt(title, F_BOLD, 18, C_MUTED); t.size_flags_vertical = Control.SIZE_SHRINK_CENTER; h.add_child(t)
	var sp := Control.new(); sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL; sp.mouse_filter = Control.MOUSE_FILTER_IGNORE; h.add_child(sp)
	var val := _txt("", F_DISPLAY, 27, C_TEXT, HORIZONTAL_ALIGNMENT_RIGHT); val.size_flags_vertical = Control.SIZE_SHRINK_CENTER; h.add_child(val)
	b.add_child(m)
	chips[key] = [b, val]
	return b

func _cycle_chip(key: String) -> void:
	match key:
		"diff": diff_i = (diff_i + 1) % DIFFS.size()
		"mins": mins_i = (mins_i + 1) % MINS.size()
		"def": def_i = (def_i + 1) % DEFS.size()
		"att": att_i = (att_i + 1) % ATTS.size()
	_refresh_menu()

func _refresh_menu() -> void:
	for side in 2:
		var T = TeamsDB.TEAMS[home_i if side == 0 else away_i]
		var c = cards[side]
		var c1 := Color(T.c1); var c2 := Color(T.c2)
		c[4].bg_color = c1.darkened(0.12); c[4].border_color = c2
		var fg := c2 if c2.get_luminance() > 0.5 or c1.get_luminance() < 0.5 else Color("#0a0c10")
		c[1].text = T.id; c[1].add_theme_color_override("font_color", fg)
		c[2].text = T.name.to_upper(); c[2].add_theme_color_override("font_color", fg)
		c[3].text = "1. BUNDESLIGA · DEUTSCHLAND" if T.league == "DE" else "LIGA PLACARD · PORTUGAL"
		c[3].add_theme_color_override("font_color", Color(fg, 0.72))
	var vals = {"diff": DIFFS[diff_i], "mins": MINS[mins_i], "def": DEFS[def_i], "att": ATTS[att_i]}
	for k in chips: chips[k][1].text = "‹  " + vals[k].to_upper() + "  ›"

func _build_menu() -> void:
	var root := Control.new(); root.set_anchors_preset(Control.PRESET_FULL_RECT)
	# Halle im Hintergrund stark abgedunkelt, rechts etwas heller
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	g.colors = PackedColorArray([Color(0.02, 0.025, 0.035, 0.97), Color(0.02, 0.025, 0.035, 0.82), Color(0.02, 0.025, 0.035, 0.6)])
	var gt := GradientTexture2D.new(); gt.gradient = g; gt.fill_from = Vector2(0, 0); gt.fill_to = Vector2(1, 0)
	var shade := TextureRect.new(); shade.texture = gt; shade.set_anchors_preset(Control.PRESET_FULL_RECT); shade.stretch_mode = TextureRect.STRETCH_SCALE
	root.add_child(shade)
	var m := MarginContainer.new(); m.set_anchors_preset(Control.PRESET_FULL_RECT)
	for k in ["left", "right"]: m.add_theme_constant_override("margin_" + k, 56)
	for k in ["top", "bottom"]: m.add_theme_constant_override("margin_" + k, 22)
	root.add_child(m)
	var col := VBoxContainer.new(); col.add_theme_constant_override("separation", 0); m.add_child(col)
	# Kopfleiste: Marke + Saison
	var top := HBoxContainer.new(); top.add_theme_constant_override("separation", 14)
	var mark := PanelContainer.new(); mark.add_theme_stylebox_override("panel", _skew_box(C_VOLT, Color(), 0, 0, 4))
	mark.add_child(_txt("RA", F_DISPLAY, 24, Color("#0a0c10"))); mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(mark)
	var brand := _txt("ROLLHOCKEY ARENA", F_DISPLAY, 28); brand.size_flags_vertical = Control.SIZE_SHRINK_CENTER; top.add_child(brand)
	var tsp := Control.new(); tsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL; top.add_child(tsp)
	var season := _txt("SAISON 2026/27", F_BOLD, 18, C_MUTED); season.size_flags_vertical = Control.SIZE_SHRINK_CENTER; top.add_child(season)
	col.add_child(top)
	var line := ColorRect.new(); line.color = C_LINE; line.custom_minimum_size = Vector2(0, 1); col.add_child(line)
	var gap := Control.new(); gap.custom_minimum_size = Vector2(0, 14); col.add_child(gap)
	# Seitentitel
	col.add_child(_txt("SCHNELLES SPIEL", F_BOLD, 18, C_VOLT))
	var title := _txt("ANSTOSS", F_DISPLAY, 70); title.add_theme_constant_override("line_spacing", -12); col.add_child(title)
	var gap2 := Control.new(); gap2.size_flags_vertical = Control.SIZE_EXPAND_FILL; gap2.custom_minimum_size = Vector2(0, 8); col.add_child(gap2)
	# Inhalt: links die Paarung, rechts Einstellungen + Anstoß-Knopf
	var body := HBoxContainer.new(); body.add_theme_constant_override("separation", 26)
	var duel := HBoxContainer.new(); duel.add_theme_constant_override("separation", 18)
	duel.add_child(_team_card(0))
	var vs := _txt("VS", F_DISPLAY, 56, C_VOLT, HORIZONTAL_ALIGNMENT_CENTER); vs.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	duel.add_child(vs)
	duel.add_child(_team_card(1))
	body.add_child(duel)
	var bsp := Control.new(); bsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL; body.add_child(bsp)
	var right := VBoxContainer.new(); right.add_theme_constant_override("separation", 8); right.alignment = BoxContainer.ALIGNMENT_END
	right.add_child(_txt("EINSTELLUNGEN", F_BOLD, 16, C_MUTED))
	right.add_child(_chip("diff", "SCHWIERIGKEIT")); right.add_child(_chip("mins", "SPIELZEIT"))
	right.add_child(_chip("def", "ABWEHR")); right.add_child(_chip("att", "ANGRIFF"))
	var rg := Control.new(); rg.custom_minimum_size = Vector2(0, 8); right.add_child(rg)
	var play := _arena_button("ANSTOSS  ›", _start, true, 40)
	play.custom_minimum_size = Vector2(380, 80)
	right.add_child(play)
	body.add_child(right)
	col.add_child(body)
	var gap3 := Control.new(); gap3.custom_minimum_size = Vector2(0, 12); col.add_child(gap3)
	col.add_child(_txt("‹ ›  VEREIN WÄHLEN        ZEILE TIPPEN  WERT ÄNDERN", F_BOLD, 15, Color(C_MUTED, 0.8)))
	add_child(root)
	menu = root
	_refresh_menu()

func _start() -> void:
	sim.settings.home = home_i
	sim.settings.away = away_i
	sim.settings.diff = diff_i
	sim.settings.mins = [2, 4, 6, 10, 50][mins_i]
	sim.settings.tdef = ["zone", "man", "press"][def_i]
	sim.settings.tatt = ["rombo", "square"][att_i]
	paused = false
	game.start_game()

func _menu_column(kicker: String, title: String) -> Array:
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 10); v.custom_minimum_size = Vector2(420, 0)
	v.add_child(_txt(kicker, F_BOLD, 18, C_VOLT))
	var t := _txt(title, F_DISPLAY, 64); t.add_theme_constant_override("line_spacing", -14); v.add_child(t)
	return [v, t]

func _build_pause() -> void:
	var r = _menu_column("SPIEL UNTERBROCHEN", "PAUSE")
	var v: VBoxContainer = r[0]
	var g := Control.new(); g.custom_minimum_size = Vector2(0, 6); v.add_child(g)
	for it in [["WEITERSPIELEN", toggle_pause, true], ["NEU STARTEN", func(): paused = false; game.start_game(), false], ["HAUPTMENÜ", func(): paused = false; show_menu(), false]]:
		var b := _arena_button(it[0], it[1], it[2], 28); b.custom_minimum_size = Vector2(420, 62); b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		v.add_child(b)
	pause_box = _overlay_screen(v)
	pause_box.visible = false

func _build_end() -> void:
	var r = _menu_column("ABPFIFF", "SIEG")
	var v: VBoxContainer = r[0]
	end_title = r[1]
	end_score = _txt("0 : 0", F_DISPLAY, 44)
	v.add_child(end_score)
	end_stats = _txt("", F_BOLD, 20, C_MUTED)
	v.add_child(end_stats)
	var g := Control.new(); g.custom_minimum_size = Vector2(0, 6); v.add_child(g)
	for it in [["NOCHMAL SPIELEN", func(): game.start_game(), true], ["HAUPTMENÜ", show_menu, false]]:
		var b := _arena_button(it[0], it[1], it[2], 28); b.custom_minimum_size = Vector2(420, 62); b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		v.add_child(b)
	end_box = _overlay_screen(v)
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
	info_lbl = _txt("", F_BOLD, 18)
	info_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	info_lbl.position = Vector2(22, 68)
	# Nur bei Bedarf eingeblendet (Teamfouls ab 3, 45-s-Uhr in den letzten 10 s, Unterzahl) – als dunkle TV-Plakette
	var isb := _skew_box(Color(0.04, 0.05, 0.07, 0.88), C_VOLT, 4, 0, 6)
	info_lbl.add_theme_stylebox_override("normal", isb)
	info_lbl.add_theme_color_override("font_color", Color("#f8fafc"))
	hud.add_child(info_lbl)
	big_lbl = _label("", 104, C_VOLT)
	big_lbl.set_anchors_preset(Control.PRESET_CENTER); big_lbl.position = Vector2(-500, -110); big_lbl.custom_minimum_size = Vector2(1000, 0)
	hud.add_child(big_lbl)
	sub_lbl = _label("", 24)
	sub_lbl.set_anchors_preset(Control.PRESET_CENTER); sub_lbl.position = Vector2(-500, 10); sub_lbl.custom_minimum_size = Vector2(1000, 0)
	sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hud.add_child(sub_lbl)
	var pb = _arena_button("II", toggle_pause, false, 26)
	pb.set_anchors_preset(Control.PRESET_TOP_RIGHT); pb.position = Vector2(-92, 14); pb.custom_minimum_size = Vector2(70, 48)
	hud.add_child(pb)

func _sb(c: Color, r := 0) -> StyleBoxFlat:
	var b := StyleBoxFlat.new(); b.bg_color = c; b.set_corner_radius_all(r)
	b.content_margin_left = 10; b.content_margin_right = 10; b.content_margin_top = 2; b.content_margin_bottom = 2
	return b

func _bug_lbl(t: String, size: int, col := Color.WHITE, bg = null) -> Label:
	var l := Label.new(); l.text = t
	l.add_theme_font_override("font", F_DISPLAY)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if bg != null: l.add_theme_stylebox_override("normal", _sb(bg))
	return l

## Spielstand-Balken oben links wie bei TV-Übertragungen
func _build_bug() -> void:
	bug = PanelContainer.new(); bug.position = Vector2(18, 14)
	var pb := _sb(Color(0.035, 0.04, 0.055, 0.94), 0); pb.skew = SKEW; pb.content_margin_left = 6; pb.content_margin_right = 6; pb.content_margin_top = 0; pb.content_margin_bottom = 0
	pb.shadow_color = Color(0, 0, 0, 0.45); pb.shadow_size = 6
	bug.add_theme_stylebox_override("panel", pb)
	var hb := HBoxContainer.new(); hb.add_theme_constant_override("separation", 0); bug.add_child(hb)
	bug_hc = ColorRect.new(); bug_hc.custom_minimum_size = Vector2(8, 44); hb.add_child(bug_hc)
	bug_h = _bug_lbl("HOM", 28); bug_h.custom_minimum_size = Vector2(78, 44); hb.add_child(bug_h)
	bug_hs = _bug_lbl("0", 32, Color.WHITE, Color(1, 1, 1, 0.1)); bug_hs.custom_minimum_size = Vector2(44, 44); hb.add_child(bug_hs)
	bug_as = _bug_lbl("0", 32, Color.WHITE, Color(1, 1, 1, 0.1)); bug_as.custom_minimum_size = Vector2(44, 44); hb.add_child(bug_as)
	bug_a = _bug_lbl("AWY", 28); bug_a.custom_minimum_size = Vector2(78, 44); hb.add_child(bug_a)
	bug_ac = ColorRect.new(); bug_ac.custom_minimum_size = Vector2(8, 44); hb.add_child(bug_ac)
	bug_clk = _bug_lbl("1. HZ 0:00", 24, Color("#0a0c10"), C_VOLT); bug_clk.custom_minimum_size = Vector2(132, 44); hb.add_child(bug_clk)
	hud.add_child(bug)

## Bauchbinde unten (Tor, Karten): Band in Vereinsfarbe, schiebt sich von links ein
func _build_lower_third() -> void:
	lt = PanelContainer.new()
	var pb := _sb(Color(0.035, 0.04, 0.055, 0.95), 0); pb.skew = SKEW; pb.content_margin_left = 10; pb.content_margin_right = 30
	lt.add_theme_stylebox_override("panel", pb)
	var hb := HBoxContainer.new(); hb.add_theme_constant_override("separation", 16); lt.add_child(hb)
	lt_bar = ColorRect.new(); lt_bar.custom_minimum_size = Vector2(14, 78); hb.add_child(lt_bar)
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", -4); hb.add_child(vb)
	lt_title = _bug_lbl("", 44); lt_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT; vb.add_child(lt_title)
	lt_sub = _bug_lbl("", 22, C_MUTED); lt_sub.add_theme_font_override("font", F_BOLD); lt_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT; vb.add_child(lt_sub)
	lt.visible = false
	hud.add_child(lt)

var lt_d := 3.4
func lower_third(title: String, sub: String, col: Color, d := 3.4) -> void:
	lt_title.text = title; lt_sub.text = sub; lt_bar.color = col
	lt_t = d; lt_d = d; lt.visible = true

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
	end_title.text = "SIEG" if s[0] > s[1] else ("NIEDERLAGE" if s[0] < s[1] else "UNENTSCHIEDEN")
	end_title.add_theme_color_override("font_color", C_VOLT if s[0] > s[1] else C_TEXT)
	end_score.text = "%s   %d : %d   %s" % [sim.team(0).id, s[0], s[1], sim.team(1).id]
	if d.get("so") != null:
		var w = 0 if d.so[0] > d.so[1] else 1
		end_title.text = "SIEG NACH PENALTYS" if w == 0 else "NIEDERLAGE NACH PENALTYS"
		end_title.add_theme_color_override("font_color", C_VOLT if w == 0 else C_TEXT)
		end_score.text += "\nn. P. %d : %d" % [d.so[0], d.so[1]]
	elif d.get("period", 2) > 2: end_score.text += "\nn. V."
	end_stats.text = ("SCHÜSSE AUFS TOR   %d : %d" % [d.shots[0], d.shots[1]]) if d.has("shots") else ""
	end_box.visible = true; hud.visible = false
	game.touch.enabled = false

func big(t: String, sub: String, d := 2.4) -> void:
	big_lbl.text = t; sub_lbl.text = sub; big_t = d

func goal(t: int, scorer) -> void:
	var who = ""
	if scorer != null: who = "#" + str(scorer.num) + " " + scorer.name
	lower_third("TOR  ·  " + sim.team(t).name.to_upper(), (who + "     " if who != "" else "") + "%s %d : %d %s" % [sim.team(0).id, sim.score[0], sim.score[1], sim.team(1).id], Color(sim.team(t).c1))

func popup(pos: Vector3, text: String, col: String) -> void:
	var l = _txt(text.to_upper(), F_DISPLAY, 30, Color(col), HORIZONTAL_ALIGNMENT_CENTER)
	l.add_theme_color_override("font_outline_color", Color("#0a0c10")); l.add_theme_constant_override("outline_size", 6)
	hud.add_child(l)   # gehört zum HUD -> verschwindet mit Pause-/Endbildschirm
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
			if sim.team_fouls[k] >= 3 or sim.direct_next(k):
				parts.append("TEAMFOULS %s  %d" % [sim.team(k).id, sim.team_fouls[k]] + ("  ! NÄCHSTES = DIREKTER" if sim.direct_next(k) else ""))
		for k in 2:
			if not sim.inf[k].is_empty():
				parts.append("%s UNTERZAHL %ds" % [sim.team(k).id, ceil(sim.inf[k][0])] + (" (+%d)" % (sim.inf[k].size() - 1) if sim.inf[k].size() > 1 else ""))
		if sim.so == null and sim.poss_team >= 0:
			var left = int(max(0, 45 - sim.poss_t))
			if left <= 10: parts.append("ANGRIFFSZEIT %d" % left)
			if sim.dz_on:
				var dz = int(max(0.0, sim.dz_lim - sim.dz_t) + 0.99)
				if dz <= 4: parts.append("EIGENE HÄLFTE  %d" % dz)
		info_lbl.text = "     ".join(parts)
		info_lbl.visible = parts.size() > 0
	big_t -= dt
	big_lbl.visible = big_t > 0; sub_lbl.visible = big_t > 0
	# Bauchbinde einschieben / ausblenden
	if lt_t > 0:
		lt_t -= dt
		var vs := get_viewport_rect().size
		var slide: float = clamp((lt_d - lt_t) / 0.35, 0.0, 1.0) if lt_t > 0.4 else clamp(lt_t / 0.4, 0.0, 1.0)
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
