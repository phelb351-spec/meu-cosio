# Meu Cosio — Project Zomboid 3D (Godot 4 • Mobile & Desktop)

Protótipo/teste 3D em **Godot 4** fiel à estética, iluminação e mecânicas de **Project Zomboid (Build 41/42)**, com mapa de **96×96 metros**, **carros 3D dirigíveis**, **zumbis com IA**, **sobrevivência com moodles e saque**, **terreno com Vertex Displacement**, **instancing via `MultiMeshInstance3D`** e **UI/HUD estilo Zomboid otimizada para mobile**.

## Sistemas Implementados

- **Início Autêntico de Project Zomboid & Casa Inicial Mobiliada** ([main.gd](scripts/main.gd), [test_world_builder.gd](scripts/test_world_builder.gd))
  - O jogador nasce **dentro da casa suburbana inicial** (com *cutaway* automático de telhado e paredes), completa com TV CRT ligada, sofá, estante, balcão de cozinha saqueável (`[E] SAQUEAR`), **porta frontal articulada interativa** (`[E] ABRIR/FECHAR`), jardim frontal com arbustos folhosos, carro vermelho estacionado na garagem e horta separada da estrada de cascalho.
  - **Lanterna de Mão Real (`SpotLight3D`)** (`T` ou botão `Lanterna` na HUD) que ilumina o cone de visão na noite chuvosa azulada, ao lado de postes de rua, letreiro **neon `OPEN`**, faixa de pedestres e fogueira bruxuleante.
- **Texturas Ricas PBR + Vertex Displacement + Instancing** ([generate_pbr_textures.py](tools/generate_pbr_textures.py), [zomboid_terrain.gdshader](shaders/zomboid_terrain.gdshader), [zomboid_vision_cone.gdshader](shaders/zomboid_vision_cone.gdshader))
  - Texturas PBR 512px/256px de alta densidade (Albedo, Normal, Roughness e Parallax Heightmap) — nada de cores lisas: **grama com 16.000 lâminas pintadas**, *clapboard* branco com respingos de lama na base, cascalho salpicado com manchas, asfalto rachado com faixa amarela, calçada de concreto, tijolo vermelho envelhecido, pintura automotiva com desgaste e roupas ensanguentadas.
  - Iluminação estilo Zomboid (dia difuso overcast + noite chuvosa azulada com névoa de guerra e cone de visão dinâmico), terreno 96×96m com *Vertex Displacement* e milhares de tufos/árvores via `MultiMeshInstance3D`.
- **Carros 3D Esculpidos & Dirigíveis** ([zomboid_vehicle.gd](scripts/zomboid_vehicle.gd))
  - 5 veículos jogáveis com **cabines inclinadas, capô afilado, frisos, retrovisores, placas e pintura PBR**: **Chevalier D6 (Pickup Vermelha na garagem e na rua)**, **Chevalier Nyala (Sedan Azul)**, **Viatura Polícia Knox (com giroflex)** e **Franklin Valuline (Van)**.
  - Direção proporcional à velocidade, aceleração, ré, freio de mão, consumo de combustível, **faróis reais (`SpotLight3D`)**, **buzina** que atrai zumbis e atropelamento com física de impacto.
- **Zumbis Orgânicos Articulados + Sobrevivência (Lógica Zomboid)** ([zomboid_zombie.gd](scripts/zomboid_zombie.gd), [survival_stats.gd](scripts/survival_stats.gd))
  - **14 zumbis 3D orgânicos** (tronco, cabeça, olhos, cabelo, ombros, cotovelos, joelhos, mãos e sapatos afunilados com texturas de tecido rasgado/ensanguentado — zero blocos quadrados) com patrulha, detecção por visão/agachamento e som, queda ao empurrar (`Espaço`), dano crítico no chão e poça de sangue.
  - Relógio digital (`09:30`), **Saúde**, **Stamina**, **Fome**, **Sede**, **Pânico**, **Moodles verticais** e **Hotbar utilizável** (Bandagem, Comida, Água, Galão de Gasolina).
- **UI/HUD Estilo Project Zomboid Otimizada para Mobile** ([touch_controls.tscn](scenes/ui/touch_controls.tscn), [touch_controls.gd](scripts/touch_controls.gd))
  - Sidebar esquerda compacta (HP, Stamina, Arma, Roupa, Câmera, Dia/Noite e **Lanterna**), Relógio LCD + Zoom + Moodles no topo direito, botão contextual (`ENTRAR NO CARRO` / `SAQUEAR` / `ABRIR PORTA`) e Hotbar / Painel do Carro na base.

## Controles

| Ação | Teclado / Mouse | Mobile (Na Tela) |
| --- | --- | --- |
| Mover / Virar Carro | `W`, `A`, `S`, `D` ou Setas | Joystick analógico (canto inferior esquerdo) |
| Entrar/Sair do Carro, Porta ou Saquear | `E` | Botão contextual `[E]` / `SAIR` |
| Atacar / Empurrar (Freio de mão no carro) | `Botão Esq.` (`F`) / `Espaço` | Botões `ATACAR` / `EMPURRAR` |
| Mirar / Correr / Agachar / Sentar | `Botão Dir.` / `Shift` / `C` / `G` | Botões `MIRAR`, `CORRER`, `AGACHAR`, `SENTAR` |
| Lanterna de Mão (a pé) | `T` | Botão `Lanterna` (sidebar esquerda) |
| Faróis / Buzina (no carro) | `L` / `H` | Botões `FAROL` / `BUZINA` |
| Usar Bandagem / Comida / Água / Gasolina | Clique na Hotbar | Toque direto na Hotbar inferior |
| Zoom | Scroll do mouse ou `+` / `-` | Botões `-` / `+` abaixo do relógio |

## Como abrir e validar

1. Abra no **Godot 4** (4.3+) importando `project.godot` e pressione **F5**.
2. Validar integridade das cenas, scripts e inputs:
   ```bash
   python3 tests/validate_project.py
   ```