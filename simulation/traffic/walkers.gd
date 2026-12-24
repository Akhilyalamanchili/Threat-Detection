extends Node3D

class Walker extends AnimatableBody3D:
	var uid: int
	var start: Vector3
	var finish: Vector3
	var junction: Vector2i
	var crossing: bool
	var moving := false
	var pace: float
	var speed := 0.0
	var goal_speed := 0.0
	var gait
	var retreating := false

	func face(d: Vector3,dt: float):
		var angle = atan2(-d.z,d.x)
		rotation.y = rotate_toward(rotation.y,angle,dt*5.4)

	func reverse():
		var old = finish
		finish = start
		start = old

var people: Array[Walker] = []
var signals
var fleet
var crossings := 0
var hazards: Array = []

func setup(roads, lights, vehicles, assets, cfg: Dictionary):
	signals = lights
	fleet = vehicles
	var rng = RandomNumberGenerator.new()
	rng.seed = int(cfg.seed)+2
	for i in int(cfg.pedestrians):
		var p = Walker.new()
		p.add_to_group("sensor_candidates")
		p.uid = i+1
		p.sync_to_physics = false
		p.collision_layer = 4
		var col = CollisionShape3D.new()
		col.shape = CapsuleShape3D.new()
		col.shape.radius = 0.26
		col.shape.height = 1.72
		col.position.y = 0.86
		p.add_child(col)
		var edge = roads.links[rng.randi()%roads.links.size()]
		var d = (roads.world(edge[1])-roads.world(edge[0])).normalized()
		var side = roads.left(d)*(1 if i%2 else -1)
		p.junction = edge[0]
		p.crossing = i%3 == 0 and edge[0] != roads.circle
		p.pace = rng.randf_range(1.45,1.9)
		if p.crossing:
			var mid = roads.world(edge[0])+d*rng.randf_range(9.6,11.3)
			p.start = mid+side*8.7
			p.finish = mid-side*8.7
			p.position = p.start
		else:
			var offset = side*rng.randf_range(8.45,10.52)+Vector3.UP*0.14
			p.start = roads.world(edge[0])+d*13+offset
			p.finish = roads.world(edge[1])-d*13+offset
			p.position = p.start.lerp(p.finish,rng.randf())
			p.moving = true
			p.speed = p.pace
			p.goal_speed = p.pace
		p.face(p.finish-p.start,1.0)
		if assets:
			assets.person(p)
		add_child(p)
		people.append(p)

func decide():
	for p in people:
		if p.crossing:
			if not p.moving and signals.can_cross(p.junction) and not fleet.reserved.has(p.junction):
				p.moving = true
			p.goal_speed = p.pace if p.moving else 0.0
			continue
		var danger = INF
		var closest = Vector3.ZERO
		for hazard in hazards:
			var distance = p.position.distance_to(hazard)
			if distance < danger:
				danger = distance
				closest = hazard
		# Hold at the safe end of the pavement instead of reversing into danger.
		p.goal_speed = p.pace
		if danger < 24 or (p.retreating and danger < 30):
			if not p.retreating and p.finish.distance_to(closest) < p.start.distance_to(closest):
				p.reverse()
			p.retreating = true
			p.goal_speed = 3.6
		else:
			p.retreating = false

func tick(dt: float):
	for p in people:
		var delta = p.finish-p.position
		var remaining = delta.length()
		if remaining > 0.001:
			p.face(delta,dt)
		var goal = p.goal_speed
		if p.moving and remaining < 0.001:
			p.speed = 0
			if not p.retreating:
				p.reverse()
				if p.crossing:
					p.moving = false
					p.goal_speed = 0
					crossings += 1
			goal = 0
		# Wait for the body to turn before pushing off in the opposite direction.
		if p.basis.x.dot(delta.normalized()) < 0.92:
			goal = 0
		var accel = 5.0 if p.retreating else 3.5
		goal = minf(goal,sqrt(2*accel*remaining))
		p.speed = move_toward(p.speed,goal,accel*dt)
		var old = p.position
		if goal > 0:
			p.position = old.move_toward(p.finish,dt*p.speed)
		if p.gait:
			p.gait.advance(old.distance_to(p.position),dt)
