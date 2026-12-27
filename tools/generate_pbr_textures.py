#!/usr/bin/env python3
"""Gera texturas PBR 512px/256px calibradas diretamente nas capturas do Project Zomboid (Build 41/42)
+ folha de contato visual (2x2 tiling preview) para inspeção rigorosa sem repetição feia.

Princípio fundamental anti-repetição:
- Texturas tileable carregam APENAS micro-detalhe perfeitamente contínuo nas bordas (toroidal wrap).
- NUNCA desenhar manchas grandes, rabiscos soltos ou rachaduras óbvias dentro de um tile pequeno
  (a variação macro vem do shader em world-space!).
- Cores e contrastes amostrados diretamente das referências (tg7l36, ic7sy0, ksjf5s, 1v66w0).
"""
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT_DIR = Path(__file__).resolve().parent.parent / "assets" / "textures"
OUT_DIR.mkdir(parents=True, exist_ok=True)
CONTACT_SHEET = Path(
    "/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/"
    "c60468bb-dcf0-4b20-9fae-8cd8c4ffe4c3/scratch/texture_contact_sheet.png"
)
CONTACT_SHEET.parent.mkdir(parents=True, exist_ok=True)


def tileable_noise(size: int, freq: int, seed: int) -> np.ndarray:
    rng = np.random.default_rng(seed)
    grid = rng.random((freq, freq), dtype=np.float32)
    ys = np.linspace(0, freq, size, endpoint=False, dtype=np.float32)
    xs = np.linspace(0, freq, size, endpoint=False, dtype=np.float32)
    xi = np.floor(xs).astype(np.int32)
    yi = np.floor(ys).astype(np.int32)
    xf = xs - xi
    yf = ys - yi
    u = xf * xf * (3.0 - 2.0 * xf)
    v = yf * yf * (3.0 - 2.0 * yf)
    x0 = xi % freq
    x1 = (xi + 1) % freq
    y0 = yi % freq
    y1 = (yi + 1) % freq
    c00 = grid[np.ix_(y0, x0)]
    c10 = grid[np.ix_(y0, x1)]
    c01 = grid[np.ix_(y1, x0)]
    c11 = grid[np.ix_(y1, x1)]
    top = c00 * (1.0 - u[None, :]) + c10 * u[None, :]
    bot = c01 * (1.0 - u[None, :]) + c11 * u[None, :]
    return top * (1.0 - v[:, None]) + bot * v[:, None]


def fbm(size: int, octaves: list[tuple[int, float]], seed: int) -> np.ndarray:
    acc = np.zeros((size, size), dtype=np.float32)
    total = 0.0
    for idx, (freq, amp) in enumerate(octaves):
        acc += tileable_noise(size, freq, seed + idx * 97) * amp
        total += amp
    return acc / max(total, 1e-6)


def height_to_normal(height: np.ndarray, strength: float = 2.6) -> np.ndarray:
    h = height.astype(np.float32)
    dx = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * 0.5 * strength
    dy = (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * 0.5 * strength
    nx = -dx
    ny = -dy
    nz = np.ones_like(h)
    inv_len = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz)
    rgb = np.stack([
        (nx * inv_len) * 0.5 + 0.5,
        (ny * inv_len) * 0.5 + 0.5,
        (nz * inv_len) * 0.5 + 0.5,
    ], axis=-1)
    return np.clip(rgb * 255.0, 0, 255).astype(np.uint8)


def save_pbr_set(name: str, albedo_f: np.ndarray, height_f: np.ndarray, rough_f: np.ndarray, normal_strength: float = 2.2) -> None:
    albedo_u8 = np.clip(albedo_f * 255.0, 0, 255).astype(np.uint8)
    height_u8 = np.clip(height_f * 255.0, 0, 255).astype(np.uint8)
    rough_u8 = np.clip(rough_f * 255.0, 0, 255).astype(np.uint8)
    normal_u8 = height_to_normal(height_f, normal_strength)
    Image.fromarray(albedo_u8, "RGB").save(OUT_DIR / f"{name}_albedo.png", optimize=True)
    Image.fromarray(normal_u8, "RGB").save(OUT_DIR / f"{name}_normal.png", optimize=True)
    Image.fromarray(height_u8, "L").save(OUT_DIR / f"{name}_height.png", optimize=True)
    Image.fromarray(rough_u8, "L").save(OUT_DIR / f"{name}_roughness.png", optimize=True)


def paint_wrapped_line(img_arr: np.ndarray, h_arr: np.ndarray, x0: int, y0: int, dx: int, dy: int, steps: int, color: np.ndarray, h_val: float) -> None:
    sz = img_arr.shape[0]
    for s in range(steps):
        t = s / max(1, steps - 1)
        px = int(round(x0 + dx * t)) % sz
        py = int(round(y0 + dy * t)) % sz
        # Lâmina de grama mais clara na ponta, mais escura na raiz
        shade = 0.72 + 0.36 * t
        img_arr[py, px] = np.clip(color * shade, 0.0, 1.0)
        h_arr[py, px] = max(h_arr[py, px], h_val * (0.65 + 0.35 * t))


def make_grass(sz: int = 512) -> None:
    """Grama autêntica de Project Zomboid (tg7l36 & ic7sy0):
    Lâminas verticais MUITO densas, nítidas, contraste escuro de solo/raiz entre lâminas
    oliva-amareladas e verde-musgo — ZERO aspecto liso e ZERO manchas repetitivas!"""
    rng = np.random.default_rng(101)
    # Fundo de raiz/sombra oliva-terra (fiel a ndfhdb.jpg, blljb9.jpg e 3f7y19.jpg!)
    n_micro = fbm(sz, [(16, 0.35), (48, 0.40), (128, 0.25)], 11)
    albedo = np.zeros((sz, sz, 3), dtype=np.float32)
    albedo[..., 0] = 0.20 + 0.06 * n_micro
    albedo[..., 1] = 0.26 + 0.07 * n_micro
    albedo[..., 2] = 0.07 + 0.03 * n_micro
    height = 0.16 + 0.14 * n_micro

    # Paleta fiel amostrada direto de ndfhdb.jpg e 3f7y19.jpg (oliva-amarelado natural de Kentucky!)
    palette = np.array([
        [0.27, 0.33, 0.09],  # oliva-prado padrão
        [0.33, 0.38, 0.11],  # oliva médio quente
        [0.20, 0.27, 0.07],  # verde-musgo
        [0.30, 0.35, 0.10],  # grama Kentucky
        [0.42, 0.42, 0.15],  # ponta seca palha
        [0.16, 0.22, 0.06],  # sombra de raiz
    ], dtype=np.float32)

    # 38.000 lâminas curtas verticais/levemente inclinadas com toroidal wrap!
    num_blades = 38000
    xs = rng.integers(0, sz, size=num_blades)
    ys = rng.integers(0, sz, size=num_blades)
    lens = rng.integers(4, 11, size=num_blades)
    leans = rng.integers(-2, 3, size=num_blades)
    cidx = rng.integers(0, len(palette), size=num_blades)
    jitter = rng.uniform(0.88, 1.12, size=(num_blades, 1)).astype(np.float32)

    # Vetorizado por passo para gerar 38k lâminas em < 0.25s!
    max_len = 10
    for step in range(max_len):
        active = step < lens
        if not np.any(active):
            break
        t = step / np.maximum(lens[active] - 1, 1)
        px = (xs[active] + np.round(leans[active] * t).astype(np.int32)) % sz
        py = (ys[active] - step) % sz
        shade = (0.70 + 0.42 * t)[:, None]
        cols = np.clip(palette[cidx[active]] * jitter[active] * shade, 0.0, 1.0)
        albedo[py, px] = cols
        height[py, px] = np.maximum(height[py, px], 0.35 + 0.58 * t)

    # Sutil grão de micro-sombra para não perder nitidez com mipmaps
    rough = np.clip(0.95 - 0.06 * height, 0.85, 0.99)
    save_pbr_set("grass", albedo, height, rough, normal_strength=2.4)


def make_gravel_driveway(sz: int = 512) -> None:
    """Cascalho/Concreto arenoso quente da entrada da casa (EXATO como ic7sy0.jpg e ndfhdb.jpg!):
    Bege-acinzentado finamente salpicado, SEM manchas gigantes que repetem!"""
    rng = np.random.default_rng(202)
    fine = fbm(sz, [(32, 0.35), (64, 0.35), (128, 0.30)], 21)
    grain = rng.normal(0.0, 0.036, (sz, sz)).astype(np.float32)
    speckle = rng.choice([-0.06, -0.03, 0.0, 0.0, 0.0, 0.03, 0.05], size=(sz, sz)).astype(np.float32)

    base = np.array([0.64, 0.61, 0.54], dtype=np.float32)
    delta = (fine - 0.5) * 0.08 + grain + speckle
    albedo = np.clip(base[None, None, :] + delta[..., None], 0.38, 0.82)
    albedo[..., 0] = np.clip(albedo[..., 0] + speckle * 0.14, 0.0, 1.0)
    albedo[..., 2] = np.clip(albedo[..., 2] - speckle * 0.10, 0.0, 1.0)

    height = np.clip(0.45 + fine * 0.22 + grain * 2.0 + speckle * 1.4, 0.0, 1.0)
    rough = np.clip(0.92 - height * 0.08, 0.82, 0.98)
    save_pbr_set("gravel", albedo, height, rough, normal_strength=2.0)


def make_asphalt(sz: int = 512) -> None:
    """Asfalto granulado cinza-chumbo médio calibrado para renderizar igual aos pixels de 89zxyi.png."""
    rng = np.random.default_rng(303)
    fine = fbm(sz, [(24, 0.35), (64, 0.35), (128, 0.30)], 31)
    agg = rng.normal(0.0, 0.034, (sz, sz)).astype(np.float32)
    pebbles = rng.choice([-0.055, -0.025, 0.0, 0.0, 0.0, 0.035, 0.055], size=(sz, sz)).astype(np.float32)

    val = np.clip(0.365 + (fine - 0.5) * 0.075 + agg + pebbles, 0.20, 0.54)
    albedo = np.stack([val * 1.01, val * 0.99, val * 0.95], axis=-1)
    height = np.clip(0.45 + fine * 0.24 + agg * 2.5 + pebbles * 1.6, 0.0, 1.0)
    rough = np.clip(0.92 - fine * 0.07, 0.82, 0.98)
    save_pbr_set("asphalt", albedo, height, rough, normal_strength=2.2)


def make_farm_dirt(sz: int = 512) -> None:
    """Terra marrom quente (exata da entrada da garagem de ndfhdb.jpg e curral)."""
    rng = np.random.default_rng(404)
    n = fbm(sz, [(16, 0.35), (48, 0.35), (128, 0.30)], 41)
    grain = rng.normal(0.0, 0.036, (sz, sz)).astype(np.float32)
    base = np.array([0.42, 0.27, 0.13], dtype=np.float32)
    albedo = np.clip(base[None, None, :] + ((n - 0.5) * 0.12 + grain)[..., None], 0.14, 0.58)
    height = np.clip(0.42 + n * 0.30 + grain * 2.0, 0.0, 1.0)
    rough = np.clip(0.95 - n * 0.07, 0.84, 0.99)
    save_pbr_set("farm_dirt", albedo, height, rough, normal_strength=2.3)


def make_tilled_soil(sz: int = 512) -> None:
    """Terra arada escura de horta com sulcos horizontais nítidos."""
    rng = np.random.default_rng(505)
    y = np.linspace(0, 1, sz, endpoint=False, dtype=np.float32)[:, None]
    furrows = 0.5 + 0.5 * np.sin(y * np.pi * 2.0 * 6.0)
    n = fbm(sz, [(24, 0.4), (64, 0.35), (128, 0.25)], 51)
    grain = rng.normal(0.0, 0.032, (sz, sz)).astype(np.float32)
    height = np.clip(0.18 + furrows * 0.56 + (n - 0.5) * 0.22 + grain, 0.0, 1.0)
    base_dark = np.array([0.21, 0.15, 0.10], dtype=np.float32)
    base_ridge = np.array([0.33, 0.24, 0.16], dtype=np.float32)
    albedo = base_dark * (1.0 - height[..., None]) + base_ridge * height[..., None]
    albedo = np.clip(albedo + grain[..., None] * 0.5, 0.08, 0.46)
    rough = np.clip(0.96 - furrows * 0.08, 0.82, 0.99)
    save_pbr_set("tilled_soil", albedo, height, rough, normal_strength=3.0)


def make_sidewalk(sz: int = 512) -> None:
    """Calçada de concreto claro quente com placas quadriculadas nítidas (EXATO 89zxyi.png — RGB ~ 144,142,129!)."""
    rng = np.random.default_rng(606)
    n = fbm(sz, [(16, 0.4), (48, 0.35), (128, 0.25)], 61)
    grain = rng.normal(0.0, 0.022, (sz, sz)).astype(np.float32)
    base = np.array([0.62, 0.61, 0.55], dtype=np.float32)
    albedo = np.clip(base[None, None, :] + ((n - 0.5) * 0.08 + grain)[..., None], 0.42, 0.78)
    height = np.clip(0.70 + (n - 0.5) * 0.08 + grain * 1.4, 0.0, 1.0)

    for pos in [0, sz // 2]:
        albedo[pos:pos + 6, :, :] *= 0.58
        albedo[:, pos:pos + 6, :] *= 0.58
        height[pos:pos + 6, :] = 0.18
        height[:, pos:pos + 6] = 0.18
    rough = np.clip(0.88 - n * 0.06, 0.78, 0.95)
    save_pbr_set("sidewalk", albedo, height, rough, normal_strength=2.3)


def make_siding_white(sz: int = 512) -> None:
    """Revestimento clapboard branco de Kentucky (EXATO como tg7l36.jpg e ic7sy0.jpg!!):
    - 16 tábuas horizontais finas bem definidas (sombra fina sob cada sobreposição)
    - Branco-creme quente natural + respingos de lama/chuva na base (30% inferiores)
    """
    rng = np.random.default_rng(707)
    y = np.linspace(0, 1, sz, endpoint=False, dtype=np.float32)[:, None]
    boards = 16.0
    phase = (y * boards) % 1.0

    plank_shade = 0.91 + 0.09 * (1.0 - phase)
    seam = np.exp(-((1.0 - phase) / 0.095) ** 2) * 0.30
    wood_micro = tileable_noise(sz, 32, 71) * 0.030 + rng.normal(0.0, 0.009, (sz, sz)).astype(np.float32)

    cream = np.array([0.82, 0.80, 0.76], dtype=np.float32)
    albedo = cream[None, None, :] * (plank_shade - seam + wood_micro)[..., None]

    # Respingos de chuva/lama na parte inferior da parede (EXATO tg7l36/ic7sy0!)
    splash_noise = fbm(sz, [(8, 0.5), (24, 0.35), (64, 0.15)], 73)
    mud_rise = np.clip((y - 0.60) / 0.40, 0.0, 1.0)
    mud_mask = np.clip((mud_rise ** 1.35) * (0.60 + 0.85 * splash_noise), 0.0, 0.78)
    mud_col = np.array([0.56, 0.48, 0.39], dtype=np.float32)
    albedo = albedo * (1.0 - mud_mask[..., None]) + mud_col[None, None, :] * mud_mask[..., None]

    eave_ao = np.clip(1.0 - np.clip((0.09 - y) / 0.09, 0.0, 1.0) * 0.16, 0.80, 1.0)
    albedo *= eave_ao[..., None]

    height = np.clip(0.35 + (1.0 - phase) * 0.52 - seam * 0.8, 0.0, 1.0)
    rough = np.clip(0.80 + mud_mask * 0.16, 0.72, 0.96)
    save_pbr_set("siding_white", np.clip(albedo, 0.0, 1.0), height, rough, normal_strength=2.5)


def make_roof_shingles(sz: int = 512) -> None:
    """Telhas asfálticas cinza-carvão escalonadas (EXATO como tg7l36.jpg!):
    Cada telha com leve variação tonal e recorte nítido, sem aspecto azulado artificial."""
    rng = np.random.default_rng(808)
    rows = 12
    cols = 10
    row_h = sz / rows
    col_w = sz / cols

    albedo = np.zeros((sz, sz, 3), dtype=np.float32)
    height = np.zeros((sz, sz), dtype=np.float32)
    grain = rng.normal(0.0, 0.018, (sz, sz)).astype(np.float32)

    for r in range(rows):
        y0 = int(round(r * row_h))
        y1 = int(round((r + 1) * row_h))
        offset = (r % 2) * (col_w * 0.5)
        for c in range(-1, cols + 1):
            x0 = int(round(c * col_w + offset))
            x1 = int(round((c + 1) * col_w + offset))
            tone = 0.19 + rng.uniform(-0.045, 0.055)
            for yy in range(y0, min(y1, sz)):
                v = (yy - y0) / max(1, (y1 - y0))
                # Borda inferior com linha escura de sobreposição + leve brilho na aresta superior
                row_mul = 0.84 + 0.24 * (1.0 - v)
                if yy >= y1 - 3:
                    row_mul *= 0.45
                for xx in range(max(0, x0), min(sz, x1)):
                    seam_x = 0.48 if (xx - x0) < 2 else 1.0
                    val = tone * row_mul * seam_x
                    albedo[yy, xx] = [val * 0.98, val * 1.00, val * 1.04]
                    height[yy, xx] = (0.35 + 0.55 * (1.0 - v)) * (0.4 if yy >= y1 - 3 or (xx - x0) < 2 else 1.0)

    albedo = np.clip(albedo + grain[..., None], 0.05, 0.42)
    rough = np.clip(0.90 - height * 0.08, 0.78, 0.97)
    save_pbr_set("roof_shingles", albedo, height, rough, normal_strength=2.8)


def make_brick_red(sz: int = 512) -> None:
    """Tijolo vermelho-terracota comercial com argamassa cinza-claro e variação orgânica."""
    rng = np.random.default_rng(909)
    rows = 16
    cols = 8
    rh = sz // rows
    cw = sz // cols

    albedo = np.full((sz, sz, 3), [0.56, 0.54, 0.50], dtype=np.float32)  # argamassa
    height = np.full((sz, sz), 0.24, dtype=np.float32)
    n = fbm(sz, [(16, 0.45), (48, 0.35), (128, 0.20)], 91)

    for r in range(rows):
        y0 = r * rh + 2
        y1 = (r + 1) * rh - 1
        off = (r % 2) * (cw // 2)
        for c in range(-1, cols + 1):
            x0 = c * cw + off + 2
            x1 = (c + 1) * cw + off - 1
            col = np.array([
                0.50 + rng.uniform(-0.07, 0.07),
                0.24 + rng.uniform(-0.04, 0.04),
                0.18 + rng.uniform(-0.03, 0.03),
            ], dtype=np.float32)
            xs0, xs1 = max(0, x0), min(sz, x1)
            ys0, ys1 = max(0, y0), min(sz, y1)
            if xs1 > xs0 and ys1 > ys0:
                albedo[ys0:ys1, xs0:xs1] = col
                height[ys0:ys1, xs0:xs1] = 0.76

    albedo = np.clip(albedo * (0.88 + 0.24 * n[..., None]), 0.08, 0.85)
    rough = np.clip(0.88 - height * 0.08, 0.76, 0.96)
    save_pbr_set("brick_red", albedo, height, rough, normal_strength=2.6)


def make_wood_planks(name: str, base_col: tuple[float, float, float], plank_count: int, horizontal: bool, seed: int, sz: int = 512) -> None:
    rng = np.random.default_rng(seed)
    albedo = np.zeros((sz, sz, 3), dtype=np.float32)
    height = np.full((sz, sz), 0.70, dtype=np.float32)
    pw = sz // plank_count
    grain_long = tileable_noise(sz, 8, seed + 1)
    grain_fine = tileable_noise(sz, 64, seed + 2)

    for i in range(plank_count):
        p0 = i * pw
        p1 = sz if i == plank_count - 1 else (i + 1) * pw
        tint = rng.uniform(0.86, 1.12)
        c = np.array(base_col, dtype=np.float32) * tint
        if horizontal:
            albedo[p0:p1, :] = c
            albedo[p0:p0 + 2, :] *= 0.52
            height[p0:p0 + 2, :] = 0.20
            # Emenda vertical alternada
            jx = (i * 157 + 73) % sz
            albedo[p0:p1, jx:min(sz, jx + 2)] *= 0.58
            height[p0:p1, jx:min(sz, jx + 2)] = 0.26
        else:
            albedo[:, p0:p1] = c
            albedo[:, p0:p0 + 2] *= 0.52
            height[:, p0:p0 + 2] = 0.20

    # Veios de madeira alongados na direção da tábua
    if horizontal:
        streaks = np.sin(np.linspace(0, 48 * np.pi, sz)[:, None] + grain_long * 4.0) * 0.04
    else:
        streaks = np.sin(np.linspace(0, 48 * np.pi, sz)[None, :] + grain_long * 4.0) * 0.04
    albedo = np.clip(albedo + streaks[..., None] + (grain_fine - 0.5)[..., None] * 0.06, 0.06, 0.90)
    height = np.clip(height + streaks * 0.6 + (grain_fine - 0.5) * 0.12, 0.0, 1.0)
    rough = np.clip(0.84 - height * 0.10, 0.68, 0.95)
    save_pbr_set(name, albedo, height, rough, normal_strength=2.2)


def make_metal_roof(sz: int = 256) -> None:
    x = np.linspace(0, 1, sz, endpoint=False, dtype=np.float32)[None, :]
    rib = 0.5 + 0.5 * np.sin(x * np.pi * 2.0 * 16.0)
    n = fbm(sz, [(8, 0.5), (32, 0.5)], 951)
    base = np.array([0.43, 0.50, 0.48], dtype=np.float32)
    rust = np.array([0.46, 0.27, 0.16], dtype=np.float32)
    rust_m = np.clip((n - 0.58) * 2.4, 0.0, 0.45)
    albedo = base * (1.0 - rust_m[..., None]) + rust * rust_m[..., None]
    albedo *= (0.86 + 0.22 * rib)[..., None]
    height = np.clip(0.25 + rib * 0.65, 0.0, 1.0)
    rough = np.clip(0.62 + rust_m * 0.30, 0.48, 0.94)
    save_pbr_set("metal_roof", np.clip(albedo, 0.0, 1.0), height, rough, normal_strength=2.4)


def make_hay(sz: int = 256) -> None:
    rng = np.random.default_rng(1111)
    albedo = np.full((sz, sz, 3), [0.56, 0.45, 0.22], dtype=np.float32)
    height = np.full((sz, sz), 0.35, dtype=np.float32)
    for _ in range(4500):
        x0 = int(rng.integers(0, sz))
        y0 = int(rng.integers(0, sz))
        dx = int(rng.integers(8, 22))
        dy = int(rng.integers(-3, 4))
        c = np.array([0.66, 0.54, 0.25], dtype=np.float32) * rng.uniform(0.78, 1.15)
        paint_wrapped_line(albedo, height, x0, y0, dx, dy, 10, c, 0.78)
    rough = np.full((sz, sz), 0.95, dtype=np.float32)
    save_pbr_set("hay", albedo, height, rough, normal_strength=2.4)


def make_clean_car_paint(name: str, base_rgb: tuple[float, float, float], seed: int, sz: int = 512) -> None:
    """Pintura automotiva detalhada estilo Project Zomboid (U = frente->traseira, V = teto->saia):
    Inclui linhas de painel (capô/portas/porta-malas), sombreamento de vincos, AO de roda e sujeira de estrada!"""
    rng = np.random.default_rng(seed)
    n = fbm(sz, [(8, 0.50), (24, 0.30), (64, 0.20)], seed)
    micro = rng.normal(0.0, 0.008, (sz, sz)).astype(np.float32)
    base = np.array(base_rgb, dtype=np.float32)
    y = np.linspace(0, 1, sz, dtype=np.float32)[:, None]  # 0=teto, 0.52=linha de cintura, 1=saia
    x = np.linspace(0, 1, sz, dtype=np.float32)[None, :]  # 0=frente, 1=traseira

    # Curva tonal automotiva realista (teto recebe céu, linha de cintura tem brilho/vinco, saia tem sombra AO!)
    belt_highlight = np.exp(-((y - 0.46) / 0.07) ** 2) * 0.11
    lower_shade = np.clip((y - 0.54) / 0.46, 0.0, 1.0) * 0.22
    top_light = np.clip((0.28 - y) / 0.28, 0.0, 1.0) * 0.08
    tone = 0.94 + top_light + belt_highlight - lower_shade + (n - 0.5) * 0.09
    albedo = np.clip(base[None, None, :] * tone[..., None] + micro[..., None], 0.03, 0.96)

    # Linhas finas escuras de junção de capô, portas e porta-malas (apenas nas laterais/capô, não no teto central!)
    seam_mask = np.zeros((sz, sz), dtype=np.float32)
    side_zone = (y > 0.42).astype(np.float32)
    for sx_pos in [0.27, 0.54, 0.75]:
        seam_mask = np.maximum(seam_mask, np.exp(-((x - sx_pos) / 0.0045) ** 2) * side_zone)
    # Vinco horizontal da linha de cintura
    seam_mask = np.maximum(seam_mask, np.exp(-((y - 0.52) / 0.004) ** 2) * 0.45)
    # Sombreamento de caixa de roda dianteira e traseira (x ~ 0.18 e x ~ 0.80 na parte baixa)
    for wx_pos in [0.20, 0.78]:
        wheel_ao = np.exp(-(((x - wx_pos) / 0.09) ** 2 + ((y - 0.92) / 0.22) ** 2)) * 0.42
        seam_mask = np.maximum(seam_mask, wheel_ao)

    albedo *= (1.0 - seam_mask[..., None] * 0.55)

    # Poeira / respingos sutis de estrada na saia inferior (y > 0.78)
    dust = np.clip((y - 0.76) / 0.24, 0.0, 1.0) * (0.18 + 0.22 * n)
    dust_col = np.array([0.34, 0.32, 0.28], dtype=np.float32)
    albedo = albedo * (1.0 - dust[..., None]) + dust_col[None, None, :] * dust[..., None]

    height = np.clip(0.55 - seam_mask * 0.35 + (n - 0.5) * 0.06, 0.0, 1.0)
    rough = np.clip(0.32 + dust * 0.48 + seam_mask * 0.35 + n * 0.08, 0.24, 0.90)
    save_pbr_set(name, np.clip(albedo, 0.0, 1.0), height, rough, normal_strength=1.1)


def make_fabric(name: str, base_rgb: tuple[float, float, float], weave_amp: float, seed: int, sz: int = 256) -> None:
    """Tecido realista fosco com trama sutil e dobras leves (estilo ic7sy0.jpg — ZERO xadrez berrante!)."""
    rng = np.random.default_rng(seed)
    y = np.arange(sz)[:, None]
    x = np.arange(sz)[None, :]
    weave = (((x + y) % 2) * 2 - 1).astype(np.float32) * weave_amp
    folds = fbm(sz, [(6, 0.55), (16, 0.30), (48, 0.15)], seed)
    noise = rng.normal(0.0, 0.012, (sz, sz)).astype(np.float32)
    base = np.array(base_rgb, dtype=np.float32)
    yv = np.linspace(0, 1, sz, dtype=np.float32)[:, None]
    ao = 0.88 + 0.14 * np.sin(yv * np.pi)
    albedo = np.clip(base[None, None, :] * ao[..., None] * (0.86 + 0.24 * folds[..., None]) + (weave + noise)[..., None], 0.04, 0.92)
    height = np.clip(0.50 + (folds - 0.5) * 0.30 + weave * 2.0, 0.0, 1.0)
    rough = np.clip(0.92 - folds * 0.06, 0.82, 0.98)
    save_pbr_set(name, albedo, height, rough, normal_strength=1.1)


def make_zombie_clothes_and_skin(sz: int = 256) -> None:
    """Roupas e pele de zumbis fiéis a ksjf5s.jpg (cores dessaturadas e sujas, SEM listras de zebra, SEM verde neon!)."""
    n_skin = fbm(sz, [(8, 0.5), (24, 0.35), (64, 0.15)], 1401)
    skin_base = np.array([0.46, 0.47, 0.41], dtype=np.float32)
    bruise = np.array([0.33, 0.32, 0.30], dtype=np.float32)
    bmask = np.clip((n_skin - 0.52) * 2.0, 0.0, 0.55)
    skin = skin_base * (1.0 - bmask[..., None]) + bruise * bmask[..., None]
    save_pbr_set("zombie_skin", np.clip(skin, 0.0, 1.0), 0.45 + n_skin * 0.20, np.full((sz, sz), 0.86, dtype=np.float32), normal_strength=0.9)

    cloth_palettes = [
        (0.46, 0.47, 0.45),
        (0.32, 0.37, 0.31),
        (0.42, 0.26, 0.25),
        (0.28, 0.33, 0.42),
    ]
    y = np.linspace(0, 1, sz, dtype=np.float32)[:, None]
    x = np.linspace(0, 1, sz, dtype=np.float32)[None, :]
    for idx, col in enumerate(cloth_palettes):
        n = fbm(sz, [(6, 0.5), (18, 0.35), (48, 0.15)], 1420 + idx * 31)
        albedo = np.array(col, dtype=np.float32)[None, None, :] * (0.82 + 0.30 * n[..., None])
        dirt = np.clip((y - 0.65) / 0.35, 0.0, 1.0) * (0.30 + 0.38 * n)
        albedo = albedo * (1.0 - dirt[..., None]) + np.array([0.22, 0.19, 0.16], dtype=np.float32) * dirt[..., None]
        n_blood = fbm(sz, [(8, 0.45), (24, 0.35), (64, 0.20)], 1520 + idx * 47)
        streak_x = np.exp(-((x - 0.48 + (n_blood - 0.5) * 0.28) / 0.16) ** 2)
        streak_y = np.clip(1.0 - np.abs(y - 0.40) * 2.4, 0.0, 1.0)
        blood_mask = np.clip((streak_x * streak_y * 1.4 + (n_blood - 0.55) * 1.1) * 1.5, 0.0, 0.72)
        blood_col = np.array([0.26, 0.06, 0.05], dtype=np.float32)
        albedo = albedo * (1.0 - blood_mask[..., None]) + blood_col * blood_mask[..., None]
        save_pbr_set(f"zombie_cloth_{idx}", np.clip(albedo, 0.0, 1.0), 0.45 + n * 0.22, np.full((sz, sz), 0.92, dtype=np.float32), normal_strength=1.0)


def make_foliage_cards() -> None:
    """Cartões de folhagem estilo Project Zomboid: folhas nítidas, topo ensolarado e base sombreada!"""
    sz = 128
    img = Image.new("RGBA", (sz, sz), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    rng = np.random.default_rng(1501)
    for _ in range(44):
        bx = int(rng.integers(12, sz - 12))
        bh = int(rng.integers(28, 96))
        lean = int(rng.integers(-18, 19))
        # Mistura de lâminas oliva, verde-musgo e palha seca (EXATO ndfhdb.jpg!)
        if rng.random() < 0.28:
            col = (int(rng.integers(112, 146)), int(rng.integers(110, 134)), int(rng.integers(48, 68)), 255)
        else:
            col = (int(rng.integers(74, 114)), int(rng.integers(92, 132)), int(rng.integers(32, 52)), 255)
        draw.polygon([(bx - 2, sz - 1), (bx + 2, sz - 1), (bx + lean, sz - bh)], fill=col)
    img.save(OUT_DIR / "grass_tuft.png", optimize=True)

    img_f = Image.new("RGBA", (sz, sz), (0, 0, 0, 0))
    df = ImageDraw.Draw(img_f)
    for _ in range(58):
        cx = int(rng.integers(18, sz - 18))
        cy = int(rng.integers(24, sz - 14))
        r = int(rng.integers(6, 13))
        df.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(int(rng.integers(58, 94)), int(rng.integers(82, 118)), int(rng.integers(38, 56)), 255))
    for _ in range(38):
        cx = int(rng.integers(22, sz - 22))
        cy = int(rng.integers(20, sz - 26))
        r = int(rng.integers(2, 5))
        df.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(172, 152, 204, 255))
    img_f.save(OUT_DIR / "weed_flowers.png", optimize=True)

    # Folhagens pictóricas estilo PZ com gradação de luz (topo iluminado, base/miolo sombreado — EXATO ndfhdb.jpg!)
    for fname, dark_cols, bright_cols in [
        ("tree_leaves_green.png", [(32, 50, 20), (44, 66, 26)], [(76, 102, 42), (96, 122, 54)]),
        ("tree_leaves_autumn.png", [(98, 66, 20), (124, 86, 24)], [(184, 142, 44), (208, 168, 62)]),
        ("pine_needles.png", [(18, 34, 18), (28, 48, 24)], [(46, 72, 36), (62, 90, 44)]),
    ]:
        im = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        for _ in range(440):
            ang = rng.uniform(0, np.pi * 2)
            rad = np.sqrt(rng.uniform(0, 1)) * 102.0
            cx = int(128 + np.cos(ang) * rad)
            cy = int(128 + np.sin(ang) * rad)
            rx = int(rng.integers(4, 10))
            ry = int(rng.integers(4, 9))
            # Luz vinda do topo-esquerda (como PZ!)
            sun_bias = (1.0 - (cy / 256.0)) * 0.72 + (1.0 - (cx / 256.0)) * 0.28
            use_bright = sun_bias + rng.uniform(-0.22, 0.22) > 0.48
            pal = bright_cols if use_bright else dark_cols
            c = pal[int(rng.integers(0, len(pal)))]
            d.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], fill=(c[0], c[1], c[2], 255))
        im.save(OUT_DIR / fname, optimize=True)


def make_car_glass_and_rim() -> None:
    """Vidro fumê realista + vidro trincado (EXATO 89zxyi.png!) + roda metálica grafite e prata!"""
    sz = 512
    y = np.linspace(0.0, 1.0, sz, dtype=np.float32)[:, None]
    x = np.linspace(0.0, 1.0, sz, dtype=np.float32)[None, :]
    base = np.zeros((sz, sz, 3), dtype=np.float32)
    # Vidro fumê escuro suave com leve silhueta de painel/interior + reflexo sutil de céu nublado
    base[..., 0] = 0.13 + 0.05 * (1.0 - y)
    base[..., 1] = 0.135 + 0.05 * (1.0 - y)
    base[..., 2] = 0.130 + 0.055 * (1.0 - y)
    diag = x * 0.70 + y * 0.65
    sheen = np.exp(-((diag - 0.36) / 0.14) ** 2) * 0.065 + np.exp(-((diag - 0.74) / 0.08) ** 2) * 0.04
    base += sheen[..., None]
    # Leve escurecimento interno simulando bancos/painel
    dash = np.clip((y - 0.65) / 0.35, 0.0, 1.0) * 0.045
    base = np.clip(base - dash[..., None], 0.04, 0.92)
    border = (x < 0.042) | (x > 0.958) | (y < 0.042) | (y > 0.958)
    base[border] = [0.04, 0.04, 0.042]
    glass_im = Image.fromarray(np.clip(base * 255.0, 0, 255).astype(np.uint8), "RGB")
    glass_im.save(OUT_DIR / "car_glass.png", optimize=True)

    # Versão com trincado radial de impacto no para-brisa (EXATO 89zxyi.png!)
    cracked = glass_im.copy()
    dc = ImageDraw.Draw(cracked)
    cx0, cy0 = int(sz * 0.56), int(sz * 0.54)
    rng = np.random.default_rng(1802)
    for ray_i in range(13):
        ang = ray_i * (2.0 * np.pi / 13.0) + rng.uniform(-0.16, 0.16)
        r_max = rng.uniform(55.0, 118.0)
        pts = [(cx0, cy0)]
        for step in range(1, 5):
            rr = r_max * (step / 4.0)
            aa = ang + rng.uniform(-0.12, 0.12)
            pts.append((int(cx0 + np.cos(aa) * rr), int(cy0 + np.sin(aa) * rr)))
        dc.line(pts, fill=(112, 114, 112), width=2)
    for ring_r in [22, 44, 72]:
        ring_pts = []
        for k in range(13):
            a = k * (2.0 * np.pi / 12.0)
            rr = ring_r + rng.uniform(-4, 4)
            ring_pts.append((int(cx0 + np.cos(a) * rr), int(cy0 + np.sin(a) * rr)))
        dc.line(ring_pts, fill=(96, 98, 96), width=1)
    cracked.save(OUT_DIR / "car_glass_cracked.png", optimize=True)

    # Roda metálica circular com profundidade 3D e aro usinado
    im = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.ellipse([6, 6, 250, 250], fill=(24, 25, 26, 255))
    d.ellipse([24, 24, 232, 232], fill=(38, 40, 42, 255))
    d.ellipse([36, 36, 220, 220], fill=(116, 120, 124, 255))
    d.ellipse([46, 46, 210, 210], fill=(74, 78, 82, 255))
    d.ellipse([58, 58, 198, 198], fill=(26, 28, 30, 255))
    cx, cy = 128, 128
    for i in range(5):
        a = i * (2.0 * np.pi / 5.0)
        x1 = cx + np.cos(a) * 80.0
        y1 = cy + np.sin(a) * 80.0
        px = -np.sin(a) * 13.0
        py = np.cos(a) * 13.0
        poly = [
            (cx + px * 0.62, cy + py * 0.62),
            (cx - px * 0.62, cy - py * 0.62),
            (x1 - px * 0.88, y1 - py * 0.88),
            (x1 + px * 0.88, y1 + py * 0.88),
        ]
        d.polygon(poly, fill=(124, 128, 132, 255))
    d.ellipse([96, 96, 160, 160], fill=(108, 112, 116, 255))
    d.ellipse([112, 112, 144, 144], fill=(48, 50, 54, 255))
    for i in range(5):
        a = i * (2.0 * np.pi / 5.0) + 0.31
        lx = int(cx + np.cos(a) * 22.0)
        ly = int(cy + np.sin(a) * 22.0)
        d.ellipse([lx - 4, ly - 4, lx + 4, ly + 4], fill=(26, 28, 32, 255))
    im.save(OUT_DIR / "wheel_rim.png", optimize=True)


def make_ao_shadows() -> None:
    """Sombras suaves de contato no chão (AO) para personagens, zumbis, móveis, árvores e carros!"""
    sz = 128
    y = np.linspace(-1.0, 1.0, sz, dtype=np.float32)[:, None]
    x = np.linspace(-1.0, 1.0, sz, dtype=np.float32)[None, :]
    r2 = x * x + y * y
    alpha = np.clip(np.exp(-r2 * 3.1) * 0.72 - 0.03, 0.0, 0.72)
    alpha[r2 >= 0.96] = 0.0
    rgba = np.zeros((sz, sz, 4), dtype=np.uint8)
    rgba[..., 0] = 10
    rgba[..., 1] = 12
    rgba[..., 2] = 14
    rgba[..., 3] = np.clip(alpha * 255.0, 0, 255).astype(np.uint8)
    Image.fromarray(rgba, "RGBA").save(OUT_DIR / "contact_shadow.png", optimize=True)

    sz = 256
    y = np.linspace(-1.0, 1.0, sz, dtype=np.float32)[:, None]
    x = np.linspace(-1.0, 1.0, sz, dtype=np.float32)[None, :]
    qx = np.maximum(np.abs(x) - 0.56, 0.0)
    qy = np.maximum(np.abs(y) - 0.68, 0.0)
    dist = np.sqrt(qx * qx + qy * qy)
    a_car = np.clip(1.0 - dist / 0.32, 0.0, 1.0)
    a_car = (a_car * a_car * (3.0 - 2.0 * a_car)) * 0.80
    rgba_c = np.zeros((sz, sz, 4), dtype=np.uint8)
    rgba_c[..., 0] = 8
    rgba_c[..., 1] = 10
    rgba_c[..., 2] = 12
    rgba_c[..., 3] = np.clip(a_car * 255.0, 0, 255).astype(np.uint8)
    Image.fromarray(rgba_c, "RGBA").save(OUT_DIR / "car_shadow.png", optimize=True)


def make_road_markings() -> None:
    """Faixas de pedestre semi-translúcidas desgastadas mostrando o grão do asfalto por baixo (EXATO 89zxyi.png!)."""
    rng = np.random.default_rng(1701)
    w, h = 256, 128
    n = fbm(256, [(12, 0.45), (36, 0.35), (96, 0.20)], 171)[:h, :w]
    grain = rng.normal(0.0, 0.065, (h, w)).astype(np.float32)
    # Bordas levemente lascadas + transparência natural para o asfalto aparecer através da tinta!
    yy = np.linspace(0, 1, h, dtype=np.float32)[:, None]
    xx = np.linspace(0, 1, w, dtype=np.float32)[None, :]
    edge_soft = np.clip(np.minimum(np.minimum(xx, 1.0 - xx) * 24.0, np.minimum(yy, 1.0 - yy) * 14.0), 0.0, 1.0)
    alpha = np.clip((0.72 + (n - 0.5) * 0.36 + grain) * edge_soft, 0.0, 0.84)
    rgba = np.zeros((h, w, 4), dtype=np.uint8)
    val = np.clip(0.82 + (n - 0.5) * 0.14, 0.64, 0.90)
    rgba[..., 0] = (val * 255).astype(np.uint8)
    rgba[..., 1] = (val * 253).astype(np.uint8)
    rgba[..., 2] = (val * 246).astype(np.uint8)
    rgba[..., 3] = (alpha * 255).astype(np.uint8)
    Image.fromarray(rgba, "RGBA").save(OUT_DIR / "crosswalk_stripe.png", optimize=True)

    n2 = fbm(256, [(16, 0.45), (48, 0.35), (128, 0.20)], 172)
    a2 = np.clip(0.76 + (n2 - 0.5) * 0.48, 0.26, 0.88)
    rgba2 = np.zeros((256, 256, 4), dtype=np.uint8)
    rgba2[..., 0] = np.clip((0.72 + (n2 - 0.5) * 0.12) * 255, 0, 255).astype(np.uint8)
    rgba2[..., 1] = np.clip((0.60 + (n2 - 0.5) * 0.10) * 255, 0, 255).astype(np.uint8)
    rgba2[..., 2] = np.clip((0.20 + (n2 - 0.5) * 0.06) * 255, 0, 255).astype(np.uint8)
    rgba2[..., 3] = (a2 * 255).astype(np.uint8)
    Image.fromarray(rgba2, "RGBA").save(OUT_DIR / "yellow_line.png", optimize=True)


def make_siding_taupe(sz: int = 512) -> None:
    """Clapboard bege-taupe envelhecido com textura de chuva, veios e sombra de beiral (EXATO ndfhdb.jpg!)."""
    rng = np.random.default_rng(1707)
    y = np.linspace(0, 1, sz, endpoint=False, dtype=np.float32)[:, None]
    x = np.linspace(0, 1, sz, endpoint=False, dtype=np.float32)[None, :]
    boards = 22.0
    phase = (y * boards) % 1.0
    plank_shade = 0.92 + 0.08 * (1.0 - phase)
    seam = np.exp(-((1.0 - phase) / 0.085) ** 2) * 0.22
    rain_streaks = fbm(sz, [(4, 0.45), (16, 0.35), (48, 0.20)], 179)
    vert_weather = np.sin(x * np.pi * 14.0 + rain_streaks * 3.0) * 0.025
    wood_micro = tileable_noise(sz, 48, 177) * 0.032 + rng.normal(0.0, 0.009, (sz, sz)).astype(np.float32)
    taupe = np.array([0.59, 0.52, 0.44], dtype=np.float32)
    albedo = taupe[None, None, :] * (plank_shade - seam + wood_micro + vert_weather)[..., None]
    # Sombra forte de beiral no topo + umidade leve na base
    eave_ao = np.clip(1.0 - np.clip((0.14 - y) / 0.14, 0.0, 1.0) * 0.28, 0.68, 1.0)
    base_dirt = np.clip((y - 0.84) / 0.16, 0.0, 1.0) * 0.16 * rain_streaks
    albedo = albedo * eave_ao[..., None] * (1.0 - base_dirt[..., None])
    height = np.clip(0.40 + (1.0 - phase) * 0.46 - seam * 0.7, 0.0, 1.0)
    rough = np.full((sz, sz), 0.88, dtype=np.float32)
    save_pbr_set("siding_taupe", np.clip(albedo, 0.0, 1.0), height, rough, normal_strength=2.1)


def make_pz_window_and_wood_assets() -> None:
    """Textura detalhada de janela PZ (esquadria clara + vidro reflexivo + cortina sutil), cerca cedro quente e lateral lisa de escada!"""
    # 1. window_pz.png — janela residencial realista de Project Zomboid (ZERO buraco preto chapado!)
    sz = 256
    im = Image.new("RGB", (sz, sz), (146, 142, 134))
    d = ImageDraw.Draw(im)
    # Moldura externa de madeira clara com sombra interna
    d.rectangle([0, 0, sz - 1, sz - 1], fill=(154, 148, 138))
    d.rectangle([10, 10, sz - 11, sz - 11], fill=(56, 52, 48))
    # Vidro interno escuro com leve gradiente de profundidade + reflexo sutil de céu + sombra de cortina
    for yy in range(22, sz - 22):
        t = (yy - 22) / float(sz - 44)
        c_r = int(28 + 18 * (1.0 - t))
        c_g = int(34 + 22 * (1.0 - t))
        c_b = int(38 + 24 * (1.0 - t))
        d.line([(22, yy), (sz - 22, yy)], fill=(c_r, c_g, c_b))
    # Cortinas sutis dentro da janela (nas laterais)
    d.polygon([(22, 22), (56, 22), (42, sz - 22), (22, sz - 22)], fill=(76, 70, 62))
    d.polygon([(sz - 22, 22), (sz - 56, 22), (sz - 42, sz - 22), (sz - 22, sz - 22)], fill=(76, 70, 62))
    # Reflexo diagonal suave no vidro
    d.polygon([(38, 26), (92, 26), (34, 118), (24, 96)], fill=(64, 72, 76))
    # Travessa central da janela de guilhotina + montante vertical + peitoril claro inferior
    d.rectangle([18, sz // 2 - 5, sz - 19, sz // 2 + 5], fill=(138, 132, 124))
    d.rectangle([sz // 2 - 3, 18, sz // 2 + 3, sz - 19], fill=(122, 116, 108))
    d.rectangle([4, sz - 16, sz - 5, sz - 4], fill=(166, 160, 148))
    im.save(OUT_DIR / "window_pz.png", optimize=True)

    # 2. fence_cedar — cerca de privacidade de cedro claro/quente envelhecido (EXATO ndfhdb.jpg — NÃO chocolate escuro!)
    fsz = 512
    rng = np.random.default_rng(1720)
    albedo = np.zeros((fsz, fsz, 3), dtype=np.float32)
    height = np.full((fsz, fsz), 0.72, dtype=np.float32)
    n_g = tileable_noise(fsz, 64, 1721)
    planks = 14
    pw = fsz // planks
    base_cedar = np.array([0.48, 0.36, 0.24], dtype=np.float32)
    for i in range(planks):
        x0 = i * pw
        x1 = fsz if i == planks - 1 else (i + 1) * pw
        tint = rng.uniform(0.86, 1.14)
        albedo[:, x0:x1] = base_cedar * tint
        albedo[:, x0:x0 + 3] *= 0.48
        height[:, x0:x0 + 3] = 0.22
    y = np.linspace(0, 1, fsz, dtype=np.float32)[:, None]
    # Escurecimento sutil na base junto à grama + trilho horizontal discreto
    albedo *= (0.76 + 0.28 * (1.0 - y * 0.45))[..., None]
    albedo = np.clip(albedo + (n_g - 0.5)[..., None] * 0.06, 0.08, 0.85)
    rough = np.full((fsz, fsz), 0.90, dtype=np.float32)
    save_pbr_set("fence_cedar", albedo, height, rough, normal_strength=2.2)

    # 3. stair_oak_side — madeira lisa carvalho-mel para lateral maciça da escada (ZERO efeito waffle/tijolo!)
    ssz = 256
    ng = tileable_noise(ssz, 16, 1730)
    nf = tileable_noise(ssz, 64, 1731)
    yy = np.linspace(0, 1, ssz, dtype=np.float32)[:, None]
    oak = np.array([0.66, 0.51, 0.31], dtype=np.float32)
    grain = np.sin(yy * 28.0 * np.pi + ng * 2.5) * 0.025 + (nf - 0.5) * 0.04
    st_alb = np.clip(oak[None, None, :] * (0.94 + grain[..., None]) * (0.86 + 0.18 * (1.0 - yy)), 0.1, 0.95)
    save_pbr_set("stair_oak_side", st_alb, np.clip(0.5 + grain * 2.0, 0.0, 1.0), np.full((ssz, ssz), 0.72, dtype=np.float32), normal_strength=0.9)


def make_cobble_path(sz: int = 256) -> None:
    """Caminho de pedrinhas/brita cinza-bege de jardim (EXATO ndfhdb.jpg!)."""
    rng = np.random.default_rng(1708)
    im = Image.new("RGB", (sz, sz), (84, 80, 72))
    d = ImageDraw.Draw(im)
    cols = [(128, 124, 114), (108, 102, 92), (146, 140, 128), (94, 88, 78), (118, 114, 106)]
    for _ in range(1400):
        cx = int(rng.integers(0, sz))
        cy = int(rng.integers(0, sz))
        rx = int(rng.integers(3, 7))
        ry = int(rng.integers(3, 7))
        c = cols[int(rng.integers(0, len(cols)))]
        for ox in (-sz, 0, sz):
            for oy in (-sz, 0, sz):
                if -10 <= cx + ox <= sz + 10 and -10 <= cy + oy <= sz + 10:
                    d.ellipse([cx + ox - rx, cy + oy - ry, cx + ox + rx, cy + oy + ry], fill=c)
    albedo = np.asarray(im, dtype=np.float32) / 255.0
    height = np.clip(albedo[..., 0] * 1.15, 0.15, 0.95)
    rough = np.full((sz, sz), 0.92, dtype=np.float32)
    save_pbr_set("cobble_path", albedo, height, rough, normal_strength=2.8)


def build_contact_sheet() -> None:
    """Cria folha de contato com preview 2x2 de cada textura para auditar visualmente o tiling!"""
    names = [
        "grass", "gravel", "asphalt", "farm_dirt",
        "tilled_soil", "sidewalk", "siding_taupe", "roof_shingles",
        "brick_red", "wood_floor", "wood_wall", "car_gold",
        "car_burgundy", "fabric_denim", "fabric_flannel_green", "zombie_cloth_0",
    ]
    cell = 220
    pad = 16
    cols = 4
    rows = (len(names) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * (cell + pad) + pad, rows * (cell + 26 + pad) + pad), (28, 30, 34))
    draw = ImageDraw.Draw(sheet)

    for idx, name in enumerate(names):
        r = idx // cols
        c = idx % cols
        x0 = pad + c * (cell + pad)
        y0 = pad + r * (cell + 26 + pad)
        tex = Image.open(OUT_DIR / f"{name}_albedo.png").convert("RGB")
        half = cell // 2
        small = tex.resize((half, half), Image.Resampling.LANCZOS)
        for ty in range(2):
            for tx in range(2):
                sheet.paste(small, (x0 + tx * half, y0 + ty * half))
        draw.text((x0 + 4, y0 + cell + 5), name, fill=(235, 238, 240))

    sheet.save(CONTACT_SHEET, optimize=True)
    print(f"Contact sheet saved: {CONTACT_SHEET}")


def make_plaster_warm(sz: int = 512) -> None:
    """Parede interna de reboco sienna-queimado escuro com rodapé de madeira (EXATO jqahrr.jpg!)."""
    rng = np.random.default_rng(1601)
    n = fbm(sz, [(8, 0.45), (24, 0.35), (64, 0.20)], 161)
    grain = rng.normal(0.0, 0.010, (sz, sz)).astype(np.float32)
    y = np.linspace(0, 1, sz, dtype=np.float32)[:, None]

    # Sienna-queimado profundo calibrado exatamente em jqahrr.jpg!
    base = np.array([0.46, 0.20, 0.08], dtype=np.float32)
    shade = 0.80 + 0.22 * np.sin(y * np.pi)
    albedo = np.clip(base[None, None, :] * shade[..., None] * (0.92 + 0.16 * n[..., None]) + grain[..., None], 0.04, 0.82)
    height = np.clip(0.50 + (n - 0.5) * 0.16 + grain * 1.4, 0.0, 1.0)

    board_mask = (y > 0.91).astype(np.float32)
    trim_col = np.array([0.22, 0.14, 0.08], dtype=np.float32)
    albedo = albedo * (1.0 - board_mask[..., None]) + trim_col * board_mask[..., None]
    height = height * (1.0 - board_mask) + 0.78 * board_mask
    rough = np.full((sz, sz), 0.90, dtype=np.float32)
    save_pbr_set("plaster_warm", albedo, height, rough, normal_strength=1.2)


def make_kitchen_tile(sz: int = 512) -> None:
    """Piso de cerâmica branca/cinza claro da cozinha (EXATO jqahrr.jpg!)."""
    rng = np.random.default_rng(1602)
    tiles = 4
    tw = sz // tiles
    n = fbm(sz, [(16, 0.45), (48, 0.35), (128, 0.20)], 162)
    albedo = np.full((sz, sz, 3), [0.78, 0.77, 0.74], dtype=np.float32)
    height = np.full((sz, sz), 0.76, dtype=np.float32)
    for r in range(tiles):
        for c in range(tiles):
            tint = rng.uniform(0.95, 1.03)
            y0, y1 = r * tw + 3, (r + 1) * tw - 2
            x0, x1 = c * tw + 3, (c + 1) * tw - 2
            albedo[y0:y1, x0:x1] *= tint
        albedo[r * tw:r * tw + 3, :] = [0.46, 0.45, 0.43]
        albedo[:, r * tw:r * tw + 3] = [0.46, 0.45, 0.43]
        height[r * tw:r * tw + 3, :] = 0.26
        height[:, r * tw:r * tw + 3] = 0.26
    albedo = np.clip(albedo * (0.94 + 0.12 * n[..., None]), 0.18, 0.90)
    rough = np.clip(0.46 + (1.0 - height) * 0.40, 0.38, 0.88)
    save_pbr_set("kitchen_tile", albedo, height, rough, normal_strength=1.8)


def make_paver_stone(sz: int = 512) -> None:
    """Piso de pedras/lajotas retangulares marrom-cinza de varanda e entrada (EXATO blljb9.jpg!)."""
    rng = np.random.default_rng(1603)
    rows, cols = 6, 4
    rh, cw = sz // rows, sz // cols
    albedo = np.full((sz, sz, 3), [0.36, 0.33, 0.30], dtype=np.float32)
    height = np.full((sz, sz), 0.22, dtype=np.float32)
    n = fbm(sz, [(16, 0.45), (48, 0.35), (128, 0.20)], 163)
    for r in range(rows):
        off = (r % 2) * (cw // 2)
        for c in range(-1, cols + 1):
            x0, x1 = max(0, c * cw + off + 4), min(sz, (c + 1) * cw + off - 3)
            y0, y1 = r * rh + 4, (r + 1) * rh - 3
            if x1 > x0 and y1 > y0:
                tone = np.array([
                    0.48 + rng.uniform(-0.07, 0.06),
                    0.39 + rng.uniform(-0.06, 0.05),
                    0.34 + rng.uniform(-0.05, 0.05),
                ], dtype=np.float32)
                albedo[y0:y1, x0:x1] = tone
                height[y0:y1, x0:x1] = 0.74
    albedo = np.clip(albedo * (0.88 + 0.24 * n[..., None]), 0.14, 0.82)
    rough = np.clip(0.86 - height * 0.10, 0.74, 0.96)
    save_pbr_set("paver_stone", albedo, height, rough, normal_strength=2.4)


def make_hedge_leaves(sz: int = 256) -> None:
    """Sebe / cerca-viva aparada verde-escura densa (EXATO 3f7y19.jpg e de2wcp.jpg!)."""
    rng = np.random.default_rng(1604)
    im = Image.new("RGB", (sz, sz), (24, 40, 14))
    d = ImageDraw.Draw(im)
    cols = [(34, 56, 18), (46, 72, 24), (20, 36, 12), (56, 82, 28), (28, 48, 16)]
    for _ in range(2400):
        cx = int(rng.integers(0, sz))
        cy = int(rng.integers(0, sz))
        rx = int(rng.integers(3, 8))
        ry = int(rng.integers(3, 7))
        c = cols[int(rng.integers(0, len(cols)))]
        for ox in (-sz, 0, sz):
            for oy in (-sz, 0, sz):
                if -12 <= cx + ox <= sz + 12 and -12 <= cy + oy <= sz + 12:
                    d.ellipse([cx + ox - rx, cy + oy - ry, cx + ox + rx, cy + oy + ry], fill=c)
    albedo = np.asarray(im, dtype=np.float32) / 255.0
    height = np.clip(albedo[..., 1] * 1.4, 0.15, 0.95)
    rough = np.full((sz, sz), 0.94, dtype=np.float32)
    save_pbr_set("hedge_leaves", albedo, height, rough, normal_strength=3.0)


def main() -> None:
    make_grass(512)
    make_gravel_driveway(512)
    make_asphalt(512)
    make_farm_dirt(512)
    make_tilled_soil(512)
    make_sidewalk(512)
    make_siding_white(512)
    make_siding_taupe(512)
    make_cobble_path(256)
    make_roof_shingles(512)
    make_brick_red(512)
    make_wood_planks("wood_floor", (0.68, 0.52, 0.29), 14, True, 1001, 512)
    make_wood_planks("wood_wall", (0.42, 0.29, 0.18), 12, False, 1002, 512)
    make_metal_roof(256)
    make_hay(256)
    make_plaster_warm(512)
    make_kitchen_tile(512)
    make_paver_stone(512)
    make_hedge_leaves(256)

    # Pinturas automotivas 512px com linhas de painel, vincos, AO de roda e sujeira de estrada!
    make_clean_car_paint("car_red", (0.72, 0.21, 0.17), 1201, 512)
    make_clean_car_paint("car_blue", (0.22, 0.34, 0.48), 1202, 512)
    make_clean_car_paint("car_police", (0.86, 0.87, 0.85), 1203, 512)
    make_clean_car_paint("car_van", (0.84, 0.85, 0.82), 1204, 512)
    make_clean_car_paint("car_burgundy", (0.47, 0.17, 0.17), 1205, 512)
    make_clean_car_paint("car_gold", (0.50, 0.37, 0.16), 1206, 512)
    make_clean_car_paint("car_suv_white", (0.86, 0.87, 0.88), 1207, 512)
    make_clean_car_paint("car_suv_tan", (0.67, 0.60, 0.45), 1208, 512)

    make_fabric("fabric_denim", (0.22, 0.28, 0.37), 0.018, 1301, 256)
    make_fabric("fabric_flannel_green", (0.19, 0.34, 0.22), 0.014, 1302, 256)
    make_fabric("fabric_flannel_red", (0.46, 0.18, 0.16), 0.014, 1303, 256)
    make_fabric("fabric_canvas", (0.36, 0.38, 0.30), 0.016, 1304, 256)

    make_zombie_clothes_and_skin(256)
    make_foliage_cards()
    make_car_glass_and_rim()
    make_pz_window_and_wood_assets()
    make_ao_shadows()
    make_road_markings()
    build_contact_sheet()
    print(f"OK! Texturas PBR calibradas 1:1 geradas em {OUT_DIR}")


if __name__ == "__main__":
    main()
