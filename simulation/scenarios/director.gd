extends Node

# The privileged experiment clock owns commands and labels. No sensor reads this node.
signal started(event: Dictionary)
signal recorded(record: Dictionary)
const Scene = preload("res://scenarios/incident.gd")
const SITES = ["Central east","Central west","North east","North west","South east","South west"]
const ORIGINS = [Vector2i.ZERO,Vector2i.LEFT,Vector2i.UP,Vector2i(-1,-1),Vector2i.DOWN,Vector2i(-1,1)]
const TYPES = ["Vehicle fire","Building fire","Collision","Pileup","Pedestrian collision",
	"Speeding","Sudden braking","Wrong way","Stalled car","Illegal parking",
	"Road closure","Congestion","Flood","Signal failure","Crowd","Panic",
	"Restricted entry","Unattended bag","Erratic walking","Bus queue","Steam",
	"Sensor outage","Network outage"]
const WEATHER = ["Clear","Rain","Fog","Thunderstorm"]
const FIRES = ["Vehicle fire","Building fire"]
const CRASHES = ["Collision","Pileup","Pedestrian collision"]
const WALKING = ["Crowd","Panic","Restricted entry","Unattended bag","Erratic walking","Bus queue"]
const BENIGN = ["Bus queue","Steam"]
const FAULTS = ["Sensor outage","Network outage"]
const CLOSE = ["Road closure","Pileup","Flood"]
var sim
var cfg: Dictionary
var active: Array[Dictionary] = []
var pending: Array = []
var history: Array = []
var weather := "Clear"
var hour := 12.0
var cycle := false
var wind := 1.0
var serial := 0
var wait_for_dispatch := false
var dispatched := {}
var demand_boost := 0
var log_file: FileAccess
var logging := true
var rng = RandomNumberGenerator.new()

func setup(world, config: Dictionary):
	sim = world
	cfg = config
	rng.seed = int(cfg.seed)+3

func schedule(kind: String, site: int, severity: int, delay_s := 0.0):
	if kind == "Random":
		kind = TYPES[rng.randi_range(0,TYPES.size()-1)]
	if not kind in TYPES or site < 0 or site >= SITES.size() or severity < 1 or severity > 3:
		return
	submit({"kind":kind,"site":site,"severity":severity},delay_s)

func climate(condition: String, time_of_day: float, automatic: bool, breeze: float):
	if condition in WEATHER:
		submit({"weather":condition,"hour":fposmod(time_of_day,24),"cycle":automatic,"wind":breeze},0)

func submit(command: Dictionary, delay_s: float):
	command.tick = sim.tick+1+roundi(maxf(0,delay_s)*sim.hz)
	history.append(command)
	pending.append(command)

func replay(commands: Array):
	history = commands.duplicate(true)
	pending = history.duplicate(true)

func step():
	if cycle:
		hour = fposmod(hour+0.1/sim.hz,24)
	for cmd in pending.duplicate():
		if cmd.tick > sim.tick:
			continue
		pending.erase(cmd)
		if cmd.has("weather"):
			weather = cmd.weather
			hour = cmd.hour
			cycle = cmd.cycle
			wind = cmd.wind
			write({"phase":"environment","command":cmd})
		else:
			begin(cmd)
	for e in active.duplicate():
		e.age = float(sim.tick-e.tick)/sim.hz
		if e.age >= e.duration:
			finish(e)
			continue
		e.unit_x = lerpf(-31,-5,clampf((e.age-e.departure)/(e.arrival-e.departure),0,1))
		if e.response != "" and not e.arrived and e.age >= e.arrival:
			e.arrived = true
			report(e,"arrived")
		if e.kind in CRASHES and e.age >= 1.0 and not e.impact:
			e.impact = true
			report(e,"impact")
		if e.kind in FIRES:
			var old = e.spread
			var rain = 0.65 if weather in ["Rain","Thunderstorm"] else 1.0
			e.heat = clampf(e.heat+(rain*(0.18+0.04*absf(wind))*e.severity if not e.arrived else -0.38)/sim.hz,0.0,5)
			e.spread = ceili(e.heat)
			if e.spread != old:
				report(e,"spread" if e.spread > old else "suppression")
		if e.visual:
			e.visual.animate(e,wind)
	update_effects()

func dispatch(order):
	if dispatched.has(order.id):
		return
	var point = Vector2(order.location_xz[0], order.location_xz[1])
	var closest = null
	var distance := 12.0
	for e in active:
		if e.response != order.unit or e.age >= e.departure or order.seconds < float(e.tick)/sim.hz:
			continue
		var gap = Vector2(e.pos.x,e.pos.z).distance_to(point)
		if gap < distance:
			closest = e
			distance = gap
	if closest:
		dispatched[order.id] = true
		closest.arrival -= closest.departure - closest.age
		closest.departure = closest.age
		report(closest,"dispatched")

func begin(cmd: Dictionary):
	serial += 1
	var kind = cmd.kind
	var k = ORIGINS[cmd.site]
	var mid = sim.roads.world(k)+Vector3.RIGHT*sim.roads.spacing/2
	var pos = mid+Vector3(0,0,-5.4)
	if kind == "Illegal parking":
		pos.z = mid.z-7.8 # Straddles the no-parking curb instead of the travel lane.
	if kind in WALKING:
		pos.z = mid.z-9.6
	if kind in ["Building fire","Steam"]:
		var park = Vector2i(cfg.park[0],cfg.park[1])
		pos.z = mid.z+(13.1 if park == k+Vector2i.UP else -13.1)
		pos.y = 4
		pos.x += 5
	if kind in ["Signal failure","Congestion"] or kind in FAULTS:
		if k == sim.roads.circle:
			k += Vector2i.RIGHT
		pos = sim.roads.world(k)
	if kind in ["Road closure","Flood"]:
		pos = mid
	var response = ""
	if kind in FIRES:
		response = "Fire engine"
	elif kind in CRASHES or kind == "Panic":
		response = "Ambulance"
	elif kind not in BENIGN and kind not in FAULTS:
		response = "Police"
	# The ordinary response timer takes over if no matching camera order arrives.
	var departure = 7.0 if wait_for_dispatch else 1.0
	var e = {"id":serial,"kind":kind,"site":cmd.site,"severity":cmd.severity,"tick":sim.tick,
		"origin":k,"pos":pos,"mid":mid,"age":0.0,"duration":12+6*cmd.severity,
		"response":response,"departure":departure,"arrival":departure+7.0-cmd.severity,"arrived":false,"impact":false,
		"heat":0.55,"spread":1 if kind in FIRES else 0,"visual":null,"closed":false,"actors":[]}
	if kind in ["Wrong way","Speeding"]:
		e.duration = 2.8
		e.response = ""
	if kind in CLOSE:
		e.closed = sim.set_road_closed(k,k+Vector2i.RIGHT,true)
	if kind == "Signal failure":
		sim.set_signal_failure(k,true)
	if sim.fleet.models:
		e.visual = Scene.new()
		add_child(e.visual)
		e.visual.build(e,sim.fleet.models)
	else:
		e.actors = Scene.actor_ids(e)
	active.append(e)
	report(e,"started")
	started.emit(e)

func finish(e: Dictionary):
	active.erase(e)
	if e.closed and not active.any(func(a): return a.closed and a.origin == e.origin):
		sim.set_road_closed(e.origin,e.origin+Vector2i.RIGHT,false)
	if e.kind == "Signal failure" and not active.any(func(a): return a.kind == e.kind and a.origin == e.origin):
		sim.set_signal_failure(e.origin,false)
	if e.visual:
		e.visual.queue_free()
	report(e,"ended")

func available(kind: String, site: int) -> bool:
	return not active.any(func(e): return e.kind == kind and e.site == site)

func update_effects():
	var fleet = sim.fleet
	fleet.speed_factor = [1.0,0.76,0.64,0.55][WEATHER.find(weather)]
	fleet.dark = hour < 7 or hour >= 18 or weather != "Clear"
	if hour < 6 or hour >= 19:
		fleet.speed_factor *= 0.85
	fleet.zones.clear()
	sim.walkers.hazards.clear()
	fleet.target -= demand_boost
	demand_boost = 0
	for e in active:
		if e.kind in FIRES or e.kind == "Panic":
			sim.walkers.hazards.append(e.pos)
		if e.kind == "Congestion":
			demand_boost = mini(250-fleet.target,demand_boost+15*e.severity)
		if e.kind in FAULTS or e.kind in BENIGN:
			continue
		var stop = e.kind in CLOSE or e.kind in CRASHES or e.kind in ["Vehicle fire","Illegal parking","Stalled car","Wrong way","Sudden braking"]
		var limit = 1.8 if e.kind == "Congestion" else 5.0
		e.unit_x = lerpf(-31,-5,clampf((e.age-e.departure)/(e.arrival-e.departure),0,1))
		if e.response != "" and not e.arrived:
			limit = 2.5
		fleet.zones.append({"center":e.pos,"radius":22+5*e.severity,"limit":limit,
			"stop":stop,"full":e.kind in CLOSE,"yielding":e.response != "","mid":e.mid,
			"unit_x":e.mid.x+e.unit_x})
	fleet.target += demand_boost

func _exit_tree():
	if log_file:
		for e in active:
			report(e,"interrupted")
		log_file.close()

func report(e: Dictionary, phase: String):
	write({"phase":phase,"id":e.id,"type":e.kind,"site":e.site,"severity":e.severity,
		"start_tick":e.tick,"end_tick":sim.tick if phase in ["ended","interrupted"] else null,"position_m":[e.pos.x,e.pos.y,e.pos.z],"actors":e.actors,
		"benign":e.kind in BENIGN,"response":e.response,"response_s":e.arrival if e.arrived else null,
		"spread":e.spread,"road_closed":e.closed,"outcome":"cleared" if phase == "ended" else ("interrupted" if phase == "interrupted" else "active")})

func write(record: Dictionary):
	record.tick = sim.tick
	record.seconds = sim.seconds
	recorded.emit(record)
	if not logging:
		return
	if not log_file:
		var path = "user://events-%s.jsonl" % sim.run_id
		log_file = FileAccess.open(path,FileAccess.WRITE)
		if not log_file:
			push_error("Cannot open "+path)
			return
		log_file.store_line(JSON.stringify({"schema":1,"run_id":sim.run_id,"map":cfg}))
		print("Evaluator log ",ProjectSettings.globalize_path(path))
	log_file.store_line(JSON.stringify(record))
	log_file.flush()
