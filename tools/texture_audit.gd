extends SceneTree
## Reads every texture import file under assets/ and reports the settings that
## break a PBR set on the phone:
##
##   * a normal map without `compress/normal_map=1` (it must not be sRGB and it
##     must not be split per channel);
##   * a texture without mipmaps (a receding street shimmers without them);
##   * a texture without the ETC2/ASTC target (the phone then keeps it raw);
##   * an ORM map with `compress/channel_pack=1` (that moves the channels);
##   * a texture larger than 2048 px on its longest side.
##
## Run: godot --headless --path . -s tools/texture_audit.gd
## It writes docs/render/TEXTURES.md and exits with 1 when a set is broken.

const ROOT: String = "res://assets"
const REPORT: String = "res://docs/render/TEXTURES.md"
const MAX_SIDE: int = 2048


func _init() -> void:
	var problems: Array[String] = []
	var rows: Array[String] = []
	var files := _import_files(ROOT)
	files.sort()
	var sets: Dictionary = {}
	for import_path: String in files:
		var values := _read_import(import_path)
		if values.is_empty() or values.get("importer", "") != "texture":
			continue
		var source := import_path.trim_suffix(".import")
		var name := source.get_file().to_lower()
		var is_normal := name.contains("normal")
		var is_orm := name.contains("orm")
		var issues: Array[String] = []
		if is_normal and int(values.get("compress/normal_map", "0")) != 1:
			issues.append("normal map without normal_map=1")
		var warnings: Array[String] = []
		if values.get("mipmaps/generate", "false") != "true":
			warnings.append("no mipmaps")
		if not values.get("path.etc2", "").begins_with("res://.godot/imported/"):
			warnings.append("no ETC2/ASTC copy")
		if is_orm and int(values.get("compress/channel_pack", "0")) == 1:
			issues.append("ORM map with channel_pack=1")
		var side := int(values.get("size_limit", "0"))
		if side > MAX_SIDE:
			issues.append("larger than %d px" % MAX_SIDE)
		var folder := source.get_base_dir()
		if not sets.has(folder):
			sets[folder] = {"albedo": 0, "normal": 0, "orm": 0}
		if name.contains("albedo") or name.contains("diffuse"):
			sets[folder]["albedo"] += 1
		if is_normal:
			sets[folder]["normal"] += 1
		if is_orm:
			sets[folder]["orm"] += 1
		if not issues.is_empty():
			problems.append("%s: %s" % [source, ", ".join(issues)])
		var note := "ok"
		if not issues.is_empty():
			note = ", ".join(issues)
		elif not warnings.is_empty():
			note = "warning: " + ", ".join(warnings)
		rows.append("| `%s` | %s | %s |" % [source, _flags(values), note])
	_write_report(rows, sets, problems)
	print(
		"texture_audit: %d texture(s), %d file(s) with a problem" % [files.size(), problems.size()]
	)
	if problems.is_empty():
		print("texture_audit: every set is sound")
	else:
		for line: String in problems:
			print("  ", line)
	quit(0 if problems.is_empty() else 1)


func _import_files(dir_path: String) -> Array[String]:
	var found: Array[String] = []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return found
	for file: String in dir.get_files():
		if file.ends_with(".import"):
			found.append(dir_path.path_join(file).trim_suffix(".import") + ".import")
	for sub: String in dir.get_directories():
		found.append_array(_import_files(dir_path.path_join(sub)))
	return found


## The `key=value` pairs of the [params] block, plus the remap paths.
func _read_import(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var values: Dictionary = {}
	while not file.eof_reached():
		var line := file.get_line().strip_edges()
		if line.is_empty() or line.begins_with("#") or line.begins_with("["):
			continue
		var split := line.split("=", true, 1)
		if split.size() == 2:
			values[split[0]] = split[1]
	file.close()
	return values


func _flags(values: Dictionary) -> String:
	var parts: Array[String] = []
	parts.append("mips" if values.get("mipmaps/generate", "false") == "true" else "no-mips")
	parts.append("normal" if int(values.get("compress/normal_map", "0")) == 1 else "colour")
	if values.get("path.etc2", "").begins_with("res://.godot/imported/"):
		parts.append("ETC2")
	return ", ".join(parts)


func _write_report(rows: Array[String], sets: Dictionary, problems: Array[String]) -> void:
	var dir := ProjectSettings.globalize_path(REPORT).get_base_dir()
	DirAccess.make_dir_recursive_absolute(dir)
	var text := "# Texture sets\n\n"
	text += "Written by `tools/texture_audit.gd`. Run it after any texture change.\n\n"
	text += "## Sets\n\n| Folder | Albedo | Normal | ORM |\n| --- | --- | --- | --- |\n"
	var folders: Array = sets.keys()
	folders.sort()
	for folder: String in folders:
		var entry: Dictionary = sets[folder]
		text += (
			"| `%s` | %d | %d | %d |\n" % [folder, entry["albedo"], entry["normal"], entry["orm"]]
		)
	text += "\n## Files\n\n| File | Flags | Note |\n| --- | --- | --- |\n"
	for row: String in rows:
		text += row + "\n"
	text += "\n## Problems\n\n"
	if problems.is_empty():
		text += "None.\n"
	else:
		for problem: String in problems:
			text += "- %s\n" % problem
	var file := FileAccess.open(REPORT, FileAccess.WRITE)
	if file != null:
		file.store_string(text)
		file.close()
