extends Control
## Touch-Steuerung: links Joystick (frei platzierbar), rechts 4 Knöpfe.
## Mit Ball: SCHUSS (halten = aufladen), SCHLENZEN, PASS, TRICK. Ohne Ball: STOCHERN, FEGEN, WECHSEL.

signal pressed(name: String, down: bool)

var move = Vector2.ZERO
var has_ball = false
var enabled = true
var joy_id = -1
var joy_center = Vector2.ZERO
var held = {}             # touch index -> button name
const JOY_R := 85.0
const FONT = preload("res://fonts/BarlowCondensed-BlackItalic.ttf")

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _buttons() -> Dictionary:
	var s = size
	var u = clamp(s.y / 720.0, 0.6, 1.4)
	return {
		"slap": {"pos": Vector2(s.x - 120 * u, s.y - 120 * u), "r": 74 * u, "label": "SCHUSS" if has_ball else "STOCHERN", "col": Color("#d4ff00") if has_ball else Color("#ff4d6d")},
		"wrist": {"pos": Vector2(s.x - 120 * u, s.y - 285 * u), "r": 58 * u, "label": "SCHLENZEN" if has_ball else "FEGEN", "col": Color("#ffffff") if has_ball else Color("#ffb020")},
		"pass": {"pos": Vector2(s.x - 275 * u, s.y - 90 * u), "r": 60 * u, "label": "PASS" if has_ball else "WECHSEL", "col": Color("#5ad1ff")},
		"trick": {"pos": Vector2(s.x - 265 * u, s.y - 235 * u), "r": 46 * u, "label": "TRICK", "col": Color("#b892ff")},
	}

func _input(e: InputEvent) -> void:
	if not enabled or not visible: return
	if e is InputEventScreenTouch:
		if e.pressed:
			var hit = ""
			var bt = _buttons()
			for k in bt:
				if e.position.distance_to(bt[k].pos) < bt[k].r * 1.15: hit = k
			if hit != "":
				held[e.index] = hit; pressed.emit(hit, true)
				Input.vibrate_handheld(12)   # kurzes Feedback (Android; iOS-Browser ignoriert es)
			elif e.position.x < size.x * 0.5 and joy_id < 0:
				joy_id = e.index; joy_center = e.position; move = Vector2.ZERO
		else:
			if e.index == joy_id: joy_id = -1; move = Vector2.ZERO
			if held.has(e.index): pressed.emit(held[e.index], false); held.erase(e.index)
		queue_redraw()
	elif e is InputEventScreenDrag and e.index == joy_id:
		var v: Vector2 = (e.position - joy_center) / JOY_R
		if v.length() > 1.0:
			joy_center = e.position - v.normalized() * JOY_R   # Joystick wandert mit
			v = v.normalized()
		move = v
		queue_redraw()

var _last_key = ""
var charge := -1.0        # Schuss-Aufladung 0..1 (-1 = lädt nicht)
var charge_btn := ""

func set_charge(c: float, kind: String) -> void:
	if c < 0 and charge < 0: return
	charge = c; charge_btn = kind
	queue_redraw()

func _process(_dt: float) -> void:
	# Nur neu zeichnen, wenn sich etwas sichtbar ändert (spart auf dem Handy mehrere ms pro Bild)
	var k = "%s|%s|%s|%d" % [has_ball, enabled, size, held.size()]
	if k != _last_key:
		_last_key = k; queue_redraw()

func _draw() -> void:
	if not enabled: return
	var font = FONT
	if joy_id >= 0:
		draw_circle(joy_center, JOY_R, Color(0.03, 0.05, 0.1, 0.5))
		draw_arc(joy_center, JOY_R, 0, TAU, 48, Color(1, 1, 1, 0.5), 2.0)
		draw_circle(joy_center + move * JOY_R, 34, Color(1, 1, 1, 0.85))
	else:
		var c = Vector2(150, size.y - 150)
		draw_arc(c, JOY_R, 0, TAU, 48, Color(1, 1, 1, 0.25), 2.0)
		draw_string(font, c + Vector2(-38, 6), "LAUFEN", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1, 1, 1, 0.4))
	var bt = _buttons()
	for k in bt:
		var b = bt[k]
		var on = held.values().has(k)
		draw_circle(b.pos, b.r, b.col if on else Color(0.03, 0.035, 0.05, 0.6))
		draw_arc(b.pos, b.r, 0, TAU, 48, b.col, 3.0)
		var fs = int(b.r * 0.4)
		var w = font.get_string_size(b.label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(font, b.pos + Vector2(-w / 2, fs * 0.35), b.label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("#111111") if on else Color.WHITE)
		# Aufladering: füllt sich beim Halten, wird bei voller Kraft weiß und pulsiert
		if charge >= 0 and k == charge_btn:
			var full = charge >= 0.999
			var col = Color.WHITE if full else b.col.lightened(0.3)
			var wdt = 9.0 if not full else 9.0 + 3.0 * sin(Time.get_ticks_msec() * 0.03)
			draw_arc(b.pos, b.r + 12, -PI / 2, -PI / 2 + TAU * charge, 64, col, wdt, true)
