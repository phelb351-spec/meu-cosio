extends SceneTree

# Captura 4 screenshots reais da v4 para comparação lado a lado com as fotos de referência do Project Zomboid!
var _out_dir: String = "/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/c60468bb-dcf0-4b20-9fae-8cd8c4ffe4c3"


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(_out_dir)
	var main_packed: PackedScene = load("res://scenes/main.tscn")
	if main_packed == null:
		push_error("Falha ao carregar res://scenes/main.tscn")
		quit(1)
		return

	var main_scene: Node = main_packed.instantiate()
	root.add_child(main_scene)
	current_scene = main_scene
	_run_captures.call_deferred(main_scene)


func _run_captures(main_scene: Node) -> void:
	await _wait_frames(8)

	var player: Node3D = main_scene.get_node_or_null("Player")
	var cam_rig: Node3D = main_scene.get_node_or_null("ZomboidCamera")

	if player and cam_rig:
		# 1. Início de jogo DENTRO da Casa Suburbana Mobiliada (sofá c/ almofadas, pia, estante c/ livros, TV c/ antena)
		player.global_position = Vector3(-9.8, 0.14, -4.4)
		cam_rig.target_zoom = 10.2
		cam_rig.camera.size = 10.2
		cam_rig.global_position = player.global_position + Vector3(0.2, 0.9, -0.1)
		await _wait_frames(10)
		await _save_shot("zomboid_v4_01_starting_house.png")

		# 2. Recriação direta de tg7l36.jpg & ic7sy0.jpg: garagem bege, hatchback vermelho 100% visível, casa c/ lama na base, pinheiro, piquenique e horta limpa!
		player.global_position = Vector3(-5.8, 0.05, -9.8)
		player._facing_dir = Vector3(-0.75, 0.0, -0.65).normalized()
		cam_rig.target_zoom = 13.0
		cam_rig.camera.size = 13.0
		cam_rig.global_position = Vector3(-7.0, 0.9, -6.4)
		await _wait_frames(10)
		await _save_shot("zomboid_v4_02_driveway_suburban.png")

		# 3. Rua principal de perto: asfalto anti-tiling limpo + carros lofted esculpidos + zumbis orgânicos sóbrios!
		player.global_position = Vector3(-4.6, 0.05, -17.0)
		player._facing_dir = Vector3(0.85, 0.0, -0.5).normalized()
		player.set_virtual_aim(true)
		cam_rig.target_zoom = 8.4
		cam_rig.camera.size = 8.4
		cam_rig.global_position = Vector3(-3.2, 0.9, -17.4)
		await _wait_frames(10)
		await _save_shot("zomboid_v4_03_street_cars_zombies.png")

		# 4. Noite Chuvosa Azulada (ksjf5s & 7c9y7g): Lanterna SpotLight3D, postes na calçada norte, van livre do toldo, neon OPEN e horda!
		player.set_virtual_aim(false)
		player.global_position = Vector3(-0.8, 0.05, -19.8)
		player._facing_dir = Vector3(0.65, 0.0, -0.75).normalized()
		main_scene.call("_on_weather_toggle")
		main_scene.call("_on_flashlight_toggled")
		cam_rig.target_zoom = 11.8
		cam_rig.camera.size = 11.8
		cam_rig.global_position = Vector3(1.6, 0.9, -22.0)
		await _wait_frames(12)
		await _save_shot("zomboid_v4_04_night_flashlight_neon.png")

	print("CAPTURES_DONE")
	quit(0)


func _wait_frames(count: int) -> void:
	for i in range(count):
		await process_frame


func _save_shot(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var full_path := _out_dir.path_join(filename)
	var err := img.save_png(full_path)
	if err != OK:
		push_error("Erro salvando %s: %d" % [full_path, err])
	else:
		print("SAVED: ", full_path)
