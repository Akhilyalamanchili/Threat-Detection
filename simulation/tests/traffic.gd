extends SceneTree

const Simulation = preload("res://world/simulation.gd")
var failed := false

func check(ok: bool, message: String):
	if not ok:
		push_error(message)
		failed = true

func _initialize():
	run.call_deferred()

func run():
	var cfg = JSON.parse_string(FileAccess.get_file_as_string("res://config/district.json"))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			cfg.seed = int(arg.trim_prefix("--seed="))
	print("Traffic seed ",int(cfg.seed))
	var sim = Simulation.new()
	root.add_child(sim)
	sim.setup(cfg,false)
	var fleet = sim.fleet
	var roads = sim.roads
	var lights = sim.signals
	check(fleet.cars.size() == cfg.vehicles,"initial population")
	for a in roads.gates.size():
		for b in roads.gates.size():
			if a != b:
				check(roads.route(a,b).size() >= 3,"disconnected gate")
	var started = Time.get_ticks_usec()
	var overlap = 0
	var lane_changes = {}
	var violations = 0
	var conflicts = 0
	var peak = 0
	for t in 120*sim.hz:
		var before = fleet.reserved.duplicate(true)
		sim.step()
		for k in fleet.reserved:
			for v in fleet.reserved[k]:
				if v not in before.get(k,[]) and lights.light(k,v.direction.x != 0) != lights.GREEN:
					violations += 1
		if t%15 == 0:
			peak = maxi(peak,fleet.metrics().stopped)
			for p in sim.walkers.people:
				if p.crossing and p.moving and fleet.reserved.has(p.junction):
					conflicts += 1
			for i in fleet.cars.size():
				var v = fleet.cars[i]
				if v.changed:
					lane_changes[v.uid] = true
				for j in i:
					var other = fleet.cars[j]
					if touching(v,other):
						if overlap < 3:
							print("overlap ",sim.seconds," ",v.uid," ",other.uid," ",v.position," ",other.position)
						overlap += 1
		if t%sim.hz == 0:
			await process_frame
	print("120 simulated seconds in %.2fs, %d trips, %d crossings, %d lane changes, peak stopped %d, overlaps %d, conflicts %d" % [(Time.get_ticks_usec()-started)/1e6,fleet.finished,sim.walkers.crossings,lane_changes.size(),peak,overlap,conflicts])
	check(violations == 0,"red-light violations")
	check(conflicts == 0,"pedestrian conflict")
	check(overlap == 0,"vehicle overlap")
	check(fleet.finished > 30 and sim.walkers.crossings > 0 and lane_changes.size() > 0 and peak > 0,"traffic dynamics")
	quit(1 if failed else 0)

# Separating axis test for yawed vehicle footprints, including mid-turn.
func touching(a,b) -> bool:
	var delta = a.position-b.position
	if delta.length_squared() > 125 or absf(delta.y) > 4:
		return false
	for axis in [a.basis.x,a.basis.z,b.basis.x,b.basis.z]:
		var r = absf(axis.dot(a.basis.x))*a.length+absf(axis.dot(a.basis.z))*a.width
		r += absf(axis.dot(b.basis.x))*b.length+absf(axis.dot(b.basis.z))*b.width
		if absf(delta.dot(axis))*2 >= r:
			return false
	return true
