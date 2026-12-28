extends Node

# Configurações Sandbox (#99), Profissões e Traços (#75), e Memória de Cadáver Anterior (#79)!

const PROFESSIONS := {
	"Desempregado": {"desc": "Equilibrado (+4 pts)", "points": 4, "skills": {}},
	"Carpinteiro": {"desc": "Base & Barricadas (+2 Carp)", "points": 0, "skills": {"carpentry": 2}},
	"Policial": {"desc": "Armas de Fogo (+2 Mira)", "points": -1, "skills": {"aiming": 2}},
	"Médico": {"desc": "Saúde & Curativos (+2 Med)", "points": 0, "skills": {"medical": 2}},
	"Mecânico": {"desc": "Carros & Hotwire (+2 Mec)", "points": 0, "skills": {"mechanics": 2}},
	"Bombeiro": {"desc": "Força & Corrida (+1 For/+1 Fit)", "points": -1, "skills": {"strength": 1, "fitness": 1}},
}

const TRAITS := {
	"Corajoso": {"cost": 4, "desc": "-50% Pânico"},
	"Atlético": {"cost": 6, "desc": "+25% Stamina e Corrida"},
	"Ligeiro": {"cost": 3, "desc": "Furtividade +40%"},
	"Mãos Firmes": {"cost": 4, "desc": "+20% Dano Melee"},
	"Fumante": {"cost": -3, "desc": "Precisa fumar p/ aliviar estresse"},
	"Míope": {"cost": -2, "desc": "-12% Visão"},
	"Estômago Fraco": {"cost": -3, "desc": "Maior risco c/ comida/água"},
}

# Escolhas do jogador no menu
var profession: String = "Desempregado"
var active_traits: Array[String] = []

# Configurações Sandbox (#99)
var sandbox: Dictionary = {
	"zombie_mult": 1.0,            # 0.5, 1.0, 2.0
	"sprinters_chance": 0.12,      # 0.0, 0.12, 0.50
	"multi_hit": true,
	"infection_mode": "bite_only", # "bite_only", "all_wounds", "none"
	"power_shutoff_day": 3,
	"water_shutoff_day": 4,
	"xp_mult": 1.5,
	"loot_rarity": "normal",       # "rare", "normal", "abundant"
	"helicopter_event": true,
	"pvp_enabled": false,
	"zombie_respawn": false,
}

# Morte permanente (#79): salva o sobrevivente anterior para reencontrar como zumbi!
var previous_corpse: Dictionary = {}
var safehouse_claimed: bool = false
var safehouse_owner: String = ""
var safehouse_rect: Rect2 = Rect2(-15.0, -8.5, 9.2, 7.6)
var map_markers: Array[Dictionary] = []


func has_trait(t_name: String) -> bool:
	return active_traits.has(t_name)


func toggle_trait(t_name: String) -> void:
	if active_traits.has(t_name):
		active_traits.erase(t_name)
	else:
		active_traits.append(t_name)


func get_trait_points() -> int:
	var pts := int(PROFESSIONS.get(profession, {}).get("points", 0))
	for t in active_traits:
		pts -= int(TRAITS.get(t, {}).get("cost", 0))
	return pts


func save_dead_survivor(pos: Vector3, player_name: String, outfit_id: int, items: Dictionary) -> void:
	previous_corpse = {
		"pos": pos,
		"name": player_name,
		"outfit": outfit_id,
		"items": items.duplicate(true),
		"spawned": false,
	}


func add_map_marker(world_pos: Vector2, label: String, color: Color) -> void:
	map_markers.append({"pos": world_pos, "label": label, "color": color})
	if map_markers.size() > 20:
		map_markers.pop_front()
