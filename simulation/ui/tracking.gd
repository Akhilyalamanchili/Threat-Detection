extends RefCounted

const NAMES = ["Chase","Front","Side"]
var target
var mode := 0
var angle := 0.0
var zoom := 1.0
var heading := 0.0
var lift := 0.0

func choose(fleet, cycle: bool):
	var choices = fleet.cars
	if choices.is_empty():
		target = null
		return
	if cycle and is_instance_valid(target) and target in choices:
		target = choices[(choices.find(target)+1)%choices.size()]
	else:
		# Prefer moving cars near the centre over stationary or distant traffic.
		var best = -INF
		for v in choices:
			var score = v.speed - v.position.length()*0.036
			if v.kind == "car":
				score += 6.0
			if score > best:
				target = v
				best = score
	heading = target.rotation.y
	angle = 0

func update(host, dt: float):
	if not is_instance_valid(target) or target not in host.sim.fleet.cars:
		choose(host.sim.fleet,false)
	if not is_instance_valid(target):
		host.preset(0)
		return
	var subject = target.position
	var height = 1.55 if target.length > 6 else 0.96
	host.center = subject+Vector3.UP*height
	heading = lerp_angle(heading,target.rotation.y,1-exp(-9.0*dt))
	var dist = (target.length*0.5+(6.5 if target.length > 6 else 4.6))*zoom
	var bearing = [PI-0.32,0.46,PI/2][mode]+angle
	if target.elevated and target.lane == 1:
		bearing = -bearing
	var offset = Vector3(cos(bearing),[0.42,0.28,0.22][mode],sin(bearing))*dist
	offset = offset.rotated(Vector3.UP,heading)
	# Raise the view when another vehicle or pedestrian crosses the sight line.
	var space = host.get_world_3d().direct_space_state
	var probe = PhysicsRayQueryParameters3D.create(host.center,host.center+offset,6,[target.get_rid()])
	var rise = 0.0
	for attempt in 4:
		probe.to = host.center+offset+Vector3.UP*rise
		if space.intersect_ray(probe).is_empty():
			break
		rise += 1.05
	lift = rise if dt == 0 else move_toward(lift,rise,dt*(12 if rise > lift else 4))
	offset.y += lift
	# Pull the observer in for walls and flyovers. Sensor poses are unaffected.
	var query = PhysicsRayQueryParameters3D.create(host.center,host.center+offset,1)
	var hit = space.intersect_ray(query)
	if hit:
		offset = hit.position-host.center-offset.normalized()*0.25
	if offset.length() > 0.1:
		host.camera.position = host.center+offset
		host.camera.look_at(host.center)

func title() -> String:
	if not is_instance_valid(target):
		return "Traffic"
	return "%s  ·  %s  %d km/h" % [NAMES[mode],target.kind.capitalize(),roundi(target.speed*3.6)]
