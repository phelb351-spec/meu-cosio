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


func _ready() -> void:
	get_tree().paused = false
	_weather_idx = int(get_tree().get_meta("start_weather", 0)) % WEATHER_LABELS.size()
	_spawn_outside = bool(get_tree().get_meta("spawn_outside", false))
	_build_ui()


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
	right_card.anchor_top = 0.24
	right_card.anchor_right = 0.94
	right_card.anchor_bottom = 0.78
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
		"• Saia da casa pela porta aberta à direita (sobre o capacho).\n"
		+ "• Toque no botão [E] quando aparecer na tela para abrir/fechar portas, entrar em carros, ligar o gerador ou saquear.\n"
		+ "• Use o botão MENU no topo da tela para pausar, destravar ou voltar aqui a qualquer momento.\n"
		+ "• No Apagão, use a Lanterna ou ligue o Gerador portátil no quintal!"
	)
	tips.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tips.add_theme_font_size_override("font_size", 16)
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
	margin.add_theme_constant_override("margin_top", 36)
	margin.add_theme_constant_override("margin_bottom", 28)
	add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	margin.add_child(vbox)

	var title := Label.new()
	title.text = "MEU COSIO"
	title.add_theme_font_size_override("font_size", 46)
	title.add_theme_color_override("font_color", Color(0.95, 0.94, 0.88))
	vbox.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "SOBREVIVÊNCIA ISOMÉTRICA 3D • KENTUCKY"
	subtitle.add_theme_font_size_override("font_size", 15)
	subtitle.add_theme_color_override("font_color", Color(0.76, 0.24, 0.20))
	vbox.add_child(subtitle)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 18)
	vbox.add_child(spacer)

	var btn_play := _make_menu_button("SOBREVIVER (JOGAR)", true)
	btn_play.pressed.connect(_on_play_pressed)
	vbox.add_child(btn_play)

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
	ver.text = "v8 • Godot 4.3 Android / PC"
	ver.add_theme_font_size_override("font_size", 13)
	ver.add_theme_color_override("font_color", Color(0.55, 0.58, 0.52))
	vbox.add_child(ver)

	_refresh_option_labels()
	_build_controls_overlay()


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
