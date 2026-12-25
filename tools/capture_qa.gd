extends SceneTree

const OUT_DIR := "/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/a0c23bcd-40a0-4e92-bae9-126828a50a6c/trap_toy_qa_renders_v2"

var _shots: Array[Dictionary] = [
	{"mode": "title", "file": "01_title_3d.png"},
	{"mode": "settings_display", "file": "02_settings_display.png"},
	{"mode": "settings_audio", "file": "03_settings_audio.png"},
	{"mode": "settings_controls", "file": "04_settings_controls.png"},
	{"mode": "multiplayer_modal", "file": "05_multiplayer_modal.png"},
	{"mode": "room_lobby", "file": "06_room_lobby.png"},
	{"mode": "workshop_modal", "file": "07_workshop_modal.png"},
	{"mode": "prep_floor_snap", "file": "08_prep_floor_snap.png"},
	{"mode": "prep_wall_snap", "file": "09_prep_wall_snap.png"},
	{"mode": "race_sweeper_seesaw", "file": "10_race_sweeper_seesaw.png"},
	{"mode": "race_trap_combo", "file": "11_race_trap_combo.png"},
	{"mode": "heat3_twist_banner", "file": "12_heat3_twist_banner.png"},
	{"mode": "heat_results_awards", "file": "13_heat_results_awards.png"},
	{"mode": "pause_menu", "file": "14_pause_menu.png"},
]


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	var packed := load("res://scenes/main_game.tscn") as PackedScene
	if packed == null:
		push_error("Failed to load res://scenes/main_game.tscn")
		quit(1)
		return

	var game := packed.instantiate()
	root.add_child(game)
	root.size = Vector2i(1280, 720)

	for _i in range(8):
		await process_frame

	for shot: Dictionary in _shots:
		var mode := str(shot.get("mode", ""))
		var fname := str(shot.get("file", ""))
		if game.has_method("setup_capture_pose"):
			game.call("setup_capture_pose", mode)
		for _f in range(8):
			await process_frame
		await RenderingServer.frame_post_draw
		var tex := root.get_texture()
		if tex == null:
			push_error("Viewport texture is null for " + fname)
			quit(1)
			return
		var img := tex.get_image()
		if img == null:
			push_error("Failed to grab image for " + fname)
			quit(1)
			return
		var full_path := OUT_DIR.path_join(fname)
		var err := img.save_png(full_path)
		if err != OK:
			push_error("Failed saving PNG %s: %d" % [full_path, err])
			quit(1)
			return
		print("SAVED: %s (%dx%d)" % [full_path, img.get_width(), img.get_height()])

	print("CAPTURE_QA_COMPLETE (%d shots)" % _shots.size())
	quit(0)
