extends Node3D

# Local +X faces forward. Each stance foot moves backwards by the distance
# covered by the root, then swings through while the opposite foot supports it.
const LEG = 0.45
const ANKLE = 0.075
var torso = Node3D.new()
var thighs: Array[Node3D] = []
var shins: Array[Node3D] = []
var shoes: Array[Node3D] = []
var arms: Array[Node3D] = []
var elbows: Array[Node3D] = []
var phase := 0.0
var amount := 0.0
var run := 0.0
var step_length: float

func joint(parent: Node3D, list: Array[Node3D], offset: Vector3) -> Node3D:
	var node = Node3D.new()
	parent.add_child(node)
	node.position = offset
	list.append(node)
	return node

func setup(m, uid: int):
	phase = fposmod(uid*0.618,1.0)
	step_length = 0.61+0.013*(uid%8)
	var shirt = m.PAINT[uid%m.PAINT.size()]
	var skin = ["97593c","c68a63","74442f","ac6946"][uid%4]
	var trousers = ["293346","414b54","38455e"][uid%3]
	add_child(torso)
	m.part(Vector3(0,0.23,0),Vector3(0.29,0.58,0.395),shirt,"tube")
	m.part(Vector3(0,0.46,0),Vector3(0.32,0.25,0.49),shirt,"ball")
	m.part(Vector3(0,0.55,0),Vector3(0.14,0.18,0.14),skin,"tube")
	m.part(Vector3(0.02,0.72,0),Vector3(0.265,0.333,0.269),skin,"ball")
	m.part(Vector3(-0.004,0.814,0),Vector3(0.28,0.174,0.28),"302725","ball")
	if uid%4 == 1:
		m.part(Vector3(-0.18,0.25,0),Vector3(0.21,0.42,0.34),"354558")
	m.flush(torso)
	for side in [-1,1]:
		var hip = joint(self,thighs,Vector3(0,0,0.096*side))
		m.part(Vector3(0,-LEG/2,0),Vector3(0.177,LEG+0.04,0.164),trousers,"tube")
		m.flush(hip)
		var knee = joint(hip,shins,Vector3.DOWN*LEG)
		m.part(Vector3(0,-LEG/2,0),Vector3(0.141,LEG+0.025,0.134),trousers,"tube")
		m.flush(knee)
		var shoe = joint(knee,shoes,Vector3.DOWN*LEG)
		m.part(Vector3(0.047,-0.016,0),Vector3(0.255,0.118,0.139),m.DARK)
		m.flush(shoe)
		var arm = joint(torso,arms,Vector3(0,0.46,side*0.241))
		m.part(Vector3(0,-0.14,0),Vector3(0.136,0.31,0.128),shirt,"tube")
		m.flush(arm)
		var elbow = joint(arm,elbows,Vector3.DOWN*0.29)
		m.part(Vector3(0,-0.135,0),Vector3(0.107,0.29,0.099),skin,"tube")
		m.part(Vector3(0,-0.32,0),Vector3(0.118,0.16,0.11),skin,"ball")
		m.flush(elbow)
	pose()

func advance(distance: float, dt: float):
	var speed = distance/dt
	amount = move_toward(amount,smoothstep(0.01,0.95,speed),dt*5)
	run = move_toward(run,smoothstep(1.95,3.6,speed),dt*4)
	phase = fposmod(phase+distance/(2*step_length*(1+0.55*run)),1.0)
	pose()

func pose():
	var bob = sin(phase*TAU)
	var hips = 0.963+amount*(-0.073+0.071*bob*bob+0.032*run)
	torso.position = Vector3(0,hips,0.018*bob*amount)
	torso.rotation = Vector3(0,cos(phase*TAU)*0.10,-0.065-0.2*run)*amount
	for i in 2:
		var t = fposmod(phase+i*0.5,1.0)
		var support = 0.5-0.15*run
		var reach = step_length*(1+0.55*run)*support
		var x = reach*(1-2*t/support)
		var lift = 0.0
		if t > support:
			var swing = (t-support)/(1-support)
			x = lerpf(-reach,reach,smoothstep(0,1,swing))
			lift = sin(PI*swing)*(0.135+0.21*run)*(1.35-0.7*swing)
		var down = hips-ANKLE-lift*amount
		# Solve a pair of equal-length links to keep the sole on the ground.
		var bend = acos(clampf(Vector2(x*amount,down).length()/(2*LEG),0,1))
		var thigh = atan2(x*amount,down)+bend
		thighs[i].position.y = hips
		thighs[i].rotation.z = thigh
		shins[i].rotation.z = -2*bend
		shoes[i].rotation.z = 2*bend-thigh-lift*amount*0.9
		arms[i].rotation.z = -0.1-amount*(cos(t*TAU)*(0.39+0.32*run)+0.25*run)
		elbows[i].rotation.z = 0.19+amount*(0.27+0.78*run)
