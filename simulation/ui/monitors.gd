extends Node

var host
var board: Panel
var tiles = []
var markers = []
var large: TextureRect
var info: Label
var legend: Label
var selected := 0
var enlarged := false
var toggle: Button
var detail: Button
var mode: Button
var freeze: Button
var guides: Button

func action(parent, title: String, p: Vector2, w: float, callback: Callable) -> Button:
	var b = Button.new()
	b.text = title
	b.position = p
	b.size = Vector2(w,36)
	b.focus_mode = Control.FOCUS_NONE
	host.panel.style(b)
	b.pressed.connect(callback)
	parent.add_child(b)
	return b

func image_box(parent, p: Vector2, size: Vector2) -> TextureRect:
	var box = TextureRect.new()
	box.position = p
	box.size = size
	box.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(box)
	return box

func setup(main):
	host = main
	toggle = action(host.hud,"C    CCTV   /   %02d" % host.network.cameras.size(),Vector2(354,50),166,toggle_board)
	board = host.hud.panel(Vector2(348,128),Vector2(1064,676))
	board.mouse_filter = Control.MOUSE_FILTER_STOP
	board.visible = false
	for i in host.network.cameras.size():
		var cam = host.network.cameras[i]
		var pin = action(host.hud,cam.sensor_id,Vector2.ZERO,56,open_camera.bind(i))
		pin.tooltip_text = cam.spec.name+"  /  "+cam.spec.type
		pin.visible = false
		markers.append(pin)
		var x = 14+(i%3)*347
		var y = 11+floori(i/3.0)*218
		var tile = host.hud.panel(Vector2(x,y),Vector2(340,210))
		tile.reparent(board,false)
		tile.mouse_filter = Control.MOUSE_FILTER_STOP
		tile.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		tile.gui_input.connect(tile_click.bind(i))
		var img = image_box(tile,Vector2(2,2),Vector2(336,176))
		var title = host.hud.label(tile,Vector2(8,180),"",14)
		var status = host.hud.label(tile,Vector2(222,180),"",13,"75ead3")
		status.size.x = 109
		status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		tiles.append({"tile":tile,"img":img,"title":title,"status":status,"seq":-1})
	legend = host.hud.label(board,Vector2(724,459),"CAMERA NETWORK\n\nClick a feed to enlarge\nTab   Next camera     C   Close\nI J K L   Pan / tilt    [ ]   Zoom",15,"75ead3")
	large = image_box(board,Vector2(18,10),Vector2(1028,578))
	large.visible = false
	info = host.hud.label(board,Vector2(20,588),"",15,"75ead3")
	detail = action(board,"All feeds",Vector2(20,626),140,toggle_detail)
	freeze = action(board,"Freeze",Vector2(170,626),120,toggle_freeze)
	guides = action(board,"Coverage",Vector2(300,626),140,coverage)
	mode = action(board,"Abstract mode",Vector2(724,600),184,toggle_mode)
	display(false)

func reset():
	if not board:
		return
	for item in tiles:
		item.img.texture = null
		item.seq = -1
	large.texture = null
	if board:
		display(false)

func toggle_board():
	board.visible = not board.visible
	toggle.text = "C    Close CCTV" if board.visible else "C    CCTV   /   %02d" % host.network.cameras.size()
	if board.visible:
		refresh()

func tile_click(event: InputEvent, i: int):
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		selected = i
		display(true)

func open_camera(i: int):
	selected = i
	if not board.visible:
		toggle_board()
	display(true)

func toggle_detail():
	display(not enlarged)

func display(single: bool):
	enlarged = single
	for item in tiles:
		item.tile.visible = not single
	for element in [info,large,detail,freeze,guides]:
		element.visible = single
	legend.visible = not single
	mode.position.y = 626 if single else 600
	refresh()

func toggle_freeze():
	var cam = host.network.cameras[selected]
	cam.manual_freeze = not cam.manual_freeze
	refresh()

func toggle_mode():
	host.network.set_abstract(not host.network.abstract_mode)
	for item in tiles:
		item.img.texture = null
		item.seq = -1
	refresh()

func coverage():
	var cam = host.network.cameras[selected]
	for other in host.network.cameras:
		other.debug_mesh.visible = other == cam
	host.center = cam.position-cam.lens.global_basis.z*19
	host.center.y = 0
	host.pitch = 1.33
	host.radius = 117
	host.yaw = 0.0
	host.view = -2
	host.orient()
	toggle_board()

func key(code: int):
	if code == KEY_C:
		toggle_board()
	elif code == KEY_V:
		for cam in host.network.cameras:
			cam.debug_mesh.visible = false
	elif board.visible:
		match code:
			KEY_TAB:
				selected = (selected+1)%tiles.size()
				display(true)
			KEY_ESCAPE:
				if enlarged:
					display(false)
				else:
					toggle_board()

func update(dt: float):
	for i in markers.size():
		var pos = host.network.cameras[i].global_position
		var pin = markers[i]
		pin.visible = host.view == 1 and not board.visible and host.camera.is_position_in_frustum(pos)
		if pin.visible:
			pin.position = host.camera.unproject_position(pos)-pin.size/2
	if not board.visible:
		return
	if enlarged:
		var x = int(Input.is_key_pressed(KEY_J))-int(Input.is_key_pressed(KEY_L))
		var y = int(Input.is_key_pressed(KEY_I))-int(Input.is_key_pressed(KEY_K))
		var z = int(Input.is_key_pressed(KEY_BRACKETRIGHT))-int(Input.is_key_pressed(KEY_BRACKETLEFT))
		if x or y or z:
			host.network.cameras[selected].adjust(x*dt*35,y*dt*35,pow(2,z*dt))
	refresh()

func abstract_image(packet: Dictionary) -> Image:
	var result = Image.create(packet.resolution.x,packet.resolution.y,false,Image.FORMAT_RGB8)
	result.fill(Color("102131"))
	for d in packet.detections:
		var color = Color("ffbc63") if d["class"] == "vehicle" else Color("7bead5")
		result.fill_rect(Rect2i(Vector2i(d.pixel)-Vector2i(4,4),Vector2i(8,8)),color)
	return result

func refresh():
	var net = host.network
	mode.text = "Pixel mode" if net.abstract_mode else "Abstract mode"
	for i in tiles.size():
		var item = tiles[i]
		var cam = net.cameras[i]
		var packet = cam.output
		if packet and item.seq != packet.sequence:
			var img = abstract_image(packet) if packet.has("detections") else packet.image
			if item.img.texture and item.img.texture.get_format() == img.get_format():
				item.img.texture.update(img)
			else:
				item.img.texture = ImageTexture.create_from_image(img)
			item.seq = packet.sequence
		var live = cam.status == "Live"
		item.img.modulate = Color.WHITE if live else Color("82878c")
		item.title.text = cam.sensor_id+"   "+cam.spec.name
		item.status.text = cam.spec.type if live else cam.status
		item.status.add_theme_color_override("font_color",Color("75ead3" if live else "ffbe76"))
		if enlarged and selected == i:
			large.texture = item.img.texture
			large.modulate = item.img.modulate
			freeze.text = "Resume" if cam.manual_freeze else "Freeze"
			info.text = "%s    %s    %s    %d° HFOV    %dm    %d Hz    %s" % [item.title.text,cam.spec.type,cam.status,cam.lens.fov,cam.spec.range,cam.spec.fps,"IJKL pan / tilt   [ ] zoom" if cam.spec.type == "PTZ" else "Tab   Next camera"]
