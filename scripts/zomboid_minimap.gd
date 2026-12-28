extends Control
class_name ZomboidMinimap

# Minimapa ao vivo estilo Project Zomboid (Foto 89zxyi.png):
# Mostra estradas, calçadas, casas, carros e posição/direção do sobrevivente em tempo real!

var player_pos: Vector3 = Vector3.ZERO
var player_dir: Vector3 = Vector3(0.0, 0.0, -1.0)
var vehicle_positions: Array[Vector3] = []
var zombie_positions: Array[Vector3] = []
var world_span: float = 52.0
var _redraw_accum: float = 0.2


func update_radar(p_pos: Vector3, p_dir: Vector3, v_pos: Array[Vector3], z_pos: Array[Vector3]) -> void:
	player_pos = p_pos
	player_dir = p_dir
	vehicle_positions = v_pos
	zombie_positions = z_pos
	_redraw_accum += 0.0166
	if _redraw_accum >= 0.12:
		_redraw_accum = 0.0
		queue_redraw()


func _world_to_map(wx: float, wz: float) -> Vector2:
	var c := size * 0.5
	var sc := minf(size.x, size.y) / world_span
	# Alinha o minimapa à perspectiva isométrica (+X direita-baixo, -Z direita-cima) ou norte-topo clássico PZ
	return Vector2(
		c.x + (wx - player_pos.x) * sc,
		c.y + (wz - player_pos.z) * sc
	)


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	# Fundo bege-papel característico do mapa do Project Zomboid (Foto 89zxyi.png!)
	draw_rect(rect, Color(0.86, 0.84, 0.77, 0.90), true)

	var sc := minf(size.x, size.y) / world_span

	# Áreas de floresta/quintal verde-claro + curral
	_draw_world_rect(Rect2(-17.0, -13.1, 21.0, 27.6), Color(0.76, 0.82, 0.69, 0.92), sc)
	_draw_world_rect(Rect2(4.6, -3.5, 16.0, 15.0), Color(0.79, 0.73, 0.62, 0.92), sc)

	# Calçadas bege-cinza + Estradas asfaltadas com contorno fino (EXATO 89zxyi.png!)
	_draw_world_rect(Rect2(-48.0, -22.8, 96.0, 9.6), Color(0.74, 0.72, 0.67, 0.95), sc)
	_draw_world_rect(Rect2(-48.0, -21.6, 96.0, 7.2), Color(0.48, 0.49, 0.51, 0.96), sc, Color(0.30, 0.31, 0.33, 0.9))
	_draw_world_rect(Rect2(23.4, -48.0, 7.2, 96.0), Color(0.48, 0.49, 0.51, 0.96), sc, Color(0.30, 0.31, 0.33, 0.9))
	_draw_world_rect(Rect2(-15.5, -28.0, 30.5, 6.8), Color(0.56, 0.57, 0.59, 0.95), sc)
	# Garagem e caminho de cascalho
	_draw_world_rect(Rect2(-11.6, -14.0, 5.8, 6.2), Color(0.72, 0.69, 0.62, 0.95), sc)
	_draw_world_rect(Rect2(2.2, -14.0, 1.8, 31.5), Color(0.72, 0.69, 0.62, 0.95), sc)

	# Edificações com contorno escuro nítido (EXATO 89zxyi.png!)
	_draw_world_rect(Rect2(-14.7, -7.9, 8.4, 6.6), Color(0.82, 0.60, 0.38, 0.98), sc, Color(0.36, 0.24, 0.14, 0.95))
	_draw_world_rect(Rect2(-12.9, 6.7, 6.8, 5.6), Color(0.76, 0.54, 0.34, 0.98), sc, Color(0.34, 0.22, 0.12, 0.95))
	_draw_world_rect(Rect2(-13.0, -36.0, 18.0, 8.5), Color(0.66, 0.38, 0.34, 0.98), sc, Color(0.32, 0.16, 0.14, 0.95))

	# Safehouse reivindicada (borda verde estilo PZ!)
	if has_node("/root/PZConfig") and bool(get_node("/root/PZConfig").safehouse_claimed):
		var shr: Rect2 = get_node("/root/PZConfig").safehouse_rect
		_draw_world_rect(shr, Color(0.24, 0.72, 0.30, 0.25), sc, Color(0.18, 0.68, 0.24, 0.95))

	# Veículos (retângulos cinza-azulado escuros)
	for vp in vehicle_positions:
		var mp := _world_to_map(vp.x, vp.z)
		if rect.has_point(mp):
			draw_rect(Rect2(mp - Vector2(3.5, 2.2), Vector2(7.0, 4.4)), Color(0.14, 0.22, 0.42, 0.96), true)
			draw_rect(Rect2(mp - Vector2(3.5, 2.2), Vector2(7.0, 4.4)), Color(0.05, 0.08, 0.14, 0.9), false, 1.0)

	# Marcadores anotados no mapa (#74!)
	if has_node("/root/PZConfig"):
		for mk in get_node("/root/PZConfig").map_markers:
			var p2: Vector2 = mk["pos"]
			var mp2 := _world_to_map(p2.x, p2.y)
			if rect.has_point(mp2):
				draw_circle(mp2, 4.5, mk["color"])
				draw_circle(mp2, 4.5, Color(0.08, 0.08, 0.08), false)

	# Seta triangular vermelha + ponto do jogador (EXATO 89zxyi.png!)
	var p_pt := size * 0.5
	var d2 := Vector2(player_dir.x, player_dir.z).normalized()
	var perp := Vector2(-d2.y, d2.x)
	var tri := PackedVector2Array([
		p_pt + d2 * 8.5,
		p_pt - d2 * 4.0 + perp * 4.5,
		p_pt - d2 * 4.0 - perp * 4.5,
	])
	draw_colored_polygon(tri, Color(0.88, 0.14, 0.12, 1.0))
	draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]), Color(0.18, 0.04, 0.04, 0.95), 1.2)

	# Moldura dupla escura estilo Project Zomboid
	draw_rect(rect, Color(0.12, 0.14, 0.16, 0.96), false, 2.0)
	draw_rect(Rect2(Vector2(2.0, 2.0), size - Vector2(4.0, 4.0)), Color(0.42, 0.40, 0.35, 0.65), false, 1.0)


func _draw_world_rect(wr: Rect2, col: Color, sc: float, outline: Color = Color(0, 0, 0, 0)) -> void:
	var tl := _world_to_map(wr.position.x, wr.position.y)
	var sz := wr.size * sc
	var r := Rect2(tl, sz).intersection(Rect2(Vector2.ZERO, size))
	if r.size.x > 0.5 and r.size.y > 0.5:
		draw_rect(r, col, true)
		if outline.a > 0.01:
			draw_rect(r, outline, false, 1.2)
