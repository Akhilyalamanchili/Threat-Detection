extends Node

# One immutable snapshot at a time. PNG encoding runs outside the render loop.
const ROOT = "user://captures"
var worker = Thread.new()
var message := ""
var folder := ""
var result := OK

func save(sensor, burst: bool) -> bool:
	if worker.is_started() or not sensor.output.has("image") or sensor.status != "Live":
		return false
	var packets = sensor.delivered.duplicate() if burst else [sensor.output]
	if packets.is_empty():
		return false
	folder = ROOT.path_join("%s-%d-%d" % [sensor.sensor_id,Time.get_unix_time_from_system(),Time.get_ticks_usec()])
	message = "Saving %d PNG…" % packets.size()
	result = worker.start(encode.bind(folder,packets))
	if result != OK:
		message = "Cannot start export"
		return false
	return true

func encode(path: String, packets: Array) -> int:
	var error = DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path))
	if error != OK:
		return error
	var manifest = FileAccess.open(path.path_join("frames.jsonl"),FileAccess.WRITE)
	if not manifest:
		return FileAccess.get_open_error()
	for packet in packets:
		var filename = "%s_%08d.png" % [packet.sensor,packet.tick]
		var image: Image = packet.image.duplicate()
		image.convert(Image.FORMAT_RGB8)
		error = image.save_png(path.path_join(filename))
		if error != OK:
			return error
		var metadata = describe(packet,image)
		metadata.file = filename
		manifest.store_line(JSON.stringify(metadata))
		manifest.flush()
		if manifest.get_error() != OK:
			return manifest.get_error()
	manifest.close()
	return OK

func _process(_dt):
	if worker.is_started() and not worker.is_alive():
		result = worker.wait_to_finish()
		message = "Saved ✓" if result == OK else "Export failed"
		if result == OK:
			print("Saved camera frames: ",ProjectSettings.globalize_path(folder))
		else:
			push_error("Camera export failed: "+error_string(result))

func _exit_tree():
	if worker.is_started():
		worker.wait_to_finish()

static func describe(packet: Dictionary, image: Image) -> Dictionary:
	var pose: Transform3D = packet.pose
	var q = pose.basis.get_rotation_quaternion()
	return {"run_id":packet.run_id,"camera":packet.sensor,"sequence":packet.sequence,
		"tick":packet.tick,"seconds":packet.seconds,"profile":packet.profile,
		"width":image.get_width(),"height":image.get_height(),"hfov_deg":packet.hfov,
		"location_m":[pose.origin.x,pose.origin.y,pose.origin.z],
		"rotation_xyzw":[q.x,q.y,q.z,q.w]}
