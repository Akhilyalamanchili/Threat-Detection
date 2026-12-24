extends StaticBody3D

const WHITE = "eae7d5"
const ROAD = "41474e"
const POLE = "343e46"
const WALLS = ["edce9f","d88a64","f0e7d4","9fbdbb","f5d3a4","d3a995"]
var m
var roads
var rng = RandomNumberGenerator.new()
var parking_lots: Array[Vector3] = []
var lamps = []
var s: float

func solid(pos: Vector3, size: Vector3):
	var shape = CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	shape.position = pos
	add_child(shape)

func box(pos: Vector3, size: Vector3, color: String):
	m.part(pos,size,color,"paving" if color == ROAD else "box")

func disc(pos: Vector3, diameter: float, height: float, color: String):
	m.part(pos,Vector3(diameter,height,diameter),color,"tube")

func signboard(pos: Vector3, text: String, color: String, angle = 0.0, width = 7.0):
	m.part(pos,Vector3(width,1.42,0.13),color,"box",Basis(Vector3.UP,angle))
	var label = Label3D.new()
	label.text = text
	label.pixel_size = 0.015
	label.font_size = 54
	label.outline_size = 0
	label.rotation.y = angle
	label.position = pos+Vector3.BACK.rotated(Vector3.UP,angle)*0.09
	label.visibility_range_end = 155
	add_child(label)

func build(map, models, cfg: Dictionary):
	m = models
	roads = map
	s = roads.spacing
	m.asphalt.set_shader_parameter("block_m",s)
	rng.seed = cfg.seed
	box(Vector3(0,-0.58,0),Vector3(1200,1,1200),"abb58c")
	solid(Vector3(0,-0.5,0),Vector3(1200,1,1200))
	for pair in roads.links:
		street(roads.world(pair[0]),roads.world(pair[1]))
	for k in roads.nodes:
		junction(k)
	viaduct()
	wayfinding()
	for x in range(-2,2):
		for z in range(-2,2):
			var c = Vector3(x+0.5,0,z+0.5)*s
			if [x,z] == [int(cfg.park[0]),int(cfg.park[1])]:
				park(c)
			else:
				block(c,[x,z] == [int(cfg.hospital[0]),int(cfg.hospital[1])])
	# Distant skyline
	for i in 110:
		var p = Vector3(rng.randf_range(2.2,3.7)*s,0,0).rotated(Vector3.UP,i*2.4)
		var h = rng.randf_range(14,65)
		box(p+Vector3.UP*h/2,Vector3(22,h,24),WALLS[i%6])
	m.flush(self)
	for lot in parking_lots:
		for i in [-2,0,1,2]:
			var parked = Node3D.new()
			parked.position = lot+Vector3(2.8*i-1.4,0.09,4)
			parked.rotation.y = PI/2
			add_child(parked)
			m.vehicle(parked,"car",4.4,1.85,i+3)
			solid(parked.position+Vector3.UP*0.75,Vector3(1.85,1.5,4.4))

func street(a: Vector3,b: Vector3):
	var d = (b-a).normalized()
	var u = roads.left(d)
	var c = (a+b)/2
	var along = d.abs()
	var across = u.abs()
	box(c-Vector3.UP*0.05,along*(s-16)+across*16+Vector3.UP*0.1,ROAD)
	box(c+Vector3.UP*0.015,along*(s-26)+across*0.18+Vector3.UP*0.025,"ecb955")
	for side in [-1,1]:
		var edge = u*side
		box(c+edge*9.7,along*(s-23)+across*3.6+Vector3.UP*0.28,"cac3ad")
		box(c+edge*7.28+Vector3.UP*0.018,along*(s-26)+across*0.14+Vector3.UP*0.02,WHITE)
		for j in range(14,int(s)-13,6):
			box(a+d*j+edge*3.6+Vector3.UP*0.02,along*2.9+across*0.13+Vector3.UP*0.02,WHITE)
		for j in range(12,int(s)-12,2):
			box(a+d*j+edge*7.86+Vector3.UP*0.05,along*2+across*0.28+Vector3.UP*0.26,WHITE if j%4 else POLE)
		for j in range(18,int(s)-14,32):
			var p = a+d*j+edge*11
			if absf(p.z+s/2) < 5.0:
				continue # Keep light arms clear of the elevated deck.
			disc(p+Vector3.UP*3.6,0.15,7.2,POLE)
			box(p+Vector3.UP*7.2-edge*1.6,across*3.3+along*0.14+Vector3.UP*0.14,POLE)
			m.part(p+Vector3.UP*7.08-edge*3.3,across*1+along*0.49+Vector3.UP*0.2,WHITE,"lamp")

func junction(k: Vector2i):
	var c = roads.world(k)
	box(c-Vector3.UP*0.05,Vector3(16,0.1,16),ROAD)
	if k == roads.circle:
		disc(c,23,0.02,ROAD)
		disc(c,9.6,0.63,WHITE)
		disc(c,9.0,0.8,"64904c")
		disc(c+Vector3.UP*2,1.4,4,"ba8555")
		m.part(c+Vector3.UP*4.8,Vector3.ONE*2.5,"dc9c38","ball")
		var island = CollisionShape3D.new()
		island.shape = CylinderShape3D.new()
		island.shape.radius = 4.8
		island.position = c
		add_child(island)
		return
	for n in roads.neighbors(k):
		var d = (roads.world(n)-c).normalized()
		var u = roads.left(d)
		for j in range(-7,8):
			box(c+d*10.45+u*j+Vector3.UP*0.023,d.abs()*2.7+u.abs()*0.52+Vector3.UP*0.025,WHITE)
		box(c+d*15.2-u*3.65+Vector3.UP*0.025,d.abs()*0.36+u.abs()*7.1+Vector3.UP*0.02,WHITE)
		var p = c+d*12-u*7.8
		disc(p+Vector3.UP*2.6,0.18,5.2,POLE)
		box(p+Vector3.UP*5.2+u*2.4,u.abs()*5+Vector3(0.14,0.14,0.14),POLE)
		p += u*4.6+Vector3.UP*4.55
		box(p,Vector3(0.57,1.68,0.57),"151e26")
		for j in 3:
			var lens = MeshInstance3D.new()
			lens.mesh = m.shapes.ball
			lens.scale = Vector3.ONE*0.43
			lens.position = p+d*0.29+Vector3.UP*(1-j)*0.5
			add_child(lens)
			lamps.append([lens,k,d.x!=0,j])

func update_lights(lights):
	for lamp in lamps:
		var on = lights.light(lamp[1],lamp[2]) == lamp[3]
		lamp[0].material_override = bulbs[lamp[3] if on else 3]

var bulbs = []
func _init():
	for color in ["ff3724","ffbd23","27fc96","27303a"]:
		var mat = StandardMaterial3D.new()
		mat.albedo_color = Color(color)
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bulbs.append(mat)

func viaduct():
	var c = Vector3(0,roads.DECK,-s/2)
	var size = Vector3(s*4,1,8.6)
	solid(c-Vector3.UP*0.5,size)
	box(c-Vector3.UP*0.55,Vector3(s*4,0.9,8.6),"a4a496")
	box(c-Vector3.UP*0.04,Vector3(s*4,0.08,7.6),ROAD)
	for i in range(-2,2):
		for j in [0.23,0.77]:
			var p = Vector3(s*(i+j),3.0,-s/2)
			solid(p,Vector3(2,6,2))
			box(p,Vector3(2,6,2),"b1ab9e")
			box(p+Vector3.UP*2.5,Vector3(2.5,1,7),"c1beae")
	for side in [-1,1]:
		box(c+Vector3(0,0.4,4*side),Vector3(s*4,0.84,0.58),"c8c5b3")
	for i in range(-int(s*2),int(s*2),6):
		box(c+Vector3(i,0.01,0),Vector3(3,0.02,0.15),WHITE)
	var service = Vector3(-s-9,0,1.64*s)
	box(service-Vector3.UP*0.05,Vector3(2*s-18,0.1,6),ROAD)
	for i in range(24,int(2*s),16):
		box(Vector3(-i,0.02,1.64*s),Vector3(2,0.02,0.18),WHITE)

func tree(p: Vector3):
	var h = rng.randf_range(3.8,6.5)
	disc(p+Vector3.UP*h/2,0.35,h,"795440")
	for j in 3:
		var offset = Vector3(sin(j*2.1),0.54*j,cos(j*2.1))
		m.part(p+Vector3.UP*h+offset,Vector3(3.9,4.5,3.9),["46734e","649148","83a453"][j],"ball")
	solid(p+Vector3.UP*2,Vector3(0.36,4,0.36))
	# Approximate canopy for the abstract sensor ray test.
	var crown = CollisionShape3D.new()
	crown.shape = SphereShape3D.new()
	crown.shape.radius = 2.45
	crown.position = p+Vector3.UP*(h+0.5)
	add_child(crown)

func park(c: Vector3):
	var span = s-23
	box(c,Vector3(span,0.19,span),"83a557")
	for i in [0,1]:
		var path = Vector3(span,0.24,4) if i == 0 else Vector3(4,0.24,span)
		box(c,path,"dcc59b")
	disc(c,16,0.65,"e6d8ba")
	disc(c,14,0.7,"58a8b3")
	for i in 38:
		var p = c+Vector3(rng.randf_range(-0.4,0.4),0,rng.randf_range(-0.4,0.4))*s
		if absf(p.x-c.x)>5 and absf(p.z-c.z)>5:
			tree(p)
	signboard(c+Vector3(0,1.2,-s/2+12),"LAKE PARK","287262",PI)

func block(c: Vector3,hospital: bool):
	var span = s-23
	box(c,Vector3(span,0.13,span),"c1b9a7")
	var south = c.z > s
	var rows = [-1,1] if not south else [-1]
	for row in rows:
		for col in [-1,0,1]:
			var p = c+Vector3(col*span*0.31,0,row*(span*0.5-12))
			if c.x > 0 and c.z > 0 and col == -1 and row == -1:
				parking(p)
				continue
			var floors = rng.randi_range(2,7)
			if p.length() > s:
				floors = rng.randi_range(3,12)
			tower(p,span*0.287,19,floors,hospital and row == -1 and col == 0)
	for j in range(-1,2):
		for side in [-1,1]:
			tree(c+Vector3(j*span*0.32,0,side*(span/2-1)))

func parking(c: Vector3):
	parking_lots.append(c)
	box(c,Vector3(20,0.16,20),"747979")
	for j in range(-3,4):
		box(c+Vector3(j*2.8,0.1,4),Vector3(0.13,0.02,6),WHITE)
	signboard(c+Vector3(0,1.1,-8),"P   PARKING","2b6191",PI)

func tower(p: Vector3,w: float,depth: float,floors: int,hospital: bool):
	var h = floors*3.3+4
	var paint = "f7f7ed" if hospital else WALLS[rng.randi()%6]
	var glass = "34556a" if floors > 6 else "41606b"
	var balcony = rng.randf() < 0.52
	solid(p+Vector3.UP*h/2,Vector3(w,h,depth))
	box(p+Vector3.UP*h/2,Vector3(w,h,depth),paint)
	box(p+Vector3.UP*1.8,Vector3(w+0.12,3.5,depth+0.12),"30404a")
	for side in [-1,1]:
		for j in range(-5,6):
			box(p+Vector3(j*w*0.086,1.4,side*(depth/2+0.1)),Vector3(0.085,2.8,0.09),"80929b")
			box(p+Vector3(side*(w/2+0.1),1.4,j*depth*0.086),Vector3(0.09,2.8,0.085),"80929b")
	for i in floors:
		var base = p+Vector3.UP*(5.65+3.3*i)
		m.part(base,Vector3(w+0.15,1.95,depth+0.15),glass,"glazing")
		if balcony:
			box(base-Vector3.UP*1.2,Vector3(w+1.3,0.31,depth+1.3),WHITE)
			box(base-Vector3.UP*0.69,Vector3(w+0.84,0.59,depth+0.84),paint)
	for j in range(-2,3):
		box(p+Vector3(j*w*0.21,h/2,0),Vector3(0.69,h,depth+0.24),paint)
		box(p+Vector3(0,h/2,j*depth*0.21),Vector3(w+0.24,h,0.69),paint)
	box(p+Vector3.UP*h,Vector3(w+1,0.41,depth+1),"a3a297")
	for side in [-1,1]:
		box(p+Vector3(side*w/2,h+0.4,0),Vector3(0.32,0.68,depth),WHITE)
		box(p+Vector3(0,h+0.4,side*depth/2),Vector3(w,0.68,0.32),WHITE)
	if floors > 4:
		for i in 3:
			var array = p+Vector3(-4.2+i*4.2,h+0.91,-4.7)
			m.part(array,Vector3(4.07,0.17,3.2),"26465e","box",Basis(Vector3.RIGHT,0.22))
			for side in [-1,1]:
				box(array+Vector3(side*1.62,-0.42,0),Vector3(0.12,0.72,0.15),POLE)
	box(p+Vector3(2,h+1,3),Vector3(5,2,6),paint)
	for j in 2:
		disc(p+Vector3(-4,h+1.3,j*3),2.5,2.4,"394449")
	var front = 1 if fposmod(p.z,s) > s/2 else -1
	var entry = p+Vector3(0,3.3,front*(depth/2+0.32))
	var angle = 0.0 if front == 1 else PI
	if hospital:
		signboard(entry,"CITY HOSPITAL","147e85",angle,12)
		var cross = entry+Vector3.UP*(h-0.6)
		box(cross,Vector3(4,1.2,0.6),"e13c36")
		box(cross,Vector3(1.2,4,0.6),"e13c36")
	else:
		var names = ["IRANI CHAI","DECCAN BANK","BAZAAR","UDUPI CAFE","METRO MART","PHARMACY","BIRYANI"]
		var shade = ["bd5031","2f6788","187966","bb752b"][rng.randi()%4]
		signboard(entry,names[rng.randi()%names.size()],shade,angle,10)
		box(entry+Vector3(0,-0.67,front*0.5),Vector3(w*0.88,0.17,1.95),shade)

func wayfinding():
	for i in [-1,1]:
		var post = Vector3(i*8.1,3.3,29)
		disc(post,0.22,6.6,POLE)
		solid(post,Vector3(0.24,6.6,0.24))
	box(Vector3(0,6.5,29),Vector3(16.5,0.22,0.22),POLE)
	signboard(Vector3(-3.9,6.4,29.22),"↑   DECCAN","176357",0,7.6)
	signboard(Vector3(3.9,6.4,29.22),"MARKET   →","176357",0,7.6)
	for i in [-1,1]:
		for j in [1.8,5.4]:
			var p = Vector3(j*i,0.035,20)
			box(p,Vector3(0.2,0.02,3.8),WHITE)
			for side in [-1,1]:
				m.part(p+Vector3(0.42*side,0,1.3*i),Vector3(0.2,0.02,1.4),WHITE,"box",Basis(Vector3.UP,-side*i*0.72))
