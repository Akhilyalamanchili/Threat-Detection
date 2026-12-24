extends Node3D

var env: Environment
var sun: DirectionalLight3D
var rain = MultiMeshInstance3D.new()
var drops = PackedVector3Array()
var wet = MeshInstance3D.new()
var weather_time := -1.0

func setup(environment: Environment, source: DirectionalLight3D):
	env = environment
	sun = source
	var mesh = MultiMesh.new()
	mesh.transform_format = MultiMesh.TRANSFORM_3D
	mesh.mesh = BoxMesh.new()
	mesh.instance_count = 1800
	rain.layers = 1 << 19
	rain.multimesh = mesh
	var rain_mat = StandardMaterial3D.new()
	rain_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rain_mat.albedo_color = Color("c4e4ff88")
	rain.material_override = rain_mat
	rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rng = RandomNumberGenerator.new()
	rng.seed = 372
	for i in mesh.instance_count:
		drops.append(Vector3(rng.randf_range(-80,80),rng.randf_range(0,80),rng.randf_range(-80,80)))
	add_child(rain)
	wet.mesh = BoxMesh.new()
	wet.scale = Vector3(510,0.004,510)
	wet.position.y = 0.012
	var water = StandardMaterial3D.new()
	water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water.albedo_color = Color("20496766")
	water.roughness = 0.14
	wet.material_override = water
	wet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(wet)
	wet.visible = false
	rain.visible = false

func update(director, focus: Vector3):
	var t = director.sim.seconds
	var hour = director.hour
	var weather = director.weather
	var day = clampf(0.5+sin((hour-6)*PI/12)*2.4,0,1)
	var dusk = 4*day*(1-day)
	var storm = weather == "Thunderstorm"
	var flash = 1.0 if storm and fposmod(t,7.0) < 0.14 else 0.0
	var clear = weather == "Clear"
	var sky = Color("172947").lerp(Color("c2dfef") if clear else Color("8497aa"),day)
	env.background_color = sky.lerp(Color("ff9669"),dusk*0.66).lightened(flash*0.7)
	env.ambient_light_energy = 0.11+0.31*day+flash
	env.fog_light_color = env.background_color
	env.fog_density = {"Clear":0.00058,"Rain":0.004,"Fog":0.021,"Thunderstorm":0.008}[weather]
	sun.light_color = Color("ffe4be").lerp(Color("ff935e"),dusk)
	sun.light_energy = day*(0.47 if clear else 0.14)+flash
	sun.rotation_degrees = Vector3(-maxf(5,49*sin((hour-6)*PI/12)),-36+(hour-12)*13,0)
	rain.visible = storm or weather == "Rain"
	wet.visible = rain.visible
	rain.position = Vector3(focus.x,0,focus.z)
	if not rain.visible or t == weather_time:
		return
	weather_time = t
	var basis = Basis(Vector3.BACK,director.wind*0.08)*Basis.from_scale(Vector3(0.035,1.15,0.035))
	for i in drops.size():
		var p = drops[i]
		p.y = fposmod(p.y-t*24,80)
		p.x += (80-p.y)*director.wind*0.08
		rain.multimesh.set_instance_transform(i,Transform3D(basis,p))
