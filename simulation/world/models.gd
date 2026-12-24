extends Node3D

const PAINT = ["e6dfce","d75332","4697a7","efb940","495771","faf6e8","9f403b"]
const DARK = "202935"
const GLASS = "294557"
var batches := {}
var shapes := {}
var material = StandardMaterial3D.new()

func _init():
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.84
	shapes.box = BoxMesh.new()
	var cylinder = CylinderMesh.new()
	cylinder.height = 1
	cylinder.radial_segments = 12
	shapes.tube = cylinder
	var ball = SphereMesh.new()
	ball.radial_segments = 9
	ball.rings = 5
	shapes.ball = ball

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
		group.material_override = material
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
	elif kind == "auto":
		color = "f4ae19"
		part(Vector3(0,0.64,0),Vector3(l,0.77,w),"22794e")
		part(Vector3(-0.06,1.39,0),Vector3(l-0.25,0.83,w-0.06),DARK)
		part(Vector3(0,1.91,0),Vector3(l,0.27,w),color)
		part(Vector3(1.1,1,0),Vector3(0.47,0.51,w),color)
	else:
		part(Vector3(0,0.66,0),Vector3(l,0.76,w),color)
		part(Vector3(-0.18,1.22,0),Vector3(2.52,0.57,w-0.19),GLASS)
		for s in [-1,1]:
			part(Vector3(-0.18+s*1.25,1.2,0),Vector3(0.43,0.63,w-0.18),GLASS,"box",Basis(Vector3.BACK,s*0.58))
		part(Vector3(-0.18,1.53,0),Vector3(2.37,0.12,w-0.15),color)
		part(Vector3(-0.31,1.2,0),Vector3(0.12,0.61,w-0.12),color)
	for s in [-1,1]:
		part(Vector3(l/2,0.71,s*w*0.32),Vector3(0.06,0.16,w*0.23),"fff4b4")
		part(Vector3(-l/2,0.72,s*w*0.32),Vector3(0.06,0.19,w*0.24),"b02825")
		for end in [-1,1]:
			var single = kind == "bike" or (kind == "auto" and end == 1)
			if single and s == -1:
				continue
			var center = Vector3(l*0.34*end,wheel/2,0 if single else s*(w/2-0.06))
			var axis = Basis(Vector3.RIGHT,PI/2)
			part(center,Vector3(wheel,0.24,wheel),DARK,"tube",axis)
			part(center,Vector3(wheel*0.55,0.26,wheel*0.55),"81898b","tube",axis)
	flush(v)

func person(p):
	var shirt = PAINT[p.uid%PAINT.size()]
	part(Vector3(0,1.21,0),Vector3(0.36,0.67,0.48),shirt)
	part(Vector3(0,1.69,0),Vector3(0.34,0.4,0.36),"a66742","ball")
	part(Vector3(0,1.83,0),Vector3(0.36,0.21,0.38),DARK,"ball")
	for s in [-1,1]:
		part(Vector3(0,1.18,0.31*s),Vector3(0.14,0.63,0.13),shirt)
	flush(p)
	for s in [-1,1]:
		var leg = Node3D.new()
		leg.position = Vector3(0,0.94,0.13*s)
		p.add_child(leg)
		p.legs.append(leg)
		part(Vector3(0,-0.38,0),Vector3(0.2,0.86,0.19),DARK)
		flush(leg)
