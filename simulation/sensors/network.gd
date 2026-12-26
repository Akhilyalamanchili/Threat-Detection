extends Node3D

const Sensor = preload("res://sensors/sensor.gd")
var cameras: Array[Sensor] = []
var abstract_mode := false
var world
var headless := false

func setup(sim):
	world = sim
	headless = DisplayServer.get_name() == "headless"
	var cfg = JSON.parse_string(FileAccess.get_file_as_string("res://config/cameras.json"))
	for i in cfg.mounts.size():
		var sensor = Sensor.new()
		add_child(sensor)
		sensor.setup(i,cfg,sim)
		cameras.append(sensor)
	if not OS.get_environment("NAGAR_FEEDS").is_empty():
		var bridge = preload("res://sensors/bridge.gd").new()
		bridge.folder = OS.get_environment("NAGAR_FEEDS")
		add_child(bridge)
		for camera in cameras:
			camera.observation.connect(bridge.enqueue)

func set_abstract(enabled: bool):
	abstract_mode = enabled
	for sensor in cameras:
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

func update():
	for sensor in cameras:
		sensor.deliver(world)
		if not headless and not abstract_mode:
			sensor.sample(world,false)

func _physics_process(_delta):
	if abstract_mode:
		for sensor in cameras:
			sensor.deliver(world)
			sensor.sample(world,true)
