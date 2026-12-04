extends Node3D
## Plays the first animation found under this node in a loop (used for Drosselmeyer's idle).

func _ready() -> void:
	var ap := find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap == null or ap.get_animation_list().is_empty():
		return
	var anim_name: StringName = ap.get_animation_list()[0]
	var anim := ap.get_animation(anim_name)
	if anim:
		anim.loop_mode = Animation.LOOP_LINEAR
	ap.play(anim_name)
