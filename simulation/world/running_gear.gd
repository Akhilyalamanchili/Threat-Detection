extends Node3D

# One instanced batch per vehicle for articulated wheels and one for its lamps.
var wheels: MultiMesh
var lights: MultiMesh
var axles = []
var radius: float
var roll := 0.0
var steering := 0.0
var last_state := -1
var phase := 0.0
var motorcycle
var fork_lamps: Dictionary = {}

func batch(shape: Mesh, count: int, unlit: bool) -> MultiMesh:
	var node = MultiMeshInstance3D.new()
	var mesh = MultiMesh.new()
	mesh.transform_format = MultiMesh.TRANSFORM_3D
	mesh.use_colors = true
	mesh.mesh = shape
	mesh.instance_count = count
	node.multimesh = mesh
	var mat = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	if unlit:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.material_override = mat
	add_child(node)
	return mesh

func setup(models, kind: String, length: float, width: float, diameter: float):
	radius = diameter/2
	var bike = kind == "bike"
	for end in [-1,1]:
		var single = bike or (kind == "auto" and end == 1)
		for side in [-1,1]:
			if single and side < 0:
				continue
			var x = 0.97 if single and not bike else length*0.325*end
			axles.append(Vector3(x,radius,0.0 if single else side*(width/2-0.065)))
	wheels = batch(models.shapes.tube,axles.size()*5,false)
	for i in axles.size():
		for j in 5:
			wheels.set_instance_color(i*5+j,Color(["141921","89939b","37414a","cdd0cc","e3e4db"][j]))
	spin()
	lights = batch(models.shapes.box,8,true)
	for i in 8:
		var side = 1 if i%2 else -1
		var front = i%4 < 2
		var indicator = i >= 4
		var size = width*(0.052 if indicator else 0.185)
		var x = length*0.5*(1 if front else -1)
		var y = (0.91 if front else 0.7) if bike else (0.81 if kind=="auto" else 0.70)
		var z = side*width*(0.394 if indicator else 0.265)
		if bike:
			x = 1.0 if front else -1.02
			z = side*(0.17 if indicator else 0.065)
		if kind == "car":
			x *= 0.997 if not indicator else 0.981
		var mount = Transform3D(Basis.from_scale(Vector3(0.085,0.128,size)),Vector3(x,y,z))
		lights.set_instance_transform(i,mount)
		if bike and front:
			fork_lamps[i] = motorcycle.fork.transform.affine_inverse()*mount
	illuminate(false,false,0)

func illuminate(brake: bool, dark: bool, signal_side: int):
	var state = int(brake)*8+int(dark)*4+signal_side
	if state == last_state:
		return
	last_state = state
	for i in 8:
		var tint = ("fffce2" if dark else "e7edf1") if i < 2 else ("ff2719" if brake else ("ea231a" if dark else "a92121"))
		if i >= 4:
			tint = "ffb020" if signal_side == (-1 if i%2 else 1) else "6d4235"
		lights.set_instance_color(i,Color(tint))

func spin():
	var axis = Basis(Vector3.RIGHT,PI/2)
	for i in axles.size():
		var center = axles[i]
		var rotation = Basis(Vector3.UP,steering if center.x > 0 else 0.0)*Basis(Vector3.BACK,roll)
		for j in 5:
			var r = radius*[2.0,1.31,1.11,0.27,0.27][j]
			var depth = [0.235,0.252,0.264,0.27,0.27][j]
			if motorcycle:
				depth *= 0.57
			var basis = rotation*axis
			var size = Vector3(r,depth,r)
			if j >= 3:
				basis = rotation*Basis(Vector3.BACK,(j-3)*PI/2)*axis
				size.x = radius*1.16
			wheels.set_instance_transform(i*5+j,Transform3D(basis*Basis.from_scale(size),center))

func advance(v, distance: float, yaw: float, dt: float, dark: bool):
	phase = fposmod(phase+dt,0.84)
	illuminate(v.braking,dark,v.indicator if phase < 0.42 else 0)
	if distance > 0.0001:
		var desired = clampf(atan(yaw*v.length*0.65/distance),-0.55,0.55)
		steering = move_toward(steering,desired,dt*1.8)
		rotate_wheels(distance)
	elif steering != 0:
		steering = move_toward(steering,0.0,dt*1.8)
		spin()
	if motorcycle:
		motorcycle.advance(v.speed,v.acceleration,yaw/dt,steering,dt)
		for i in fork_lamps:
			lights.set_instance_transform(i,motorcycle.fork.transform*fork_lamps[i])

func rotate_wheels(distance: float):
	roll = fposmod(roll-distance/radius,TAU)
	spin()
