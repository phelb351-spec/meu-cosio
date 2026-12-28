extends Control
class_name ZomboidMinimap

# Mapa Tático / Minimapa Pergaminho estilo Project Zomboid (v12):
# Grade cartográfica, rosa dos ventos, faixas de estrada, rótulos de locais,
# colegas Co-op em ciano, zumbis próximos, Safehouse hachurada e marcadores!

var player_pos: Vector3 = Vector3.ZERO
var player_dir: Vector3 = Vector3(0.0, 0.0, -1.0)
var vehicle_positions: Array[Vector3] = []
var zombie_positions: Array[Vector3] = []
var teammate_markers: Array[Dictionary] = []   # [{"pos": Vector3, "name": String}]
var world_span: float = 52.0
var show_labels: bool = false
var _redraw_accum: float = 0.2


func update_radar(
	p_pos: Vector3,
	p_dir: Vector3,
	v_pos: Array[Vector3],
	z_pos: Array[Vector3],
	teammates: Array[Dictionary] = []
) -> void:
	player_pos = p_pos
	player_dir = p_dir
	vehicle_positions = v_pos
	zombie_positions = z_pos
	teammate_markers = teammates
	_redraw_accum += 0.0166
	if _redraw_accum >= 0.12 or show_labels:
		_redraw_accum = 0.0
		queue_redraw()


func _world_to_map(wx: float, wz: float) -> Vector2:
	var c := size * 0.5
	var sc := minf(size.x, size.y) / world_span
	return Vector2(
		c.x + (wx - player_pos.x) * sc,
		c.y + (wz - player_pos.z) * sc
	)


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	if size.x < 4.0 or size.y < 4.0:
		return

	# Papel pergaminho envelhecido estilo Project Zomboid
	draw_rect(rect, Color(0.87, 0.84, 0.75, 0.96), true)
	var sc := minf(size.x, size.y) / world_span

	# Grade cartográfica sutil (a cada 10m no mundo)
	var grid_col := Color(0.68, 0.65, 0.56, 0.34)
	for gx in range(-50, 60, 10):
		var p_top := _world_to_map(float(gx), -60.0)
		var p_bot := _world_to_map(float(gx), 60.0)
		if p_top.x >= 0.0 and p_top.x <= size.x:
			draw_line(Vector2(p_top.x, 0.0), Vector2(p_bot.x, size.y), grid_col, 1.0)
	for gz in range(-50, 60, 10):
		var p_l := _world_to_map(-60.0, float(gz))
		var p_r := _world_to_map(60.0, float(gz))
		if p_l.y >= 0.0 and p_l.y <= size.y:
			draw_line(Vector2(0.0, p_l.y), Vector2(size.x, p_r.y), grid_col, 1.0)

	# Quintais arborizados, mata e fazenda
	_draw_world_rect(Rect2(-48.0, -13.1, 31.0, 48.0), Color(0.73, 0.79, 0.64, 0.72), sc)
	_draw_world_rect(Rect2(-17.0, -13.1, 21.0, 27.6), Color(0.75, 0.81, 0.67, 0.90), sc, Color(0.56, 0.62, 0.48, 0.55))
	_draw_world_rect(Rect2(4.6, -3.5, 16.0, 15.0), Color(0.78, 0.72, 0.59, 0.92), sc, Color(0.58, 0.52, 0.40, 0.55))

	# Calçadas e Estradas asfaltadas com faixa central tracejada
	_draw_world_rect(Rect2(-48.0, -22.8, 96.0, 9.6), Color(0.74, 0.72, 0.66, 0.95), sc)
	_draw_world_rect(Rect2(-48.0, -21.6, 96.0, 7.2), Color(0.42, 0.44, 0.46, 0.96), sc, Color(0.24, 0.25, 0.27, 0.9))
	_draw_world_rect(Rect2(23.4, -48.0, 7.2, 96.0), Color(0.42, 0.44, 0.46, 0.96), sc, Color(0.24, 0.25, 0.27, 0.9))
	_draw_world_rect(Rect2(-15.5, -28.0, 30.5, 6.8), Color(0.54, 0.55, 0.57, 0.95), sc)
	_draw_world_rect(Rect2(-11.6, -14.0, 5.8, 6.2), Color(0.71, 0.68, 0.60, 0.95), sc)
	_draw_world_rect(Rect2(2.2, -14.0, 1.8, 31.5), Color(0.71, 0.68, 0.60, 0.95), sc)

	# Faixas tracejadas amarelas no meio das avenidas
	var dash_col := Color(0.88, 0.76, 0.34, 0.72)
	for dx in range(-44, 44, 5):
		var d0 := _world_to_map(float(dx), -18.0)
		var d1 := _world_to_map(float(dx) + 2.4, -18.0)
		if rect.has_point(d0) and rect.has_point(d1):
			draw_line(d0, d1, dash_col, 1.2)
	for dz in range(-44, 44, 5):
		var v0 := _world_to_map(27.0, float(dz))
		var v1 := _world_to_map(27.0, float(dz) + 2.4)
		if rect.has_point(v0) and rect.has_point(v1):
			draw_line(v0, v1, dash_col, 1.2)

	# Edificações com sombra projetada e contornos arquitetônicos
	for bspec in [
		[Rect2(-14.7, -7.9, 8.4, 6.6), Color(0.80, 0.58, 0.36, 0.98), Color(0.32, 0.20, 0.12, 0.95), "CASA INICIAL"],
		[Rect2(-12.9, 6.7, 6.8, 5.6), Color(0.74, 0.52, 0.34, 0.98), Color(0.30, 0.18, 0.10, 0.95), "GALPÃO"],
		[Rect2(-13.0, -36.0, 18.0, 8.5), Color(0.64, 0.36, 0.32, 0.98), Color(0.28, 0.14, 0.12, 0.95), "OFICINA / GARAGEM"],
	]:
		var wr: Rect2 = bspec[0]
		var sh_wr := Rect2(wr.position + Vector2(0.45, 0.45), wr.size)
		_draw_world_rect(sh_wr, Color(0.18, 0.16, 0.12, 0.28), sc)
		_draw_world_rect(wr, bspec[1], sc, bspec[2])
		if show_labels:
			var center_m := _world_to_map(wr.position.x + wr.size.x * 0.5, wr.position.y + wr.size.y * 0.5)
			if rect.has_point(center_m):
				draw_string(ThemeDB.fallback_font, center_m + Vector2(-28.0, 4.0), str(bspec[3]), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.16, 0.12, 0.08, 0.92))

	if show_labels:
		var road_lbl := _world_to_map(12.0, -19.2)
		if rect.has_point(road_lbl):
			draw_string(ThemeDB.fallback_font, road_lbl, "ESTRADA KNOX", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.92, 0.90, 0.82, 0.85))
		var farm_lbl := _world_to_map(9.0, 3.0)
		if rect.has_point(farm_lbl):
			draw_string(ThemeDB.fallback_font, farm_lbl, "CURRAL / HORTA", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.32, 0.24, 0.14, 0.86))

	# Safehouse reivindicada (borda verde destacada estilo PZ)
	if has_node("/root/PZConfig") and bool(get_node("/root/PZConfig").safehouse_claimed):
		var shr: Rect2 = get_node("/root/PZConfig").safehouse_rect
		_draw_world_rect(shr, Color(0.20, 0.72, 0.28, 0.24), sc, Color(0.12, 0.58, 0.20, 0.96))

	# Zumbis próximos (pontos vermelho-escuros sutis)
	for zp in zombie_positions:
		var zm := _world_to_map(zp.x, zp.z)
		if rect.has_point(zm) and zp.distance_to(player_pos) < 22.0:
			draw_circle(zm, 2.2 if not show_labels else 3.0, Color(0.76, 0.14, 0.12, 0.78))

	# Veículos (ícones azul-aço com para-brisa)
	for vp in vehicle_positions:
		var mp := _world_to_map(vp.x, vp.z)
		if rect.has_point(mp):
			var vr := Rect2(mp - Vector2(4.2, 2.5), Vector2(8.4, 5.0))
			draw_rect(vr, Color(0.14, 0.24, 0.44, 0.96), true)
			draw_rect(vr, Color(0.05, 0.08, 0.14, 0.95), false, 1.0)

	# Colegas de equipe Co-op em ciano vivo!
	for tm in teammate_markers:
		var tp: Vector3 = tm["pos"]
		var tmp := _world_to_map(tp.x, tp.z)
		if rect.has_point(tmp):
			draw_circle(tmp, 4.8, Color(0.16, 0.82, 0.96, 0.98))
			draw_circle(tmp, 4.8, Color(0.04, 0.18, 0.24, 0.95), false)
			if show_labels:
				draw_string(ThemeDB.fallback_font, tmp + Vector2(6.0, 4.0), str(tm["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.06, 0.28, 0.36))

	# Marcadores anotados no mapa (#74) com formato de losango + legenda
	if has_node("/root/PZConfig"):
		for mk in get_node("/root/PZConfig").map_markers:
			var p2: Vector2 = mk["pos"]
			var mp2 := _world_to_map(p2.x, p2.y)
			if rect.has_point(mp2):
				var r_sz := 5.5 if show_labels else 4.2
				var dia := PackedVector2Array([
					mp2 + Vector2(0.0, -r_sz),
					mp2 + Vector2(r_sz, 0.0),
					mp2 + Vector2(0.0, r_sz),
					mp2 + Vector2(-r_sz, 0.0),
				])
				draw_colored_polygon(dia, mk["color"])
				draw_polyline(PackedVector2Array([dia[0], dia[1], dia[2], dia[3], dia[0]]), Color(0.08, 0.08, 0.08), 1.2)
				if show_labels:
					draw_string(ThemeDB.fallback_font, mp2 + Vector2(7.0, 4.0), str(mk["label"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.12, 0.10, 0.08))

	# Seta direcional do jogador
	var p_pt := size * 0.5
	var d2 := Vector2(player_dir.x, player_dir.z).normalized()
	if d2.length_squared() < 0.01:
		d2 = Vector2(0.0, -1.0)
	var perp := Vector2(-d2.y, d2.x)
	var tri := PackedVector2Array([
		p_pt + d2 * 9.0,
		p_pt - d2 * 4.2 + perp * 4.8,
		p_pt - d2 * 4.2 - perp * 4.8,
	])
	draw_colored_polygon(tri, Color(0.88, 0.14, 0.12, 1.0))
	draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]), Color(0.18, 0.04, 0.04, 0.95), 1.3)

	# Rosa dos Ventos no canto superior direito (N)
	var compass := Vector2(size.x - 18.0, 18.0)
	draw_circle(compass, 11.0, Color(0.16, 0.15, 0.12, 0.72))
	draw_line(compass + Vector2(0.0, 6.0), compass + Vector2(0.0, -6.0), Color(0.92, 0.28, 0.24), 2.0)
	draw_string(ThemeDB.fallback_font, compass + Vector2(-4.0, -1.0), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.96, 0.94, 0.86))

	# Moldura dupla escura estilo Project Zomboid
	draw_rect(rect, Color(0.10, 0.12, 0.13, 0.98), false, 2.5)
	draw_rect(Rect2(Vector2(3.0, 3.0), size - Vector2(6.0, 6.0)), Color(0.45, 0.42, 0.34, 0.65), false, 1.0)


func _draw_world_rect(wr: Rect2, col: Color, sc: float, outline: Color = Color(0, 0, 0, 0)) -> void:
	var tl := _world_to_map(wr.position.x, wr.position.y)
	var sz := wr.size * sc
	var r := Rect2(tl, sz).intersection(Rect2(Vector2.ZERO, size))
	if r.size.x > 0.5 and r.size.y > 0.5:
		draw_rect(r, col, true)
		if outline.a > 0.01:
			draw_rect(r, outline, false, 1.2)
