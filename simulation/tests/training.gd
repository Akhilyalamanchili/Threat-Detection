extends SceneTree

# Offline supervision only. Render identical frames with different plume layers.
# These labels never enter the inference bridge.
func _initialize():
	run.call_deferred()

func capture(cam, path):
	cam.viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	var img = cam.viewport.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	assert(img.save_png(path) == OK)

func run():
	var base = OS.get_environment("NAGAR_TRAIN")
	if base.is_empty() or DisplayServer.get_name() == "headless" or OS.has_environment("NAGAR_FEEDS"):
		quit(2)
		return
	var host = load("res://main.tscn").instantiate()
	root.add_child(host)
	host.paused = true
	host.set_process(false)
	for kind in ["Vehicle fire","Building fire","Steam","Crowd","Panic","Bus queue","Erratic walking","Routine"]:
		for trial in 6:
			host.config.seed = 4020+trial
			host.reset()
			var sim = host.sim
			sim.scenarios.logging = false
			var folder = base.path_join(str(trial)).path_join(kind)
			DirAccess.make_dir_recursive_absolute(folder)
			var cam = host.network.cameras[1]
			cam.viewport.size = Vector2i(640,360)
			cam.viewport.msaa_3d = Viewport.MSAA_DISABLED
			var target = Vector3(48,1,-9)
			var offset = [Vector3(-24,9,1),Vector3(24,10,8),Vector3(-16,8,14),Vector3(14,11,17),Vector3(-30,10,12),Vector3(22,9,10)][trial]
			cam.lens.global_position = target+offset
			cam.lens.look_at(target)
			cam.lens.fov = 68+trial*2
			if kind != "Routine":
				sim.scenarios.schedule(kind,0,1+trial%3)
			var fire = kind in ["Vehicle fire","Building fire"]
			var length = 14 if fire or kind == "Steam" else 40
			for i in length:
				for j in (13 if length == 14 else 5):
					sim.step()
				var path = folder.path_join("%03d" % i)
				await capture(cam,path+".png")
				if fire:
					var plume = sim.scenarios.active[0].visual.plume
					for k in 14:
						plume[k].visible = false
					await capture(cam,path+"-smoke.png")
					for node in plume:
						node.visible = false
					await capture(cam,path+"-clear.png")
			print("Training clip ",folder)
	quit()
