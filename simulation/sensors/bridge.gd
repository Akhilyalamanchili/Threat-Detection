extends Node

const Exporter = preload("res://sensors/export.gd")
var folder: String
var latest := {}
var worker := Thread.new()

func _ready():
	var error = DirAccess.make_dir_recursive_absolute(folder)
	if error != OK:
		push_error("Cannot create feed directory: " + error_string(error))
		set_process(false)

func enqueue(packet: Dictionary):
	if packet.has("image") and is_processing():
		latest[packet.sensor] = packet

func _process(_delta):
	heartbeat(get_parent())
	if worker.is_alive():
		return
	if worker.is_started():
		worker.wait_to_finish()
	if latest.is_empty():
		return
	var batch = latest.values()
	latest.clear()
	if worker.start(publish.bind(batch)) != OK:
		push_error("Cannot start camera bridge")
		set_process(false)

func publish(batch: Array):
	for packet in batch:
		var image: Image = packet.image.duplicate()
		image.convert(Image.FORMAT_RGB8)
		var path = folder.path_join(packet.sensor + ".frame")
		var file = FileAccess.open(path + ".tmp",FileAccess.WRITE)
		if not file:
			push_error("Cannot write " + path)
			continue
		file.store_line(JSON.stringify(Exporter.describe(packet,image)))
		file.store_buffer(image.save_jpg_to_buffer(0.9))
		file.flush()
		var error = file.get_error()
		file.close()
		if error != OK or DirAccess.rename_absolute(path + ".tmp",path) != OK:
			push_error("Cannot publish " + path)

func _exit_tree():
	if worker.is_started():
		worker.wait_to_finish()

# Independent heartbeat. A link loss leaves local captures advancing.
var next_health := 0

func heartbeat(network):
	var sim = network.world
	if sim.tick < next_health:
		return
	next_health = sim.tick + maxi(1,sim.hz/2)
	var counts = {}
	for camera in network.cameras:
		counts[camera.sensor_id] = [camera.sequence,camera.output.get("sequence",0),camera.manual_freeze]
	var path = folder.path_join("health.json")
	var file = FileAccess.open(path+".tmp",FileAccess.WRITE)
	if file:
		file.store_line(JSON.stringify({"run_id":sim.run_id,"seconds":sim.seconds,
			"tick":sim.tick,"counts":counts,"abstract":network.abstract_mode}))
		file.close()
		DirAccess.rename_absolute(path+".tmp",path)
