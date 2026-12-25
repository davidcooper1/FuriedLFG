"""Draws the addon's icon, a burning green eyeball, and writes every size of it.

    python3 tools/icon/make_icon.py [OUTDIR]

Needs numpy and Pillow. Writes Media/Icon.tga (for the game) in the addon folder. With
OUTDIR, also writes PNGs there: with a dark background (for CurseForge) and transparent.
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image

SIZE = 1024                  # drawn at this size, then scaled down
CENTER = (0.0, -0.25)        # of the eyeball; x and y run from -1 to 1, y up
RADIUS = 0.61
LIGHT = np.array([-0.45, 0.62, 0.64])

# Colour of the fire by heat, from the edge to the core.
FIRE = [
    (0.00, (2, 30, 12)), (0.18, (5, 84, 24)), (0.38, (22, 158, 30)),
    (0.60, (92, 226, 36)), (0.80, (190, 255, 84)), (1.00, (246, 255, 200)),
]

# Tongues of fire: angle on the eyeball in degrees (90 is up), length, width, sideways bend.
BACK = [
    (92, 0.53, 0.24, 0.07), (112, 0.52, 0.17, -0.10), (70, 0.50, 0.17, 0.11),
    (101, 0.42, 0.12, -0.12), (80, 0.44, 0.12, 0.13), (130, 0.60, 0.18, 0.08),
    (52, 0.64, 0.18, -0.08), (142, 0.46, 0.12, -0.10), (40, 0.42, 0.12, 0.10),
    (152, 0.58, 0.16, -0.07), (28, 0.54, 0.16, 0.07), (172, 0.50, 0.14, 0.07),
    (8, 0.54, 0.14, -0.07), (190, 0.44, 0.13, -0.05), (-10, 0.42, 0.13, 0.05),
    (208, 0.38, 0.12, 0.04), (-28, 0.40, 0.12, -0.04), (228, 0.32, 0.11, -0.03),
    (-48, 0.32, 0.11, 0.03), (250, 0.24, 0.10, 0.02), (-70, 0.24, 0.10, -0.02),
    (270, 0.20, 0.10, 0.02),
]
# These start under the eyeball and lick over its front.
FRONT = [
    (270, 0.17, 0.10, 0.03), (258, 0.22, 0.09, -0.03), (283, 0.24, 0.09, 0.03),
    (244, 0.23, 0.10, 0.03), (297, 0.21, 0.10, -0.03), (231, 0.33, 0.10, -0.03),
    (311, 0.35, 0.10, 0.03), (218, 0.30, 0.09, 0.03), (325, 0.29, 0.09, -0.03),
    (204, 0.36, 0.08, -0.03), (338, 0.33, 0.08, 0.03),
]


def smoothstep(low, high, value):
    t = np.clip((value - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)


def mix(a, b, amount):
    return a + (b - a) * amount[..., None]


def noise(rng, cells_x, cells_y):
    """Smooth noise from -1 to 1, with about this many bumps across and down."""
    grid = rng.uniform(-1, 1, (cells_y + 1, cells_x + 1)).astype(np.float32)
    return np.asarray(Image.fromarray(grid).resize((SIZE, SIZE), Image.BICUBIC))


def blur(image, factor):
    """A wide blur: scale down, then smoothly up again."""
    small = Image.fromarray(image.astype(np.float32)).resize((SIZE // factor,) * 2, Image.BOX)
    return np.asarray(small.resize((SIZE, SIZE), Image.BICUBIC))


def tongues(x, y, shapes, start):
    """Heat of overlapping flames that leave the eyeball and bend upwards."""
    full = x.shape
    x, y = x[::2, ::2], y[::2, ::2]      # the heat is smooth, so half size is enough
    steps = np.linspace(0, 1, 17)
    cold = np.ones_like(x)
    for angle, length, width, bend in shapes:
        a = np.radians(angle)
        out = np.array([np.cos(a), np.sin(a)])
        along = length * steps
        px = CENTER[0] + out[0] * (RADIUS * start + 0.42 * along * (1 - 0.55 * steps))
        px = px + bend * np.sin(steps * np.pi * 1.5)
        py = CENTER[1] + out[1] * (RADIUS * start + 0.42 * along * (1 - 0.55 * steps))
        py = py + length * steps ** 1.25
        heat = np.zeros_like(x)
        for i in range(len(steps) - 1):
            # Distance to this piece of the flame's middle line, relative to its width there
            dx, dy = px[i + 1] - px[i], py[i + 1] - py[i]
            along = np.clip(((x - px[i]) * dx + (y - py[i]) * dy) / (dx * dx + dy * dy), 0, 1)
            t = steps[i] + along * (steps[i + 1] - steps[i])
            w = width * (1 - t) ** 0.9 * (0.75 + 0.6 * np.sin(np.pi * t) ** 2) + 0.003
            d = np.hypot(x - px[i] - along * dx, y - py[i] - along * dy) / w
            heat = np.maximum(heat, np.clip(1 - d, 0, 1) * (1 - 0.6 * t))
        cold *= 1 - heat
    heat = Image.fromarray((1 - cold).astype(np.float32))
    return np.asarray(heat.resize(full[::-1], Image.BICUBIC))


def fire_colour(heat):
    stops = [s for s, _ in FIRE]
    return np.stack([np.interp(heat, stops, [c[i] / 255 for _, c in FIRE]) for i in range(3)], -1)


def eyeball(x, y, rng):
    """Colour and coverage of the eyeball."""
    u, v = (x - CENTER[0]) / RADIUS, (y - CENTER[1]) / RADIUS
    r = np.hypot(u, v)
    z = np.sqrt(np.clip(1 - r * r, 0, 1))
    angle = np.arctan2(v, u)

    # White of the eye, tinted green, with veins that fade towards the iris
    white = np.full(x.shape + (3,), (0.66, 0.95, 0.46))
    wobble = noise(rng, 9, 9) * 0.16 + noise(rng, 26, 26) * 0.06
    veins = np.zeros_like(x)
    for i in range(17):
        a = i * 2 * np.pi / 17 + rng.uniform(-0.12, 0.12)
        off = np.abs(np.angle(np.exp(1j * (angle + wobble - a)))) * r
        veins = np.maximum(veins, 1 - smoothstep(0.004, 0.022 * r + 0.006, off))
    colour = mix(white, np.array((0.10, 0.42, 0.10)), veins * smoothstep(0.62, 0.95, r) * 0.8)

    # Iris: bright round the pupil, dark at the rim, with fibres
    iris_r, pupil_r = 0.63, 0.27
    k = np.clip((r - pupil_r) / (iris_r - pupil_r), 0, 1)
    fibre = sum(np.sin(angle * n + p + wobble * 9) for n, p in ((23, 0.4), (41, 2.1), (67, 4.0))) / 3
    iris = fire_colour(np.clip(0.93 - 0.72 * k ** 0.9 + fibre * 0.13 * np.sin(np.pi * k), 0, 1))
    colour = mix(colour, iris, 1 - smoothstep(iris_r - 0.012, iris_r + 0.012, r))
    ring = np.exp(-((r - iris_r) / 0.045) ** 2)
    colour = mix(colour, np.array((0.01, 0.13, 0.04)), ring * 0.9)
    colour = mix(colour, np.array((0.0, 0.035, 0.015)), 1 - smoothstep(pupil_r - 0.015, pupil_r + 0.02, r))

    # Light from the upper left, the fire's glow from behind, a dark edge
    light = LIGHT / np.linalg.norm(LIGHT)
    lit = np.clip(u * light[0] + v * light[1] + z * light[2], 0, 1)
    shade = (0.30 + 0.85 * lit)[..., None]
    colour = colour * shade ** np.array((1.5, 0.85, 1.4))      # shadows turn green
    under = smoothstep(0.55, 1.0, r) * smoothstep(0.1, -0.9, v)
    colour = mix(colour, np.array((0.35, 0.95, 0.18)), under * 0.6)
    colour = mix(colour, np.array((0.01, 0.12, 0.04)), smoothstep(0.80, 1.0, r) * smoothstep(-0.9, 0.2, v) * 0.7)
    rim = smoothstep(0.86, 0.97, r) * smoothstep(-0.2, 0.9, v)
    colour = mix(colour, np.array((0.70, 1.0, 0.30)), rim * 0.65)

    # Reflections
    shine = 1 - smoothstep(0.75, 1.0, np.hypot((u + 0.27) / 0.17, (v - 0.33) / 0.125))
    small = 1 - smoothstep(0.6, 1.0, np.hypot((u - 0.25) / 0.07, (v + 0.27) / 0.055))
    colour = mix(colour, np.array((0.97, 1.0, 0.92)), np.maximum(shine * 0.95, small * 0.5))

    edge = 2 / SIZE / RADIUS
    return np.clip(colour, 0, 1), 1 - smoothstep(1 - edge, 1 + edge, r)


def over(top, top_alpha, bottom, bottom_alpha):
    alpha = top_alpha + bottom_alpha * (1 - top_alpha)
    colour = top * top_alpha[..., None] + bottom * (bottom_alpha * (1 - top_alpha))[..., None]
    return colour / np.maximum(alpha, 1e-6)[..., None], alpha


def draw():
    """The eye without a background: colour and coverage."""
    rng = np.random.default_rng(7)
    axis = (np.arange(SIZE) + 0.5) / SIZE * 2 - 1
    x, y = np.meshgrid(axis, -axis)

    # Bend space so that the flames flicker, more towards their tips
    calm = 0.35 + 0.65 * smoothstep(-0.7, 0.5, y)
    fx = x + (noise(rng, 7, 5) * 0.06 + noise(rng, 15, 9) * 0.035 + noise(rng, 34, 18) * 0.012) * calm
    fy = y + noise(rng, 8, 6) * 0.05 * calm
    # Darker streaks inside the fire, stretched upwards
    streaks = noise(rng, 15, 5) * 0.6 + noise(rng, 32, 9) * 0.4

    back = tongues(fx, fy, BACK, 0.85)
    back = np.clip(back * (1.0 + 0.42 * streaks) * (1.02 - 0.22 * smoothstep(-0.1, 0.8, y)), 0, 1)
    # A band of fire under the eyeball joins the flames in front of it
    low = smoothstep(0.0, -0.5, y - CENTER[1])
    band = np.hypot(fx - CENTER[0], fy - CENTER[1]) / RADIUS - 1.04
    band = np.clip(1 - np.abs(band) / 0.13, 0, 1) * low * 0.75
    front = 1 - (1 - tongues(fx, fy, FRONT, 1.04)) * (1 - band)
    front = np.clip(front * (1.05 + 0.3 * streaks), 0, 1)

    colour, alpha = fire_colour(back), smoothstep(0.03, 0.12, back)
    ball, ball_alpha = eyeball(x, y, rng)
    colour, alpha = over(ball, ball_alpha, colour, alpha)
    colour, alpha = over(fire_colour(front), smoothstep(0.04, 0.4, front), colour, alpha)
    return colour, alpha


def with_glow(colour, alpha):
    """Adds a soft green light around the fire."""
    glow = np.clip(blur(alpha, 64) * 0.55, 0, 1)
    edge = np.linspace(-1, 1, SIZE)
    fade = 1 - smoothstep(0.8, 1.0, np.maximum(*np.abs(np.meshgrid(edge, edge))))
    return over(colour, alpha, np.full_like(colour, (0.10, 0.75, 0.15)), glow * fade)


def background():
    axis = np.linspace(-1, 1, SIZE)
    x, y = np.meshgrid(axis, -axis)
    near = 1 - smoothstep(0.0, 1.35, np.hypot(x, y + 0.1))
    return mix(np.full(x.shape + (3,), (0.012, 0.028, 0.024)), np.array((0.03, 0.20, 0.09)), near)


def to_image(colour, alpha):
    rgba = np.dstack([np.clip(colour, 0, 1), np.clip(alpha, 0, 1)])
    return Image.fromarray((rgba * 255 + 0.5).astype(np.uint8), "RGBA")


def main():
    colour, alpha = draw()
    clear = to_image(*with_glow(colour, alpha))

    media = Path(__file__).resolve().parents[2] / "Media"
    media.mkdir(exist_ok=True)
    clear.resize((128, 128), Image.LANCZOS).save(media / "Icon.tga")

    if len(sys.argv) > 1:
        out = Path(sys.argv[1])
        out.mkdir(parents=True, exist_ok=True)
        solid = Image.alpha_composite(to_image(background(), np.ones((SIZE, SIZE))), clear)
        solid.convert("RGB").resize((512, 512), Image.LANCZOS).save(out / "icon-512.png")
        clear.resize((512, 512), Image.LANCZOS).save(out / "icon-transparent-512.png")


if __name__ == "__main__":
    main()
