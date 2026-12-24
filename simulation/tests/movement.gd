extends SceneTree

const Vehicle = preload("res://traffic/vehicle.gd")
var failed = false

func check(ok: bool, message: String):
	if not ok:
		failed = true
		push_error(message)

func _initialize():
	run.call_deferred()

func run():
	var scene = load("res://main.tscn").instantiate()
	root.add_child(scene)
	scene.paused = true
	scene.config.vehicles = 0
	scene.reset()
	var sim = scene.sim
	var p = sim.walkers.people[8]
	var dt = 1.0/sim.hz
	var planted = 0
	var lift = 0.0
	for i in 60:
		var previous = p.position
		var shoe = p.gait.shoes[0]
		var foot = shoe.global_position
		sim.step()
		check(absf(previous.distance_to(p.position)-dt*p.pace) < 0.0001,"Uneven pedestrian motion")
		if i > 10 and p.gait.phase > 0.08 and p.gait.phase < 0.47:
			check(foot.distance_to(shoe.global_position) < 0.002,"Sliding stance foot")
			planted += 1
		lift = maxf(lift,shoe.global_position.y-p.position.y-0.075)
	check(planted > 10 and lift > 0.10,"Incomplete stride")
	p.position = p.finish-p.basis.x*0.4
	var old_direction = p.basis.x
	for i in 50:
		var before = p.rotation.y
		sim.step()
		check(absf(angle_difference(before,p.rotation.y)) < 5.5*dt,"Pedestrian snapped around")
	check(old_direction.dot(p.basis.x) < -0.99,"Walker did not turn around")
	var bike = Vehicle.new(1,"bike",1.0)
	var k = sim.roads.circle
	bike.route = [k+Vector2i.LEFT,k,k+Vector2i.RIGHT]
	bike.direction = Vector3.RIGHT
	bike.lane = 1
	bike.lateral = 5.4
	bike.remaining = 22.0
	bike.position = sim.roads.world(k)+Vector3(-22,0,-5.4)
	sim.fleet.models.vehicle(bike,bike.kind,bike.length,bike.width,bike.uid)
	sim.fleet.add_child(bike)
	sim.fleet.cars.append(bike)
	var rig = bike.rig.motorcycle
	for i in 12:
		bike.rig.advance(bike,0,0,dt,false)
	check(rig.support > 0.99 and rig.boots[0].position.y < 0.06,"Stopped rider needs ground support")
	bike.speed = 4.0
	var bank = 0.0
	var yaw = 0.0
	for i in 340:
		var before = bike.rotation.y
		sim.step()
		yaw = maxf(yaw,absf(angle_difference(before,bike.rotation.y)))
		bank = maxf(bank,absf(rig.lean))
		if bike.index == 2 and bike.remaining < 64:
			break
	check(bank > 0.15 and bank <= 0.53,"Bike banking")
	check(yaw < deg_to_rad(5),"Sharp heading change")
	check(bike.index == 2 and absf(rig.lean) < 0.04 and rig.support == 0,"Bike did not straighten")
	print("Peak lean %.1f deg, peak yaw %.1f deg/tick, planted samples %d" % [rad_to_deg(bank),rad_to_deg(yaw),planted])
	print("Motion: ","FAIL" if failed else "PASS")
	quit(1 if failed else 0)
