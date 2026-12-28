extends Control

# Menu Principal v12 — Atmosfera Project Zomboid (Cena Noturna Animada de Kentucky com Chuva, Névoa,
# Relâmpagos, Casa Iluminada e Silhuetas de Zumbis + Dossiê do Sobrevivente + Lobby LAN com Auto-Scan!)

const WEATHER_LABELS := [
	"Manhã Nublada",
	"Entardecer (18:00)",
	"Noite Chuvosa (22:15)",
	"Apagão Total (Sem Luz)",
]


class _PZMenuBackdrop extends Control:
	var _t: float = 0.0
	var _flash: float = 0.0
	var _next_flash: float = 3.2
	var _rain: Array[Vector3] = []
	var _zombies: Array[Vector3] = []   # x_norm, speed, phase
	var _sky_mat: ShaderMaterial = null

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sky_rect := ColorRect.new()
		sky_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		sky_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sh := load("res://shaders/pz_menu_sky.gdshader") as Shader
		if sh != null:
			_sky_mat = ShaderMaterial.new()
			_sky_mat.shader = sh
			sky_rect.material = _sky_mat
		else:
			sky_rect.color = Color(0.05, 0.07, 0.08)
		add_child(sky_rect)

		var fg := Control.new()
		fg.set_anchors_preset(Control.PRESET_FULL_RECT)
		fg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fg.draw.connect(_draw_foreground.bind(fg))
		add_child(fg)
		set_meta("fg", fg)

		for i in range(110):
			_rain.append(Vector3(randf(), randf(), randf_range(0.65, 1.35)))
		for j in range(5):
			_zombies.append(Vector3(0.47 + float(j) * 0.10, randf_range(0.005, 0.010), randf() * TAU))

	func _process(delta: float) -> void:
		_t += delta
		_next_flash -= delta
		if _next_flash <= 0.0:
			_flash = 1.0
			_next_flash = randf_range(4.5, 9.5)
		_flash = maxf(0.0, _flash - delta * 2.8)
		if _sky_mat != null:
			_sky_mat.set_shader_parameter("lightning_flash", _flash)
		for i in range(_rain.size()):
			var r := _rain[i]
			r.x -= delta * 0.16 * r.z
			r.y += delta * 1.15 * r.z
			if r.y > 1.05 or r.x < -0.05:
				r.x = randf_range(0.0, 1.15)
				r.y = randf_range(-0.15, 0.0)
			_rain[i] = r
		for j in range(_zombies.size()):
			var z := _zombies[j]
			z.x -= delta * z.y
			if z.x < 0.43:
				z.x = 1.02
			_zombies[j] = z
		var fg := get_meta("fg") as Control
		if is_instance_valid(fg):
			fg.queue_redraw()

	func _draw_foreground(canvas: Control) -> void:
		var w := size.x
		var h := size.y
		if w <= 2.0 or h <= 2.0:
			return
		var fl := _flash * 0.35

		# Horizonte elevado em 49% da tela — a casa iluminada, árvores, poste e zumbis ficam 100% VISÍVEIS acima do cartão Dossiê!
		var ground_y := h * 0.49

		# Colina distante arborizada
		var hill := PackedVector2Array([
			Vector2(w * 0.36, h),
			Vector2(w * 0.36, ground_y - 12.0),
			Vector2(w * 0.54, ground_y - 34.0),
			Vector2(w * 0.76, ground_y - 22.0),
			Vector2(w, ground_y - 38.0),
			Vector2(w, h),
		])
		canvas.draw_colored_polygon(hill, Color(0.042 + fl * 0.12, 0.056 + fl * 0.14, 0.052 + fl * 0.14, 0.92))

		# Pinheiros e carvalhos de Kentucky balançando no vento
		for ti in range(11):
			var tx := w * (0.44 + float(ti) * 0.054)
			var th := 76.0 + float((ti * 29) % 64)
			var sway := sin(_t * 1.4 + float(ti) * 0.9) * 4.5
			var tcol := Color(0.026 + fl * 0.08, 0.038 + fl * 0.10, 0.034 + fl * 0.08, 0.96)
			canvas.draw_line(Vector2(tx, ground_y + 4.0), Vector2(tx + sway * 0.3, ground_y - th * 0.5), tcol, 5.0)
			for layer_i in range(2):
				var y_top := ground_y - th * (1.0 - float(layer_i) * 0.25)
				var y_bot := ground_y - th * (0.36 - float(layer_i) * 0.22)
				var span := 24.0 + float(layer_i) * 10.0
				var crown := PackedVector2Array([
					Vector2(tx + sway * (1.0 - float(layer_i) * 0.3), y_top),
					Vector2(tx - span + sway * 0.3, y_bot),
					Vector2(tx + span + sway * 0.3, y_bot),
				])
				canvas.draw_colored_polygon(crown, tcol)

		# Poste de energia + fios caídos atravessando o céu
		var pole_x := w * 0.54
		var pole_top := ground_y - 165.0
		canvas.draw_line(Vector2(pole_x, ground_y + 10.0), Vector2(pole_x, pole_top), Color(0.024, 0.030, 0.028, 0.96), 6.0)
		canvas.draw_line(Vector2(pole_x - 24.0, pole_top + 14.0), Vector2(pole_x + 24.0, pole_top + 14.0), Color(0.024, 0.030, 0.028, 0.96), 3.5)
		var wire1 := PackedVector2Array()
		var wire2 := PackedVector2Array()
		for wi in range(12):
			var wt := float(wi) / 11.0
			var wx := lerpf(pole_x + 22.0, w, wt)
			var sag := sin(wt * PI) * 28.0
			wire1.append(Vector2(wx, pole_top + 14.0 + sag))
			wire2.append(Vector2(wx, pole_top + 24.0 + sag * 1.15))
		canvas.draw_polyline(wire1, Color(0.04, 0.05, 0.05, 0.72), 1.5)
		canvas.draw_polyline(wire2, Color(0.04, 0.05, 0.05, 0.60), 1.2)

		# Casa Suburbana de Kentucky em destaque (100% livre acima do cartão!)
		var hx := w * 0.64
		var hy := ground_y - 2.0
		var hw := 230.0
		var hh := 112.0
		var house_col := Color(0.030, 0.036, 0.034, 0.99)
		# Chaminé + fumaça fina
		canvas.draw_rect(Rect2(hx + hw * 0.74, hy - hh - 58.0, 20.0, 52.0), house_col, true)
		canvas.draw_rect(Rect2(hx, hy - hh, hw, hh), house_col, true)
		var roof := PackedVector2Array([
			Vector2(hx - 18.0, hy - hh + 3.0),
			Vector2(hx + hw * 0.5, hy - hh - 58.0),
			Vector2(hx + hw + 18.0, hy - hh + 3.0),
		])
		canvas.draw_colored_polygon(roof, Color(0.022, 0.026, 0.026, 0.99))
		# Varanda frontal
		canvas.draw_rect(Rect2(hx - 44.0, hy - 52.0, 48.0, 7.0), house_col, true)
		canvas.draw_line(Vector2(hx - 38.0, hy - 48.0), Vector2(hx - 38.0, hy), house_col, 3.5)

		# Janelas quentes cintilantes + feixe de luz derramando na grama molhada
		var lamp_flick := 0.88 + sin(_t * 6.5) * 0.05 + sin(_t * 17.0) * 0.03
		var win_col := Color(0.98 * lamp_flick, 0.70 * lamp_flick, 0.26 * lamp_flick, 0.96)
		for wx_off in [34.0, 152.0]:
			var wr := Rect2(hx + wx_off, hy - hh + 30.0, 40.0, 46.0)
			# Feixe de luz quente projetado para baixo na névoa
			var spill := PackedVector2Array([
				Vector2(wr.position.x, wr.end.y),
				Vector2(wr.end.x, wr.end.y),
				Vector2(wr.end.x + 28.0, hy + 28.0),
				Vector2(wr.position.x - 28.0, hy + 28.0),
			])
			canvas.draw_colored_polygon(spill, Color(0.96, 0.60, 0.16, 0.14 * lamp_flick))
			canvas.draw_rect(wr, win_col, true)
			canvas.draw_line(Vector2(wr.position.x + wr.size.x * 0.5, wr.position.y), Vector2(wr.position.x + wr.size.x * 0.5, wr.end.y), house_col, 2.2)
			canvas.draw_line(Vector2(wr.position.x, wr.position.y + wr.size.y * 0.5), Vector2(wr.end.x, wr.position.y + wr.size.y * 0.5), house_col, 2.2)

		# Fogueira acesa na frente da casa com brilho quente pulsante!
		var cf_pos := Vector2(hx - 24.0, hy + 8.0)
		var cf_pulse := 1.0 + sin(_t * 11.0) * 0.12
		canvas.draw_circle(cf_pos, 32.0 * cf_pulse, Color(1.0, 0.44, 0.08, 0.18))
		var flame_tri := PackedVector2Array([
			cf_pos + Vector2(-8.0, 4.0),
			cf_pos + Vector2(sin(_t * 9.0) * 3.0, -16.0 * cf_pulse),
			cf_pos + Vector2(8.0, 4.0),
		])
		canvas.draw_colored_polygon(flame_tri, Color(1.0, 0.56, 0.10, 0.94))

		# Cerca branca sombria ao longo da linha do chão
		var fence_y := ground_y + 10.0
		var fcol := Color(0.06 + fl * 0.22, 0.07 + fl * 0.24, 0.065 + fl * 0.22, 0.92)
		canvas.draw_line(Vector2(w * 0.44, fence_y - 16.0), Vector2(w, fence_y - 16.0), fcol, 2.5)
		canvas.draw_line(Vector2(w * 0.44, fence_y - 6.0), Vector2(w, fence_y - 6.0), fcol, 2.5)
		var px := w * 0.45
		while px < w:
			canvas.draw_rect(Rect2(px, fence_y - 26.0, 5.0, 28.0), fcol, true)
			px += 16.0

		# Silhuetas de zumbis cambaleando na chuva em direção à casa iluminada!
		for zv in _zombies:
			var zx := zv.x * w
			var zy := ground_y + 18.0
			var limp := sin(_t * 4.2 + zv.z) * 4.0
			var zcol := Color(0.020, 0.025, 0.024, 0.98)
			canvas.draw_circle(Vector2(zx + limp * 0.4, zy - 38.0), 6.5, zcol)
			canvas.draw_line(Vector2(zx + limp * 0.2, zy - 32.0), Vector2(zx, zy - 12.0), zcol, 8.0)
			canvas.draw_line(Vector2(zx, zy - 28.0), Vector2(zx - 13.0, zy - 22.0 + limp * 0.5), zcol, 3.6)
			canvas.draw_line(Vector2(zx, zy - 12.0), Vector2(zx - 4.0 + limp, zy + 4.0), zcol, 4.0)
			canvas.draw_line(Vector2(zx, zy - 12.0), Vector2(zx + 5.0 - limp, zy + 4.0), zcol, 4.0)

		# Chão sombrio abaixo do horizonte (sustenta o cartão Dossiê)
		canvas.draw_rect(Rect2(w * 0.42, ground_y + 16.0, w * 0.58, h - ground_y), Color(0.022, 0.028, 0.026, 0.94), true)

		# Chuva diagonal caindo por toda a cena
		for r in _rain:
			var rx := r.x * w
			var ry := r.y * h
			var rlen := 18.0 * r.z
			canvas.draw_line(Vector2(rx, ry), Vector2(rx - rlen * 0.26, ry + rlen), Color(0.72, 0.82, 0.90, 0.24 * r.z + fl * 0.16), 1.2)

		if _flash > 0.02:
			canvas.draw_rect(Rect2(0.0, 0.0, w, h), Color(0.76, 0.86, 1.0, _flash * 0.10), true)


var _weather_idx: int = 0
var _spawn_outside: bool = false

var _btn_weather: Button
var _btn_spawn: Button
var _dossier_pills: HFlowContainer
var _controls_overlay: PanelContainer
var _mp_overlay: PanelContainer
var _sandbox_overlay: PanelContainer
var _mp_name_edit: LineEdit
var _mp_ip_edit: LineEdit
var _mp_port_edit: LineEdit
var _mp_status_lbl: Label
var _mp_rooms_box: VBoxContainer


func _ready() -> void:
	get_tree().paused = false
	_weather_idx = int(get_tree().get_meta("start_weather", 0)) % WEATHER_LABELS.size()
	_spawn_outside = bool(get_tree().get_meta("spawn_outside", false))
	_build_ui()
	if has_node("/root/NetManager"):
		var nm := get_node("/root/NetManager")
		nm.status_changed.connect(_on_net_status)
		nm.lan_rooms_updated.connect(_refresh_lan_rooms)
		nm.peer_joined.connect(func(_id: int, nick: String) -> void:
			_on_net_status("%s entrou na sala! Clique em INICIAR PARTIDA." % nick, false)
		)


func _exit_tree() -> void:
	if has_node("/root/NetManager"):
		get_node("/root/NetManager").stop_lan_discovery()


func _build_ui() -> void:
	anchor_right = 1.0
	anchor_bottom = 1.0

	# Cena noturna animada de Kentucky ao fundo!
	var backdrop := _PZMenuBackdrop.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)

	# === COLUNA ESQUERDA DE NAVEGAÇÃO ===
	var margin := MarginContainer.new()
	margin.anchor_left = 0.0
	margin.anchor_top = 0.0
	margin.anchor_right = 0.44
	margin.anchor_bottom = 1.0
	margin.add_theme_constant_override("margin_left", 42)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 26)
	margin.add_theme_constant_override("margin_bottom", 20)
	add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	# Cabeçalho tipográfico estilo Project Zomboid
	var tag_pill := Label.new()
	tag_pill.text = "KNOX COUNTY • KENTUCKY • 1993"
	tag_pill.add_theme_font_size_override("font_size", 11)
	tag_pill.add_theme_color_override("font_color", Color(0.88, 0.34, 0.26))
	vbox.add_child(tag_pill)

	var title := Label.new()
	title.text = "MEU COSIO"
	title.add_theme_font_size_override("font_size", 46)
	title.add_theme_color_override("font_color", Color(0.96, 0.94, 0.87))
	title.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
	title.add_theme_constant_override("shadow_offset_x", 3)
	title.add_theme_constant_override("shadow_offset_y", 3)
	vbox.add_child(title)

	var accent_line := ColorRect.new()
	accent_line.custom_minimum_size = Vector2(180, 3)
	accent_line.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	accent_line.color = Color(0.76, 0.18, 0.15, 0.95)
	vbox.add_child(accent_line)

	var sp0 := Control.new()
	sp0.custom_minimum_size = Vector2(0, 8)
	vbox.add_child(sp0)

	var btn_play := _make_menu_button("SOBREVIVER  (SOLO)", true, Color(0.86, 0.26, 0.20))
	btn_play.pressed.connect(func() -> void:
		if has_node("/root/NetManager"):
			get_node("/root/NetManager").leave_game()
		_on_play_pressed()
	)
	vbox.add_child(btn_play)

	var btn_mp := _make_menu_button("MULTIPLAYER  (CO-OP LAN)", false, Color(0.32, 0.72, 0.88))
	btn_mp.pressed.connect(func() -> void:
		_mp_overlay.visible = true
		if has_node("/root/NetManager"):
			get_node("/root/NetManager").start_lan_discovery()
	)
	vbox.add_child(btn_mp)

	var btn_sb := _make_menu_button("PERSONAGEM & SANDBOX", false, Color(0.86, 0.68, 0.24))
	btn_sb.pressed.connect(func() -> void:
		if is_instance_valid(_sandbox_overlay):
			_sandbox_overlay.visible = true
	)
	vbox.add_child(btn_sb)

	_btn_weather = _make_menu_button("", false, Color(0.56, 0.76, 0.56))
	_btn_weather.pressed.connect(_on_cycle_weather)
	vbox.add_child(_btn_weather)

	_btn_spawn = _make_menu_button("", false, Color(0.56, 0.76, 0.56))
	_btn_spawn.pressed.connect(_on_toggle_spawn)
	vbox.add_child(_btn_spawn)

	var btn_controls := _make_menu_button("GUIA DE CONTROLES", false, Color(0.62, 0.66, 0.60))
	btn_controls.pressed.connect(func() -> void: _controls_overlay.visible = true)
	vbox.add_child(btn_controls)

	var btn_quit := _make_menu_button("SAIR", false, Color(0.48, 0.34, 0.34))
	btn_quit.pressed.connect(func() -> void: get_tree().quit())
	vbox.add_child(btn_quit)

	var flex := Control.new()
	flex.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(flex)

	var ver := Label.new()
	ver.text = "v12 • Direção de Arte 3D • UI Tática • Co-op LAN"
	ver.add_theme_font_size_override("font_size", 12)
	ver.add_theme_color_override("font_color", Color(0.62, 0.68, 0.62, 0.88))
	vbox.add_child(ver)

	# === CARTÃO DOSSIÊ DO SOBREVIVENTE (Posicionado limpo em 54%..95%, deixando 100% da casa/fogueira/lua livres acima!) ===
	var dossier := PanelContainer.new()
	dossier.anchor_left = 0.48
	dossier.anchor_top = 0.54
	dossier.anchor_right = 0.96
	dossier.anchor_bottom = 0.95
	dossier.add_theme_stylebox_override("panel", _make_card_style(Color(0.050, 0.062, 0.058, 0.88), Color(0.72, 0.22, 0.18, 0.88)))
	add_child(dossier)

	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 9)
	dossier.add_child(dv)

	var quote_lbl := Label.new()
	quote_lbl.text = "ESTA É A HISTÓRIA DE COMO VOCÊ MORREU."
	quote_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	quote_lbl.add_theme_font_size_override("font_size", 19)
	quote_lbl.add_theme_color_override("font_color", Color(0.94, 0.32, 0.24))
	dv.add_child(quote_lbl)

	var sub_q := Label.new()
	sub_q.text = "Não houve esperança de sobrevivência. A chuva cai sobre Knox County enquanto os infectados cercam as casas."
	sub_q.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub_q.add_theme_font_size_override("font_size", 13)
	sub_q.add_theme_color_override("font_color", Color(0.78, 0.82, 0.76))
	dv.add_child(sub_q)

	var sep := ColorRect.new()
	sep.custom_minimum_size = Vector2(0, 1)
	sep.color = Color(0.60, 0.24, 0.20, 0.45)
	dv.add_child(sep)

	var loadout_hdr := Label.new()
	loadout_hdr.text = "CONFIGURAÇÃO ATUAL DA PARTIDA"
	loadout_hdr.add_theme_font_size_override("font_size", 11)
	loadout_hdr.add_theme_color_override("font_color", Color(0.70, 0.78, 0.66))
	dv.add_child(loadout_hdr)

	_dossier_pills = HFlowContainer.new()
	_dossier_pills.add_theme_constant_override("h_separation", 6)
	_dossier_pills.add_theme_constant_override("v_separation", 6)
	dv.add_child(_dossier_pills)

	# 3 mini-cards de destaque v12
	var feats := HBoxContainer.new()
	feats.add_theme_constant_override("separation", 8)
	feats.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dv.add_child(feats)
	for fspec in [
		["BASE 3D VIVA", "Fogueira com chamas e tripé, barril com água animada, barricadas com pregos e horta 3D.", Color(0.92, 0.52, 0.16)],
		["DIAGRAMAS PZ", "Silhueta do corpo clicável (12 partes), blueprint do carro por peça e mapa tático.", Color(0.36, 0.78, 0.42)],
		["CO-OP LAN", "Busca automática de sala Wi-Fi, chat rádio sincronizado, carros e props compartilhados.", Color(0.30, 0.68, 0.92)],
	]:
		var fc := PanelContainer.new()
		fc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var fsb := StyleBoxFlat.new()
		fsb.bg_color = Color(0.08, 0.10, 0.09, 0.84)
		fsb.border_width_top = 3
		fsb.border_color = fspec[2]
		fsb.corner_radius_top_left = 4
		fsb.corner_radius_top_right = 4
		fsb.corner_radius_bottom_right = 4
		fsb.corner_radius_bottom_left = 4
		fsb.content_margin_left = 9
		fsb.content_margin_right = 9
		fsb.content_margin_top = 8
		fsb.content_margin_bottom = 8
		fc.add_theme_stylebox_override("panel", fsb)
		var fv := VBoxContainer.new()
		fv.add_theme_constant_override("separation", 4)
		fc.add_child(fv)
		var ft := Label.new()
		ft.text = fspec[0]
		ft.add_theme_font_size_override("font_size", 11)
		ft.add_theme_color_override("font_color", fspec[2])
		fv.add_child(ft)
		var fd := Label.new()
		fd.text = fspec[1]
		fd.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		fd.add_theme_font_size_override("font_size", 11)
		fd.add_theme_color_override("font_color", Color(0.80, 0.84, 0.78))
		fv.add_child(fd)
		feats.add_child(fc)

	_refresh_option_labels()
	_build_controls_overlay()
	_build_multiplayer_overlay()
	_build_sandbox_overlay()


func _make_card_style(bg_col: Color, border_col: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.border_width_left = 2
	sb.border_width_top = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 2
	sb.border_color = border_col
	sb.corner_radius_top_left = 8
	sb.corner_radius_top_right = 8
	sb.corner_radius_bottom_right = 8
	sb.corner_radius_bottom_left = 8
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.48)
	sb.shadow_size = 12
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 18
	sb.content_margin_bottom = 18
	return sb


func _make_pill(text_lbl: String, accent: Color) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(accent.r * 0.22, accent.g * 0.22, accent.b * 0.22, 0.90)
	sb.border_width_left = 2
	sb.border_color = accent
	sb.corner_radius_top_left = 4
	sb.corner_radius_top_right = 4
	sb.corner_radius_bottom_right = 4
	sb.corner_radius_bottom_left = 4
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	p.add_theme_stylebox_override("panel", sb)
	var l := Label.new()
	l.text = text_lbl
	l.add_theme_font_size_override("font_size", 11)
	l.add_theme_color_override("font_color", Color(0.94, 0.94, 0.88))
	p.add_child(l)
	return p


func _make_menu_button(label_text: String, primary: bool, accent: Color = Color(0.55, 0.62, 0.52)) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(0, 52 if primary else 44)
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.add_theme_font_size_override("font_size", 19 if primary else 15)

	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.54, 0.13, 0.11, 0.92) if primary else Color(0.08, 0.10, 0.095, 0.84)
	normal.border_width_left = 4
	normal.border_width_top = 1
	normal.border_width_right = 1
	normal.border_width_bottom = 1
	normal.border_color = accent if not primary else Color(0.98, 0.44, 0.32)
	normal.corner_radius_top_left = 5
	normal.corner_radius_top_right = 5
	normal.corner_radius_bottom_right = 5
	normal.corner_radius_bottom_left = 5
	normal.content_margin_left = 18
	normal.content_margin_right = 14

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.68, 0.17, 0.14, 0.98) if primary else Color(0.15, 0.19, 0.17, 0.94)

	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.40, 0.09, 0.08, 1.0) if primary else Color(0.06, 0.08, 0.07, 1.0)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", hover)
	btn.add_theme_color_override("font_color", Color(0.97, 0.96, 0.90))
	return btn


func _refresh_dossier() -> void:
	if not is_instance_valid(_dossier_pills):
		return
	for c in _dossier_pills.get_children():
		c.queue_free()
	_dossier_pills.add_child(_make_pill("Clima: " + WEATHER_LABELS[_weather_idx], Color(0.46, 0.72, 0.88)))
	_dossier_pills.add_child(_make_pill("Início: " + ("Rua" if _spawn_outside else "Casa Inicial"), Color(0.56, 0.80, 0.46)))
	if has_node("/root/PZConfig"):
		var cfg := get_node("/root/PZConfig")
		_dossier_pills.add_child(_make_pill("Profissão: " + str(cfg.profession), Color(0.90, 0.72, 0.26)))
		_dossier_pills.add_child(_make_pill("Sprinters: %d%%" % int(float(cfg.sandbox.get("sprinters_chance", 0.12)) * 100.0), Color(0.90, 0.30, 0.24)))
		_dossier_pills.add_child(_make_pill("Multi-Hit: " + ("ON" if bool(cfg.sandbox.get("multi_hit", true)) else "OFF"), Color(0.58, 0.76, 0.50)))
		if not cfg.active_traits.is_empty():
			_dossier_pills.add_child(_make_pill("Traços: " + ", ".join(cfg.active_traits), Color(0.76, 0.60, 0.90)))


func _build_controls_overlay() -> void:
	_controls_overlay = PanelContainer.new()
	_controls_overlay.visible = false
	_controls_overlay.anchor_left = 0.12
	_controls_overlay.anchor_top = 0.10
	_controls_overlay.anchor_right = 0.88
	_controls_overlay.anchor_bottom = 0.90
	_controls_overlay.add_theme_stylebox_override("panel", _make_card_style(Color(0.055, 0.068, 0.062, 0.97), Color(0.72, 0.22, 0.18)))
	add_child(_controls_overlay)

	var cvbox := VBoxContainer.new()
	cvbox.add_theme_constant_override("separation", 12)
	_controls_overlay.add_child(cvbox)

	var h := Label.new()
	h.text = "GUIA DE SOBREVIVÊNCIA & CONTROLES"
	h.add_theme_font_size_override("font_size", 22)
	h.add_theme_color_override("font_color", Color(0.95, 0.88, 0.72))
	cvbox.add_child(h)

	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 16)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cvbox.add_child(cols)

	var left_c := PanelContainer.new()
	left_c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_c.add_theme_stylebox_override("panel", _make_card_style(Color(0.08, 0.10, 0.09, 0.90), Color(0.32, 0.56, 0.36)))
	var lb := Label.new()
	lb.text = (
		"CELULAR (TOUCH)\n\n"
		+ "• Joystick esquerdo: mover sobrevivente ou virar o carro.\n"
		+ "• [E] contextual: portas, carros, gerador, luz, loot e cadáveres.\n"
		+ "• Lado direito: ATQ (pisão se caído!), EMP, MIRAR, CORRER, AGACH, SENTAR e PULAR.\n"
		+ "• Topo: SOBREV. (Corpo, Mochila, Criar/Base, Carro, Mapa e Rede/Chat), REC [R], GRITAR, 1x/2x/3x e SOM."
	)
	lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lb.add_theme_font_size_override("font_size", 14)
	lb.add_theme_color_override("font_color", Color(0.86, 0.90, 0.84))
	left_c.add_child(lb)
	cols.add_child(left_c)

	var right_c := PanelContainer.new()
	right_c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_c.add_theme_stylebox_override("panel", _make_card_style(Color(0.08, 0.10, 0.09, 0.90), Color(0.32, 0.56, 0.78)))
	var rb := Label.new()
	rb.text = (
		"TECLADO / MOUSE (PC)\n\n"
		+ "• WASD: mover  |  Shift: correr  |  C: agachar  |  G: sentar\n"
		+ "• Clique Esq / Espaço: atacar / empurrar  |  Clique Dir: mirar\n"
		+ "• E: interagir  |  V: pular janela/cerca  |  Q: gritar/sussurrar\n"
		+ "• R: recarregar pistola  |  T: lanterna  |  TAB: painel SOBREV.\n"
		+ "• Carro: L = faróis  |  H = buzina  |  ESC = pausar"
	)
	rb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rb.add_theme_font_size_override("font_size", 14)
	rb.add_theme_color_override("font_color", Color(0.86, 0.90, 0.84))
	right_c.add_child(rb)
	cols.add_child(right_c)

	var close_btn := _make_menu_button("FECHAR", true)
	close_btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	close_btn.pressed.connect(func() -> void: _controls_overlay.visible = false)
	cvbox.add_child(close_btn)


func _refresh_option_labels() -> void:
	_btn_weather.text = "CLIMA:  " + WEATHER_LABELS[_weather_idx]
	_btn_spawn.text = "INÍCIO:  " + ("Na Rua (Fora da Casa)" if _spawn_outside else "Dentro da Casa Inicial")
	_refresh_dossier()


func _on_cycle_weather() -> void:
	_weather_idx = (_weather_idx + 1) % WEATHER_LABELS.size()
	_refresh_option_labels()


func _on_toggle_spawn() -> void:
	_spawn_outside = not _spawn_outside
	_refresh_option_labels()


func _on_play_pressed() -> void:
	if has_node("/root/NetManager"):
		get_node("/root/NetManager").stop_lan_discovery()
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


func _refresh_lan_rooms(rooms: Array) -> void:
	if not is_instance_valid(_mp_rooms_box):
		return
	for c in _mp_rooms_box.get_children():
		c.queue_free()
	if rooms.is_empty():
		var empty := Label.new()
		empty.text = "Procurando salas abertas no Wi-Fi local (UDP 7778)..."
		empty.add_theme_font_size_override("font_size", 12)
		empty.add_theme_color_override("font_color", Color(0.62, 0.68, 0.64))
		_mp_rooms_box.add_child(empty)
		return
	for rm in rooms:
		var rip: String = str(rm["ip"])
		var rport: int = int(rm["port"])
		var rhost: String = str(rm["host"])
		var rcnt: int = int(rm["players"])
		var rb := _make_menu_button("SALA DE %s  •  %s:%d  (%d jog.)  [ENTRAR]" % [rhost, rip, rport, rcnt], false, Color(0.32, 0.84, 0.44))
		rb.custom_minimum_size = Vector2(0, 38)
		rb.add_theme_font_size_override("font_size", 13)
		rb.pressed.connect(func() -> void:
			_mp_ip_edit.text = rip
			_mp_port_edit.text = str(rport)
			if has_node("/root/NetManager"):
				var err: int = get_node("/root/NetManager").join_game(rip, rport, _mp_name_edit.text)
				if err == OK:
					_on_play_pressed()
		)
		_mp_rooms_box.add_child(rb)


func _build_multiplayer_overlay() -> void:
	_mp_overlay = PanelContainer.new()
	_mp_overlay.visible = false
	_mp_overlay.anchor_left = 0.14
	_mp_overlay.anchor_top = 0.08
	_mp_overlay.anchor_right = 0.86
	_mp_overlay.anchor_bottom = 0.92
	_mp_overlay.add_theme_stylebox_override("panel", _make_card_style(Color(0.055, 0.068, 0.066, 0.97), Color(0.30, 0.68, 0.88)))
	add_child(_mp_overlay)

	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 10)
	_mp_overlay.add_child(mv)

	var h := Label.new()
	h.text = "MULTIPLAYER CO-OP  •  LAN WI-FI & IP DIRETO"
	h.add_theme_font_size_override("font_size", 21)
	h.add_theme_color_override("font_color", Color(0.84, 0.94, 0.98))
	mv.add_child(h)

	var row_name := HBoxContainer.new()
	row_name.add_theme_constant_override("separation", 10)
	mv.add_child(row_name)
	var ln := Label.new()
	ln.text = "Seu Nome:"
	ln.custom_minimum_size = Vector2(110, 0)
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
	li.custom_minimum_size = Vector2(110, 0)
	row_ip.add_child(li)
	_mp_ip_edit = LineEdit.new()
	_mp_ip_edit.text = "192.168.1.10"
	_mp_ip_edit.placeholder_text = "IP do Host"
	_mp_ip_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row_ip.add_child(_mp_ip_edit)
	_mp_port_edit = LineEdit.new()
	_mp_port_edit.text = "7777"
	_mp_port_edit.custom_minimum_size = Vector2(88, 0)
	row_ip.add_child(_mp_port_edit)

	var my_ip := "127.0.0.1"
	if has_node("/root/NetManager"):
		my_ip = get_node("/root/NetManager").get_local_ips()[0]
	mv.add_child(_make_pill("SEU IP LOCAL NESTA REDE:  %s:7777   (Hotspot / Wi-Fi / Radmin / ZeroTier)" % my_ip, Color(0.32, 0.76, 0.88)))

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

	var btn_join := _make_menu_button("ENTRAR VIA IP", false, Color(0.32, 0.72, 0.88))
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

	# Painel de Salas Descobertas na LAN automaticamente
	var lan_hdr := Label.new()
	lan_hdr.text = "SALAS DETECTADAS AUTOMATICAMENTE NO WI-FI:"
	lan_hdr.add_theme_font_size_override("font_size", 12)
	lan_hdr.add_theme_color_override("font_color", Color(0.76, 0.86, 0.74))
	mv.add_child(lan_hdr)

	var rooms_panel := PanelContainer.new()
	rooms_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rooms_panel.add_theme_stylebox_override("panel", _make_card_style(Color(0.04, 0.055, 0.052, 0.90), Color(0.28, 0.42, 0.38)))
	mv.add_child(rooms_panel)
	_mp_rooms_box = VBoxContainer.new()
	_mp_rooms_box.add_theme_constant_override("separation", 6)
	rooms_panel.add_child(_mp_rooms_box)
	_refresh_lan_rooms([])

	_mp_status_lbl = Label.new()
	_mp_status_lbl.text = "Sincroniza: jogadores + lanternas + armas + zumbis + carros + fogueiras/barricadas + chat rádio!"
	_mp_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mp_status_lbl.add_theme_font_size_override("font_size", 13)
	_mp_status_lbl.add_theme_color_override("font_color", Color(0.78, 0.86, 0.78))
	mv.add_child(_mp_status_lbl)

	var close_btn := _make_menu_button("VOLTAR", false)
	close_btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	close_btn.pressed.connect(func() -> void:
		_mp_overlay.visible = false
		if has_node("/root/NetManager"):
			get_node("/root/NetManager").stop_lan_discovery()
	)
	mv.add_child(close_btn)


func _build_sandbox_overlay() -> void:
	_sandbox_overlay = PanelContainer.new()
	_sandbox_overlay.visible = false
	_sandbox_overlay.anchor_left = 0.10
	_sandbox_overlay.anchor_top = 0.06
	_sandbox_overlay.anchor_right = 0.90
	_sandbox_overlay.anchor_bottom = 0.94
	_sandbox_overlay.add_theme_stylebox_override("panel", _make_card_style(Color(0.055, 0.068, 0.060, 0.97), Color(0.84, 0.64, 0.22)))
	add_child(_sandbox_overlay)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 9)
	_sandbox_overlay.add_child(v)

	var title := Label.new()
	title.text = "FICHA DO SOBREVIVENTE & REGRAS SANDBOX"
	title.add_theme_font_size_override("font_size", 21)
	title.add_theme_color_override("font_color", Color(0.96, 0.86, 0.56))
	v.add_child(title)

	if not has_node("/root/PZConfig"):
		return
	var cfg := get_node("/root/PZConfig")

	var pts_lbl := Label.new()
	pts_lbl.add_theme_font_size_override("font_size", 14)
	pts_lbl.add_theme_color_override("font_color", Color(0.70, 0.94, 0.62))
	v.add_child(pts_lbl)

	var prof_btn := _make_menu_button("", false, Color(0.90, 0.70, 0.24))
	var skill_preview := Label.new()
	skill_preview.add_theme_font_size_override("font_size", 12)
	skill_preview.add_theme_color_override("font_color", Color(0.82, 0.88, 0.74))

	var trait_buttons: Dictionary = {}
	var refresh_all := func() -> void:
		var pd: Dictionary = cfg.PROFESSIONS[cfg.profession]
		prof_btn.text = "PROFISSÃO:  %s  —  %s  (Toque para trocar)" % [cfg.profession, pd["desc"]]
		var pts: int = cfg.get_trait_points()
		pts_lbl.text = "Saldo de Pontos: %+d   |   Traços ativos: %s" % [
			pts,
			"Nenhum" if cfg.active_traits.is_empty() else ", ".join(cfg.active_traits),
		]
		pts_lbl.add_theme_color_override("font_color", Color(0.95, 0.34, 0.28) if pts < 0 else Color(0.68, 0.94, 0.60))
		var sk: Dictionary = pd.get("skills", {})
		var sk_parts: Array[String] = []
		for sk_k in sk:
			sk_parts.append("%s +%d" % [str(sk_k).capitalize(), int(sk[sk_k])])
		skill_preview.text = "Bônus da Profissão: " + ("Nenhum bônus inicial (8 pts extras)" if sk_parts.is_empty() else "  •  ".join(sk_parts))
		for tn in trait_buttons:
			var tb: Button = trait_buttons[tn]
			var active: bool = cfg.has_trait(tn)
			var td: Dictionary = cfg.TRAITS[tn]
			var prefix := "[ATIVO] " if active else ""
			tb.text = "%s%s (%+d): %s" % [prefix, tn, -int(td["cost"]), td["desc"]]
		_refresh_dossier()

	prof_btn.pressed.connect(func() -> void:
		var keys: Array = cfg.PROFESSIONS.keys()
		var idx := (keys.find(cfg.profession) + 1) % keys.size()
		cfg.profession = keys[idx]
		refresh_all.call()
	)
	v.add_child(prof_btn)
	v.add_child(skill_preview)

	var tg := GridContainer.new()
	tg.columns = 2
	tg.add_theme_constant_override("h_separation", 8)
	tg.add_theme_constant_override("v_separation", 6)
	v.add_child(tg)
	for tname in cfg.TRAITS.keys():
		var td: Dictionary = cfg.TRAITS[tname]
		var is_pos := int(td["cost"]) > 0
		var tb := _make_menu_button("", false, Color(0.34, 0.80, 0.42) if is_pos else Color(0.86, 0.32, 0.26))
		tb.custom_minimum_size = Vector2(0, 38)
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.add_theme_font_size_override("font_size", 12)
		var tn: String = tname
		trait_buttons[tn] = tb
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

	var b_mh := _make_menu_button("Multi-Hit: ON", false, Color(0.46, 0.72, 0.88))
	b_mh.custom_minimum_size = Vector2(0, 38)
	b_mh.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_mh.add_theme_font_size_override("font_size", 13)
	b_mh.pressed.connect(func() -> void:
		cfg.sandbox["multi_hit"] = not bool(cfg.sandbox["multi_hit"])
		b_mh.text = "Multi-Hit: " + ("ON" if bool(cfg.sandbox["multi_hit"]) else "OFF")
		_refresh_dossier()
	)
	sg.add_child(b_mh)

	var b_spr := _make_menu_button("Sprinters: 12%", false, Color(0.90, 0.36, 0.24))
	b_spr.custom_minimum_size = Vector2(0, 38)
	b_spr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_spr.add_theme_font_size_override("font_size", 13)
	b_spr.pressed.connect(func() -> void:
		var cur := float(cfg.sandbox["sprinters_chance"])
		cur = 0.0 if cur > 0.3 else (0.50 if cur > 0.05 else 0.12)
		cfg.sandbox["sprinters_chance"] = cur
		b_spr.text = "Sprinters: %d%%" % int(cur * 100.0)
		_refresh_dossier()
	)
	sg.add_child(b_spr)

	var b_inf := _make_menu_button("Infecção: Só Mordida", false, Color(0.76, 0.36, 0.76))
	b_inf.custom_minimum_size = Vector2(0, 38)
	b_inf.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_inf.add_theme_font_size_override("font_size", 13)
	b_inf.pressed.connect(func() -> void:
		var m := str(cfg.sandbox["infection_mode"])
		m = "all_wounds" if m == "bite_only" else ("none" if m == "all_wounds" else "bite_only")
		cfg.sandbox["infection_mode"] = m
		b_inf.text = "Infecção: " + ("Só Mordida" if m == "bite_only" else ("Todos Ferim." if m == "all_wounds" else "Desativada"))
	)
	sg.add_child(b_inf)

	var b_heli := _make_menu_button("Evento Helicóptero: ON", false, Color(0.84, 0.68, 0.28))
	b_heli.custom_minimum_size = Vector2(0, 38)
	b_heli.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_heli.add_theme_font_size_override("font_size", 13)
	b_heli.pressed.connect(func() -> void:
		cfg.sandbox["helicopter_event"] = not bool(cfg.sandbox["helicopter_event"])
		b_heli.text = "Evento Helicóptero: " + ("ON" if bool(cfg.sandbox["helicopter_event"]) else "OFF")
	)
	sg.add_child(b_heli)

	refresh_all.call()

	var close_btn := _make_menu_button("SALVAR E VOLTAR", true)
	close_btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	close_btn.pressed.connect(func() -> void: _sandbox_overlay.visible = false)
	v.add_child(close_btn)
