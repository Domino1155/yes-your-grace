extends SceneTree
## Headless verification for the Bandit Commander SpriteFrames resource.
## Run: Godot --headless --path client -s ../art_src/bandit_commander/verify_tres.gd

func _init() -> void:
	var path := "res://assets/sprites/enemies/bandit_commander/bandit_commander_frames.tres"
	var res = load(path)
	if res == null:
		print("FAILED to load ", path)
		quit(1)
		return
	var sf := res as SpriteFrames
	if sf == null:
		print("NOT a SpriteFrames resource: ", path)
		quit(1)
		return
	var names := sf.get_animation_names()
	print("SpriteFrames loaded. animations=", names.size())
	var ok := names.size() == 16
	for n in names:
		var nf := sf.get_frame_count(n)
		var speed := sf.get_animation_speed(n)
		var tex := sf.get_frame_texture(n, 0)
		var sz := Vector2.ZERO
		if tex != null:
			sz = tex.get_size()
		print("  ", n, " frames=", nf, " fps=", speed, " loop=", sf.get_animation_loop(n), " frame0=", sz)
		if nf < 1 or speed <= 0.0 or tex == null or sz != Vector2(96, 96):
			ok = false
	print("RESULT: ", "OK" if ok else "BAD")
	quit(0 if ok else 1)
