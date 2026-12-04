extends Control
## Shown while the main scene loads. On a first launch the GPU driver compiles every shader,
## which can take a while, so say so instead of leaving a dead window.


func _ready() -> void:
	print("boot screen at ", Time.get_ticks_msec(), " ms")
	# Let the message reach the screen before the load blocks the main thread
	for i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_tree().change_scene_to_file("res://scenes/main.tscn")
