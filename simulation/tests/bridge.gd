extends SceneTree

func _initialize():
	run.call_deferred()

func run():
	var folder = OS.get_environment("NAGAR_FEEDS")
	if folder.is_empty():
		push_error("Set NAGAR_FEEDS to a temporary test directory")
		quit(1)
		return
	var host = load("res://main.tscn").instantiate()
	root.add_child(host)
	host.paused = true
	var img = Image.load_from_file(ProjectSettings.globalize_path("res://../docs/camera-frame.png").simplify_path())
	var cam = host.network.cameras[0]
	for seq in [1,2]:
		cam.observation.emit({"sensor":"C01","sequence":seq,"tick":seq,"seconds":seq/30.0,
			"run_id":"bridge-test","pose":cam.lens.global_transform,"hfov":cam.lens.fov,
			"profile":"RGB","image":img})
		await create_timer(0.25).timeout
	var file = FileAccess.open(folder.path_join("C01.frame"),FileAccess.READ)
	if file:
		var meta = JSON.parse_string(file.get_line())
		var frame = Image.new()
		var error = frame.load_jpg_from_buffer(file.get_buffer(file.get_length()-file.get_position()))
		if error == OK and frame.get_size() == img.get_size() and meta.sequence == 2 and meta.camera == "C01":
			print("Bridge checks: PASS")
			quit()
			return
	push_error("Bridge frame missing or corrupt")
	quit(1)
