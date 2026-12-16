extends XenoTestScene
## Test: the grungy horror + code-rain menu art (UiGrungeFrame, UiCodeRain, UiDerelictRoom, UiLogo,
## the hub's glass capsule). Every menu panel wears a rusted frame, plates wear the slim plate, a
## backdrop carries falling code, the hub has the reference layout (hazard START RUN, the WORKSHOP's unlocks,
## capsule), the art recolours with the sensor palette, and upgrade cards wear the plate too.
## Play (F6): the hub with its derelict room; press 1 / 2 / 3 for the three palettes.

const HUB_SCENE: PackedScene = preload("res://scenes/hub/hub.tscn")
const SETTLE_FRAMES: int = 6
const COLOR_TOLERANCE: float = 0.01
const PALETTE_KEYS: Array[Key] = [KEY_1, KEY_2, KEY_3]

var _hub: HubScreen
var _panel: PanelContainer
var _plate: PanelContainer
var _backdrop: ColorRect
var _room: UiDerelictRoom
var _logo: UiLogo


func setup() -> void:
	UiTheme.ensure()
	_hub = HUB_SCENE.instantiate() as HubScreen
	add_child(_hub)
	var layer := CanvasLayer.new()
	add_child(layer)
	_backdrop = UiTheme.backdrop()
	_backdrop.visible = false
	layer.add_child(_backdrop)
	_room = UiDerelictRoom.new()
	_room.visible = false
	layer.add_child(_room)
	_panel = UiTheme.panel()
	_panel.visible = false
	layer.add_child(_panel)
	_plate = UiTheme.plate()
	_plate.visible = false
	layer.add_child(_plate)
	_logo = UiLogo.new(Data.num("hub", "ui.logo_width_px"))
	_logo.visible = false
	layer.add_child(_logo)


func run_checks() -> void:
	GameState.scene_changes_enabled = false
	for _i: int in SETTLE_FRAMES:
		await get_tree().process_frame
	var theme: Theme = ThemeDB.get_project_theme()
	for variation: StringName in [UiTheme.PLATE_PANEL, UiTheme.HAZARD_PANEL, UiTheme.HAZARD_LIT_PANEL]:
		check(theme.is_type_variation(variation, &"PanelContainer"), "%s is a PanelContainer variation" % variation)

	# Panels and plates carry their frame; the frame draws with its shader.
	var frame := _frame_of(_panel)
	check(frame != null and frame.style == UiGrungeFrame.STYLE_FRAME, "a menu panel wears the rusted frame")
	check(frame != null and frame.art != null and frame.art.material == frame.material_ref
		and frame.material_ref.shader != null, "the frame draws with the grunge shader")
	check(frame != null and frame.drip_px() > 0.0, "slime hangs below a menu panel")
	var plate_frame := _frame_of(_plate)
	check(plate_frame != null and plate_frame.style == UiGrungeFrame.STYLE_PLATE and is_zero_approx(plate_frame.drip_px()),
		"a plate wears the slim plate frame, with no drips")
	# Every metal border wears the settings menu's rusted look (Brian, 2026-12-16).
	for f: UiGrungeFrame in [frame, plate_frame]:
		check(f != null and float(f.material_ref.get_shader_parameter(&"corner_rust")) > 0.0
			and float(f.material_ref.get_shader_parameter(&"metal_grain")) > 0.0
			and is_zero_approx(float(f.material_ref.get_shader_parameter(&"rivet_px"))),
			"the %s style has the settings rust: corner rust, grain, no rivets" % (f.style if f != null else "?"))
	var logo_frame := UiTheme.add_frame(Control.new(), UiGrungeFrame.STYLE_LOGO)
	add_child(logo_frame.get_parent())
	await get_tree().process_frame
	check(is_zero_approx(float(logo_frame.material_ref.get_shader_parameter(&"corner_rust")))
		and float(logo_frame.material_ref.get_shader_parameter(&"rivet_px")) > 0.0 and logo_frame.drip_px() > 0.0,
		"the logo frame keeps its riveted look and its drips")
	logo_frame.get_parent().queue_free()

	# Code rain behind every menu, and in the derelict room.
	check(_child_of_type(_backdrop, "UiCodeRain") != null, "a menu backdrop carries falling code")
	check(_room.rain != null and _room.material_ref.shader != null, "the derelict room draws with its shader and its own rain")
	check(int(_room.material_ref.get_shader_parameter(&"monitor_count")) == mini(Data.list("ui", "grunge.room.monitors").size(),
		UiDerelictRoom.MAX_MONITORS), "the room's CRT monitors come from ui.json")

	# The glitch logo reads its numbers from title.json.
	check(_logo.shader_material != null and is_equal_approx(float(_logo.shader_material.get_shader_parameter(&"chroma_shift")),
		Data.num("title", "logo.chroma_shift")), "the logo's glitch numbers come from title.json")

	# The hub in the reference layout.
	_hub.select_tab(HubScreen.Tab.BASE)
	await get_tree().process_frame
	var actions := _hub.find_child("Actions", true, false) as Control
	check(actions != null and actions.visible and actions.get_child_count() > 0, "the hub shows its action rows")
	var lit: int = 0
	if actions != null:
		for row: Node in actions.get_children():
			if row.find_child("HazardEnds", true, false) != null:
				lit += 1
	check(lit == 1, "exactly one action row is lit in hazard stripes (%d)" % lit)
	check(_hub.room_detail("workshop").contains("UNLOCKS"), "the WORKSHOP row says which upgrades it unlocks (the old pool plate)")
	var preview: HubLookPreview = _hub.preview
	var in_lab: bool = Data.flag("hub", "ui.lab_room")
	if in_lab:
		check(preview != null and preview.room_mode and preview.room is LabRoom, "the hub stands in the 3D lab")
	else:
		check(_hub.find_child("Room", true, false) is UiDerelictRoom, "the hub stands in the derelict room")
	check(preview != null and preview.capsule != null and preview.capsule.get_node_or_null("Glass") is MeshInstance3D,
		"the character stands in a glass capsule")
	var outlined: int = 0
	if preview != null and preview.rig != null:
		for mi: MeshInstance3D in preview.rig.meshes():
			for i: int in (mi.mesh.get_surface_count() if mi.mesh != null else 0):
				var mat: Material = mi.get_active_material(i)
				if mat != null and mat.next_pass == ToonStyle.model_outline():
					outlined += 1
	if in_lab:
		check(outlined > 0, "in the lab the model keeps its ink outline (the viewport is opaque)")
	else:
		check(outlined == 0, "the capsule model has no ink outline pass (it would blank the model out; %d left)" % outlined)

	# The art follows the sensor palette.
	for palette: String in SensorPalette.names():
		SensorPalette.set_active(palette)
		await get_tree().process_frame
		check(_same(frame.material_ref.get_shader_parameter(&"slime"), UiTheme.color("slime")), "%s: the slime recolours" % palette)
		check(_same(frame.material_ref.get_shader_parameter(&"lip_color"), UiTheme.color("border_bright")),
			"%s: the frame's lip recolours" % palette)
	SensorPalette.clear_choice()
	await get_tree().process_frame

	# Upgrade cards wear the plate.
	var card := UpgradeCard.new()
	var offer: Dictionary = {UpgradeRules.OFFER_ID: UpgradeRules.ids()[0], UpgradeRules.OFFER_LEVEL: 1, UpgradeRules.OFFER_NEW: true}
	add_child(card)
	card.setup(0, offer, _card_config())
	await get_tree().process_frame
	var card_frame := _frame_of(card)
	check(card_frame != null and card_frame.style == UiGrungeFrame.STYLE_PLATE, "an upgrade card wears the rusted plate")
	card.queue_free()


func _frame_of(target: Control) -> UiGrungeFrame:
	for child: Node in target.get_children(true):
		if child is UiGrungeFrame:
			return child as UiGrungeFrame
	return null


func _child_of_type(target: Node, type_name: String) -> Node:
	for child: Node in target.get_children(true):
		var script: Script = child.get_script() as Script
		if script != null and script.get_global_name() == type_name:
			return child
	return null


func _card_config() -> Dictionary:
	var pick := UpgradePickScreen.new()
	var config: Dictionary = pick.card_config()
	pick.free()
	return config


func _same(a: Variant, b: Color) -> bool:
	if not a is Color:
		return false
	var c: Color = a
	return absf(c.r - b.r) < COLOR_TOLERANCE and absf(c.g - b.g) < COLOR_TOLERANCE and absf(c.b - b.b) < COLOR_TOLERANCE


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.is_pressed():
		var index: int = PALETTE_KEYS.find((event as InputEventKey).keycode)
		if index >= 0 and index < SensorPalette.names().size():
			SensorPalette.set_active(SensorPalette.names()[index])
