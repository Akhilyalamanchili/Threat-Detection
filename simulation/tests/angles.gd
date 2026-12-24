extends SceneTree

# Graphical smoke test. Inspect these images for clipping and lighting regressions.
var host
var failed := false

func _initialize():
	run.call_deferred()

func capture(label: String):
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var frame = root.get_texture().get_image()
	var error = frame.save_png("user://"+label+".png")
	if error != OK or not host.camera.global_transform.is_finite():
		push_error("Invalid frame "+label)
		failed = true

func run():
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	host.paused = true
	host.hud.visible = false
	for i in 100:
		host.sim.step()
	for i in 4:
		host.preset(i)
		await capture(["junction","district","circle","street"][i])
	for i in 3:
		host.follow(i)
		await capture(["chase","front","side"][i])
	for kind in ["bus","truck","bike","auto"]:
		var found = false
		for v in host.sim.fleet.cars:
			if v.kind == kind:
				found = true
				host.tracking.target = v
				host.tracking.heading = v.rotation.y
				host.follow(1)
				await capture(kind)
				break
		if not found:
			push_error("No "+kind+" to inspect")
			failed = true
	host.preset(3)
	for setting in [["Rain",18,"rain"],["Clear",0,"night"]]:
		host.sim.scenarios.climate(setting[0],setting[1],false,1)
		host.sim.step()
		await capture(setting[2])
	host.sim.scenarios.climate("Clear",12,false,1)
	host.hud.visible = true
	host.monitors.toggle_board()
	host.paused = false
	await create_timer(1.3).timeout
	for sensor in host.network.cameras:
		if not sensor.output.has("image"):
			push_error("Missing image from "+sensor.sensor_id)
			failed = true
	await capture("cctv")
	print("Views saved to ",OS.get_user_data_dir())
	quit(1 if failed else 0)
