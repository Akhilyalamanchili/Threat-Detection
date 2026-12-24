extends RefCounted

# Grid coordinates are topology keys. All geometry and dynamics use metres, +Z south.
const LANE = 3.6
const STOP = 13.0
const DECK = 7.0
var spacing: float
var circle: Vector2i
var nodes: Array[Vector2i] = []
var gates: Array[Vector2i] = []
var links: Array = []
var graph := AStar2D.new()

func _init(cfg: Dictionary):
	spacing = cfg.block_m
	circle = Vector2i(cfg.roundabout[0], cfg.roundabout[1])
	for x in range(-1, 2):
		for z in range(-1, 2):
			nodes.append(Vector2i(x,z))
	for g in cfg.gates:
		gates.append(Vector2i(g[0],g[1]))
	var points = nodes + gates
	for i in points.size():
		graph.add_point(i, Vector2(points[i]))
		for j in i:
			if points[i].distance_squared_to(points[j]) == 1 and j < nodes.size():
				links.append([points[j], points[i]])
				graph.connect_points(j, i)

func world(k: Vector2i) -> Vector3:
	return Vector3(k.x, 0, k.y) * spacing

func neighbors(k: Vector2i) -> Array:
	var out = []
	for id in graph.get_point_connections(nodes.find(k)):
		out.append((nodes+gates)[id])
	return out

func route(start: int, finish: int) -> Array:
	var out = []
	for p in graph.get_point_path(nodes.size()+start, nodes.size()+finish):
		out.append(Vector2i(p))
	return out

func left(d: Vector3) -> Vector3:
	return Vector3(d.z,0,-d.x)

func offset(d: Vector3, lane: int) -> Vector3:
	return left(d) * LANE * (0.5 + lane)

func junction(k: Vector2i, d: Vector3, e: Vector3, lane: int, exit_lane: int) -> Curve3D:
	var curve = Curve3D.new()
	curve.bake_interval = 0.15
	var c = world(k)
	var a = c - d*STOP + offset(d,lane)
	var b = c + e*STOP + offset(e,exit_lane)
	if k == circle:
		# Clockwise circulation around the central island.
		# Join the island tangentially from each lane. A single inner target
		# makes outer-lane riders swerve inward and back in just a few metres.
		var join = 0.74 if lane == 1 else 0.54
		var radius = 9.45 if lane == 1 else 7.85
		var angle = atan2(-d.z,-d.x) + join
		var exit_angle = atan2(e.z,e.x) - join
		var arc = fposmod(exit_angle-angle, TAU)
		curve.add_point(a,Vector3.ZERO,d*2.5)
		var count = ceili(arc/0.36)
		for i in count+1:
			var t = angle+arc*i/count
			var tangent = Vector3(-sin(t),0,cos(t))
			var handle = radius*4.0/3.0*tan(arc/count/4)
			curve.add_point(c+Vector3(cos(t),0,sin(t))*radius,
				-tangent*(2.05 if i==0 else handle),tangent*(2.05 if i==count else handle))
		curve.add_point(b,-e*2.5)
	else:
		var handle = absf((b-a).dot(d))*0.552285
		curve.add_point(a,Vector3.ZERO,d*handle)
		curve.add_point(b,-e*handle)
	return curve

# Closed internal links drain existing traffic. New paths exclude the link.
func set_closed(a: Vector2i,b: Vector2i,closed: bool) -> bool:
	if not nodes.has(a) or not nodes.has(b) or a.distance_squared_to(b) != 1:
		return false
	var i = nodes.find(a)
	var j = nodes.find(b)
	if closed and graph.are_points_connected(i,j):
		graph.disconnect_points(i,j)
		if graph.get_id_path(i,j).is_empty():
			graph.connect_points(i,j)
			return false
	elif not closed and not graph.are_points_connected(i,j):
		graph.connect_points(i,j)
	return true

func detour(previous: Vector2i, current: Vector2i, goal: Vector2i) -> Array:
	var points = nodes+gates
	var from = points.find(previous)
	var to = points.find(current)
	# Exclude a U-turn on the approach. If no alternative exists, wait here.
	var linked = graph.are_points_connected(from,to)
	if linked:
		graph.disconnect_points(from,to)
	var path = graph.get_point_path(to,points.find(goal))
	if linked:
		graph.connect_points(from,to)
	var result = []
	for p in path:
		result.append(Vector2i(p))
	return result
