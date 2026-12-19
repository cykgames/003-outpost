class_name GameOver
extends PanelContainer


@onready var anim_player := $AnimationPlayer as AnimationPlayer


# Note that the parent node MUST have its process mode set to "Always"
# in order for this node to keep processing after we pause the tree
func enable(value: bool) -> void:
	Global.is_gameover = value
	get_tree().paused = value
	visible = value
	anim_player.play("show" if value else "RESET")
	# Audio layer only: game-over sting on defeat (Music autoload, no-op in
	# headless). Gameplay untouched.
	if value:
		var mm := get_node_or_null("/root/Music")
		if mm != null and mm.has_method("play_game_over"):
			mm.call("play_game_over")


func _on_retry_pressed() -> void:
	enable(false)
	# Honor the map chosen in the menu; empty selection falls back to template.
	Scenes.change_scene(Scenes.selected_map if Scenes.selected_map != "" \
			else Scenes.MAP_TEMPLATE)


func _on_exit_pressed() -> void:
	enable(false)
	Scenes.change_scene(Scenes.MAIN_MENU)
