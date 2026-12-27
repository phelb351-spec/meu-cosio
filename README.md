# Meu Cosio — Project Zomboid 3D (Godot 4 • Mobile & Desktop)

Protótipo/teste 3D em **Godot 4** fiel à estética, iluminação e mecânicas de **Project Zomboid (Build 41/42)**, com mapa de **96×96 metros**, **carros 3D dirigíveis**, **zumbis com IA**, **sobrevivência com moodles e saque**, **terreno com Vertex Displacement**, **instancing via `MultiMeshInstance3D`** e **UI/HUD estilo Zomboid otimizada para mobile**.

## Sistemas Implementados

- **Início Autêntico de Project Zomboid, Casa Mobiliada & Apagão ("Sem Luz")** ([main.gd](scripts/main.gd), [test_world_builder.gd](scripts/test_world_builder.gd))
  - O jogador nasce **dentro da casa suburbana inicial** (com *cutaway* automático ao entrar), completa com paredes internas em reboco quente com rodapé e cortinas, piso dividido de madeira + cerâmica branca da cozinha, escada de madeira aberta com corrimão, mesa de jantar com 4 cadeiras, sofá de couro marrom, estante de livros, fogão 4 bocas, geladeira, balcão com pia saqueável (`[E] SAQUEAR`), TV CRT, varanda de pedras e **porta frontal articulada interativa** (`[E] ABRIR/FECHAR`).
  - **Ciclo de 4 Climas / Atmosferas** (`Manhã 09:30`, `Entardecer Dourado 18:00`, `Noite Chuvosa + Névoa 22:15` e **`Apagão / Sem Luz 23:45`**): no apagão, postes de rua, letreiro neon, TV e luzes da casa morrem totalmente — restando apenas a **Lanterna de Mão (`SpotLight3D`)**, faróis dos carros, a fogueira ou ligar o **Gerador Portátil** lá fora (`[E] LIGAR: Gerador Portátil`, que restaura energia na casa e atrai zumbis pelo barulho!) além do **Interruptor da Casa** (`[E] APAGAR/ACENDER LUZ DA CASA`).
- **Texturas Ricas PBR + Vertex Displacement + Instancing** ([generate_pbr_textures.py](tools/generate_pbr_textures.py), [zomboid_terrain.gdshader](shaders/zomboid_terrain.gdshader), [zomboid_vision_cone.gdshader](shaders/zomboid_vision_cone.gdshader))
  - Texturas PBR 512px/256px de alta densidade com **anti-tiling em dupla escala** no terreno (Albedo, Normal, Roughness e Parallax Heightmap) — nada de cores lisas: grama orgânica sem repetição, *clapboard* branco, reboco quente interno, cerâmica de cozinha, pedras da varanda, sebe podada, cascalho, asfalto rachado, calçada, tijolo vermelho, pintura automotiva e roupas ensanguentadas.
  - Iluminação fiel ao Project Zomboid com cone de visão dinâmico + névoa noturna, janelas externas que acendem à noite/entardecer e apagam no apagão, terreno 96×96m com *Vertex Displacement* e milhares de tufos/árvores via `MultiMeshInstance3D`.
- **Carros 3D Esculpidos & Bairro Vivo** ([zomboid_vehicle.gd](scripts/zomboid_vehicle.gd))
  - **6 veículos jogáveis** com carrocerias 3D contínuas (*lofted hulls*), vidros nivelados e pintura PBR: **Hatchback/Pickup Vermelha**, **Sedan Azul**, **Viatura Polícia Knox (com giroflex)**, **Muscle Car Dourado** (próximo à faixa de pedestres), **Van de Entregas** e **Sedan Vinho**.
  - Bairro com semáforo, faixa de pedestres, tampas de bueiro, sebes podadas, bicicletas, churrasqueira Kettle vermelha, mesa de piquenique, hidrante, caixas de correio e fazenda com galinheiro e cabana de madeira.
  - Direção proporcional à velocidade, aceleração, ré, freio de mão, consumo de combustível, **faróis reais (`SpotLight3D`)**, **buzina** que atrai zumbis e atropelamento com física de impacto.
- **Zumbis Orgânicos Articulados + Sobrevivência (Lógica Zomboid)** ([zomboid_zombie.gd](scripts/zomboid_zombie.gd), [survival_stats.gd](scripts/survival_stats.gd))
  - **14 zumbis 3D orgânicos** (tronco, cabeça, olhos, cabelo, membros afunilados e roupas ensanguentadas) com patrulha, detecção por visão/agachamento e som, queda ao empurrar (`Espaço`), dano crítico no chão e poça de sangue.
  - Relógio digital, **Saúde**, **Stamina**, **Fome**, **Sede**, **Pânico**, **Moodles verticais** e **Hotbar utilizável** (Bandagem, Comida, Água, Galão de Gasolina).
- **UI/HUD Estilo Project Zomboid + Minimapa ao Vivo (Mobile & Desktop)** ([touch_controls.tscn](scenes/ui/touch_controls.tscn), [touch_controls.gd](scripts/touch_controls.gd), [zomboid_minimap.gd](scripts/zomboid_minimap.gd))
  - Sidebar esquerda compacta (HP, Stamina, Arma, Roupa, Câmera, **Clima 4 estados** e **Lanterna**), **Minimapa ao vivo estilo papel bege do Zomboid** (estradas, construções, carros e seta de direção), Relógio LCD + Zoom + Moodles no topo direito, botão contextual (`ENTRAR`, `SAQUEAR`, `PORTA`, `INTERRUPTOR`, `GERADOR`) e Hotbar / Painel do Carro na base.

## Controles

| Ação | Teclado / Mouse | Mobile (Na Tela) |
| --- | --- | --- |
| Mover / Virar Carro | `W`, `A`, `S`, `D` ou Setas | Joystick analógico (canto inferior esquerdo) |
| Entrar/Sair do Carro, Porta, Saque, Luz ou Gerador | `E` | Botão contextual `[E]` / `SAIR` |
| Atacar / Empurrar (Freio de mão no carro) | `Botão Esq.` (`F`) / `Espaço` | Botões `ATACAR` / `EMPURRAR` |
| Mirar / Correr / Agachar / Sentar | `Botão Dir.` / `Shift` / `C` / `G` | Botões `MIRAR`, `CORRER`, `AGACHAR`, `SENTAR` |
| Lanterna de Mão (a pé) | `T` | Botão `Lanterna` (sidebar esquerda) |
| Ciclar Clima (`Manhã` → `18:00` → `Chuva` → `Apagão`) | Botão na HUD | Botão de Clima (sidebar esquerda) |
| Faróis / Buzina (no carro) | `L` / `H` | Botões `FAROL` / `BUZINA` |
| Usar Bandagem / Comida / Água / Gasolina | Clique na Hotbar | Toque direto na Hotbar inferior |
| Zoom | Scroll do mouse ou `+` / `-` | Botões `-` / `+` abaixo do relógio |

## Como abrir e validar

1. Abra no **Godot 4** (4.3+) importando `project.godot` e pressione **F5**.
2. Validar integridade das cenas, scripts e inputs:
   ```bash
   python3 tests/validate_project.py
   ```