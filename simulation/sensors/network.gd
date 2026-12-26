extends Node3D

const Sensor = preload("res://sensors/sensor.gd")
var cameras: Array[Sensor] = []
var abstract_mode := false
var world
var headless := false
var streaming := false
var monitor := false
var compress := false
var browser_ai
var elapsed := 0.0
var endpoint := ""
const Exporter = preload("res://sensors/export.gd")

func setup(sim):
	world = sim
	headless = DisplayServer.get_name() == "headless"
	var cfg = JSON.parse_string(FileAccess.get_file_as_string("res://config/cameras.json"))
	for i in cfg.mounts.size():
		var sensor = Sensor.new()
		add_child(sensor)
		sensor.setup(i,cfg,sim)
		cameras.append(sensor)
	if OS.has_feature("web") and JavaScriptBridge.eval("!!window.nagarFeed"):
		streaming = true
		monitor = JavaScriptBridge.eval("window.nagarFeed.monitor === true")
		compress = JavaScriptBridge.eval("window.nagarFeed.compress === true")
		if JavaScriptBridge.eval("window.nagarFeed.local === true"):
			browser_ai = JavaScriptBridge.get_interface("nagarFeed")
		endpoint = JavaScriptBridge.eval("window.location.origin") + "/frame"
		for camera in cameras:
			var request = HTTPRequest.new()
			request.timeout = 2
			add_child(request)
			request.request_completed.connect(receive_orders)
			camera.observation.connect(send_frame.bind(request))
	if not OS.get_environment("NAGAR_FEEDS").is_empty():
		var bridge = preload("res://sensors/bridge.gd").new()
		bridge.folder = OS.get_environment("NAGAR_FEEDS")
		add_child(bridge)
		for camera in cameras:
			camera.observation.connect(bridge.enqueue)

func set_abstract(enabled: bool):
	abstract_mode = enabled
	for sensor in cameras:
		if OS.has_feature("web"):
			sensor.set_preview_size(false)
		sensor.pending.clear()
		sensor.capture = {}
		sensor.output = {}
		sensor.buffer.clear()
		sensor.delivered.clear()
		sensor.status = "Starting"
		sensor.next_tick = world.tick

func toggle_effects():
	for sensor in cameras:
		sensor.effects = not sensor.effects
	set_abstract(false)

var last_sent := {}
var signals_received := []
var feedback_tick := -1
var feedback_time := 0

func receive_orders(result, code, _headers, body):
	if not streaming or result != HTTPRequest.RESULT_SUCCESS or code != 200:
		return
	var feedback = JSON.parse_string(body.get_string_from_utf8())
	if not feedback is Dictionary or feedback.run_id != world.run_id or feedback.tick < feedback_tick:
		return
	feedback_tick = int(feedback.tick)
	feedback_time = Time.get_ticks_msec()
	signals_received = feedback.signals
	for order in feedback.orders:
		world.scenarios.dispatch(order)

func send_frame(packet, request):
	if not streaming or abstract_mode or request.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	if packet.seconds - last_sent.get(packet.sensor,-1.0) < 0.65:
		return
	var image: Image
	if packet.has("image"):
		image = packet.image.duplicate()
		image.resize(640,360)
	else:
		image = packet.texture.get_image()
	image.convert(Image.FORMAT_RGB8)
	if browser_ai:
		browser_ai.submit(packet.sensor,Marshalls.raw_to_base64(image.save_jpg_to_buffer(0.86)))
		last_sent[packet.sensor] = packet.seconds
		return
	var metadata = Exporter.describe(packet,image)
	metadata.faults = {}
	for cam in cameras:
		if cam.status in ["Sensor offline","Link down","Frozen"]:
			metadata.faults[cam.sensor_id] = cam.status
	metadata.encoding = "jpeg" if compress else "rgb"
	var data = (JSON.stringify(metadata)+"\n").to_utf8_buffer()
	data.append_array(image.save_jpg_to_buffer(0.86) if compress else image.get_data())
	if request.request_raw(endpoint,["Content-Type: application/octet-stream"],HTTPClient.METHOD_POST,data) == OK:
		last_sent[packet.sensor] = packet.seconds

func stream(dt, selected, visible_board):
	if abstract_mode:
		return
	if visible_board and selected < 0:
		update()
		return
	if selected >= 0:
		update(selected)
	elapsed += dt
	if elapsed < 0.095 or (selected >= 0 and not cameras[selected].capture.is_empty()):
		return
	elapsed = minf(elapsed - 0.095, 0.045)
	if next_preview == selected:
		next_preview = (next_preview+1)%cameras.size()
	var sensor = cameras[next_preview]
	next_preview = (next_preview+1)%cameras.size()
	sensor.set_preview_size(true)
	sensor.deliver(world)
	sensor.sample(world,false)

var next_preview := 0

func update(selected := -1):
	# Spread WebGL readbacks across frames. A hidden feed has no browser consumer.
	if OS.has_feature("web") and not abstract_mode:
		if selected >= 0:
			var camera = cameras[selected]
			camera.set_preview_size(false)
			camera.deliver(world)
			camera.sample(world,false)
			return
		for sensor in cameras:
			sensor.set_preview_size(true)
			sensor.deliver(world)
		for i in cameras.size():
			var preview = cameras[next_preview]
			next_preview = (next_preview+1)%cameras.size()
			preview.sample(world,false)
			if not preview.capture.is_empty():
				break
		return
	for sensor in cameras:
		sensor.deliver(world)
		if not headless and not abstract_mode:
			sensor.sample(world,false)

func _physics_process(_delta):
	if abstract_mode:
		for sensor in cameras:
			sensor.deliver(world)
			sensor.sample(world,true)
