# -*- coding: utf-8 -*-
import os
import re
import shutil
import zipfile
import plistlib
import tempfile
from PIL import Image

LUCID_VERSION = "3.0"
LUCID_FOOTER = "Lucid v3.0 • Liquid Glass Edition"
LUCID_ICON_PREFIX = "LucidIcon"

# Keep only English & Portuguese locales (matches base user languages and saves ~12-14 MB uncompressed).
KEEP_LPROJ_DIRS = {
    "base.lproj",
    "en.lproj",
    "en-gb.lproj",
    "pt.lproj",
    "pt-br.lproj",
    "pt-pt.lproj",
}

# Allowed UIBackgroundModes in sideloaded IPA:
# Keep audio (media/calls) and remote-notification (for paid-cert/TrollStore push);
# drop location, voip, fetch, processing, bluetooth-central/peripheral, external-accessory.
ALLOWED_BG_MODES = ("audio", "remote-notification")

# Fallback loose iOS 15-17 icon sizes injected into Payload/<App>.app/.
# On iOS 18-26, scripts/app-icons.sh compiles & merges true Liquid Glass .iconstack icons into Assets.car
# and sets CFBundleIconName after verifying the merge succeeded.
PRIMARY_ICON_SIZES = {
    f"{LUCID_ICON_PREFIX}60x60@2x.png": (120, 120),
    f"{LUCID_ICON_PREFIX}60x60@3x.png": (180, 180),
    f"{LUCID_ICON_PREFIX}76x76@2x~ipad.png": (152, 152),
    f"{LUCID_ICON_PREFIX}83.5x83.5@2x~ipad.png": (167, 167),
}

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


# Exact-key localization overrides (works uniformly across ALL locales without risking mid-word corruption).
EXACT_KEY_OVERRIDES_PT = {
    "settings.title": "Ajustes do Lucid Insta",
    "settings.firstrun.title": "Lucid Insta",
    "settings.firstrun.message": "No futuro, segure o botão de menu no topo direito do seu perfil para abrir os ajustes do Lucid Insta.",
    "RyukGram": "Lucid Insta",
    "Version, credits, and links": "Versão e detalhes",
    "Credits": "Sobre o Lucid",
    "Developers": "Edição",
    "RyukGram developer": "Lucid Insta v3.0",
    "SCInsta developer": "Lucid Suite",
    "BHInstagram developer": "Lucid Suite",
    "Donate": "Lucid Edition",
    "Donate to Ryuk": "Lucid Insta",
    "Support RyukGram development": LUCID_FOOTER,
    "Enjoying RyukGram?": "Lucid Insta",
    "It's free, and nothing leaves your device. If you enjoy using it, a coffee keeps it going.": LUCID_FOOTER,
    "RyukGram is an independent project inspired by SCInsta.": LUCID_FOOTER,
    "%@ — GitHub, Telegram, Donate": "%@ — Lucid Insta",
    "View on GitHub": "Repositório Lucid",
    "Open GitHub": "Repositório Lucid",
    "Join Telegram channel": "Lucid Edition",
    "Get it on Telegram": "Lucid Edition",
    "Telegram channel": "Lucid Edition",
    "Appreciate the support": LUCID_FOOTER,
    "What's new in RyukGram": "Novidades do Lucid Insta",
    "Reads the public RyukGram release list on GitHub. Nothing about you is sent.": "Verifica atualizações do Lucid Insta. Nada sobre você é enviado.",
    "Start every saved file name with ryuk_ so downloads are easy to spot": "Prefixar arquivos salvos com lucid_ para facilitar a busca",
}

EXACT_KEY_OVERRIDES_EN = {
    "settings.title": "Lucid Insta Settings",
    "settings.firstrun.title": "Lucid Insta",
    "settings.firstrun.message": "In the future, hold down the three lines at the top right of your profile to re-open Lucid Insta settings.",
    "RyukGram": "Lucid Insta",
    "Version, credits, and links": "Version & details",
    "Credits": "About Lucid",
    "Developers": "Edition",
    "RyukGram developer": "Lucid Insta v3.0",
    "SCInsta developer": "Lucid Suite",
    "BHInstagram developer": "Lucid Suite",
    "Donate": "Lucid Edition",
    "Donate to Ryuk": "Lucid Insta",
    "Support RyukGram development": LUCID_FOOTER,
    "Enjoying RyukGram?": "Lucid Insta",
    "It's free, and nothing leaves your device. If you enjoy using it, a coffee keeps it going.": LUCID_FOOTER,
    "RyukGram is an independent project inspired by SCInsta.": LUCID_FOOTER,
    "%@ — GitHub, Telegram, Donate": "%@ — Lucid Insta",
    "View on GitHub": "Lucid Repository",
    "Open GitHub": "Lucid Repository",
    "Join Telegram channel": "Lucid Edition",
    "Get it on Telegram": "Lucid Edition",
    "Telegram channel": "Lucid Edition",
    "Appreciate the support": LUCID_FOOTER,
    "What's new in RyukGram": "What's new in Lucid Insta",
    "Reads the public RyukGram release list on GitHub. Nothing about you is sent.": "Checks for Lucid Insta updates. Nothing about you is sent.",
    "Start every saved file name with ryuk_ so downloads are easy to spot": "Prefix saved filenames with lucid_ so downloads are easy to spot",
}

# Word-boundary-safe brand substitutions for remaining prose values (never corrupts "Donated", URLs, etc.).
WORD_SAFE_BRAND_PATTERNS = [
    (re.compile(r"\bRyukGram\b"), "Lucid Insta"),
    (re.compile(r"\bSCInsta\b"), "Lucid Suite"),
    (re.compile(r"\bBHInstagram\b"), "Lucid Suite"),
    (re.compile(r"\bfaroukbmiled\b", re.IGNORECASE), "Lucid"),
    (re.compile(r"\bBandarHL\b"), "Lucid"),
    (re.compile(r"\bSoCuul\b"), "Lucid"),
    (re.compile(r"\baxryuk\b", re.IGNORECASE), "Lucid"),
]

# Skip /* ... */ and // comments while matching `"key" = "value";` pairs cleanly.
STRINGS_TOKEN_RE = re.compile(
    r'(/\*.*?\*/|//[^\n]*)|("(?:\\.|[^"\\])*")(\s*=\s*)("(?:\\.|[^"\\])*")(\s*;)',
    re.DOTALL,
)


def _read_strings_text(file_path):
    raw = open(file_path, "rb").read()
    if raw.startswith((b"\xff\xfe", b"\xfe\xff")):
        return raw.decode("utf-16"), "utf-16"
    return raw.decode("utf-8", errors="replace"), "utf-8"


def clean_strings_preserving_keys(content, is_portuguese=False):
    """Rewrites ONLY right-hand localized values using exact key lookup + word-safe brand patterns."""
    key_overrides = EXACT_KEY_OVERRIDES_PT if is_portuguese else EXACT_KEY_OVERRIDES_EN

    def _repl(match):
        comment, key_lit, eq_sep, val_lit, semi = match.groups()
        if comment is not None:
            return comment
        key_inner = key_lit[1:-1]
        if key_inner in key_overrides:
            new_val = key_overrides[key_inner].replace("\\", "\\\\").replace('"', '\\"')
            return f'{key_lit}{eq_sep}"{new_val}"{semi}'
        val_inner = val_lit[1:-1]
        for rx, repl in WORD_SAFE_BRAND_PATTERNS:
            val_inner = rx.sub(repl, val_inner)
        return f'{key_lit}{eq_sep}"{val_inner}"{semi}'

    return STRINGS_TOKEN_RE.sub(_repl, content)


def clean_and_slim_bundle(bundle_dir):
    if not os.path.exists(bundle_dir):
        return

    removed_bytes = 0
    for root, dirs, files in os.walk(bundle_dir, topdown=False):
        rel = os.path.relpath(root, bundle_dir).replace("\\", "/")
        base_dir = os.path.basename(root).lower()
        is_pt = base_dir.startswith("pt")

        for file in files:
            file_path = os.path.join(root, file)
            low = file.lower()

            # 1. Strip third-party banner art, Arabic-only 4.3 MB language pack, C headers & licenses
            if (
                low == "ryukgram.png"
                or low == "fbt_language_pack_ar.bin"
                or low.startswith("license")
                or low.endswith(".h")
                or low.endswith(".modulemap")
            ):
                try:
                    removed_bytes += os.path.getsize(file_path)
                    os.remove(file_path)
                except OSError:
                    pass
                continue

            # 2. Brand Localizable.strings cleanly without corrupting keys or comments
            if file == "Localizable.strings":
                try:
                    content, enc = _read_strings_text(file_path)
                    cleaned = clean_strings_preserving_keys(content, is_portuguese=is_pt)
                    with open(file_path, "w", encoding=enc) as f:
                        f.write(cleaned)
                    print(f"Branded values (exact-key + word-safe, pt={is_pt}): {file_path}")
                except Exception as e:
                    print(f"Error patching {file_path}: {e}")

        for d in dirs:
            d_low = d.lower()
            full_d = os.path.join(root, d)
            # Drop C header dirs and unused non-EN/PT .lproj directories
            if d in ("Headers", "Modules", "PrivateHeaders") or (
                d_low.endswith(".lproj") and d_low not in KEEP_LPROJ_DIRS
            ):
                for r, _, fs in os.walk(full_d):
                    for fn in fs:
                        try:
                            removed_bytes += os.path.getsize(os.path.join(r, fn))
                        except OSError:
                            pass
                shutil.rmtree(full_d, ignore_errors=True)

    print(f"Slimmed RyukGram.bundle: removed {removed_bytes / 1024:.1f} KB (unused locales/Arabic pack/banners/headers).")


def _is_symlink(zip_info):
    return ((zip_info.external_attr >> 16) & 0o170000) == 0o120000


def _clean_zipinfo(src_item, filename=None, compress_type=zipfile.ZIP_STORED):
    zi = zipfile.ZipInfo(filename or src_item.filename, date_time=src_item.date_time)
    zi.compress_type = zipfile.ZIP_STORED if _is_symlink(src_item) else compress_type
    zi.external_attr = src_item.external_attr
    zi.create_system = src_item.create_system
    return zi


def patch_info_plist_dict(pl):
    """Apply Lucid Instagram 3.0 branding, OLED Dark Mode, background battery hygiene, and fallback icons."""
    pl["CFBundleDisplayName"] = "Lucid Insta"
    pl["CFBundleName"] = "Lucid Insta"
    # Enforce Dark Mode + native iOS 26 Liquid Glass opt-in from millisecond 0
    pl["UIUserInterfaceStyle"] = "Dark"
    pl["UIDesignRequiresCompatibility"] = False
    pl.pop("UISupportedDevices", None)

    # Battery & Privacy Hygiene: strip Meta Papaya ML background trainers, ad attribution, and BLE wearables
    pl.pop("BGTaskSchedulerPermittedIdentifiers", None)
    pl.pop("SKAdNetworkItems", None)
    pl.pop("NSAdvertisingAttributionReportEndpoint", None)
    pl.pop("UISupportedExternalAccessoryProtocols", None)

    existing_modes = pl.get("UIBackgroundModes")
    if isinstance(existing_modes, list):
        filtered_modes = [m for m in existing_modes if m in ALLOWED_BG_MODES]
        if filtered_modes:
            pl["UIBackgroundModes"] = filtered_modes
        else:
            pl.pop("UIBackgroundModes", None)

    # Register fallback loose PNG icons for iOS 15-17.
    # CFBundleIconName is intentionally set ONLY by scripts/app-icons.sh after merging LucidIcon into Assets.car
    # so iOS never gets a dangling CFBundleIconName pointing to a missing catalog entry.
    primary_iphone = {
        "CFBundleIconFiles": [f"{LUCID_ICON_PREFIX}60x60"],
    }
    primary_ipad = {
        "CFBundleIconFiles": [
            f"{LUCID_ICON_PREFIX}60x60",
            f"{LUCID_ICON_PREFIX}76x76",
            f"{LUCID_ICON_PREFIX}83.5x83.5",
        ],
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
    # Strip unused non-EN/PT .lproj folders across app & embedded frameworks (never touches languages.lgpk)
    for part in norm.split("/"):
        low = part.lower()
        if low.endswith(".lproj") and low not in KEEP_LPROJ_DIRS:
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

    temp_icons_dir = tempfile.mkdtemp(prefix="lucid_insta_icons_")
    try:
        print("Preparing full-bleed fallback Liquid Glass icons...")
        icon_map = generate_app_icons(source_icon, temp_icons_dir)

        print(f"Branding and slimming {input_ipa} -> {output_ipa} (ZIP_STORED intermediate for fast cyan pass)...")
        stripped_count = 0
        replaced_icons = 0
        app_prefix = None
        written_names = set()

        # Use ZIP_STORED for intermediate IPA because cyan -c 9 immediately recompresses the final IPA,
        # avoiding ~40s of wasted double DEFLATE work on 560+ MB in CI.
        with zipfile.ZipFile(input_ipa, "r") as zin, zipfile.ZipFile(
            output_ipa, "w", compression=zipfile.ZIP_STORED
        ) as zout:
            for item in zin.infolist():
                filename = item.filename

                if should_strip_entry(filename):
                    stripped_count += 1
                    continue

                if app_prefix is None and filename.startswith("Payload/"):
                    parts = filename.split("/")
                    if len(parts) >= 2 and parts[1].endswith(".app"):
                        app_prefix = f"Payload/{parts[1]}/"

                if app_prefix is not None and filename == f"{app_prefix}Info.plist":
                    data = zin.read(filename)
                    pl = plistlib.loads(data)
                    patch_info_plist_dict(pl)
                    new_data = plistlib.dumps(pl, fmt=plistlib.FMT_BINARY)
                    zout.writestr(_clean_zipinfo(item), new_data)
                    written_names.add(filename)
                    print(f"Patched {filename} -> Lucid Insta v{LUCID_VERSION} (Dark OLED + Background Hygiene)")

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

                else:
                    zout.writestr(_clean_zipinfo(item), zin.read(filename))
                    written_names.add(filename)

            if app_prefix is not None:
                for icon_name in PRIMARY_ICON_SIZES:
                    dest_path = f"{app_prefix}{icon_name}"
                    if dest_path not in written_names:
                        zi = zipfile.ZipInfo(dest_path, date_time=(2026, 12, 1, 0, 0, 0))
                        zi.compress_type = zipfile.ZIP_STORED
                        zi.create_system = 3  # Unix permissions respected on macOS/iOS
                        zi.external_attr = 0o100644 << 16
                        zout.writestr(zi, icon_map[icon_name])
                        written_names.add(dest_path)

        print(
            f"Base IPA branded successfully! Stripped {stripped_count} dead DRM/extension/unused-locale entries; "
            f"replaced {replaced_icons} fallback icon(s) + injected {len(PRIMARY_ICON_SIZES)} primary fallback icons."
        )
    finally:
        shutil.rmtree(temp_icons_dir, ignore_errors=True)


if __name__ == "__main__":
    clean_and_slim_bundle("packages/RyukGram.bundle")
    patch_base_ipa()
