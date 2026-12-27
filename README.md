# Meu Cosio (Godot 4)

Estrutura inicial de um projeto 2D em **Godot 4** com cena principal, jogador controlável (`CharacterBody2D`) e controles na tela (`TouchScreenButton`) prontos para dispositivos móveis e desktop.

## Estrutura do Projeto

```text
.
├── project.godot               # Configuração principal do Godot 4 e mapeamento de inputs
├── icon.svg                    # Ícone do projeto
├── scenes/
│   ├── main.tscn               # Cena principal com arena, jogador e controles na tela
│   ├── player/
│   │   └── player.tscn         # Cena do jogador (CharacterBody2D + Camera2D)
│   └── ui/
│       └── touch_controls.tscn # Controles virtuais (D-Pad + botão de ação)
└── scripts/
    ├── main.gd                 # Script base da cena principal
    ├── player.gd               # Movimentação 2D e dash do jogador
    └── touch_controls.gd       # Feedback visual e visibilidade dos controles na tela
```

## Controles

- **Teclado:** `W`, `A`, `S`, `D` ou **Setas** para mover; **Espaço** para ação (dash).
- **Tela / Touch:** D-Pad virtual no canto inferior esquerdo e botão **A** no canto inferior direito.
  - A opção `input_devices/pointing/emulate_touch_from_mouse=true` está ativada no `project.godot` para permitir testar os botões na tela também com o mouse no computador.
  - Para exibir os controles apenas em telas sensíveis ao toque, marque `only_on_touchscreen = true` no nó `TouchControls`.

## Como abrir

1. Abra o **Godot 4** (4.3+).
2. Clique em **Importar** e selecione o arquivo `project.godot`.
3. Pressione **F5** para executar a cena principal (`scenes/main.tscn`).