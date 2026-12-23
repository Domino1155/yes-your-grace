extends SceneTree
## Headless verification for the four Civilian SpriteFrames resources.
## Run: Godot --headless --path client -s ../art_src/civilians/verify_tres.gd

const ROLES := ["woodcutter", "cook", "scout", "merchant"]
const ANIMS := {
	"tied_idle": [6, true],
	"rope_hit": [3, false],
	"rope_break": [5, false],
	"rescue_stand": [8, false],
	"freed_idle": [4, true],
	"thank_you": [8, false],
	"rescued_idle": [4, true],
}

func _init() -> void:
	var ok := true
	for role in ROLES:
		var path := "res://assets/sprites/civilians/civilian_%s/civilian_%s_frames.tres" % [role, role]
		var res = load(path)
		if res == null:
			print("FAILED to load ", path)
			ok = false
			continue
		var sf := res as SpriteFrames
		if sf == null:
			print("NOT a SpriteFrames resource: ", path)
			ok = false
			continue
		var names := sf.get_animation_names()
		print("SpriteFrames loaded (", role, "). animations=", names.size())
		if names.size() != ANIMS.size() * 2:
			ok = false
		for base in ANIMS.keys():
			for dir in ["right", "left"]:
				var n: String = "%s_%s" % [base, dir]
				if not sf.has_animation(n):
					print("  MISSING animation ", n)
					ok = false
					continue
				var nf := sf.get_frame_count(n)
				var speed := sf.get_animation_speed(n)
				var loop := sf.get_animation_loop(n)
				var sz := Vector2.ZERO
				for i in range(nf):
					var tex := sf.get_frame_texture(n, i)
					if tex == null:
						ok = false
						continue
					sz = tex.get_size()
					if sz != Vector2(96, 96):
						ok = false
				if nf != ANIMS[base][0] or speed <= 0.0 or loop != ANIMS[base][1] or sz != Vector2(96, 96):
					print("  BAD ", n, " frames=", nf, " fps=", speed, " loop=", loop, " frame=", sz)
					ok = false
				print("  ", n, " frames=", nf, " fps=", speed, " loop=", loop, " frame=", sz)
	print("RESULT: ", "OK" if ok else "BAD")
	quit(0 if ok else 1)
