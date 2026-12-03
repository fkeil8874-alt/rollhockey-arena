extends Node3D
## Sitzender Zuschauer (Rocketbox-Figur) für das Zuschauer-Bildblatt. Posen: 0/1 ruhig, 2/3 klatschen, 4/5 jubeln.
const Avatar = preload("res://scripts/avatar.gd")
const BN = ["Hips","Spine","Spine1","Spine2","Neck","Head","LeftArm","LeftForeArm","LeftHand","RightArm","RightForeArm","RightHand","LeftUpLeg","LeftLeg","LeftFoot","LeftToeBase","RightUpLeg","RightLeg","RightFoot","RightToeBase"]
const CHILD = {"LeftHand": "LeftHandMiddle1", "RightHand": "RightHandMiddle1", "Spine": "Spine1", "Spine1": "Spine2", "Spine2": "Neck", "Neck": "Head",
	"LeftArm": "LeftForeArm", "LeftForeArm": "LeftHand", "RightArm": "RightForeArm", "RightForeArm": "RightHand",
	"LeftUpLeg": "LeftLeg", "LeftLeg": "LeftFoot", "LeftFoot": "LeftToeBase", "RightUpLeg": "RightLeg", "RightLeg": "RightFoot", "RightFoot": "RightToeBase"}

var variant := 0
var skin := Vector3.ONE
var sk: Skeleton3D
var model: Node3D
var B = {}; var rq = {}; var cdir = {}; var len = {}
var MM := Transform3D(); var MMi := Transform3D()
var hips_m := Vector3.ZERO
var F := Vector3.BACK      # schaut zur Kamera (+Z)
var R := Vector3.LEFT
const U := Vector3.UP

func setup(v: int, s: Vector3) -> void:
	variant = v; skin = s

func _ready() -> void:
	var colors = {"jersey": Color(0.93, 0.93, 0.93), "shorts": Color("#283247"), "socks": Color("#283247"), "glove": Color.BLACK,
		"skin": skin, "shoe": Color("#1b1c20"), "bare_hands": true, "legs_cloth": true}
	var av = Avatar.create(self, variant, colors)
	model = av.model; sk = av.sk; MM = av.M; MMi = MM.affine_inverse()
	for n in BN:
		var i = sk.find_bone(n); B[n] = i
		rq[n] = sk.get_bone_rest(i).basis.get_rotation_quaternion()
	for k in CHILD:
		cdir[k] = sk.get_bone_rest(sk.find_bone(CHILD[k])).origin.normalized()
	hips_m = MM * sk.get_bone_global_rest(B.Hips).origin
	len = {"leg1": _d("LeftUpLeg", "LeftLeg"), "leg2": _d("LeftLeg", "LeftFoot"), "arm1": _d("LeftArm", "LeftForeArm"), "arm2": _d("LeftForeArm", "LeftHand")}
	# Modell schaut zur Kamera
	rotation.y = 0.0

func _d(a: String, b: String) -> float:
	return sk.get_bone_global_rest(sk.find_bone(a)).origin.distance_to(sk.get_bone_global_rest(sk.find_bone(b)).origin)

func dir_w(x: float, y: float, z: float) -> Vector3: return F * x + U * y + R * z
func l2w(x: float, y: float, z: float) -> Vector3: return global_position + F * x + U * y + R * z
func _bone_world(n: String) -> Vector3: return (sk.global_transform * sk.get_bone_global_pose(B[n])).origin

func aim_bone(n: String, wdir: Vector3) -> void:
	var i = B[n]
	var par = sk.get_bone_parent(i)
	var pq: Quaternion = (sk.global_transform.basis * sk.get_bone_global_pose(par).basis).get_rotation_quaternion()
	var a: Vector3 = (pq.inverse() * wdir).normalized()
	var b: Vector3 = (rq[n] * cdir[n]).normalized()
	sk.set_bone_pose_rotation(i, _from_to(b, a) * rq[n])

static func _from_to(a: Vector3, b: Vector3) -> Quaternion:
	var d = a.dot(b)
	if d > 0.99999: return Quaternion.IDENTITY
	if d < -0.99999:
		var ax = a.cross(Vector3.RIGHT)
		if ax.length() < 0.01: ax = a.cross(Vector3.UP)
		return Quaternion(ax.normalized(), PI)
	return Quaternion(a.cross(b).normalized(), acos(clamp(d, -1.0, 1.0)))

func ik2(bu: String, bl: String, target: Vector3, pole: Vector3, l1: float, l2: float) -> Vector3:
	var A = _bone_world(bu)
	var d = target - A
	var dist = d.length(); d = d.normalized()
	dist = clamp(dist, abs(l1 - l2) + 0.02, l1 + l2 - 0.002)
	var n = pole - d * pole.dot(d)
	if n.length_squared() < 1e-6: n = Vector3.UP
	n = n.normalized()
	var cos_a = clamp((l1 * l1 + dist * dist - l2 * l2) / (2 * l1 * dist), -1.0, 1.0)
	var sin_a = sqrt(1 - cos_a * cos_a)
	var J = A + d * (l1 * cos_a) + n * (l1 * sin_a)
	aim_bone(bu, J - A)
	aim_bone(bl, A + d * dist - J)
	return J

## Pose setzen. Ursprung = Boden unter dem Sitz, Sitzhöhe 0,45 m, Füße 0,42 m davor.
func pose(frame: int, seed_v: int) -> void:
	for n in BN: sk.set_bone_pose_rotation(B[n], rq[n])
	var rnd := RandomNumberGenerator.new(); rnd.seed = seed_v * 31 + 7
	var stand := false
	var hip_y := 0.53 if not stand else (0.95 if frame == 4 else 0.82)
	var hip_x := 0.0 if not stand else 0.12
	sk.set_bone_pose_position(B.Hips, MMi * Vector3(hips_m.x, hip_y, hips_m.z + hip_x))
	var lean := 0.08 + (0.12 if frame == 2 or frame == 3 else 0.0) + (0.05 if frame == 1 else 0.0)
	if stand: lean = 0.04
	var tw := (0.12 if frame == 1 else 0.0) + rnd.randf_range(-0.05, 0.05)
	var sl = func(f): return dir_w(sin(lean * f), cos(lean * f), sin(tw) * f * 0.6)
	aim_bone("Spine", sl.call(0.5)); aim_bone("Spine1", sl.call(0.8)); aim_bone("Spine2", sl.call(1.0)); aim_bone("Neck", sl.call(0.6))
	# Beine: Knie nach vorn, Füße auf der Stufe
	var legs = [["LeftUpLeg", "LeftLeg", "LeftFoot", -1.0], ["RightUpLeg", "RightLeg", "RightFoot", 1.0]]
	for L in legs:
		var s: float = L[3]
		var fx := 0.42 if not stand else 0.2
		var T = l2w(fx + rnd.randf_range(-0.03, 0.03), 0.09, s * (0.13 + rnd.randf_range(0.0, 0.05)))
		ik2(L[0], L[1], T, dir_w(1, 0.4, s * 0.15), len.leg1, len.leg2)
		aim_bone(L[2], dir_w(1.0, -0.25, s * 0.08))
	# Arme
	var arms = [["LeftArm", "LeftForeArm", "LeftHand", -1.0], ["RightArm", "RightForeArm", "RightHand", 1.0]]
	for A in arms:
		var s: float = A[3]
		var hp: Vector3
		match frame:
			0: hp = Vector3(0.36, hip_y + 0.08, s * 0.16)
			1: hp = Vector3(0.33 if s < 0 else 0.26, hip_y + (0.08 if s < 0 else 0.22), s * (0.16 if s < 0 else 0.05))
			2: hp = Vector3(0.36, hip_y + 0.48, s * 0.03)
			3: hp = Vector3(0.34, hip_y + 0.46, s * 0.14)
			4: hp = Vector3(0.1, hip_y + 0.98, s * 0.26)
			_: hp = Vector3(0.16, hip_y + 0.82, s * 0.42)
		var T = l2w(hp.x, hp.y, hp.z)
		ik2(A[0], A[1], T, dir_w(-0.6, -0.4 if frame < 4 else 0.3, s * 0.8), len.arm1, len.arm2)
		var hd := dir_w(0.5, -0.8, 0.0) if frame < 2 else (dir_w(0.2, 0.3, -s * 0.9) if frame < 4 else dir_w(0.0, 1.0, s * 0.15))
		aim_bone(A[2], hd.normalized())
