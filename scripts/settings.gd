class_name GameSettings
extends Node
## Autoload "Settings": player settings in `user://settings.cfg`.
##
## Volumes are linear 0..1 and are applied to the audio buses at once.
## `camera_sensitivity` is a multiplier on the camera drag speed, so 1.0 is the
## value in the camera tuning resource, 2.0 is twice as fast.

signal changed

const CONFIG_PATH: String = "user://settings.cfg"
const SECTION_AUDIO: String = "audio"
const SECTION_CAMERA: String = "camera"
const SECTION_VIDEO: String = "video"
const SECTION_HUD: String = "hud"
const MIN_HUD_SCALE: float = 0.8
const MAX_HUD_SCALE: float = 1.3
const MIN_HUD_OPACITY: float = 0.35
const MAX_HUD_OPACITY: float = 1.0
const MIN_SENSITIVITY: float = 0.25
const MAX_SENSITIVITY: float = 3.0

## Path of the config file. The tests point this at a temporary file.
var config_path: String = CONFIG_PATH
var master_volume: float = 0.8
var music_volume: float = 0.8
var sfx_volume: float = 0.8
var camera_sensitivity: float = 1.0
## Ground shader quality: 0 LOW, 1 MEDIUM, 2 HIGH (see [GroundQuality]).
var ground_quality: int = GroundQuality.default_level()
## World quality: 0 LOW, 1 MEDIUM, 2 HIGH (see [WorldDetail]).
var world_quality: int = WorldDetail.default_level()
## Size factor of every HUD control.
var hud_scale: float = 1.0
## Opacity of the HUD panels.
var hud_opacity: float = 1.0
## True puts the buttons on the left and the joystick on the right.
var hud_left_handed: bool = false
## True: the joystick appears under the thumb. False: it stays at home.
var hud_floating_stick: bool = true
## True: two buttons steer the car instead of the joystick's side motion.
var hud_steering_buttons: bool = false
## True: a short buzz on every HUD press.
var hud_haptics: bool = true
## Colour grade: -1 follows the hour and the zone, 0..4 pick a look.
var look_profile: int = -1


## The grade name the debug panel shows.
func look_profile_text() -> String:
	if look_profile < 0:
		return "otomatik"
	return LookProfiles.name_of(look_profile)


## Changes the colour grade and tells the listeners.
func set_look_profile(index: int) -> void:
	look_profile = clampi(index, -1, LookProfiles.PROFILES.size() - 1)
	changed.emit()
	save_settings()


func _ready() -> void:
	load_settings()


func load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(config_path) == OK:
		master_volume = clampf(
			float(config.get_value(SECTION_AUDIO, "master", master_volume)), 0.0, 1.0
		)
		music_volume = clampf(
			float(config.get_value(SECTION_AUDIO, "music", music_volume)), 0.0, 1.0
		)
		sfx_volume = clampf(float(config.get_value(SECTION_AUDIO, "sfx", sfx_volume)), 0.0, 1.0)
		camera_sensitivity = clampf(
			float(config.get_value(SECTION_CAMERA, "sensitivity", camera_sensitivity)),
			MIN_SENSITIVITY,
			MAX_SENSITIVITY
		)
		ground_quality = GroundQuality.clamp_level(
			int(config.get_value(SECTION_VIDEO, "ground_quality", ground_quality))
		)
		world_quality = WorldDetail.clamp_level(
			int(config.get_value(SECTION_VIDEO, "world_quality", world_quality))
		)
		hud_scale = clampf(
			float(config.get_value(SECTION_HUD, "scale", hud_scale)), MIN_HUD_SCALE, MAX_HUD_SCALE
		)
		hud_opacity = clampf(
			float(config.get_value(SECTION_HUD, "opacity", hud_opacity)),
			MIN_HUD_OPACITY,
			MAX_HUD_OPACITY
		)
		hud_left_handed = bool(config.get_value(SECTION_HUD, "left_handed", hud_left_handed))
		hud_floating_stick = bool(
			config.get_value(SECTION_HUD, "floating_stick", hud_floating_stick)
		)
		hud_steering_buttons = bool(
			config.get_value(SECTION_HUD, "steering_buttons", hud_steering_buttons)
		)
		hud_haptics = bool(config.get_value(SECTION_HUD, "haptics", hud_haptics))
		look_profile = clampi(
			int(config.get_value(SECTION_HUD, "look", look_profile)),
			-1,
			LookProfiles.PROFILES.size() - 1
		)
	_apply_audio()


func save_settings() -> void:
	var config := ConfigFile.new()
	config.set_value(SECTION_AUDIO, "master", master_volume)
	config.set_value(SECTION_AUDIO, "music", music_volume)
	config.set_value(SECTION_AUDIO, "sfx", sfx_volume)
	config.set_value(SECTION_CAMERA, "sensitivity", camera_sensitivity)
	config.set_value(SECTION_VIDEO, "ground_quality", ground_quality)
	config.set_value(SECTION_VIDEO, "world_quality", world_quality)
	config.set_value(SECTION_HUD, "scale", hud_scale)
	config.set_value(SECTION_HUD, "opacity", hud_opacity)
	config.set_value(SECTION_HUD, "left_handed", hud_left_handed)
	config.set_value(SECTION_HUD, "floating_stick", hud_floating_stick)
	config.set_value(SECTION_HUD, "steering_buttons", hud_steering_buttons)
	config.set_value(SECTION_HUD, "haptics", hud_haptics)
	config.set_value(SECTION_HUD, "look", look_profile)
	var error := config.save(config_path)
	if error != OK:
		push_error("Settings: could not write %s (error %d)" % [config_path, error])
	changed.emit()


func set_master_volume(value: float) -> void:
	master_volume = clampf(value, 0.0, 1.0)
	_apply_audio()
	save_settings()


func set_music_volume(value: float) -> void:
	music_volume = clampf(value, 0.0, 1.0)
	save_settings()


func set_sfx_volume(value: float) -> void:
	sfx_volume = clampf(value, 0.0, 1.0)
	save_settings()


func set_camera_sensitivity(value: float) -> void:
	camera_sensitivity = clampf(value, MIN_SENSITIVITY, MAX_SENSITIVITY)
	save_settings()


func set_ground_quality(value: int) -> void:
	ground_quality = GroundQuality.clamp_level(value)
	save_settings()


func set_world_quality(value: int) -> void:
	world_quality = WorldDetail.clamp_level(value)
	save_settings()


func set_hud_scale(value: float) -> void:
	hud_scale = clampf(value, MIN_HUD_SCALE, MAX_HUD_SCALE)
	save_settings()


func set_hud_opacity(value: float) -> void:
	hud_opacity = clampf(value, MIN_HUD_OPACITY, MAX_HUD_OPACITY)
	save_settings()


func set_hud_left_handed(value: bool) -> void:
	hud_left_handed = value
	save_settings()


func set_hud_floating_stick(value: bool) -> void:
	hud_floating_stick = value
	save_settings()


func set_hud_steering_buttons(value: bool) -> void:
	hud_steering_buttons = value
	save_settings()


func set_hud_haptics(value: bool) -> void:
	hud_haptics = value
	save_settings()


func _apply_audio() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(master_volume, 0.0001)))
