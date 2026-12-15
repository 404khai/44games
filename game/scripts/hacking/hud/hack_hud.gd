## The hacking HUD: the Neuromancer's quickhack overlay, the deck's network terminal, the CCTV
## feed and the tablet, all in the SECTOR 44 HUD language (docs/style-guide.md §6) with the Neuromancer's
## accent. One CanvasLayer, bound to a hacker rig; nothing here touches the world directly.
##
## Layout of the sight overlay (1920x1080 reference):
##	top centre   segmented bandwidth pool, trace read and cast progress
##	left         numbered quickhack list with READY / TRACED / TAGGED chips
##	right        target scan panel: name, archetype, affiliation, range, abilities
##	top edge     diegetic furniture: time, REC dot, network status, sector
##	bottom right EXECUTE / TAG / SELECT keycaps
class_name HackHud
extends CanvasLayer

const SCREEN_SIZE := Vector2(1920, 1080)

var sight: CyberSight
var deck: CyberDeck
var cloak: Cloak
var dagger: Dagger
var player: Node3D

var sight_layer: Control
var deck_layer: Control
var tint: ColorRect
var bandwidth_bar: BandwidthBar
var quickhack_panel: QuickhackPanel
var target_panel: TargetPanel
var net_view: NetView
var deck_panel: DeckPanel
var feed: CCTVFeed
var tablet: TabletUI
var furniture: Control
var deck_screen_view: SubViewport

var help_visible := false
## The game's own HUD, when the level has one. It owns the quickhack overlay: this overlay then
## drops its duplicate pool / list / target panels and feeds the game HUD through the rig's bus.
var game_hud: Node
var _prompt_hot := 0.0
var _last_prompt := ""


func _ready() -> void:
	layer = 3
	_build()


func _build() -> void:
	var root := Control.new()
	root.name = "HackRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# --- sight layer -------------------------------------------------------------------
	sight_layer = Control.new()
	sight_layer.name = "SightLayer"
	sight_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	sight_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sight_layer.visible = false
	root.add_child(sight_layer)

	tint = ColorRect.new()
	tint.name = "Tint"
	tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = load("res://resources/hacking/hack_sight_tint.gdshader").code
	var material := ShaderMaterial.new()
	material.shader = shader
	tint.material = material
	sight_layer.add_child(tint)

	bandwidth_bar = BandwidthBar.new()
	bandwidth_bar.name = "BandwidthBar"
	bandwidth_bar.position = Vector2(0, 150)
	bandwidth_bar.size = Vector2(SCREEN_SIZE.x, 140)
	sight_layer.add_child(bandwidth_bar)

	quickhack_panel = QuickhackPanel.new()
	quickhack_panel.name = "Quickhacks"
	quickhack_panel.position = Vector2(48, 300)
	quickhack_panel.size = Vector2(360, 460)
	sight_layer.add_child(quickhack_panel)

	target_panel = TargetPanel.new()
	target_panel.name = "Target"
	target_panel.position = Vector2(SCREEN_SIZE.x - 448, 300)
	target_panel.size = Vector2(400, 360)
	sight_layer.add_child(target_panel)

	# --- deck layer ---------------------------------------------------------------------
	deck_layer = Control.new()
	deck_layer.name = "DeckLayer"
	deck_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	deck_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	deck_layer.visible = false
	root.add_child(deck_layer)

	net_view = NetView.new()
	net_view.name = "NetView"
	net_view.position = Vector2(48, 190)
	net_view.size = Vector2(1080, 700)
	deck_layer.add_child(net_view)

	deck_panel = DeckPanel.new()
	deck_panel.name = "DeckPanel"
	deck_panel.position = Vector2(1152, 190)
	deck_panel.size = Vector2(720, 700)
	deck_layer.add_child(deck_panel)

	# --- feed + tablet -------------------------------------------------------------------
	feed = CCTVFeed.new()
	feed.name = "CCTVFeed"
	add_child(feed)

	tablet = TabletUI.new()
	tablet.name = "Tablet"
	add_child(tablet)

	# --- furniture over everything ---------------------------------------------------------
	furniture = Control.new()
	furniture.name = "Furniture"
	furniture.set_anchors_preset(Control.PRESET_FULL_RECT)
	furniture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	furniture.draw.connect(_draw_furniture)
	root.add_child(furniture)

	# The deck's own screen renders the same network view through a SubViewport.
	deck_screen_view = SubViewport.new()
	deck_screen_view.name = "DeckScreen"
	deck_screen_view.size = Vector2i(640, 400)
	# The deck screen is only rendered while the deck is up: two extra scene passes per frame with
	# nothing open is a real cost.
	deck_screen_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	deck_screen_view.transparent_bg = false
	add_child(deck_screen_view)
	var screen_view := NetView.new()
	screen_view.name = "DeckScreenNet"
	screen_view.size = Vector2(640, 400)
	deck_screen_view.add_child(screen_view)
	deck_screen_view.set_meta(&"net_view", screen_view)


## One runner, one overlay. Bound to the game's HUD when the level has one.
func bind_game_hud(node: Node) -> void:
	game_hud = node
	if bandwidth_bar:
		bandwidth_bar.visible = game_hud == null
	if quickhack_panel:
		quickhack_panel.visible = game_hud == null
	if target_panel:
		target_panel.visible = game_hud == null
	furniture.queue_redraw()


func has_game_hud() -> bool:
	return game_hud != null and is_instance_valid(game_hud)


## Bind to the rig's devices.
func bind(rig: Node) -> void:
	if rig == null:
		return
	sight = rig.get("sight") if "sight" in rig else null
	deck = rig.get("deck") if "deck" in rig else null
	cloak = rig.get("cloak") if "cloak" in rig else null
	dagger = rig.get("dagger") if "dagger" in rig else null
	player = rig.get("player") if "player" in rig else null
	bandwidth_bar.bind(sight)
	quickhack_panel.bind(sight)
	target_panel.bind(sight)
	net_view.bind(deck)
	deck_panel.bind(deck)
	var screen_view := deck_screen_view.get_meta(&"net_view", null) as NetView
	if screen_view:
		screen_view.bind(deck)
	if sight:
		sight.mode_changed.connect(_on_sight_changed)
	if deck:
		deck.deployed_changed.connect(_on_deck_changed)
		deck.session_started.connect(func(_n, _s, _r, _sig): _prompt("LINK ESTABLISHED"))
		deck.session_landed.connect(func(node: HackableNode, tripped: bool):
			_prompt("TRACE TRIPPED" if tripped else "%s TAKEN" % node.display_name()))
		deck.feed_requested.connect(open_feed)


func _on_sight_changed(active: bool) -> void:
	sight_layer.visible = active
	furniture.queue_redraw()


func _on_deck_changed(deployed: bool) -> void:
	deck_layer.visible = deployed
	if deck_screen_view:
		deck_screen_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if deployed \
				else SubViewport.UPDATE_DISABLED
	furniture.queue_redraw()


## A camera hack drops the deck into its feed.
func open_feed(camera: SecurityCamera) -> void:
	if camera == null:
		return
	deck_layer.visible = false
	if feed.open(camera):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		_prompt("FEED %s // ONLINE" % camera.cam_label)


func close_feed() -> void:
	feed.close()
	if deck and deck.deployed:
		deck_layer.visible = true


func open_tablet(player_node: Node3D) -> void:
	tablet.open(player_node)


func close_tablet() -> void:
	tablet.close()


func is_feed_open() -> bool:
	return feed != null and feed.is_open()


func is_tablet_open() -> bool:
	return tablet != null and tablet.is_open()


func toggle_help() -> void:
	help_visible = not help_visible
	furniture.queue_redraw()


func _prompt(text: String) -> void:
	_last_prompt = text
	_prompt_hot = 2.4
	furniture.queue_redraw()


func _process(delta: float) -> void:
	if _prompt_hot > 0.0:
		_prompt_hot = maxf(_prompt_hot - delta, 0.0)
		# The toast has to clear itself even with every layer stowed.
		furniture.queue_redraw()
	if sight_layer.visible or deck_layer.visible or help_visible:
		furniture.queue_redraw()


# --- diegetic furniture -------------------------------------------------------------------------

func _draw_furniture() -> void:
	var font_display := load(HackKit.FONT_DISPLAY)
	var font_mono := load(HackKit.FONT_MONO)
	var time := _clock()
	# Top edge: who is looking, when, and whether the optics are recording.
	var header_colour := HackKit.MAGENTA if sight_layer.visible else (HackKit.CYAN if deck_layer.visible else HackKit.STEEL)
	if not is_tablet_open():
		furniture.draw_string(font_mono, Vector2(48, 120), "NEUROMANCER // OPTICS", HORIZONTAL_ALIGNMENT_LEFT, -1, 17,
				header_colour)
	furniture.draw_circle(Vector2(SCREEN_SIZE.x - 262, 114), 5.0, HackKit.SIGNAL_RED)
	furniture.draw_string(font_mono, Vector2(SCREEN_SIZE.x - 250, 120), "REC", HORIZONTAL_ALIGNMENT_LEFT, -1, 15,
			HackKit.SIGNAL_RED)
	furniture.draw_string(font_mono, Vector2(SCREEN_SIZE.x - 202, 120), time, HORIZONTAL_ALIGNMENT_LEFT, -1, 15,
			HackKit.BONE)
	furniture.draw_string(font_mono, Vector2(SCREEN_SIZE.x - 420, 120), "NET  %s" % _net_status(),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 15, HackKit.CYAN)
	furniture.draw_string(font_mono, Vector2(48, 140), "SECTOR %s  //  BUS %s" % [
			_sector(), "UP" if sight and sight.active else "IDLE"], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, HackKit.STEEL)

	if sight_layer.visible:
		_draw_reticle(font_mono)
		if not has_game_hud():
			_draw_prompts(font_display, font_mono)
	if deck_layer.visible:
		_draw_deck_furniture(font_display, font_mono)
	if cloak and cloak.active:
		_draw_cloak_chip(font_mono)
	if dagger and dagger.is_drawn():
		furniture.draw_string(font_mono, Vector2(300, 172), "NK-7 DAGGER  //  DRAWN",
				HORIZONTAL_ALIGNMENT_LEFT, -1, 14, HackKit.STEEL)
	if help_visible:
		_draw_help(font_display, font_mono)
	if _prompt_hot > 0.0:
		furniture.draw_string(font_display, Vector2(SCREEN_SIZE.x * 0.5 - 260, SCREEN_SIZE.y - 96), _last_prompt,
				HORIZONTAL_ALIGNMENT_CENTER, 520, 30, HackKit.ACID)


## The cloak's HUD state: one small chip, in the ability accent, with what it is costing.
func _draw_cloak_chip(font_mono: Font) -> void:
	var rect := Rect2(Vector2(48, 172), Vector2(240, 26))
	furniture.draw_rect(rect, Color(HackKit.VIOLET, 0.22), true)
	furniture.draw_rect(rect, HackKit.VIOLET, false, 1.0)
	furniture.draw_string(font_mono, rect.position + Vector2(10, 18), "CLOAK  //  SHIMMER  %03d BW" % roundi(
			sight.bandwidth if sight else 0.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, HackKit.VIOLET)


func _draw_reticle(font_mono: Font) -> void:
	var centre := SCREEN_SIZE * 0.5
	var colour := HackKit.MAGENTA
	var radius := 22.0
	for i in 4:
		var angle := PI * 0.25 + i * PI * 0.5
		var from := centre + Vector2(cos(angle), sin(angle)) * radius
		var to := centre + Vector2(cos(angle), sin(angle)) * (radius + 10.0)
		furniture.draw_line(from, to, colour, 2.0)
	if sight and sight.lock_target != null:
		var progress := sight.scan
		furniture.draw_arc(centre, radius - 4.0, -PI * 0.5, -PI * 0.5 + TAU * progress, 48,
				HackKit.ACID if sight.lock_resolved else colour, 2.0)


func _draw_prompts(font_display: Font, font_mono: Font) -> void:
	var y := SCREEN_SIZE.y - 150.0
	var x := SCREEN_SIZE.x - 720.0
	var prompts := [
		["LMB", "EXECUTE"], ["E", "TAG"], ["F5-F9", "SELECT"], ["R", "HELP"],
	]
	for prompt in prompts:
		var key: String = prompt[0]
		var key_size := Vector2(56.0 + maxf(String(key).length() - 2, 0) * 12.0, 30.0)
		furniture.draw_rect(Rect2(Vector2(x, y), key_size), Color(HackKit.ACID, 0.9), true)
		furniture.draw_string(font_mono, Vector2(x + 10, y + 20), key, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, HackKit.VOID)
		furniture.draw_string(font_mono, Vector2(x + key_size.x + 10, y + 20), prompt[1], HORIZONTAL_ALIGNMENT_LEFT,
				-1, 15, HackKit.BONE)
		x += key_size.x + 34.0 + String(prompt[1]).length() * 9.0


func _draw_deck_furniture(font_display: Font, font_mono: Font) -> void:
	furniture.draw_string(font_display, Vector2(48, 176), "CYBERDECK // NK-7 TWO-HANDED", HORIZONTAL_ALIGNMENT_LEFT,
			-1, 30, HackKit.CYAN)
	furniture.draw_string(font_mono, Vector2(700, 172), "DECK UP  //  WEAPONS DOWN  //  VULNERABLE",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 15, HackKit.SIGNAL_RED)


func _draw_help(font_display: Font, font_mono: Font) -> void:
	var rect := Rect2(Vector2(SCREEN_SIZE.x * 0.5 - 460, SCREEN_SIZE.y * 0.5 - 260), Vector2(920, 520))
	furniture.draw_rect(rect, Color(HackKit.VOID, 0.94), true)
	furniture.draw_rect(rect, Color(HackKit.ACID, 0.6), false, 1.0)
	furniture.draw_string(font_display, rect.position + Vector2(36, 60), "QUICKHACKS", HORIZONTAL_ALIGNMENT_LEFT, -1, 40,
			HackKit.ACID)
	var y := rect.position.y + 100
	furniture.draw_string(font_mono, rect.position + Vector2(36, y - rect.position.y),
			"BANDWIDTH IS ONE POOL: THE SIGHT DRAINS IT, HACKS SPEND IT.", HORIZONTAL_ALIGNMENT_LEFT, -1, 16,
			HackKit.BONE)
	y += 34
	if sight:
		for hack in sight.library:
			furniture.draw_string(font_mono, Vector2(rect.position.x + 36, y), "%02d  %-16s %3d BW  %4.1fS  TRACE %s  %s" % [
					hack.index, hack.hack_name, roundi(hack.bandwidth), hack.cast_seconds,
					"%02d%%" % roundi(hack.trace * 100.0), hack.description],
					HORIZONTAL_ALIGNMENT_LEFT, -1, 15, hack.colour)
			y += 26
	y += 16
	for line in [
		"TRACED HACKS RAISE THE SECTOR'S COUNTER-INTRUSION. THE DECK'S SLOW HACKS TRIP IT TOO.",
		"HOLD V FOR THE DECK: CCTV, UPLINK, GRID, DOORS, TURRETS AND DRONES.",
		"HOLD T FOR THE TABLET: MAP, NETWORK, INTEL, LOG.",
		"Z TOGGLES THE CLOAK. IT SHARES BANDWIDTH WITH THE SIGHT AND BREAKS WHEN YOU ATTACK.",
		"F SWINGS THE DAGGER; FROM BEHIND AN UNAWARE WARDEN IT IS A TAKEDOWN.",
	]:
		furniture.draw_string(font_mono, Vector2(rect.position.x + 36, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 15,
				HackKit.STEEL)
		y += 24


# --- helpers ------------------------------------------------------------------------------------

func _clock() -> String:
	var total := int(Time.get_ticks_msec() / 1000.0)
	return "%02d:%02d:%02d" % [total / 3600, (total / 60) % 60, total % 60]


func _net_status() -> String:
	if Hacknet.satellite_jammed():
		return "UPLINK JAMMED"
	if feed and feed.is_open():
		return "CCTV FEED"
	if deck and deck.deployed:
		return "DECK LINK"
	if sight and sight.active:
		return "OPTICS UP"
	return "STANDBY"


func _sector() -> String:
	if player and is_inside_tree() and get_tree().current_scene \
			and get_tree().current_scene.has_method(&"sector_at"):
		return String(get_tree().current_scene.call(&"sector_at", player.global_position))
	return "A"
