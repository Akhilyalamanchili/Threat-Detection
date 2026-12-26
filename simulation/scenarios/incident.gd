extends Node3D

# Staged participants are local to an incident. Normal traffic stays fleet-owned.
const Walker = preload("res://traffic/walkers.gd").Walker
var actors: Array[Node3D] = []
var plume: Array[MeshInstance3D] = []
var plume_materials: Array[ShaderMaterial] = []
static var turbulence: ImageTexture
var beacons: Array[MeshInstance3D] = []
var light: OmniLight3D
var responder: Node3D
var models
var gears = {}
var previous_age := 0.0

static func roles(e: Dictionary) -> Array:
	match e.kind:
		"Collision": return ["car","car"]
		"Pileup": return ["car","car","car","car"]
		"Pedestrian collision": return ["car","person"]
		"Speeding","Wrong way","Sudden braking","Illegal parking","Vehicle fire","Stalled car": return ["car"]
		"Crowd","Panic","Bus queue":
			var group = []
			group.resize(5+4*e.severity)
			group.fill("person")
			return group
		"Restricted entry","Unattended bag","Erratic walking": return ["person"]
	return []

static func actor_ids(e: Dictionary) -> Array:
	var ids = []
	var list = roles(e)
	for i in list.size():
		ids.append("%d/%s/%d"%[e.id,list[i],i])
	if e.response != "":
		ids.append("%d/%s"%[e.id,e.response])
	return ids

func piece(parent: Node3D, p: Vector3, size: Vector3, color: String, round_mesh := false, glow := false) -> MeshInstance3D:
	var node = MeshInstance3D.new()
	node.mesh = models.shapes.ball if round_mesh else models.shapes.box
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(color)
	if glow:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if mat.albedo_color.a < 1:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.material_override = mat
	node.position = p
	node.scale = size
	parent.add_child(node)
	return node

func body(person: bool, uid: int) -> Node3D:
	var node = Walker.new() if person else AnimatableBody3D.new()
	node.add_to_group("sensor_candidates")
	node.sync_to_physics = false
	node.collision_layer = 4 if person else 2
	var col = CollisionShape3D.new()
	col.shape = BoxShape3D.new()
	col.shape.size = Vector3(0.5,1.7,0.5) if person else Vector3(4.4,1.5,1.85)
	col.position.y = col.shape.size.y/2
	node.add_child(col)
	add_child(node)
	if person:
		node.uid = uid
		models.person(node)
	else:
		gears[node] = models.vehicle(node,"car",4.4,1.85,uid)
	return node

func build(e: Dictionary, assets):
	models = assets
	position = e.pos
	e.actors = actor_ids(e)
	var list = roles(e)
	for i in list.size():
		actors.append(body(list[i] == "person",e.id+i))
	match e.kind:
		"Building fire","Vehicle fire","Steam":
			if not turbulence:
				var noise = FastNoiseLite.new()
				noise.frequency = 0.045
				noise.fractal_octaves = 5
				var img = noise.get_seamless_image(256,256)
				img.generate_mipmaps()
				turbulence = ImageTexture.create_from_image(img)
			var quad = QuadMesh.new()
			for smoke in [false,true]:
				var mat = ShaderMaterial.new()
				mat.shader = preload("res://scenarios/plume.gdshader")
				mat.set_shader_parameter("turbulence",turbulence)
				mat.set_shader_parameter("steam",e.kind == "Steam")
				mat.set_shader_parameter("smoke",smoke)
				plume_materials.append(mat)
			for i in 32:
				var puff = MeshInstance3D.new()
				puff.mesh = quad
				puff.material_override = plume_materials[1 if i >= 14 or e.kind == "Steam" else 0]
				puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(puff)
				plume.append(puff)
			if e.kind != "Steam":
				light = OmniLight3D.new()
				light.light_color = Color("ff751f")
				light.omni_range = 11
				light.position.y = 2.5
				add_child(light)
		"Road closure","Restricted entry":
			var count = 7 if e.kind == "Road closure" else 2
			for i in count:
				var p = Vector3(0,0.65,(i-(count-1)/2.0)*2.0)
				piece(self,p,Vector3(0.48,1.28,1.9),"ef581f")
				piece(self,p+Vector3.UP*0.19,Vector3(0.52,0.26,1.91),"fff4df")
		"Flood":
			piece(self,Vector3(0,0.08,0),Vector3(24,0.22*e.severity,15),"428faac9")
		"Unattended bag":
			piece(self,Vector3(0,0.54,0),Vector3(0.66,0.8,0.48),"bf6031")
			piece(self,Vector3(0,1,0),Vector3(0.29,0.16,0.14),"252636")
	if e.response != "":
		responder = body(false,5)
		var fire = e.response == "Fire engine"
		if fire or e.response == "Ambulance":
			var paint = "d43120" if fire else "f2f0dd"
			piece(responder,Vector3(-0.56,1.38,0),Vector3(3.4,1.98,2.06),paint)
			for side in [-1,1]:
				var p = Vector3(-0.65,1.54,side*1.05)
				piece(responder,p,Vector3(1.02,0.26,0.05),"f4e4b0" if fire else "d43120")
				if not fire:
					piece(responder,p,Vector3(0.26,1.02,0.05),"d43120")
			if fire:
				for j in 8:
					piece(responder,Vector3(-2+j*0.4,2.45,0),Vector3(0.08,0.1,1.21),"dddddd")
		for side in [-1,1]:
			var h = 1.67 if e.response == "Police" else 2.58
			beacons.append(piece(responder,Vector3(0.7,h,side*0.41),Vector3(0.6,0.29,0.73),"ff2436" if side < 0 else "256aff",false,true))

func animate(e: Dictionary, wind: float):
	var t = e.age
	if responder:
		responder.visible = t >= e.departure
		responder.collision_layer = 2 if responder.visible else 0
		move_vehicle(responder,e.mid-e.pos+Vector3(e.unit_x,0,-1.8),t)
		for i in beacons.size():
			beacons[i].visible = int(t*7)%2 == i
	for i in actors.size():
		var a = actors[i]
		var p = Vector3.ZERO
		match e.kind:
			"Collision","Pileup":
				var progress = clampf(t-(i-1)*0.32,0,1)
				p.x = -i*4.33-(1-progress)*minf(i,1)*13
				a.rotation.y = (0.13 if i%2 else -0.14) if progress >= 1 and t>=1 else 0.0
			"Pedestrian collision":
				if i == 0:
					p.x = -2.45-15*maxf(0,1-t)
				else:
					p.z = -4*maxf(0,1-t)
					a.rotation.y = -PI/2
			"Speeding","Wrong way":
				p.x = clampf((t-1.4)*22,-29,29)
				if e.kind == "Wrong way":
					p.x *= -1
					a.rotation.y = PI

			"Sudden braking":
				p.x = -20*pow(maxf(0,1-t/2),2)
			"Crowd","Panic","Bus queue":
				var side = 1 if i%2 else -1
				var wide = maxf(0,1-t/5)+clampf((t-e.duration+6)/6,0,1)
				if e.kind == "Panic":
					wide = clampf(t/6,0,1)
				p.x = (i-actors.size()/2.0)*1.12 if e.kind == "Bus queue" else side*(0.6+floori(i/4.0)*1.3+wide*19)
				p.z = (i%4-1.5)*0.73 if e.kind != "Bus queue" else 0.0
			"Restricted entry": p.x = clampf(t*2-9,-9,7)
			"Unattended bag": p.x = minf(26,t*1.6)
			"Erratic walking":
				p.x = sin(t*1.1)*5
				p.z = sin(t*2.1)
		if a is Walker:
			if e.kind != "Pedestrian collision":
				p.y = 0.14
			var delta = p-a.position
			if delta.length() > 0.001:
				a.face(delta,t-previous_age if t > 0 else 1.0)
			if t > previous_age:
				a.gait.advance(delta.length(),t-previous_age)
			a.position = p
		else:
			move_vehicle(a,p,t)
	previous_age = t
	if light:
		light.light_energy = (1.6+0.38*sin(t*18))*e.heat
	for mat in plume_materials:
		mat.set_shader_parameter("age",t)
	for i in plume.size():
		plume[i].visible = e.heat > 0.01
		if not plume[i].visible:
			continue
		var smoke = i >= 14 or not light
		var u = fposmod(t*(0.26 if smoke else 1.1)+i*0.618,1)
		var height = (u*13+1.25 if smoke else u*2.1)*sqrt(e.heat)
		var size = (1.3+u*1.8 if smoke else 0.95-u*0.65)*sqrt(e.heat)
		if smoke:
			size *= 1.0-smoothstep(0.75,1.0,u)
		var offset = wind*height*0.29 if smoke else 0.0
		plume[i].position = Vector3(sin(i*7.8)*e.heat+offset,height+1,cos(i*3.8)*0.82)
		plume[i].scale = Vector3(2.6 if smoke else 1.6,2.5 if smoke else 3.1,1.0)*maxf(0.001,size)

func move_vehicle(node: Node3D, next: Vector3, age: float):
	if age > 0 and node.position != next:
		gears[node].rotate_wheels(node.position.distance_to(next))
	node.position = next
