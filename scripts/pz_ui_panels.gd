class_name PZPanels
extends CanvasLayer

# Painel unificado estilo Project Zomboid (Corpo / Mochila / Criar & Base / Mapa / Rede & Chat)

signal chat_sent(mode: String, msg: String)
signal close_requested

var stats: SurvivalStats
var systems: PZSystems
var player: ZomboidPlayer
var active_vehicle_cb: Callable

var _root_panel: PanelContainer
var _tab_body: VBoxContainer
var _active_tab: String = "body"
var _chat_log: RichTextLabel
var _chat_input: LineEdit
var _chat_mode: String = "Falar"
var _map_ctrl: Control


func _init() -> void:
	layer = 18
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false


func setup(s: SurvivalStats, sys: PZSystems, p: ZomboidPlayer, get_car_cb: Callable) -> void:
	stats = s
	systems = sys
	player = p
	active_vehicle_cb = get_car_cb
	_build_shell()


func toggle_open(tab_name: String = "") -> void:
	if not tab_name.is_empty():
		_active_tab = tab_name
		visible = true
	else:
		visible = not visible
	if visible:
		_refresh_tab()


func append_chat(line: String) -> void:
	if is_instance_valid(_chat_log):
		_chat_log.append_text(line + "\n")


func _build_shell() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.02, 0.025, 0.02, 0.62)
	add_child(bg)

	_root_panel = PanelContainer.new()
	_root_panel.anchor_left = 0.08
	_root_panel.anchor_top = 0.08
	_root_panel.anchor_right = 0.92
	_root_panel.anchor_bottom = 0.92
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.082, 0.072, 0.96)
	sb.border_width_left = 2
	sb.border_width_top = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 2
	sb.border_color = Color(0.62, 0.22, 0.18, 0.95)
	sb.corner_radius_top_left = 8
	sb.corner_radius_top_right = 8
	sb.corner_radius_bottom_right = 8
	sb.corner_radius_bottom_left = 8
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	_root_panel.add_theme_stylebox_override("panel", sb)
	add_child(_root_panel)

	var main_v := VBoxContainer.new()
	main_v.add_theme_constant_override("separation", 10)
	_root_panel.add_child(main_v)

	# Barra de abas estilo PZ
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	main_v.add_child(tabs)

	for t in [
		["body", "CORPO"],
		["inv", "MOCHILA"],
		["craft", "CRIAR / BASE"],
		["car", "CARRO"],
		["map", "MAPA"],
		["net", "REDE / CHAT"],
	]:
		var b := _btn(t[1], false)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var tid: String = t[0]
		b.pressed.connect(func() -> void:
			_active_tab = tid
			_refresh_tab()
		)
		tabs.add_child(b)

	var close_b := _btn("X FECHAR", true)
	close_b.custom_minimum_size = Vector2(110, 38)
	close_b.pressed.connect(func() -> void:
		visible = false
		close_requested.emit()
	)
	tabs.add_child(close_b)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_v.add_child(scroll)

	_tab_body = VBoxContainer.new()
	_tab_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_body.add_theme_constant_override("separation", 8)
	scroll.add_child(_tab_body)


func _clear_body() -> void:
	for c in _tab_body.get_children():
		c.queue_free()


func _refresh_tab() -> void:
	_clear_body()
	match _active_tab:
		"body":
			_fill_body_tab()
		"inv":
			_fill_inventory_tab()
		"craft":
			_fill_craft_tab()
		"car":
			_fill_car_tab()
		"map":
			_fill_map_tab()
		"net":
			_fill_net_tab()


func _fill_body_tab() -> void:
	var summary := Label.new()
	summary.text = (
		"HP: %d  |  Fadiga: %d%%  |  Dor: %d  |  Temp: %.1f°C  |  Umidade: %d%%  |  Peso Corp.: %.1fkg\n"
		% [int(stats.health), int(stats.fatigue), int(stats.pain), stats.body_temp, int(stats.wetness), stats.weight_kg]
		+ "Estresse: %d  |  Tédio: %d  |  Náusea: %d  |  Erosão do Mundo: %.0f%%  |  Lanterna: %d%%"
		% [int(stats.stress), int(stats.boredom), int(stats.nausea), systems.erosion_pct, int(stats.flashlight_battery)]
	)
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary.add_theme_color_override("font_color", Color(0.92, 0.90, 0.80))
	_tab_body.add_child(summary)

	# Botões de descanso e exercício (#34, #96)
	var act_row := HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 8)
	_tab_body.add_child(act_row)
	for pair in [["DORMIR 4H", "sleep"], ["FLEXÕES", "pushups"], ["AGACHAM.", "squats"], ["ABDOMIN.", "situps"]]:
		var ab := _btn(pair[0], pair[1] == "sleep")
		ab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var kind: String = pair[1]
		ab.pressed.connect(func() -> void:
			if kind == "sleep":
				stats.sleep_rest()
			else:
				stats.do_exercise(kind)
			_refresh_tab()
		)
		act_row.add_child(ab)

	# Diagrama por parte do corpo (#26–#30)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 6)
	_tab_body.add_child(grid)

	for part in SurvivalStats.BODY_PARTS:
		var bp: Dictionary = stats.body_parts[part]
		var w_txt := "OK" if bp["wound"] == "none" else str(bp["wound"]).to_upper()
		if bp["bandaged"]:
			w_txt += " [SUJA]" if bp["dirty"] else " [ENF.]"
		if bp["splinted"]:
			w_txt += " [TALA]"
		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var lbl := Label.new()
		lbl.text = "%s: %s" % [part, w_txt]
		lbl.custom_minimum_size = Vector2(180, 0)
		lbl.add_theme_color_override("font_color", Color(0.72, 0.94, 0.64) if bp["wound"] == "none" else Color(0.98, 0.40, 0.34))
		row.add_child(lbl)

		var bt := _btn("Band.", false)
		bt.pressed.connect(func() -> void:
			stats.treat_part(part, "bandage")
			_refresh_tab()
		)
		row.add_child(bt)
		var bs := _btn("Cost.", false)
		bs.pressed.connect(func() -> void:
			stats.treat_part(part, "stitch")
			_refresh_tab()
		)
		row.add_child(bs)
		var bl := _btn("Tala", false)
		bl.pressed.connect(func() -> void:
			stats.treat_part(part, "splint")
			_refresh_tab()
		)
		row.add_child(bl)
		grid.add_child(row)

	var sk_lbl := Label.new()
	sk_lbl.text = "Skills — Carp: %d | Mira: %d | Força: %d | Fitness: %d | Med: %d | Mec: %d | Cul: %d | Agr: %d" % [
		int(stats.skills["carpentry"]), int(stats.skills["aiming"]), int(stats.skills["strength"]),
		int(stats.skills["fitness"]), int(stats.skills["medical"]), int(stats.skills["mechanics"]),
		int(stats.skills["cooking"]), int(stats.skills["farming"]),
	]
	sk_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sk_lbl.add_theme_color_override("font_color", Color(0.84, 0.88, 0.72))
	_tab_body.add_child(sk_lbl)


func _fill_inventory_tab() -> void:
	var header := Label.new()
	header.text = "Peso: %.1f / %.1f kg   |   Pente Pistola: %d/%d   |   Durab. Arma: %d%%" % [
		stats.get_carry_weight(), stats.get_max_carry_weight(),
		stats.pistol_mag, stats.pistol_max_mag, int(stats.weapon_durability),
	]
	header.add_theme_color_override("font_color", Color(0.94, 0.90, 0.76))
	_tab_body.add_child(header)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	_tab_body.add_child(grid)

	for item_id in stats.inventory:
		var qty := int(stats.inventory[item_id])
		if qty <= 0:
			continue
		var meta: Dictionary = SurvivalStats.ITEM_META.get(item_id, {"name": item_id, "w": 0.2})
		var b := _btn("%s (%d) — %.1fkg" % [meta["name"], qty, float(meta["w"]) * float(qty)], false)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var key: String = item_id
		b.pressed.connect(func() -> void:
			var car: ZomboidVehicle = active_vehicle_cb.call() if active_vehicle_cb.is_valid() else null
			stats.use_item(key, car)
			_refresh_tab()
		)
		grid.add_child(b)


func _fill_craft_tab() -> void:
	var recipes := [
		["Barricar Porta (1 Tábua + 1 Pregos)", "barricade"],
		["Desmontar Móvel (+2 Tábuas, +1 Pregos)", "disassemble"],
		["Rasgar Roupa (+2 Tecidos Rasgados)", "rip_clothes"],
		["Fazer Corda de Lençol (2 Tecidos)", "sheet_rope"],
		["Esterilizar Bandagem (Band + Álcool)", "sterilize"],
		["Fazer Tala Improvisada (Galho/Tábua)", "splint"],
		["Ferver Água Contaminada", "boil_water"],
		["Construir Coletor de Chuva (2 Tábuas)", "rain_collector"],
		["Coletar Água da Chuva (Contaminada)", "collect_rain"],
		["Criar Coquetel Molotov (Álcool + Tecido)", "molotov"],
		["Lançar Molotov na Frente!", "throw_molotov"],
		["Acender Fogueira", "campfire"],
		["Plantar / Regar / Colher Horta", "farm"],
		["Coletar na Mata (Foraging)", "forage"],
		["Limpar Sangue / Lixo (Alvejante)", "clean_bleach"],
		["Abrir / Fechar Cortinas da Casa", "curtains"],
		["Assistir TV Life & Living (+XP)", "watch_tv"],
		["Reivindicar Safehouse (Casa Inicial)", "safehouse"],
		["Enterrar / Remover Cadáveres", "bury_corpses"],
		["Pular Janela / Cerca Baixa", "window_jump"],
	]
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	_tab_body.add_child(grid)

	for r in recipes:
		var b := _btn(r[0], r[1] == "throw_molotov" or r[1] == "barricade")
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var aid: String = r[1]
		b.pressed.connect(func() -> void:
			systems.craft_or_action(aid)
			_refresh_tab()
		)
		grid.add_child(b)


func _fill_car_tab() -> void:
	var car: ZomboidVehicle = active_vehicle_cb.call() if active_vehicle_cb.is_valid() else null
	if car == null:
		var empty_l := Label.new()
		empty_l.text = "Aproxime-se ou entre em um veículo para ver a mecânica, fazer ligação direta (Hotwire), reparar peças ou sifonar gasolina!"
		empty_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_l.add_theme_color_override("font_color", Color(0.92, 0.88, 0.72))
		_tab_body.add_child(empty_l)
		return

	var key_txt := "COM CHAVE" if car.has_key else ("LIG. DIRETA OK" if car.hotwired else "SEM CHAVE (Hotwire!)")
	var hdr := Label.new()
	hdr.text = "%s   |   %s   |   Gasolina: %d%%   |   Alarme: %s" % [
		car.get_display_name(), key_txt, int(car.fuel), "ON" if car.alarm_active else "OFF"
	]
	hdr.add_theme_color_override("font_color", Color(0.96, 0.92, 0.76))
	_tab_body.add_child(hdr)

	var pgrid := GridContainer.new()
	pgrid.columns = 2
	pgrid.add_theme_constant_override("h_separation", 12)
	pgrid.add_theme_constant_override("v_separation", 6)
	_tab_body.add_child(pgrid)
	for pk in [["engine", "Motor"], ["battery", "Bateria"], ["tires", "Pneus"], ["brakes", "Freios"], ["hood", "Capô"], ["windshield", "Para-brisa"]]:
		var val := int(car.parts.get(pk[0], 100.0))
		var pl := Label.new()
		pl.text = "%s: %d%%" % [pk[1], val]
		pl.add_theme_color_override("font_color", Color(0.68, 0.92, 0.58) if val >= 65 else (Color(0.95, 0.76, 0.25) if val >= 35 else Color(0.96, 0.28, 0.22)))
		pgrid.add_child(pl)

	var agrid := GridContainer.new()
	agrid.columns = 2
	agrid.add_theme_constant_override("h_separation", 8)
	agrid.add_theme_constant_override("v_separation", 6)
	_tab_body.add_child(agrid)

	var b_hot := _btn("Ligação Direta (Hotwire)", not car.has_key and not car.hotwired)
	b_hot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_hot.pressed.connect(func() -> void:
		var res := car.try_hotwire(int(stats.skills.get("mechanics", 0)))
		stats.status_message.emit(str(res["msg"]))
		if res.get("alarm", false):
			systems.trigger_alarm(car.global_position)
		_refresh_tab()
	)
	agrid.add_child(b_hot)

	var b_siph := _btn("Sifonar Gasolina (+Galão)", false)
	b_siph.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_siph.pressed.connect(func() -> void:
		var got := car.siphon_fuel(35.0)
		if got > 5.0:
			stats.inventory["fuel"] = int(stats.inventory.get("fuel", 0)) + 1
			stats.status_message.emit("Sifonou %.0f%% -> +1 Galão Gasolina!" % got)
		else:
			stats.status_message.emit("Tanque vazio!")
		_refresh_tab()
	)
	agrid.add_child(b_siph)

	var b_rep := _btn("Reparar Motor (+28%)", false)
	b_rep.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_rep.pressed.connect(func() -> void:
		car.repair_part("engine", 28.0)
		car.repair_part("hood", 20.0)
		stats.add_xp("mechanics", 16.0)
		if has_node("/root/PZAudio"):
			get_node("/root/PZAudio").play_sfx("hammer", -6.0)
		stats.status_message.emit("Motor e capô reparados! (+Mecânica)")
		_refresh_tab()
	)
	agrid.add_child(b_rep)

	var b_tir := _btn("Reparar Pneus/Freios", false)
	b_tir.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_tir.pressed.connect(func() -> void:
		car.repair_part("tires", 30.0)
		car.repair_part("brakes", 30.0)
		stats.add_xp("mechanics", 12.0)
		stats.status_message.emit("Pneus e freios revisados!")
		_refresh_tab()
	)
	agrid.add_child(b_tir)

	var b_alm := _btn("Alarme / Sirene: " + ("ON" if car.alarm_active else "OFF"), false)
	b_alm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_alm.pressed.connect(func() -> void:
		var on := car.toggle_alarm()
		if on:
			systems.trigger_alarm(car.global_position)
		else:
			systems.alarm_timer = 0.0
		_refresh_tab()
	)
	agrid.add_child(b_alm)

	var b_cru := _btn("Piloto Automático: " + ("ON" if car.cruise_control else "OFF"), false)
	b_cru.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_cru.pressed.connect(func() -> void:
		var on := car.toggle_cruise()
		stats.status_message.emit("Piloto Automático: " + ("ON" if on else "OFF"))
		_refresh_tab()
	)
	agrid.add_child(b_cru)


func _fill_map_tab() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_tab_body.add_child(row)
	for mspec in [["MARCAR BASE", "BASE", Color(0.24, 0.78, 0.30)], ["MARCAR LOOT", "LOOT", Color(0.92, 0.76, 0.20)], ["MARCAR PERIGO", "PERIGO", Color(0.92, 0.22, 0.18)], ["MARCAR CARRO", "CARRO", Color(0.28, 0.56, 0.94)]]:
		var mb := _btn(mspec[0], false)
		mb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var lbl_m: String = mspec[1]
		var col_m: Color = mspec[2]
		mb.pressed.connect(func() -> void:
			if has_node("/root/PZConfig"):
				get_node("/root/PZConfig").add_map_marker(Vector2(player.global_position.x, player.global_position.z), lbl_m, col_m)
			_refresh_tab()
		)
		row.add_child(mb)

	# Mapa visual em pergaminho ampliado estilo Project Zomboid!
	var big_map := ZomboidMinimap.new()
	big_map.custom_minimum_size = Vector2(0, 260)
	big_map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	big_map.world_span = 68.0
	big_map.update_radar(player.global_position, player._facing_dir, [], [])
	_tab_body.add_child(big_map)

	var list_lbl := Label.new()
	var lines := "Anotações:\n"
	if has_node("/root/PZConfig"):
		var markers: Array = get_node("/root/PZConfig").map_markers
		if markers.is_empty():
			lines += "• Nenhum marcador ainda (toque nos botões acima para anotar sua posição)."
		else:
			for mk in markers:
				var p2: Vector2 = mk["pos"]
				lines += "• [%s] em (%.0f, %.0f)\n" % [mk["label"], p2.x, p2.y]
	list_lbl.text = lines
	list_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	list_lbl.add_theme_color_override("font_color", Color(0.92, 0.88, 0.74))
	_tab_body.add_child(list_lbl)


func _fill_net_tab() -> void:
	var info := Label.new()
	var summary := "OFFLINE"
	if has_node("/root/NetManager"):
		summary = get_node("/root/NetManager").get_connection_summary()
	var sh := "Reivindicada" if (has_node("/root/PZConfig") and get_node("/root/PZConfig").safehouse_claimed) else "Livre"
	info.text = "Rede: %s   |   Safehouse: %s" % [summary, sh]
	info.add_theme_color_override("font_color", Color(0.72, 0.94, 0.64))
	_tab_body.add_child(info)

	_chat_log = RichTextLabel.new()
	_chat_log.custom_minimum_size = Vector2(0, 180)
	_chat_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_chat_log.text = "[Sistema] Use Sussurrar / Falar / Gritar no chat local ou rádio.\n"
	_tab_body.add_child(_chat_log)

	var chat_row := HBoxContainer.new()
	chat_row.add_theme_constant_override("separation", 8)
	_tab_body.add_child(chat_row)

	var mode_btn := _btn(_chat_mode, false)
	mode_btn.pressed.connect(func() -> void:
		if _chat_mode == "Falar":
			_chat_mode = "Sussurrar"
		elif _chat_mode == "Sussurrar":
			_chat_mode = "Gritar"
		else:
			_chat_mode = "Falar"
		mode_btn.text = _chat_mode
	)
	chat_row.add_child(mode_btn)

	_chat_input = LineEdit.new()
	_chat_input.placeholder_text = "Digite sua mensagem..."
	_chat_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chat_row.add_child(_chat_input)

	var send_btn := _btn("ENVIAR", true)
	send_btn.pressed.connect(func() -> void:
		var txt := _chat_input.text.strip_edges()
		if not txt.is_empty():
			append_chat("[%s] Você: %s" % [_chat_mode, txt])
			chat_sent.emit(_chat_mode, txt)
			_chat_input.text = ""
	)
	chat_row.add_child(send_btn)


func _btn(txt: String, primary: bool) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(0, 38)
	b.add_theme_font_size_override("font_size", 13)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.54, 0.16, 0.14, 0.94) if primary else Color(0.14, 0.17, 0.14, 0.94)
	sb.border_width_left = 2
	sb.border_color = Color(0.95, 0.42, 0.30) if primary else Color(0.42, 0.50, 0.40)
	sb.corner_radius_top_left = 4
	sb.corner_radius_top_right = 4
	sb.corner_radius_bottom_right = 4
	sb.corner_radius_bottom_left = 4
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_color_override("font_color", Color(0.96, 0.95, 0.90))
	return b
