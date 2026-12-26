extends SceneTree

# One vehicle and optionally a walker, observed from two different angles with a short blind interval.
const Exporter = preload("res://sensors/export.gd")

func _initialize():
	run.call_deferred()

func run():
	var folder = OS.get_environment("NAGAR_CLIPS")
	if folder.is_empty() or DisplayServer.get_name() == "headless":
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(folder)
	var host = load("res://main.tscn").instantiate()
	root.add_child(host)
	host.paused = true
	host.set_process(false)
	host.config.vehicles = 0
	host.config.pedestrians = 0
	host.reset()
	host.sim.scenarios.logging = false
	var car = Node3D.new()
	host.sim.add_child(car)
	host.sim.fleet.models.vehicle(car,"car",4.4,1.85,1)
	var walker
	if "--walker" in OS.get_cmdline_user_args():
		walker = preload("res://traffic/walkers.gd").Walker.new()
		walker.uid = 1
		walker.sync_to_physics = false
		host.sim.add_child(walker)
		host.sim.fleet.models.person(walker)
	var log_file = FileAccess.open(folder.path_join("frames.jsonl"),FileAccess.WRITE)
	for i in 24:
		for step in 5:
			host.sim.step()
		car.position = Vector3(39+i*0.8,0,-5.4)
		if walker:
			walker.position = Vector3(42+i*0.24,0.14,-9.6)
			walker.gait.advance(0.24,1.0/6)
		if i in [10,11]:
			continue
		var j = 0 if i<10 else 1
		var cam = host.network.cameras[j]
		cam.lens.global_position = [Vector3(28,8,-8),Vector3(32,9,3)][j]
		cam.lens.look_at(Vector3(48,0,-5.4))
		cam.lens.fov = 65
		cam.deliver(host.sim)
		cam.sample(host.sim,false)
		await RenderingServer.frame_post_draw
		if not cam.output.has("image"):
			continue
		var p = cam.output
		var img = p.image.duplicate()
		img.convert(Image.FORMAT_RGB8)
		var row = Exporter.describe(p,img)
		row.file = "%d.jpg" % p.tick
		if img.save_jpg(folder.path_join(row.file),0.9)!=OK:
			quit(1)
			return
		log_file.store_line(JSON.stringify(row))
	log_file.close()
	quit()
