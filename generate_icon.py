# -*- coding: utf-8 -*-
import os
import sys
from PIL import Image, ImageDraw, ImageFilter


def create_liquid_glass_insta_icon(output_path, size=1024):
    """
    Generate a full-bleed opaque 1024x1024 iOS 26 Liquid Glass + True OLED Pure Black app icon.
    iOS applies its own squircle mask on the Home Screen, so the source PNG must remain opaque
    edge-to-edge (no transparent corners that cause black fringes).
    """
    # 1. Full-bleed OLED Pure Black canvas (#000000) with subtle deep obsidian vignette
    img = Image.new("RGBA", (size, size), (0, 0, 0, 255))
    center_x, center_y = size // 2, size // 2

    # 2. Multi-stop prismatic Liquid Glass aurora glow (deep violet -> magenta -> warm sunset amber)
    glow = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    glow_draw = ImageDraw.Draw(glow)

    # Bottom-left warm sunset-amber specular lobe
    amber_cx, amber_cy = int(size * 0.36), int(size * 0.66)
    for r in range(int(size * 0.34), int(size * 0.06), -6):
        t = 1.0 - (r - size * 0.06) / (size * 0.28)
        alpha = max(0, min(255, int(24 * t * t)))
        glow_draw.ellipse(
            [amber_cx - r, amber_cy - r, amber_cx + r, amber_cy + r],
            fill=(255, 118, 64, alpha),
        )

    # Center vibrant magenta-rose core glow
    for r in range(int(size * 0.42), int(size * 0.08), -6):
        t = 1.0 - (r - size * 0.08) / (size * 0.34)
        alpha = max(0, min(255, int(26 * t * t)))
        glow_draw.ellipse(
            [center_x - r, center_y - r, center_x + r, center_y + r],
            fill=(228, 52, 138, alpha),
        )

    # Top-right cool electric violet / indigo glass refraction lobe
    violet_cx, violet_cy = int(size * 0.66), int(size * 0.32)
    for r in range(int(size * 0.36), int(size * 0.06), -6):
        t = 1.0 - (r - size * 0.06) / (size * 0.30)
        alpha = max(0, min(255, int(24 * t * t)))
        glow_draw.ellipse(
            [violet_cx - r, violet_cy - r, violet_cx + r, violet_cy + r],
            fill=(116, 86, 255, alpha),
        )

    glow = glow.filter(ImageFilter.GaussianBlur(radius=int(size * 0.055)))
    img = Image.alpha_composite(img, glow)

    # 3. Frosted Liquid Glass inner tile with crisp specular rim + curved top reflection
    card_margin = int(size * 0.135)
    card_radius = int(size * 0.21)
    card_box = [card_margin, card_margin, size - card_margin, size - card_margin]

    # Soft ambient shadow behind glass tile
    card_shadow = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    ImageDraw.Draw(card_shadow).rounded_rectangle(
        [card_margin, card_margin + int(size * 0.018), size - card_margin, size - card_margin + int(size * 0.018)],
        radius=card_radius,
        fill=(0, 0, 0, 150),
    )
    card_shadow = card_shadow.filter(ImageFilter.GaussianBlur(radius=int(size * 0.025)))
    img = Image.alpha_composite(img, card_shadow)

    # Translucent dark frosted glass fill
    glass_card = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    glass_draw = ImageDraw.Draw(glass_card)
    glass_draw.rounded_rectangle(
        card_box,
        radius=card_radius,
        fill=(22, 20, 28, 135),
    )

    # Curved top liquid specular sheen properly masked & alpha-composited (never overwrites card!)
    sheen = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    sheen_draw = ImageDraw.Draw(sheen)
    sheen_draw.ellipse(
        [int(size * 0.04), -int(size * 0.24), int(size * 0.96), int(size * 0.44)],
        fill=(255, 255, 255, 34),
    )
    sheen = sheen.filter(ImageFilter.GaussianBlur(radius=int(size * 0.018)))

    # Bottom subtle prismatic rim bounce inside the glass card
    sheen_bottom = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    ImageDraw.Draw(sheen_bottom).ellipse(
        [int(size * 0.18), int(size * 0.68), int(size * 0.82), int(size * 1.04)],
        fill=(255, 145, 210, 24),
    )
    sheen_bottom = sheen_bottom.filter(ImageFilter.GaussianBlur(radius=int(size * 0.025)))

    card_mask = Image.new("L", (size, size), 0)
    ImageDraw.Draw(card_mask).rounded_rectangle(card_box, radius=card_radius, fill=255)

    # Clip sheen layers strictly inside card_mask while preserving existing alpha
    for layer in (sheen, sheen_bottom):
        r_ch, g_ch, b_ch, a_ch = layer.split()
        clipped_a = Image.composite(a_ch, Image.new("L", (size, size), 0), card_mask)
        clipped_layer = Image.merge("RGBA", (r_ch, g_ch, b_ch, clipped_a))
        glass_card = Image.alpha_composite(glass_card, clipped_layer)

    # Crisp luminous Liquid Glass hairline rim
    rim_layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    ImageDraw.Draw(rim_layer).rounded_rectangle(
        card_box,
        radius=card_radius,
        outline=(255, 255, 255, 105),
        width=max(2, int(size * 0.006)),
    )
    glass_card = Image.alpha_composite(glass_card, rim_layer)
    img = Image.alpha_composite(img, glass_card)

    # 4. Crisp Minimalist Frosted-White Camera Glyph with subtle soft bloom
    glyph = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    gdraw = ImageDraw.Draw(glyph)

    cam_margin = int(size * 0.285)
    cam_radius = int(size * 0.118)
    line_w = max(4, int(size * 0.042))

    # Outer camera squircle
    gdraw.rounded_rectangle(
        [cam_margin, cam_margin, size - cam_margin, size - cam_margin],
        radius=cam_radius,
        outline=(255, 255, 255, 246),
        width=line_w,
    )

    # Center lens circle
    lens_r = int(size * 0.118)
    gdraw.ellipse(
        [center_x - lens_r, center_y - lens_r, center_x + lens_r, center_y + lens_r],
        outline=(255, 255, 255, 246),
        width=line_w,
    )

    # Camera flash dot
    dot_x = int(size * 0.635)
    dot_y = int(size * 0.365)
    dot_r = max(3, int(size * 0.025))
    gdraw.ellipse(
        [dot_x - dot_r, dot_y - dot_r, dot_x + dot_r, dot_y + dot_r],
        fill=(255, 255, 255, 246),
    )

    # Subtle luminous bloom behind glyph + soft dark depth drop-shadow
    glyph_bloom = glyph.filter(ImageFilter.GaussianBlur(radius=int(size * 0.018)))
    bloom_r, bloom_g, bloom_b, bloom_a = glyph_bloom.split()
    bloom_a = bloom_a.point(lambda p: int(p * 0.45))
    img = Image.alpha_composite(img, Image.merge("RGBA", (bloom_r, bloom_g, bloom_b, bloom_a)))
    img = Image.alpha_composite(img, glyph)

    # Convert to opaque RGB (Apple iOS AppIcon requirement: no alpha channel)
    final_icon = img.convert("RGB")
    out_dir = os.path.dirname(os.path.abspath(output_path))
    if out_dir:
        os.makedirs(out_dir, exist_ok=True)
    final_icon.save(output_path, "PNG", optimize=True)
    print(f"Generated opaque Liquid Glass icon ({size}x{size} RGB) at {output_path}")


if __name__ == "__main__":
    default_out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "AppIcon1024.png")
    target = sys.argv[1] if len(sys.argv) > 1 else default_out
    create_liquid_glass_insta_icon(target)
