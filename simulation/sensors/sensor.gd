extends Node3D

signal observation(packet: Dictionary)
const OPTICS = preload("res://sensors/optics.gdshader")
const DEBUG_LAYER = 1 << 19
var spec: Dictionary
var config: Dictionary
var sensor_id: String
var lens = Camera3D.new()
var viewport = SubViewport.new()
var shader = ShaderMaterial.new()
var filter = ColorRect.new()
var effects := false
var pivot = Node3D.new()
var home: Vector3
var zoom := 1.0
var pan := 0.0
var tilt := 0.0
var sequence := 0
var next_tick := 0.0
var pending: Array = []
var buffer: Array = []
var delivered: Array = []
var output: Dictionary = {}
var capture: Dictionary = {}
var status := "Starting"
var rng = RandomNumberGenerator.new()
var manual_freeze := false
var online := true
var powered := true
var blurred := false
var preview_only := false
var debug_mesh = MeshInstance3D.new()

func setup(index: int, cfg: Dictionary, sim):
	config = cfg
	spec = cfg.mounts[index]
	sensor_id = "C%02d" % (index+1)
	rng.seed = int(sim.scenarios.cfg.seed)+100+index
	var origin = Vector3(spec.anchor[0],0,spec.anchor[1])*sim.roads.spacing
	position = origin+Vector3(spec.offset[0],spec.offset[1],spec.offset[2])
	add_child(pivot)
	pivot.look_at(origin+Vector3(spec.aim[0],spec.aim[1],spec.aim[2]))
	home = pivot.rotation
	viewport.size = Vector2i(cfg.resolution[0],cfg.resolution[1])
	viewport.msaa_3d = {1:Viewport.MSAA_DISABLED,2:Viewport.MSAA_2X,4:Viewport.MSAA_4X}[int(cfg.msaa)]
	effects = cfg.sensor_effects
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	viewport.world_3d = get_world_3d()
	add_child(viewport)
	viewport.add_child(lens)
	lens.keep_aspect = Camera3D.KEEP_WIDTH
	lens.near = cfg.near_m
	lens.far = cfg.far_m
	lens.cull_mask = 1
	lens.current = true
	filter.size = viewport.size
	shader.shader = OPTICS
	shader.set_shader_parameter("profile",{"Low light":1,"Thermal proxy":2}.get(spec.type,0))
	shader.set_shader_parameter("noise_strength",cfg.noise)
	filter.material = shader
	viewport.add_child(filter)
	build_mount(sim.fleet.models)
	add_child(debug_mesh)
	debug_mesh.layers = DEBUG_LAYER
	debug_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	debug_mesh.visible = false
	adjust(0,0,1)
	next_tick = index*float(sim.hz)/(spec.fps*cfg.mounts.size())

func build_mount(m):
	var height = position.y
	m.part(Vector3(0,-height/2,0.58),Vector3(0.17,height,0.17),"394657","tube")
	m.part(Vector3(0,0,0.31),Vector3(0.15,0.15,0.76),"444f57")
	m.part(Vector3(0,-height+0.35,0.58),Vector3(0.45,0.7,0.45),"424d54","tube")
	m.flush(self)
	if spec.type in ["PTZ","Panorama"]:
		m.part(Vector3(0,0.24,0),Vector3(0.8,0.35,0.8),"eef1e6","tube")
		m.part(Vector3.ZERO,Vector3(0.73,0.68,0.73),"192735","ball")
	else:
		m.part(Vector3.ZERO,Vector3(0.57,0.51,0.94),"e4e9ed")
		m.part(Vector3(0,0.26,-0.09),Vector3(0.64,0.07,1.19),"bfcbd2")
	m.part(Vector3(0,0,-0.46),Vector3(0.36,0.36,0.21),"192731","ball")
	m.part(Vector3(0,0,-0.55),Vector3(0.23,0.23,0.1),"3c7186","ball")
	m.flush(pivot)

func adjust(delta_pan: float,delta_tilt: float,ratio: float):
	if spec.type == "PTZ":
		pan = clampf(pan+delta_pan,-config.pan_limit,config.pan_limit)
		tilt = clampf(rad_to_deg(home.x)+tilt+delta_tilt,config.tilt_limits[0],config.tilt_limits[1])-rad_to_deg(home.x)
		zoom = clampf(zoom*ratio,1,config.max_zoom)
	pivot.rotation = home+Vector3(deg_to_rad(tilt),deg_to_rad(pan),0)
	lens.global_transform = pivot.global_transform.translated_local(Vector3(0,0,-0.68))
	lens.fov = rad_to_deg(2*atan(tan(deg_to_rad(spec.hfov)*0.5)/zoom))
	blurred = delta_pan != 0 or delta_tilt != 0
	draw_frustum()

func draw_frustum():
	var lines = ImmediateMesh.new()
	var material = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color("10e7d5")
	var corners = []
	for uv in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN]:
		corners.append(to_local(lens.project_position(uv*Vector2(viewport.size),spec.range)))
	lines.surface_begin(Mesh.PRIMITIVE_LINES,material)
	for i in 4:
		lines.surface_add_vertex(to_local(lens.global_position))
		lines.surface_add_vertex(corners[i])
		lines.surface_add_vertex(corners[i])
		lines.surface_add_vertex(corners[(i+1)%4])
	lines.surface_end()
	debug_mesh.mesh = lines

func sees(body: Node3D, point: Vector3) -> bool:
	if lens.global_position.distance_to(point) > spec.range or not lens.is_position_in_frustum(point):
		return false
	var query = PhysicsRayQueryParameters3D.create(lens.global_position,point,7)
	var hit = get_world_3d().direct_space_state.intersect_ray(query)
	return not hit.is_empty() and hit.collider == body

func abstract_frame(candidates: Array, visibility: float) -> Array:
	var detections = []
	for actor in candidates:
		if not actor.is_visible_in_tree() or actor.is_queued_for_deletion():
			continue
		var point = actor.global_position+Vector3.UP*0.84
		if not sees(actor,point):
			continue
		var distance = lens.global_position.distance_to(point)
		if rng.randf() > visibility*(1-0.35*distance/spec.range):
			continue
		var pixel = lens.unproject_position(point)
		pixel += Vector2(rng.randfn(),rng.randfn())*config.abstract_error_px
		if Rect2(Vector2.ZERO,Vector2(viewport.size)).has_point(pixel):
			detections.append({"class":"person" if actor.collision_layer == 4 else "vehicle","pixel":pixel})
	return detections

func set_preview_size(thumbnail: bool):
	if thumbnail == preview_only:
		return
	preview_only = thumbnail
	capture = {}
	var size = Vector2i(640,360) if thumbnail else Vector2i(config.resolution[0],config.resolution[1])
	viewport.size = size
	filter.size = size
	pending.clear()
	buffer.clear()
	delivered.clear()
	output = {}
	next_tick = 0

func sample(sim, abstract_mode: bool):
	if not powered or (OS.has_feature("web") and not online) or manual_freeze or not capture.is_empty() or sim.tick < next_tick:
		return
	var period = float(sim.hz)/spec.fps
	next_tick += (floor((sim.tick-next_tick)/period)+1)*period
	if rng.randf() > spec.reliability:
		return
	var d = sim.scenarios
	var wet = d.weather in ["Rain","Thunderstorm"]
	var dark = clampf(1.0-sin((d.hour-6)*PI/12)*3.0,0,1)
	sequence += 1
	capture = {"run_id":sim.run_id,"sensor":sensor_id,"sequence":sequence,"tick":sim.tick,"hfov":lens.fov,
		"pose":lens.global_transform,"resolution":viewport.size}
	if abstract_mode:
		var visibility = {"Clear":1.0,"Rain":0.8,"Fog":0.5,"Thunderstorm":0.6}[d.weather]
		if spec.type != "Low light":
			visibility *= 1-dark*0.4
		capture.detections = abstract_frame(sim.get_tree().get_nodes_in_group("sensor_candidates"),visibility)
		store_capture()
		return
	# Bypass the screen copy and synthetic sensor degradation for clean RGB.
	# Weather remains part of the scene in either mode.
	filter.visible = wet or effects
	capture.seconds = sim.seconds
	capture.profile = spec.type if effects else "RGB"
	shader.set_shader_parameter("effects",effects)
	shader.set_shader_parameter("stamp",sim.seconds)
	shader.set_shader_parameter("wet",1.0 if wet else 0.0)
	shader.set_shader_parameter("darkness",dark)
	shader.set_shader_parameter("smear",0.45 if blurred else 0.08)
	blurred = false
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	RenderingServer.frame_post_draw.connect(read_pixels,CONNECT_ONE_SHOT)

func read_pixels():
	if capture.is_empty():
		return
	if preview_only:
		capture.texture = viewport.get_texture()
	else:
		if OS.has_feature("web"):
			# Give WebGL time to finish rendering before copying pixels for the archive.
			var sequence_id = capture.sequence
			await get_tree().process_frame
			if capture.get("sequence") != sequence_id:
				return
			capture.texture = viewport.get_texture()
		capture.image = viewport.get_texture().get_image()
	store_capture()

func store_capture():
	buffer.append(capture)
	if buffer.size() > int(config.buffer_frames):
		buffer.pop_front()
	if online:
		pending.append(capture)
	capture = {}

func deliver(sim):
	var d = sim.scenarios
	powered = d.available("Sensor outage",spec.site)
	online = d.available("Network outage",spec.site)
	if not powered or not online or manual_freeze:
		pending.clear()
		delivered.clear()
		status = "Sensor offline" if not powered else ("Link down" if not online else "Frozen")
		return
	status = "Live" if output and (output.has("detections") or output.has("texture") or not delivered.is_empty()) else "Starting"
	while pending and (sim.tick-pending.front().tick)*1000 >= spec.latency_ms*sim.hz:
		output = pending.pop_front()
		status = "Live"
		if output.has("image"):
			delivered.append(output)
			if delivered.size() > int(config.buffer_frames):
				delivered.pop_front()
		observation.emit(output)
