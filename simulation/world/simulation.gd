extends Node3D

# Private evaluator hook. Sensor observations must come from separate viewports.
signal stepped(tick: int, seconds: float)
const Roads = preload("res://world/roads.gd")
const Signals = preload("res://traffic/signals.gd")
const Fleet = preload("res://traffic/fleet.gd")
const Walkers = preload("res://traffic/walkers.gd")
const District = preload("res://world/district.gd")
const Models = preload("res://world/models.gd")
var scenarios = preload("res://scenarios/director.gd").new()
var roads: Roads
var signals: Signals
var fleet: Fleet
var walkers: Walkers
var district: District
var run_id = "%d-%d-%d" % [Time.get_unix_time_from_system(),(0 if OS.has_feature("web") else OS.get_process_id()),Time.get_ticks_usec()]
var tick := 0
var seconds := 0.0
var hz: int
var walk_interval: int

func setup(config: Dictionary, visual := true):
	hz = int(config.vehicle_hz)
	assert(hz > 0 and int(config.walk_hz) > 0 and hz%int(config.walk_hz) == 0)
	walk_interval = hz/int(config.walk_hz)
	roads = Roads.new(config)
	signals = Signals.new(roads,config.green_seconds)
	var models
	if visual:
		models = Models.new()
		add_child(models)
		district = District.new()
		add_child(district)
		district.build(roads,models,config)
		district.update_lights(signals)
	fleet = Fleet.new()
	add_child(fleet)
	fleet.setup(roads,signals,models,config)
	walkers = Walkers.new()
	add_child(walkers)
	walkers.setup(roads,signals,fleet,models,config)
	add_child(scenarios)
	scenarios.setup(self,config)

func step():
	tick += 1
	seconds = float(tick)/hz
	signals.advance(seconds)
	scenarios.step()
	fleet.tick(1.0/hz)
	if tick%walk_interval == 0:
		walkers.decide()
		if district:
			district.update_lights(signals)
	walkers.tick(1.0/hz)
	stepped.emit(tick,seconds)

func set_road_closed(a: Vector2i,b: Vector2i,closed: bool) -> bool:
	if not roads.set_closed(a,b,closed):
		return false
	for v in fleet.cars:
		if v.elevated or v.service:
			continue
		var i = v.index + (1 if v.turn else 0)
		if i >= v.route.size()-1:
			continue
		if not v.blocked and (not closed or not (a in v.route.slice(i) and b in v.route.slice(i))):
			continue
		var path = roads.detour(v.route[i-1],v.route[i],v.route.back())
		v.blocked = path.is_empty()
		if not v.blocked:
			v.route = v.route.slice(0,i)+path
	return true

func set_signal_failure(k: Vector2i,failed: bool) -> bool:
	if not roads.nodes.has(k) or k == roads.circle:
		return false
	signals.failed[k] = failed
	return true
