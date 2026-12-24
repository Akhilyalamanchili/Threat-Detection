extends SceneTree

var failed := false

func check(ok: bool, reason: String):
	if not ok:
		failed = true
		push_error(reason)

func _initialize():
	run.call_deferred()

func box(parent: Node3D, location: Vector3) -> StaticBody3D:
	var body = StaticBody3D.new()
	var collision = CollisionShape3D.new()
	collision.shape = BoxShape3D.new()
	collision.shape.size = Vector3.ONE*0.5
	body.add_child(collision)
	parent.add_child(body)
	body.global_position = location
	return body

func run():
	var scene = load("res://main.tscn").instantiate()
	root.add_child(scene)
	scene.paused = true
	var sim = scene.sim
	sim.scenarios.logging = false
	var net = scene.network
	var cam = net.cameras[0]
	var fixed = net.cameras[1]
	check(net.cameras.size() == 8,"Mount count")
	var pose = cam.lens.global_transform
	scene.preset(2)
	check(cam.lens.global_transform == pose,"Spectator motion reached sensor")
	var front = pose.origin-pose.basis.z*6
	var target = box(sim,front)
	await physics_frame
	await physics_frame
	check(cam.sees(target,front),"Unobstructed sensor ray")
	var blocker = box(sim,front+pose.basis.z*3)
	await physics_frame
	await physics_frame
	check(not cam.sees(target,front),"Occlusion")
	check(not cam.sees(target,pose.origin+pose.basis.z*2),"Rear blind spot")
	check(not cam.sees(target,pose.origin-pose.basis.z*120),"Range limit")
	blocker.free()
	target.free()
	cam.adjust(300,200,10)
	check(cam.pan == cam.config.pan_limit and cam.zoom == cam.config.max_zoom,"PTZ clamp")
	var locked = fixed.lens.global_transform
	fixed.adjust(40,10,2)
	check(fixed.lens.global_transform == locked and fixed.zoom == 1,"Fixed camera moved")
	net.set_abstract(true)
	for i in 15:
		sim.step()
		cam.deliver(sim)
		cam.sample(sim,true)
	check(cam.output.has("detections"),"No observation delivered")
	var last = cam.output.sequence
	sim.scenarios.schedule("Network outage",0,1)
	for i in 12:
		sim.step()
		cam.deliver(sim)
		cam.sample(sim,true)
	check(cam.status == "Link down" and cam.sequence > last and cam.output.sequence == last,"Offline buffering")
	var recorded = cam.sequence
	sim.scenarios.schedule("Sensor outage",0,1)
	for i in 12:
		sim.step()
		cam.deliver(sim)
		cam.sample(sim,true)
	check(cam.sequence == recorded and cam.status == "Sensor offline","Disabled sensor captured")
	for event in sim.scenarios.active.duplicate():
		sim.scenarios.finish(event)
	for i in 12:
		sim.step()
		cam.deliver(sim)
		cam.sample(sim,true)
	check(cam.output.sequence > recorded and cam.status == "Live","Recovery")
	check(cam.buffer.size() <= cam.config.buffer_frames,"Unbounded recording")
	print("Camera checks: ","FAIL" if failed else "PASS")
	quit(1 if failed else 0)
