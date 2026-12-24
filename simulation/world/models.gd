extends Node3D

const PAINT = ["e6dfce","d75332","4697a7","efb940","495771","faf6e8","9f403b"]
const DARK = "202935"
const GLASS = "294557"
const Vehicle = preload("res://traffic/vehicle.gd")
const Shell = preload("res://world/car_shell.gd")
const Gear = preload("res://world/running_gear.gd")
var shells := {}
var batches := {}
var shapes := {}
var material = StandardMaterial3D.new()
var asphalt = ShaderMaterial.new()
var glass = ShaderMaterial.new()
var bulbs = StandardMaterial3D.new()
var surfaces = {}

func _init():
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.84
	shapes.box = BoxMesh.new()
	var cylinder = CylinderMesh.new()
	cylinder.height = 1
	cylinder.radial_segments = 20
	shapes.tube = cylinder
	var ball = SphereMesh.new()
	ball.radial_segments = 9
	ball.rings = 5
	shapes.ball = ball
	shapes.paving = shapes.box
	shapes.glazing = shapes.box
	shapes.lamp = shapes.box
	asphalt.shader = preload("res://world/pavement.gdshader")
	glass.shader = preload("res://world/glazing.gdshader")
	var noise = FastNoiseLite.new()
	noise.frequency = 0.39
	noise.fractal_octaves = 3
	var img = noise.get_image(256,256)
	img.generate_mipmaps()
	asphalt.set_shader_parameter("grit",ImageTexture.create_from_image(img))
	bulbs.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bulbs.albedo_color = Color("ffedbf")
	surfaces = {"paving":asphalt,"glazing":glass,"lamp":bulbs}

func part(pos: Vector3, size: Vector3, color: String, shape = "box", basis = Basis.IDENTITY):
	if not batches.has(shape):
		batches[shape] = []
	batches[shape].append([Transform3D(basis*Basis.from_scale(size),pos),Color(color)])

func flush(parent: Node3D):
	for key in batches:
		var group = MultiMeshInstance3D.new()
		var mesh = MultiMesh.new()
		mesh.transform_format = MultiMesh.TRANSFORM_3D
		mesh.use_colors = true
		mesh.mesh = shapes[key]
		mesh.instance_count = batches[key].size()
		for i in mesh.instance_count:
			var item = batches[key][i]
			mesh.set_instance_transform(i,item[0])
			mesh.set_instance_color(i,item[1])
		group.multimesh = mesh
		group.material_override = surfaces.get(key,material)
		parent.add_child(group)
	batches.clear()

func vehicle(v: Node3D, kind: String, l: float, w: float, uid: int):
	var color = PAINT[uid%PAINT.size()]
	var wheel = 0.64
	if kind in ["bus","truck"]:
		wheel = 0.92
		color = "d35639" if kind == "bus" else "e99635"
		part(Vector3(0,1,0),Vector3(l,1.25,w),color)
		part(Vector3(0,2.22,0),Vector3(l-0.08,1.18,w-0.05),GLASS)
		part(Vector3(0,2.92,0),Vector3(l,0.24,w),"fff1cf")
		if kind == "bus":
			for i in 9:
				part(Vector3(i*1.18-4.72,2.2,0),Vector3(0.11,1.28,w),DARK)
			part(Vector3(0,1.4,0),Vector3(l+0.04,0.21,w+0.04),"fff4da")
			part(Vector3(0,3.12,0),Vector3(3,0.26,1.45),"b9bfbd")
		else:
			part(Vector3(-1.1,2,0),Vector3(4.95,2.85,w+0.1),"cecfbf")
			for i in 12:
				part(Vector3(-3.4+i*0.4,2.1,0),Vector3(0.08,2.5,w+0.17),"a7a59a")
	elif kind == "bike":
		part(Vector3(0,0.62,0),Vector3(1.48,0.55,0.48),color)
		part(Vector3(-0.15,1.14,0),Vector3(0.45,0.7,0.54),"445977")
		part(Vector3(0,1.65,0),Vector3.ONE*0.44,DARK,"ball")
		part(Vector3(0.55,0.99,0),Vector3(0.26,0.27,0.73),DARK)
		part(Vector3(0.80,0.90,0),Vector3(0.47,0.32,0.51),color,"ball")
		part(Vector3(-0.84,0.68,0),Vector3(0.42,0.21,0.43),DARK)
		part(Vector3(0.27,0.805,0),Vector3(0.61,0.33,0.54),color,"ball")
	elif kind == "auto":
		color = "f4ae19"
		part(Vector3(-0.31,0.64,0),Vector3(l-0.62,0.77,w),"22794e")
		part(Vector3(0.97,0.79,0),Vector3(0.71,0.27,w*0.93),"22794e")
		part(Vector3(0.97,0.62,0),Vector3(0.63,0.16,0.46),"197149","ball")
		for side in [-1,1]:
			part(Vector3(0.96,0.52,side*0.17),Vector3(0.06,0.42,0.05),DARK)
		part(Vector3(-0.06,1.39,0),Vector3(l-0.25,0.83,w-0.06),DARK)
		part(Vector3(0,1.91,0),Vector3(l,0.27,w),color)
		part(Vector3(1.1,1,0),Vector3(0.47,0.51,w),color)
	else:
		var style = uid%3
		var key = color+str(style)
		if not shells.has(key):
			shells[key] = Shell.build(style,color)
		var body = MeshInstance3D.new()
		body.mesh = shells[key]
		body.material_override = material
		v.add_child(body)
		var tall = style == 1
		var belt = 1.09 if tall else 1.01
		var top = [1.68,1.92,1.75][style]
		# Wipers rest along the bottom of the sloping glass.
		for side in [-1,1]:
			part(Vector3(1.33,belt+0.044,side*0.31),Vector3(0.034,0.032,0.57),DARK)
			part(Vector3(-0.28,top-0.214,side*0.736),Vector3(1.36,0.038,0.048),DARK)
		part(Vector3(-2.19,0.57,0),Vector3(0.045,0.23,0.68),DARK)
		for side in [-1,1]:
			var inward = Basis(Vector3.RIGHT,-side*0.255)
			part(Vector3(-0.38,(belt+top-0.2)/2,side*0.81),Vector3(0.108,top-0.18-belt,0.04),DARK,"box",inward)
			part(Vector3(-0.25,belt,side*0.86),Vector3(2.86,0.038,0.045),"a8b5b9")
			for x in [-1.38,-0.24]:
				part(Vector3(x,belt-0.16,side*0.916),Vector3(0.2,0.044,0.032),"9ba8aa")
			part(Vector3(0.88,belt+0.08,side*0.94),Vector3(0.19,0.1,0.27),DARK)
			part(Vector3(0.9,belt+0.105,side*1.04),Vector3(0.206,0.142,0.24),color,"ball")
			part(Vector3(0,0.29,side*0.90),Vector3(2.2,0.085,0.035),DARK)
			if tall:
				part(Vector3(-0.67,1.813,side*0.53),Vector3(1.89,0.055,0.065),DARK)
		part(Vector3(2.18,0.65,0),Vector3(0.07,0.23,0.61),DARK)
		part(Vector3(2.19,0.417,0),Vector3(0.04,0.14,1.46),DARK)
		part(Vector3(2.22,0.69,0),Vector3(0.04,0.043,0.65),"b0b6bc")
		part(Vector3(-2.175,0.38,0),Vector3(0.072,0.096,1.49),DARK)
		part(Vector3(-2.19,0.749,0),Vector3(0.05,0.055,1.41),"71252b")
		wheel = 0.72 if tall else 0.68
	if kind != "bike":
		for end in [-1,1]:
			var x = end*(l*0.5+0.022)
			var plate_y = 1.14 if kind == "auto" and end == 1 else 0.53
			part(Vector3(x,plate_y,0),Vector3(0.045,0.145,0.51),"f7efe0" if kind == "car" else "ffc343")
			for j in 7:
				part(Vector3(x+0.026*end,plate_y,(j-3)*0.056),Vector3(0.012,0.07,0.03),DARK)
	if kind in ["truck","bus"]:
		for j in 4:
			part(Vector3(l/2+0.02,0.84+0.13*j,0),Vector3(0.07,0.065,1.15),DARK)
		for side in [-1,1]:
			part(Vector3(l/2-0.36,2.24,side*(w/2+0.12)),Vector3(0.23,0.49,0.18),DARK)
			part(Vector3(l/2-0.36,2.48,side*w/2),Vector3(0.08,0.09,0.39),DARK)
		part(Vector3(l/2,2.7,0),Vector3(0.10,0.25,w-0.12),DARK)
		part(Vector3(-l/2,0.39,0),Vector3(0.18,0.21,w),DARK)
		if kind == "bus":
			for x in [-3.2,3.4]:
				part(Vector3(x,1.51,-w/2),Vector3(1.2,2.34,0.13),GLASS)
				part(Vector3(x,1.53,-w/2-0.07),Vector3(0.07,2.31,0.08),DARK)
			for i in 7:
				part(Vector3(l/2+0.06,2.7,(i-3)*0.16),Vector3(0.04,0.09,0.11),"ffc545")
		else:
			for side in [-1,1]:
				part(Vector3(-l/2,1.95,side*0.72),Vector3(0.06,2.72,0.07),"656d70")
	elif kind == "auto":
		part(Vector3(1.21,1.48,0),Vector3(0.055,0.53,w*0.84),GLASS)
		for side in [-1,1]:
			for x in [-1.1,0.26,1.13]:
				part(Vector3(x,1.39,side*0.692),Vector3(0.06,0.93,0.09),color)
			part(Vector3(1.1,1.45,side*0.81),Vector3(0.16,0.19,0.095),DARK)
			part(Vector3(-0.36,1.0,side*0.72),Vector3(1.7,0.105,0.066),color)
		part(Vector3(-1.21,1.43,0),Vector3(0.066,0.44,0.81),GLASS)
	elif kind == "bike":
		part(Vector3(0.18,1.65,0),Vector3(0.16,0.17,0.35),GLASS,"ball")
		for side in [-1,1]:
			part(Vector3(0.21,1.24,side*0.265),Vector3(0.77,0.135,0.14),"445977","box",Basis(Vector3.BACK,-0.49))
			part(Vector3(0,0.64,side*0.29),Vector3(0.2,0.68,0.14),DARK)
			part(Vector3(0.65,0.63,side*0.14),Vector3(0.056,0.76,0.06),"959897","box",Basis(Vector3.BACK,0.24))
	flush(v)
	var gear = Gear.new()
	v.add_child(gear)
	gear.setup(self,kind,l,w,wheel)
	if v is Vehicle:
		v.rig = gear
	return gear

func person(p):
	var shirt = PAINT[p.uid%PAINT.size()]
	var skin = ["97593c","c68a63","74442f","ac6946"][p.uid%4]
	var trousers = ["293346","414b54","38455e"][p.uid%3]
	part(Vector3(0,1.18,0),Vector3(0.29,0.58,0.395),shirt,"tube")
	part(Vector3(0,1.4,0),Vector3(0.32,0.25,0.49),shirt,"ball")
	part(Vector3(0,1.49,0),Vector3(0.14,0.18,0.14),skin,"tube")
	part(Vector3(0,1.66,0),Vector3(0.265,0.333,0.269),skin,"ball")
	part(Vector3(-0.019,1.754,0),Vector3(0.28,0.174,0.28),"302725","ball")
	if p.uid%4 == 1:
		part(Vector3(-0.18,1.2,0),Vector3(0.21,0.42,0.34),"354558")
	flush(p)
	for side in [-1,1]:
		var leg = Node3D.new()
		leg.position = Vector3(0,0.93,0.10*side)
		p.add_child(leg)
		p.legs.append(leg)
		part(Vector3(0,-0.22,0),Vector3(0.18,0.49,0.174),trousers,"tube")
		part(Vector3(-0.025,-0.62,0),Vector3(0.144,0.45,0.136),trousers,"tube",Basis(Vector3.BACK,-0.12))
		part(Vector3(0.014,-0.86,0),Vector3(0.254,0.125,0.146),DARK)
		flush(leg)
		var arm = Node3D.new()
		arm.position = Vector3(0,1.394,side*0.241)
		p.add_child(arm)
		p.arms.append(arm)
		part(Vector3(0,-0.104,0),Vector3(0.136,0.284,0.128),shirt,"tube")
		part(Vector3(0.036,-0.386,0),Vector3(0.107,0.326,0.099),skin,"tube",Basis(Vector3.BACK,0.22))
		part(Vector3(0.08,-0.57,0),Vector3(0.118,0.16,0.11),skin,"ball")
		flush(arm)
