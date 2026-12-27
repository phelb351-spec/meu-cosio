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
    # Fundo de raiz/sombra escura verde-terra (dá o contraste nítido das fotos tg7l36/ic7sy0!)
    n_micro = fbm(sz, [(16, 0.35), (48, 0.40), (128, 0.25)], 11)
    albedo = np.zeros((sz, sz, 3), dtype=np.float32)
    albedo[..., 0] = 0.22 + 0.06 * n_micro
    albedo[..., 1] = 0.28 + 0.07 * n_micro
    albedo[..., 2] = 0.07 + 0.03 * n_micro
    height = 0.16 + 0.14 * n_micro

    # Paleta fiel amostrada direto de tg7l36.jpg e ic7sy0.jpg (oliva profundo, verde-musgo, palha dourada)
    palette = np.array([
        [0.27, 0.34, 0.09],  # oliva médio profundo
        [0.34, 0.40, 0.11],  # oliva quente
        [0.20, 0.28, 0.07],  # verde-musgo escuro
        [0.30, 0.36, 0.10],  # grama Kentucky padrão
        [0.42, 0.42, 0.14],  # ponta seca dourada
        [0.16, 0.23, 0.06],  # sombra profunda de raiz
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
    """Cascalho/Concreto arenoso quente da entrada da casa (EXATO como ic7sy0.jpg e tg7l36.jpg!):
    Bege-acinzentado finamente salpicado, SEM manchas gigantes que repetem!"""
    rng = np.random.default_rng(202)
    fine = fbm(sz, [(32, 0.35), (64, 0.35), (128, 0.30)], 21)
    grain = rng.normal(0.0, 0.042, (sz, sz)).astype(np.float32)
    speckle = rng.choice([-0.08, -0.04, 0.0, 0.0, 0.0, 0.04, 0.07], size=(sz, sz)).astype(np.float32)

    # Cor exata da entrada de cascalho/concreto da foto ic7sy0.jpg e tg7l36.jpg (bege-taupe quente!)
    base = np.array([0.64, 0.60, 0.53], dtype=np.float32)
    delta = (fine - 0.5) * 0.10 + grain + speckle
    albedo = np.clip(base[None, None, :] + delta[..., None], 0.36, 0.82)
    # Leve variação mineral entre pedrinhas (umas mais bege, outras mais cinza)
    albedo[..., 0] = np.clip(albedo[..., 0] + speckle * 0.18, 0.0, 1.0)
    albedo[..., 2] = np.clip(albedo[..., 2] - speckle * 0.12, 0.0, 1.0)

    height = np.clip(0.45 + fine * 0.25 + grain * 2.2 + speckle * 1.5, 0.0, 1.0)
    rough = np.clip(0.92 - height * 0.08, 0.82, 0.98)
    save_pbr_set("gravel", albedo, height, rough, normal_strength=2.2)


def make_asphalt(sz: int = 512) -> None:
    """Asfalto limpo e granulado de Kentucky (ZERO rabiscos repetitivos!!):
    Apenas agregado mineral fino perfeitamente contínuo — a variação macro fica no shader!"""
    rng = np.random.default_rng(303)
    fine = fbm(sz, [(24, 0.35), (64, 0.35), (128, 0.30)], 31)
    agg = rng.normal(0.0, 0.036, (sz, sz)).astype(np.float32)
    pebbles = rng.choice([-0.06, 0.0, 0.0, 0.0, 0.05], size=(sz, sz)).astype(np.float32)

    # Cinza médio-escuro fosco fiel ao asfalto de ksjf5s e ruas do PZ
    val = np.clip(0.32 + (fine - 0.5) * 0.08 + agg + pebbles, 0.18, 0.48)
    albedo = np.stack([val * 0.99, val * 1.00, val * 1.03], axis=-1)
    height = np.clip(0.45 + fine * 0.22 + agg * 2.5 + pebbles * 1.4, 0.0, 1.0)
    rough = np.clip(0.91 - fine * 0.08, 0.78, 0.98)
    save_pbr_set("asphalt", albedo, height, rough, normal_strength=2.0)


def make_farm_dirt(sz: int = 512) -> None:
    """Terra batida rica sem blobs repetitivos — micro-grãos e pedrinhas sutis."""
    rng = np.random.default_rng(404)
    n = fbm(sz, [(16, 0.35), (48, 0.35), (128, 0.30)], 41)
    grain = rng.normal(0.0, 0.038, (sz, sz)).astype(np.float32)
    base = np.array([0.40, 0.31, 0.22], dtype=np.float32)
    albedo = np.clip(base[None, None, :] + ((n - 0.5) * 0.14 + grain)[..., None], 0.18, 0.58)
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
    """Calçada de concreto claro com juntas limpas e micro-grão (Foto tg7l36 e ksjf5s!)."""
    rng = np.random.default_rng(606)
    n = fbm(sz, [(16, 0.4), (48, 0.35), (128, 0.25)], 61)
    grain = rng.normal(0.0, 0.024, (sz, sz)).astype(np.float32)
    base = np.array([0.62, 0.60, 0.56], dtype=np.float32)
    albedo = np.clip(base[None, None, :] + ((n - 0.5) * 0.09 + grain)[..., None], 0.42, 0.76)
    height = np.clip(0.68 + (n - 0.5) * 0.10 + grain * 1.5, 0.0, 1.0)

    for pos in [0, sz // 2]:
        albedo[pos:pos + 5, :, :] *= 0.62
        albedo[:, pos:pos + 5, :] *= 0.62
        height[pos:pos + 5, :] = 0.20
        height[:, pos:pos + 5] = 0.20
    rough = np.clip(0.88 - n * 0.06, 0.78, 0.95)
    save_pbr_set("sidewalk", albedo, height, rough, normal_strength=2.2)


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


def make_clean_car_paint(name: str, base_rgb: tuple[float, float, float], seed: int, sz: int = 256) -> None:
    """Pintura automotiva LIMPA estilo Project Zomboid (tg7l36.jpg!):
    Cor lisa acetinada com micro-sujeira sutil e leve desgaste nas bordas — ZERO linhas de grade no teto!"""
    rng = np.random.default_rng(seed)
    n = fbm(sz, [(8, 0.55), (24, 0.30), (64, 0.15)], seed)
    micro = rng.normal(0.0, 0.009, (sz, sz)).astype(np.float32)
    base = np.array(base_rgb, dtype=np.float32)
    # Leve variação natural de desgaste de pintura automotiva dos anos 80/90
    albedo = np.clip(base[None, None, :] * (0.94 + 0.11 * n[..., None]) + micro[..., None], 0.04, 0.96)
    # Leve poeira de estrada na borda inferior (y > 0.75)
    y = np.linspace(0, 1, sz, dtype=np.float32)[:, None]
    dust = np.clip((y - 0.72) / 0.28, 0.0, 1.0) * (0.20 + 0.22 * n)
    dust_col = np.array([0.42, 0.39, 0.34], dtype=np.float32)
    albedo = albedo * (1.0 - dust[..., None]) + dust_col[None, None, :] * dust[..., None]
    height = np.clip(0.50 + (n - 0.5) * 0.08 + micro * 1.2, 0.0, 1.0)
    rough = np.clip(0.40 + dust * 0.45 + n * 0.10, 0.32, 0.88)
    save_pbr_set(name, np.clip(albedo, 0.0, 1.0), height, rough, normal_strength=0.6)


def make_fabric(name: str, base_rgb: tuple[float, float, float], weave_amp: float, seed: int, sz: int = 256) -> None:
    """Tecido realista fosco com trama sutil e dobras leves (estilo ic7sy0.jpg — ZERO xadrez berrante!)."""
    rng = np.random.default_rng(seed)
    y = np.arange(sz)[:, None]
    x = np.arange(sz)[None, :]
    weave = (((x + y) % 2) * 2 - 1).astype(np.float32) * weave_amp
    folds = fbm(sz, [(6, 0.55), (16, 0.30), (48, 0.15)], seed)
    noise = rng.normal(0.0, 0.012, (sz, sz)).astype(np.float32)
    base = np.array(base_rgb, dtype=np.float32)
    # Leve escurecimento nas extremidades superior/inferior (AO de costura)
    yv = np.linspace(0, 1, sz, dtype=np.float32)[:, None]
    ao = 0.88 + 0.14 * np.sin(yv * np.pi)
    albedo = np.clip(base[None, None, :] * ao[..., None] * (0.86 + 0.24 * folds[..., None]) + (weave + noise)[..., None], 0.04, 0.92)
    height = np.clip(0.50 + (folds - 0.5) * 0.30 + weave * 2.0, 0.0, 1.0)
    rough = np.clip(0.92 - folds * 0.06, 0.82, 0.98)
    save_pbr_set(name, albedo, height, rough, normal_strength=1.1)


def make_zombie_clothes_and_skin(sz: int = 256) -> None:
    """Roupas e pele de zumbis fiéis a ksjf5s.jpg (cores dessaturadas e sujas, SEM listras de zebra, SEM verde neon!)."""
    # Pele de zumbi: bege-acinzentada pálida e sóbria (NÃO branca estourada nem verde neon!)
    n_skin = fbm(sz, [(8, 0.5), (24, 0.35), (64, 0.15)], 1401)
    skin_base = np.array([0.46, 0.47, 0.41], dtype=np.float32)
    bruise = np.array([0.33, 0.32, 0.30], dtype=np.float32)
    bmask = np.clip((n_skin - 0.52) * 2.0, 0.0, 0.55)
    skin = skin_base * (1.0 - bmask[..., None]) + bruise * bmask[..., None]
    save_pbr_set("zombie_skin", np.clip(skin, 0.0, 1.0), 0.45 + n_skin * 0.20, np.full((sz, sz), 0.86, dtype=np.float32), normal_strength=0.9)

    # 4 camisas/jaquetas dessaturadas realistas de civis de Kentucky com sujeira e sangue localizado
    cloth_palettes = [
        (0.46, 0.47, 0.45),  # camisa cinza-claro encardida
        (0.32, 0.37, 0.31),  # camisa oliva-militar desbotada
        (0.42, 0.26, 0.25),  # suéter vinho/marrom escuro
        (0.28, 0.33, 0.42),  # camisa azul-marinho desbotada
    ]
    y = np.linspace(0, 1, sz, dtype=np.float32)[:, None]
    x = np.linspace(0, 1, sz, dtype=np.float32)[None, :]
    for idx, col in enumerate(cloth_palettes):
        n = fbm(sz, [(6, 0.5), (18, 0.35), (48, 0.15)], 1420 + idx * 31)
        albedo = np.array(col, dtype=np.float32)[None, None, :] * (0.82 + 0.30 * n[..., None])
        # Sujeira na barra + manchas orgânicas irregulares de sangue seco (nada de bolinha!)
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
    """Cartões de folhagem nítidos com alpha-cutout: tufos de grama, flores, folhas de árvore e pinheiro."""
    # 1. Tufo de grama (para MultiMesh perto de cercas e árvores)
    sz = 128
    img = Image.new("RGBA", (sz, sz), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    rng = np.random.default_rng(1501)
    for _ in range(38):
        bx = int(rng.integers(14, sz - 14))
        bh = int(rng.integers(32, 92))
        lean = int(rng.integers(-16, 17))
        col = (
            int(rng.integers(68, 108)),
            int(rng.integers(84, 126)),
            int(rng.integers(24, 42)),
            255,
        )
        draw.polygon([(bx - 2, sz - 1), (bx + 2, sz - 1), (bx + lean, sz - bh)], fill=col)
    img.save(OUT_DIR / "grass_tuft.png", optimize=True)

    # 2. Arbusto florido (ic7sy0.jpg: folhagem densa com florzinhas roxas/brancas/rosas)
    img_f = Image.new("RGBA", (sz, sz), (0, 0, 0, 0))
    df = ImageDraw.Draw(img_f)
    for _ in range(52):
        cx = int(rng.integers(20, sz - 20))
        cy = int(rng.integers(26, sz - 16))
        r = int(rng.integers(7, 14))
        df.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(int(rng.integers(58, 92)), int(rng.integers(86, 118)), int(rng.integers(34, 52)), 255))
    for _ in range(34):
        cx = int(rng.integers(24, sz - 24))
        cy = int(rng.integers(22, sz - 28))
        r = int(rng.integers(2, 5))
        df.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(235, 228, 240, 255))
    img_f.save(OUT_DIR / "weed_flowers.png", optimize=True)

    # 3. Copa folhosa verde & outono (densa e natural)
    for fname, base_cols in [
        ("tree_leaves_green.png", [(56, 84, 34), (72, 102, 42), (44, 68, 28), (88, 114, 48)]),
        ("tree_leaves_autumn.png", [(148, 86, 32), (176, 118, 38), (124, 62, 26), (112, 96, 36)]),
        ("pine_needles.png", [(32, 54, 28), (42, 68, 34), (24, 42, 22), (52, 78, 38)]),
    ]:
        im = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        for _ in range(210):
            ang = rng.uniform(0, np.pi * 2)
            rad = np.sqrt(rng.uniform(0, 1)) * 96.0
            cx = int(128 + np.cos(ang) * rad)
            cy = int(128 + np.sin(ang) * rad)
            rx = int(rng.integers(9, 18))
            ry = int(rng.integers(7, 15))
            c = base_cols[int(rng.integers(0, len(base_cols)))]
            d.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], fill=(c[0], c[1], c[2], 255))
        im.save(OUT_DIR / fname, optimize=True)


def build_contact_sheet() -> None:
    """Cria folha de contato com preview 2x2 de cada textura para auditar visualmente o tiling!"""
    names = [
        "grass", "gravel", "asphalt", "farm_dirt",
        "tilled_soil", "sidewalk", "siding_white", "roof_shingles",
        "brick_red", "wood_floor", "wood_wall", "car_red",
        "car_blue", "fabric_denim", "fabric_flannel_green", "zombie_cloth_0",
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
        # Preview 2x2 tileado para detectar QUALQUER emenda ou repetição feia na hora!
        half = cell // 2
        small = tex.resize((half, half), Image.Resampling.LANCZOS)
        for ty in range(2):
            for tx in range(2):
                sheet.paste(small, (x0 + tx * half, y0 + ty * half))
        draw.text((x0 + 4, y0 + cell + 5), name, fill=(235, 238, 240))

    sheet.save(CONTACT_SHEET, optimize=True)
    print(f"Contact sheet saved: {CONTACT_SHEET}")


def main() -> None:
    make_grass(512)
    make_gravel_driveway(512)
    make_asphalt(512)
    make_farm_dirt(512)
    make_tilled_soil(512)
    make_sidewalk(512)
    make_siding_white(512)
    make_roof_shingles(512)
    make_brick_red(512)
    make_wood_planks("wood_floor", (0.56, 0.43, 0.28), 10, True, 1001, 512)
    make_wood_planks("wood_wall", (0.44, 0.33, 0.22), 12, False, 1002, 512)
    make_metal_roof(256)
    make_hay(256)

    # Pinturas automotivas LIMPAS (calibradas em tg7l36 & 1v66w0 — zero linhas de grade!)
    make_clean_car_paint("car_red", (0.76, 0.23, 0.19), 1201, 256)
    make_clean_car_paint("car_blue", (0.24, 0.36, 0.50), 1202, 256)
    make_clean_car_paint("car_police", (0.86, 0.87, 0.85), 1203, 256)
    make_clean_car_paint("car_van", (0.84, 0.85, 0.82), 1204, 256)

    # Tecidos realistas e sóbrios (calibrados em ic7sy0.jpg & tg7l36.jpg!)
    make_fabric("fabric_denim", (0.22, 0.28, 0.37), 0.018, 1301, 256)
    make_fabric("fabric_flannel_green", (0.19, 0.34, 0.22), 0.014, 1302, 256)
    make_fabric("fabric_flannel_red", (0.46, 0.18, 0.16), 0.014, 1303, 256)
    make_fabric("fabric_canvas", (0.36, 0.38, 0.30), 0.016, 1304, 256)

    make_zombie_clothes_and_skin(256)
    make_foliage_cards()
    build_contact_sheet()
    print(f"OK! Texturas PBR geradas em {OUT_DIR}")


if __name__ == "__main__":
    main()
