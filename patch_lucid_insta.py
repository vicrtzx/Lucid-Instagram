# -*- coding: utf-8 -*-
import os
import re
import shutil
import zipfile
import plistlib
from PIL import Image

LUCID_VERSION = "2.0"
LUCID_FOOTER = "Lucid v2.0 • Liquid Glass Edition"
LUCID_ICON_PREFIX = "LucidIcon"

# Primary iOS icon sizes injected directly into Payload/<App>.app/ and registered in Info.plist
# so iOS renders native @3x (180x180) and @2x (120x120) Liquid Glass icons instead of Assets.car "Prod".
PRIMARY_ICON_SIZES = {
    f"{LUCID_ICON_PREFIX}60x60@2x.png": (120, 120),
    f"{LUCID_ICON_PREFIX}60x60@3x.png": (180, 180),
    f"{LUCID_ICON_PREFIX}76x76@2x~ipad.png": (152, 152),
    f"{LUCID_ICON_PREFIX}83.5x83.5@2x~ipad.png": (167, 167),
}

# Fallback icon filenames that may already exist in Instagram.app root
FALLBACK_ICON_SIZES = {
    "Prod60x60@2x.png": (120, 120),
    "Prod60x60@3x.png": (180, 180),
    "Prod76x76@2x~ipad.png": (152, 152),
    "Icon-60-Prod@2x.png": (120, 120),
    "AppIcon60x60@2x.png": (120, 120),
    "AppIcon60x60@3x.png": (180, 180),
    "AppIcon76x76@2x~ipad.png": (152, 152),
    "AppIcon83.5x83.5@2x~ipad.png": (167, 167),
}


def generate_app_icons(source_icon, output_dir):
    os.makedirs(output_dir, exist_ok=True)
    with Image.open(source_icon) as raw_img:
        img = raw_img.convert("RGB")

        all_sizes = {}
        all_sizes.update(PRIMARY_ICON_SIZES)
        all_sizes.update(FALLBACK_ICON_SIZES)

        generated = {}
        for filename, size in all_sizes.items():
            resized = img.resize(size, Image.Resampling.LANCZOS)
            path = os.path.join(output_dir, filename)
            resized.save(path, "PNG", optimize=True)
            with open(path, "rb") as f:
                generated[filename] = f.read()
    return generated


# Locale-neutral exact phrase & brand replacements (applied to right-hand .strings values only).
COMMON_REPLACEMENTS = [
    ("RyukGram is an independent project inspired by SCInsta.", LUCID_FOOTER),
    ("O RyukGram é um projeto independente inspirado no SCInsta.", LUCID_FOOTER),
    ("Support RyukGram development", LUCID_FOOTER),
    ("Apoie o desenvolvimento do RyukGram", LUCID_FOOTER),
    ("Enjoying RyukGram?", "Lucid Insta"),
    ("Gostando do RyukGram?", "Lucid Insta"),
    ("Curtindo o RyukGram?", "Lucid Insta"),
    ("It's free, and nothing leaves your device. If you enjoy using it, a coffee keeps it going.", LUCID_FOOTER),
    ("Donate to Ryuk", "Lucid Insta"),
    ("Doe para Ryuk", "Lucid Insta"),
    ("RyukGram developer", "Lucid Edition"),
    ("Desenvolvedor RyukGram", "Lucid Edition"),
    ("SCInsta developer", "Lucid Suite"),
    ("Desenvolvedor do SCInsta", "Lucid Suite"),
    ("BHInstagram developer", "Lucid Suite"),
    ("Desenvolvedor do BHInstagram", "Lucid Suite"),
    ("%@ — GitHub, Telegram, Donate", "%@ — Lucid Insta"),
    ("%@ — GitHub, Telegram, Doar", "%@ — Lucid Insta"),
    ("Reads the public RyukGram release list on GitHub. Nothing about you is sent.", "Checks for Lucid Insta updates. Nothing about you is sent."),
    ("Lê a lista pública de versões do RyukGram no GitHub. Nada sobre você é enviado.", "Verifica atualizações do Lucid Insta. Nada sobre você é enviado."),
    ("Join Telegram channel", "Lucid Insta"),
    ("Junte-se ao canal Telegram", "Lucid Insta"),
    ("Get it on Telegram", "Lucid Insta"),
    ("Baixar no Telegram", "Lucid Insta"),
    ("Telegram channel", "Lucid Insta"),
    ("Canal de telegrama", "Lucid Insta"),
    ("View on GitHub", "Lucid Insta"),
    ("Ver no GitHub", "Lucid Insta"),
    ("Open GitHub", "Lucid Insta"),
    ("Abra o GitHub", "Lucid Insta"),
    ("Appreciate the support", LUCID_FOOTER),
    ("Obrigado pelo apoio", LUCID_FOOTER),
    ("Donate", "Lucid"),
    ("Doar", "Lucid"),
    ("RyukGram", "Lucid Insta"),
    ("ryukgram", "lucid_insta"),
    ("SCInsta", "Lucid Suite"),
    ("scinsta", "lucid_suite"),
    ("BHInstagram", "Lucid Suite"),
    ("bhinstagram", "lucid_suite"),
    ("faroukbmiled", "Lucid"),
    ("BandarHL", "Lucid"),
    ("SoCuul", "Lucid"),
    ("axryuk", "lucid"),
]

# Locale-aware UI section labels so English/other locales never receive Portuguese labels.
PT_REPLACEMENTS = [
    ("Version, credits, and links", "Versão e detalhes"),
    ("Versão, créditos e links", "Versão e detalhes"),
    ("Credits", "Sobre o Lucid"),
    ("Créditos", "Sobre o Lucid"),
    ("Developers", "Edição"),
    ("Desenvolvedores", "Edição"),
]

DEFAULT_LOCALE_REPLACEMENTS = [
    ("Version, credits, and links", "Version & details"),
    ("Credits", "About Lucid"),
    ("Developers", "Edition"),
]

# Matches `"key" = "value";` in Apple .strings files while respecting escaped quotes `\"` and multiline strings.
STRINGS_PAIR_RE = re.compile(
    r'("(?:\\.|[^"\\])*")(\s*=\s*)("(?:\\.|[^"\\])*")(\s*;)',
    re.DOTALL,
)


def clean_value_text(val_inner, is_portuguese=False):
    out = val_inner
    locale_rules = PT_REPLACEMENTS if is_portuguese else DEFAULT_LOCALE_REPLACEMENTS
    for old, new in COMMON_REPLACEMENTS:
        out = out.replace(old, new)
    for old, new in locale_rules:
        if out == old:
            out = new
        else:
            out = out.replace(old, new)
    return out


def clean_strings_preserving_keys(content, is_portuguese=False):
    """Rewrites ONLY the right-hand side localized values so NSBundle lookup keys never break."""
    def _repl(match):
        key_lit, eq_sep, val_lit, semi = match.groups()
        inner = val_lit[1:-1]
        cleaned_inner = clean_value_text(inner, is_portuguese=is_portuguese)
        return f'{key_lit}{eq_sep}"{cleaned_inner}"{semi}'

    return STRINGS_PAIR_RE.sub(_repl, content)


def clean_and_slim_bundle(bundle_dir):
    if not os.path.exists(bundle_dir):
        return

    removed_bytes = 0
    for root, dirs, files in os.walk(bundle_dir, topdown=False):
        is_pt = os.path.basename(root).lower().startswith("pt")

        for file in files:
            file_path = os.path.join(root, file)
            low = file.lower()

            # 1. Strip third-party banner art & C headers / license bloat inside frameworks
            if low == "ryukgram.png" or low.startswith("license") or low.endswith(".h") or low.endswith(".modulemap"):
                try:
                    removed_bytes += os.path.getsize(file_path)
                    os.remove(file_path)
                except OSError:
                    pass
                continue

            # 2. Brand Localizable.strings without corrupting left-hand keys
            if file == "Localizable.strings":
                try:
                    with open(file_path, "r", encoding="utf-8", errors="ignore") as f:
                        content = f.read()
                    cleaned = clean_strings_preserving_keys(content, is_portuguese=is_pt)
                    with open(file_path, "w", encoding="utf-8") as f:
                        f.write(cleaned)
                    print(f"Branded values (keys preserved, pt={is_pt}): {file_path}")
                except Exception as e:
                    print(f"Error patching {file_path}: {e}")

        for d in dirs:
            if d in ("Headers", "Modules", "PrivateHeaders"):
                shutil.rmtree(os.path.join(root, d), ignore_errors=True)

    print(f"Slimmed RyukGram.bundle: removed {removed_bytes / 1024:.1f} KB of headers/licenses/banners.")


def _clean_zipinfo(src_item, filename=None):
    zi = zipfile.ZipInfo(filename or src_item.filename, date_time=src_item.date_time)
    zi.compress_type = zipfile.ZIP_DEFLATED
    zi.external_attr = src_item.external_attr
    zi.create_system = src_item.create_system
    return zi


def patch_info_plist_dict(pl):
    """Apply Lucid Instagram 2.0 branding, OLED Dark Mode enforcement, and native @2x/@3x icons."""
    pl["CFBundleDisplayName"] = "Lucid Insta"
    pl["CFBundleName"] = "Lucid Insta"
    # Enforce Dark Mode at the UIKit level from millisecond 0 (splash, sheets, keyboards, Liquid Glass tab bar)
    pl["UIUserInterfaceStyle"] = "Dark"
    pl.pop("UISupportedDevices", None)

    # Point CFBundlePrimaryIcon to our unique LucidIcon* files so iOS does not fall back to Assets.car "Prod"
    primary_iphone = {
        "CFBundleIconFiles": [f"{LUCID_ICON_PREFIX}60x60"],
        "CFBundleIconName": LUCID_ICON_PREFIX,
    }
    primary_ipad = {
        "CFBundleIconFiles": [
            f"{LUCID_ICON_PREFIX}60x60",
            f"{LUCID_ICON_PREFIX}76x76",
            f"{LUCID_ICON_PREFIX}83.5x83.5",
        ],
        "CFBundleIconName": LUCID_ICON_PREFIX,
    }

    icons = dict(pl.get("CFBundleIcons") or {})
    icons["CFBundlePrimaryIcon"] = primary_iphone
    pl["CFBundleIcons"] = icons

    icons_ipad = dict(pl.get("CFBundleIcons~ipad") or {})
    icons_ipad["CFBundlePrimaryIcon"] = primary_ipad
    pl["CFBundleIcons~ipad"] = icons_ipad
    return pl


def should_strip_entry(filename):
    norm = filename.replace("\\", "/")
    if norm.startswith("__MACOSX/") or norm.endswith("/.DS_Store") or norm == ".DS_Store":
        return True
    strip_markers = (
        "/SC_Info/",
        "/PlugIns/",
        "/Extensions/",
        "/Watch/",
        "/WatchKit/",
        "/com.apple.WatchPlaceholder/",
        "/_CodeSignature/",
    )
    if any(marker in norm for marker in strip_markers):
        return True
    if ".appex/" in norm or norm.endswith(".appex"):
        return True
    return False


def patch_base_ipa(input_ipa=None, output_ipa=None, source_icon=None):
    repo_dir = os.path.dirname(os.path.abspath(__file__))
    if input_ipa is None:
        input_ipa = "packages/com.burbn.instagram.ipa"
        if not os.path.exists(input_ipa):
            input_ipa = "com.burbn.instagram.ipa"
    if not os.path.exists(input_ipa):
        print("Base IPA not present locally; skipping IPA repack step.")
        return

    if output_ipa is None:
        output_ipa = "packages/BaseInstagram-branded.ipa"
    if source_icon is None:
        source_icon = os.path.join(repo_dir, "AppIcon1024.png")

    os.makedirs(os.path.dirname(os.path.abspath(output_ipa)), exist_ok=True)

    print("Preparing Liquid Glass icons...")
    icon_map = generate_app_icons(source_icon, "temp_icons")

    print(f"Branding and slimming {input_ipa} -> {output_ipa}...")
    stripped_count = 0
    replaced_icons = 0
    app_prefix = None
    written_names = set()

    with zipfile.ZipFile(input_ipa, "r") as zin, zipfile.ZipFile(
        output_ipa, "w", compression=zipfile.ZIP_DEFLATED
    ) as zout:
        for item in zin.infolist():
            filename = item.filename

            if should_strip_entry(filename):
                stripped_count += 1
                continue

            # Detect main app bundle prefix (e.g. "Payload/Instagram.app/")
            if app_prefix is None and filename.startswith("Payload/"):
                parts = filename.split("/")
                if len(parts) >= 2 and parts[1].endswith(".app"):
                    app_prefix = f"Payload/{parts[1]}/"

            # 1. Patch main app Info.plist (exact depth: Payload/<Name>.app/Info.plist)
            if (
                app_prefix is not None
                and filename == f"{app_prefix}Info.plist"
            ):
                data = zin.read(filename)
                pl = plistlib.loads(data)
                patch_info_plist_dict(pl)
                new_data = plistlib.dumps(pl, fmt=plistlib.FMT_BINARY)
                zout.writestr(_clean_zipinfo(item), new_data)
                written_names.add(filename)
                print(f"Patched {filename} -> Lucid Insta v{LUCID_VERSION} (Dark OLED + Liquid Glass Icons)")

            # 2. Replace any matching fallback icon PNGs at .app root
            elif (
                app_prefix is not None
                and filename.startswith(app_prefix)
                and "/" not in filename[len(app_prefix):]
                and os.path.basename(filename) in icon_map
            ):
                base_k = os.path.basename(filename)
                zout.writestr(_clean_zipinfo(item), icon_map[base_k])
                written_names.add(filename)
                replaced_icons += 1
                print(f"Replaced {filename} with Liquid Glass icon")

            else:
                zout.writestr(_clean_zipinfo(item), zin.read(filename))
                written_names.add(filename)

        # 3. Inject our primary @2x/@3x/iPad Liquid Glass icons directly into Payload/<App>.app/
        if app_prefix is not None:
            for icon_name in PRIMARY_ICON_SIZES:
                dest_path = f"{app_prefix}{icon_name}"
                if dest_path not in written_names:
                    zi = zipfile.ZipInfo(dest_path)
                    zi.compress_type = zipfile.ZIP_DEFLATED
                    zi.external_attr = 0o644 << 16
                    zout.writestr(zi, icon_map[icon_name])
                    written_names.add(dest_path)
                    print(f"Injected primary Liquid Glass icon: {dest_path}")

    shutil.rmtree("temp_icons", ignore_errors=True)
    print(
        f"Base IPA branded successfully! Stripped {stripped_count} dead DRM/extension/signature entries; "
        f"replaced {replaced_icons} fallback icon(s) + injected {len(PRIMARY_ICON_SIZES)} primary Liquid Glass icons."
    )


if __name__ == "__main__":
    clean_and_slim_bundle("packages/RyukGram.bundle")
    patch_base_ipa()
