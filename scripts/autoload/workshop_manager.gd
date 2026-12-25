extends Node
## Loads and validates built-in and user Workshop course JSON definitions.
## Autoload script (no class_name).

const BUILTIN_DIR: String = "res://data/workshop"
const USER_DIR: String = "user://workshop"
const DEFAULT_COURSE_ID: String = "sky_dash"

const PHYSICS_KEYS: Array[String] = [
	"gravity_mult",
	"knockback_mult",
	"cooldown_mult",
	"hazard_speed_mult",
	"floor_friction_mult",
]

signal courses_reloaded(count: int)

var _courses: Dictionary = {}
var _course_order: Array[String] = []


func _ready() -> void:
	reload_all()


func reload_all() -> void:
	_courses.clear()
	_course_order.clear()
	_load_dir(BUILTIN_DIR, true)
	_load_dir(USER_DIR, false)

	_course_order.sort_custom(func(a: String, b: String) -> bool:
		if a == DEFAULT_COURSE_ID:
			return true
		if b == DEFAULT_COURSE_ID:
			return false
		var ca_v: Variant = _courses.get(a, {})
		var cb_v: Variant = _courses.get(b, {})
		var ca: Dictionary = ca_v as Dictionary if typeof(ca_v) == TYPE_DICTIONARY else {}
		var cb: Dictionary = cb_v as Dictionary if typeof(cb_v) == TYPE_DICTIONARY else {}
		var oa: bool = bool(ca.get("is_official", false))
		var ob: bool = bool(cb.get("is_official", false))
		if oa != ob:
			return oa
		return a < b
	)
	courses_reloaded.emit(_course_order.size())


func get_all_courses() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for cid: String in _course_order:
		var c_v: Variant = _courses.get(cid, {})
		if typeof(c_v) == TYPE_DICTIONARY:
			out.append((c_v as Dictionary).duplicate(true))
	return out


func get_course(id: String) -> Dictionary:
	var c_v: Variant = _courses.get(id, {})
	if typeof(c_v) == TYPE_DICTIONARY and not (c_v as Dictionary).is_empty():
		return (c_v as Dictionary).duplicate(true)
	var fallback_v: Variant = _courses.get(DEFAULT_COURSE_ID, {})
	if typeof(fallback_v) == TYPE_DICTIONARY:
		return (fallback_v as Dictionary).duplicate(true)
	return {}


func has_course(id: String) -> bool:
	return _courses.has(id)


func get_physics_overrides(id: String) -> Dictionary:
	var out: Dictionary = {}
	for k: String in PHYSICS_KEYS:
		out[k] = 1.0
	var course: Dictionary = get_course(id)
	if course.is_empty():
		return out
	var po_v: Variant = course.get("physics_overrides", {})
	if typeof(po_v) == TYPE_DICTIONARY:
		var po: Dictionary = po_v as Dictionary
		for k: String in PHYSICS_KEYS:
			if po.has(k):
				out[k] = clampf(float(po.get(k, 1.0)), 0.25, 3.0)
	return out


func get_course_display_title(course: Dictionary) -> String:
	var key: String = str(course.get("title_key", "")).strip_edges()
	var fallback: String = str(course.get("title_fallback", course.get("id", DEFAULT_COURSE_ID)))
	if not key.is_empty():
		var loc_node: Node = get_node_or_null("/root/Loc")
		if loc_node != null and loc_node.has_method("has_key") and bool(loc_node.call("has_key", key)):
			return str(loc_node.call("t", key))
	return fallback


func validate_course_dict(raw: Dictionary, is_builtin: bool = false) -> Dictionary:
	var required_str: Array[String] = ["id", "title_key", "title_fallback", "author", "base_course"]
	for rk: String in required_str:
		if not raw.has(rk) or typeof(raw.get(rk)) != TYPE_STRING:
			return {"ok": false, "error": "Missing string field: %s" % rk, "course": {}}
	var cid: String = str(raw.get("id", "")).strip_edges()
	if cid.is_empty():
		return {"ok": false, "error": "Course id is empty", "course": {}}
	if not raw.has("creator_verified") or typeof(raw.get("creator_verified")) != TYPE_BOOL:
		return {"ok": false, "error": "Missing bool field: creator_verified", "course": {}}
	if not raw.has("physics_overrides") or typeof(raw.get("physics_overrides")) != TYPE_DICTIONARY:
		return {"ok": false, "error": "Missing dict field: physics_overrides", "course": {}}
	if not raw.has("preset_traps") or typeof(raw.get("preset_traps")) != TYPE_ARRAY:
		return {"ok": false, "error": "Missing array field: preset_traps", "course": {}}

	var raw_po: Dictionary = raw.get("physics_overrides", {}) as Dictionary
	var clean_po: Dictionary = {}
	for pk: String in PHYSICS_KEYS:
		clean_po[pk] = clampf(float(raw_po.get(pk, 1.0)), 0.25, 3.0)

	var clean_traps: Array[Dictionary] = []
	var raw_traps: Array = raw.get("preset_traps", []) as Array
	for t_v: Variant in raw_traps:
		if typeof(t_v) == TYPE_DICTIONARY:
			var td: Dictionary = (t_v as Dictionary).duplicate(true)
			if td.has("trap_id"):
				td["is_preset"] = true
				clean_traps.append(td)

	var clean_course: Dictionary = {
		"id": cid,
		"title_key": str(raw.get("title_key", "")).strip_edges(),
		"title_fallback": str(raw.get("title_fallback", cid)).strip_edges(),
		"author": str(raw.get("author", "Unknown")).strip_edges(),
		"creator_verified": bool(raw.get("creator_verified", false)),
		"is_official": bool(raw.get("is_official", is_builtin)),
		"source": "builtin" if is_builtin else "user",
		"base_course": str(raw.get("base_course", DEFAULT_COURSE_ID)).strip_edges(),
		"physics_overrides": clean_po,
		"preset_traps": clean_traps,
	}
	return {"ok": true, "error": "", "course": clean_course}


func export_template_json(target_path: String = "user://workshop/custom_course_template.json") -> Dictionary:
	var clean_path: String = target_path.strip_edges()
	if clean_path.is_empty():
		clean_path = "user://workshop/custom_course_template.json"
	var parent_dir: String = clean_path.get_base_dir()
	if not parent_dir.is_empty():
		var abs_parent: String = ProjectSettings.globalize_path(parent_dir)
		DirAccess.make_dir_recursive_absolute(abs_parent)

	var template: Dictionary = {
		"id": "custom_remix_demo",
		"title_key": "",
		"title_fallback": "自訂混亂示範道",
		"author": "Workshop Creator",
		"creator_verified": false,
		"is_official": false,
		"base_course": DEFAULT_COURSE_ID,
		"physics_overrides": {
			"gravity_mult": 0.9,
			"knockback_mult": 1.25,
			"cooldown_mult": 0.85,
			"hazard_speed_mult": 1.15,
			"floor_friction_mult": 0.9,
		},
		"preset_traps": [
			{
				"instance_id": "template_spring_1",
				"trap_id": "spring_flipper",
				"owner_id": "workshop",
				"sector": 0,
				"surface": "floor",
				"position": [0.0, 0.0, -18.0],
				"rotation_deg": 0.0,
				"is_preset": true,
			}
		],
	}

	var f: FileAccess = FileAccess.open(clean_path, FileAccess.WRITE)
	if f == null:
		return {"ok": false, "path": clean_path, "error": "Unable to write template file"}
	f.store_string(JSON.stringify(template, "  "))
	f.close()
	return {"ok": true, "path": clean_path, "error": ""}


func _load_dir(dir_path: String, is_builtin: bool) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	var files: Array[String] = []
	dir.list_dir_begin()
	var fname: String = dir.get_next()
	while not fname.is_empty():
		if not dir.current_is_dir() and fname.ends_with(".json"):
			files.append(fname)
		fname = dir.get_next()
	dir.list_dir_end()
	files.sort()

	for f_name: String in files:
		var full_path: String = dir_path.path_join(f_name)
		var file: FileAccess = FileAccess.open(full_path, FileAccess.READ)
		if file == null:
			continue
		var txt: String = file.get_as_text()
		file.close()
		var parsed: JSON = JSON.new()
		if parsed.parse(txt) != OK or typeof(parsed.data) != TYPE_DICTIONARY:
			continue
		var res: Dictionary = validate_course_dict(parsed.data as Dictionary, is_builtin)
		if not bool(res.get("ok", false)):
			continue
		var course: Dictionary = res.get("course", {}) as Dictionary
		var cid: String = str(course.get("id", ""))
		if not _courses.has(cid) or is_builtin:
			if not _courses.has(cid):
				_course_order.append(cid)
			_courses[cid] = course
