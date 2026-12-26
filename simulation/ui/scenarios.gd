extends Node

const Director = preload("res://scenarios/director.gd")
var host
var card: Panel
var kind: OptionButton
var site: OptionButton
var severity: OptionButton
var delay: OptionButton
var weather: OptionButton
var hour: OptionButton
var wind: OptionButton
var active: Label
var summary: Label
var message: Label
var play: Button
var focus: Button
var index := 0
var tour: Button
var next_scenario := -1

func button(title: String, x: int, y: int, w: int, action: Callable, primary := false) -> Button:
	var b = Button.new()
	b.text = title
	b.position = Vector2(x,y)
	b.size = Vector2(w,39)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(action)
	style(b,primary)
	card.add_child(b)
	return b

func style(b: Button, primary := false):
	for state in ["normal","hover","pressed","disabled","focus"]:
		var bg = StyleBoxFlat.new()
		bg.set_corner_radius_all(6)
		bg.bg_color = Color("73e7ce") if primary else Color("293b4a")
		if state == "hover":
			bg.bg_color = bg.bg_color.lightened(0.12)
		if state == "pressed" or state == "disabled":
			bg.bg_color = bg.bg_color.darkened(0.2)
		bg.content_margin_left = 10
		b.add_theme_stylebox_override(state,bg)
		b.add_theme_color_override("font_"+state+"_color",Color("102432") if primary else Color("ebf1f3"))
	b.add_theme_color_override("font_color",Color("102432") if primary else Color("ebf1f3"))
	b.add_theme_font_size_override("font_size",15)

func options(values: Array, y: int, x := 18, width := 266) -> OptionButton:
	var b = OptionButton.new()
	for value in values:
		b.add_item(value)
	b.fit_to_longest_item = false
	b.position = Vector2(x,y)
	b.size = Vector2(width,37)
	b.focus_mode = Control.FOCUS_NONE
	style(b)
	card.add_child(b)
	return b

func setup(main):
	host = main
	card = main.hud.panel(Vector2(28,128),Vector2(303,675))
	main.hud.label(card,Vector2(18,15),"SCENARIOS     /     P  to hide",15,"75ead3")
	kind = options(Director.TYPES+["Random"],49)
	site = options(Director.SITES,94)
	severity = options(["Low","Medium","High"],139,18,129)
	severity.select(1)
	delay = options(["Now","In 5 s","In 15 s","In 30 s"],139,155,129)
	button("Trigger incident",18,185,266,trigger,true)
	main.hud.label(card,Vector2(18,245),"ENVIRONMENT",14,"75ead3")
	weather = options(Director.WEATHER,274,18,139)
	hour = options(["Noon","Sunset","Night","Dawn","Cycle"],274,165,119)
	wind = options(["Wind east","Wind west","Still air"],319,18,139)
	button("Apply",165,319,119,apply_weather)
	summary = main.hud.label(card,Vector2(18,368),"",14)
	active = main.hud.label(card,Vector2(18,415),"",14,"75ead3")
	message = main.hud.label(card,Vector2(18,443),"",15)
	focus = button("View next",18,525,129,focus_next)
	play = button("Replay",155,525,129,replay)
	button("Reset run",18,572,266,reset_run)
	tour = button("Run all scenarios",18,619,266,toggle_tour)
	tour.tooltip_text = "Run every scenario in sequence at the selected severity, rotating through the district."
	refresh()

func toggle_tour():
	if next_scenario >= 0:
		next_scenario = -1
	else:
		next_scenario = 0
		host.paused = false
	refresh()

func advance_tour():
	var d = host.sim.scenarios
	if next_scenario < 0 or host.paused or d.active or d.pending:
		return
	if next_scenario == Director.TYPES.size():
		next_scenario = -1
		return
	kind.select(next_scenario)
	d.schedule(kind.text,(site.selected+next_scenario)%Director.SITES.size(),severity.selected+1)
	next_scenario += 1

func trigger():
	var d = host.sim.scenarios
	d.schedule(kind.text,site.selected,severity.selected+1,[0,5,15,30][delay.selected])
	refresh()

func apply_weather():
	var d = host.sim.scenarios
	d.climate(weather.text,[12,18,0,6,d.hour][hour.selected],hour.selected == 4,[1.0,-1.0,0.0][wind.selected])
	refresh()

func reset_run():
	next_scenario = -1
	host.reset()
	host.preset(0)
	weather.select(0)
	hour.select(0)
	wind.select(0)
	refresh()

func replay():
	next_scenario = -1
	var commands = host.sim.scenarios.history.duplicate(true)
	host.reset()
	host.preset(0)
	host.sim.scenarios.replay(commands)
	host.paused = false
	refresh()

func focus_next():
	var events = host.sim.scenarios.active
	if events:
		index = (index+1)%events.size()
		show_event(events[index])

func show_event(e: Dictionary):
	index = host.sim.scenarios.active.find(e)
	host.center = e.pos+Vector3.UP*1.2
	host.radius = 45.0
	host.pitch = 0.64
	host.yaw = -1.15 if e.pos.z <= e.mid.z else PI-1.15
	host.view = -1
	host.orient()
	refresh()

func refresh():
	var d = host.sim.scenarios
	tour.text = "Run all scenarios" if next_scenario < 0 else "Stop sequence    %d / %d" % [next_scenario,Director.TYPES.size()]
	summary.text = "%s    %02d:%02d    %s" % [d.weather,int(d.hour),int(d.hour*60)%60,"Cycling" if d.cycle else ""]
	active.text = "%d ACTIVE     %d QUEUED" % [d.active.size(),d.pending.size()]
	play.disabled = d.history.is_empty()
	focus.disabled = d.active.is_empty()
	if d.active.is_empty():
		message.text = "No active incidents"
		if host.paused and d.pending:
			message.text = "Press Space to resume"
		return
	index = clampi(index,0,d.active.size()-1)
	var e = d.active[index]
	var state = ""
	if e.response:
		state = e.response+(" on scene" if e.arrived else " en route")
		if e.age < e.departure:
			state = e.response+" awaiting dispatch"
	message.text = "#%d  %s  ·  %ds\n%s\n%s" % [e.id,e.kind,ceili(e.duration-e.age),Director.SITES[e.site],state]
