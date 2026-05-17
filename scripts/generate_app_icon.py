#!/usr/bin/env python3

from __future__ import annotations

import shutil
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter
from PIL import IcnsImagePlugin  # noqa: F401


try:
    RESAMPLE_LANCZOS = Image.Resampling.LANCZOS
except AttributeError:  # Pillow < 9.1
    RESAMPLE_LANCZOS = Image.LANCZOS

try:
    RESAMPLE_BICUBIC = Image.Resampling.BICUBIC
except AttributeError:  # Pillow < 9.1
    RESAMPLE_BICUBIC = Image.BICUBIC


ROOT = Path(__file__).resolve().parent.parent
ICONS_DIR = ROOT / "assets" / "icons"
MASTER_ICON_PATH = ICONS_DIR / "AppIcon-1024.png"
ICONSET_DIR = ICONS_DIR / "AppIcon.iconset"
ICNS_PATH = ICONS_DIR / "AppIcon.icns"

ICONSET_SIZES = {
    "icon_16x16.png": 16,
    "icon_16x16@2x.png": 32,
    "icon_32x32.png": 32,
    "icon_32x32@2x.png": 64,
    "icon_128x128.png": 128,
    "icon_128x128@2x.png": 256,
    "icon_256x256.png": 256,
    "icon_256x256@2x.png": 512,
    "icon_512x512.png": 512,
    "icon_512x512@2x.png": 1024,
}


def mix(c1: tuple[int, int, int], c2: tuple[int, int, int], t: float) -> tuple[int, int, int]:
    t = max(0.0, min(1.0, t))
    return tuple(int(round(a + (b - a) * t)) for a, b in zip(c1, c2))


def with_alpha(color: tuple[int, int, int], alpha: int) -> tuple[int, int, int, int]:
    return color + (alpha,)


def build_vertical_gradient(size: int, top: tuple[int, int, int], bottom: tuple[int, int, int]) -> Image.Image:
    image = Image.new("RGBA", (size, size))
    draw = ImageDraw.Draw(image)
    for y in range(size):
        color = mix(top, bottom, y / (size - 1))
        draw.line((0, y, size, y), fill=color + (255,))
    return image


def rounded_rect_mask(size: int, inset: int, radius: int) -> Image.Image:
    mask = Image.new("L", (size, size), 0)
    draw = ImageDraw.Draw(mask)
    draw.rounded_rectangle((inset, inset, size - inset, size - inset), radius=radius, fill=255)
    return mask


def add_soft_blob(
    image: Image.Image,
    bbox: tuple[int, int, int, int],
    color: tuple[int, int, int],
    alpha: int,
    blur_radius: int,
) -> None:
    blob = Image.new("RGBA", image.size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(blob)
    draw.ellipse(bbox, fill=with_alpha(color, alpha))
    blob = blob.filter(ImageFilter.GaussianBlur(blur_radius))
    image.alpha_composite(blob)


def shifted_mask(mask: Image.Image, dx: int, dy: int) -> Image.Image:
    shifted = Image.new("L", mask.size, 0)
    shifted.paste(mask, (dx, dy))
    return shifted


def cubic_bezier(
    p0: tuple[float, float],
    p1: tuple[float, float],
    p2: tuple[float, float],
    p3: tuple[float, float],
    steps: int = 32,
) -> list[tuple[float, float]]:
    points: list[tuple[float, float]] = []
    for i in range(steps + 1):
        t = i / steps
        mt = 1 - t
        x = mt**3 * p0[0] + 3 * mt**2 * t * p1[0] + 3 * mt * t**2 * p2[0] + t**3 * p3[0]
        y = mt**3 * p0[1] + 3 * mt**2 * t * p1[1] + 3 * mt * t**2 * p2[1] + t**3 * p3[1]
        points.append((x, y))
    return points


def quadratic_bezier(
    p0: tuple[float, float],
    p1: tuple[float, float],
    p2: tuple[float, float],
    steps: int = 32,
) -> list[tuple[float, float]]:
    points: list[tuple[float, float]] = []
    for i in range(steps + 1):
        t = i / steps
        mt = 1 - t
        x = mt * mt * p0[0] + 2 * mt * t * p1[0] + t * t * p2[0]
        y = mt * mt * p0[1] + 2 * mt * t * p1[1] + t * t * p2[1]
        points.append((x, y))
    return points


def make_bell_body_points(size: int) -> list[tuple[int, int]]:
    cx = size * 0.51
    shoulder_left = (cx - size * 0.11, size * 0.30)
    shoulder_right = (cx + size * 0.11, size * 0.30)
    lower_left = (cx - size * 0.25, size * 0.69)
    lower_right = (cx + size * 0.25, size * 0.69)
    bottom_center = (cx, size * 0.77)

    left_curve = cubic_bezier(
        shoulder_left,
        (cx - size * 0.22, size * 0.33),
        (cx - size * 0.31, size * 0.55),
        lower_left,
        steps=40,
    )
    bottom_curve = quadratic_bezier(lower_left, bottom_center, lower_right, steps=32)
    right_curve = cubic_bezier(
        lower_right,
        (cx + size * 0.31, size * 0.55),
        (cx + size * 0.22, size * 0.33),
        shoulder_right,
        steps=40,
    )
    points = left_curve + bottom_curve[1:] + right_curve[1:]
    return [(int(x), int(y)) for x, y in points]


def make_bell_masks(size: int) -> tuple[Image.Image, Image.Image, Image.Image]:
    body_mask = Image.new("L", (size, size), 0)
    body_draw = ImageDraw.Draw(body_mask)
    body_draw.polygon(make_bell_body_points(size), fill=255)

    cap_mask = Image.new("L", (size, size), 0)
    cap_draw = ImageDraw.Draw(cap_mask)
    cap_draw.rounded_rectangle(
        (size * 0.38, size * 0.25, size * 0.64, size * 0.35),
        radius=int(size * 0.045),
        fill=255,
    )

    handle_mask = Image.new("L", (size, size), 0)
    handle_draw = ImageDraw.Draw(handle_mask)
    outer = (
        int(size * 0.405),
        int(size * 0.14),
        int(size * 0.615),
        int(size * 0.275),
    )
    inner = (
        int(size * 0.455),
        int(size * 0.175),
        int(size * 0.565),
        int(size * 0.265),
    )
    handle_draw.rounded_rectangle(outer, radius=int(size * 0.055), fill=255)
    handle_draw.rounded_rectangle(inner, radius=int(size * 0.028), fill=0)
    handle_draw.rounded_rectangle(
        (size * 0.47, size * 0.245, size * 0.55, size * 0.32),
        radius=int(size * 0.018),
        fill=255,
    )

    return body_mask, cap_mask, handle_mask


def make_bell_fill(size: int, mask: Image.Image) -> Image.Image:
    base = build_vertical_gradient(size, (255, 222, 94), (235, 154, 52))
    add_soft_blob(base, (90, 120, 540, 650), (255, 245, 190), 150, 40)
    add_soft_blob(base, (420, 300, 900, 980), (214, 116, 28), 90, 60)
    base.putalpha(mask)
    return base


def draw_sparkle(draw: ImageDraw.ImageDraw, center: tuple[int, int], size: int, color: tuple[int, int, int, int]) -> None:
    cx, cy = center
    inner = size * 0.35
    points = [
        (cx, cy - size),
        (cx + inner, cy - inner),
        (cx + size, cy),
        (cx + inner, cy + inner),
        (cx, cy + size),
        (cx - inner, cy + inner),
        (cx - size, cy),
        (cx - inner, cy - inner),
    ]
    draw.polygon(points, fill=color)


def draw_shoe(
    base: Image.Image,
    center: tuple[int, int],
    angle: float,
    scale: float,
    body_color: tuple[int, int, int],
    sole_color: tuple[int, int, int],
) -> None:
    width = int(126 * scale)
    height = int(70 * scale)
    tile = Image.new("RGBA", (width * 2, height * 2), (0, 0, 0, 0))
    draw = ImageDraw.Draw(tile)
    bbox = (width // 2, height // 2, width + width // 2, height + height // 2)
    draw.ellipse(bbox, fill=body_color + (255,))
    draw.rounded_rectangle(
        (bbox[0] + 8, bbox[1] + int(height * 0.48), bbox[2] - 8, bbox[3] - 6),
        radius=int(height * 0.16),
        fill=sole_color + (255,),
    )
    draw.ellipse(
        (bbox[0] + 20, bbox[1] + 12, bbox[0] + 52, bbox[1] + 26),
        fill=(255, 255, 255, 120),
    )
    rotated = tile.rotate(angle, resample=RESAMPLE_BICUBIC, expand=True)
    x = int(center[0] - rotated.width / 2)
    y = int(center[1] - rotated.height / 2)
    base.alpha_composite(rotated, (x, y))


def render_icon(size: int = 1024) -> Image.Image:
    image = Image.new("RGBA", (size, size), (0, 0, 0, 0))

    card_mask = rounded_rect_mask(size, inset=int(size * 0.035), radius=int(size * 0.23))
    card_shadow_mask = shifted_mask(card_mask, int(size * 0.012), int(size * 0.024)).filter(
        ImageFilter.GaussianBlur(int(size * 0.02))
    )
    card_shadow = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    card_shadow.putalpha(card_shadow_mask.point(lambda a: int(a * 0.20)))
    shadow_tint = Image.new("RGBA", (size, size), (24, 66, 73, 0))
    shadow_tint.putalpha(card_shadow.getchannel("A"))
    image.alpha_composite(shadow_tint)

    background = build_vertical_gradient(size, (84, 213, 204), (255, 241, 210))
    add_soft_blob(background, (-120, -60, 520, 500), (210, 255, 246), 150, 48)
    add_soft_blob(background, (500, 80, 1080, 620), (73, 183, 170), 120, 56)
    add_soft_blob(background, (260, 600, 980, 1130), (255, 210, 150), 85, 72)
    background.putalpha(card_mask)
    image.alpha_composite(background)

    rim = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    rim_draw = ImageDraw.Draw(rim)
    rim_draw.rounded_rectangle(
        (size * 0.035, size * 0.035, size * 0.965, size * 0.965),
        radius=int(size * 0.23),
        outline=(255, 255, 255, 90),
        width=max(2, int(size * 0.006)),
    )
    image.alpha_composite(rim)

    floor_shadow = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    add_soft_blob(
        floor_shadow,
        (int(size * 0.27), int(size * 0.72), int(size * 0.76), int(size * 0.88)),
        (42, 108, 102),
        86,
        34,
    )
    image.alpha_composite(floor_shadow)

    limbs_back = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    limbs_draw = ImageDraw.Draw(limbs_back)
    limb_color = (135, 86, 44, 255)
    limbs_draw.line(
        [(size * 0.46, size * 0.63), (size * 0.38, size * 0.75), (size * 0.32, size * 0.81)],
        fill=limb_color,
        width=int(size * 0.03),
    )
    limbs_draw.line(
        [(size * 0.54, size * 0.63), (size * 0.62, size * 0.68), (size * 0.71, size * 0.66)],
        fill=limb_color,
        width=int(size * 0.03),
    )
    image.alpha_composite(limbs_back)

    body_mask, cap_mask, handle_mask = make_bell_masks(size)
    combined_mask = ImageChops.lighter(ImageChops.lighter(body_mask, cap_mask), handle_mask)
    bell_shadow_mask = shifted_mask(combined_mask, int(size * 0.022), int(size * 0.03)).filter(
        ImageFilter.GaussianBlur(int(size * 0.03))
    )
    bell_shadow = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    bell_shadow.putalpha(bell_shadow_mask.point(lambda a: int(a * 0.34)))
    bell_shadow_tint = Image.new("RGBA", (size, size), (122, 68, 24, 0))
    bell_shadow_tint.putalpha(bell_shadow.getchannel("A"))
    image.alpha_composite(bell_shadow_tint)

    image.alpha_composite(make_bell_fill(size, body_mask))
    image.alpha_composite(make_bell_fill(size, cap_mask))
    image.alpha_composite(make_bell_fill(size, handle_mask))

    details = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    draw = ImageDraw.Draw(details)
    outline_color = (181, 99, 28, 255)
    draw.polygon(make_bell_body_points(size), outline=outline_color, width=int(size * 0.012))
    draw.rounded_rectangle(
        (size * 0.38, size * 0.25, size * 0.64, size * 0.35),
        radius=int(size * 0.045),
        outline=outline_color,
        width=int(size * 0.012),
    )
    draw.rounded_rectangle(
        (size * 0.405, size * 0.14, size * 0.615, size * 0.275),
        radius=int(size * 0.055),
        outline=outline_color,
        width=int(size * 0.012),
    )

    draw.ellipse(
        (size * 0.33, size * 0.61, size * 0.70, size * 0.77),
        fill=(255, 207, 108, 255),
        outline=outline_color,
        width=int(size * 0.01),
    )
    draw.ellipse(
        (size * 0.365, size * 0.645, size * 0.665, size * 0.76),
        fill=(102, 68, 40, 245),
    )
    draw.ellipse(
        (size * 0.485, size * 0.69, size * 0.545, size * 0.75),
        fill=(234, 174, 80, 255),
        outline=(181, 99, 28, 255),
        width=int(size * 0.006),
    )
    draw.ellipse(
        (size * 0.41, size * 0.385, size * 0.485, size * 0.49),
        fill=(255, 255, 255, 255),
    )
    draw.ellipse(
        (size * 0.53, size * 0.385, size * 0.605, size * 0.49),
        fill=(255, 255, 255, 255),
    )
    draw.ellipse(
        (size * 0.438, size * 0.425, size * 0.475, size * 0.475),
        fill=(87, 58, 35, 255),
    )
    draw.ellipse(
        (size * 0.558, size * 0.425, size * 0.595, size * 0.475),
        fill=(87, 58, 35, 255),
    )
    draw.ellipse(
        (size * 0.446, size * 0.433, size * 0.457, size * 0.446),
        fill=(255, 255, 255, 230),
    )
    draw.ellipse(
        (size * 0.566, size * 0.433, size * 0.577, size * 0.446),
        fill=(255, 255, 255, 230),
    )
    draw.ellipse(
        (size * 0.365, size * 0.49, size * 0.425, size * 0.54),
        fill=(255, 151, 140, 105),
    )
    draw.ellipse(
        (size * 0.59, size * 0.49, size * 0.65, size * 0.54),
        fill=(255, 151, 140, 105),
    )
    draw.arc(
        (size * 0.44, size * 0.46, size * 0.57, size * 0.56),
        start=18,
        end=162,
        fill=(125, 73, 43, 255),
        width=int(size * 0.012),
    )
    image.alpha_composite(details)

    limbs_front = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    arms_draw = ImageDraw.Draw(limbs_front)
    arms_draw.line(
        [(size * 0.37, size * 0.43), (size * 0.28, size * 0.47)],
        fill=limb_color,
        width=int(size * 0.03),
    )
    arms_draw.line(
        [(size * 0.66, size * 0.43), (size * 0.75, size * 0.36)],
        fill=limb_color,
        width=int(size * 0.03),
    )
    arms_draw.ellipse(
        (size * 0.247, size * 0.448, size * 0.303, size * 0.503),
        fill=limb_color,
    )
    arms_draw.ellipse(
        (size * 0.728, size * 0.334, size * 0.782, size * 0.388),
        fill=limb_color,
    )
    image.alpha_composite(limbs_front)

    draw_shoe(
        image,
        center=(int(size * 0.30), int(size * 0.82)),
        angle=-10,
        scale=size / 1024,
        body_color=(103, 68, 43),
        sole_color=(247, 235, 217),
    )
    draw_shoe(
        image,
        center=(int(size * 0.73), int(size * 0.66)),
        angle=18,
        scale=size / 1024,
        body_color=(103, 68, 43),
        sole_color=(247, 235, 217),
    )

    accents = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    accents_draw = ImageDraw.Draw(accents)
    draw_sparkle(accents_draw, (int(size * 0.74), int(size * 0.19)), int(size * 0.024), (255, 252, 242, 220))
    draw_sparkle(accents_draw, (int(size * 0.80), int(size * 0.27)), int(size * 0.014), (255, 252, 242, 195))
    accents_draw.arc(
        (size * 0.76, size * 0.54, size * 0.90, size * 0.72),
        start=195,
        end=325,
        fill=(255, 250, 239, 185),
        width=int(size * 0.01),
    )
    accents_draw.arc(
        (size * 0.79, size * 0.57, size * 0.95, size * 0.76),
        start=195,
        end=320,
        fill=(255, 250, 239, 140),
        width=int(size * 0.008),
    )
    accents = accents.filter(ImageFilter.GaussianBlur(int(size * 0.0015)))
    image.alpha_composite(accents)

    return image


def export_iconset(master: Image.Image) -> None:
    if ICONSET_DIR.exists():
        shutil.rmtree(ICONSET_DIR)
    ICONSET_DIR.mkdir(parents=True, exist_ok=True)

    for filename, pixel_size in ICONSET_SIZES.items():
        output = master.resize((pixel_size, pixel_size), RESAMPLE_LANCZOS)
        output.save(ICONSET_DIR / filename)

    icns_sizes = [32, 64, 128, 256, 512, 1024]
    append_images = [master.resize((size, size), RESAMPLE_LANCZOS) for size in icns_sizes[:-1]]
    master.save(ICNS_PATH, format="ICNS", append_images=append_images)


def main() -> None:
    ICONS_DIR.mkdir(parents=True, exist_ok=True)
    master = render_icon(1024)
    master.save(MASTER_ICON_PATH)
    export_iconset(master)
    print(f"Generated {MASTER_ICON_PATH}")
    print(f"Generated {ICONSET_DIR}")
    print(f"Generated {ICNS_PATH}")


if __name__ == "__main__":
    main()
