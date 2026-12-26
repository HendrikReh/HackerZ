"""Creates the surface that all dark metal in the game has: plates, seams, screws and scratches.

    Blender -b --factory-startup -P blender/create_textures.py

Writes three tiles that fit together without a seam. One tile covers one unit of a model.
"""
from pathlib import Path

import bpy
import numpy as np

OUT = Path(__file__).resolve().parent.parent / "Sources/HackerZ/Resources/Textures"
SIZE = 512
dice = np.random.default_rng(26)


def noise(cells):
    """Smooth random hills that repeat."""
    grid = dice.random((cells, cells))
    at = np.arange(SIZE) / SIZE * cells
    low = at.astype(int)
    part = at - low
    part = part * part * (3 - 2 * part)
    a, b = grid[low % cells], grid[(low + 1) % cells]
    rows = a + (b - a) * part[:, None]
    left, right = rows[:, low % cells], rows[:, (low + 1) % cells]
    return left + (right - left) * part[None, :]


def plates():
    """Height and tone of every plate."""
    height, tone = np.ones((SIZE, SIZE)), np.ones((SIZE, SIZE))
    unit = SIZE // 16
    taken = np.zeros((16, 16), bool)
    for row in range(16):
        for column in range(16):
            if taken[row, column]:
                continue
            wide, high = int(dice.choice([3, 4, 6, 8, 8])), int(dice.choice([2, 3, 4, 6, 8]))
            wide, high = min(wide, 16 - column), min(high, 16 - row)
            while taken[row, column:column + wide].any():
                wide -= 1
            taken[row:row + high, column:column + wide] = True
            box = (slice(row * unit, (row + high) * unit), slice(column * unit, (column + wide) * unit))
            tone[box] = dice.uniform(0.84, 1.0)
            level = dice.choice([0.8, 0.9, 1.0])
            piece = np.full((high * unit, wide * unit), level)
            for edge in range(3):
                piece[edge, :] = piece[-1 - edge, :] = np.minimum(piece[edge, :], 0.15 + edge * 0.25)
                piece[:, edge] = piece[:, -1 - edge] = np.minimum(piece[:, edge], 0.15 + edge * 0.25)
            if wide * high >= 12:
                for y in (9, high * unit - 10):
                    for x in (9, wide * unit - 10):
                        piece[y - 2:y + 3, x - 2:x + 3] = level - 0.35
            if wide >= 3 and 2 <= high <= 4 and dice.random() < 0.4:
                for slot in range(12, high * unit - 14, 9):
                    piece[slot:slot + 4, 18:wide * unit - 18] = level - 0.6
            height[box] = piece
    return height, tone


def save(name, red, green, blue, colour):
    image = bpy.data.images.new(name, SIZE, SIZE, alpha=False)
    image.colorspace_settings.name = "sRGB" if colour else "Non-Color"
    pixels = np.stack([red, green, blue, np.ones_like(red)], -1).astype(np.float32)
    image.pixels.foreach_set(pixels.ravel())
    image.filepath_raw = str(OUT / f"{name}.png")
    image.file_format = "PNG"
    image.save()
    print("MADE", image.filepath_raw)


OUT.mkdir(parents=True, exist_ok=True)
height, tone = plates()
dirt = 0.5 * noise(6) + 0.3 * noise(16) + 0.2 * noise(64)
shade = np.clip(tone * (0.7 + 0.3 * np.minimum(1, height)) * (0.78 + 0.4 * dirt), 0, 1)
save("metal", shade, shade, shade, True)
rough = np.clip(0.3 + 0.34 * dirt + 0.3 * (height < 0.6) + 0.12 * (1 - tone), 0, 1)
save("metal_rough", rough, rough, rough, False)
x = np.roll(height, -1, 1) - np.roll(height, 1, 1)
y = np.roll(height, -1, 0) - np.roll(height, 1, 0)
normal = np.stack([-x * 0.8, -y * 0.8, np.ones_like(x)], -1)
normal /= np.linalg.norm(normal, axis=-1, keepdims=True)
save("metal_normal", *(normal[..., i] * 0.5 + 0.5 for i in range(3)), False)
