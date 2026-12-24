extends SceneTree

func _initialize():
	run.call_deferred()

func run():
	var scene = load("res://main.tscn").instantiate()
	root.add_child(scene)
	await create_timer(1.5).timeout
	var begin = Time.get_ticks_msec()
	var first = scene.sim.tick
	for j in 400:
		await process_frame
	var seconds = (Time.get_ticks_msec()-begin)/1000.0
	print("400 frames at %.1f FPS, %.1f simulation ticks/s" % [400/seconds,(scene.sim.tick-first)/seconds])
	if "--capture" in OS.get_cmdline_user_args():
		for i in 4:
			scene.preset(i)
			scene.ui_time = 0
			for j in 4:
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("user://view%d.png"%i)
		print("Views saved to ",OS.get_user_data_dir())
	quit()
