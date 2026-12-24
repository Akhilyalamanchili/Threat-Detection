extends SceneTree

var failed := false

func check(ok: bool, message: String):
	if not ok:
		push_error(message)
		failed = true

func _initialize():
	run.call_deferred()

func run():
	var scene = load("res://main.tscn").instantiate()
	root.add_child(scene)
	scene.paused = true
	var sim = scene.sim
	var k = Vector2i.ZERO
	var east = Vector2i.RIGHT
	var first = sim.fleet.cars[0]
	var initial = first.position
	var wheel_start = first.rig.roll
	await physics_frame
	await physics_frame
	var query = PhysicsRayQueryParameters3D.create(initial+Vector3.UP*10,initial-Vector3.UP,2)
	var hit = scene.get_world_3d().direct_space_state.intersect_ray(query)
	check(hit.get("collider") == first,"Vehicle missing from physics world")
	check(sim.tick == 0,"Pause")
	for i in 30:
		sim.step()
	var after = first.position
	check(after != initial and sim.seconds == 1.0,"Clock motion")
	check(first.rig.roll != wheel_start,"Rolling wheels")
	for mode in 3:
		scene.follow(mode)
		check(scene.camera.position.is_finite() and scene.view == -3,"Vehicle camera")
	var subject = scene.tracking.target
	scene.follow(0,true)
	check(scene.tracking.target != subject,"Vehicle selection")
	scene.reset()
	sim = scene.sim
	check(sim.fleet.cars[0].position == initial,"Seed reset")
	for i in 30:
		sim.step()
	check(sim.fleet.cars[0].position == after,"Determinism")
	check(sim.set_signal_failure(k,true) and sim.signals.light(k,true) == sim.signals.RED,"Signal failure")
	check(sim.set_signal_failure(k,false) and sim.signals.light(k,true) == sim.signals.GREEN,"Signal recovery")
	check(sim.set_road_closed(k,east,true),"Closure rejected")
	check(not sim.roads.neighbors(k).has(east),"Routing through closed road")
	var rerouted = sim.roads.detour(Vector2i.LEFT,k,Vector2i(2,0))
	check(rerouted.size() >= 5 and rerouted[1] != east,"Detour")
	for v in sim.fleet.cars:
		if v.elevated or v.service or v.blocked:
			continue
		for i in range(v.index,v.route.size()-1):
			check(not (v.route[i] in [k,east] and v.route[i+1] in [k,east]),"Active route includes closed road")
	check(sim.set_road_closed(k,east,false) and sim.roads.neighbors(k).has(east),"Reopening")
	for i in 4:
		scene.preset(i)
		check(scene.camera.position.is_finite(),"Camera position")
	print("Integration: ","FAIL" if failed else "PASS")
	quit(1 if failed else 0)
