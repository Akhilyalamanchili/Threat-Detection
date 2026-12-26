extends SceneTree

# Render short, independent evaluation clips. Scenario names stay outside the manifest.
const Exporter = preload("res://sensors/export.gd")

func _initialize():
	run.call_deferred()

func run():
	var base = OS.get_environment("NAGAR_CLIPS")
	if base.is_empty() or DisplayServer.get_name() == "headless":
		quit(2)
		return
	var index = int(OS.get_environment("NAGAR_CAMERA")) if OS.has_environment("NAGAR_CAMERA") else 2
	var site = int(OS.get_environment("NAGAR_SITE"))
	var host = load("res://main.tscn").instantiate()
	root.add_child(host)
	host.paused = true
	if OS.has_environment("NAGAR_VEHICLES"):
		host.config.vehicles = clampi(int(OS.get_environment("NAGAR_VEHICLES")),0,250)
	host.set_process(false)
	for kind in host.sim.scenarios.TYPES.duplicate():
		if kind in host.sim.scenarios.FAULTS or (OS.get_cmdline_user_args() and kind not in OS.get_cmdline_user_args()):
			continue
		host.reset()
		var sim = host.sim
		sim.scenarios.logging = false
		for step in int(OS.get_environment("NAGAR_WARMUP"))*sim.hz:
			sim.step()
		sim.scenarios.schedule(kind,site,3)
		var camera = host.network.cameras[index-1]
		# Optional visible queue for deterministic congestion checks, isolated from traffic.
		if kind == "Congestion" and OS.has_environment("NAGAR_QUEUE"):
			for i in 10:
				var car = Node3D.new()
				sim.add_child(car)
				car.position = Vector3(40+floori(i/2.0)*7,0,-1.8-3.6*(i%2))
				sim.fleet.models.vehicle(car,"car",4.4,1.85,i)
		var folder = base.path_join(kind)
		DirAccess.make_dir_recursive_absolute(folder)
		var log_file = FileAccess.open(folder.path_join("frames.jsonl"),FileAccess.WRITE)
		var last_tick = -1
		for i in (100 if kind == "Congestion" and not OS.has_environment("NAGAR_QUEUE") else 45):
			for j in 5:
				sim.step()
			camera.deliver(sim)
			camera.sample(sim,false)
			await RenderingServer.frame_post_draw
			if not camera.output.has("image"):
				continue
			var p = camera.output
			if p.tick == last_tick:
				continue
			last_tick = p.tick
			var img = p.image.duplicate()
			img.convert(Image.FORMAT_RGB8)
			var row = Exporter.describe(p,img)
			row.file = "%d.jpg" % p.tick
			img.save_jpg(folder.path_join(row.file),0.9)
			log_file.store_line(JSON.stringify(row))
		log_file.close()
		print("Captured ", kind)
	quit()
