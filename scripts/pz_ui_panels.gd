class_name PZPanels
extends CanvasLayer

# Painel Tático Unificado v12 — Estilo Project Zomboid Profissional!
# Inclui Diagrama Anatômico Clicável (12 partes), Blueprint Top-Down do Carro por peça,
# Cartões de Crafting com chips de ingredientes, Mochila com barra de peso, Mapa Pergaminho e Rádio Co-op!

signal chat_sent(mode: String, msg: String)
signal close_requested


# === WIDGET INTERATIVO: SILHUETA ANATÔMICA DO CORPO (12 PARTES CLICÁVEIS) ===
class _PZBodyDiagram extends Control:
	signal part_selected(part_name: String)

	var stats_ref: SurvivalStats
	var selected_part: String = "Tórax"
	var _zones: Dictionary = {}   # part_name -> Rect2 (normalizado 0..1)

	func _init() -> void:
		custom_minimum_size = Vector2(210, 310)
		_zones = {
			"Cabeça": Rect2(0.39, 0.04, 0.22, 0.13),
			"Pescoço": Rect2(0.44, 0.17, 0.12, 0.05),
			"Tórax": Rect2(0.33, 0.22, 0.34, 0.21),
			"Abdômen": Rect2(0.35, 0.43, 0.30, 0.14),
			"Braço E.": Rect2(0.17, 0.23, 0.14, 0.23),
			"Braço D.": Rect2(0.69, 0.23, 0.14, 0.23),
			"Mão E.": Rect2(0.16, 0.47, 0.14, 0.10),
			"Mão D.": Rect2(0.70, 0.47, 0.14, 0.10),
			"Perna E.": Rect2(0.33, 0.58, 0.15, 0.27),
			"Perna D.": Rect2(0.52, 0.58, 0.15, 0.27),
			"Pé E.": Rect2(0.30, 0.86, 0.18, 0.10),
			"Pé D.": Rect2(0.52, 0.86, 0.18, 0.10),
		}

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			var p: Vector2 = (event as InputEventMouseButton).position
			for part in _zones:
				var r := _norm_rect(_zones[part])
				if r.has_point(p):
					selected_part = part
					part_selected.emit(part)
					queue_redraw()
					accept_event()
					return

	func _norm_rect(nr: Rect2) -> Rect2:
		return Rect2(nr.position.x * size.x, nr.position.y * size.y, nr.size.x * size.x, nr.size.y * size.y)

	func _part_color(part_name: String) -> Color:
		if stats_ref == null or not stats_ref.body_parts.has(part_name):
			return Color(0.26, 0.56, 0.30, 0.90)
		var bp: Dictionary = stats_ref.body_parts[part_name]
		if bp["wound"] == "none":
			return Color(0.24, 0.56, 0.30, 0.88)
		if bp["bandaged"]:
			return Color(0.76, 0.62, 0.22, 0.92) if bp["dirty"] else Color(0.36, 0.72, 0.88, 0.92)
		if bp["wound"] == "bite" or bp["wound"] == "deep_cut":
			return Color(0.88, 0.14, 0.14, 0.96)
		return Color(0.92, 0.46, 0.16, 0.94)

	func _draw_poly_part(pts: Array, fill: Color, is_sel: bool) -> void:
		var arr := PackedVector2Array()
		for p in pts:
			var pv: Vector2 = p
			arr.append(Vector2(pv.x * size.x, pv.y * size.y))
		draw_colored_polygon(arr, fill)
		var ring := PackedVector2Array(arr)
		ring.append(arr[0])
		draw_polyline(ring, Color(0.98, 0.92, 0.56) if is_sel else Color(0.06, 0.11, 0.08), 2.4 if is_sel else 1.4)

	func _draw() -> void:
		var rect := Rect2(Vector2.ZERO, size)
		draw_rect(rect, Color(0.045, 0.064, 0.056, 0.96), true)
		for i in range(1, 8):
			var gx := size.x * float(i) / 8.0
			draw_line(Vector2(gx, 0.0), Vector2(gx, size.y), Color(0.18, 0.30, 0.24, 0.18), 1.0)
		for j in range(1, 10):
			var gy := size.y * float(j) / 10.0
			draw_line(Vector2(0.0, gy), Vector2(size.x, gy), Color(0.18, 0.30, 0.24, 0.18), 1.0)

		# Silhueta anatômica esculpida com ombros largos, cintura, membros afilados e cabeça oval!
		var shapes := {
			"Pescoço": [Vector2(0.45, 0.16), Vector2(0.55, 0.16), Vector2(0.57, 0.22), Vector2(0.43, 0.22)],
			"Tórax": [Vector2(0.32, 0.22), Vector2(0.68, 0.22), Vector2(0.65, 0.35), Vector2(0.62, 0.43), Vector2(0.38, 0.43), Vector2(0.35, 0.35)],
			"Abdômen": [Vector2(0.38, 0.435), Vector2(0.62, 0.435), Vector2(0.65, 0.56), Vector2(0.50, 0.59), Vector2(0.35, 0.56)],
			"Braço E.": [Vector2(0.31, 0.225), Vector2(0.24, 0.24), Vector2(0.17, 0.46), Vector2(0.26, 0.47), Vector2(0.33, 0.33)],
			"Braço D.": [Vector2(0.69, 0.225), Vector2(0.76, 0.24), Vector2(0.83, 0.46), Vector2(0.74, 0.47), Vector2(0.67, 0.33)],
			"Mão E.": [Vector2(0.17, 0.475), Vector2(0.255, 0.48), Vector2(0.24, 0.57), Vector2(0.16, 0.56)],
			"Mão D.": [Vector2(0.745, 0.48), Vector2(0.83, 0.475), Vector2(0.84, 0.56), Vector2(0.76, 0.57)],
			"Perna E.": [Vector2(0.35, 0.575), Vector2(0.49, 0.595), Vector2(0.46, 0.855), Vector2(0.36, 0.855), Vector2(0.33, 0.72)],
			"Perna D.": [Vector2(0.51, 0.595), Vector2(0.65, 0.575), Vector2(0.67, 0.72), Vector2(0.64, 0.855), Vector2(0.54, 0.855)],
			"Pé E.": [Vector2(0.355, 0.865), Vector2(0.465, 0.865), Vector2(0.47, 0.94), Vector2(0.30, 0.94)],
			"Pé D.": [Vector2(0.535, 0.865), Vector2(0.645, 0.865), Vector2(0.70, 0.94), Vector2(0.53, 0.94)],
		}
		for part in shapes:
			_draw_poly_part(shapes[part], _part_color(part), part == selected_part)

		# Cabeça ovalada anatômica
		var hc := Vector2(size.x * 0.50, size.y * 0.10)
		var h_pts := PackedVector2Array()
		for hi in range(20):
			var a := (float(hi) / 20.0) * TAU
			h_pts.append(hc + Vector2(cos(a) * size.x * 0.095, sin(a) * size.y * 0.068))
		draw_colored_polygon(h_pts, _part_color("Cabeça"))
		var h_ring := PackedVector2Array(h_pts)
		h_ring.append(h_pts[0])
		draw_polyline(h_ring, Color(0.98, 0.92, 0.56) if selected_part == "Cabeça" else Color(0.06, 0.11, 0.08), 2.4 if selected_part == "Cabeça" else 1.4)

		draw_string(ThemeDB.fallback_font, Vector2(8.0, size.y - 8.0), "TOQUE NUMA PARTE PARA TRATAR", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.72, 0.82, 0.72))
		draw_rect(rect, Color(0.36, 0.50, 0.40, 0.85), false, 1.8)


# === WIDGET INTERATIVO: BLUEPRINT TOP-DOWN AUTOMOTIVO ESCULPIDO ===
class _PZCarDiagram extends Control:
	var car_ref: ZomboidVehicle

	func _init() -> void:
		custom_minimum_size = Vector2(250, 300)

	func _hp_col(val: float) -> Color:
		if val >= 68.0:
			return Color(0.28, 0.74, 0.34, 0.92)
		if val >= 35.0:
			return Color(0.90, 0.66, 0.18, 0.94)
		return Color(0.90, 0.20, 0.16, 0.96)

	func _draw() -> void:
		var rect := Rect2(Vector2.ZERO, size)
		draw_rect(rect, Color(0.042, 0.066, 0.082, 0.96), true)
		for i in range(1, 8):
			draw_line(Vector2(size.x * float(i) / 8.0, 0.0), Vector2(size.x * float(i) / 8.0, size.y), Color(0.20, 0.42, 0.54, 0.18), 1.0)
		for j in range(1, 10):
			draw_line(Vector2(0.0, size.y * float(j) / 10.0), Vector2(size.x, size.y * float(j) / 10.0), Color(0.20, 0.42, 0.54, 0.18), 1.0)

		if car_ref == null:
			return

		var p_eng := float(car_ref.parts.get("engine", 100.0))
		var p_bat := float(car_ref.parts.get("battery", 100.0))
		var p_tir := float(car_ref.parts.get("tires", 100.0))
		var p_brk := float(car_ref.parts.get("brakes", 100.0))
		var p_hod := float(car_ref.parts.get("hood", 100.0))
		var p_win := float(car_ref.parts.get("windshield", 100.0))

		var cx := size.x * 0.5
		var bw := size.x * 0.58
		var bh := size.y * 0.76
		var bx := cx - bw * 0.5
		var by := size.y * 0.10

		# 4 Rodas largas com sulcos e pinças de freio coloridas
		var wheel_c := _hp_col(p_tir)
		var brake_c := _hp_col(p_brk)
		for wy in [by + bh * 0.16, by + bh * 0.68]:
			for wx in [bx - 13.0, bx + bw - 3.0]:
				draw_rect(Rect2(wx, wy, 16.0, 42.0), wheel_c, true)
				draw_rect(Rect2(wx, wy, 16.0, 42.0), brake_c, false, 2.2)

		# Silhueta automotiva chanfrada (para-choques curvos + espelhos retrovisores)
		var body_poly := PackedVector2Array([
			Vector2(bx + 16.0, by),
			Vector2(bx + bw - 16.0, by),
			Vector2(bx + bw, by + 18.0),
			Vector2(bx + bw, by + bh - 16.0),
			Vector2(bx + bw - 12.0, by + bh),
			Vector2(bx + 12.0, by + bh),
			Vector2(bx, by + bh - 16.0),
			Vector2(bx, by + 18.0),
		])
		draw_colored_polygon(body_poly, Color(0.13, 0.20, 0.25, 0.94))
		var body_ring := PackedVector2Array(body_poly)
		body_ring.append(body_poly[0])
		draw_polyline(body_ring, Color(0.56, 0.80, 0.94, 0.88), 2.2)

		# Retrovisores laterais
		draw_rect(Rect2(bx - 12.0, by + bh * 0.34, 12.0, 9.0), Color(0.32, 0.46, 0.56), true)
		draw_rect(Rect2(bx + bw, by + bh * 0.34, 12.0, 9.0), Color(0.32, 0.46, 0.56), true)

		# Capô frontal chanfrado
		var hood_poly := PackedVector2Array([
			Vector2(bx + 18.0, by + 8.0),
			Vector2(bx + bw - 18.0, by + 8.0),
			Vector2(bx + bw - 10.0, by + bh * 0.31),
			Vector2(bx + 10.0, by + bh * 0.31),
		])
		draw_colored_polygon(hood_poly, Color(_hp_col(p_hod), 0.32))
		var hood_r := PackedVector2Array(hood_poly)
		hood_r.append(hood_poly[0])
		draw_polyline(hood_r, _hp_col(p_hod), 2.0)

		# Bloco do Motor + Bateria
		var eng_r := Rect2(cx - 32.0, by + 18.0, 40.0, 38.0)
		draw_rect(eng_r, _hp_col(p_eng), true)
		draw_string(ThemeDB.fallback_font, eng_r.position + Vector2(5.0, 23.0), "MOT", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.05, 0.08, 0.06))

		var bat_r := Rect2(cx + 14.0, by + 20.0, 24.0, 26.0)
		draw_rect(bat_r, _hp_col(p_bat), true)
		draw_string(ThemeDB.fallback_font, bat_r.position + Vector2(7.0, 17.0), "+", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.05, 0.08, 0.06))

		# Para-brisa trapezoidal inclinado
		var win_poly := PackedVector2Array([
			Vector2(bx + 12.0, by + bh * 0.33),
			Vector2(bx + bw - 12.0, by + bh * 0.33),
			Vector2(bx + bw - 18.0, by + bh * 0.43),
			Vector2(bx + 18.0, by + bh * 0.43),
		])
		draw_colored_polygon(win_poly, Color(_hp_col(p_win), 0.65))
		var win_ring := PackedVector2Array(win_poly)
		win_ring.append(win_poly[0])
		draw_polyline(win_ring, Color(0.86, 0.96, 1.0, 0.88), 1.5)

		# Teto / Cabine + Bancos estilizados
		var cab_r := Rect2(bx + 18.0, by + bh * 0.45, bw - 36.0, bh * 0.27)
		draw_rect(cab_r, Color(0.09, 0.14, 0.18, 0.92), true)
		draw_rect(cab_r, Color(0.42, 0.60, 0.72, 0.72), false, 1.4)

		# Tanque de Combustível traseiro
		var fuel_bg := Rect2(bx + 16.0, by + bh * 0.78, bw - 32.0, 22.0)
		var fuel_w := fuel_bg.size.x * clampf(car_ref.fuel / 100.0, 0.0, 1.0)
		draw_rect(fuel_bg, Color(0.07, 0.09, 0.11, 0.95), true)
		draw_rect(Rect2(fuel_bg.position, Vector2(fuel_w, 22.0)), Color(0.92, 0.66, 0.16, 0.94), true)
		draw_rect(fuel_bg, Color(0.76, 0.84, 0.90, 0.75), false, 1.2)
		draw_string(ThemeDB.fallback_font, fuel_bg.position + Vector2(10.0, 15.0), "GASOLINA %d%%" % int(car_ref.fuel), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.08, 0.08, 0.06))

		# Faróis dianteiros + lanternas traseiras
		var hl_col := Color(1.0, 0.94, 0.56, 0.98) if car_ref.headlights_on else Color(0.36, 0.44, 0.48, 0.80)
		draw_rect(Rect2(bx + 16.0, by - 2.0, 22.0, 7.0), hl_col, true)
		draw_rect(Rect2(bx + bw - 38.0, by - 2.0, 22.0, 7.0), hl_col, true)
		draw_rect(Rect2(bx + 14.0, by + bh - 5.0, 22.0, 6.0), Color(0.84, 0.18, 0.16, 0.92), true)
		draw_rect(Rect2(bx + bw - 36.0, by + bh - 5.0, 22.0, 6.0), Color(0.84, 0.18, 0.16, 0.92), true)

		draw_string(ThemeDB.fallback_font, Vector2(12.0, size.y - 8.0), "BLUEPRINT MECÂNICO • %d%% GERAL" % int((p_eng + p_bat + p_tir + p_brk + p_hod + p_win) / 6.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.68, 0.86, 0.96))
		draw_rect(rect, Color(0.30, 0.58, 0.74, 0.85), false, 1.8)


var stats: SurvivalStats
var systems: PZSystems
var player: ZomboidPlayer
var active_vehicle_cb: Callable
var radar_data_cb: Callable

var _root_panel: PanelContainer
var _tab_body: VBoxContainer
var _tab_buttons: Dictionary = {}
var _active_tab: String = "body"
var _selected_body_part: String = "Tórax"
var _chat_history: Array[String] = [
	"[Sistema] Rádio & Chat Co-op ativo. Sussurrar/Falar/Gritar também atraem zumbis!",
]
var _chat_log: RichTextLabel
var _chat_input: LineEdit
var _chat_mode: String = "Falar"
var _map_zoom_wide: bool = true


func _init() -> void:
	layer = 18
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false


func setup(s: SurvivalStats, sys: PZSystems, p: ZomboidPlayer, get_car_cb: Callable, get_radar_cb: Callable = Callable()) -> void:
	stats = s
	systems = sys
	player = p
	active_vehicle_cb = get_car_cb
	radar_data_cb = get_radar_cb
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
	_chat_history.append(line)
	if _chat_history.size() > 60:
		_chat_history.pop_front()
	if is_instance_valid(_chat_log):
		_chat_log.text = "\n".join(_chat_history)


func _build_shell() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.015, 0.020, 0.018, 0.72)
	add_child(bg)

	_root_panel = PanelContainer.new()
	_root_panel.anchor_left = 0.05
	_root_panel.anchor_top = 0.06
	_root_panel.anchor_right = 0.95
	_root_panel.anchor_bottom = 0.94
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.055, 0.066, 0.060, 0.97)
	sb.border_width_left = 2
	sb.border_width_top = 3
	sb.border_width_right = 2
	sb.border_width_bottom = 2
	sb.border_color = Color(0.72, 0.22, 0.18, 0.95)
	sb.corner_radius_top_left = 8
	sb.corner_radius_top_right = 8
	sb.corner_radius_bottom_right = 8
	sb.corner_radius_bottom_left = 8
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	sb.shadow_size = 16
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	_root_panel.add_theme_stylebox_override("panel", sb)
	add_child(_root_panel)

	var main_v := VBoxContainer.new()
	main_v.add_theme_constant_override("separation", 10)
	_root_panel.add_child(main_v)

	# Barra de abas estilo diário tático PZ com destaque na aba ativa
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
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
		_tab_buttons[tid] = b
		b.pressed.connect(func() -> void:
			_active_tab = tid
			_refresh_tab()
		)
		tabs.add_child(b)

	var close_b := _btn("X FECHAR", true)
	close_b.custom_minimum_size = Vector2(102, 38)
	close_b.pressed.connect(func() -> void:
		visible = false
		close_requested.emit()
	)
	tabs.add_child(close_b)

	var divider := ColorRect.new()
	divider.custom_minimum_size = Vector2(0, 2)
	divider.color = Color(0.42, 0.18, 0.15, 0.65)
	main_v.add_child(divider)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_v.add_child(scroll)

	_tab_body = VBoxContainer.new()
	_tab_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tab_body.add_theme_constant_override("separation", 10)
	scroll.add_child(_tab_body)


func _style_active_tabs() -> void:
	for tid in _tab_buttons:
		var b: Button = _tab_buttons[tid]
		var is_cur: bool = (tid == _active_tab)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.24, 0.11, 0.10, 0.98) if is_cur else Color(0.10, 0.13, 0.11, 0.92)
		sb.border_width_bottom = 3 if is_cur else 1
		sb.border_color = Color(0.96, 0.36, 0.24) if is_cur else Color(0.30, 0.38, 0.32)
		sb.corner_radius_top_left = 4
		sb.corner_radius_top_right = 4
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", sb)
		b.add_theme_color_override("font_color", Color(1.0, 0.95, 0.82) if is_cur else Color(0.76, 0.80, 0.74))


func _clear_body() -> void:
	for c in _tab_body.get_children():
		c.queue_free()


func _refresh_tab() -> void:
	_style_active_tabs()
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


# === ABA 1: CORPO (DIAGRAMA ANATÔMICO CLICÁVEL + BARRAS DE VITAIS + TRATAMENTO + SKILLS) ===
func _fill_body_tab() -> void:
	var split := HBoxContainer.new()
	split.add_theme_constant_override("separation", 14)
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tab_body.add_child(split)

	# Coluna Esquerda: Silhueta Anatômica Clicável
	var left_v := VBoxContainer.new()
	left_v.custom_minimum_size = Vector2(230, 0)
	left_v.add_theme_constant_override("separation", 8)
	split.add_child(left_v)

	var diag := _PZBodyDiagram.new()
	diag.stats_ref = stats
	diag.selected_part = _selected_body_part
	diag.size_flags_vertical = Control.SIZE_EXPAND_FILL
	diag.part_selected.connect(func(p_name: String) -> void:
		_selected_body_part = p_name
		_refresh_tab()
	)
	left_v.add_child(diag)

	# Coluna Direita: Inspetor da Parte + Vitais + Ações de Descanso/Exercício + Skills
	var right_v := VBoxContainer.new()
	right_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_v.add_theme_constant_override("separation", 10)
	split.add_child(right_v)

	# Cartão de inspeção da parte selecionada
	var bp: Dictionary = stats.body_parts.get(_selected_body_part, {"wound": "none", "bandaged": false, "dirty": false, "splinted": false})
	var is_hurt: bool = bp["wound"] != "none"
	var pcard := _make_subcard(Color(0.86, 0.26, 0.22) if is_hurt else Color(0.32, 0.72, 0.36))
	right_v.add_child(pcard)
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 6)
	pcard.add_child(pv)

	var w_txt := "SAUDÁVEL (SEM FERIMENTOS)" if not is_hurt else ("FERIMENTO: " + str(bp["wound"]).to_upper())
	if bp.get("bandaged", false):
		w_txt += " • BANDAGEM SUJA!" if bp.get("dirty", false) else " • ENFAIXADO"
	if bp.get("splinted", false):
		w_txt += " • COM TALA"
	var phdr := Label.new()
	phdr.text = "PARTE SELECIONADA: %s   —   %s" % [_selected_body_part.to_upper(), w_txt]
	phdr.add_theme_font_size_override("font_size", 14)
	phdr.add_theme_color_override("font_color", Color(0.98, 0.42, 0.34) if is_hurt else Color(0.70, 0.94, 0.64))
	pv.add_child(phdr)

	var treat_row := HBoxContainer.new()
	treat_row.add_theme_constant_override("separation", 6)
	pv.add_child(treat_row)
	for tpair in [["Enfaixar (Bandagem)", "bandage"], ["Costurar (Agulha)", "stitch"], ["Aplicar Tala", "splint"]]:
		var tb := _btn(tpair[0], is_hurt and tpair[1] == "bandage")
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var mode_t: String = tpair[1]
		tb.pressed.connect(func() -> void:
			stats.treat_part(_selected_body_part, mode_t)
			_refresh_tab()
		)
		treat_row.add_child(tb)

	# Grade de Barras Visuais de Vitais
	var vcard := _make_subcard(Color(0.42, 0.56, 0.46))
	right_v.add_child(vcard)
	var vgrid := GridContainer.new()
	vgrid.columns = 2
	vgrid.add_theme_constant_override("h_separation", 14)
	vgrid.add_theme_constant_override("v_separation", 6)
	vcard.add_child(vgrid)

	vgrid.add_child(_make_meter("Saúde (HP)", stats.health, 100.0, Color(0.84, 0.22, 0.20), "%d%%" % int(stats.health)))
	vgrid.add_child(_make_meter("Energia / Stamina", stats.stamina, 100.0, Color(0.38, 0.78, 0.34), "%d%%" % int(stats.stamina)))
	vgrid.add_child(_make_meter("Fadiga / Sono", stats.fatigue, 100.0, Color(0.54, 0.48, 0.86), "%d%%" % int(stats.fatigue)))
	vgrid.add_child(_make_meter("Estresse / Pânico", maxf(stats.stress, stats.panic), 100.0, Color(0.90, 0.56, 0.20), "%d%%" % int(maxf(stats.stress, stats.panic))))
	vgrid.add_child(_make_meter("Umidade / Chuva", stats.wetness, 100.0, Color(0.28, 0.68, 0.90), "%d%%  (%.1f°C)" % [int(stats.wetness), stats.body_temp]))
	vgrid.add_child(_make_meter("Bateria Lanterna", stats.flashlight_battery, 100.0, Color(0.92, 0.82, 0.32), "%d%%  |  %.1fkg" % [int(stats.flashlight_battery), stats.weight_kg]))

	# Descanso e Exercício
	var act_row := HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 6)
	right_v.add_child(act_row)
	for pair in [["DORMIR 4H", "sleep"], ["FLEXÕES (+Força)", "pushups"], ["AGACHAM. (+Fit)", "squats"], ["ABDOMINAIS", "situps"]]:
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

	# Skills com barrinhas de nível (0–10)
	var scard := _make_subcard(Color(0.76, 0.64, 0.28))
	right_v.add_child(scard)
	var sgrid := GridContainer.new()
	sgrid.columns = 4
	sgrid.add_theme_constant_override("h_separation", 10)
	sgrid.add_theme_constant_override("v_separation", 5)
	scard.add_child(sgrid)
	for sk in [
		["Carpintaria", "carpentry"], ["Mira", "aiming"], ["Força", "strength"], ["Fitness", "fitness"],
		["Medicina", "medical"], ["Mecânica", "mechanics"], ["Culinária", "cooking"], ["Agricultura", "farming"],
	]:
		var lvl := int(stats.skills.get(sk[1], 0))
		sgrid.add_child(_make_meter(sk[0], float(lvl), 10.0, Color(0.86, 0.72, 0.26), "Nv.%d" % lvl))


# === ABA 2: MOCHILA (BARRA DE PESO + CATEGORIAS COM CORES) ===
func _fill_inventory_tab() -> void:
	var cw := stats.get_carry_weight()
	var mw := stats.get_max_carry_weight()
	var over := cw > mw
	var top_card := _make_subcard(Color(0.90, 0.26, 0.22) if over else Color(0.46, 0.68, 0.44))
	_tab_body.add_child(top_card)
	var tv := HBoxContainer.new()
	tv.add_theme_constant_override("separation", 16)
	top_card.add_child(tv)
	tv.add_child(_make_meter("Peso na Mochila" + (" (SOBRECARREGADO!)" if over else ""), cw, mw, Color(0.92, 0.26, 0.20) if over else Color(0.44, 0.78, 0.38), "%.1f / %.1f kg" % [cw, mw]))
	tv.add_child(_make_meter("Pente Pistola 9mm", float(stats.pistol_mag), float(stats.pistol_max_mag), Color(0.88, 0.74, 0.26), "%d/%d (+%d)" % [stats.pistol_mag, stats.pistol_max_mag, stats.pistol_reserve]))
	tv.add_child(_make_meter("Durabilidade Arma", stats.weapon_durability, 100.0, Color(0.46, 0.74, 0.90), "%d%%" % int(stats.weapon_durability)))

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
		var accent := _item_accent(item_id)
		var b := _btn("%s  x%d   •   %.1f kg   [USAR]" % [meta["name"], qty, float(meta["w"]) * float(qty)], false, accent)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var key: String = item_id
		b.pressed.connect(func() -> void:
			var car: ZomboidVehicle = active_vehicle_cb.call() if active_vehicle_cb.is_valid() else null
			stats.use_item(key, car)
			_refresh_tab()
		)
		grid.add_child(b)


func _item_accent(item_id: String) -> Color:
	if item_id in ["bandage", "sterilized_bandage", "dirty_bandage", "alcohol", "needle", "splint", "painkiller", "antibiotics", "vitamins"]:
		return Color(0.88, 0.28, 0.26)
	if item_id in ["food", "food_stale", "food_rotten", "berries"]:
		return Color(0.90, 0.66, 0.22)
	if item_id in ["water", "tainted_water"]:
		return Color(0.28, 0.70, 0.92)
	if item_id in ["fuel", "ammo", "mag", "molotov", "battery"]:
		return Color(0.92, 0.48, 0.16)
	return Color(0.56, 0.74, 0.48)


# === ABA 3: CRIAR / BASE 3D (CATEGORIZADA COM CHIPS VERDE/VERMELHO DE RECURSOS) ===
func _fill_craft_tab() -> void:
	var sections := [
		["DEFESA & BASE 3D", Color(0.86, 0.56, 0.22), [
			["Barricar Porta (3D c/ Pregos)", "barricade", {"plank": 1, "nails": 1}],
			["Construir Barril Coletor 3D", "rain_collector", {"plank": 2}],
			["Corda de Lençol na Janela (3D)", "sheet_rope", {"ripped_sheet": 2}],
			["Abrir / Fechar Cortinas Plissadas", "curtains", {}],
			["Reivindicar Safehouse (Casa)", "safehouse", {}],
			["Desmontar Móvel (+Tábuas/Pregos)", "disassemble", {}],
		]],
		["FOGO, COMBATE & SOBREVIVÊNCIA", Color(0.94, 0.34, 0.18), [
			["Acender Fogueira 3D c/ Tripé", "campfire", {}],
			["Ferver Água na Fogueira/Fogão", "boil_water", {"tainted_water": 1}],
			["Criar Coquetel Molotov", "molotov", {"alcohol": 1, "ripped_sheet": 1}],
			["Lançar Molotov à Frente!", "throw_molotov", {"molotov": 1}],
			["Pular Janela / Cerca [V]", "window_jump", {}],
			["Enterrar Cadáveres em Covas 3D", "bury_corpses", {}],
		]],
		["SAÚDE, HORTA & COLETA", Color(0.36, 0.78, 0.44), [
			["Esterilizar Bandagem", "sterilize", {"bandage": 1, "alcohol": 1}],
			["Fazer Tala Improvisada", "splint", {"plank": 1}],
			["Rasgar Roupa (+2 Tecidos)", "rip_clothes", {}],
			["Plantar / Regar / Colher Horta 3D", "farm", {}],
			["Coletar na Mata (Foraging)", "forage", {}],
			["Assistir Life & Living TV (+XP)", "watch_tv", {}],
		]],
	]

	for sec in sections:
		var sh := Label.new()
		sh.text = str(sec[0])
		sh.add_theme_font_size_override("font_size", 13)
		sh.add_theme_color_override("font_color", sec[1])
		_tab_body.add_child(sh)

		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 8)
		grid.add_theme_constant_override("v_separation", 6)
		_tab_body.add_child(grid)

		for r in sec[2]:
			var reqs: Dictionary = r[2]
			var can_craft := true
			var req_txt := ""
			for rk in reqs:
				var need := int(reqs[rk])
				var have := int(stats.inventory.get(rk, 0))
				if have < need:
					can_craft = false
				var rname: String = str(SurvivalStats.ITEM_META.get(rk, {"name": rk})["name"]).split(" ")[0]
				req_txt += " [%s %d/%d]" % [rname, have, need]
			var accent: Color = (Color(0.36, 0.80, 0.44) if can_craft else Color(0.76, 0.24, 0.22)) if not reqs.is_empty() else sec[1]
			var b := _btn(str(r[0]) + req_txt, r[1] == "throw_molotov" or r[1] == "campfire", accent)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var aid: String = r[1]
			b.pressed.connect(func() -> void:
				systems.craft_or_action(aid)
				_refresh_tab()
			)
			grid.add_child(b)


# === ABA 4: CARRO (BLUEPRINT TOP-DOWN + TELEMETRIA + AÇÕES MECÂNICAS) ===
func _fill_car_tab() -> void:
	var car: ZomboidVehicle = active_vehicle_cb.call() if active_vehicle_cb.is_valid() else null
	if car == null:
		var ec := _make_subcard(Color(0.84, 0.62, 0.22))
		_tab_body.add_child(ec)
		var empty_l := Label.new()
		empty_l.text = "NENHUM VEÍCULO PRÓXIMO\n\nAproxime-se ou entre em um dos carros na garagem/rua para inspecionar o Blueprint Mecânico, fazer Ligação Direta (Hotwire), sifonar gasolina, reparar peças ou ativar alarme/piloto automático!"
		empty_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_l.add_theme_font_size_override("font_size", 14)
		empty_l.add_theme_color_override("font_color", Color(0.92, 0.88, 0.72))
		ec.add_child(empty_l)
		return

	var split := HBoxContainer.new()
	split.add_theme_constant_override("separation", 14)
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tab_body.add_child(split)

	# Coluna Esquerda: Blueprint Top-Down do Veículo!
	var diagram := _PZCarDiagram.new()
	diagram.car_ref = car
	diagram.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_child(diagram)

	# Coluna Direita: Telemetria + Barras por Peça + Ações
	var rv := VBoxContainer.new()
	rv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rv.add_theme_constant_override("separation", 9)
	split.add_child(rv)

	var key_ok := car.has_key or car.hotwired
	var key_txt := "COM CHAVE" if car.has_key else ("HOTWIRE ATIVO" if car.hotwired else "SEM CHAVE — FAÇA HOTWIRE!")
	var hcard := _make_subcard(Color(0.32, 0.78, 0.42) if key_ok else Color(0.92, 0.30, 0.22))
	rv.add_child(hcard)
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 4)
	hcard.add_child(hv)
	var title := Label.new()
	title.text = "%s   •   %s" % [car.get_display_name().to_upper(), key_txt]
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", Color(0.96, 0.94, 0.82))
	hv.add_child(title)
	hv.add_child(_make_meter("Tanque de Combustível", car.fuel, 100.0, Color(0.90, 0.66, 0.16), "%d%%  |  Alarme: %s  |  Piloto Auto: %s" % [int(car.fuel), "ON" if car.alarm_active else "OFF", "ON" if car.cruise_control else "OFF"]))

	# Barras de integridade por peça
	var pcard := _make_subcard(Color(0.34, 0.56, 0.72))
	rv.add_child(pcard)
	var pgrid := GridContainer.new()
	pgrid.columns = 2
	pgrid.add_theme_constant_override("h_separation", 12)
	pgrid.add_theme_constant_override("v_separation", 6)
	pcard.add_child(pgrid)
	for pk in [["engine", "Motor"], ["battery", "Bateria"], ["tires", "Pneus"], ["brakes", "Freios"], ["hood", "Capô"], ["windshield", "Para-brisa"]]:
		var val := float(car.parts.get(pk[0], 100.0))
		var col := Color(0.36, 0.82, 0.40) if val >= 65.0 else (Color(0.92, 0.70, 0.20) if val >= 35.0 else Color(0.94, 0.24, 0.20))
		pgrid.add_child(_make_meter(pk[1], val, 100.0, col, "%d%%" % int(val)))

	# Grade de Ações Mecânicas
	var agrid := GridContainer.new()
	agrid.columns = 2
	agrid.add_theme_constant_override("h_separation", 8)
	agrid.add_theme_constant_override("v_separation", 6)
	rv.add_child(agrid)

	var b_hot := _btn("Ligação Direta (Hotwire)", not key_ok, Color(0.92, 0.58, 0.16))
	b_hot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_hot.pressed.connect(func() -> void:
		var res := car.try_hotwire(int(stats.skills.get("mechanics", 0)))
		stats.status_message.emit(str(res["msg"]))
		if res.get("alarm", false):
			systems.trigger_alarm(car.global_position)
		_refresh_tab()
	)
	agrid.add_child(b_hot)

	var b_siph := _btn("Sifonar Gasolina (+Galão)", false, Color(0.90, 0.68, 0.20))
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

	var b_rep := _btn("Reparar Motor & Capô (+28%)", false, Color(0.38, 0.78, 0.44))
	b_rep.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_rep.pressed.connect(func() -> void:
		car.repair_part("engine", 28.0)
		car.repair_part("hood", 22.0)
		stats.add_xp("mechanics", 16.0)
		if has_node("/root/PZAudio"):
			get_node("/root/PZAudio").play_sfx("hammer", -6.0)
		stats.status_message.emit("Motor e capô reparados! (+Mecânica)")
		_refresh_tab()
	)
	agrid.add_child(b_rep)

	var b_tir := _btn("Revisar Pneus, Freios & Bateria", false, Color(0.38, 0.78, 0.44))
	b_tir.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_tir.pressed.connect(func() -> void:
		car.repair_part("tires", 30.0)
		car.repair_part("brakes", 30.0)
		car.repair_part("battery", 25.0)
		car.repair_part("windshield", 25.0)
		stats.add_xp("mechanics", 14.0)
		stats.status_message.emit("Pneus, freios, bateria e para-brisa revisados!")
		_refresh_tab()
	)
	agrid.add_child(b_tir)

	var b_alm := _btn("Alarme / Sirene: " + ("LIGADO" if car.alarm_active else "DESLIG."), false, Color(0.90, 0.28, 0.24))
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

	var b_cru := _btn("Piloto Automático: " + ("ON" if car.cruise_control else "OFF"), false, Color(0.34, 0.70, 0.90))
	b_cru.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_cru.pressed.connect(func() -> void:
		var on := car.toggle_cruise()
		stats.status_message.emit("Piloto Automático: " + ("ON" if on else "OFF"))
		_refresh_tab()
	)
	agrid.add_child(b_cru)


# === ABA 5: MAPA PERGAMINHO TÁTICO COM ZOOM, LEGENDA E PINS ===
func _fill_map_tab() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	_tab_body.add_child(row)
	for mspec in [
		["+ PIN BASE", "BASE", Color(0.24, 0.78, 0.30)],
		["+ PIN LOOT", "LOOT", Color(0.92, 0.76, 0.20)],
		["+ PIN PERIGO", "PERIGO", Color(0.92, 0.22, 0.18)],
		["+ PIN CARRO", "CARRO", Color(0.28, 0.56, 0.94)],
	]:
		var mb := _btn(mspec[0], false, mspec[2])
		mb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var lbl_m: String = mspec[1]
		var col_m: Color = mspec[2]
		mb.pressed.connect(func() -> void:
			if has_node("/root/PZConfig"):
				get_node("/root/PZConfig").add_map_marker(Vector2(player.global_position.x, player.global_position.z), lbl_m, col_m)
			_refresh_tab()
		)
		row.add_child(mb)

	var zoom_b := _btn("ZOOM: " + ("GERAL" if _map_zoom_wide else "PERTO"), false, Color(0.76, 0.72, 0.54))
	zoom_b.custom_minimum_size = Vector2(118, 36)
	zoom_b.pressed.connect(func() -> void:
		_map_zoom_wide = not _map_zoom_wide
		_refresh_tab()
	)
	row.add_child(zoom_b)

	var big_map := ZomboidMinimap.new()
	big_map.custom_minimum_size = Vector2(0, 310)
	big_map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	big_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	big_map.show_labels = true
	big_map.world_span = 76.0 if _map_zoom_wide else 38.0
	var v_pos: Array[Vector3] = []
	var z_pos: Array[Vector3] = []
	var tm_arr: Array[Dictionary] = []
	if radar_data_cb.is_valid():
		var rd: Dictionary = radar_data_cb.call()
		v_pos = rd.get("vehicles", [])
		z_pos = rd.get("zombies", [])
		tm_arr = rd.get("teammates", [])
	big_map.update_radar(player.global_position, player._facing_dir, v_pos, z_pos, tm_arr)
	_tab_body.add_child(big_map)

	var leg_card := _make_subcard(Color(0.62, 0.56, 0.42))
	_tab_body.add_child(leg_card)
	var lines := "Legenda: [Seta Vermelha] Você  •  [Ciano] Amigos Co-op  •  [Azul] Carros  •  [Verde] Safehouse  |  Anotações: "
	if has_node("/root/PZConfig"):
		var markers: Array = get_node("/root/PZConfig").map_markers
		if markers.is_empty():
			lines += "nenhum marcador ainda."
		else:
			var m_parts: Array[String] = []
			for mk in markers:
				var p2: Vector2 = mk["pos"]
				m_parts.append("[%s] (%.0f,%.0f)" % [mk["label"], p2.x, p2.y])
			lines += " • ".join(m_parts)
	var list_lbl := Label.new()
	list_lbl.text = lines
	list_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	list_lbl.add_theme_font_size_override("font_size", 12)
	list_lbl.add_theme_color_override("font_color", Color(0.90, 0.86, 0.72))
	leg_card.add_child(list_lbl)


# === ABA 6: REDE / MULTIPLAYER CO-OP & RÁDIO SINCRONIZADO ===
func _fill_net_tab() -> void:
	var nm: Node = get_node("/root/NetManager") if has_node("/root/NetManager") else null
	var summary: String = str(nm.get_connection_summary()) if nm != null else "OFFLINE"
	var sh: String = "Protegida" if (has_node("/root/PZConfig") and bool(get_node("/root/PZConfig").safehouse_claimed)) else "Livre"

	var top_bar := _make_subcard(Color(0.30, 0.72, 0.90) if (nm != null and nm.is_online) else Color(0.54, 0.58, 0.52))
	_tab_body.add_child(top_bar)
	var th := HBoxContainer.new()
	th.add_theme_constant_override("separation", 10)
	top_bar.add_child(th)
	var info := Label.new()
	info.text = "REDE: %s   |   Safehouse: %s" % [summary, sh]
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_font_size_override("font_size", 14)
	info.add_theme_color_override("font_color", Color(0.76, 0.94, 0.86))
	th.add_child(info)

	if nm != null:
		var pvp_b := _btn("PvP: " + ("ON" if nm.pvp_enabled else "OFF"), nm.pvp_enabled, Color(0.90, 0.30, 0.24))
		pvp_b.custom_minimum_size = Vector2(96, 32)
		pvp_b.pressed.connect(func() -> void:
			nm.pvp_enabled = not nm.pvp_enabled
			_refresh_tab()
		)
		th.add_child(pvp_b)

	var split := HBoxContainer.new()
	split.add_theme_constant_override("separation", 12)
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tab_body.add_child(split)

	# Coluna Esquerda: Equipe Online + Callouts Rápidos de Rádio
	var lv := VBoxContainer.new()
	lv.custom_minimum_size = Vector2(265, 0)
	lv.add_theme_constant_override("separation", 8)
	split.add_child(lv)

	var rcard := _make_subcard(Color(0.32, 0.74, 0.86))
	rcard.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lv.add_child(rcard)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 6)
	rcard.add_child(rv)
	var rh := Label.new()
	rh.text = "SOBREVIVENTES NA SALA"
	rh.add_theme_font_size_override("font_size", 12)
	rh.add_theme_color_override("font_color", Color(0.68, 0.88, 0.96))
	rv.add_child(rh)

	var local_nick := str(nm.local_name) if nm != null else "Você"
	rv.add_child(_make_meter("%s (Você)" % local_nick, stats.health, 100.0, Color(0.38, 0.82, 0.42), "HP %d%%" % int(stats.health)))

	if nm != null and not nm.peer_stats.is_empty():
		for pid in nm.peer_stats:
			var ps: Dictionary = nm.peer_stats[pid]
			var pdist := player.global_position.distance_to(ps["pos"])
			var st_tag := "CARRO" if bool(ps.get("driving", false)) else ("SANGRANDO!" if bool(ps.get("bleeding", false)) else "%.0fm" % pdist)
			var col := Color(0.92, 0.24, 0.22) if bool(ps.get("bleeding", false)) else Color(0.28, 0.78, 0.94)
			rv.add_child(_make_meter(str(ps.get("name", "Amigo")), float(ps.get("hp", 100.0)), 100.0, col, st_tag))
	else:
		var none_l := Label.new()
		none_l.text = "Aguardando amigos no Wi-Fi...\n(Menu > Multiplayer > Criar/Entrar)"
		none_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		none_l.add_theme_font_size_override("font_size", 12)
		none_l.add_theme_color_override("font_color", Color(0.66, 0.72, 0.68))
		rv.add_child(none_l)

	# 4 Callouts táticos de rádio com 1 toque!
	var ch := Label.new()
	ch.text = "RÁDIO RÁPIDO (1 TOQUE):"
	ch.add_theme_font_size_override("font_size", 11)
	ch.add_theme_color_override("font_color", Color(0.92, 0.78, 0.36))
	lv.add_child(ch)
	for ctxt in ["HORDA AQUI!", "PRECISO DE CURATIVO!", "VEM PRO CARRO!", "BASE SEGURA!"]:
		var cb := _btn(ctxt, false, Color(0.88, 0.66, 0.22))
		cb.custom_minimum_size = Vector2(0, 32)
		var msg_c: String = ctxt
		cb.pressed.connect(func() -> void:
			append_chat("[Rádio] Você: %s" % msg_c)
			chat_sent.emit("Rádio", msg_c)
		)
		lv.add_child(cb)

	# Coluna Direita: Log do Chat + Envio
	var chat_v := VBoxContainer.new()
	chat_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chat_v.add_theme_constant_override("separation", 8)
	split.add_child(chat_v)

	var log_card := _make_subcard(Color(0.36, 0.44, 0.38))
	log_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	chat_v.add_child(log_card)

	_chat_log = RichTextLabel.new()
	_chat_log.custom_minimum_size = Vector2(0, 220)
	_chat_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_chat_log.text = "\n".join(_chat_history)
	_chat_log.add_theme_font_size_override("normal_font_size", 13)
	log_card.add_child(_chat_log)

	var chat_row := HBoxContainer.new()
	chat_row.add_theme_constant_override("separation", 6)
	chat_v.add_child(chat_row)

	var mode_btn := _btn(_chat_mode, false, Color(0.88, 0.70, 0.24))
	mode_btn.custom_minimum_size = Vector2(96, 38)
	mode_btn.pressed.connect(func() -> void:
		if _chat_mode == "Falar":
			_chat_mode = "Sussurrar"
		elif _chat_mode == "Sussurrar":
			_chat_mode = "Gritar"
		elif _chat_mode == "Gritar":
			_chat_mode = "Rádio"
		else:
			_chat_mode = "Falar"
		mode_btn.text = _chat_mode
	)
	chat_row.add_child(mode_btn)

	_chat_input = LineEdit.new()
	_chat_input.placeholder_text = "Mensagem para equipe..."
	_chat_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chat_row.add_child(_chat_input)

	var send_btn := _btn("ENVIAR", true)
	send_btn.custom_minimum_size = Vector2(92, 38)
	send_btn.pressed.connect(func() -> void:
		var txt := _chat_input.text.strip_edges()
		if not txt.is_empty():
			append_chat("[%s] Você: %s" % [_chat_mode, txt])
			chat_sent.emit(_chat_mode, txt)
			_chat_input.text = ""
	)
	chat_row.add_child(send_btn)


# === COMPONENTES VISUAIS DE UI ===
func _make_subcard(accent: Color) -> PanelContainer:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.085, 0.102, 0.094, 0.92)
	sb.border_width_left = 3
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.border_color = accent
	sb.corner_radius_top_left = 5
	sb.corner_radius_top_right = 5
	sb.corner_radius_bottom_right = 5
	sb.corner_radius_bottom_left = 5
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 9
	sb.content_margin_bottom = 9
	pc.add_theme_stylebox_override("panel", sb)
	return pc


func _make_meter(label_txt: String, val: float, max_v: float, col: Color, right_txt: String) -> VBoxContainer:
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 3)
	var row := HBoxContainer.new()
	var l1 := Label.new()
	l1.text = label_txt
	l1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l1.add_theme_font_size_override("font_size", 11)
	l1.add_theme_color_override("font_color", Color(0.84, 0.88, 0.82))
	row.add_child(l1)
	var l2 := Label.new()
	l2.text = right_txt
	l2.add_theme_font_size_override("font_size", 11)
	l2.add_theme_color_override("font_color", col)
	row.add_child(l2)
	vb.add_child(row)

	var pb := ProgressBar.new()
	pb.min_value = 0.0
	pb.max_value = max_v
	pb.value = clampf(val, 0.0, max_v)
	pb.show_percentage = false
	pb.custom_minimum_size = Vector2(0, 8)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.03, 0.04, 0.035, 0.95)
	bg.corner_radius_top_left = 3
	bg.corner_radius_top_right = 3
	bg.corner_radius_bottom_right = 3
	bg.corner_radius_bottom_left = 3
	var fill := StyleBoxFlat.new()
	fill.bg_color = col
	fill.corner_radius_top_left = 3
	fill.corner_radius_top_right = 3
	fill.corner_radius_bottom_right = 3
	fill.corner_radius_bottom_left = 3
	pb.add_theme_stylebox_override("background", bg)
	pb.add_theme_stylebox_override("fill", fill)
	vb.add_child(pb)
	return vb


func _btn(txt: String, primary: bool, accent: Color = Color(0.45, 0.56, 0.44)) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(0, 36)
	b.add_theme_font_size_override("font_size", 12)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.54, 0.14, 0.12, 0.95) if primary else Color(0.11, 0.14, 0.12, 0.94)
	sb.border_width_left = 3
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.border_color = Color(0.96, 0.42, 0.28) if primary else accent
	sb.corner_radius_top_left = 4
	sb.corner_radius_top_right = 4
	sb.corner_radius_bottom_right = 4
	sb.corner_radius_bottom_left = 4
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	var hov := sb.duplicate() as StyleBoxFlat
	hov.bg_color = Color(0.68, 0.18, 0.15, 1.0) if primary else Color(0.18, 0.22, 0.19, 0.98)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", hov)
	b.add_theme_stylebox_override("pressed", sb)
	b.add_theme_color_override("font_color", Color(0.96, 0.95, 0.90))
	return b
