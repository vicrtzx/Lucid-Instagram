# -*- coding: utf-8 -*-
import os
import sys
from PIL import Image, ImageDraw, ImageFilter


def _radial_lobe(size, cx, cy, radius, rgb, peak_alpha):
    """Build a smooth radial glow lobe without Pillow RGBA overwrite artifacts."""
    lobe = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    draw = ImageDraw.Draw(lobe)
    r = max(1, int(radius))
    # Draw solid core + soft outer halo, then Gaussian blur for true smooth falloff.
    draw.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(rgb[0], rgb[1], rgb[2], peak_alpha))
    return lobe.filter(ImageFilter.GaussianBlur(radius=max(1, int(radius * 0.62))))


def create_liquid_glass_insta_icon(output_path, size=1024):
    """
    Generate a full-bleed opaque 1024x1024 OLED Pure Black + Liquid Glass fallback app icon (iOS 15-17).
    No inner double-squircle border: iOS applies its own outer squircle mask and iOS 26 adds its own
    Liquid Glass rim (and uses the compiled Assets.car .iconstack primary icon directly).
    """
    # 1. Full-bleed OLED Pure Black canvas (#000000)
    img = Image.new("RGBA", (size, size), (0, 0, 0, 255))
    cx, cy = size // 2, size // 2

    # 2. Properly alpha-composited prismatic aurora lobes (subtle deep obsidian-glass refraction)
    lobes = [
        _radial_lobe(size, int(size * 0.30), int(size * 0.72), size * 0.25, (255, 112, 62), 115),
        _radial_lobe(size, cx, int(size * 0.52), size * 0.28, (226, 48, 140), 125),
        _radial_lobe(size, int(size * 0.72), int(size * 0.26), size * 0.26, (118, 86, 255), 130),
    ]
    for lobe in lobes:
        img = Image.alpha_composite(img, lobe)

    # 3. Subtle OLED edge vignette so icon perimeter dissolves cleanly into pure black
    vig = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    vdraw = ImageDraw.Draw(vig)
    vdraw.rectangle([0, 0, size, size], fill=(0, 0, 0, 120))
    hole = Image.new("L", (size, size), 255)
    hdraw = ImageDraw.Draw(hole)
    m = int(size * 0.14)
    hdraw.ellipse([m, m, size - m, size - m], fill=0)
    hole = hole.filter(ImageFilter.GaussianBlur(radius=int(size * 0.14)))
    vr, vg, vb, va = vig.split()
    va = Image.composite(va, Image.new("L", (size, size), 0), hole)
    img = Image.alpha_composite(img, Image.merge("RGBA", (vr, vg, vb, va)))

    # 4. Soft curved top liquid specular reflection (full-bleed, no inner box!)
    sheen = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    ImageDraw.Draw(sheen).ellipse(
        [-int(size * 0.12), -int(size * 0.44), int(size * 1.12), int(size * 0.38)],
        fill=(255, 255, 255, 28),
    )
    sheen = sheen.filter(ImageFilter.GaussianBlur(radius=int(size * 0.045)))
    img = Image.alpha_composite(img, sheen)

    # 5. Crisp Minimalist Frosted-White Camera Glyph with depth shadow + soft luminous bloom
    glyph = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    gdraw = ImageDraw.Draw(glyph)

    cam_margin = int(size * 0.215)
    cam_radius = int(size * 0.160)
    line_w = max(4, int(size * 0.054))

    gdraw.rounded_rectangle(
        [cam_margin, cam_margin, size - cam_margin, size - cam_margin],
        radius=cam_radius,
        outline=(255, 255, 255, 250),
        width=line_w,
    )

    lens_r = int(size * 0.142)
    gdraw.ellipse(
        [cx - lens_r, cy - lens_r, cx + lens_r, cy + lens_r],
        outline=(255, 255, 255, 250),
        width=line_w,
    )

    dot_x = int(size * 0.672)
    dot_y = int(size * 0.328)
    dot_r = max(3, int(size * 0.033))
    gdraw.ellipse(
        [dot_x - dot_r, dot_y - dot_r, dot_x + dot_r, dot_y + dot_r],
        fill=(255, 255, 255, 250),
    )

    # Soft dark depth drop-shadow behind glyph
    shadow_a = glyph.split()[3].point(lambda p: int(p * 0.55))
    shadow = Image.merge("RGBA", (
        Image.new("L", (size, size), 0),
        Image.new("L", (size, size), 0),
        Image.new("L", (size, size), 0),
        shadow_a,
    )).filter(ImageFilter.GaussianBlur(radius=int(size * 0.022)))
    shadow_shifted = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    shadow_shifted.paste(shadow, (0, int(size * 0.016)))
    img = Image.alpha_composite(img, shadow_shifted)

    # Subtle luminous bloom behind glyph
    bloom = glyph.filter(ImageFilter.GaussianBlur(radius=int(size * 0.024)))
    br, bg, bb, ba = bloom.split()
    ba = ba.point(lambda p: int(p * 0.42))
    img = Image.alpha_composite(img, Image.merge("RGBA", (br, bg, bb, ba)))
    img = Image.alpha_composite(img, glyph)

    # Convert to opaque RGB (Apple iOS AppIcon requirement: no alpha channel)
    final_icon = img.convert("RGB")
    out_dir = os.path.dirname(os.path.abspath(output_path))
    if out_dir:
        os.makedirs(out_dir, exist_ok=True)
    final_icon.save(output_path, "PNG", optimize=True)
    print(f"Generated full-bleed opaque Liquid Glass icon ({size}x{size} RGB) at {output_path}")


if __name__ == "__main__":
    default_out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "AppIcon1024.png")
    target = sys.argv[1] if len(sys.argv) > 1 else default_out
    create_liquid_glass_insta_icon(target)
