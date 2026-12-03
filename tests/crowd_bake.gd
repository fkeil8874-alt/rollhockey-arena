extends SceneTree
## Rendert das Zuschauer-Bildblatt: 6 Personen (2 Körper × 3 Hauttöne) × 6 Posen, Hintergrund transparent.
## Ergebnis: res://models/crowd/crowd_atlas.png (Zeile = Person, Spalte = Pose)
const Fan = preload("res://scripts/fan.gd")
const CW := 160; const CH := 240; const SS := 2
var vp: SubViewport
var fan
var people = []
var pi := 0; var fr := 0; var wait := 0
var atlas: Image

func _initialize():
	var skins = [Vector3(1.0, 0.96, 0.93), Vector3(0.86, 0.74, 0.64), Vector3(0.58, 0.44, 0.35)]
	for v in 2:
		for s in skins: people.append([v, s])
	atlas = Image.create(CW * 6, CH * people.size(), false, Image.FORMAT_RGBA8)
	vp = SubViewport.new()
	vp.size = Vector2i(CW * SS, CH * SS)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#cfd6e6"); env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	var we := WorldEnvironment.new(); we.environment = env; vp.add_child(we)
	var key := DirectionalLight3D.new(); key.rotation_degrees = Vector3(-35, 15, 0); key.light_energy = 1.3; vp.add_child(key)
	var fill := DirectionalLight3D.new(); fill.rotation_degrees = Vector3(-10, 160, 0); fill.light_energy = 0.35; vp.add_child(fill)
	var cam := Camera3D.new(); cam.projection = Camera3D.PROJECTION_ORTHOGONAL; cam.size = 1.95
	cam.position = Vector3(0, 0.98, 4.0); cam.rotation_degrees = Vector3(-6, 0, 0)
	vp.add_child(cam); cam.current = true
	_new_fan()

func _new_fan():
	if fan != null: fan.queue_free()
	fan = Fan.new(); fan.setup(people[pi][0], people[pi][1])
	fan.position = Vector3(0, 0, -0.15)
	vp.add_child(fan)
	wait = 3

func _process(_dt):
	if wait > 0:
		wait -= 1
		if wait == 1: fan.pose(fr, pi)
		return false
	fan.pose(fr, pi)
	var img := vp.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	img.resize(CW, CH, Image.INTERPOLATE_LANCZOS)
	atlas.blit_rect(img, Rect2i(0, 0, CW, CH), Vector2i(fr * CW, pi * CH))
	fr += 1
	if fr >= 6:
		fr = 0; pi += 1
		if pi >= people.size():
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://models/crowd"))
			atlas.save_png(ProjectSettings.globalize_path("res://models/crowd/crowd_atlas.png"))
			print("ATLAS gespeichert ", atlas.get_size())
			return true
		_new_fan()
	else:
		wait = 2
	return false
