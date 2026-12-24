extends SceneTree

const Director = preload("res://scenarios/director.gd")
var failed := false
var labels = []

func check(ok: bool, message: String):
	if not ok:
		push_error(message)
		failed = true

func _initialize():
	run.call_deferred()

func run():
	var host = load("res://main.tscn").instantiate()
	root.add_child(host)
	host.paused = true
	host.config.vehicles = 8
	host.config.pedestrians = 6
	host.reset()
	var sim = host.sim
	var d = sim.scenarios
	d.logging = false
	d.recorded.connect(func(row): labels.append(row))
	d.schedule("Vehicle fire",0,1)
	d.schedule("Road closure",1,1)
	d.schedule("Signal failure",2,1,1.0)
	d.climate("Rain",18,true,-1)
	sim.step()
	check(d.active.size() == 2 and d.pending.size() == 1,"Concurrent start and delay")
	check(not sim.roads.neighbors(Vector2i.ZERO).has(Vector2i.LEFT),"Diversion")
	check(sim.fleet.speed_factor < 1 and d.weather == "Rain","Weather effect")
	for i in sim.hz:
		sim.step()
	check(sim.signals.failed.get(Vector2i.UP,false),"Signal failure")
	for i in 18*sim.hz:
		sim.step()
	check(d.active.is_empty() and sim.fleet.zones.is_empty(),"Cleanup")
	check(sim.roads.neighbors(Vector2i.ZERO).has(Vector2i.LEFT) and not sim.signals.failed[Vector2i.UP],"Recovery")
	check(labels.any(func(r): return r.phase == "spread"),"Fire growth")
	check(labels.any(func(r): return r.phase == "arrived" and r.response == "Fire engine" and r.response_s == 7),"Dispatch")
	var expected = labels.duplicate(true)
	labels.clear()
	host.panel.replay()
	sim = host.sim
	d = sim.scenarios
	d.logging = false
	d.recorded.connect(func(row): labels.append(row))
	for i in 19*sim.hz+1:
		sim.step()
	check(labels == expected,"Replay label mismatch")
	for i in Director.TYPES.size():
		d.schedule(Director.TYPES[i],i%6,2)
	sim.step()
	check(d.active.size() == Director.TYPES.size(),"Catalog startup")
	check(not d.available("Sensor outage",Director.TYPES.find("Sensor outage")%6),"Fault hook")
	print("Scenario smoke test: ","FAIL" if failed else "PASS")
	quit(1 if failed else 0)
