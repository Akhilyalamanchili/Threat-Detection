extends Node3D

# Visual lean pivots at road level. The traffic body and its collider stay upright.
const HIP = Vector3(-0.20,0.865,0)
const AXLE = Vector3(0.6825,0.32,0)
var fork = Node3D.new()
var rider = Node3D.new()
var limbs = MultiMesh.new()
var boots: Array[Node3D] = []
var support := 0.0
var lean := 0.0

func setup(m, paint: String, uid: int):
	var jacket = ["3b5877","9f4630","343940","366d64"][uid%4]
	m.part(Vector3(-0.09,0.54,0),Vector3(0.75,0.43,0.35),"44484e","tube")
	m.part(Vector3(-0.37,0.76,0),Vector3(1.05,0.17,0.47),m.DARK)
	m.part(Vector3(-0.72,0.7,0),Vector3(0.63,0.19,0.42),paint)
	m.part(Vector3(0.23,0.79,0),Vector3(0.65,0.39,0.50),paint,"ball")
	for side in [-1,1]:
		m.part(Vector3(-0.37,0.35,side*0.13),Vector3(0.74,0.079,0.059),m.DARK)
		m.part(Vector3(-0.55,0.53,side*0.13),Vector3(0.068,0.52,0.067),"a1afb8","box",Basis(Vector3.BACK,-0.5))
		m.part(Vector3(0.19,0.66,side*0.17),Vector3(0.088,0.86,0.075),m.DARK,"box",Basis(Vector3.BACK,-0.70))
	m.part(Vector3(-0.45,0.32,0.215),Vector3(0.13,0.78,0.13),"acb0b4","tube",Basis(Vector3.BACK,PI/2))
	m.flush(self)
	add_child(fork)
	fork.position = AXLE
	for side in [-1,1]:
		m.part(Vector3(-0.097,0.37,side*0.12),Vector3(0.058,0.79,0.058),"aeb9bf","tube",Basis(Vector3.BACK,0.26))
	m.part(Vector3(-0.21,0.75,0),Vector3(0.051,0.75,0.051),m.DARK,"tube",Basis(Vector3.RIGHT,PI/2))
	m.part(Vector3(0,0.35,0),Vector3(0.53,0.091,0.24),paint,"ball")
	m.part(Vector3(0.09,0.56,0),Vector3(0.54,0.36,0.47),paint,"ball")
	m.part(Vector3(0.275,0.565,0),Vector3(0.114,0.161,0.39),m.DARK)
	m.flush(fork)
	add_child(rider)
	rider.position = HIP
	m.part(Vector3(0,0.23,0),Vector3(0.34,0.55,0.41),jacket,"tube")
	m.part(Vector3(0,0.43,0),Vector3(0.34,0.23,0.51),jacket,"ball")
	m.part(Vector3(0.025,0.66,0),Vector3(0.41,0.43,0.397),m.DARK,"ball")
	m.part(Vector3(0.14,0.68,0),Vector3(0.26,0.19,0.37),"41677c","ball")
	m.flush(rider)
	var mesh = MultiMeshInstance3D.new()
	limbs.transform_format = MultiMesh.TRANSFORM_3D
	limbs.use_colors = true
	limbs.mesh = m.shapes.tube
	limbs.instance_count = 8
	mesh.multimesh = limbs
	mesh.material_override = m.material
	add_child(mesh)
	for i in 8:
		limbs.set_instance_color(i,Color(jacket if i%4<2 else "252e3b"))
	for side in [-1,1]:
		var boot = Node3D.new()
		add_child(boot)
		boots.append(boot)
		m.part(Vector3(0.047,0,0),Vector3(0.245,0.115,0.132),"1b2024")
		m.flush(boot)
	pose()

func segment(i: int, start: Vector3, end: Vector3, width: float):
	var span = end-start
	var align = Basis(Quaternion(Vector3.UP,span.normalized()))
	var size = Vector3(width,span.length()+0.043,width)
	limbs.set_instance_transform(i,Transform3D(align*Basis.from_scale(size),(start+end)*0.5))

func pose():
	for i in 2:
		var side = 2*i-1
		var shoulder = rider.transform*Vector3(0,0.43,side*0.215)
		var grip = fork.transform*Vector3(-0.21,0.75,side*0.303)
		var elbow = shoulder.lerp(grip,0.45)+Vector3(-0.04,-0.115,side*0.065)
		segment(i*4,shoulder,elbow,0.127)
		segment(i*4+1,elbow,grip,0.11)
		var hip = HIP+Vector3(0,0,side*0.161)
		var foot = Vector3(-0.107,0.352,side*0.263)
		if side < 0:
			foot = foot.lerp(Vector3(-0.19,0.058,-0.35),support)
		boots[i].position = foot
		var bend = sqrt(maxf(0,0.431*0.431-hip.distance_squared_to(foot)*0.25))
		var knee = hip.lerp(foot,0.5)+Vector3(hip.y-foot.y,foot.x-hip.x,side*0.135).normalized()*bend
		segment(i*4+2,hip,knee,0.169)
		segment(i*4+3,knee,foot,0.128)

func advance(speed: float, acceleration: float, yaw_rate: float, steering: float, dt: float):
	var wanted = clampf(-atan(speed*yaw_rate/9.81),-0.52,0.52)
	lean = lerpf(lean,wanted,1-exp(-8*dt))
	rotation.x = lean
	position.y = 0.067*absf(sin(lean))
	fork.rotation.y = steering
	rider.rotation.x = -lean*0.23
	var tuck = 0.21+0.23*smoothstep(1,14,speed)+0.012*acceleration
	rider.rotation.z = lerpf(rider.rotation.z,-tuck,1-exp(-6*dt))
	support = move_toward(support,1-smoothstep(0.2,1.45,speed),dt*3.8)
	pose()
