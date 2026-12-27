# Meu Cosio — Teste 3D Estilo Project Zomboid (Godot 4)

Protótipo/teste inicial 3D em **Godot 4** com **câmera isométrica ortográfica estilo Project Zomboid**, **modelo humanoide 3D articulado**, **sistema completo de animações procedurais**, **cenário de teste interativo com cutaway de cabana** e **controles virtuais na tela** (desktop + mobile).

## Destaques Implementados

- **Câmera Isométrica Estilo Project Zomboid** ([zomboid_camera.tscn](scenes/camera/zomboid_camera.tscn), [zomboid_camera.gd](scripts/zomboid_camera.gd))
  - Projeção ortogonal verdadeira (`PROJECTION_ORTHOGONAL`), ângulo dimétrico clássico (`Yaw 45°`, `Pitch -30°`).
  - Zoom suave (scroll do mouse ou botões `-`/`+`) + modo **Câmera Perto** para inspecionar o modelo 3D e as animações de perto.
  - *Look-ahead* suave na direção da mira durante o combate e tremor leve (*camera shake*) ao acertar golpes.
- **Modelo 3D Articulado Estilo Zomboid** ([zomboid_character_model.gd](scripts/zomboid_character_model.gd))
  - Esqueleto articulado completo (`Pelvis`, `Spine`, `Chest`, `Neck`, `Head`, `Backpack`, `Shoulder/Forearm/Hand L/R`, `WeaponSocket`, `Hip/Shin/Foot L/R`) com malhas low-poly chanfradas, sombra de contato no chão e texturas procedurais (flanela xadrez, jeans, lona, madeira).
  - **3 presets de roupa** inspirados nas referências: *Sobrevivente*, *Obra (colete refletivo + capacete)* e *Fazenda (macacão jeans + boné)*.
  - **4 armas/estados**: *Taco de Beisebol*, *Pé de Cabra*, *Marreta* e *Desarmado*.
- **Animações Estilo Project Zomboid** ([zomboid_animator.gd](scripts/zomboid_animator.gd))
  - Transições suaves entre: **Parado (Idle)** com respiração e olhar, **Andando**, **Correndo** com inclinação frontal, **Agachado / Furtivo (Sneak)**, **Postura de Combate / Mira** com *strafe* e recuo em 4 direções, **Ataque com Arma (Swing)** com rastro visual, **Empurrão (Shove)** com as duas mãos e **Sentado no chão (Sit)** com pernas cruzadas.
- **Cenário de Teste 3D Interativo** ([main.tscn](scenes/main.tscn), [test_world_builder.gd](scripts/test_world_builder.gd), [test_dummy.gd](scripts/test_dummy.gd))
  - Quintal de sobrevivente com cabana de madeira com **cutaway automático de teto e paredes frontais** ao entrar, mesa com abajur, caixa de ferramentas, horta, estrada, cercas, árvores, barris e **2 bonecos de treino interativos** que reagem com física de mola a golpes e empurrões.
  - Alternância de clima entre **Dia Nublado** e **Noite Chuvosa** (com partículas de chuva e iluminação interna da cabana).
- **Controles na Tela + HUD de Testes** ([touch_controls.tscn](scenes/ui/touch_controls.tscn), [touch_controls.gd](scripts/touch_controls.gd))
  - Joystick analógico virtual (funciona com toque e mouse), botões de **Atacar**, **Empurrar**, **Mirar**, **Correr**, **Agachar** e **Sentar**, monitor de estado da animação e barra rápida para trocar câmera, roupa, arma e clima.

## Estrutura do Projeto

```text
.
├── project.godot
├── icon.svg
├── scenes/
│   ├── main.tscn
│   ├── camera/
│   │   └── zomboid_camera.tscn
│   ├── player/
│   │   └── player.tscn
│   └── ui/
│       └── touch_controls.tscn
├── scripts/
│   ├── main.gd
│   ├── player.gd
│   ├── zomboid_camera.gd
│   ├── zomboid_character_model.gd
│   ├── zomboid_animator.gd
│   ├── test_world_builder.gd
│   ├── test_dummy.gd
│   └── touch_controls.gd
└── tests/
    └── validate_project.py
```

## Controles

| Ação | Teclado / Mouse | Na Tela (Touch/Mouse) |
| --- | --- | --- |
| Mover | `W`, `A`, `S`, `D` ou Setas | Joystick analógico (canto inferior esquerdo) |
| Correr | Segurar `Shift` | Botão `CORRER` |
| Agachar (Furtivo) | `C` | Botão `AGACHAR` |
| Mirar (Postura de Combate) | Segurar `Botão Direito` ou `Ctrl` | Botão `MIRAR` |
| Atacar (Swing) | `Botão Esquerdo` ou `F` | Botão `ATACAR` |
| Empurrar (Shove) | `Espaço` | Botão `EMPURRAR` |
| Sentar no chão | `G` | Botão `SENTAR` |
| Zoom da câmera | Scroll do mouse ou `+` / `-` | Botões `-`, `+` e `Câmera: Zomboid / Perto` |

## Como abrir e testar

1. Abra o **Godot 4** (4.3+).
2. Clique em **Importar** e selecione `project.godot`.
3. Pressione **F5** para executar o teste em `scenes/main.tscn`.
4. Para rodar a validação estática de cenas, scripts e inputs via terminal:
   ```bash
   python3 tests/validate_project.py
   ```