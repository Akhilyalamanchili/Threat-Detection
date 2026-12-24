extends Node3D

class Walker extends AnimatableBody3D:
	var uid: int
	var start: Vector3
	var finish: Vector3
	var junction: Vector2i
	var crossing: bool
	var moving := false
	var pace: float
	var stride := 0.0
	var legs: Array = []
	var arms: Array = []

	func walk(swing: float):
		if legs:
			legs[0].rotation.z = swing
			legs[1].rotation.z = -swing
			arms[0].rotation.z = -swing*0.78
			arms[1].rotation.z = swing*0.78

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
			var offset = side*rng.randf_range(8.3,10.6)
			p.start = roads.world(edge[0])+d*13+offset
			p.finish = roads.world(edge[1])-d*13+offset
			p.position = p.start.lerp(p.finish,rng.randf())
			p.moving = true
		if assets:
			assets.person(p)
		add_child(p)
		people.append(p)

func tick(dt: float):
	for p in people:
		if not p.moving:
			if not signals.can_cross(p.junction) or fleet.reserved.has(p.junction):
				continue
			p.moving = true
		var pace = p.pace
		if not p.crossing:
			for hazard in hazards:
				if p.position.distance_to(hazard) < 24:
					pace = 3.6
					if (p.finish-p.position).dot(hazard-p.position) > 0:
						var previous = p.start
						p.start = p.finish
						p.finish = previous
					break
		var d = p.finish-p.position
		p.rotation.y = atan2(-d.z,d.x)
		p.position = p.position.move_toward(p.finish,pace*dt)
		p.stride += dt*pace*6
		p.walk(sin(p.stride)*0.42)
		if p.position == p.finish:
			var tmp = p.finish
			p.finish = p.start
			p.start = tmp
			if p.crossing:
				p.moving = false
				p.walk(0.0)
				crossings += 1
