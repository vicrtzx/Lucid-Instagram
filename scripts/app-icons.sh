#!/usr/bin/env bash
# Compiles true iOS 26 Liquid Glass Icon Composer stacks (icons/*.icon) and merges them into
# Instagram's Assets.car as the primary icon (LucidIcon) plus alternate Liquid Glass icons
# (LucidPrism, LucidGlass, LucidViolet, LucidMono), preserving iOS 15-17 root PNG fallbacks
# and converting Info.plist back to compact binary1 format.
#
#   bash scripts/app-icons.sh <Lucid-Instagram.ipa>
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="$1"
OUT_ABS="$(cd "$(dirname "$OUT")" && pwd)/$(basename "$OUT")"
APP_DIR="$(unzip -Z1 "$OUT" | grep -oE '^Payload/[^/]+\.app/' | sort -u | head -1)"

skip() { echo "    [app-icons] $1 — keeping loose PNG fallback icons"; exit 0; }
xcrun --find actool >/dev/null 2>&1 || skip "no actool available"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

unzip -q "$OUT" "${APP_DIR}Assets.car" "${APP_DIR}Info.plist" -d "$WORK"
CAR="$WORK/${APP_DIR}Assets.car"
PLIST="$WORK/${APP_DIR}Info.plist"

xcrun clang -fobjc-arc -framework Foundation -F/System/Library/PrivateFrameworks -framework CoreUI -lcompression \
  "$ROOT/scripts/car-tool.m" -o "$WORK/car-tool" || skip "car-tool failed to compile"

# Prefer extracting the crisp official vector glyph straight out of Instagram's Assets.car;
# fall back to our bundled minimalist vector Logo.svg if Meta renames the catalog asset.
if "$WORK/car-tool" svg "$CAR" Prod_Assets/Instagram_Glyph_White "$WORK/Logo.svg" 2>/dev/null; then
  echo "    [app-icons] Extracted official Instagram_Glyph_White vector from Assets.car"
else
  cp "$ROOT/icons/Logo.svg" "$WORK/Logo.svg"
  echo "    [app-icons] Using bundled icons/Logo.svg fallback vector"
fi

PRIMARY="LucidIcon"
ALTERNATES=()
mkdir -p "$WORK/art"
for TEMPLATE in "$ROOT"/icons/*.icon; do
  NAME="$(basename "$TEMPLATE" .icon)"
  cp -R "$TEMPLATE" "$WORK/art/$NAME.icon"
  mkdir -p "$WORK/art/$NAME.icon/Assets"
  cp "$WORK/Logo.svg" "$WORK/art/$NAME.icon/Assets/Logo.svg"
  [ "$NAME" = "$PRIMARY" ] || ALTERNATES+=("$NAME")
done

MERGED=0
CHOSEN_SUFFIX=""
for SUFFIX in "" 2 3 4 5 6 7 8; do
  rm -rf "$WORK/src" "$WORK/car" && mkdir -p "$WORK/src" "$WORK/car"
  PRIMARY_NAME="${PRIMARY}${SUFFIX}"
  cp -R "$WORK/art/${PRIMARY}.icon" "$WORK/src/${PRIMARY_NAME}.icon"
  ARGS=("$WORK/src/${PRIMARY_NAME}.icon" --app-icon "${PRIMARY_NAME}")
  for NAME in "${ALTERNATES[@]}"; do
    cp -R "$WORK/art/${NAME}.icon" "$WORK/src/${NAME}${SUFFIX}.icon"
    ARGS+=("$WORK/src/${NAME}${SUFFIX}.icon" --alternate-app-icon "${NAME}${SUFFIX}")
  done

  # Compile for iOS 18.0+ first (produces BOTH iOS 26 Liquid Glass .iconstack AND iOS 18-25
  # Light/Dark/Tinted bitmaps for the primary icon); fall back to 26.0 if SDK requires it.
  if ! xcrun actool "${ARGS[@]}" --compile "$WORK/car" --platform iphoneos --minimum-deployment-target 18.0 \
      --target-device iphone --target-device ipad --include-all-app-icons \
      --output-partial-info-plist "$WORK/partial.plist" --output-format human-readable-text > "$WORK/actool.log" 2>&1 \
      || [ ! -f "$WORK/car/Assets.car" ]; then
    xcrun actool "${ARGS[@]}" --compile "$WORK/car" --platform iphoneos --minimum-deployment-target 26.0 \
      --target-device iphone --target-device ipad --include-all-app-icons \
      --output-partial-info-plist "$WORK/partial.plist" --output-format human-readable-text > "$WORK/actool.log" 2>&1 \
      && [ -f "$WORK/car/Assets.car" ] || { cat "$WORK/actool.log" >&2; skip "actool failed"; }
  fi

  cp "$CAR" "$WORK/merged.car"
  STATUS=0
  "$WORK/car-tool" merge "$WORK/merged.car" "$WORK/car/Assets.car" --keep-flattened "${PRIMARY_NAME}" || STATUS=$?
  [ "$STATUS" = 3 ] && continue
  [ "$STATUS" = 0 ] || skip "car-tool merge failed (exit $STATUS)"
  MERGED=1
  CHOSEN_SUFFIX="$SUFFIX"
  break
done

[ "$MERGED" = 1 ] || skip "every icon name collided in Assets.car"

xcrun assetutil -U "$WORK/merged.car" -o "$WORK/indexed.car" >/dev/null
xcrun assetutil -Z "$WORK/indexed.car" >/dev/null || skip "merged Assets.car failed validation"
mv "$WORK/indexed.car" "$CAR"

python3 - "$PLIST" "$PRIMARY" "$CHOSEN_SUFFIX" "${ALTERNATES[@]}" <<'EOF'
import plistlib, sys

plist_path, primary, suffix, alternates = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4:]
with open(plist_path, "rb") as f:
    info = plistlib.load(f)

primary_name = f"{primary}{suffix}"
alt_map = {n: {"CFBundleIconName": f"{n}{suffix}"} for n in alternates}

for key in ("CFBundleIcons", "CFBundleIcons~ipad"):
    section = dict(info.get(key) or {})
    p = dict(section.get("CFBundlePrimaryIcon") or {})
    p["CFBundleIconName"] = primary_name
    section["CFBundlePrimaryIcon"] = p
    if alt_map:
        section["CFBundleAlternateIcons"] = alt_map
    info[key] = section

with open(plist_path, "wb") as f:
    plistlib.dump(info, f, fmt=plistlib.FMT_BINARY)
EOF

(cd "$WORK" && zip -q "$OUT_ABS" "${APP_DIR}Assets.car" "${APP_DIR}Info.plist")
echo "    [app-icons] Merged Liquid Glass icons: primary=${PRIMARY}${CHOSEN_SUFFIX}, alternates=${ALTERNATES[*]}"
