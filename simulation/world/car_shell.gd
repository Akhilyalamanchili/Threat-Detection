extends RefCounted

# Horizontal body sections. X runs from the boot to the bonnet.
static func ring(y: float, rear: float, front: float, w: float, bevel: float) -> Array:
	var points = []
	for corner in 4:
		var x = front-bevel if corner in [0,1] else rear+bevel
		var z = w-bevel if corner in [1,2] else bevel-w
		for j in 4:
			var a = (corner-1+j/3.0)*PI/2
			points.append(Vector3(x+bevel*cos(a),y,z+bevel*sin(a)))
	return points

static func triangle(st: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,paint: Color):
	var normal = (c-a).cross(b-a).normalized()
	st.set_normal(normal)
	st.set_color(paint)
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)

static func build(style: int, color: String) -> ArrayMesh:
	var paint = Color(color)
	var tall = style == 1
	var back = [-1.26,-1.91,-1.65][style]
	var roof = [1.45,1.68,1.52][style]
	var sill = 1.02 if tall else 0.94
	var layers = [
		ring(0.20,-2.02,2.00,0.81,0.22),
		ring(0.30,-2.17,2.14,0.89,0.22),
		ring(0.42,-2.20,2.20,0.925,0.23),
		ring(0.77,-2.19,2.18,0.925,0.21),
		ring(sill,-2.13,2.04,0.89,0.24),
		ring(sill+0.07,minf(back-0.53,-1.99) if not tall else -2.08,1.39,0.855,0.19),
		ring(roof,back,0.52,0.735,0.15),
		ring(roof+0.065,back+0.04,0.48,0.70,0.14),
		ring(roof+0.105,back+0.27,0.22,0.54,0.1)
	]
	var colors = [Color("17212b"),paint.darkened(0.36),paint,paint.lightened(0.055),paint,Color("173242"),paint,paint]
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in layers.size()-1:
		var a = layers[i]
		var b = layers[i+1]
		for j in a.size():
			var k = (j+1)%a.size()
			var tint = colors[i]
			if i == 5 and j not in [3,7,11,15]:
				tint = paint
			triangle(st,a[j],a[k],b[k],tint)
			triangle(st,a[j],b[k],b[j],tint)
	var top = layers.back()
	for i in top.size():
		triangle(st,top[i],top[(i+1)%top.size()],Vector3((back+0.5)/2,roof+0.122,0),paint)
	return st.commit()
