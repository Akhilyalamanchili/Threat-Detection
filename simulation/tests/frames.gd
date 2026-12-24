extends SceneTree

# Requires a graphical renderer. Check actual pixel data and lossless export.
var failed := false

func check(ok: bool, msg: String):
	if not ok:
		push_error(msg)
		failed = true

func _initialize():
	run.call_deferred()

func run():
	var host = load("res://main.tscn").instantiate()
	root.add_child(host)
	host.sim.scenarios.logging = false
	host.sim.scenarios.schedule("Vehicle fire",0,2)
	host.monitors.open_camera(1)
	await create_timer(2.8).timeout
	host.paused = true
	var first = host.network.cameras[1]
	var ui = host.monitors
	var writer = ui.exporter
	for sensor in host.network.cameras:
		var p = sensor.output
		check(p.has("image"),sensor.sensor_id+" missing image")
		if not p.has("image"):
			continue
		check(p.image.get_size() == Vector2i(1920,1080),"Full HD")
		check(p.image.get_format() in [Image.FORMAT_RGB8,Image.FORMAT_RGBA8] and p.profile == "RGB","Clean RGB")
		check(sensor.delivered.size() == 6,"Burst incomplete")
		if sensor.delivered.is_empty():
			continue
		check(sensor.delivered[0].tick < p.tick,"Capture clock")
		check(sensor.delivered[0].image.get_data() != p.image.get_data(),"Frozen image")
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("user://monitor-hd.png")
	var frames = first.delivered.duplicate()
	check(writer.save(first,true),"Failed to start export")
	while writer.worker.is_started():
		await process_frame
	check(writer.result == OK,"PNG worker")
	var index = FileAccess.open(writer.folder.path_join("frames.jsonl"),FileAccess.READ)
	if not index:
		quit(1)
		return
	for frame in frames:
		var row = JSON.parse_string(index.get_line())
		check(row.run_id == host.sim.run_id and row.tick == frame.tick and row.camera == first.sensor_id,"Metadata mismatch")
		var png = Image.load_from_file(writer.folder.path_join(row.file))
		var rgb = frame.image.duplicate()
		rgb.convert(Image.FORMAT_RGB8)
		check(png.get_data() == rgb.get_data(),"Pixel mismatch")
	check(writer.save(first,false),"Single-frame export")
	while writer.worker.is_started():
		await process_frame
	check(writer.result == OK and DirAccess.get_files_at(writer.folder).size() == 2,"Single PNG and metadata")
	ui.toggle_effects()
	check(not writer.save(first,false),"Stale export")
	host.paused = false
	host.sim.scenarios.climate("Rain",18,false,1)
	await create_timer(1.0).timeout
	check(host.network.cameras[7].output.get("profile") == "Thermal proxy","Optional filter")
	ui.toggle_effects()
	await create_timer(0.8).timeout
	check(first.output.get("profile") == "RGB","RGB recovery")
	print("Camera pixels and PNG export: ","FAIL" if failed else "PASS")
	quit(1 if failed else 0)
