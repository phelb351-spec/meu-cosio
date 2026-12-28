extends Control

const WEATHER_LABELS := [
	"Manhã Nublada",
	"Entardecer (18:00)",
	"Noite Chuvosa (22:15)",
	"Apagão Total (Sem Luz)",
]

var _weather_idx: int = 0
var _spawn_outside: bool = false

var _btn_weather: Button
var _btn_spawn: Button
var _controls_overlay: PanelContainer
var _mp_overlay: PanelContainer
var _sandbox_overlay: PanelContainer
var _mp_name_edit: LineEdit
var _mp_ip_edit: LineEdit
var _mp_port_edit: LineEdit
var _mp_status_lbl: Label


func _ready() -> void:
	get_tree().paused = false
	_weather_idx = int(get_tree().get_meta("start_weather", 0)) % WEATHER_LABELS.size()
	_spawn_outside = bool(get_tree().get_meta("spawn_outside", false))
	_build_ui()
	if has_node("/root/NetManager"):
		var nm := get_node("/root/NetManager")
		nm.status_changed.connect(_on_net_status)
		nm.peer_joined.connect(func(_id: int, nick: String) -> void:
			_on_net_status("%s entrou na sala! Clique em INICIAR PARTIDA." % nick, false)
		)


func _build_ui() -> void:
	anchor_right = 1.0
	anchor_bottom = 1.0

	# Fundo atmosférico sombrio estilo Project Zomboid
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.055, 0.068, 0.060, 1.0)
	add_child(bg)

	# Faixa lateral esquerda translúcida (estilo menu clássico do PZ)
	var left_shade := ColorRect.new()
	left_shade.anchor_left = 0.0
	left_shade.anchor_top = 0.0
	left_shade.anchor_right = 0.48
	left_shade.anchor_bottom = 1.0
	left_shade.color = Color(0.02, 0.025, 0.022, 0.82)
	add_child(left_shade)

	# Detalhe decorativo à direita (silhueta atmosférica / informações do sobrevivente)
	var right_card := PanelContainer.new()
	right_card.anchor_left = 0.56
	right_card.anchor_top = 0.22
	right_card.anchor_right = 0.94
	right_card.anchor_bottom = 0.80
	var card_sb := StyleBoxFlat.new()
	card_sb.bg_color = Color(0.08, 0.095, 0.085, 0.72)
	card_sb.border_width_left = 2
	card_sb.border_width_top = 2
	card_sb.border_width_right = 2
	card_sb.border_width_bottom = 2
	card_sb.border_color = Color(0.46, 0.14, 0.12, 0.78)
	card_sb.corner_radius_top_left = 8
	card_sb.corner_radius_top_right = 8
	card_sb.corner_radius_bottom_right = 8
	card_sb.corner_radius_bottom_left = 8
	card_sb.content_margin_left = 24
	card_sb.content_margin_right = 24
	card_sb.content_margin_top = 22
	card_sb.content_margin_bottom = 22
	right_card.add_theme_stylebox_override("panel", card_sb)
	add_child(right_card)

	var rvbox := VBoxContainer.new()
	rvbox.add_theme_constant_override("separation", 12)
	right_card.add_child(rvbox)

	var quote_lbl := Label.new()
	quote_lbl.text = "ESTA É A HISTÓRIA DE COMO VOCÊ MORREU."
	quote_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	quote_lbl.add_theme_font_size_override("font_size", 22)
	quote_lbl.add_theme_color_override("font_color", Color(0.88, 0.24, 0.20))
	rvbox.add_child(quote_lbl)

	var sep := HSeparator.new()
	rvbox.add_child(sep)

	var tips := Label.new()
	tips.text = (
		"• NOVO v10: Áudio procedural completo (passos, tiro, impacto, chuva, trovão, alarme, helicóptero e susto!).\n"
		+ "• SAÚDE & CORPO: 12 partes do corpo, bandagem suja, costura, tala, dor, febre, fadiga, sono/pesadelo, exercício e skills/XP.\n"
		+ "• BASE & SOBREVIVÊNCIA: Barricada, desmontar móvel, corda de lençol, coletor de chuva, ferver água, horta, molotov/fogueira, TV/VHS e Safehouse.\n"
		+ "• SANDBOX & CO-OP LAN: Profissões, traços, Sprinters, Multi-Hit e Multiplayer ENet Wi-Fi!"
	)
	tips.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tips.add_theme_font_size_override("font_size", 15)
	tips.add_theme_color_override("font_color", Color(0.84, 0.86, 0.80))
	rvbox.add_child(tips)

	# Coluna principal do menu à esquerda
	var margin := MarginContainer.new()
	margin.anchor_left = 0.0
	margin.anchor_top = 0.0
	margin.anchor_right = 0.46
	margin.anchor_bottom = 1.0
	margin.add_theme_constant_override("margin_left", 42)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_bottom", 22)
	add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 9)
	margin.add_child(vbox)

	var title := Label.new()
	title.text = "MEU COSIO"
	title.add_theme_font_size_override("font_size", 44)
	title.add_theme_color_override("font_color", Color(0.95, 0.94, 0.88))
	vbox.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "SOBREVIVÊNCIA ISOMÉTRICA 3D • KENTUCKY"
	subtitle.add_theme_font_size_override("font_size", 14)
	subtitle.add_theme_color_override("font_color", Color(0.76, 0.24, 0.20))
	vbox.add_child(subtitle)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 10)
	vbox.add_child(spacer)

	var btn_play := _make_menu_button("SOBREVIVER (SOLO)", true)
	btn_play.pressed.connect(func() -> void:
		if has_node("/root/NetManager"):
			get_node("/root/NetManager").leave_game()
		_on_play_pressed()
	)
	vbox.add_child(btn_play)

	var btn_mp := _make_menu_button("MULTIPLAYER (CO-OP LAN)", false)
	btn_mp.pressed.connect(func() -> void: _mp_overlay.visible = true)
	vbox.add_child(btn_mp)

	var btn_sb := _make_menu_button("PERSONAGEM & SANDBOX", false)
	btn_sb.pressed.connect(func() -> void:
		if is_instance_valid(_sandbox_overlay):
			_sandbox_overlay.visible = true
	)
	vbox.add_child(btn_sb)

	_btn_weather = _make_menu_button("", false)
	_btn_weather.pressed.connect(_on_cycle_weather)
	vbox.add_child(_btn_weather)

	_btn_spawn = _make_menu_button("", false)
	_btn_spawn.pressed.connect(_on_toggle_spawn)
	vbox.add_child(_btn_spawn)

	var btn_controls := _make_menu_button("CONTROLES E DICAS", false)
	btn_controls.pressed.connect(func() -> void: _controls_overlay.visible = true)
	vbox.add_child(btn_controls)

	var btn_quit := _make_menu_button("SAIR", false)
	btn_quit.pressed.connect(func() -> void: get_tree().quit())
	vbox.add_child(btn_quit)

	var flex := Control.new()
	flex.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(flex)

	var ver := Label.new()
	ver.text = "v10 • 100 Sistemas PZ • Android / PC Co-op"
	ver.add_theme_font_size_override("font_size", 13)
	ver.add_theme_color_override("font_color", Color(0.55, 0.58, 0.52))
	vbox.add_child(ver)

	_refresh_option_labels()
	_build_controls_overlay()
	_build_multiplayer_overlay()
	_build_sandbox_overlay()


func _make_menu_button(label_text: String, primary: bool) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(0, 56 if primary else 48)
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.add_theme_font_size_override("font_size", 21 if primary else 17)

	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.56, 0.14, 0.12, 0.94) if primary else Color(0.13, 0.15, 0.13, 0.92)
	normal.border_width_left = 4
	normal.border_color = Color(0.95, 0.42, 0.32) if primary else Color(0.45, 0.50, 0.42)
	normal.corner_radius_top_left = 5
	normal.corner_radius_top_right = 5
	normal.corner_radius_bottom_right = 5
	normal.corner_radius_bottom_left = 5
	normal.content_margin_left = 18
	normal.content_margin_right = 14

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.70, 0.18, 0.15, 1.0) if primary else Color(0.20, 0.23, 0.20, 0.98)

	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.44, 0.10, 0.09, 1.0) if primary else Color(0.10, 0.12, 0.10, 1.0)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", hover)
	btn.add_theme_color_override("font_color", Color(0.97, 0.96, 0.92))
	return btn


func _build_controls_overlay() -> void:
	_controls_overlay = PanelContainer.new()
	_controls_overlay.visible = false
	_controls_overlay.anchor_left = 0.18
	_controls_overlay.anchor_top = 0.12
	_controls_overlay.anchor_right = 0.82
	_controls_overlay.anchor_bottom = 0.88

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.075, 0.065, 0.97)
	sb.border_width_left = 2
	sb.border_width_top = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 2
	sb.border_color = Color(0.68, 0.20, 0.16)
	sb.corner_radius_top_left = 8
	sb.corner_radius_top_right = 8
	sb.corner_radius_bottom_right = 8
	sb.corner_radius_bottom_left = 8
	sb.content_margin_left = 28
	sb.content_margin_right = 28
	sb.content_margin_top = 24
	sb.content_margin_bottom = 24
	_controls_overlay.add_theme_stylebox_override("panel", sb)
	add_child(_controls_overlay)

	var cvbox := VBoxContainer.new()
	cvbox.add_theme_constant_override("separation", 14)
	_controls_overlay.add_child(cvbox)

	var h := Label.new()
	h.text = "CONTROLES (CELULAR E PC)"
	h.add_theme_font_size_override("font_size", 24)
	h.add_theme_color_override("font_color", Color(0.95, 0.88, 0.72))
	cvbox.add_child(h)

	var body := Label.new()
	body.text = (
		"CELULAR (TOUCH):\n"
		+ "  • Joystick esquerdo: mover o sobrevivente ou virar o carro.\n"
		+ "  • Botão [E] central: aparece perto de portas, carros, gerador, interruptor e loot.\n"
		+ "  • Lado direito: Atacar, Empurrar, Mirar, Correr, Agachar e Sentar.\n"
		+ "  • Topo esquerdo: trocar Arma, Roupa, Câmera, Clima e Lanterna.\n"
		+ "  • Botão MENU: pausar, ir para a rua ou voltar ao menu principal.\n\n"
		+ "TECLADO / MOUSE:\n"
		+ "  • WASD: mover  |  Shift: correr  |  C: agachar  |  G: sentar\n"
		+ "  • E: interagir (portas/carros/loot)  |  T: lanterna  |  ESC: menu de pausa"
	)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", 16)
	body.add_theme_color_override("font_color", Color(0.88, 0.90, 0.85))
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cvbox.add_child(body)

	var close_btn := _make_menu_button("FECHAR", true)
	close_btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	close_btn.pressed.connect(func() -> void: _controls_overlay.visible = false)
	cvbox.add_child(close_btn)


func _refresh_option_labels() -> void:
	_btn_weather.text = "CLIMA: " + WEATHER_LABELS[_weather_idx]
	_btn_spawn.text = "INÍCIO: " + ("Na Rua (Fora da Casa)" if _spawn_outside else "Dentro da Casa Inicial")


func _on_cycle_weather() -> void:
	_weather_idx = (_weather_idx + 1) % WEATHER_LABELS.size()
	_refresh_option_labels()


func _on_toggle_spawn() -> void:
	_spawn_outside = not _spawn_outside
	_refresh_option_labels()


func _on_play_pressed() -> void:
	get_tree().set_meta("start_weather", _weather_idx)
	get_tree().set_meta("spawn_outside", _spawn_outside)
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func _on_net_status(msg: String, is_err: bool) -> void:
	if is_instance_valid(_mp_status_lbl):
		_mp_status_lbl.text = msg
		_mp_status_lbl.add_theme_color_override(
			"font_color",
			Color(0.95, 0.36, 0.32) if is_err else Color(0.68, 0.92, 0.62)
		)


func _build_multiplayer_overlay() -> void:
	_mp_overlay = PanelContainer.new()
	_mp_overlay.visible = false
	_mp_overlay.anchor_left = 0.20
	_mp_overlay.anchor_top = 0.12
	_mp_overlay.anchor_right = 0.80
	_mp_overlay.anchor_bottom = 0.88

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.075, 0.065, 0.97)
	sb.border_width_left = 2
	sb.border_width_top = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 2
	sb.border_color = Color(0.68, 0.20, 0.16)
	sb.corner_radius_top_left = 8
	sb.corner_radius_top_right = 8
	sb.corner_radius_bottom_right = 8
	sb.corner_radius_bottom_left = 8
	sb.content_margin_left = 26
	sb.content_margin_right = 26
	sb.content_margin_top = 22
	sb.content_margin_bottom = 22
	_mp_overlay.add_theme_stylebox_override("panel", sb)
	add_child(_mp_overlay)

	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 10)
	_mp_overlay.add_child(mv)

	var h := Label.new()
	h.text = "MULTIPLAYER CO-OP (LAN / WI-FI / IP)"
	h.add_theme_font_size_override("font_size", 22)
	h.add_theme_color_override("font_color", Color(0.95, 0.88, 0.72))
	mv.add_child(h)

	var row_name := HBoxContainer.new()
	row_name.add_theme_constant_override("separation", 10)
	mv.add_child(row_name)
	var ln := Label.new()
	ln.text = "Seu Nome:"
	ln.custom_minimum_size = Vector2(120, 0)
	row_name.add_child(ln)
	_mp_name_edit = LineEdit.new()
	_mp_name_edit.text = "Sobrevivente"
	_mp_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row_name.add_child(_mp_name_edit)

	var row_ip := HBoxContainer.new()
	row_ip.add_theme_constant_override("separation", 10)
	mv.add_child(row_ip)
	var li := Label.new()
	li.text = "IP / Porta:"
	li.custom_minimum_size = Vector2(120, 0)
	row_ip.add_child(li)
	_mp_ip_edit = LineEdit.new()
	_mp_ip_edit.text = "192.168.1.10"
	_mp_ip_edit.placeholder_text = "IP do Host"
	_mp_ip_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row_ip.add_child(_mp_ip_edit)
	_mp_port_edit = LineEdit.new()
	_mp_port_edit.text = "7777"
	_mp_port_edit.custom_minimum_size = Vector2(90, 0)
	row_ip.add_child(_mp_port_edit)

	var ip_hint := Label.new()
	var my_ip := "127.0.0.1"
	if has_node("/root/NetManager"):
		my_ip = get_node("/root/NetManager").get_local_ips()[0]
	ip_hint.text = "Seu IP local nesta rede: %s (passe este IP para seu amigo entrar)" % my_ip
	ip_hint.add_theme_font_size_override("font_size", 13)
	ip_hint.add_theme_color_override("font_color", Color(0.76, 0.80, 0.72))
	mv.add_child(ip_hint)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 12)
	mv.add_child(btn_row)

	var btn_host := _make_menu_button("CRIAR SALA (HOST)", true)
	btn_host.alignment = HORIZONTAL_ALIGNMENT_CENTER
	btn_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_host.pressed.connect(func() -> void:
		var port := int(_mp_port_edit.text) if _mp_port_edit.text.is_valid_int() else 7777
		if has_node("/root/NetManager"):
			var err: int = get_node("/root/NetManager").host_game(port, _mp_name_edit.text)
			if err == OK:
				_on_play_pressed()
	)
	btn_row.add_child(btn_host)

	var btn_join := _make_menu_button("ENTRAR NA SALA", false)
	btn_join.alignment = HORIZONTAL_ALIGNMENT_CENTER
	btn_join.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_join.pressed.connect(func() -> void:
		var port := int(_mp_port_edit.text) if _mp_port_edit.text.is_valid_int() else 7777
		if has_node("/root/NetManager"):
			var err: int = get_node("/root/NetManager").join_game(_mp_ip_edit.text, port, _mp_name_edit.text)
			if err == OK:
				_on_play_pressed()
	)
	btn_row.add_child(btn_join)

	_mp_status_lbl = Label.new()
	_mp_status_lbl.text = "Conecte os celulares ou PCs no mesmo Wi-Fi (ou use Radmin/ZeroTier/hotspot)."
	_mp_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mp_status_lbl.add_theme_font_size_override("font_size", 14)
	_mp_status_lbl.add_theme_color_override("font_color", Color(0.82, 0.84, 0.78))
	mv.add_child(_mp_status_lbl)

	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mv.add_child(sp)

	var close_btn := _make_menu_button("VOLTAR", false)
	close_btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	close_btn.pressed.connect(func() -> void: _mp_overlay.visible = false)
	mv.add_child(close_btn)


func _build_sandbox_overlay() -> void:
	_sandbox_overlay = PanelContainer.new()
	_sandbox_overlay.visible = false
	_sandbox_overlay.anchor_left = 0.14
	_sandbox_overlay.anchor_top = 0.08
	_sandbox_overlay.anchor_right = 0.86
	_sandbox_overlay.anchor_bottom = 0.92
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.075, 0.065, 0.97)
	sb.border_width_left = 2
	sb.border_width_top = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 2
	sb.border_color = Color(0.68, 0.20, 0.16)
	sb.corner_radius_top_left = 8
	sb.corner_radius_top_right = 8
	sb.corner_radius_bottom_right = 8
	sb.corner_radius_bottom_left = 8
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 18
	sb.content_margin_bottom = 18
	_sandbox_overlay.add_theme_stylebox_override("panel", sb)
	add_child(_sandbox_overlay)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_sandbox_overlay.add_child(v)

	var title := Label.new()
	title.text = "PERSONAGEM, TRAÇOS & SANDBOX"
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(0.95, 0.88, 0.72))
	v.add_child(title)

	var pts_lbl := Label.new()
	pts_lbl.add_theme_color_override("font_color", Color(0.72, 0.94, 0.64))
	v.add_child(pts_lbl)

	if not has_node("/root/PZConfig"):
		return
	var cfg := get_node("/root/PZConfig")

	var prof_btn := _make_menu_button("", false)
	var refresh_all := func() -> void:
		prof_btn.text = "PROFISSÃO: %s — %s" % [cfg.profession, cfg.PROFESSIONS[cfg.profession]["desc"]]
		pts_lbl.text = "Pontos de Traço: %d   |   Traços ativos: %s" % [
			cfg.get_trait_points(),
			"Nenhum" if cfg.active_traits.is_empty() else ", ".join(cfg.active_traits),
		]
	prof_btn.pressed.connect(func() -> void:
		var keys: Array = cfg.PROFESSIONS.keys()
		var idx := (keys.find(cfg.profession) + 1) % keys.size()
		cfg.profession = keys[idx]
		refresh_all.call()
	)
	v.add_child(prof_btn)

	var tg := GridContainer.new()
	tg.columns = 2
	tg.add_theme_constant_override("h_separation", 8)
	tg.add_theme_constant_override("v_separation", 6)
	v.add_child(tg)
	for tname in cfg.TRAITS.keys():
		var td: Dictionary = cfg.TRAITS[tname]
		var tb := _make_menu_button("%s (%+d): %s" % [tname, -int(td["cost"]), td["desc"]], false)
		tb.custom_minimum_size = Vector2(0, 38)
		tb.add_theme_font_size_override("font_size", 13)
		var tn: String = tname
		tb.pressed.connect(func() -> void:
			cfg.toggle_trait(tn)
			refresh_all.call()
		)
		tg.add_child(tb)

	# Opções Sandbox (#99)
	var sg := GridContainer.new()
	sg.columns = 2
	sg.add_theme_constant_override("h_separation", 8)
	sg.add_theme_constant_override("v_separation", 6)
	v.add_child(sg)

	var b_mh := _make_menu_button("Multi-Hit: ON", false)
	b_mh.custom_minimum_size = Vector2(0, 38)
	b_mh.add_theme_font_size_override("font_size", 13)
	b_mh.pressed.connect(func() -> void:
		cfg.sandbox["multi_hit"] = not bool(cfg.sandbox["multi_hit"])
		b_mh.text = "Multi-Hit: " + ("ON" if bool(cfg.sandbox["multi_hit"]) else "OFF")
	)
	sg.add_child(b_mh)

	var b_spr := _make_menu_button("Sprinters: 12%", false)
	b_spr.custom_minimum_size = Vector2(0, 38)
	b_spr.add_theme_font_size_override("font_size", 13)
	b_spr.pressed.connect(func() -> void:
		var cur := float(cfg.sandbox["sprinters_chance"])
		cur = 0.0 if cur > 0.3 else (0.50 if cur > 0.05 else 0.12)
		cfg.sandbox["sprinters_chance"] = cur
		b_spr.text = "Sprinters: %d%%" % int(cur * 100.0)
	)
	sg.add_child(b_spr)

	var b_inf := _make_menu_button("Infecção: Só Mordida", false)
	b_inf.custom_minimum_size = Vector2(0, 38)
	b_inf.add_theme_font_size_override("font_size", 13)
	b_inf.pressed.connect(func() -> void:
		var m := str(cfg.sandbox["infection_mode"])
		m = "all_wounds" if m == "bite_only" else ("none" if m == "all_wounds" else "bite_only")
		cfg.sandbox["infection_mode"] = m
		b_inf.text = "Infecção: " + ("Só Mordida" if m == "bite_only" else ("Todos Ferim." if m == "all_wounds" else "Desativada"))
	)
	sg.add_child(b_inf)

	var b_heli := _make_menu_button("Helicóptero: ON", false)
	b_heli.custom_minimum_size = Vector2(0, 38)
	b_heli.add_theme_font_size_override("font_size", 13)
	b_heli.pressed.connect(func() -> void:
		cfg.sandbox["helicopter_event"] = not bool(cfg.sandbox["helicopter_event"])
		b_heli.text = "Helicóptero: " + ("ON" if bool(cfg.sandbox["helicopter_event"]) else "OFF")
	)
	sg.add_child(b_heli)

	refresh_all.call()

	var close_btn := _make_menu_button("SALVAR E VOLTAR", true)
	close_btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	close_btn.pressed.connect(func() -> void: _sandbox_overlay.visible = false)
	v.add_child(close_btn)
