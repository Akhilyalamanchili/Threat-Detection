extends Node3D

const Simulation = preload("res://world/simulation.gd")
const Hud = preload("res://ui/hud.gd")
const VIEWS = ["Central junction","District overview","Eastern circle","Street level"]
const SPEEDS = [0.25,0.5,1.0,2.0,4.0]
var atmosphere = preload("res://scenarios/atmosphere.gd").new()
var panel = preload("res://ui/scenarios.gd").new()
var network
var monitors = preload("res://ui/monitors.gd").new()
var sim: Simulation
var camera = Camera3D.new()
var hud = Hud.new()
var paused := false
var speed := 2
var fraction := 0.0
var center := Vector3.ZERO
var yaw := 0.0
var pitch := 0.0
var radius := 0.0
var view := 0
var tracking = preload("res://ui/tracking.gd").new()
var ui_time := 0.0
var config: Dictionary

func _ready():
	var path = "res://config/district.json"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--map="):
			path = arg.trim_prefix("--map=")
	config = preload("res://config/settings.gd").read(path)
	if config.is_empty():
		set_process(false)
		set_physics_process(false)
		get_tree().quit(2)
		return
	Engine.physics_ticks_per_second = int(config.vehicle_hz)
	Engine.max_fps = 90
	var sky = WorldEnvironment.new()
	var env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("c2dfef")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("dbe7ff")
	env.ambient_light_energy = 0.42
	env.fog_enabled = true
	env.fog_light_color = Color("cbdde2")
	env.fog_density = 0.00058
	sky.environment = env
	add_child(sky)
	var sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-49,-36,0)
	sun.light_color = Color("ffe4be")
	sun.light_energy = 0.47
	sun.shadow_enabled = true
	if OS.has_feature("web"):
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.directional_shadow_split_1 = 0.35
	sun.directional_shadow_max_distance = 195
	sun.shadow_bias = 0.045
	add_child(sun)
	add_child(atmosphere)
	atmosphere.setup(env,sun)
	camera.fov = 50
	camera.far = 900
	add_child(camera)
	add_child(hud)
	reset()
	add_child(panel)
	panel.setup(self)
	add_child(monitors)
	monitors.setup(self)
	preset(0)

func reset():
	var resume_detection = not network or network.streaming
	if sim:
		sim.free()
	sim = Simulation.new()
	add_child(sim)
	sim.setup(config)
	network = preload("res://sensors/network.gd").new()
	sim.add_child(network)
	network.setup(sim)
	network.streaming = network.streaming and resume_detection
	monitors.reset()
	sim.scenarios.started.connect(panel.show_event)
	panel.index = 0
	fraction = 0.0

func preset(i: int):
	view = i
	for cam in network.cameras:
		cam.debug_mesh.visible = false
	center = [Vector3.ZERO,Vector3.ZERO,sim.roads.world(sim.roads.circle),Vector3(0,1.4,0)][i]
	yaw = [0.44,0.42,0.12,0.145][i]
	pitch = [0.66,1.06,0.89,0.055][i]
	radius = [78.0,sim.roads.spacing*4.15,68.0,31.0][i]
	orient()

func follow(mode: int, cycle := false):
	if mode not in [0,1,2]:
		return
	if cycle or view != -3 or not is_instance_valid(tracking.target):
		tracking.choose(sim.fleet,cycle)
	tracking.mode = mode
	tracking.angle = 0
	tracking.zoom = 1
	view = -3
	tracking.update(self,0)
	ui_time = 0

func view_title() -> String:
	match view:
		-3: return tracking.title()
		-2: return "Coverage  ·  V to hide"
		-1: return "Incident view"
		_: return VIEWS[view]

func orient():
	camera.position = center+Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))*radius
	camera.look_at(center)

func _physics_process(_delta):
	if paused:
		return
	sim.scenarios.wait_for_dispatch = network.monitor and not network.browser_ai and network.streaming and not network.abstract_mode
	panel.advance_tour()
	fraction += SPEEDS[speed]
	while fraction >= 1:
		sim.step()
		fraction -= 1

var stream_time := 0.0
var stream_folder := OS.get_environment("NAGAR_FEEDS")

func publish_view(dt):
	if stream_folder.is_empty() or DisplayServer.get_name() == "headless":
		return
	stream_time -= dt
	if stream_time > 0:
		return
	stream_time = 0.1
	var image = get_viewport().get_texture().get_image()
	if image == null or image.is_empty():
		return
	var target = stream_folder.path_join("simulation.jpg")
	if image.save_jpg(target + ".tmp", 0.8) == OK:
		DirAccess.rename_absolute(target + ".tmp", target)

func _process(dt):
	publish_view(dt)
	var move = Vector3(Input.get_axis("ui_left","ui_right"),0,Input.get_axis("ui_up","ui_down"))
	move += Vector3(int(Input.is_key_pressed(KEY_D))-int(Input.is_key_pressed(KEY_A)),0,int(Input.is_key_pressed(KEY_S))-int(Input.is_key_pressed(KEY_W)))
	if view == -3:
		tracking.update(self,dt)
	elif move.length_squared() > 0:
		center += move.rotated(Vector3.UP,yaw)*dt*radius*0.48
		orient()
	atmosphere.update(sim.scenarios,center)
	if OS.has_feature("web"):
		if network.streaming:
			network.stream(dt,monitors.selected if monitors.enlarged and monitors.board.visible else -1,monitors.board.visible)
		elif monitors.board.visible:
			network.update(monitors.selected if monitors.enlarged else -1)
	else:
		network.update()
	monitors.update(dt)
	ui_time -= dt
	if ui_time <= 0:
		hud.update(sim,paused,SPEEDS[speed],view_title())
		panel.refresh()
		ui_time = 0.2

func _unhandled_input(event):
	if event is InputEventKey and event.pressed and not event.echo:
		monitors.key(event.keycode)
		match event.keycode:
			KEY_1,KEY_2,KEY_3,KEY_4: preset(event.keycode-KEY_1)
			KEY_5,KEY_6,KEY_7: follow(event.keycode-KEY_5)
			KEY_F: follow(tracking.mode,true)
			KEY_SPACE: paused = not paused
			KEY_N:
				paused = true
				sim.step()
			KEY_R: panel.reset_run()
			KEY_P: panel.card.visible = not panel.card.visible
			KEY_H: hud.visible = not hud.visible
			KEY_MINUS,KEY_KP_SUBTRACT: speed = maxi(0,speed-1)
			KEY_EQUAL,KEY_PLUS,KEY_KP_ADD: speed = mini(SPEEDS.size()-1,speed+1)
		ui_time = 0
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		if view == -3:
			tracking.angle += event.relative.x*0.006
			return
		yaw -= event.relative.x*0.006
		pitch = clampf(pitch+event.relative.y*0.006,0.05,1.55)
		orient()
	if event is InputEventMouseButton and event.pressed:
		if view == -3:
			if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
				tracking.zoom = clampf(tracking.zoom*(0.88 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.14),0.72,2.6)
			return
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			radius = maxf(6,radius*0.88)
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			radius = minf(490,radius/0.88)
		orient()
