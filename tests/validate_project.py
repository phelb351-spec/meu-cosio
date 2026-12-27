#!/usr/bin/env python3
"""Validador estático do projeto Godot 4 (project.godot, .tscn e .gd)."""

from pathlib import Path
import math
import re
import sys

ROOT = Path(__file__).resolve().parent.parent
ERRORS: list[str] = []


def err(msg: str) -> None:
    ERRORS.append(msg)


def parse_project_godot() -> set[str]:
    proj = ROOT / "project.godot"
    if not proj.exists():
        err("project.godot não encontrado")
        return set()

    text = proj.read_text(encoding="utf-8")
    if "config_version=5" not in text:
        err("project.godot precisa de config_version=5 (Godot 4)")

    m = re.search(r'run/main_scene="res://([^"]+)"', text)
    if not m:
        err("run/main_scene ausente em project.godot")
    elif not (ROOT / m.group(1)).exists():
        err(f"main_scene aponta para arquivo inexistente: res://{m.group(1)}")

    # Extrair ações definidas em [input]
    actions: set[str] = set()
    in_input = False
    for line in text.splitlines():
        s = line.strip()
        if s.startswith("["):
            in_input = s == "[input]"
            continue
        if in_input and "=" in s and s.endswith("{"):
            actions.add(s.split("=", 1)[0].strip())
    return actions


def validate_tscn(path: Path) -> dict[str, set[str]]:
    text = path.read_text(encoding="utf-8")
    rel = path.relative_to(ROOT)

    header = re.match(r"\[gd_scene(?:\s+load_steps=(\d+))?\s+format=(\d+)\]", text)
    if not header:
        err(f"{rel}: cabeçalho [gd_scene ...] inválido")
        return {}
    if header.group(2) != "3":
        err(f"{rel}: esperado format=3 para Godot 4")

    ext_ids: set[str] = set()
    sub_ids: set[str] = set()
    script_path: str | None = None

    for m in re.finditer(r'\[ext_resource\s+type="([^"]+)"\s+path="res://([^"]+)"\s+id="([^"]+)"\]', text):
        res_type, res_path, res_id = m.groups()
        ext_ids.add(res_id)
        if not (ROOT / res_path).exists():
            err(f"{rel}: ext_resource aponta para arquivo inexistente res://{res_path}")
        if res_type == "Script" and script_path is None:
            script_path = res_path

    for m in re.finditer(r'\[sub_resource\s+type="([^"]+)"\s+id="([^"]+)"\]', text):
        sub_ids.add(m.group(2))

    # Verificar referências ExtResource/SubResource
    for m in re.finditer(r'ExtResource\("([^"]+)"\)', text):
        if m.group(1) not in ext_ids:
            err(f"{rel}: ExtResource(\"{m.group(1)}\") não declarado")

    for m in re.finditer(r'SubResource\("([^"]+)"\)', text):
        if m.group(1) not in sub_ids:
            err(f"{rel}: SubResource(\"{m.group(1)}\") não declarado")

    # Verificar load_steps
    expected_steps = len(ext_ids) + len(sub_ids) + 1
    if header.group(1) and int(header.group(1)) < expected_steps:
        err(f"{rel}: load_steps={header.group(1)} menor que o necessário ({expected_steps})")

    # Coletar caminhos de nós relativos à raiz
    node_paths: set[str] = set()
    root_name: str | None = None
    for m in re.finditer(r'\[node\s+name="([^"]+)"([^\]]*)\]', text):
        name, rest = m.groups()
        parent_m = re.search(r'parent="([^"]+)"', rest)
        if parent_m is None:
            root_name = name
        else:
            parent = parent_m.group(1)
            full_path = name if parent == "." else f"{parent}/{name}"
            node_paths.add(full_path)

    # Validar matrizes Transform3D ortonormais
    for m in re.finditer(r"Transform3D\(([^)]+)\)", text):
        nums = [float(x.strip()) for x in m.group(1).split(",")]
        if len(nums) != 12:
            err(f"{rel}: Transform3D com {len(nums)} componentes (esperado 12)")
            continue
        # Colunas da base 3x3 (armazenada em row-major)
        c0 = (nums[0], nums[3], nums[6])
        c1 = (nums[1], nums[4], nums[7])
        c2 = (nums[2], nums[5], nums[8])
        for idx, col in enumerate((c0, c1, c2)):
            length = math.sqrt(sum(v * v for v in col))
            if abs(length - 1.0) > 0.02:
                err(f"{rel}: Transform3D coluna {idx} com escala inesperada ({length:.4f})")

    return {script_path: node_paths} if script_path else {}


def validate_gdscripts(defined_actions: set[str], scene_nodes_by_script: dict[str, set[str]]) -> None:
    for gd in sorted((ROOT / "scripts").glob("*.gd")):
        text = gd.read_text(encoding="utf-8")
        rel = str(gd.relative_to(ROOT))

        # Checar ações de Input usadas no código
        for m in re.finditer(
            r'is_action_(?:pressed|just_pressed|just_released)\("([^"]+)"\)',
            text,
        ):
            action = m.group(1)
            if action not in defined_actions:
                err(f"{rel}: ação de input '{action}' não definida em project.godot")

        for m in re.finditer(r'Input\.get_vector\("([^"]+)",\s*"([^"]+)",\s*"([^"]+)",\s*"([^"]+)"\)', text):
            for action in m.groups():
                if action not in defined_actions:
                    err(f"{rel}: ação de input '{action}' não definida em project.godot")

        # Checar @onready $NodePath contra a cena correspondente
        if rel in scene_nodes_by_script:
            valid_paths = scene_nodes_by_script[rel]
            for m in re.finditer(r"@onready\s+var\s+\w+[^=]*=\s*\$([A-Za-z0-9_/]+)", text):
                node_path = m.group(1)
                if node_path not in valid_paths:
                    err(f"{rel}: @onready ${node_path} não existe na cena associada")


def main() -> int:
    actions = parse_project_godot()
    scene_nodes_by_script: dict[str, set[str]] = {}

    tscn_files = sorted((ROOT / "scenes").rglob("*.tscn"))
    if not tscn_files:
        err("Nenhuma cena .tscn encontrada em scenes/")

    for tscn in tscn_files:
        scene_nodes_by_script.update(validate_tscn(tscn))

    validate_gdscripts(actions, scene_nodes_by_script)

    if ERRORS:
        print("FALHA NA VALIDAÇÃO:")
        for e in ERRORS:
            print(f"  - {e}")
        return 1

    print(f"OK! {len(tscn_files)} cenas .tscn, {len(list((ROOT / 'scripts').glob('*.gd')))} scripts .gd e {len(actions)} ações de input validadas sem erros.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
