class_name SpouseController
extends Node
## Owns the spouse in the running world: the body, the daily plan, the "Eşle
## ilgilen" button, the interaction menu and the heart on the HUD.
##
## The controller only exists in a married world. A single world has no spouse
## node at all, so the old saves and the single choice keep working.
##
## Every interaction goes through [Relationship]: love, trust, the cooldown and
## the daily cap are checked there. The bed is the one "Aşk yaşa" flow: the
## screen fades to black, two to three game hours pass, the player wakes with
## full health and love goes up. No skin and no bed scene is shown.

const INTERACT_RADIUS: float = 2.5
const BED_SKIP_MINUTES: float = 150.0
const GIFT_COST: int = 25
const FLOWER_COST: int = 30
const INITIATIVE_CHECK_SECONDS: float = 20.0
## How high the carried body is lifted, so the player's arms are under it.
## It is measured with the contact sheet in `docs/renders/couple/carry.png`.
const CARRY_LIFT: float = 0.16
## The carried body is not nailed to the arms: it sways with the steps. These
## numbers are the ones the frames in `docs/renders/couple/carry_walk.png` were
## rendered from, and they are what the short clip repeats.
const CARRY_SWAY_PERIOD: float = 1.1
const CARRY_SWAY_SIDE: float = 0.012
const CARRY_SWAY_UP: float = 0.01
## Degrees of lean around the walk direction, about the feet of the body.
const CARRY_SWAY_ROLL: float = 1.0
## Walk speed that gives the full sway. A slower step sways less.
const CARRY_SWAY_SPEED: float = 2.0
## How long a two-person pose is held before both bodies go back to idle.
const POSE_SECONDS: float = 1.6
const TV_SHADER := preload("res://assets/shaders/tv_screen.gdshader")
const ACTION_ORDER: Array[String] = [
	"talk",
	"hug",
	"kiss_cheek",
	"kiss_forehead",
	"kiss_lips",
	"head_pat",
	"joke",
	"gift",
	"carry",
	"bed",
	"dinner",
	"coffee",
	"tv",
	"sea",
	"sofa",
	"apologize",
	"flower",
	"close",
]
## The kinds that are a couple pose rather than a place.
const POSE_KINDS: Dictionary = {
	"hug": "hug",
	"kiss_cheek": "kiss_cheek",
	"kiss_forehead": "kiss_forehead",
	"kiss_lips": "kiss_lips",
	"head_pat": "head_pat",
	"joke": "joke",
}
## The slot each place interaction uses.
const SLOT_KINDS: Dictionary = {
	"bed": "bed",
	"dinner": "table",
	"coffee": "coffee",
	"tv": "sofa",
	"sofa": "sofa",
}
const TIME_SKIP: Dictionary = {
	"bed": BED_SKIP_MINUTES,
	"dinner": 45.0,
	"coffee": 20.0,
	"tv": 30.0,
	"sofa": 15.0,
}

@export var spouse_enabled: bool = true

## The spouse node, or null in a single world.
var spouse: Spouse
## The live relationship. A copy is saved with the world.
var relationship: Relationship
## True while the player carries the spouse.
var carrying: bool = false

var _slots: Dictionary = {}
var _menu: CanvasLayer
var _menu_box: VBoxContainer
var _menu_scroll: ScrollContainer
var _button_layer: CanvasLayer
var _talk_button: GlitchButton
var _heart_layer: CanvasLayer
var _heart: Label
var _fade: ColorRect
var _initiative_clock: float = 0.0
var _schedule_clock: float = 0.0
var _player: SandboxPlayer
var _home: Vector3 = Vector3.ZERO
var _line: Label
var _tv: MeshInstance3D
var _plates: Array[MeshInstance3D] = []
var _cups: Array[MeshInstance3D] = []
## Where the spouse stood before a pose pulled it in, and its yaw there.
var _pose_return: Vector3 = Vector3.ZERO
var _pose_return_yaw: float = 0.0
var _has_pose_return: bool = false
## Phase of the walking sway of the carried body, and how much of it is on.
var _carry_sway_clock: float = 0.0
var _carry_sway_amount: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	add_to_group(&"spouse_controller")
	relationship = GameSession.relationship
	_build_layers()
	_layout_ui()
	var viewport := get_viewport()
	if viewport != null:
		viewport.size_changed.connect(_layout_ui)
	if _married() and spouse_enabled:
		_spawn_spouse()
	_update_heart()


func _process(delta: float) -> void:
	if spouse == null or relationship == null:
		return
	if GameSession.day != relationship.day:
		relationship.new_day(GameSession.day)
	_schedule_clock -= delta
	if _schedule_clock <= 0.0:
		_schedule_clock = 1.0
		spouse.update_schedule(int(GameSession.clock_minutes / 60.0))
	_update_nearby()
	_keep_carry_position(delta)
	_initiative_clock -= delta
	if _initiative_clock <= 0.0:
		_initiative_clock = INITIATIVE_CHECK_SECONDS
		_check_initiative()
	_update_heart()


## The world is married. Read from the session, not from a file.
func _married() -> bool:
	return str(GameSession.world_settings.get("marital_status", "Bekar")) == "Evli"


## Adds the spouse node and the slots of the home. A missing look is built from
## the seed, so a slot written before the appearance picker still has a spouse.
func _spawn_spouse() -> void:
	var look: Dictionary = GameSession.spouse_profile
	if look.is_empty():
		look = SpouseProfile.make(
			GameSession.spouse_gender(), GameSession.spouse_look(), GameSession.slot + 7
		)
		GameSession.spouse_profile = look
	spouse = Spouse.new()
	spouse.name = "Spouse"
	add_child(spouse)
	if not spouse.setup(look):
		spouse.queue_free()
		spouse = null
		return
	_home = GameSession.spouse_position
	if _home == Vector3.ZERO:
		var home := GameSession.home()
		_home = (home.spawn + Vector3(1.4, 0.0, 1.4)) if home != null else Vector3(16, 0.3, -540)
	spouse.position = _home
	_build_slots()
	spouse.assign_points(
		_home, _home + Vector3(0.0, 0.2, -1.6), Vector3(24.0, 0.3, -560.0), Vector3(0.0, 0.3, 520.0)
	)
	player_node()


## The home interaction points. The baked house has no named furniture, so a
## slot is placed from the floor plan around the home spawn, not from a mesh.
func _build_slots() -> void:
	var yaw := 0.0
	var home := GameSession.home()
	if home != null:
		yaw = home.yaw_degrees
	var bed := InteractionSlot.make(
		"Bed", InteractionSlot.Kind.BED, _home + Vector3(0.0, 0.0, -2.2), yaw
	)
	var sofa := InteractionSlot.make(
		"Sofa", InteractionSlot.Kind.SOFA, _home + Vector3(2.6, 0.0, 0.4), yaw + 90.0
	)
	var table := InteractionSlot.make(
		"Table", InteractionSlot.Kind.TABLE, _home + Vector3(-2.4, 0.0, 0.6), yaw
	)
	var coffee := InteractionSlot.make(
		"Coffee", InteractionSlot.Kind.COFFEE, _home + Vector3(0.0, 0.0, 2.6), yaw + 180.0
	)
	var sand := InteractionSlot.make(
		"Sand", InteractionSlot.Kind.SAND, Vector3(10.0, 0.35, 505.0), 180.0
	)
	for slot: InteractionSlot in [bed, sofa, table, coffee, sand]:
		add_child(slot)
	_slots = {"bed": bed, "sofa": sofa, "table": table, "coffee": coffee, "sand": sand}
	_build_props()


## The small props the place interactions need: a TV with a moving shader, two
## plates on the table and two cups on the coffee table. They are hidden until
## the interaction starts, so the home does not carry a switched-on TV.
func _build_props() -> void:
	var sofa := _slots.get("sofa") as InteractionSlot
	if sofa != null:
		_tv = MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(1.05, 0.6)
		_tv.mesh = quad
		var material := ShaderMaterial.new()
		material.shader = TV_SHADER
		_tv.material_override = material
		_tv.position = sofa.to_global(Vector3(0.0, 1.15, 2.0))
		_tv.rotation.y = sofa.yaw() + PI
		_tv.visible = false
		add_child(_tv)
	var table := _slots.get("table") as InteractionSlot
	if table != null:
		for index: int in range(2):
			var plate := _disc(0.13, 0.02, Color(0.92, 0.92, 0.9))
			plate.position = table.to_global(Vector3(-0.35 + float(index) * 0.7, 0.47, 0.0))
			_plates.append(plate)
	var coffee := _slots.get("coffee") as InteractionSlot
	if coffee != null:
		for index: int in range(2):
			var cup := _disc(0.05, 0.09, Color(0.85, 0.82, 0.75))
			cup.position = coffee.to_global(Vector3(-0.25 + float(index) * 0.5, 0.5, 0.0))
			_cups.append(cup)


func _disc(radius: float, height: float, colour: Color) -> MeshInstance3D:
	var disc := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	disc.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = 0.6
	disc.material_override = material
	disc.visible = false
	add_child(disc)
	return disc


## Does [param action] now? Returns a short result message for the HUD. This is
## the one entry point the menu buttons and the tests use.
func act(action: String) -> String:
	if spouse == null or relationship == null:
		return ""
	var minute := GameSession.clock_minutes
	var day := GameSession.day
	var result := ""
	if action == "close":
		_close_menu()
	elif action == "talk":
		result = _talk()
	elif action == "carry":
		result = _toggle_carry()
	elif action == "gift" or action == "flower":
		result = _give(action, minute, day)
	elif action == "apologize":
		result = _apologize(minute, day)
	elif action == "sea":
		spouse.follow(player_node())
		_close_menu()
		result = "Denize gidiyoruz."
	elif action == "kiss_lips" and relationship.love < 30.0:
		result = "Şimdi olmaz."
	elif SLOT_KINDS.has(action):
		result = _use_slot(action, minute, day)
	elif POSE_KINDS.has(action):
		result = _use_pose(action, minute, day)
	return result


## The bed flow: fade, two and a half hours pass, health fills, love goes up.
## The owner asked for a black screen and a time jump, never a bed scene.
func bed_flow() -> Dictionary:
	var slot := _slots.get("bed") as InteractionSlot
	if relationship == null or spouse == null:
		return {"ok": false, "reason": "no_spouse"}
	if slot != null and not slot.available(GameSession.day):
		return {"ok": false, "reason": "used"}
	if not relationship.can_act("bed", GameSession.clock_minutes, GameSession.day):
		return {"ok": false, "reason": "cooldown"}
	var added := relationship.gain("bed", GameSession.clock_minutes, GameSession.day)
	if slot != null:
		slot.mark_used(GameSession.day)
	_spouse_lies()
	GameSession.clock_minutes = fposmod(GameSession.clock_minutes + BED_SKIP_MINUTES, 1440.0)
	var player := player_node()
	if player != null and player.health != null:
		player.health.health = player.health.max_health
		player.health.changed.emit(player.health.health, player.health.max_health)
	_spouse_stands()
	_update_heart()
	return {"ok": true, "added": added, "minutes": BED_SKIP_MINUTES}


## The player carries the spouse. The body stays where the collision engine can
## see it: nothing is turned off, so a wall still blocks the way.
func _toggle_carry() -> String:
	var player := player_node()
	if player == null:
		return ""
	carrying = not carrying
	player.carrying = carrying
	player.movement_locked = false
	spouse.held = carrying
	if carrying:
		_pose_both("carry")
	else:
		_clear_pose()
	if carrying:
		_close_menu()
		return "Kucakta."
	# No walk, no lean: the body is set down upright and still.
	spouse.rotation.z = 0.0
	_carry_sway_amount = 0.0
	_carry_sway_clock = 0.0
	spouse.release()
	return "İndi."


## The talk uses the dialogue manager, so the spouse talk has the same UI and
## the same relationship effects as the rest.
func _talk() -> String:
	_close_menu()
	if Dialogue.active:
		return ""
	if not Dialogue.start_with(spouse):
		return DialogueText.line(["spouse", "silent"], "Konuşmuyor.")
	return ""


func _use_pose(action: String, minute: float, day: int) -> String:
	var kind := action if action != "kiss_cheek" else "kiss"
	var pose := str(POSE_KINDS[action])
	if action == "kiss_lips":
		kind = "kiss"
	if not relationship.can_act(kind, minute, day):
		return _cooldown_text(kind, minute)
	var added := relationship.gain(kind, minute, day)
	_move_into_pose(pose)
	get_tree().create_timer(POSE_SECONDS).timeout.connect(_clear_pose)
	_close_menu()
	_update_heart()
	return "+%d sevgi" % roundi(added)


## A pose only reads when the two people stand at the distance the pose was
## made for, so the spouse steps in from wherever it was. Its old spot is kept
## and the spouse goes back there when the pose ends, so the walk of the daily
## plan is not cut short.
func _move_into_pose(pose: String) -> void:
	var player := player_node()
	if player == null or spouse == null:
		return
	_pose_return = spouse.global_position
	_pose_return_yaw = spouse.rotation.y
	_has_pose_return = true
	var forward := -player.global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var point := player.global_position + forward * CouplePose.spacing(pose)
	# The spouse body looks along its own +Z, so the same yaw as the player turns
	# its face back at the player. `+ PI` would show the player its back.
	spouse.teleport(Vector3(point.x, player.global_position.y, point.z), player.rotation.y)
	_pose_both(pose)


func _give(action: String, minute: float, day: int) -> String:
	var cost := GIFT_COST if action == "gift" else FLOWER_COST
	if GameSession.money < cost:
		return DialogueText.line(["ui", "no_money"], "Para yetmiyor.")
	GameSession.money -= cost
	var added := relationship.gain(action, minute, day)
	if relationship.mood == Relationship.Mood.ANGRY:
		relationship.make_up(6.0, day)
	_close_menu()
	_update_heart()
	return DialogueText.line(["spouse", "gift"], "Hediye!") + " +%d" % roundi(added)


func _apologize(_minute: float, day: int) -> String:
	if not relationship.make_up(6.0, day):
		return "Ortada kavga yok."
	_close_menu()
	_update_heart()
	return DialogueText.line(["spouse", "apology"], "Özür dilerim.")


func _use_slot(action: String, minute: float, day: int) -> String:
	if action == "bed":
		var result := bed_flow()
		if not bool(result.get("ok", false)):
			return "Bugün oldu."
		_close_menu()
		_start_bed_fade()
		return DialogueText.line(["spouse", "after_bed"], "Güzel bir sabah.")
	var key := str(SLOT_KINDS.get(action, "sofa"))
	var slot := _slots.get(key) as InteractionSlot
	if slot == null:
		return "Yer yok."
	if not slot.available(day):
		return "Bugün oldu."
	if not relationship.can_act(action, minute, day):
		return _cooldown_text(action, minute)
	var added := relationship.gain(action, minute, day)
	slot.mark_used(day)
	GameSession.clock_minutes = fposmod(
		GameSession.clock_minutes + float(TIME_SKIP.get(action, 15.0)), 1440.0
	)
	_play_place_scene(action)
	_close_menu()
	_update_heart()
	return "+%d sevgi" % roundi(added)


func _cooldown_text(kind: String, minute: float) -> String:
	if relationship.gained_today >= Relationship.DAILY_CAP:
		return "Bugün için yeter."
	var left := relationship.cooldown_left(kind, minute)
	return "Biraz sonra. (%d dk)" % int(left)


func _check_initiative() -> void:
	if carrying or Dialogue.active:
		return
	if relationship.initiative(GameSession.day, randf()):
		relationship.gain("hug", GameSession.clock_minutes, GameSession.day)
		_line.text = DialogueText.pick(["spouse", "initiative"], GameSession.day)
		_line.visible = true
		get_tree().create_timer(3.0).timeout.connect(_hide_line)


func _spouse_lies() -> void:
	var slot := _slots.get("bed") as InteractionSlot
	if slot != null and spouse != null:
		spouse.teleport(slot.seat(1), slot.yaw())


func _spouse_stands() -> void:
	if spouse != null and spouse.character != null and spouse.character.skeleton != null:
		CouplePose.clear(spouse.character.skeleton)
		spouse.release()


func _keep_carry_position(delta: float) -> void:
	if not carrying or spouse == null or player_node() == null:
		return
	var player := player_node()
	var forward := -player.global_transform.basis.z.normalized()
	var point := player.global_position + forward * CouplePose.spacing("carry")
	point.y = player.global_position.y + CARRY_LIFT
	# The sway follows the walk: it grows with the speed and dies out when the
	# player stops, so the body comes back to the steady hold on the arms.
	var speed := Vector2(player.velocity.x, player.velocity.z).length()
	var wanted := clampf(speed / CARRY_SWAY_SPEED, 0.0, 1.0)
	_carry_sway_amount = move_toward(_carry_sway_amount, wanted, delta * 2.5)
	_carry_sway_clock = fposmod(_carry_sway_clock + delta * TAU / CARRY_SWAY_PERIOD, TAU)
	var amount := _carry_sway_amount
	var wave := sin(_carry_sway_clock)
	var right := player.global_transform.basis.x.normalized()
	point += right * (CARRY_SWAY_SIDE * amount * wave)
	point.y += CARRY_SWAY_UP * amount * (1.0 - cos(2.0 * _carry_sway_clock)) * 0.5
	# The carried body lies on its back with the head toward the player, so it
	# looks the same way as the player. `+ PI` would lay it face down. Its own
	# Z is the walk direction, so a roll there is the lean of a passenger.
	spouse.teleport(point, player.rotation.y)
	spouse.rotation.z = deg_to_rad(CARRY_SWAY_ROLL * amount * wave)


## The bed fade, without a yield: the menu returns at once and the screen
## fades on its own.
func _start_bed_fade() -> void:
	if _fade == null:
		return
	_fade.visible = true
	_fade.color.a = 0.0
	var tween := create_tween()
	tween.tween_property(_fade, "color:a", 1.0, 0.45)
	tween.tween_interval(1.2)
	tween.tween_property(_fade, "color:a", 0.0, 0.6)
	tween.finished.connect(_end_bed_fade)


func _end_bed_fade() -> void:
	if _fade != null:
		_fade.visible = false


## The short visible part of a place interaction: the TV is on, the plates are
## out, the coffee cups steam, and both people do a rough eat or drink pose for
## a few seconds. The time skip itself already happened.
func _play_place_scene(action: String) -> void:
	if action == "tv" and _tv != null:
		_tv.visible = true
	if action == "dinner":
		for plate: MeshInstance3D in _plates:
			plate.visible = true
		_pose_both("eat")
	if action == "coffee":
		for cup: MeshInstance3D in _cups:
			cup.visible = true
		_pose_both("drink")
	get_tree().create_timer(4.0).timeout.connect(_hide_props)


func _pose_both(pose: String) -> void:
	if spouse != null and spouse.character != null and spouse.character.skeleton != null:
		CouplePose.apply_partner(spouse.character.skeleton, pose, 1.0)
	var skeleton := player_skeleton()
	if skeleton != null:
		CouplePose.apply(skeleton, pose, 1.0)


func player_skeleton() -> Skeleton3D:
	var player := player_node()
	if player == null:
		return null
	var model := player.get_node_or_null("Model") as ModularCharacter
	return model.skeleton if model != null else null


func _hide_props() -> void:
	if _tv != null:
		_tv.visible = false
	for plate: MeshInstance3D in _plates:
		plate.visible = false
	for cup: MeshInstance3D in _cups:
		cup.visible = false
	_clear_pose()


func _clear_pose() -> void:
	if carrying or spouse == null:
		return
	if spouse.character != null and spouse.character.skeleton != null:
		CouplePose.clear(spouse.character.skeleton)
	var skeleton := player_skeleton()
	if skeleton != null:
		CouplePose.clear(skeleton)
	if _has_pose_return:
		_has_pose_return = false
		spouse.teleport(_pose_return, _pose_return_yaw)


func _hide_line() -> void:
	if _line != null:
		_line.visible = false


func _update_nearby() -> void:
	if _talk_button == null:
		return
	var player := player_node()
	var near := false
	if player != null and spouse != null:
		near = player.global_position.distance_to(spouse.global_position) <= INTERACT_RADIUS
	_talk_button.visible = near and not Dialogue.active and not carrying
	if _talk_button.visible and not _menu.visible:
		_talk_button.text = "EŞLE İLGİLEN"


func _update_heart() -> void:
	if _heart == null:
		return
	if relationship == null or spouse == null:
		_heart.visible = false
		return
	_heart.visible = true
	_heart.text = "%s %d" % [DialogueText.line(["ui", "heart"], "♥"), roundi(relationship.love)]
	var color := Color(0.95, 0.3, 0.45) if relationship.love >= 50.0 else Color(0.7, 0.5, 0.55)
	_heart.add_theme_color_override("font_color", color)


func player_node() -> SandboxPlayer:
	if _player != null and is_instance_valid(_player):
		return _player
	_player = get_tree().get_first_node_in_group(&"player") as SandboxPlayer
	return _player


func _open_menu() -> void:
	if _menu == null:
		return
	_fill_menu()
	_menu.visible = true


func _close_menu() -> void:
	if _menu != null:
		_menu.visible = false


func _fill_menu() -> void:
	for child: Node in _menu_box.get_children():
		_menu_box.remove_child(child)
		child.queue_free()
	var player := player_node()
	var minute := GameSession.clock_minutes
	var day := GameSession.day
	for action: String in ACTION_ORDER:
		var button := GlitchButton.new()
		button.custom_minimum_size = Vector2(260.0, 58.0)
		button.add_theme_font_size_override("font_size", 20)
		button.text = DialogueText.line(["spouse", "actions", action], action)
		button.pressed.connect(_on_action_pressed.bind(action))
		if _blocked(action, minute, day):
			button.modulate = Color(0.55, 0.55, 0.6, 1.0)
		_menu_box.add_child(button)
	if player == null:
		_menu.visible = false


func _blocked(action: String, minute: float, day: int) -> bool:
	if action == "gift":
		return GameSession.money < GIFT_COST
	if action == "flower":
		return GameSession.money < FLOWER_COST
	if action == "talk":
		return relationship.is_silent(day)
	var kind := action
	if POSE_KINDS.has(action):
		kind = "kiss" if action.begins_with("kiss") else action
	if SLOT_KINDS.has(action) or POSE_KINDS.has(action):
		return not relationship.can_act(kind, minute, day)
	return false


func _on_action_pressed(action: String) -> void:
	act(action)


func _build_layers() -> void:
	_heart_layer = CanvasLayer.new()
	_heart_layer.name = "SpouseHeart"
	_heart_layer.layer = 5
	add_child(_heart_layer)
	_heart = Label.new()
	_heart.add_theme_font_size_override("font_size", 26)
	_heart.add_theme_color_override("font_color", Color(0.95, 0.3, 0.45))
	_heart.add_theme_color_override("font_outline_color", Color.BLACK)
	_heart.add_theme_constant_override("outline_size", 8)
	_heart.position = Vector2(24.0, 70.0)
	_heart_layer.add_child(_heart)
	_button_layer = CanvasLayer.new()
	_button_layer.name = "SpouseButton"
	_button_layer.layer = 4
	add_child(_button_layer)
	_talk_button = GlitchButton.new()
	_talk_button.custom_minimum_size = Vector2(300.0, 64.0)
	_talk_button.add_theme_font_size_override("font_size", 22)
	_talk_button.text = "EŞLE İLGİLEN"
	_talk_button.visible = false
	_talk_button.pressed.connect(_open_menu)
	_button_layer.add_child(_talk_button)
	_menu = CanvasLayer.new()
	_menu.name = "SpouseMenu"
	_menu.layer = 7
	_menu.visible = false
	add_child(_menu)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_menu.add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	_menu_scroll = ScrollContainer.new()
	_menu_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(_menu_scroll)
	_menu_box = VBoxContainer.new()
	_menu_box.add_theme_constant_override("separation", 8)
	_menu_scroll.add_child(_menu_box)
	_fade = ColorRect.new()
	_fade.name = "BedFade"
	_fade.color = Color(0.0, 0.0, 0.0, 0.0)
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.visible = false
	var fade_layer := CanvasLayer.new()
	fade_layer.name = "Fade"
	fade_layer.layer = 9
	add_child(fade_layer)
	fade_layer.add_child(_fade)
	_line = Label.new()
	_line.add_theme_font_size_override("font_size", 24)
	_line.add_theme_color_override("font_color", Color(1.0, 0.9, 0.6))
	_line.add_theme_color_override("font_outline_color", Color.BLACK)
	_line.add_theme_constant_override("outline_size", 6)
	_line.position = Vector2(40.0, 120.0)
	_line.visible = false
	_heart_layer.add_child(_line)


## Places the button and the menu for the current screen, so a phone in
## landscape and a tablet both get a reachable target.
func _layout_ui() -> void:
	var viewport := get_viewport()
	var size := Vector2(1280.0, 720.0)
	if viewport != null:
		size = viewport.get_visible_rect().size
	if _talk_button != null:
		_talk_button.size = Vector2(minf(340.0, size.x * 0.42), 64.0)
		_talk_button.position = Vector2(24.0, maxf(24.0, size.y * 0.5))
	if _menu_scroll != null:
		var menu_size := Vector2(minf(680.0, size.x - 32.0), minf(560.0, size.y - 80.0))
		_menu_scroll.size = menu_size
		_menu_scroll.position = Vector2(
			maxf(16.0, (size.x - menu_size.x) * 0.5), maxf(40.0, (size.y - menu_size.y) * 0.5)
		)


## Copies the live spouse position into the session, before a save writes it.
func sync_session() -> void:
	if spouse != null:
		GameSession.spouse_position = spouse.global_position
	if relationship != null:
		GameSession.relationship = relationship


## The save block of the spouse and the marriage.
func to_dict() -> Dictionary:
	var data := {}
	if relationship != null:
		data["relationship"] = relationship.to_dict()
	if spouse != null:
		data["spouse"] = {
			"present": true,
			"position":
			[spouse.global_position.x, spouse.global_position.y, spouse.global_position.z],
			"plan": str(spouse.current_plan),
			"carrying": carrying,
		}
	if not GameSession.spouse_profile.is_empty():
		data["profile"] = GameSession.spouse_profile.duplicate(true)
	return data


## Reads a save block. Missing parts keep the live values.
func from_dict(data: Dictionary) -> void:
	if data.get("relationship") is Dictionary:
		relationship = Relationship.from_dict(data["relationship"])
		GameSession.relationship = relationship
	if data.get("profile") is Dictionary:
		GameSession.spouse_profile = (data["profile"] as Dictionary).duplicate(true)
	if spouse != null and data.get("spouse") is Dictionary:
		var block: Dictionary = data["spouse"]
		var point: Variant = block.get("position", [])
		if point is Array and (point as Array).size() >= 3:
			spouse.teleport(
				Vector3(float(point[0]), float(point[1]), float(point[2])), spouse.rotation.y
			)
		carrying = bool(block.get("carrying", false))
