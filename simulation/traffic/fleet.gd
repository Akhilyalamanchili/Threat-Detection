extends Node3D

const Vehicle = preload("res://traffic/vehicle.gd")
const MIX = ["car","car","car","car","bike","bike","bus","truck","auto","auto"]
var roads
var lights
var models
var rng := RandomNumberGenerator.new()
var cars: Array[Vehicle] = []
var reserved := {}
var target: int
var zones: Array = []
var speed_factor := 1.0
var serial := 0
var finished := 0
var total_time := 0.0
var spawn_timer := 0.0

func setup(map, signals, assets, cfg: Dictionary):
	roads = map
	lights = signals
	models = assets
	rng.seed = int(cfg.seed)+1
	target = cfg.vehicles
	for i in target*10:
		if cars.size() >= target:
			break
		spawn(true)

func spawn(initial: bool):
	var start = rng.randi_range(0,roads.gates.size()-1)
	var end = (start+rng.randi_range(1,roads.gates.size()-1))%roads.gates.size()
	var path = roads.route(start,end)
	if path.size() < 3:
		return
	var i = rng.randi_range(1,path.size()-1) if initial else 1
	var lane = rng.randi_range(0,1)
	var d = (roads.world(path[i])-roads.world(path[i-1])).normalized()
	var dist = rng.randf_range(24,roads.spacing-23) if initial else roads.spacing
	var pos = roads.world(path[i])-d*dist+roads.offset(d,lane)
	var special = rng.randf()
	if special < 0.08:
		d = Vector3.RIGHT
		dist = rng.randf_range(0,4*roads.spacing) if initial else 4*roads.spacing
		pos = Vector3(2*roads.spacing-dist,roads.DECK,-roads.spacing/2+(lane-0.5)*roads.LANE)
	elif special < 0.13:
		d = Vector3.RIGHT
		dist = 2*roads.spacing-18
		if initial:
			dist = rng.randf_range(0,dist)
		pos = Vector3(-18-dist,0,1.64*roads.spacing)
	for other in cars:
		if other.position.distance_squared_to(pos) < 14*14:
			return
	serial += 1
	var car = Vehicle.new(serial,MIX[rng.randi()%MIX.size()],rng.randf_range(0.85,1.12))
	car.route = path
	car.index = i
	car.lane = lane
	car.lateral = roads.LANE*(lane+0.5)
	car.direction = d
	car.remaining = dist
	car.position = pos
	car.elevated = special < 0.08
	car.service = special >= 0.08 and special < 0.13
	car.face(d)
	car.speed = minf(car.cruise,5.0)
	if models:
		models.vehicle(car,car.kind,car.length,car.width,car.uid)
	add_child(car)
	cars.append(car)

func tick(dt: float):
	for v in cars:
		if v.turn:
			turn_step(v,dt)
		else:
			straight_step(v,dt)
	for i in range(cars.size()-1,-1,-1):
		var v = cars[i]
		if v.remaining <= 0 and (v.elevated or v.service or v.index == v.route.size()-1):
			finished += 1
			total_time += v.elapsed
			cars.remove_at(i)
			v.queue_free()
	spawn_timer -= dt
	if cars.size() < target and spawn_timer <= 0:
		spawn(false)
		spawn_timer = 0.25

func straight_step(v: Vehicle, dt: float):
	var d = v.direction
	var k = v.route[v.index]
	var local = not (v.elevated or v.service)
	var junction = local and v.index < v.route.size()-1
	var gap = 100.0
	var can_change = local and not v.changed and v.remaining > 47 and v.remaining < roads.spacing-22
	var passing = false
	for other in cars:
		if other == v or other.elevated != v.elevated or other.service != v.service:
			continue
		var delta = other.position-v.position
		var along = delta.dot(d)
		var across = delta.dot(roads.left(d))
		var spacing = (other.length+v.length)*0.5
		if absf(across) < 2.85 and along > 0 and other.direction == d:
			var clear = along-spacing-1.8
			gap = minf(gap,clear)
			if clear < 18 and other.speed < v.cruise-2:
				passing = true
		if absf(across-(1-2*v.lane)*roads.LANE) < 2.9 and absf(along) < spacing+16:
			can_change = false
	var limit = v.cruise*speed_factor
	if local:
		for zone in zones:
			var delta = zone.center-v.position
			if delta.length() < zone.radius:
				can_change = false
				limit = minf(limit,zone.limit)
			if d.x == 0:
				continue
			var lane_dist = absf(delta.z)
			if zone.stop and lane_dist < (7.5 if zone.full else 2.8) and delta.dot(d) > 0:
				gap = minf(gap,delta.dot(d)-v.length/2-15)
			if zone.yielding and d.x > 0 and absf(zone.mid.z-v.position.z-1.8) < 1.7:
				var to_unit = zone.unit_x-v.position.x
				if to_unit > 0 and to_unit < 44:
					gap = minf(gap,to_unit-4-v.length/2)
				if absf(to_unit) < v.length/2+5:
					can_change = false

	if can_change and passing:
		v.lane = 1-v.lane
		v.changed = true
	if junction:
		var line = v.remaining-roads.STOP-v.length*0.5
		var go = not v.blocked and lights.light(k,d.x != 0) == lights.GREEN and not reserved.has(k)
		var out = (roads.world(v.route[v.index+1])-roads.world(k)).normalized()
		if go and line < 22:
			# Keep enough space beyond the junction for the entire vehicle.
			var exit = roads.world(k)+out*roads.STOP+roads.offset(out,v.lane)
			for other in cars:
				if other == v or other.direction != out or other.elevated or other.service:
					continue
				var delta = other.position-exit
				if absf(delta.dot(roads.left(out))) < 2.9 and delta.dot(out) >= 0 and delta.dot(out) < v.length+other.length/2+5:
					go = false
					break
		if not go:
			gap = minf(gap,line)
		elif line <= 0.15 and gap > 0:
			reserved[k] = v.uid
			v.next_lane = v.lane
			v.turn = roads.junction(k,d,out,v.lane,v.next_lane)
			v.travel = roads.STOP-v.remaining
			turn_step(v,dt)
			return
		if line < 15:
			limit = minf(limit,7.5)
	var step = v.drive(dt,gap,limit)
	v.remaining -= step
	v.position += d*step
	if local:
		var next = move_toward(v.lateral,(v.lane+0.5)*roads.LANE,minf(1.7*dt,step*0.32))
		var side = roads.left(d)*(next-v.lateral)
		v.position += side
		v.face(d*maxf(step,0.001)+side)
		v.lateral = next

func turn_step(v: Vehicle, dt: float):
	var k = v.route[v.index]
	var end = v.turn.get_baked_length()
	var out = (roads.world(v.route[v.index+1])-roads.world(k)).normalized()
	v.travel += v.drive(dt,100,7.5*speed_factor)
	if v.travel < 0:
		v.position = v.turn.get_point_position(0)+v.direction*v.travel
	elif v.travel < end:
		v.position = v.turn.sample_baked(v.travel)
		v.face(v.turn.sample_baked(minf(end,v.travel+0.3))-v.position)
	else:
		v.position = v.turn.sample_baked(end)+out*(v.travel-end)
		v.face(out)
		if v.travel >= end+v.length/2:
			reserved.erase(k)
			v.direction = out
			v.remaining = roads.spacing-roads.STOP-(v.travel-end)
			v.index += 1
			v.changed = false
			v.turn = null

func metrics() -> Dictionary:
	var speeds: Array[float] = []
	var stopped = 0
	var queues = {}
	var wait = 0.0
	for v in cars:
		speeds.append(v.speed*3.6)
		wait += v.waiting
		if v.speed < 0.2:
			stopped += 1
			if not v.service and not v.elevated and v.index < v.route.size()-1:
				var key = str(v.route[v.index-1])+" -> "+str(v.route[v.index])
				queues[key] = queues.get(key,0)+1
	return {"vehicles": cars.size(), "stopped": stopped, "speeds_kmh": speeds,
		"queues": queues, "wait_s": wait, "completed": finished, "mean_trip_s": total_time/maxi(1,finished),
		"vehicles_per_km": cars.size()*1000.0/(roads.spacing*(roads.links.size()+6)-18)}
