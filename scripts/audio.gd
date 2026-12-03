extends Node
## Hallenatmosphäre und Spielgeräusche – komplett im Code erzeugt (keine Fremd-Dateien):
## Publikum (Rauschen mit Wellen), Pfiff, Schlägerschuss, Bande, Pfosten, Torhorn, Jubel.

const RATE := 22050
var streams := {}
var crowd: AudioStreamPlayer
var cheer_p: AudioStreamPlayer
var pool := []
var crowd_level := 0.0
var crowd_target := -18.0
var clap_p: AudioStreamPlayer
var drum_p: AudioStreamPlayer
var hype := 0.0

func _ready() -> void:
	streams.whistle = _make(_whistle())
	streams.hit = _make(_hit(0.09, 900.0))
	streams.slap = _make(_hit(0.13, 600.0))
	streams.bounce = _make(_hit(0.05, 1400.0))
	streams.post = _make(_post())
	streams.horn = _make(_horn())
	streams.tick = _make(_hit(0.025, 2400.0))
	# Hallenhall: alle Geräusche laufen über einen Bus mit Nachhall
	var bi := AudioServer.bus_count
	AudioServer.add_bus(bi); AudioServer.set_bus_name(bi, "Hall"); AudioServer.set_bus_send(bi, "Master")
	var rv := AudioEffectReverb.new(); rv.room_size = 0.78; rv.damping = 0.45; rv.wet = 0.2; rv.dry = 0.9; rv.spread = 0.8; rv.predelay_msec = 40
	AudioServer.add_bus_effect(bi, rv)
	var c := _loop(_babble(3.0, 18), 3.0)
	streams.crowd = c
	streams.cheer = _make(_cheer(3.0))
	crowd = _player(c, -18); crowd.play()
	clap_p = _player(_loop(_claps(2.0), 2.0), -60); clap_p.play()
	drum_p = _player(_loop(_drum(2.0), 2.0), -60); drum_p.play()
	cheer_p = _player(streams.cheer, -6)
	for i in 8:
		pool.append(_player(null, 0))

func play(name: String, vol := 0.0, pitch := 1.0) -> void:
	if not streams.has(name): return
	for p in pool:
		if not p.playing:
			p.stream = streams[name]; p.volume_db = vol; p.pitch_scale = pitch; p.play(); return

func cheer(level := 1.0) -> void:
	cheer_p.volume_db = lerpf(-14.0, -2.0, clampf(level, 0.0, 1.0)); cheer_p.play()

func set_excitement(x: float) -> void:
	crowd_target = lerpf(-20.0, -9.0, clampf(x, 0.0, 1.0))

## Stimmung der Fans (0..1): ab 0.2 Klatschen, ab 0.3 Trommel
func set_hype(x: float) -> void:
	hype = x

func _process(dt: float) -> void:
	crowd.volume_db = move_toward(crowd.volume_db, crowd_target, dt * 6.0)
	var ct := lerpf(-40.0, -11.0, clampf((hype - 0.15) / 0.5, 0.0, 1.0))
	clap_p.volume_db = move_toward(clap_p.volume_db, ct, dt * 25.0)
	var dtg := lerpf(-40.0, -8.0, clampf((hype - 0.25) / 0.35, 0.0, 1.0))
	drum_p.volume_db = move_toward(drum_p.volume_db, dtg, dt * 20.0)

func _player(st, vol: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new(); p.stream = st; p.volume_db = vol; p.bus = "Hall"; add_child(p)
	return p

func _loop(data: PackedFloat32Array, dur: float) -> AudioStreamWAV:
	var fade := int(0.15 * RATE); var n := data.size()
	for i in fade:
		var k := float(i) / fade
		data[i] = data[i] * k + data[n - fade + i] * (1.0 - k)
	var w := _make(data); w.loop_mode = AudioStreamWAV.LOOP_FORWARD; w.loop_end = int(dur * RATE) - fade
	return w

## Stimmengewirr: viele "Stimmen" = Rauschen durch zwei Vokal-Resonanzen (Formanten), in Silben zerhackt
func _babble(dur: float, voices: int) -> PackedFloat32Array:
	var n := int(dur * RATE); var out := PackedFloat32Array(); out.resize(n)
	var rng := RandomNumberGenerator.new(); rng.seed = 3
	for v in voices:
		var f1 := rng.randf_range(300.0, 800.0); var f2 := rng.randf_range(900.0, 2300.0)
		var pitch := rng.randf_range(0.8, 1.25)
		var r := 0.985
		var a1 := 2 * r * cos(TAU * f1 * pitch / RATE); var a2 := 2 * r * cos(TAU * f2 * pitch / RATE)
		var y1 := 0.0; var y2 := 0.0; var z1 := 0.0; var z2 := 0.0
		var syl := rng.randf_range(3.0, 6.0); var off := rng.randf() * 10.0
		var vol := rng.randf_range(0.5, 1.0) / sqrt(float(voices))
		for i in n:
			var t := float(i) / RATE
			var e := maxf(0.0, sin(TAU * syl * t + off)) * (0.6 + 0.4 * sin(TAU * 0.4 * t + off))
			var x := (rng.randf() * 2.0 - 1.0) * e
			var y := x + a1 * y1 - r * r * y2; y2 = y1; y1 = y
			var z := x + a2 * z1 - r * r * z2; z2 = z1; z1 = z
			out[i] += (y * 0.03 + z * 0.018) * vol
	return out

## Klatschen: viele kurze, helle Rauschimpulse zu zufälligen Zeiten
func _claps(dur: float) -> PackedFloat32Array:
	var n := int(dur * RATE); var out := PackedFloat32Array(); out.resize(n)
	var rng := RandomNumberGenerator.new(); rng.seed = 9
	var count := int(dur * 55)
	for c in count:
		var st := rng.randi_range(0, n - 400); var g := rng.randf_range(0.15, 0.4)
		var lp := 0.0
		for i in 300:
			var nz := rng.randf() * 2.0 - 1.0
			var hp := nz - lp; lp += (nz - lp) * 0.3
			out[st + i] += hp * g * exp(-float(i) / 45.0)
	return out

## Fan-Trommel (Bombo): "bum - bum - bum bum bum" in 2 s
func _drum(dur: float) -> PackedFloat32Array:
	var n := int(dur * RATE); var out := PackedFloat32Array(); out.resize(n)
	for bt in [0.0, 0.5, 1.0, 1.25, 1.5]:
		var st := int(bt * RATE)
		for i in int(0.4 * RATE):
			if st + i >= n: break
			var t := float(i) / RATE
			var f := 62.0 + 40.0 * exp(-t * 30.0)
			out[st + i] += (sin(TAU * f * t) * 0.9 + (randf() - 0.5) * 0.15 * exp(-t * 60.0)) * exp(-t * 7.0)
	return out

func _make(data: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray(); bytes.resize(data.size() * 2)
	for i in data.size():
		bytes.encode_s16(i * 2, int(clampf(data[i], -1.0, 1.0) * 32000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS; s.mix_rate = RATE; s.stereo = false; s.data = bytes
	return s

func _whistle() -> PackedFloat32Array:
	var n := int(0.55 * RATE); var out := PackedFloat32Array(); out.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := 2900.0 + 180.0 * sin(TAU * 32.0 * t)       # Triller der Pfeifenkugel
		ph += TAU * f / RATE
		var env := minf(1.0, t / 0.02) * minf(1.0, (0.55 - t) / 0.08)
		out[i] = (sin(ph) * 0.55 + (randf() - 0.5) * 0.12) * env * 0.8
	return out

func _hit(dur: float, freq: float) -> PackedFloat32Array:
	var n := int(dur * RATE); var out := PackedFloat32Array(); out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var env := exp(-t * 60.0)
		lp += ((randf() * 2 - 1) - lp) * 0.5
		out[i] = (lp * 0.7 + sin(TAU * freq * t) * 0.4) * env
	return out

func _post() -> PackedFloat32Array:
	var n := int(0.6 * RATE); var out := PackedFloat32Array(); out.resize(n)
	for i in n:
		var t := float(i) / RATE
		out[i] = (sin(TAU * 1750 * t) * 0.5 + sin(TAU * 2630 * t) * 0.3 + sin(TAU * 4100 * t) * 0.15) * exp(-t * 7.0) * 0.8
	return out

func _horn() -> PackedFloat32Array:
	var n := int(1.6 * RATE); var out := PackedFloat32Array(); out.resize(n)
	for i in n:
		var t := float(i) / RATE
		var env := minf(1.0, t / 0.05) * minf(1.0, (1.6 - t) / 0.2)
		var s := 0.0
		for f in [233.0, 277.0, 349.0]:
			s += (fmod(t * f, 1.0) * 2.0 - 1.0) * 0.22
		out[i] = s * env * 0.7
	return out

func _crowd(dur: float) -> PackedFloat32Array:
	var n := int(dur * RATE); var out := PackedFloat32Array(); out.resize(n)
	var a := 0.0; var b := 0.0
	for i in n:
		var t := float(i) / RATE
		a += ((randf() * 2 - 1) - a) * 0.08          # tiefes Rauschen (Stimmengewirr)
		b += ((randf() * 2 - 1) - b) * 0.35
		var wob := 0.75 + 0.25 * sin(TAU * t / dur * 3.0) * sin(TAU * t / dur * 5.0)
		out[i] = (a * 1.6 + b * 0.25) * wob * 0.55
	# Übergang glätten, damit die Schleife nicht knackt
	var fade := int(0.2 * RATE)
	for i in fade:
		var k := float(i) / fade
		out[i] = out[i] * k + out[n - fade + i] * (1.0 - k)
	return out

func _cheer(dur: float) -> PackedFloat32Array:
	var n := int(dur * RATE); var out := PackedFloat32Array(); out.resize(n)
	var a := 0.0; var b := 0.0
	for i in n:
		var t := float(i) / RATE
		a += ((randf() * 2 - 1) - a) * 0.22
		b += ((randf() * 2 - 1) - b) * 0.6
		var env := minf(1.0, t / 0.25) * exp(-maxf(0.0, t - 0.8) * 1.4)
		out[i] = (a * 1.2 + b * 0.3) * env * 0.9
	return out
