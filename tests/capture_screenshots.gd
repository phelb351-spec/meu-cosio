extends SceneTree

# Captura 5 screenshots reais da v5 para auditoria lado a lado contra jqahrr.jpg, ndfhdb.jpg, 89zxyi.png e ksjf5s.jpg!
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
	var hud: Node = main_scene.get_node_or_null("TouchControls")

	if player and cam_rig:
		var cm: ZomboidCharacterModel = player.character_model

		# 1. RECRIAÇÃO 1:1 jqahrr.jpg: Interior da casa à noite (civil camisa branca + calça escura, sem mochila, desarmado)
		cm.outfit = ZomboidCharacterModel.OutfitPreset.CIVILIAN
		cm.show_backpack = false
		cm.weapon_type = ZomboidCharacterModel.WeaponType.UNARMED
		main_scene.call("set_weather_mode", 2) # RAINY_NIGHT_FOG (22:15 com luz da rede ON)
		if hud:
			hud.toast_panel.visible = false
			hud.set_weapon_label("Desarmado")
		player.global_position = Vector3(-10.85, 0.14, -4.35)
		player._facing_dir = Vector3(0.7, 0.0, 0.7).normalized()
		cam_rig.target_zoom = 8.6
		cam_rig.camera.size = 8.6
		cam_rig.global_position = Vector3(-10.55, 0.9, -4.45)
		await _wait_frames(14)
		await _save_shot("zomboid_v5_01_interior_lit_night.png")

		# 2. APAGÃO / SEM LUZ DENTRO DA CASA + LANTERNA REAL! (23:45 BLACKOUT_NIGHT)
		main_scene.call("set_weather_mode", 3) # BLACKOUT_NIGHT (sem luz, TV apagada!)
		main_scene.call("_on_flashlight_toggled") # Liga lanterna do jogador!
		if hud:
			hud.toast_panel.visible = false
		player._facing_dir = Vector3(0.65, 0.0, -0.75).normalized()
		await _wait_frames(12)
		await _save_shot("zomboid_v5_02_interior_blackout_flashlight.png")

		# 3. RECRIAÇÃO 1:1 ndfhdb.jpg (18:00): Casa 2 andares taupe em L, garagem porta verde, janelas PZ, cerca cedro, SUVs!
		cm.outfit = ZomboidCharacterModel.OutfitPreset.SURVIVOR
		cm.show_backpack = true
		cm.weapon_type = ZomboidCharacterModel.WeaponType.UNARMED
		main_scene.call("_on_flashlight_toggled") # Desliga lanterna para o entardecer
		main_scene.call("set_weather_mode", 1) # GOLDEN_DUSK (18:00 natural!)
		if hud:
			hud.toast_panel.visible = false
			hud.set_weapon_label("Desarmado")
		player.global_position = Vector3(-11.4, 0.05, 24.5)
		player._facing_dir = Vector3(0.7, 0.0, 0.7).normalized()
		cam_rig.target_zoom = 16.0
		cam_rig.camera.size = 16.0
		cam_rig.global_position = Vector3(-11.8, 0.9, 21.8)
		await _wait_frames(14)
		await _save_shot("zomboid_v5_03_dusk_1800_suburban.png")

		# 4. RECRIAÇÃO 1:1 89zxyi.png (14:40): Cruzamento 4 vias, Muscle Car Dourado curvo com para-brisa trincado + pistola silenciada!
		cm.outfit = ZomboidCharacterModel.OutfitPreset.SURVIVOR
		cm.show_backpack = true
		cm.weapon_type = ZomboidCharacterModel.WeaponType.PISTOL_SUPPRESSED
		main_scene.call("set_weather_mode", 0) # MORNING_OVERCAST (14:40!)
		if hud:
			hud.toast_panel.visible = false
			hud.set_weapon_label("Pistola")
		player.global_position = Vector3(28.08, 0.05, -20.15)
		player._using_touch_ui = true
		player._facing_dir = Vector3(-0.78, 0.0, 0.62).normalized()
		player.set_virtual_aim(true)
		cam_rig.target_zoom = 6.5
		cam_rig.camera.size = 6.5
		cam_rig.global_position = Vector3(26.9, 0.9, -20.55)
		await _wait_frames(12)
		if hud:
			hud.context_btn.visible = false
		await _save_shot("zomboid_v5_04_crosswalk_muscle_car.png")

		# 5. APAGÃO / SEM LUZ NA RUA CHUVOSA COM LANTERNA ILUMINANDO OS ZUMBIS & VIATURA! (23:45 BLACKOUT_NIGHT)
		player.set_virtual_aim(false)
		cm.weapon_type = ZomboidCharacterModel.WeaponType.BASEBALL_BAT
		main_scene.call("set_weather_mode", 3) # BLACKOUT_NIGHT (postes e neon 100% MORTOS!)
		main_scene.call("_on_flashlight_toggled") # Liga lanterna na rua escura!
		if hud:
			hud.toast_panel.visible = false
			hud.set_weapon_label("Taco")
		player.global_position = Vector3(-4.2, 0.05, -17.6)
		player._facing_dir = Vector3(0.95, 0.0, -0.25).normalized()
		cam_rig.target_zoom = 10.4
		cam_rig.camera.size = 10.4
		cam_rig.global_position = Vector3(-1.4, 0.9, -17.8)
		await _wait_frames(14)
		await _save_shot("zomboid_v5_05_blackout_street_flashlight.png")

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
