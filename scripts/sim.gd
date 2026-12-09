extends Node
## Spielsimulation (aus der Web-Version portiert): Bewegung, Physik, KI-Taktik, Tricks, Regeln.
## 2D-Ebene: x = Länge 0..W, y = Breite 0..H. Höhe des Balls: ball.h. Darstellung macht arena.gd.

signal event(kind: String, data: Dictionary)   # popup, sfx, goal, whistle, end, banner, sub

const TeamsDB = preload("res://scripts/teams.gd")
const W := 40.0
const H := 20.0
const CR := 3.0
const GL := 3.0
const GW := 1.70      # Torbreite (Regelmaß)
const GD := 0.92      # Tortiefe
const GH := 1.05      # Torhöhe
const BR := 0.05      # Ball-Radius in der Simulation (etwas größer als echt, für stabile Kollision)
const TK = {"poke": {"dur": 0.34, "cd": 0.6}, "sweep": {"dur": 0.42, "cd": 0.75}}
const CHARGE_T = {"slap": 1.0, "wrist": 0.8, "pass": 0.7}
const DIFF = {"oppSpeed": [5.9, 6.7, 7.4], "oppErr": [0.95, 0.6, 0.32], "oppShot": [15, 18, 21], "oppGk": [3.6, 4.7, 5.8], "oppReact": [4.0, 6.5, 9.5], "shootRate": [0.9, 1.3, 1.8]}
const TRICK_NAMES = {"fake": "SCHUSSFINTE!", "drag": "ZIEHER!", "spin": "PIROUETTE!", "tunnel": "TUNNEL!", "chip": "LUPFER!", "wrap": "BAUERNTRICK!"}

class P:
	var team := 0
	var num := 0
	var role := 0
	var is_goalie := false
	var name := ""
	var sq = null            # Kader-Eintrag (Dictionary mit energy)
	var x := 0.0
	var y := 0.0
	var vx := 0.0
	var vy := 0.0
	var fx := 1.0
	var fy := 0.0
	var r := 0.45
	var pickup_cd := 0.0
	var hold_time := 0.0
	var max_s := 7.0
	var base_max_s := 7.0
	var react := 7.0
	var ty := 10.0
	var look := false
	var watch := false        # Abwehr ohne Ball: Blick zum Ball, auch wenn man rückwärts/seitlich fährt
	var effort := 0.0
	var brake := 0.0
	var lat_a := 0.0
	var bf := 0.0            # Torwart: unten (Knie am Boden bzw. Pantalla)
	var bf_dy := 0.0         # Torwart: seitlicher Versatz des erwarteten Schusses (Pantalla zu dieser Seite, wenn > 0,3 m)
	var bf_dx := 0.0
	var bf_h := 0.3          # Torwart: erwartete Ballhöhe am Tor (für hohe/flache Parade)
	var hand := 1
	var carry := 1.0         # +1 Vorhand, -1 Rückhand
	var tk := -1.0
	var tk_kind := "poke"
	var tk_cd := 0.0
	var tk_done := false
	var tkfx := 1.0
	var tkfy := 0.0
	var tkh := 1
	var stamina := 1.0
	var sprinting := false
	var tackling := false
	var trick_cd := 0.0
	var fake_t := 0.0
	var fb_t := 0.0          # Doppel-Bremsung (Finte): Bremsen zur einen, dann zur anderen Seite
	var fb_side := 1.0
	var spin_t := 0.0
	var spin_dir := 1
	var tunnel_t := 0.0
	var tunnel_run := 0.0
	var wrap_t := 0.0
	var wrap_side := 1
	var bite_t := 0.0
	var bite_side := 1
	var cut_t := 0.0
	var save_t := 0.0
	var pass_at := 0.0
	var tgx = null
	var tgy := 0.0
	var ot = null            # Direktabnahme {type, t}
	var blues := 0
	var out := false
	var pk_lock := false
	var pk_t := 0.0
	var swing_count := 0     # zählt Schüsse (für Animation)
	var swing_type := "wrist"
	var wind = null          # Ausholen vor einem KI-Schuss: {t, dur, type, args}
	var wind_dur := 0.0
	var ds = null            # Abschwung: Schläger ist unterwegs zum Ball, der Ball fliegt erst beim Treffen {t, dur, type, args}
	var ds_count := 0        # zählt Abschwünge (für Animation)

class Ball:
	var x := 20.0
	var y := 10.0
	var vx := 0.0
	var vy := 0.0
	var h := 0.0
	var vh := 0.0
	var px = null
	var owner = null
	var pass_target = null
	var last_touch = null
	var defl = null          # zuletzt mit Körper/Rollschuh abgefälscht (Art. 7.3a)
	var lift = null          # mit dem Schläger gespielt: {p, x, y} – für die 1,50-m-Regel (Art. 6.3)

# ---------- Zustand ----------
var settings = {"home": 0, "away": 1, "diff": 1, "mins": 4, "tdef": "zone", "tatt": "rombo", "auto_sub": true}
var players: Array = []
var slots: Array = []
var squads = [[], []]
var ball := Ball.new()
var score = [0, 0]
var shots = [0, 0]
var time_left := 240.0
var state := "menu"
var state_t := 0.0
var controlled = null
var overtime := false
var golden_done := false
var charging := false
var charge_t := 0.0
var charge_type := "slap"
var pending_shot = null
var switch_t := 0.0
var chaser = [null, null]
var tbs = [null, null]
var team_fouls = [0, 0]
var sin_bin: Array = []
var set_text := ""
var set_sub := ""
var poss_team := -1
var poss_t := 0.0
var pk_shooter = null
var sub_t = [0.0, 0.0]
var last_score_team := 0
var ai_all := false          # Test: KI steuert auch den eigenen Spieler
var move_vec := Vector2.ZERO # Eingabe (Feldkoordinaten), Länge 0..1
var sprint_key := false
var backhand_key := false

# ---------- Regelwerk (World Skate Rink Hockey Rules 2026) ----------
var swapped := false         # Seitenwechsel nach jeder Halbzeit (Art. 3/32)
var period := 1              # 1, 2 = Halbzeiten · 3, 4 = Verlängerung (Art. 32.4)
var half_len := 120.0
var next_period := 1
var so = null                # Penaltyschießen (Art. 32.6–32.22)
var inf = [[], []]           # Unterzahl-Zeiten je Team, nacheinander abzusitzen (Art. 31.8)
var warn45 := false          # Schiri hebt beide Arme: noch 5 s Angriffszeit (Art. 10.4)
var dz_t := 0.0              # Zeit mit Ball in der eigenen Hälfte (Art. 4.2)
var dz_lim := 10.0
var dz_next := 10.0
var dz_on := false
var no_direct = null         # Anstoß / indirekter Freistoß: direktes Tor zählt nicht (Art. 7.3b)
var fh_taker = null          # Ausführender eines indirekten Freistoßes
var fh_block = null          # darf den Ball erst wieder spielen, wenn ein anderer ihn berührt hat (Art. 27.2f)
var adv = null               # laufender Vorteil (Art. 26)
var pz_t := {}               # Zeit eines Angreifers ohne Ball im Torwartschutzraum (Art. 15.1o)
var last_call := ""          # letzte Entscheidung (für Tests)

func team(t: int) -> Dictionary: return TeamsDB.TEAMS[settings.home if t == 0 else settings.away]
func team_dir(t: int) -> float:
	var d := 1.0 if t == 0 else -1.0
	return -d if swapped else d
func own_goal_x(t: int) -> float: return GL if team_dir(t) > 0 else W - GL
func opp_goal_x(t: int) -> float: return W - GL if team_dir(t) > 0 else GL
func ref(kind: String, d := {}) -> void:
	d["kind"] = kind
	event.emit("ref", d)
static func hyp(a: float, b: float) -> float: return sqrt(a * a + b * b)
static var clock := 0.0          # Spielzeit statt Wanduhr: Ablauf hängt nicht von der Bildrate ab (gleicher Startwert -> gleiches Spiel)
static func now_s() -> float: return clock

func emit_popup(x: float, y: float, text: String, col: String) -> void:
	event.emit("popup", {"x": x, "y": y, "text": text, "col": col})
func sfx(name: String, v := 0.0) -> void:
	event.emit("sfx", {"name": name, "v": v})

# ---------- Kader ----------
func get_squad(ti: int) -> Array:
	var T = TeamsDB.TEAMS[ti]
	var out := []
	var i := 0
	for e in T.squad:
		out.append({"n": e[0], "num": e[1], "gk": e[2] == 1, "i": i, "energy": 1.0, "red": false, "susp": 0.0})
		i += 1
	return out

func make_player(t: int, num: int, role: int, gk: bool) -> P:
	var p := P.new()
	p.team = t; p.num = num; p.role = role; p.is_goalie = gk
	p.fx = team_dir(t); p.r = 0.40 if gk else 0.45
	p.hand = -1 if num % 3 == 0 else 1
	p.ty = H / 2
	return p

func start_match() -> void:
	var d: int = settings.diff
	players = []
	for t in [0, 1]:
		var ti: int = settings.home if t == 0 else settings.away
		var sq := get_squad(ti)
		squads[t] = sq
		var gks = sq.filter(func(e): return e.gk)
		var fs = sq.filter(func(e): return not e.gk)
		var ge = gks[0]
		var g := make_player(t, ge.num, -1, true)
		g.name = ge.n; g.sq = ge
		g.max_s = 4.8 if t == 0 else DIFF.oppGk[d]; g.base_max_s = g.max_s
		g.react = 7.0 if t == 0 else DIFF.oppReact[d]
		players.append(g)
		for i in 4:
			var fe = fs[i]
			var p := make_player(t, fe.num, i, false)
			p.name = fe.n; p.sq = fe
			p.max_s = 6.9 if t == 0 else DIFF.oppSpeed[d]; p.base_max_s = p.max_s
			players.append(p)
	score = [0, 0]; shots = [0, 0]
	half_len = settings.mins * 60.0 / 2.0; time_left = half_len; period = 1; swapped = false; so = null
	overtime = false; golden_done = false
	slots = players.duplicate(); team_fouls = [0, 0]; sin_bin = []; inf = [[], []]
	tbs = [null, null]
	reset_positions(1)   # Art. 5.3: die Gastmannschaft stößt in der 1. Halbzeit an
	event.emit("start", {})

func reset_positions(kt: int) -> void:
	pkd = null
	for p in players:
		var dir := team_dir(p.team)
		p.vx = 0; p.vy = 0; p.fx = dir; p.fy = 0; p.pickup_cd = 0; p.hold_time = 0
		p.sprinting = false; p.tk = -1; p.tk_cd = 0; p.stamina = 1.0; p.tgx = null
		if p.is_goalie:
			p.x = own_goal_x(p.team) + dir * 0.8; p.y = H / 2; p.ty = H / 2; continue
		if p.role == 0:
			p.x = (W / 2 - dir * 0.85) if p.team == kt else (W / 2 - dir * 4.3); p.y = H / 2
		elif p.role == 1:
			p.x = W / 2 - dir * 5; p.y = H * 0.72 if p.team == 0 else H * 0.28
		elif p.role == 3:
			p.x = W / 2 - dir * 5; p.y = H * 0.28 if p.team == 0 else H * 0.72
		else:
			p.x = W / 2 - dir * 10; p.y = H / 2
	ball.x = W / 2; ball.y = H / 2; ball.vx = 0; ball.vy = 0; ball.pass_target = null; ball.px = null; ball.h = 0; ball.vh = 0
	var kicker = _first_field(kt)
	ball.owner = kicker; ball.last_touch = kicker
	controlled = _first_field(0); charging = false; pending_shot = null
	release_pk()
	state = "kickoff"; state_t = 1.4; poss_team = kt; poss_t = 0
	# Art. 5.7: nach dem Anstoß 5 s, um den Ball in die Angriffshälfte zu bringen · Art. 7.3b: kein direktes Tor
	dz_on = false; dz_t = 0; dz_next = 5.0; warn45 = false; adv = null; pz_t = {}
	no_direct = {"team": kt, "taker": kicker, "what": "dem Anstoß"}; fh_taker = null; fh_block = null
	ball.defl = null; ball.lift = null

func _first_field(t: int):
	for p in players:
		if p.team == t and p.role == 0 and not p.is_goalie: return p
	for p in players:
		if p.team == t and not p.is_goalie: return p
	return null

# ---------- Eingabe (vom Spieler) ----------
func move_input() -> Dictionary:
	var m := move_vec.length()
	if m < 0.12: return {"x": 0.0, "y": 0.0, "m": 0.0}
	var v := move_vec
	if m > 1: v /= m; m = 1
	return {"x": v.x, "y": v.y, "m": m}

func on_shoot_down(type: String) -> void:
	if pk_input(type, true): return
	if state != "play" or controlled == null: return
	var p = controlled
	if ball.owner == p:
		if pending_shot != null and pending_shot.type == type:
			pending_shot = null; do_trick(p, "fake" if type == "slap" else "drag"); return
		if not charging: charging = true; charge_t = 0; charge_type = type
	else:
		if ball.owner == null:
			var dx = p.x - ball.x; var dy = p.y - ball.y; var d = hyp(dx, dy); var v = hyp(ball.vx, ball.vy)
			if (ball.pass_target == p and d < 14) or (d < 7 and v > 3 and (ball.vx * dx + ball.vy * dy) / max(d * v, 0.001) > 0.8):
				p.ot = {"type": type, "t": 1.4}; return
		var mi := move_input()
		if mi.m > 0.2: tackle(p, "poke" if type == "slap" else "sweep", mi.x, mi.y)
		else: tackle(p, "poke" if type == "slap" else "sweep")

func on_shoot_up(type: String) -> void:
	if pk_input(type, false): return
	if not charging or charge_type != type: return
	charging = false
	if state == "play" and ball.owner == controlled:
		var c = min(1.0, charge_t / CHARGE_T[type])
		if charge_t < 0.17: pending_shot = {"type": type, "c": c, "t": 0.22}
		else: user_shoot(c, type)

func on_pass() -> void:
	on_pass_down(); on_pass_up()

func on_cell(cell: int) -> void:
	pk_input("cell_%d" % cell, true)

## Pass halten = aufladen (härter, weiter), kurz tippen = Standardpass
func on_pass_down() -> void:
	if pk_input("pass", true): return
	if state != "play" or controlled == null: return
	if ball.owner == controlled and controlled == pk_shooter:
		emit_popup(controlled.x, controlled.y, "KEIN PASS BEIM STRAFSTOSS", "#facc15"); return
	if ball.owner == controlled:
		if not charging: charging = true; charge_t = 0; charge_type = "pass"
	else: switch_player()

func on_pass_up() -> void:
	if pk_input("pass", false): return
	if not charging or charge_type != "pass": return
	charging = false
	if state == "play" and ball.owner == controlled:
		user_pass(min(1.0, charge_t / CHARGE_T["pass"]) if charge_t >= 0.15 else -1.0)

func on_trick() -> void:
	if pk_input("trick", true): return
	if state == "play" and controlled != null and ball.owner == controlled: do_trick(controlled, "auto")

# ---------- Tacklings ----------
func tackle(p, kind: String, dx := 0.0, dy := 0.0) -> bool:
	if p.tk_cd > 0 or p.tk >= 0: return false
	var l = hyp(dx, dy)
	if not (l > 0.01):
		dx = ball.x - p.x; dy = ball.y - p.y; l = hyp(dx, dy)
		if l < 0.05: dx = p.fx; dy = p.fy; l = 1.0
	p.tkfx = dx / l; p.tkfy = dy / l; p.fx = p.tkfx; p.fy = p.tkfy
	var cr = (-p.tkfy) * (ball.x - p.x) + p.tkfx * (ball.y - p.y)
	p.tkh = -1 if cr < 0 else 1
	p.tk = 0; p.tk_kind = kind; p.tk_cd = TK[kind].cd; p.tk_done = false
	sfx("swoosh")
	return true

func blade_pos(p) -> Vector2:
	var u = p.tk / TK[p.tk_kind].dur
	var fx = p.tkfx; var fy = p.tkfy; var rx = -fy; var ry = fx
	var h = p.tkh if p.tk_kind == "sweep" else p.hand
	if p.tk_kind == "poke":
		var r = 0.8 + 0.75 * sin(min(1.0, u) * PI)
		return Vector2(p.x + fx * r + rx * 0.12 * h, p.y + fy * r + ry * 0.12 * h)
	var a = lerpf(1.0, -1.0, u) * h
	return Vector2(p.x + (fx * cos(a) + rx * sin(a)) * 1.05, p.y + (fy * cos(a) + ry * sin(a)) * 1.05)

func update_tackle(p, dt: float) -> void:
	p.tk_cd -= dt
	if p.tk < 0: return
	p.tk += dt
	var u = p.tk / TK[p.tk_kind].dur
	if u >= 1: p.tk = -1; return
	p.fx = p.tkfx; p.fy = p.tkfy
	if p.tk_done or u < 0.22 or u > 0.88 or state != "play": return
	var b := blade_pos(p)
	var o = ball.owner
	var d = hyp(ball.x - b.x, ball.y - b.y)
	if o != null and o.team != p.team and not o.is_goalie:
		if o.spin_t > 0: return
		if d < 0.42:
			p.tk_done = true; o.pickup_cd = 0.6
			if randf() < (0.6 if p.tk_kind == "sweep" else 0.4): take(p)
			else:
				ball.owner = null
				var dx = ball.x - o.x; var dy = ball.y - o.y; var l = max(hyp(dx, dy), 0.001)
				ball.vx = dx / l * 5 + p.fx * 2; ball.vy = dy / l * 5 + p.fy * 2; ball.last_touch = p; touched(p); ball.defl = null; ball.lift = null
			sfx("steal")
			if p.team == 0: emit_popup(p.x, p.y, "GESTOCHERT!" if p.tk_kind == "poke" else "GEFEGT!", "#4ade80")
		elif p.tk_kind == "poke" and d > 0.75 and hyp(o.x - b.x, o.y - b.y) < o.r + 0.05:
			p.tk_done = true
			if randf() < 0.06:
				emit_popup(p.x, p.y, "STOCKSCHLAG", "#ef476f")
				call_foul(p, o, "blue" if randf() < 0.25 else "minor")
	elif o == null and d < 0.45 and ball.h < 0.5 and p.pickup_cd <= 0 and p != fh_block:
		p.tk_done = true; take(p)

# ---------- Tricks ----------
func nearest_opp(p) -> Array:
	var b = null; var bd := 99.0
	for q in players:
		if q.team == p.team or q.is_goalie: continue
		var d = hyp(q.x - p.x, q.y - p.y)
		if d < bd: bd = d; b = q
	return [b, bd]

func _opp_goalie(t: int):
	for g in players:
		if g.is_goalie and g.team != t: return g
	return null

func do_trick(p, kind: String) -> bool:
	if p == null or ball.owner != p or state != "play" or p.trick_cd > 0: return false
	var t = p.team; var dir = team_dir(t); var gx = opp_goal_x(t); var gy = H / 2
	var front = (gx - p.x) * dir
	var no = nearest_opp(p); var q = no[0]; var dq = no[1]
	var gk = _opp_goalie(t)
	if kind == "auto":
		if front < 1.6 and abs(p.y - gy) < 5.5: kind = "wrap"
		elif front < 7.5 and abs(p.y - gy) < 4.5 and gk != null and (gk.bf > 0.5 or randf() < 0.5): kind = "chip"
		elif q != null and dq < 2.6:
			var ahead = ((q.x - p.x) * p.fx + (q.y - p.y) * p.fy) / max(dq, 0.001) > 0.3
			kind = "tunnel" if ahead and randf() < 0.5 else "spin"
		else: kind = "spin"
	p.trick_cd = 0.5 if kind == "fake" or kind == "drag" else 0.9
	if p == controlled: charging = false
	var perpx = -p.fy; var perpy = p.fx
	var side := 1
	if q != null:
		var s = perpx * (p.x - q.x) + perpy * (p.y - q.y)
		side = 1 if s >= 0 else -1
	match kind:
		"fake":
			p.fake_t = 0.42; _fool(p, 4.0, 0.75); sfx("swoosh")
		"drag":
			p.carry = -1.0 if p.carry > 0 else 1.0
			p.vx += perpx * side * 3.4; p.vy += perpy * side * 3.4; _fool(p, 3.0, 0.7); sfx("swoosh")
		"spin":
			p.spin_t = 0.5; p.spin_dir = side
			p.vx += p.fx * 1.6 + perpx * side * 2.6; p.vy += p.fy * 1.6 + perpy * side * 2.6; sfx("swoosh")
		"tunnel":
			if q == null: p.trick_cd = 0; return do_trick(p, "spin")
			var ok = randf() < 0.72 - min(0.25, hyp(q.vx, q.vy) * 0.04)
			var ux = q.x - p.x; var uy = q.y - p.y; var l = max(hyp(ux, uy), 0.001); ux /= l; uy /= l
			ball.owner = null; ball.x = p.x + ux * (p.r + 0.25); ball.y = p.y + uy * (p.r + 0.25); ball.px = ball.x
			ball.vx = ux * 6.5; ball.vy = uy * 6.5; ball.h = 0; ball.vh = 0; ball.pass_target = p; ball.last_touch = p; touched(p); ball.defl = null; ball.lift = null
			p.pickup_cd = 0.2; p.tunnel_run = 0.9
			p.vx += perpx * side * 2.4 + ux * 2; p.vy += perpy * side * 2.4 + uy * 2
			if ok: q.tunnel_t = 0.45; q.pickup_cd = 0.9; q.bite_t = 0.6
			sfx("hit", 8)
		"chip":
			var ty = gy + (randf() - 0.5) * 1.0; var dx = gx - p.x; var dy = ty - p.y; var D = max(hyp(dx, dy), 0.001); var v = 9.0
			var gd = max(0.8, hyp(gk.x - p.x, gk.y - p.y)) if gk != null else max(0.8, D - 0.8)
			var t1 = gd / v
			var vh = min((0.85 + 4.9 * t1 * t1) / t1, 5.3)
			shoot(p, dx / D, dy / D, v, "wrist", vh); shots[t] += 1; warn45 = false
		"wrap":
			p.wrap_t = 0.55; p.wrap_side = 1 if p.y >= gy else -1
			if gk != null and randf() < 0.5: gk.bite_t = 0.3; gk.bite_side = -p.wrap_side
			sfx("swoosh")
	emit_popup(p.x, p.y, TRICK_NAMES[kind], "#c084fc")
	return true

func _fool(p, r: float, base: float) -> void:
	for o in players:
		if o.team == p.team: continue
		var d = hyp(o.x - p.x, o.y - p.y)
		if (d < 14 if o.is_goalie else d < r) and randf() < (base * 0.85 if o.is_goalie else base):
			o.bite_t = 0.55 if o.is_goalie else 0.45; o.bite_side = -1 if randf() < 0.5 else 1

func update_tricks(p, dt: float) -> void:
	if p.trick_cd > 0: p.trick_cd -= dt
	if p.fake_t > 0: p.fake_t -= dt
	if p.tunnel_t > 0: p.tunnel_t -= dt
	if p.spin_t > 0:
		p.spin_t -= dt
		var a = p.spin_dir * TAU / 0.5 * dt; var c = cos(a); var s = sin(a)
		var fx = p.fx * c - p.fy * s; var fy = p.fx * s + p.fy * c; p.fx = fx; p.fy = fy
	if p.tunnel_run > 0:
		p.tunnel_run -= dt
		if ball.owner != null: p.tunnel_run = 0
		else:
			var lx = ball.x + ball.vx * 0.25; var ly = ball.y + ball.vy * 0.25
			var dx = lx - p.x; var dy = ly - p.y; var d = max(hyp(dx, dy), 0.001); var sp = p.max_s * 1.15
			skate_to(p, dx / d * sp, dy / d * sp, dt, sp)
	if p.wrap_t > 0:
		p.wrap_t -= dt
		if ball.owner != p: p.wrap_t = 0; return
		var t = p.team; var dir = team_dir(t); var gx = opp_goal_x(t); var gy = H / 2
		var tx = gx - dir * 0.95; var ty = gy + p.wrap_side * (GW / 2 + 0.3)
		var dx = tx - p.x; var dy = ty - p.y; var d = hyp(dx, dy)
		if d > 0.35 and p.wrap_t > 0.05:
			skate_to(p, dx / d * p.max_s * 1.1, dy / d * p.max_s * 1.1, dt, p.max_s * 1.1)
		else:
			p.wrap_t = 0
			var sy = gy + p.wrap_side * (GW / 2 - 0.25); var ax = gx - p.x; var ay = sy - p.y; var l = max(hyp(ax, ay), 0.001)
			shoot(p, ax / l, ay / l, 13, "wrist", 0.25); shots[t] += 1; warn45 = false

# ---------- Aktionen ----------
func set_controlled(p) -> void:
	if controlled != p: controlled = p; charging = false
	switch_t = 0.8

## Abschwung-Dauer bis zum Treffpunkt (Zeitlupenvideo Rollhockey-Schlagschuss: Schläger braucht vom höchsten Punkt
## bis zum Ball rund 0,1 s). Erst dann verlässt der Ball den Schläger.
const DS_T = {"slap": 0.1, "wrist": 0.08, "pass": 0.06}

func shoot(p, dx: float, dy: float, sp: float, type := "", vh = null) -> void:
	if p.ds != null: return
	if p.is_goalie or not DS_ON:
		_shoot_now(p, dx, dy, sp, type, vh); return
	var ty = type if type != "" else ("slap" if sp > 17 else "wrist")
	p.ds = {"t": 0.0, "dur": DS_T.get(ty, 0.08), "type": ty, "args": [dx, dy, sp, type, vh]}
	p.swing_type = ty; p.ds_count += 1; p.fx = dx; p.fy = dy

var DS_ON := true

func _shoot_now(p, dx: float, dy: float, sp: float, type := "", vh = null) -> void:
	if p.sq != null: sp *= 0.84 + 0.16 * min(1.0, p.sq.energy / 0.5)
	ball.owner = null
	ball.x = p.x + dx * (p.r + 0.3); ball.y = p.y + dy * (p.r + 0.3)
	ball.vx = dx * sp + p.vx * 0.25; ball.vy = dy * sp + p.vy * 0.25
	p.pickup_cd = 0.3; p.fx = dx; p.fy = dy; ball.last_touch = p; ball.pass_target = null
	touched(p)
	if p == fh_taker: fh_block = p; fh_taker = null
	ball.defl = null; ball.lift = null if p.is_goalie else {"p": p, "x": p.x + dx * (p.r + 0.3), "y": p.y + dy * (p.r + 0.3)}
	p.swing_count += 1; p.swing_type = type if type != "" else ("slap" if sp > 17 else "wrist")
	ball.h = 0.05; ball.vh = vh if vh != null else (0.4 if sp > 12 else 0.0); p.tk = -1
	sfx("hit", sp)

func pressure_on(p) -> float:
	var d := 9.0
	for q in players:
		if q.team == p.team or q.is_goalie: continue
		d = min(d, hyp(q.x - p.x, q.y - p.y) - q.r - p.r)
	return pow(clamp((3.2 - d) / 2.8, 0.0, 1.0), 0.8)

func is_backhand(p) -> bool: return p.carry < -0.15

## Schussrichtung inkl. Zielhilfe – dieselbe Rechnung zeigt der Zielpfeil an. z = 1, wenn die Richtung aufs Tor geht
func shot_aim(p) -> Vector3:
	var dx = p.fx; var dy = p.fy
	var mi := move_input()
	if mi.m > 0.2: dx = mi.x / mi.m; dy = mi.y / mi.m
	var t = p.team; var gx = opp_goal_x(t); var gy = H / 2; var dir = team_dir(t)
	var on_goal := 0.0
	if dx * dir > 0.25 and (gx - p.x) * dir > 0.5 and (gx - p.x) * dir < 22:
		var tt = (gx - p.x) / dx; var y_hit = p.y + dy * tt
		if abs(y_hit - gy) < GW * 1.6:   # Zielhilfe aufs Tor
			var yT = clamp(y_hit, gy - GW / 2 + 0.22, gy + GW / 2 - 0.22)
			var ax = gx - p.x; var ay = yT - p.y; var al = hyp(ax, ay); dx = ax / al; dy = ay / al
			on_goal = 1.0
	return Vector3(dx, dy, on_goal)

## Wen der Pass gerade treffen würde (für den Pfeil und user_pass)
func pass_pick(p):
	var fx = p.fx; var fy = p.fy
	var mi := move_input()
	if mi.m > 0.25: fx = mi.x / mi.m; fy = mi.y / mi.m
	var best = null; var bs := -9.0
	for m in players:
		if m.team != p.team or m.is_goalie or m == p: continue
		var dx = m.x - p.x; var dy = m.y - p.y; var d = max(hyp(dx, dy), 0.001)
		var s = (dx * fx + dy * fy) / d - d * 0.012
		if s > bs: bs = s; best = m
	return best

func user_shoot(c: float, type: String, ot := 0.0) -> void:
	var p = controlled
	var t = p.team
	var aim := shot_aim(p); var dx = aim.x; var dy = aim.y
	var slap = type == "slap"; var bh = is_backhand(p)
	var pr = pressure_on(p)
	var spd = ((13 + 15 * c if slap else 9 + 12 * c) * (0.82 if bh else 1.0) + (min(5.0, ot * 0.3) if ot > 0 else 0.0)) * (1 - 0.12 * pr)
	if ot > 0: emit_popup(p.x, p.y, "DIREKTABNAHME!", "#ffd60a")
	elif bh: emit_popup(p.x, p.y, "RÜCKHAND", "#c084fc")
	var err = ((0.015 + 0.06 * c if slap else 0.012) + pr * (0.22 if slap else 0.17)) * (randf() * 2 - 1)
	if pr > 0.55: emit_popup(p.x, p.y - 0.6, "UNTER DRUCK", "#fb923c")
	var ca = cos(err); var sa = sin(err)
	var ndx = dx * ca - dy * sa; var ndy = dx * sa + dy * ca
	var vh = (0.25 + 2.3 * c * c * (0.6 + 0.4 * randf())) if slap else (1.4 + 3.8 * c) * (1 + (randf() - 0.3) * 0.5 * pr)
	shoot(p, ndx, ndy, spd, "slap" if slap else "wrist", vh); shots[t] += 1; warn45 = false
	if c > 0.6: emit_popup(p.x, p.y, str(roundi(spd * 3.6)) + " km/h", "#ffd60a" if slap else "#4cc9f0")

func user_pass(c := -1.0) -> void:
	var p = controlled
	var best = pass_pick(p)
	if best != null:
		do_pass(p, best, c); set_controlled(best)
		if c > 0.75: emit_popup(p.x, p.y, "HARTER PASS", "#5ad1ff")

func do_pass(p, m, c := -1.0) -> void:
	var B = tbs[p.team]
	if B != null and B.phase == "Angriff" and randf() < 0.6: p.cut_t = 1.7
	var lx = m.x + m.vx * 0.35; var ly = m.y + m.vy * 0.35
	var dx = lx - p.x; var dy = ly - p.y; var d = max(hyp(dx, dy), 0.001)
	var spd = clamp(7 + d * 1.0, 9.0, 18.0)
	if c >= 0: spd = clamp(spd * (0.62 + 0.75 * c), 6.0, 25.0)   # aufgeladen: von weichem Querpass bis Strich
	shoot(p, dx / d, dy / d, spd, "pass")
	if p.ds != null: p.ds["pt"] = m      # Ball fliegt erst beim Treffen; Ziel dann setzen
	else: ball.pass_target = m

func switch_player() -> void:
	var best = null; var bd := 1e9
	for m in players:
		if m.team != 0 or m.is_goalie or m == controlled: continue
		var d = hyp(m.x - ball.x, m.y - ball.y)
		if d < bd: bd = d; best = m
	if best != null: set_controlled(best); sfx("tick")

func take(p) -> void:
	ball.owner = p; p.hold_time = 0; ball.pass_target = null; ball.last_touch = p
	touched(p); ball.defl = null; ball.lift = null
	if p.team == 0 and p != controlled: set_controlled(p)
	sfx("tick")

# ---------- Rollschuh-Bewegung ----------
func skate_to(p, wx: float, wy: float, dt: float, max_s: float) -> void:
	var v = hyp(p.vx, p.vy); var wm = hyp(wx, wy)
	var eff := 0.0; var brk := 0.0; var lat := 0.0
	if wm < 0.15:
		var dec = min(v, 1.0 * dt)           # Rollen laufen frei aus (kaum Rollwiderstand)
		if v > 1e-4: p.vx -= p.vx / v * dec; p.vy -= p.vy / v * dec
	elif v < 0.9:
		var dvx = wx - p.vx; var dvy = wy - p.vy; var m = hyp(dvx, dvy); var l = 10 * dt
		if m > l: dvx *= l / m; dvy *= l / m
		p.vx += dvx; p.vy += dvy; eff = 1
	else:
		var ux = p.vx / v; var uy = p.vy / v
		var dvx = wx - p.vx; var dvy = wy - p.vy
		var par = dvx * ux + dvy * uy; var qx = dvx - par * ux; var qy = dvy - par * uy
		# Antritt bis ~7 m/s², oben heraus flacher; Seitbremsung ~0,85 g (Rollen haften auf Parkett)
		var acc_max = max(2.0, 7.0 - 4.8 * v / max(max_s, 0.1)); var brake_max := 8.5; var turn_max = 15.0 if v < 3.5 else 10.0
		if par > 0:
			var l = acc_max * dt; eff = min(1.0, par / l); par = min(par, l)
		else:
			# Kurve statt Vollbremsung: Zeigt der Wunsch nur zur Seite (bis ~110°), wird im Bogen gefahren und nur leicht
			# Tempo verloren. Gebremst (Seitbremsung) wird erst bei einer echten Wende. Vorher bremste jede 90°-Kurve voll.
			var wl = hyp(wx, wy); var cosang = (wx * ux + wy * uy) / max(wl, 0.001) if wl > 1.0 else -1.0
			var bk = clamp((-cosang - 0.35) / 0.4, 0.0, 1.0)
			var l = lerpf(2.2, brake_max, bk) * dt; brk = min(1.0, -par / l) * bk; par = max(par, -l)
		var qm = hyp(qx, qy); var ql = turn_max * dt
		if qm > ql: qx *= ql / qm; qy *= ql / qm
		p.vx += ux * par + qx; p.vy += uy * par + qy
		lat = (qx * (-p.fy) + qy * p.fx) / max(dt, 1e-3)
		if qm > ql * 0.6: eff = max(eff, 0.6)
		# Tempo halten heißt weiter abdrücken: wer schnell fahren will, gleitet nicht, sondern läuft weiter (vorher Einsatz 0 bei Höchsttempo)
		var want = hyp(wx, wy)
		if want > 3.0 and v > want * 0.85 and brk < 0.2: eff = max(eff, 0.55 if p.sprinting else 0.45)
	var k = min(1.0, dt * 6)
	p.effort += (eff - p.effort) * k; p.brake += (brk - p.brake) * k; p.lat_a += (lat - p.lat_a) * min(1.0, dt * 5)

func accel_to(p, vx: float, vy: float, acc: float, dt: float) -> void:
	var ax = vx - p.vx; var ay = vy - p.vy; var m = hyp(ax, ay); var l = acc * dt
	if m > l: ax *= l / m; ay *= l / m
	p.vx += ax; p.vy += ay

func steer_to(p, tx: float, ty: float, max_s: float, dt: float, acc := 16.0) -> void:
	var dx = tx - p.x; var dy = ty - p.y; var d = hyp(dx, dy); var vx := 0.0; var vy := 0.0
	if d > 0.05:
		var sp = max_s * min(1.0, d / (1.0 if p.is_goalie else 2.2)); vx = dx / d * sp; vy = dy / d * sp
	if p.is_goalie: accel_to(p, vx, vy, acc, dt)
	else: skate_to(p, vx, vy, dt, max_s)

static func seg_dist(px: float, py: float, ax: float, ay: float, bx: float, by: float) -> float:
	var abx = bx - ax; var aby = by - ay; var l = abx * abx + aby * aby
	if l == 0: l = 1
	var t = clamp(((px - ax) * abx + (py - ay) * aby) / l, 0.0, 1.0)
	return hyp(px - ax - abx * t, py - ay - aby * t)

# ---------- Mannschaftstaktik ----------
func team_tactic(t: int) -> Dictionary:
	if t == 0: return {"def": settings.tdef, "att": settings.tatt}
	var id: String = team(1).id
	var h := 0
	for c in id: h = (h * 31 + c.unicode_at(0)) % 997
	var def = ["zone", "man", "zone", "press", "man"][h % 5]
	var att = "rombo" if h % 2 else "square"
	var diff = score[t] - score[1 - t]
	var late = time_left < settings.mins * 60 * 0.3
	if late and diff < 0: def = "press"
	elif late and diff > 0: def = "zone"
	return {"def": def, "att": att}

func perm_best(ps: Array, sl: Array, cost: Callable) -> Array:
	var best := []; var bc := [1e9]
	var cur := []
	_perm_go(ps, sl, cost, 0, 0, 0.0, cur, best, bc)
	return best

func _perm_go(ps, sl, cost, k, used, acc, cur, best, bc) -> void:
	if acc >= bc[0]: return
	if k == ps.size():
		bc[0] = acc; best.clear(); best.append_array(cur); return
	for j in sl.size():
		if used & (1 << j): continue
		cur.append(j)
		_perm_go(ps, sl, cost, k + 1, used | (1 << j), acc + cost.call(ps[k], sl[j], j), cur, best, bc)
		cur.pop_back()

func team_brain(t: int, dt: float) -> void:
	if tbs[t] == null: tbs[t] = {"rot": 0, "rotT": 0.0, "won": 9.0, "lost": 9.0, "holder": -1, "mark": {}, "markT": 0.0, "cur": {}, "phase": "", "targets": {}, "hurry": false, "counter": false, "chaser": null, "tac": {}}
	var B = tbs[t]
	var dir = team_dir(t); var g = own_goal_x(t); var G = opp_goal_x(t); var cy = H / 2
	var mates = players.filter(func(q): return q.team == t and not q.is_goalie)
	var opps = players.filter(func(q): return q.team != t and not q.is_goalie)
	var o = ball.owner
	var holder = o.team if o != null else (ball.last_touch.team if ball.last_touch != null else -1)
	if holder != B.holder:
		if holder == t: B.won = 0.0
		elif holder >= 0: B.lost = 0.0
		B.holder = holder
	B.won += dt; B.lost += dt
	for q in mates:
		if q.cut_t > 0: q.cut_t -= dt
	var tac := team_tactic(t); B.tac = tac
	var T := {}; B.targets = T; B.hurry = false; B.counter = false; B.chaser = null; B.phase = ""
	var at = func(f, y): return [G - dir * f, y]
	var df = func(f, y): return [g + dir * f, y]
	var by = clamp(ball.y - cy, -H / 2, H / 2)
	var attacking = (o != null and o.team == t) or (o == null and holder == t and B.won < 1.2 and ball.pass_target != null and ball.pass_target.team == t)
	if attacking:
		var bF = (G - ball.x) * dir
		var ahead := 0
		for q in opps:
			if (G - q.x) * dir < bF - 0.5: ahead += 1
		B.counter = B.won < 3.5 and bF > 9 and ahead <= 1
		var sgn = 1.0 if by >= 0 else -1.0
		if B.counter:
			B.phase = "Konter"
			var off = mates.filter(func(q): return q != o)
			off.sort_custom(func(a, b): return (G - a.x) * dir < (G - b.x) * dir)
			for k in off.size():
				var tgt
				if k == 0: tgt = at.call(max(3.0, bF - 5), cy - sgn * 4.5)
				elif k == 1: tgt = at.call(max(5.0, bF - 1), cy + sgn * 3)
				else: tgt = at.call(min(bF + 7, 22.0), cy)
				T[off[k]] = tgt
			B.hurry = true
			return
		B.phase = "Angriff"
		var sl
		if mates.size() <= 3: sl = [at.call(11.0, cy), at.call(6.0, cy - 4.6), at.call(6.0, cy + 4.6)]
		elif tac.att == "square" or opps.size() < mates.size(): sl = [at.call(10.0, cy - 4), at.call(10.0, cy + 4), at.call(3.8, cy - 4.6), at.call(3.8, cy + 4.6)]
		else:
			var piv = at.call(-1.0, cy + (-1.3 if by > 0 else 1.3)) if B.rot % 3 == 2 else at.call(2.6, cy + (-1.4 if by > 0 else 1.4))
			sl = [at.call(11.5, cy), at.call(6.5, cy - 5.2), at.call(6.5, cy + 5.2), piv]
		for s2 in sl: s2[1] = clamp(s2[1] + by * 0.12, 2.0, H - 2)
		B.rotT += dt
		if B.rotT > 4.2: B.rotT = 0.0; B.rot += 1
		var pl = mates.duplicate()
		var rot = B.rot
		var asg = perm_best(pl, sl, func(q, s2, j):
			var d = hyp(q.x - s2[0], q.y - s2[1]); var pref = (q.role + rot) % sl.size()
			return d + (0.0 if q == o else (0.0 if j == pref else 3.5)) + (d * 2 if q == o else 0.0))
		var tsec = now_s()
		for k in pl.size():
			var q = pl[k]
			if k >= asg.size(): continue
			var tgt = sl[asg[k]].duplicate()
			if q.cut_t > 0: tgt = at.call(2.0, cy + (0.9 if q.y < cy else -0.9))
			var nq = null; var nd := 9.0
			for e in opps:
				var d = hyp(e.x - tgt[0], e.y - tgt[1])
				if d < nd: nd = d; nq = e
			if nq != null and nd < 1.8 and q != o:
				var ax = tgt[0] - nq.x; var ay = tgt[1] - nq.y; var l = max(hyp(ax, ay), 0.001)
				tgt[0] += ax / l * (1.9 - nd); tgt[1] += ay / l * (1.9 - nd)
			tgt[1] += sin(tsec / 0.9 + q.num) * 0.6
			T[q] = tgt
		return
	# ---------- Verteidigung ----------
	B.phase = "Abwehr"
	var b_own = (ball.x - g) * dir
	B.hurry = B.lost < 2.2 and b_own < 26
	var mode = tac.def
	if mates.size() != opps.size(): mode = "zone"
	if mode == "zone" or mates.size() < 3:
		var sl
		if mates.size() <= 3: sl = [df.call(6.5, cy + by * 0.3), df.call(3.0, cy - 2.4 + by * 0.15), df.call(3.0, cy + 2.4 + by * 0.15)]
		elif abs(by) < 3.2: sl = [df.call(8.0, cy + by * 0.3), df.call(5.2, cy - 4.3 + by * 0.25), df.call(5.2, cy + 4.3 + by * 0.25), df.call(2.4, cy + by * 0.2)]
		else: sl = [df.call(2.8, cy - 2.4 + by * 0.2), df.call(2.8, cy + 2.4 + by * 0.2), df.call(7.2, cy - 3.6 + by * 0.35), df.call(7.2, cy + 3.6 + by * 0.35)]
		var push = clamp(b_own - 12, 0.0, 10.0) * 0.55
		for s2 in sl: s2[0] += dir * push; s2[1] = clamp(s2[1], 1.5, H - 1.5)
		var pl = mates.duplicate()
		var asg = perm_best(pl, sl, func(q, s2, _j): return hyp(q.x - s2[0], q.y - s2[1]))
		for k in pl.size():
			if k < asg.size(): T[pl[k]] = sl[asg[k]]
		B.phase = "Dreieck" if mates.size() <= 3 else ("Raute" if abs(by) < 3.2 else "Quadrat")
		return
	# Manndeckung / Pressing
	B.markT -= dt
	var stale = false
	for q in B.mark.keys():
		if not mates.has(q) or not opps.has(B.mark[q]): stale = true
	if B.markT <= 0 or stale:
		B.markT = 1.0
		var old = B.mark
		var asg = perm_best(mates, opps, func(q, a, _j): return hyp(q.x - a.x, q.y - a.y) + (-2.0 if old.get(q) == a else 0.0))
		B.mark = {}
		for k in mates.size():
			if k < asg.size(): B.mark[mates[k]] = opps[asg[k]]
	var press = mode == "press"
	for q in B.mark.keys():
		var a = B.mark[q]
		if o != null and a == o and hyp(q.x - o.x, q.y - o.y) < 7: B.chaser = q
		var help = abs(a.y - ball.y) > 6 and a != o
		var ux = g + dir * 0.2 - a.x; var uy = cy - a.y; var l = max(hyp(ux, uy), 0.001); ux /= l; uy /= l
		var dd = 1.3 if press else (2.8 if help else 1.8)      # Abstand zum Gegenspieler (vorher klebten Paare aneinander)
		var tx = a.x + ux * dd; var ty = a.y + uy * dd
		if help: tx += (ball.x - tx) * 0.25; ty += (ball.y - ty) * 0.3
		if not press and (tx - g) * dir > 15: tx = g + dir * 15
		T[q] = [tx, ty]
	B.phase = "Pressing" if press else "Manndeckung"

func best_pass(p):
	var dir = team_dir(p.team); var best = null; var bs := -1e9
	for m in players:
		if m.team != p.team or m.is_goalie or m == p: continue
		var d = hyp(m.x - p.x, m.y - p.y)
		if d < 2.5 or d > 18: continue
		var clear := 9.0; var near := 9.0
		for q in players:
			if q.team == p.team or q.is_goalie: continue
			clear = min(clear, seg_dist(q.x, q.y, p.x, p.y, m.x, m.y)); near = min(near, hyp(q.x - m.x, q.y - m.y))
		if clear < 1.0: continue
		var mf = (opp_goal_x(p.team) - m.x) * dir
		var s = (m.x - p.x) * dir * 0.22 + min(clear, 4.0) * 0.6 + (-2.0 if near < 2 else 0.0) + min(near, 4.0) * 0.3
		if mf > -1.5 and mf < 5 and near > 1.4 and abs(m.y - H / 2) < 4: s += 2.2
		if abs(m.y - p.y) > 6: s += 0.7
		if m.cut_t > 0: s += 1.2
		s += randf() * 0.6
		if s > bs: bs = s; best = m
	return best

func ai_shoot(p) -> void:
	var t = p.team; var gx = opp_goal_x(t); var gy = H / 2; var d: int = settings.diff
	var gk = _opp_goalie(t)
	var side = 1.0 if gk == null or gk.y < gy else -1.0
	if randf() < 0.25: side = -side
	var pr = pressure_on(p)
	var err = (DIFF.oppErr[d] if t == 1 else 0.55) + pr * 1.6
	var ty = gy + side * (GW / 2 - 0.2) + (randf() - 0.5) * 2 * err * 0.55
	var dx = gx - p.x; var dy = ty - p.y; var l = max(hyp(dx, dy), 0.001)
	var far = l > 7.5
	var sp = (DIFF.oppShot[d] if t == 1 else 18) + randf() * 4 + (3 if far else -2)
	# Ausholen wie echte Spieler (Videoanalyse: Gewicht aufs hintere Bein, Rumpf eindrehen), dann erst der Schuss
	var ty_s = "slap" if far else "wrist"
	p.wind = {"t": 0.0, "dur": 0.36 if far else 0.24, "type": ty_s, "args": [dx / l, dy / l, sp, ty_s, (0.3 + randf() * 1.6) if far else (1.4 + randf() * 3.2) * 0.8]}
	p.wind_dur = p.wind.dur

## Indirekter Freistoß: Ball mit einer Berührung weiterspielen (Pass, sonst nach vorn)
func _fh_play(p) -> void:
	var m = best_pass(p)
	if m == null:
		var b = null; var bd := 1e9
		for q in players:
			if q.team != p.team or q.is_goalie or q == p: continue
			var d = hyp(q.x - p.x, q.y - p.y)
			if d < bd: bd = d; b = q
		m = b
	if m != null: do_pass(p, m)
	else: shoot(p, team_dir(p.team), 0.0, 10.0)

func ai_carry(p, dt: float) -> void:
	var t = p.team; var dir = team_dir(t); var gx = opp_goal_x(t); var gy = H / 2; var d: int = settings.diff
	if p.wind != null:
		skate_to(p, p.vx * 0.9, p.vy * 0.9, dt, p.max_s)      # beim Ausholen keine neue Entscheidung
		return
	p.hold_time += dt
	if p == fh_taker:
		if p.hold_time > 0.5: _fh_play(p)
		return
	# Angriffszeit fast vorbei: schießen (Art. 10)
	if poss_t > 42.5 and (gx - p.x) * dir > 0.8 and (gx - p.x) * dir < 18: ai_shoot(p); return
	# 10-/5-Sekunden-Regel: Ball raus aus der eigenen Hälfte
	if dz_on and poss_team == t and dz_t > dz_lim - 3.5 and p != pk_shooter:
		var fm = null; var fb := -1e9
		for q in players:
			if q.team != t or q.is_goalie or q == p: continue
			var a = (q.x - W / 2) * dir
			if a > 0.5 and a > fb: fb = a; fm = q
		if fm != null and dz_t > dz_lim - 2.0: do_pass(p, fm); return
		var l0 = max(hyp(W / 2 + dir * 3 - p.x, 0.001), 0.001)
		skate_to(p, dir * p.max_s, 0.0, dt, p.max_s); return
	var near_opp := 99.0
	for q in players:
		if q.team != t and not q.is_goalie: near_opp = min(near_opp, hyp(q.x - p.x, q.y - p.y))
	var front = (gx - p.x) * dir; var dG = hyp(gx - p.x, gy - p.y)
	# Doppel-Bremsung als Finte gegen einen nahen Verteidiger (Lehrunterlage: L-R / R-L mit dem Ziel zu täuschen)
	if p.fb_t > 0:
		p.fb_t -= dt
		if p.fb_t < 0.3 and p.fb_side == p.get_meta("fb0", 1.0): p.fb_side = -p.fb_side
		if p.fb_t > 0.18:
			skate_to(p, 0.0, 0.0, dt, p.max_s); p.brake = 1.0; return
		var rxp = -p.fy * p.fb_side; var ryp = p.fx * p.fb_side
		skate_to(p, (p.fx * 0.6 + rxp) * p.max_s, (p.fy * 0.6 + ryp) * p.max_s, dt, p.max_s); return
	if near_opp < 2.4 and near_opp > 1.0 and hyp(p.vx, p.vy) > 3.0 and randf() < 0.22 * dt * (1 + settings.diff):
		p.fb_t = 0.6; p.fb_side = 1.0 if randf() < 0.5 else -1.0; p.set_meta("fb0", p.fb_side); _fool(p, 2.5, 0.6); return
	if front > 0.8 and dG < 11 and p.hold_time > 0.3:
		var ang = abs(atan2(gy - p.y, front))
		if ang < 1.0:
			var rate = (3.5 if dG < 6 else 1.2) * (DIFF.shootRate[d] if t == 1 else 1.3)
			if near_opp < 1.6: rate *= 1.8
			var blk := 9.0
			for q in players:
				if q.team == t or q.is_goalie: continue
				blk = min(blk, seg_dist(q.x, q.y, p.x, p.y, gx, gy))
			if blk < 0.7: rate *= 0.35
			if poss_t > 36: rate *= 2
			if randf() < rate * dt: ai_shoot(p); return
	var B = tbs[t] if tbs[t] != null else {}
	var counter = B.get("counter", false)
	var no = nearest_opp(p); var q0 = no[0]; var dq = no[1]
	var tr = [0.25, 0.5, 0.9][d] if t == 1 else 0.6
	if q0 != null and dq < 2.2 and p.hold_time > 0.3 and randf() < dt * tr:
		if do_trick(p, "auto" if randf() < 0.5 else "drag"): return
	if front > 2 and dG < 9 and randf() < dt * tr * 0.5:
		if do_trick(p, "fake" if randf() < 0.6 else "auto"): return
	if p.pass_at == 0: p.pass_at = 0.9 + randf() * 1.4
	var pass_at = 2.2 if counter else p.pass_at
	if p != pk_shooter and p.hold_time > 0.35 and (near_opp < 2.0 or p.hold_time > pass_at) and randf() < dt * (2.2 if near_opp < 2 else 1.6):
		var m = best_pass(p)
		if m != null: p.pass_at = 0; do_pass(p, m); return
	var tx; var ty
	if front < 1.2: ty = gy - GW / 2 - 2 if p.y < gy else gy + GW / 2 + 2; tx = gx - dir * 3
	elif counter or poss_t > 34: tx = gx - dir * 3; ty = gy + (-1.3 if p.y < gy else 1.3)
	else:
		var tg = B.get("targets", {}).get(p)
		var lane := 9.0
		for q in players:
			if q.team == t or q.is_goalie: continue
			lane = min(lane, seg_dist(q.x, q.y, p.x, p.y, gx - dir * 3, gy))
		if lane > 1.6 and front < 13: tx = gx - dir * 3.5; ty = gy + (-1.2 if p.y < gy else 1.2)
		elif tg != null: tx = tg[0]; ty = tg[1] + sin(now_s() / 0.7 + p.num) * 1.6
		else: tx = gx - dir * 3; ty = gy + (-1.0 if p.y < gy else 1.0) * 1.3
	var dx = tx - p.x; var dy = ty - p.y; var l = max(hyp(dx, dy), 0.001); dx /= l; dy /= l
	for q in players:
		if q.team == t or q.is_goalie: continue
		var vx = p.x - q.x; var vy = p.y - q.y; var dd = max(hyp(vx, vy), 0.001)
		if dd < 3.2:
			var w = (3.2 - dd) / 3.2 * 1.3; dx += vx / dd * w; dy += vy / dd * w
	if p.y < 2: dy += 0.6
	if p.y > H - 2: dy -= 0.6
	l = max(hyp(dx, dy), 0.001)
	var sp = p.max_s * 0.86
	skate_to(p, dx / l * sp, dy / l * sp, dt, p.max_s)

func ai_field(p, dt: float) -> void:
	var t = p.team; var dir = team_dir(t); var o = ball.owner
	p.tackling = false; p.look = false; p.watch = false
	if p.bite_t > 0: p.bite_t -= dt; skate_to(p, 0, 0, dt, p.max_s); return
	if o == p: ai_carry(p, dt); return
	var tx; var ty; var sp = p.max_s
	var B = tbs[t]
	var tg = B.targets.get(p) if B != null else null
	if o == null and ball.pass_target == p:
		tx = ball.x + ball.vx * 0.15; ty = ball.y + ball.vy * 0.15; p.look = true
	elif o != null and o.team == t:
		if tg != null:
			tx = tg[0]; ty = tg[1]; sp *= 1.0 if B.counter else 0.9
			if B.counter and p.stamina > 0.3: p.sprinting = true; sp *= 1.15
		else: tx = ball.x - dir * 4; ty = H / 2
	elif o == null and chaser[t] != p and tg != null and B.phase == "Angriff":
		tx = tg[0]; ty = tg[1]; sp *= 0.9
	else:
		if chaser[t] == p:
			var lead = 0.1 if o != null else 0.25
			tx = ball.x + ball.vx * lead; ty = ball.y + ball.vy * lead; p.tackling = o != null; p.look = true
			if o != null:
				var bd = hyp(p.x - ball.x, p.y - ball.y)
				var ca = ((ball.x - p.x) * p.fx + (ball.y - p.y) * p.fy) / max(bd, 0.001)
				var body_first = hyp(p.x - o.x, p.y - o.y) < bd - 0.2
				if bd < 1.65 and ca > 0.9 and not body_first:
					var rate = [1.2, 2.2, 3.4][settings.diff] if t == 1 else 2.0
					if randf() < rate * dt: tackle(p, "poke" if bd > 1.1 else "sweep")
				if hyp(p.x - o.x, p.y - o.y) < 2: sp = min(sp, hyp(o.vx, o.vy) + 1.3)
				if B != null and B.tac.get("def") == "press" and hyp(p.x - o.x, p.y - o.y) < 1.8 and randf() < dt * 1.5: tackle(p, "poke")
		else:
			if tg != null:
				tx = tg[0]; ty = tg[1]
				if o != null and hyp(p.x - o.x, p.y - o.y) < 9: p.watch = true
				if B.hurry and (p.x - tg[0]) * dir > 1.5 and p.stamina > 0.25: p.sprinting = true; sp *= 1.18
				if hyp(p.x - tx, p.y - ty) < 1.2: p.look = true
			else:
				var g = own_goal_x(t); tx = g + (ball.x - g) * 0.5; ty = H / 2 + (ball.y - H / 2) * 0.5
	# Nie stillstehen: Spieler ohne Ball verschieben sich ständig ein wenig (echte Spieler bleiben in Bewegung)
	if not p.look and chaser[t] != p:
		var ts = now_s()
		tx += sin(ts * 0.55 + p.num * 1.7) * 0.9; ty += cos(ts * 0.43 + p.num * 2.3) * 0.9
	tx = clamp(tx, 1.0, W - 1); ty = clamp(ty, 1.0, H - 1)
	var zg = opp_goal_x(t); var zr = hyp(tx - zg, ty - H / 2)
	if (zg - tx) * dir > -0.2 and zr < 1.35:
		var zx = tx - zg; var zy = ty - H / 2
		if zr < 0.05: zx = -dir; zy = 0.3; zr = hyp(zx, zy)
		tx = zg + zx / zr * 1.35; ty = H / 2 + zy / zr * 1.35
	if p.tgx == null or hyp(p.tgx - tx, p.tgy - ty) > 8: p.tgx = tx; p.tgy = ty
	var kt = min(1.0, dt * (9.0 if p.look else 3.5))
	p.tgx += (tx - p.tgx) * kt; p.tgy += (ty - p.tgy) * kt
	steer_to(p, p.tgx, p.tgy, sp, dt, 16)
	if p.look:
		var dx = ball.x - p.x; var dy = ball.y - p.y; var l = hyp(dx, dy)
		if l > 0.01 and l < 4: p.fx = dx / l; p.fy = dy / l
	elif p.watch:
		# Markieren: Gesicht zum Ball, sanft drehen
		var dx = ball.x - p.x; var dy = ball.y - p.y; var l = hyp(dx, dy)
		if l > 0.01:
			var k = min(1.0, dt * 5.0)
			p.fx += (dx / l - p.fx) * k; p.fy += (dy / l - p.fy) * k
			var fl = max(hyp(p.fx, p.fy), 0.001); p.fx /= fl; p.fy /= fl

func ai_goalie(p, dt: float) -> void:
	var dir = team_dir(p.team); var g = own_goal_x(p.team); var base_x = g + dir * 0.8
	var py = ball.y
	if p.bite_t > 0: p.bite_t -= dt; py = H / 2 + p.bite_side * GW * 0.6
	if ball.owner == null and ball.vx * dir < -1.5:
		var t = (base_x - ball.x) / ball.vx
		if t > 0 and t < 1.6: py = ball.y + ball.vy * t
	var lim = GW / 2 - 0.5
	var want = clamp(H / 2 + (py - H / 2) * 0.9, H / 2 - lim, H / 2 + lim)
	p.ty += (want - p.ty) * min(1.0, dt * p.react)
	var tx = base_x; var ty = p.ty
	var bsp = hyp(ball.vx, ball.vy)
	if ball.owner == null and bsp < 5 and (ball.x - g) * dir > 0 and (ball.x - g) * dir < 4 and abs(ball.y - H / 2) < 3.5:
		tx = ball.x; ty = ball.y
	tx = clamp(tx, g + 0.6, g + 4) if dir > 0 else clamp(tx, g - 4, g - 0.6)
	steer_to(p, tx, ty, p.max_s, dt, 30)
	var dx = ball.x - p.x; var dy = ball.y - p.y; var l = max(hyp(dx, dy), 0.001)
	p.fx = dx / l; p.fy = dy / l
	if p.fx * dir < 0.3: p.fx = dir; p.fy = 0
	# Bei Schüssen aufs Tor runter: mittig auf die Knie, seitlich "Pantalla" (beide Beine parallel zur Seite, Schienen als Wand)
	var shot_in = ball.owner == null and ball.vx * dir < -6 and (ball.x - g) * dir < 12
	if shot_in and p.bf < 0.15 and abs(ball.vx) > 0.1:
		var tt = (p.x - ball.x) / ball.vx
		var off = ball.y + ball.vy * max(tt, 0.0) - p.y + (randf() - 0.5) * 0.8     # Torwart liest den Schuss nicht perfekt
		p.bf_dx = 0.0; p.bf_dy = clamp(off, -1.0, 1.0)
		var ta = max(tt, 0.0); p.bf_h = clamp(ball.h + ball.vh * ta - 4.9 * ta * ta, 0.0, 1.2)
	# Gegner mit Ball nah vor dem Tor: echte Rollhockey-Torwarte gehen schon vorher tief (Videoanalyse Lloret, Tavi Tarrés)
	var bo = ball.owner
	var close = bo != null and bo.team != p.team and (bo.x - g) * dir > 0 and hyp(bo.x - g, bo.y - H / 2) < 4.8
	if close and not shot_in and p.bf < 0.6: p.bf_dy = 0.0; p.bf_h = 0.25
	p.bf = move_toward(p.bf, 1.0 if shot_in else (0.55 if close else 0.0), dt * (4.5 if shot_in or (close and p.bf < 0.55) else 2.6))      # runter ~0,22 s, hoch ~0,38 s (Pose-Messung an 120+ Bewegungen in 3 Trainingsvideos)
	if ball.owner == null and l < p.r + 0.45 and bsp < 7 and p.pickup_cd <= 0:
		var ang = (0.0 if dir > 0 else PI) + (randf() - 0.5) * 1.6
		shoot(p, cos(ang), sin(ang), 12 + randf() * 3); p.pickup_cd = 0.8

func user_control(p, dt: float) -> void:
	var mi := move_input()
	# Stick in die Gegenrichtung bei Tempo = Stopp (Seitbremsung), danach Antritt in die neue Richtung.
	# Vorher drehte der Spieler sofort und fuhr eine weite Kurve statt zu bremsen.
	var v0 = hyp(p.vx, p.vy)
	if mi.m > 0.5 and v0 > 2.5 and (mi.x * p.vx + mi.y * p.vy) / (mi.m * v0) < -0.45 and not (p.tk >= 0) and ball.owner != p:
		p.sprinting = false
		skate_to(p, -p.vx / v0 * 0.5, -p.vy / v0 * 0.5, dt, p.max_s)
		return
	if mi.m > 0.15 and not (p.spin_t > 0) and not (p.tk >= 0):
		var tx = mi.x / mi.m; var ty = mi.y / mi.m
		p.fx += (tx - p.fx) * min(1.0, dt * 12); p.fy += (ty - p.fy) * min(1.0, dt * 16)
		var l = max(hyp(p.fx, p.fy), 0.001); p.fx /= l; p.fy /= l
	var want_sprint = (mi.m > 0.95 or sprint_key) and mi.m > 0.3
	p.sprinting = want_sprint and p.stamina > 0.05
	p.stamina = clamp(p.stamina + (-0.38 if p.sprinting else 0.2) * dt, 0.0, 1.0)
	var ms = p.max_s * 1.05 * (0.92 if ball.owner == p else 1.0) * (1.12 if p.sprinting else 1.0) * (0.55 if charging else 1.0)
	skate_to(p, mi.x * ms, mi.y * ms, dt, ms)
	if charging: charge_t += dt

# ---------- Physik ----------
func confine(o, r: float, rest: float) -> float:
	var ir = CR - r; var hit := 0.0
	var cx = null; var cy = null
	if o.x < CR: cx = CR
	elif o.x > W - CR: cx = W - CR
	if o.y < CR: cy = CR
	elif o.y > H - CR: cy = H - CR
	if cx != null and cy != null:
		var dx = o.x - cx; var dy = o.y - cy; var d = hyp(dx, dy)
		if d > ir:
			var nx = dx / d; var ny = dy / d; o.x = cx + nx * ir; o.y = cy + ny * ir
			var vn = o.vx * nx + o.vy * ny
			if vn > 0: o.vx -= (1 + rest) * vn * nx; o.vy -= (1 + rest) * vn * ny; hit = vn
		return hit
	if o.x < r:
		o.x = r
		if o.vx < 0: hit = -o.vx; o.vx = -o.vx * rest
	if o.x > W - r:
		o.x = W - r
		if o.vx > 0: hit = o.vx; o.vx = -o.vx * rest
	if o.y < r:
		o.y = r
		if o.vy < 0: hit = -o.vy; o.vy = -o.vy * rest
	if o.y > H - r:
		o.y = H - r
		if o.vy > 0: hit = o.vy; o.vy = -o.vy * rest
	return hit

func seg_collide(o, rad: float, ax: float, ay: float, bx: float, by: float, rest: float) -> float:
	var abx = bx - ax; var aby = by - ay
	var t = clamp(((o.x - ax) * abx + (o.y - ay) * aby) / (abx * abx + aby * aby), 0.0, 1.0)
	var cx = ax + abx * t; var cy = ay + aby * t; var dx = o.x - cx; var dy = o.y - cy; var d = hyp(dx, dy)
	if d < rad and d > 1e-6:
		var nx = dx / d; var ny = dy / d; o.x = cx + nx * rad; o.y = cy + ny * rad
		var vn = o.vx * nx + o.vy * ny
		if vn < 0: o.vx -= (1 + rest) * vn * nx; o.vy -= (1 + rest) * vn * ny; return -vn
	return 0.0

var SEGS := []
func _ready() -> void:
	for side in 2:
		var y0 = H / 2 - GW / 2; var y1 = H / 2 + GW / 2
		if side == 0: SEGS.append_array([[GL - GD, y0, GL, y0], [GL - GD, y1, GL, y1], [GL - GD, y0, GL - GD, y1]])
		else: SEGS.append_array([[W - GL, y0, W - GL + GD, y0], [W - GL, y1, W - GL + GD, y1], [W - GL + GD, y0, W - GL + GD, y1]])

func goal_box(side: int) -> Array:
	var y0 = H / 2 - GW / 2 - 0.08; var y1 = H / 2 + GW / 2 + 0.08
	return [GL - GD - 0.08, GL, y0, y1] if side == 0 else [W - GL, W - GL + GD + 0.08, y0, y1]

func box_push(p, b: Array) -> void:
	var cx = clamp(p.x, b[0], b[1]); var cy = clamp(p.y, b[2], b[3])
	var dx = p.x - cx; var dy = p.y - cy; var d = hyp(dx, dy)
	if d == 0:
		var pens = [[p.x - b[0], -1, 0], [b[1] - p.x, 1, 0], [p.y - b[2], 0, -1], [b[3] - p.y, 0, 1]]
		pens.sort_custom(func(a, c): return a[0] < c[0])
		var pe = pens[0]; p.x += pe[1] * (pe[0] + p.r); p.y += pe[2] * (pe[0] + p.r); return
	if d < p.r:
		var nx = dx / d; var ny = dy / d; p.x = cx + nx * p.r; p.y = cy + ny * p.r
		var vn = p.vx * nx + p.vy * ny
		if vn < 0: p.vx -= vn * nx; p.vy -= vn * ny

static func in_box(x: float, y: float, b: Array, m: float) -> bool:
	return x > b[0] - m and x < b[1] + m and y > b[2] - m and y < b[3] + m

func place_owned() -> void:
	var o = ball.owner
	ball.px = ball.x
	var lat = o.hand * (0.04 + 0.24 * o.carry); var rx = -o.fy; var ry = o.fx
	# Ball ~0,8 m vor dem Körper (Videoanalyse Profis: Schläger weit vorn, Ball deutlich vor den Rollschuhen)
	var nx = o.x + o.fx * (o.r + 0.48) + rx * lat; var ny = o.y + o.fy * (o.r + 0.48) + ry * lat
	var ok := true
	if in_box(nx, ny, goal_box(0), BR) and not (o.x > GL): ok = false
	if in_box(nx, ny, goal_box(1), BR) and not (o.x < W - GL): ok = false
	for gx in [GL, W - GL]:
		if (ball.x - gx) * (nx - gx) < 0:
			var t2 = (gx - ball.x) / (nx - ball.x); var yc = ball.y + (ny - ball.y) * t2
			if abs(yc - H / 2) < GW / 2 + 0.2: ok = false
	if ok:
		var k = 1.0 if hyp(nx - ball.x, ny - ball.y) > 1.2 else 0.3
		ball.x += (nx - ball.x) * k; ball.y += (ny - ball.y) * k
	confine(ball, BR, 0); ball.vx = o.vx; ball.vy = o.vy
	if hyp(ball.x - o.x, ball.y - o.y) > 1.5: ball.owner = null; o.pickup_cd = 0.3

func physics(dt: float, live: bool) -> void:
	var N := 4; var h = dt / N
	for s in N:
		for p in players:
			p.x += p.vx * h; p.y += p.vy * h
			confine(p, p.r, 0.2); box_push(p, goal_box(0)); box_push(p, goal_box(1))
		var i := 0
		while i < players.size():
			var j := i + 1
			while j < players.size():
				var a = players[i]; var b = players[j]
				j += 1
				var dx = b.x - a.x; var dy = b.y - a.y; var d = hyp(dx, dy); var m = a.r + b.r
				if d < m and d > 1e-6:
					var nx = dx / d; var ny = dy / d; var ov = m - d
					var wa = 0.2 if a.is_goalie else 0.5; var wb = 0.2 if b.is_goalie else 0.5; var ws = wa + wb
					a.x -= nx * ov * wa / ws; a.y -= ny * ov * wa / ws; b.x += nx * ov * wb / ws; b.y += ny * ov * wb / ws
					var rv = (b.vx - a.vx) * nx + (b.vy - a.vy) * ny
					if rv < 0:
						var imp = -1.1 * rv / 2; a.vx -= imp * nx; a.vy -= imp * ny; b.vx += imp * nx; b.vy += imp * ny
						if live and -rv > 6 and ball.owner != null and (ball.owner == a or ball.owner == b) and a.team != b.team:
							var o = ball.owner; var f = b if o == a else a
							if hyp(f.vx, f.vy) >= hyp(o.vx, o.vy) * 0.8:
								var hard = -rv
								call_foul(f, o, "red" if hard > 11 and randf() < 0.25 else ("blue" if hard > 8.5 or randf() < 0.25 else "minor"))
								live = false
			i += 1
		if ball.owner != null:
			var ox = ball.x; place_owned(); ball.px = ox
		else:
			ball.px = ball.x
			ball.x += ball.vx * h; ball.y += ball.vy * h
			if pkd != null: pk_ball_step()
			var hit = confine(ball, BR, 0.75)
			if hit > 3: sfx("bounce", hit)
			if hit > 0.3: ball.lift = null
			for g in SEGS:
				# Netz von innen ist Stoff: schluckt den Ball fast ganz (kaum Abprall, starke Dämpfung)
				var in_net = abs(ball.y - H / 2) < GW / 2 and ((g[0] < W / 2 and ball.x < GL and ball.x > GL - GD - 0.1) or (g[0] > W / 2 and ball.x > W - GL and ball.x < W - GL + GD + 0.1))
				var v = seg_collide(ball, BR + 0.05, g[0], g[1], g[2], g[3], 0.06 if in_net else 0.4)
				if in_net and v > 0.3: ball.vx *= 0.3; ball.vy *= 0.3; ball.vh = min(ball.vh, 0.6)
				elif v > 3: sfx("post", v)
				if v > 0.3:
					# Pfosten/Tor berührt: direktes Tor erlaubt, Freistoß-Schütze darf wieder (Art. 7.3b, 27.2f), 45 s neu (Art. 4.3b)
					no_direct = null; fh_block = null; ball.lift = null
					var pgx = GL if g[0] < W / 2 else W - GL
					if live and poss_team >= 0 and pgx == opp_goal_x(poss_team): poss_t = 0; warn45 = false
			for gx in [GL, W - GL]:
				var crossed = (ball.px - gx) * (ball.x - gx) < 0
				if crossed and abs(ball.y - H / 2) < GW / 2 + 0.15 and ball.h > GH - 0.04:
					ball.x = ball.px; ball.vx *= -0.35; ball.vy *= 0.7; ball.vh = abs(ball.vh) * 0.3; sfx("post", 6)
			for p in players:
				if p.tunnel_t > 0: continue
				if pkd != null and pkd.flight != null and pkd.flight.ghost and (p.is_goalie or p == pkd.shooter): continue
				var top = (0.55 if p.bf > 0.5 else 1.25) if p.is_goalie else 1.55
				if ball.h > top: continue
				var cx = p.x; var cy = p.y
				var m = p.r + BR + (0.08 * p.bf if p.is_goalie else 0.0)
				if p.is_goalie and p.bf > 0.3 and abs(p.bf_dy) > 0.3:
					# Pantalla zur Handschuhseite: Beine seitlich am Boden -> Abwehrfläche bis 0,6 m zur Seite.
					# Schlägerseite (rechts vom Torwart): kein Block, nur der flache Schläger am Boden -> nur flache Bälle
					var stick_side = p.bf_dy * team_dir(p.team) > 0.0      # Torwart schaut in team_dir; + = rechts von ihm
					var reach = 0.55 if stick_side else 0.6
					if stick_side and ball.h > 0.18: reach = 0.15
					var ey = p.y + sign(p.bf_dy) * reach * p.bf
					cy = clamp(ball.y, min(p.y, ey), max(p.y, ey))
					if cy != p.y: m = BR + 0.2
				var dx = ball.x - cx; var dy = ball.y - cy; var d = hyp(dx, dy)
				if d < m and d > 1e-6:
					var nx = dx / d; var ny = dy / d; ball.x = cx + nx * m; ball.y = cy + ny * m
					var rvx = ball.vx - p.vx; var rvy = ball.vy - p.vy; var vn = rvx * nx + rvy * ny
					if vn < 0:
						var rest = 0.35 if p.is_goalie else 0.5
						ball.vx -= (1 + rest) * vn * nx; ball.vy -= (1 + rest) * vn * ny
						if -vn > 2: sfx("bounce", -vn)
						ball.last_touch = p; touched(p); ball.lift = null
						if p.is_goalie:
							if live and poss_team >= 0 and p.team != poss_team: poss_t = 0; warn45 = false
						elif -vn > 1.5: ball.defl = p
						if p.is_goalie and -vn > 8:
							ball.pass_target = null
							if live and not (p.save_t > 0): p.save_t = 1; emit_popup(p.x, p.y, "PARADE!", "#4cc9f0"); sfx("save")
		if live: check_goal()
		if state != "play" and live: live = false
	if ball.owner == null:
		var f = exp(-0.55 * dt); ball.vx *= f; ball.vy *= f
	if ball.owner != null: ball.h = 0; ball.vh = 0
	else:
		ball.vh -= 9.8 * dt; ball.h = min(2.4, ball.h + ball.vh * dt)
		if live and ball.lift != null and ball.h > 1.5 and state == "play" and so == null:
			var L = ball.lift; ball.lift = null
			if not L.p.is_goalie: high_ball(L)
		if ball.h < 0:
			ball.h = 0; ball.lift = null
			if ball.vh < -0.8:
				ball.vh = -ball.vh * 0.42
				if ball.vh > 1.2: sfx("bounce", ball.vh * 3)
			else: ball.vh = 0

func check_goal() -> void:
	var yy = abs(ball.y - H / 2)
	if yy >= GW / 2 or ball.h > GH - 0.04 or ball.px == null: return
	var l0 = GL - BR * 0.5; var l1 = W - GL + BR * 0.5; var o = ball.owner
	var gx := -1.0
	if ball.px >= l0 and ball.x < l0 and not (o != null and o.x < GL): gx = GL
	elif ball.px <= l1 and ball.x > l1 and not (o != null and o.x > W - GL): gx = W - GL
	if gx < 0: return
	var t := 0 if opp_goal_x(0) == gx else 1
	if so != null: so_result(true); return
	if no_direct != null and no_direct.team == t and ball.last_touch == no_direct.taker:
		goal_denied(t, gx, "Direkt aus " + no_direct.what + " – Tor zählt nicht"); return
	if ball.defl != null and ball.defl.team == t:
		goal_denied(t, gx, "Mit Körper oder Rollschuh abgefälscht – Tor zählt nicht"); return
	goal_scored(t)

## Ungültiges Tor (Art. 7.3d): indirekter Freistoß von der unteren Strafraumecke
func goal_denied(t: int, gx: float, why: String) -> void:
	event.emit("whistle", {}); last_call = "kein_tor"
	emit_popup(gx, H / 2, "KEIN TOR", "#ef476f")
	ifh(1 - t, gx, H / 2 + (4.5 if ball.y > H / 2 else -4.5), "KEIN TOR", why + " · Freistoß von der unteren Strafraumecke", "corner")

func possession() -> void:
	if ball.owner != null: return
	var best = null; var bd := 9.0
	for p in players:
		if p.is_goalie or p.pickup_cd > 0 or ball.h > 0.4 or p == fh_block: continue
		if so != null and p.pk_lock: continue
		var sx = p.x + p.fx * (p.r + 0.3); var sy = p.y + p.fy * (p.r + 0.3)
		var d = min(hyp(ball.x - sx, ball.y - sy), hyp(ball.x - p.x, ball.y - p.y) - p.r + 0.15)
		var rel = hyp(ball.vx - p.vx, ball.vy - p.vy)
		var lim = 19.0 if (p == controlled or ball.pass_target == p) else 14.0
		if d < 0.5 and rel < lim and d < bd: best = p; bd = d
	if best != null: take(best)

## Jemand anderes hat den Ball berührt: Sperren für Freistoß-Ausführenden / direktes Tor aufheben
func touched(p) -> void:
	if no_direct != null and p != no_direct.taker: no_direct = null
	if fh_block != null and p != fh_block: fh_block = null
	if fh_taker != null and p != fh_taker: fh_taker = null

func goal_scored(t: int) -> void:
	score[t] += 1; last_score_team = t; last_call = "tor"
	var scorer = ball.last_touch if ball.last_touch != null and ball.last_touch.team == t else null
	state = "goal"; state_t = 3.0; ball.owner = null; charging = false; warn45 = false
	event.emit("goal", {"team": t, "scorer": scorer})
	ref("goal", {"x": ball.x, "y": ball.y, "team": t, "num": scorer.num if scorer != null else 0})
	# Art. 26.3b: Tor nach Vorteil zählt, danach Strafe für den Foulenden, Anstoß in der Mitte
	if adv != null:
		var a = adv; adv = null
		if a.sev == "minor": team_fouls[a.f.team] += 1
		else: give_card(a.f, a.sev)

# ---------- Fouls & Standards ----------
## Strafraum: 9 m breit, 5,40 m tief ab der Torlinie, Linien gehören dazu (Art. 29.1, Techn. Regeln Art. 2.3)
func in_penalty_area(x: float, y: float, def_team: int) -> bool:
	var g = own_goal_x(def_team); var front = (x - g) * team_dir(def_team)
	return abs(y - H / 2) <= 4.58 and front >= -0.08 and front <= 5.48

## Torwartschutzraum: Halbkreis R = 0,85 m vor dem Tor (Techn. Regeln Art. 2.5)
func in_protection_zone(x: float, y: float, def_team: int) -> bool:
	var g = own_goal_x(def_team)
	return (x - g) * team_dir(def_team) >= 0 and hyp(x - g, y - H / 2) < 0.85

func clear_around(px: float, py: float, t: int, r: float) -> void:
	for q in players:
		if q.team == t or q.is_goalie: continue
		var dx = q.x - px; var dy = q.y - py; var d = max(hyp(dx, dy), 0.01)
		if d < r: q.x = px + dx / d * r; q.y = py + dy / d * r; confine(q, q.r, 0)

func freeze_all() -> void:
	for q in players: q.vx = 0; q.vy = 0; q.effort = 0; q.brake = 0; q.lat_a = 0

## Nächstes Teamfoul bringt direkten Freistoß? (10., 15., 20. … – Art. 23.3/23.4)
func direct_next(t: int) -> bool:
	var n = team_fouls[t] + 1
	return n >= 10 and (n - 10) % 5 == 0

## Klare Torchance: Gefoulter läuft frei aufs Tor zu, kein Feldspieler mehr dazwischen (Art. 23.1, 24.2b)
func clear_chance(v, f) -> bool:
	var t = v.team; var dir = team_dir(t); var gx = opp_goal_x(t)
	var front = (gx - v.x) * dir
	if front < 0.3 or front > 13.0 or abs(v.y - H / 2) > 6.0: return false
	var has = ball.owner == v or ball.pass_target == v or (ball.owner == null and hyp(ball.x - v.x, ball.y - v.y) < 2.0 and ball.last_touch != null and ball.last_touch.team == t)
	if not has: return false
	for q in players:
		if q.team == t or q.is_goalie or q == f: continue
		var qf = (gx - q.x) * dir
		if qf < front + 0.3 and qf > -0.5 and abs(q.y - (v.y + (H / 2 - v.y) * clamp(1.0 - qf / max(front, 0.1), 0.0, 1.0))) < 2.6: return false
	return true

func _who(f) -> String: return "#" + str(f.num) + (" " + f.name if f.name != "" else "")

## Foul pfeifen (oder Vorteil laufen lassen) – sev: "minor" = Teamfoul, "blue", "red"
func call_foul(f, v, sev := "minor") -> void:
	if adv != null or state != "play" or so != null: return
	var in_area = in_penalty_area(v.x, v.y, f.team)
	var chance = clear_chance(v, f)
	if ball.owner == v:
		if chance:
			# Art. 26.3: bei klarer Torchance Vorteil, danach Strafe
			adv = {"f": f, "v": v, "sev": sev, "t": 0.0, "area": in_area}
			emit_popup(v.x, v.y, "VORTEIL", "#facc15"); last_call = "vorteil"
			ref("adv", {"x": v.x, "y": v.y, "team": v.team})
			return
		var attacking = (v.x - W / 2) * team_dir(v.team) > 0
		if sev == "minor" and not in_area and attacking and not direct_next(f.team):
			# Art. 26.2: Teamfoul anzeigen, Spiel läuft weiter
			team_fouls[f.team] += 1; last_call = "vorteil_tf"
			emit_popup(v.x, v.y, "VORTEIL · Teamfoul %s (%d)" % [team(f.team).id, team_fouls[f.team]], "#facc15")
			ref("tf", {"x": f.x, "y": f.y, "team": f.team, "adv": true})
			return
	_punish(f, v, sev, in_area, chance)

func _punish(f, v, sev: String, in_area: bool, chance: bool) -> void:
	event.emit("whistle", {}); charging = false; adv = null
	if sev == "minor": emit_popup(f.x, f.y, "FOUL!", "#ef476f")
	var card := ""
	if sev != "minor": card = give_card(f, sev)
	var who = _who(f)
	var card_txt = ""
	if card == "red": card_txt = "Rote Karte für " + who + " · 4 Min. Unterzahl"
	elif card == "blue": card_txt = "Blaue Karte für " + who + " · 2 Min. Unterzahl"
	if in_area:
		last_call = "penalty"
		penalty(v, card_txt if card_txt != "" else "Foul von " + who + " im Strafraum (kein Teamfoul)"); return
	if chance:
		last_call = "direkter"
		penalty(v, (card_txt if card_txt != "" else "Foul von " + who) + " – klare Torchance verhindert", 7.4, "DIREKTER FREISTOSS"); return
	if sev == "minor":
		team_fouls[f.team] += 1
		var tf = team_fouls[f.team]
		ref("tf", {"x": f.x, "y": f.y, "team": f.team})
		if tf >= 10 and (tf - 10) % 5 == 0:
			last_call = "direkter_tf"
			penalty(v, str(tf) + ". Teamfoul von " + team(f.team).id, 7.4, "DIREKTER FREISTOSS"); return
		last_call = "freistoss"
		ifh_foul(f, v, "FREISTOSS", "Teamfoul Nr. %d von %s (%s)%s" % [tf, team(f.team).id, who, " – beim nächsten gibt es direkten Freistoß!" if direct_next(f.team) else ""])
		return
	last_call = "freistoss"
	ifh_foul(f, v, "FREISTOSS", card_txt)

## Ort des indirekten Freistoßes (Art. 27.3)
func ifh_foul(f, v, txt: String, sub: String) -> void:
	var x = v.x; var y = v.y
	var og = own_goal_x(f.team)
	var kind = "ifh"
	if (x - og) * team_dir(f.team) < 0:
		# Foul hinter dem eigenen Tor -> untere Strafraumecke
		x = og; y = H / 2 + (4.5 if y > H / 2 else -4.5); kind = "corner"
	ifh(v.team, x, y, txt, sub, kind, v)

func _nearest_field(t: int, x: float, y: float):
	var b = null; var bd := 1e9
	for q in players:
		if q.team != t or q.is_goalie: continue
		var d = hyp(q.x - x, q.y - y)
		if d < bd: bd = d; b = q
	return b

## Indirekter Freistoß für Team b an (x, y): Gegner 3 m weg, Ausführender spielt den Ball genau einmal (Art. 27)
func ifh(b: int, x: float, y: float, txt: String, sub := "", kind := "ifh", taker = null) -> void:
	x = clamp(x, 0.7, W - 0.7); y = clamp(y, 0.7, H - 0.7)
	for c in [Vector2(CR, CR), Vector2(W - CR, CR), Vector2(W - CR, H - CR), Vector2(CR, H - CR)]:
		if (x < CR) == (c.x < W / 2) and (y < CR) == (c.y < H / 2) and (x < CR or x > W - CR) and (y < CR or y > H - CR):
			var d = Vector2(x, y) - c
			if d.length() > CR - 0.7: d = d.normalized() * (CR - 0.7); x = c.x + d.x; y = c.y + d.y
	var v = taker if taker != null and players.has(taker) else _nearest_field(b, x, y)
	if v == null: return
	var dir = team_dir(b)
	var f = Vector2(dir, 0) + (Vector2(W / 2, H / 2) - Vector2(x, y)).normalized() * 0.7
	f = f.normalized()
	v.x = x - f.x * (v.r + 0.36); v.y = y - f.y * (v.r + 0.36); v.fx = f.x; v.fy = f.y
	free_hit(v, txt, sub)
	ball.x = x; ball.y = y; ball.px = x; ball.vx = 0; ball.vy = 0; ball.h = 0; ball.vh = 0
	fh_taker = v; fh_block = null
	no_direct = {"team": b, "taker": v, "what": "indirektem Freistoß"}
	var o = 1 - b
	ref(kind, {"x": x, "y": y, "team": b, "off": o, "dir": dir})

func sin_dur(kind: String) -> float:
	# Echte Zeiten (2 bzw. 4 Min. bei 50 Min. Spielzeit), bei kurzen Spielen hochskaliert, damit Unterzahl spürbar bleibt
	var real = 240.0 if kind == "red" else 120.0
	return real * max(settings.mins / 50.0, min(1.0, settings.mins * 3.0 / 50.0))

## Karte zeigen. Blau: 2 Min. auf der Bank + Unterzahl · Rot: Ausschluss + 4 Min. Unterzahl · 3. Blaue = Rot (Art. 24/25/31)
func give_card(f, kind: String) -> String:
	if kind == "blue": f.blues += 1
	if kind == "blue" and f.blues >= 3: kind = "red"
	emit_popup(f.x, f.y, "ROTE KARTE" if kind == "red" else "BLAUE KARTE", "#ef4444" if kind == "red" else "#3b82f6")
	event.emit("card", {"kind": kind, "team": f.team, "num": f.num})
	ref("card", {"x": f.x, "y": f.y, "card": kind, "team": f.team, "num": f.num})
	var t = f.team
	if f.sq != null:
		if kind == "red": f.sq.red = true
		else: f.sq.susp = sin_dur("blue")
	if kind == "blue": sin_bin.append({"p": f, "t": sin_dur("blue"), "kind": kind, "team": t})
	inf[t].append(sin_dur(kind))
	if f.is_goalie:
		# Ersatztorwart geht ins Tor, ein Feldspieler muss runter (Unterzahl 3 + 1)
		var e = _backup_goalie(t, f)
		if e != null: do_sub(f, e)
		if inf[t].size() == 1:
			var fp = _bench_one(t)
			if fp != null: _remove(fp)
		return kind
	_remove(f)
	# Schon in Unterzahl: Ersatz kommt rein, die zweite Unterzahl beginnt erst nach der ersten (Art. 31.8)
	if inf[t].size() > 1:
		var e2 = _best_bench(t)
		if e2 != null: _spawn(t, e2)
	return kind

func _remove(f) -> void:
	var i = players.find(f)
	if i < 0: return
	players.remove_at(i); f.out = true; f.vx = 0; f.vy = 0; f.tk = -1
	if ball.owner == f: ball.owner = null
	if ball.pass_target == f: ball.pass_target = null
	if controlled == f: controlled = _nearest_to_ball(f.team)
	if pk_shooter == f: pk_shooter = null
	for t in 2:
		if chaser[t] == f: chaser[t] = null
	slots = players.duplicate()

func _backup_goalie(t: int, cur):
	for e in squads[t]:
		if e.gk and e != cur.sq and not e.red and e.susp <= 0: return e
	return null

func _bench_one(t: int):
	var best = null; var bd := -1.0
	for q in players:
		if q.team != t or q.is_goalie or q == ball.owner: continue
		var d = hyp(q.x - ball.x, q.y - ball.y)
		if d > bd: bd = d; best = q
	return best

## Spieler von der Bank aufs Feld (Bankseite = eigene Hälfte)
func _spawn(t: int, e) -> void:
	var used := []
	for q in players:
		if q.team == t and not q.is_goalie: used.append(q.role)
	var role := 0
	for r in 4:
		if not used.has(r): role = r; break
	var d: int = settings.diff
	var np := make_player(t, e.num, role, false)
	np.name = e.n; np.sq = e
	np.base_max_s = 6.9 if t == 0 else DIFF.oppSpeed[d]; np.max_s = np.base_max_s
	np.x = W / 2 - team_dir(t) * 2.5; np.y = H - 0.7; np.fx = 0; np.fy = -1
	players.append(np); slots = players.duplicate()
	emit_popup(np.x, np.y, "#" + str(e.num) + " KOMMT AUFS FELD", "#4cc9f0")

func _nearest_to_ball(t: int):
	return _nearest_field(t, ball.x, ball.y)

func update_sin_bin(dt: float) -> void:
	var keep := []
	for e in sin_bin:
		e.t -= dt
		if e.p.sq != null: e.p.sq.susp = max(0.0, e.t)
		if e.t > 0: keep.append(e)
	sin_bin = keep
	for t in 2:
		if inf[t].is_empty(): continue
		inf[t][0] -= dt
		if inf[t][0] > 0: continue
		inf[t].pop_front()
		if inf[t].is_empty():
			var e = _best_bench(t)
			if e != null: _spawn(t, e)
			emit_popup(W / 2, H - 1, "Unterzahl vorbei · " + team(t).id + " wieder komplett", "#4ade80")

func release_pk() -> void:
	pk_shooter = null
	for q in players: q.pk_lock = false

func free_hit(v, txt: String, sub := "", pk := false) -> void:
	ball.owner = v; ball.pass_target = null; ball.last_touch = v; v.hold_time = 0; v.pickup_cd = 0
	ball.defl = null; ball.lift = null; warn45 = false
	if not pk: release_pk()
	freeze_all()
	if not pk: clear_around(v.x + v.fx * (v.r + 0.36), v.y + v.fy * (v.r + 0.36), v.team, 3.0)
	if v.team == 0: set_controlled(v)
	set_text = txt; set_sub = sub; state = "setpiece"; state_t = 2.6 if pk else 2.4
	# Ballbesitzzeit läuft nur neu, wenn sich der Besitz ändert oder es Direkten/Penalty gibt (Art. 4.3b)
	if pk or v.team != poss_team: poss_team = v.team; poss_t = 0; dz_next = 10.0; dz_on = false
	fh_taker = null; fh_block = null; no_direct = null
	event.emit("setpiece", {"text": txt, "sub": sub})

## Penalty (5,40 m) oder direkter Freistoß (7,40 m) – Art. 28–30
func penalty(v, sub := "", dist := 5.4, txt := "STRAFSTOSS", place_others := true) -> void:
	var t = v.team; var dir = team_dir(t); var gx = opp_goal_x(t); var k := 0
	freeze_all()
	v.x = gx - dir * (dist + v.r + 0.36); v.y = H / 2; v.fx = dir; v.fy = 0
	var og = own_goal_x(t)
	for q in players:
		if q == v: continue
		q.bf = 0
		if q.is_goalie:
			# Torwart: Vorderachsen auf der Torlinie, steht still bis zum Pfiff (Art. 30.11)
			if q.team != t: q.x = gx - dir * 0.42; q.y = H / 2; q.ty = H / 2; q.fx = -dir; q.fy = 0
			continue
		if not place_others: continue
		# Alle anderen in den Strafraum der anderen Hälfte (Art. 30.4)
		var fr = [2.0, 4.3][k / 4 % 2]; var yy = [-3.4, -1.15, 1.15, 3.4][k % 4]
		q.x = og + dir * fr; q.y = H / 2 + yy; q.tgx = null; q.fx = dir; q.fy = 0; q.pk_lock = true
		k += 1
	var extra = "Torwart auf der Linie · alle anderen im Strafraum der anderen Hälfte" if dist == 7.4 else "5,40 m · alle anderen im Strafraum der anderen Hälfte"
	if not place_others: extra = "5,40 m · 5 Sekunden Zeit"
	free_hit(v, txt, (sub + " · " + extra) if sub != "" else extra, true)
	ball.x = gx - dir * dist; ball.y = H / 2
	pk_shooter = v
	if so == null and time_left < 3.0: time_left = 5.0   # Art. 30.14
	ref("penalty" if dist < 6 else "dfh", {"x": gx - dir * dist, "y": H / 2, "team": t, "gx": gx, "dir": dir})
	pk_begin(v, [v, sub, dist, txt, place_others])

## 45 Sekunden abgelaufen (Art. 10.4d / 27.3f)
func viol_45() -> void:
	var t = poss_team; event.emit("whistle", {}); last_call = "45s"
	var d = team_dir(t); var og = own_goal_x(t)
	var x = ball.x; var y = ball.y; var cy = H / 2 + (4.5 if y > H / 2 else -4.5); var kind = "ifh"
	if (x - W / 2) * d < 0:
		if (x - og) * d < 0: x = og; y = cy; kind = "corner"
		elif in_penalty_area(x, y, t): x = og + d * 5.4; y = cy; kind = "corner"
	ifh(1 - t, x, y, "45 SEKUNDEN", "Angriffszeit abgelaufen – Ball für " + team(1 - t).id, kind)

## Zu lange mit dem Ball in der eigenen Hälfte: 10 s, nach Rückpass 5 s (Art. 4.2, technisches Foul)
func viol_dz() -> void:
	var t = poss_team; event.emit("whistle", {}); last_call = "10s"
	var lim = str(int(dz_lim))
	var og = own_goal_x(t); var d = team_dir(t)
	if in_penalty_area(ball.x, ball.y, t):
		var v = _nearest_field(1 - t, ball.x, ball.y)
		if v != null: last_call = "10s_penalty"; penalty(v, lim + "-Sekunden-Regel im eigenen Strafraum (techn. Foul, Art. 21.2)")
		return
	var x = ball.x; var y = ball.y; var kind = "ifh"
	if (x - og) * d < 0: x = og; y = H / 2 + (4.5 if y > H / 2 else -4.5); kind = "corner"
	ifh(1 - t, x, y, lim + " SEKUNDEN", "Ball zu lange in der eigenen Hälfte – Freistoß für " + team(1 - t).id, kind)

## Ball über 1,50 m mit dem Schläger gespielt (Art. 6.3, 15.1d, 21.2, 27.3c)
func high_ball(L) -> void:
	var t = L.p.team; event.emit("whistle", {}); last_call = "hoch"
	emit_popup(L.x, L.y, "BALL ÜBER 1,50 M", "#ef476f")
	var x = L.x; var y = L.y; var kind = "ifh"
	if in_penalty_area(x, y, t): x = own_goal_x(t) + team_dir(t) * 5.4; y = H / 2 + (4.5 if y > H / 2 else -4.5); kind = "corner"
	ifh(1 - t, x, y, "HOHER BALL", "Ball über 1,50 m gespielt – Freistoß für " + team(1 - t).id, kind)

## Angreifer ohne Ball im Torwartschutzraum (Art. 15.1o)
func protection_zone(dt: float) -> void:
	for p in players:
		if p.is_goalie or ball.owner == p or not in_protection_zone(p.x, p.y, 1 - p.team):
			pz_t.erase(p); continue
		pz_t[p] = pz_t.get(p, 0.0) + dt
		if pz_t[p] > 0.6:
			pz_t.clear(); event.emit("whistle", {}); last_call = "schutzraum"
			emit_popup(p.x, p.y, "SCHUTZRAUM", "#ef476f")
			var g = own_goal_x(1 - p.team); var d = team_dir(1 - p.team)
			ifh(1 - p.team, g + d * 2.2, H / 2 + (1.6 if p.y > H / 2 else -1.6), "FREISTOSS", "#" + str(p.num) + " ohne Ball im Torwartschutzraum")
			return

func possession_clock(dt: float) -> void:
	var o = ball.owner
	if o != null and o.team != poss_team:
		poss_team = o.team; poss_t = 0; warn45 = false; dz_next = 10.0; dz_on = false
	elif poss_team >= 0: poss_t += dt
	if poss_team < 0: return
	if poss_t > 40 and not warn45:
		warn45 = true; emit_popup(ball.x, ball.y, "NOCH 5 SEKUNDEN", "#facc15")
		ref("warn45", {"x": ball.x, "y": ball.y, "team": poss_team})
	if poss_t > 45: viol_45(); return
	var own_half = (ball.x - W / 2) * team_dir(poss_team) < 0
	if own_half:
		if not dz_on: dz_on = true; dz_t = 0; dz_lim = dz_next
		dz_t += dt
		if dz_t > dz_lim: viol_dz()
	else:
		dz_on = false; dz_next = 5.0

# ---------- Halbzeiten, Verlängerung, Penaltyschießen ----------
func end_period() -> void:
	event.emit("whistle", {}); ref("end", {"x": ball.x, "y": ball.y})
	ball.owner = null; charging = false; warn45 = false; adv = null; release_pk()
	var diff = score[0] != score[1]
	if period == 1: start_break(2, "HALBZEIT", "Seitenwechsel · " + team(0).id + " stößt zur 2. Halbzeit an")
	elif period == 3: start_break(4, "HALBZEIT VERLÄNGERUNG", "Seitenwechsel")
	elif diff: end_match()
	elif period == 2: start_break(3, "VERLÄNGERUNG", "2 × %d s · kein Golden Goal – alle Tore zählen" % int(et_len()))
	else: start_shootout()

func et_len() -> float: return max(30.0, half_len * 0.2)   # 2 × 5 Min. bei 2 × 25 Min. (Art. 32.4)

func start_break(nxt: int, txt: String, sub: String) -> void:
	next_period = nxt; state = "break"; state_t = 3.5
	event.emit("banner", {"text": txt, "sub": sub})

func _start_period() -> void:
	period = next_period; swapped = not swapped
	time_left = half_len if period <= 2 else et_len()
	# Art. 5.3: Gast stößt in der 1. Hälfte an, Heim in der 2. (auch in der Verlängerung)
	reset_positions(1 if period % 2 == 1 else 0)

func start_shootout() -> void:
	so = {"k": 0, "goals": [0, 0], "taken": [0, 0], "order": [[], []], "first": randi() % 2, "t": 0.0, "st": 0.0, "shot": false, "shooter": null, "team": 0, "done": false, "log": [[], []]}
	for t in 2:
		for e in squads[t]:
			if not e.gk and not e.red and e.susp <= 0: so.order[t].append(e)
		so.order[t].sort_custom(func(a, b): return a.energy > b.energy)
		if so.order[t].size() > 5: so.order[t].resize(5)
	sin_bin = []; inf = [[], []]
	event.emit("banner", {"text": "PENALTYSCHIESSEN", "sub": "Je 5 Schützen im Wechsel, danach bis zur Entscheidung · " + team(so.first).id + " beginnt"})
	state = "so_wait"; state_t = 3.0

func so_next() -> void:
	var t = so.first if so.k % 2 == 0 else 1 - so.first
	var ord: Array = so.order[t]
	var e = ord[so.taken[t] % ord.size()]
	swapped = t == 1              # geschossen wird immer auf dasselbe Tor (rechts)
	var v = null
	for p in players:
		if p.sq == e: v = p
	if v == null:
		var o = _first_field(t)
		if o != null: do_sub(o, e)
		for p in players:
			if p.sq == e: v = p
	if v == null: return
	ball.owner = null
	var ka := [0, 0]
	for p in players:
		p.vx = 0; p.vy = 0; p.pk_lock = true; p.bf = 0; p.tk = -1
		if p == v: continue
		if p.is_goalie:
			if p.team == t: p.x = W - 1.2; p.y = 1.2   # Art. 32.11: nicht eingesetzter Torwart in die Ecke hinter dem Tor
			continue
		var i = ka[p.team]; ka[p.team] += 1
		p.x = W / 2 + (-1.6 - i * 0.95 if p.team == 0 else 1.6 + i * 0.95); p.y = H / 2 + 2.5; p.fx = 1.0 if p.team == 0 else -1.0; p.fy = 0
	v.pk_lock = false
	so.shooter = v; so.team = t; so.t = 0.0; so.shot = false
	penalty(v, "%s · Schütze %d" % [team(t).id, so.taken[t] + 1], 5.4, "PENALTY", false)
	pk_shooter = v
	if t == 0: set_controlled(v)

func so_update(dt: float) -> void:
	so.t += dt
	var v = so.shooter
	if not so.shot and ball.owner != v: so.shot = true; so.st = so.t; v.pk_lock = true
	if not so.shot:
		if so.t > 5.0: so_result(false, "Zeit abgelaufen (5 s)")
		return
	var s = so.t - so.st
	if (s > 0.4 and (hyp(ball.vx, ball.vy) < 1.0 or ball.vx < -0.5)) or s > 2.5 or ball.owner != null: so_result(false)

func so_result(goal: bool, why := "") -> void:
	var t = so.team
	so.taken[t] += 1
	if goal: so.goals[t] += 1
	so.log[t].append(goal)
	event.emit("whistle", {}); ball.owner = null; ball.vx *= 0.2; ball.vy *= 0.2
	if goal: event.emit("goal_so", {"team": t})
	event.emit("banner", {"text": "TOR!" if goal else ("ZEIT!" if why != "" else "GEHALTEN!"), "sub": "%s %d : %d %s  (Penaltys)" % [team(0).id, so.goals[0], so.goals[1], team(1).id]})
	so.k += 1
	var a = so.goals[0]; var b = so.goals[1]; var ta = so.taken[0]; var tb = so.taken[1]
	if ta <= 5 and tb <= 5:
		if a + (5 - ta) < b or b + (5 - tb) < a: so.done = true   # Art. 32.15
		elif ta == 5 and tb == 5 and a != b: so.done = true
	elif ta == tb and a != b: so.done = true                      # Art. 32.16: Sudden Death
	state = "so_wait"; state_t = 2.4

func update_carry(dt: float) -> void:
	var o = ball.owner
	for p in players:
		if p != o: p.carry += (1 - p.carry) * min(1.0, dt * 3)
	if o == null or o.is_goalie: return
	if o == controlled and charging: return
	var sp = hyp(o.vx, o.vy); var rx = -o.fy; var ry = o.fx
	var near = null; var nd := 3.2
	for q in players:
		if q.team == o.team or q.is_goalie: continue
		var d = hyp(q.x - o.x, q.y - o.y)
		if d < nd: nd = d; near = q
	var tgt
	if near != null:
		var side = ((near.x - o.x) * rx + (near.y - o.y) * ry) * o.hand
		tgt = -0.85 if side > 0 else 1.0
	elif sp < 3.2: tgt = sin(now_s() * 2.4 + o.num) * 0.95
	else: tgt = 0.75
	if o == controlled and backhand_key: tgt = -1.0
	tgt += clamp(o.lat_a * o.hand / 14.0, -0.5, 0.5)
	o.carry += (clamp(tgt, -1.0, 1.0) - o.carry) * min(1.0, dt * 4.5)

# ---------- Ausdauer & Wechsel ----------
func can_sub(t: int) -> bool: return ball.owner != null and ball.owner.team == t

func _best_bench(t: int):
	var best = null
	for e in squads[t]:
		if e.gk or e.red or e.susp > 0: continue
		var on = false
		for s in players:
			if s.sq == e: on = true
		if on: continue
		if best == null or e.energy > best.energy: best = e
	return best

func update_energy(dt: float) -> void:
	for p in players:
		var e = p.sq
		if e == null: continue
		var kk = min(1.0, hyp(p.vx, p.vy) / 7.0)
		var d = (0.0012 + 0.004 * p.bf) if p.is_goalie else (0.0028 + 0.0085 * kk + 0.006 * p.effort + (0.024 if p.sprinting else 0.0) + (0.01 if p.tk >= 0 else 0.0))
		if kk < 0.18: d -= 0.006
		e.energy = clamp(e.energy - d * dt, 0.0, 1.0)
		p.max_s = p.base_max_s * (0.72 + 0.28 * clamp(e.energy / 0.6, 0.0, 1.0))
	for t in 2:
		for e in squads[t]:
			var on = false
			for p in players:
				if p.sq == e: on = true
			if not on: e.energy = min(1.0, e.energy + 0.035 * dt)
	for t in 2:
		if t == 0 and not settings.auto_sub: continue
		sub_t[t] -= dt
		if sub_t[t] > 0: continue
		sub_t[t] = 4.0
		if not can_sub(t): continue
		var field = players.filter(func(p): return p.team == t and not p.is_goalie)
		field.sort_custom(func(a, b): return a.sq.energy < b.sq.energy)
		if field.is_empty(): continue
		var o = field[0]
		if o.sq.energy > 0.4 or ball.owner == o or hyp(o.x - ball.x, o.y - ball.y) < 5: continue
		var bench = _best_bench(t)
		if bench != null and bench.energy > o.sq.energy + 0.25: do_sub(o, bench)

func do_sub(o, e) -> void:
	var idx = players.find(o)
	if idx < 0: return
	var t = o.team
	var np := make_player(t, e.num, o.role, o.is_goalie)
	np.name = e.n; np.sq = e; np.base_max_s = o.base_max_s; np.max_s = o.base_max_s; np.react = o.react; np.ty = o.ty
	np.x = W / 2 - team_dir(t) * 2.5; np.y = H - 0.7; np.fx = 0; np.fy = -1
	if o.is_goalie: np.x = o.x; np.y = o.y; np.fx = o.fx; np.fy = o.fy
	if ball.owner == o: ball.owner = null; ball.vx = o.vx; ball.vy = o.vy
	if ball.pass_target == o: ball.pass_target = null
	players[idx] = np
	var si = slots.find(o)
	if si >= 0: slots[si] = np
	if controlled == o: controlled = np
	if pk_shooter == o: pk_shooter = np
	slots = players.duplicate()
	emit_popup(np.x, np.y, "WECHSEL #" + str(o.num) + " → #" + str(np.num), "#4cc9f0")
	event.emit("sub", {"out": o, "in": np})

# ---------- Hauptschleife ----------
func update(dt: float) -> void:
	clock += dt
	if state == "kickoff":
		state_t -= dt
		if ball.owner != null: place_owned()
		if state_t <= 0: state = "play"; event.emit("whistle", {})
		return
	if state == "goal" or state == "break":
		state_t -= dt
		for p in players: p.vx *= exp(-3 * dt); p.vy *= exp(-3 * dt)
		physics(dt, false)
		if state_t <= 0:
			if state == "break": _start_period()
			else: reset_positions(1 - last_score_team)
		return
	if state == "so_wait":
		state_t -= dt
		for p in players: p.vx *= exp(-3 * dt); p.vy *= exp(-3 * dt)
		physics(dt, false)
		if state_t <= 0:
			if so.done: end_match()
			else: so_next()
		return
	pk_update(dt)
	if pk_shooter != null and state == "play" and so == null and pkd == null:
		pk_shooter.pk_t += dt
		if ball.owner != pk_shooter or pk_shooter.pk_t > 6: pk_shooter.pk_t = 0; release_pk()
	if state == "setpiece":
		state_t -= dt
		if ball.owner != null: place_owned()
		if state_t <= 0:
			state = "play"; event.emit("whistle", {}); ref("whistle", {})
			if so == null:
				for q in players:
					if q != pk_shooter: q.pk_lock = false   # Art. 30.4: alle dürfen nach dem Pfiff los
		return
	if state != "play": return
	if so != null:
		so_update(dt)
		if state != "play": return
	else:
		time_left -= dt
		if time_left <= 0:
			time_left = 0; end_period(); return
	# Vorteil: Aktion abwarten, dann Strafe (Art. 26.3a)
	if adv != null:
		adv.t += dt
		var av = adv.v
		var lost = (ball.owner != null and ball.owner.team != av.team) or not players.has(av)
		var saved = ball.owner == null and ball.last_touch != null and ball.last_touch.is_goalie and ball.last_touch.team != av.team
		if lost or saved or adv.t > 3.0:
			var a = adv; adv = null
			_punish(a.f, a.v, a.sev, a.area, not a.area)
			return
	# Freistoß-Ausführender: steht, spielt den Ball mit einer Berührung (Art. 27.2a)
	if fh_taker != null and ball.owner == fh_taker:
		fh_taker.hold_time += dt
		if fh_taker.hold_time > 5.0: _fh_play(fh_taker)
	for p in players:
		p.pickup_cd -= dt; p.save_t -= dt
		if p.ds != null:
			p.ds.t += dt
			if ball.owner != p or state != "play": p.ds = null
			elif p.ds.t >= p.ds.dur:
				var a2 = p.ds.args; var pt = p.ds.get("pt"); p.ds = null
				_shoot_now(p, a2[0], a2[1], a2[2], a2[3], a2[4])
				if pt != null: ball.pass_target = pt
		if p.wind != null:
			p.wind.t += dt
			if ball.owner != p or state != "play": p.wind = null
			elif p.wind.t >= p.wind.dur:
				var a = p.wind.args; p.wind = null
				shoot(p, a[0], a[1], a[2], a[3], a[4]); shots[p.team] += 1; warn45 = false
	update_sin_bin(dt)
	update_energy(dt)
	if charging and ball.owner != controlled: charging = false
	for t in 2:
		var best = null; var bd := 1e9; var px = ball.x + ball.vx * 0.2; var py = ball.y + ball.vy * 0.2
		for p in players:
			if p.team != t or p.is_goalie: continue
			var d = hyp(p.x - px, p.y - py)
			if d < bd: bd = d; best = p
		chaser[t] = best
	for t in 2:
		team_brain(t, dt)
		var B = tbs[t]
		if B.chaser != null and B.chaser != (controlled if t == 0 else null) and players.has(B.chaser): chaser[t] = B.chaser
	if pending_shot != null:
		pending_shot.t -= dt
		if ball.owner != controlled: pending_shot = null
		elif pending_shot.t <= 0:
			var q = pending_shot; pending_shot = null; user_shoot(q.c, q.type)
	for p in players.duplicate():
		update_tricks(p, dt)
		update_tackle(p, dt)
		var me = p == controlled and not ai_all and not (pkd != null and pkd.role == "keep")   # beim Halten steuert man den Torwart
		if not me: p.sprinting = false; p.stamina = min(1.0, p.stamina + 0.2 * dt)
		if pkd != null and (p == pkd.shooter or p == pkd.gk): pk_drive(p, dt)
		elif p.wrap_t > 0 or p.tunnel_run > 0: pass
		elif p.pk_lock: p.vx *= 0.85; p.vy *= 0.85; p.effort = 0; p.sprinting = false
		elif me: user_control(p, dt)
		elif p.is_goalie: ai_goalie(p, dt)
		else: ai_field(p, dt)
		if p == fh_taker and ball.owner == p: p.vx = 0; p.vy = 0; p.effort = 0
		if not p.is_goalie and not me and not p.look and not p.watch and not (p.spin_t > 0) and not (p.tk >= 0):
			var sp = hyp(p.vx, p.vy)
			if sp > 0.6:
				p.fx += (p.vx / sp - p.fx) * min(1.0, dt * 10); p.fy += (p.vy / sp - p.fy) * min(1.0, dt * 10)
				var l = max(hyp(p.fx, p.fy), 0.001); p.fx /= l; p.fy /= l
	physics(dt, true)
	for p in players:
		if p.ot == null: continue
		p.ot.t -= dt
		if p.ot.t <= 0 or p != controlled or (ball.owner != null and ball.owner != p): p.ot = null; continue
		if ball.owner == p or (hyp(ball.x - p.x, ball.y - p.y) < p.r + 0.75 and ball.h < 0.7):
			var ty = p.ot.type; var in_v = hyp(ball.vx, ball.vy); p.ot = null
			ball.owner = p; ball.x = p.x + p.fx * 0.6; ball.y = p.y + p.fy * 0.6
			user_shoot(0.85 if ty == "slap" else 0.75, ty, max(6.0, in_v))
	update_carry(dt)
	if state != "play": return
	possession()
	if so == null:
		possession_clock(dt)
		if state == "play": protection_zone(dt)
	if state != "play": return
	switch_t -= dt
	if switch_t <= 0 and (ball.owner == null or ball.owner.team != 0) and not (ball.pass_target != null and ball.pass_target.team == 0):
		var n = chaser[0]
		if n != null and controlled != null and n != controlled and hyp(controlled.x - ball.x, controlled.y - ball.y) - hyp(n.x - ball.x, n.y - ball.y) > 3:
			set_controlled(n)

func end_match() -> void:
	pkd = null
	state = "end"
	event.emit("end", {"score": score.duplicate(), "shots": shots.duplicate(), "so": so.goals.duplicate() if so != null else null, "period": period})

# ---------- Strafstoß-Duell (Penalty 5,40 m, direkter Freistoß 7,40 m, Penaltyschießen) ----------
# Art. 29/30/32: Schütze und Torwart stehen bis zum Pfiff still (Torwart: Vorderachsen auf der Linie).
# Nach dem Pfiff darf der Schütze direkt schießen oder auf das Tor zulaufen; im Penaltyschießen 5 s Zeit.
# Torwart bewegt sich zu früh -> Gelb + Wiederholung; Schütze läuft zu früh los -> Gelb + indirekter Freistoß.
# Das Tor ist in 9 Felder geteilt (Index = Reihe * 3 + Spalte, Reihe 0 = unten, Spalte 0 = links aus Sicht des Schützen).
const PK_ROW_H = [0.17, 0.52, 0.86]
var pkd = null

func pk_cell_pos(cell: int, dir: float) -> Vector2:
	var col = cell % 3; var row = cell / 3
	return Vector2(H / 2 + (col - 1) * (GW / 3.0) * 0.98 * dir, PK_ROW_H[row])

func pk_begin(v, args: Array) -> void:
	pkd = null
	if ai_all: return
	var gk = _opp_goalie(v.team)
	if gk == null: return
	var dir = team_dir(v.team)
	pkd = {"role": "shoot" if v.team == 0 else "keep", "shooter": v, "gk": gk, "dir": dir, "gx": opp_goal_x(v.team),
		"cell": 4, "gk_sel": 4, "gk_cell": -1, "commit_t": -1.0, "t": 0.0, "fired": false, "release_t": -1.0,
		"flight": null, "res": "", "res_t": 0.0, "anlauf": false, "feint_t": -9.0, "feints": 0, "args": args,
		"dist": args[2], "plan": null, "gk_bf": 0.0}
	if pkd.role == "keep":
		# KI-Schütze: Anlauf, evtl. Finte, Zielfeld nach typischer Verteilung (unten außen am häufigsten)
		var w = [3.0, 1.0, 3.0, 2.0, 0.6, 2.0, 2.2, 0.8, 2.2]
		var tot := 0.0
		for x in w: tot += x
		var r = randf() * tot; var cell := 0
		for i in 9:
			r -= w[i]
			if r <= 0: cell = i; break
		var ra = randf_range(0.3, 1.6)
		pkd.plan = {"cell": cell, "ra": ra, "stop": randf_range(2.6, args[2]), "feint": randf() < 0.35,
			"fire_t": ra + randf_range(0.15, 0.7), "type": "slap" if randf() < 0.4 else "wrist", "c": randf_range(0.6, 1.0)}

func pk_input(name: String, down: bool) -> bool:
	if pkd == null: return false
	if state != "setpiece" and state != "play": return true
	var pre = state == "setpiece"
	if name.begins_with("cell_"):
		var c = int(name.substr(5))
		if pkd.role == "shoot": pkd.cell = c
		else:
			pkd.gk_sel = c
			if down: pk_commit(c)
		return true
	if pkd.role == "shoot":
		if pkd.fired: return true
		if pre:
			if down and name in ["slap", "wrist", "pass"]: pk_shooter_early()
			return true
		match name:
			"slap", "wrist":
				if down:
					if not charging: charging = true; charge_t = 0; charge_type = name
				elif charging and charge_type == name:
					charging = false; pk_fire(name, min(1.0, charge_t / CHARGE_T[name]))
			"pass": pkd.anlauf = down
			"trick":
				if down and pkd.feints < 2 and do_trick(pkd.shooter, "fake"):
					pkd.feints += 1; pkd.feint_t = pkd.t
		return true
	# Torwart
	if name == "slap" and down: pk_commit(pkd.gk_sel)
	return true

func pk_commit(cell: int) -> void:
	if pkd.commit_t >= 0: return
	if state == "setpiece":
		pk_gk_early(); return
	pkd.gk_cell = cell; pkd.commit_t = pkd.t
	pk_gk_pose(cell)

## Torwart springt in Richtung Feld: Pantalla zur Seite, unten Knie/Schienen, oben aufrecht mit der Fanghand
func pk_gk_pose(cell: int) -> void:
	var g = pkd.gk
	var p = pk_cell_pos(cell, pkd.dir)
	g.bf_dx = 0.0; g.bf_dy = clamp((p.x - g.y) * 1.6, -1.0, 1.0)
	pkd.gk_bf = 1.0
	g.bf_h = PK_ROW_H[cell / 3]

func _yellow(f, why: String) -> void:
	emit_popup(f.x, f.y, "GELBE KARTE", "#facc15")
	event.emit("card", {"kind": "yellow", "team": f.team, "num": f.num})
	ref("card", {"x": f.x, "y": f.y, "card": "yellow", "team": f.team, "num": f.num})
	event.emit("banner", {"text": "GELBE KARTE", "sub": why})

func pk_gk_early() -> void:
	var a = pkd.args; var g = pkd.gk
	_yellow(g, "Torwart vor dem Pfiff bewegt – Wiederholung (Art. 30)")
	event.emit("whistle", {})
	var v = pkd.shooter
	penalty(v, "WIEDERHOLUNG · Gelb für den Torwart (zu früh bewegt)", a[2], a[3], a[4])
	if pkd != null: pkd.args = a
	if so != null: pk_shooter = v

func pk_shooter_early() -> void:
	var v = pkd.shooter; var bx = ball.x; var by = ball.y
	_yellow(v, "Schütze vor dem Pfiff losgelaufen (Art. 30)")
	pkd = null; charging = false
	if so != null: state = "play"; so_result(false, "Zu früh losgelaufen"); return
	release_pk()
	ifh(1 - v.team, bx, by, "INDIREKTER FREISTOSS", "Schütze zu früh – Freistoß für " + team(1 - v.team).id)

func _gauss() -> float:
	return (randf() + randf() + randf() - 1.5) * 1.15

func pk_fire(type: String, c: float) -> void:
	if pkd == null or pkd.fired: return
	var v = pkd.shooter; var dir = pkd.dir; var gx = pkd.gx
	if ball.owner != v: return
	var cell: int = pkd.cell if pkd.role == "shoot" else pkd.plan.cell
	# KI-Schütze liest einen Torwart, der zu früh springt, und schießt in die andere Ecke
	if pkd.role == "keep" and pkd.commit_t >= 0 and randf() < 0.8:
		var gc = pkd.gk_cell % 3
		var opts = []
		for i in 9:
			if abs(i % 3 - gc) == 2 or (gc == 1 and i % 3 != 1): opts.append(i)
		cell = opts[randi() % opts.size()]
	pkd.cell = cell
	var slap = type == "slap"
	var spd = (14.0 + 14.0 * c) if slap else (10.0 + 9.0 * c)
	var skill = 1.0 if v.team == 0 else [1.25, 1.0, 0.8][settings.diff]
	var tp = pk_cell_pos(cell, dir)
	var ey = _gauss() * (0.06 + (0.12 * c if slap else 0.03)) * skill
	var eh = _gauss() * (0.05 + (0.1 * c if slap else 0.03)) * skill + (0.25 * (c - 0.88) / 0.12 if slap and c > 0.88 else 0.0)
	var ty = tp.x + ey; var th = max(0.06, tp.y + eh)
	var bx = v.x + v.fx * (v.r + 0.3)
	var D = max(0.5, abs(gx - bx)); var dy = ty - v.y
	var L = hyp(D, dy)
	var q = min(0.95, 0.55 * L / spd)
	var T = -log(1.0 - q) / 0.55
	var vh = (th - 0.05 + 4.9 * T * T) / T
	var wide = abs(ty - H / 2) > GW / 2 - BR * 0.5 or th > GH - BR * 0.5
	pkd.fired = true; pkd.release_t = pkd.t + (0.3 if slap else 0.22)
	pkd.flight = {"T": T, "wide": wide, "done": false, "ghost": true, "cell": cell, "spd": spd, "ty": ty, "th": th}
	charging = false
	# KI-Torwart rät beim Abschuss (Finte kurz vorher -> öfter falsch)
	if pkd.role == "shoot":
		var pc = [0.3, 0.4, 0.5][settings.diff] * (0.45 if pkd.t - pkd.feint_t < 0.7 else 1.0)
		var gcol = cell % 3 if randf() < pc else ((cell % 3 + 1 + randi() % 2) % 3)
		var grow = cell / 3 if randf() < 0.6 else randi() % 3
		pkd.gk_cell = grow * 3 + gcol; pkd.commit_t = pkd.release_t + randf_range(-0.05, 0.12)
	v.wind = {"t": 0.0, "dur": 0.3 if slap else 0.22, "type": type, "args": [D / L * dir, dy / L, spd, type, vh]}
	v.wind_dur = v.wind.dur
	event.emit("pk_shot", {"cell": cell, "type": type, "c": c})

func pk_save_p(gk_cell: int, cell: int, spd: float) -> float:
	var col = cell % 3; var row = cell / 3
	var p := 0.0
	if gk_cell < 0:
		p = ([0.75, 0.7, 0.5][row] if col == 1 else [0.12, 0.06, 0.04][row])
	else:
		var gc = gk_cell % 3; var gr = gk_cell / 3
		var dc = abs(gc - col); var dr = abs(gr - row)
		if dc == 0: p = [0.9, 0.55, 0.2][dr]
		elif dc == 1: p = [0.45, 0.22, 0.06][dr]
		else: p = 0.02
	# Schlägerseite des Torwarts (aus Schützensicht links, Spalte 0): kein Block nach rechts -> mittel/hoch schwerer zu halten
	if col == 0 and row >= 1: p *= 0.72
	return p * clamp(1.35 - spd / 45.0, 0.7, 1.1)

## Läuft in jedem Physik-Teilschritt: kurz vor dem Torwart wird entschieden (Parade / Tor / daneben)
func pk_ball_step() -> void:
	var f = pkd.flight
	if f == null or f.done or ball.owner != null: return
	var d = (pkd.gx - ball.x) * pkd.dir
	if d > 1.05: return
	f.done = true
	if f.wide: f.ghost = false; pkd.res = "miss"; event.emit("pk_result", {"res": "miss"}); return
	var gk = pkd.gk
	var k := 1.0
	if pkd.role == "keep":
		if pkd.commit_t < 0: k = 1.0
		elif pkd.commit_t > pkd.release_t:
			k = clamp(1.0 - (pkd.commit_t - pkd.release_t) / (f.T * 0.9), 0.0, 1.0)
	var sp = pk_save_p(pkd.gk_cell, f.cell, f.spd) * k
	if pkd.role == "keep" and pkd.commit_t >= 0 and k < 1.0:
		sp = max(sp, pk_save_p(-1, f.cell, f.spd) * (1.0 - k))
	if randf() < sp:
		ball.vx = -ball.vx * 0.22; ball.vy = ball.vy * 0.3 + (randf() - 0.5) * 3.0
		ball.vh = (1.2 + randf() * 1.6) if f.cell / 3 == 2 else max(ball.vh * 0.2, 0.6)
		ball.last_touch = gk; touched(gk); ball.lift = null; ball.pass_target = null
		gk.save_t = 1; emit_popup(gk.x, gk.y, "PARADE!", "#4cc9f0"); sfx("save")
		pkd.res = "save"; f.ghost = false
		event.emit("pk_result", {"res": "save"})
	else:
		pkd.res = "goal"

func pk_drive(p, dt: float) -> void:
	var v = pkd.shooter; var g = pkd.gk; var dir = pkd.dir
	if p == g:
		p.vx = 0; p.vy = 0; p.effort = 0
		p.x = move_toward(p.x, pkd.gx - dir * 0.42, dt * 2.0)
		p.fx = -dir; p.fy = 0
		var tgt = pkd.gk_bf if pkd.commit_t >= 0 and pkd.t >= pkd.commit_t else 0.0
		p.bf = move_toward(p.bf, tgt, dt * (4.5 if tgt > p.bf else 2.6))
		return
	# Schütze
	p.effort = 0; p.sprinting = false
	if pkd.fired or state != "play":
		p.vx *= 0.85; p.vy *= 0.85; return
	var front = (pkd.gx - p.x) * dir
	var go := false; var sp := 0.0
	if pkd.role == "shoot":
		go = pkd.anlauf and front > 2.4; sp = 2.0 if charging else 3.2
		if charging: charge_t += dt
	else:
		var pl = pkd.plan
		go = pkd.t < pl.ra and front > pl.stop; sp = 3.4
		if pl.feint and pkd.feints == 0 and pkd.t > pl.ra * 0.6:
			if do_trick(p, "fake"): pkd.feints = 1; pkd.feint_t = pkd.t
		if pkd.t >= pl.fire_t: pk_fire(pl.type, pl.c)
	if go:
		p.vx = dir * sp; p.vy = (H / 2 - p.y) * 1.5; p.fx = dir; p.fy = 0
	else:
		p.vx *= 0.8; p.vy *= 0.8
	if pkd.role == "keep" and not pkd.fired:
		# Körpersprache: kurz vor dem Schuss dreht der KI-Schütze Schultern/Kelle leicht zur Zielseite –
		# bei geplanter Finte zeigt er zuerst bewusst auf die falsche Seite
		var pl = pkd.plan; var side = (pl.cell % 3) - 1
		if pl.feint and pkd.feints == 0: side = -side if side != 0 else (1 if randf() < 0.5 else -1)
		var k = clamp((pkd.t - pl.ra * 0.5) / 0.6, 0.0, 1.0)
		var lat = side * dir * 0.32 * k
		p.fx = dir; p.fy = lat; var l = hyp(p.fx, p.fy); p.fx /= l; p.fy /= l

func pk_update(dt: float) -> void:
	if pkd == null: return
	if state == "play":
		pkd.t += dt
		if not pkd.fired:
			var mv = move_vec
			if mv.length() > 0.35:
				var col = 0 if mv.x < -0.35 else (2 if mv.x > 0.35 else 1)
				var row = 2 if mv.y < -0.35 else (0 if mv.y > 0.35 else 1)
				if pkd.role == "shoot": pkd.cell = row * 3 + col
				elif pkd.commit_t < 0: pkd.gk_sel = row * 3 + (2 - col)
			# Ohne Schuss: im Spiel nach 8 s automatisch schlenzen, im Penaltyschießen regelt so_update die 5 s
			if pkd.role == "shoot" and so == null and pkd.t > 8.0: pk_fire("wrist", 0.5)
		if pkd.res != "": pkd.res_t += dt
		var gone = pkd.fired and ball.owner == null and pkd.t - pkd.release_t > 0.3 and (hyp(ball.vx, ball.vy) < 1.0 or pkd.res_t > 1.4)
		if so == null and (gone or (pkd.fired and ball.owner != null and ball.owner != pkd.shooter)):
			pkd = null; release_pk()
	elif state == "setpiece":
		var mv = move_vec
		if mv.length() > 0.35:
			var col = 0 if mv.x < -0.35 else (2 if mv.x > 0.35 else 1)
			var row = 2 if mv.y < -0.35 else (0 if mv.y > 0.35 else 1)
			if pkd.role == "shoot": pkd.cell = row * 3 + col
			else: pkd.gk_sel = row * 3 + (2 - col)
	elif state != "so_wait":
		pkd = null
