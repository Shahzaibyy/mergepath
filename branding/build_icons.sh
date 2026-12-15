#!/usr/bin/env bash
# Regenerates every app icon and store image from the SVGs in branding/.
# Needs rsvg-convert and ImageMagick (magick).
set -euo pipefail
cd "$(dirname "$0")/.."
B=branding; RES=android/app/src/main/res; OUT=$B/store; mkdir -p "$OUT"
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT

rsvg-convert -w 1024 -h 1024 $B/kingtile_icon.svg -o "$TMP/full.png"
rsvg-convert -w 1024 -h 1024 $B/adaptive_foreground.svg -o "$TMP/fg.png"
rsvg-convert -w 1024 -h 1024 $B/adaptive_background.svg -o "$TMP/bg.png"
# Legacy launcher icon: rounded square, transparent corners.
magick "$TMP/full.png" \( -size 1024x1024 xc:none -fill white \
  -draw "roundrectangle 0,0 1023,1023 230,230" \) -compose DstIn -composite "$TMP/rounded.png"
magick "$TMP/full.png" \( -size 1024x1024 xc:none -fill white \
  -draw "circle 512,512 512,0" \) -compose DstIn -composite "$TMP/round.png"

for d in mdpi:1 hdpi:1.5 xhdpi:2 xxhdpi:3 xxxhdpi:4; do
  name=${d%%:*}; k=${d##*:}
  dir=$RES/mipmap-$name; mkdir -p "$dir"
  legacy=$(python3 -c "print(round(48*$k))"); layer=$(python3 -c "print(round(108*$k))")
  magick "$TMP/rounded.png" -resize ${legacy}x${legacy} "$dir/ic_launcher.png"
  magick "$TMP/round.png" -resize ${legacy}x${legacy} "$dir/ic_launcher_round.png"
  magick "$TMP/fg.png" -resize ${layer}x${layer} "$dir/ic_launcher_foreground.png"
  magick "$TMP/bg.png" -resize ${layer}x${layer} "$dir/ic_launcher_background.png"
done
mkdir -p $RES/mipmap-anydpi-v26
for n in ic_launcher ic_launcher_round; do
cat > $RES/mipmap-anydpi-v26/$n.xml <<XML
<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@mipmap/ic_launcher_background" />
    <foreground android:drawable="@mipmap/ic_launcher_foreground" />
</adaptive-icon>
XML
done

# iOS: square, no alpha (App Store rejects transparency).
IOS=ios/Runner/Assets.xcassets/AppIcon.appiconset
for f in $IOS/Icon-App-*.png; do
  px=$(magick identify -format %w "$f")
  magick "$TMP/full.png" -resize ${px}x${px} -background "#7A0620" -alpha remove -alpha off "$f"
done

# Play Store listing.
magick "$TMP/full.png" -resize 512x512 "$OUT/play_icon_512.png"
rsvg-convert -w 1024 -h 500 $B/feature_graphic.svg -o "$TMP/fgx.png"
magick "$TMP/fgx.png" -background "#7A0620" -alpha remove -alpha off "$OUT/feature_graphic_1024x500.png"
echo "done"
