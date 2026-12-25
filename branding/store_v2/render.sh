#!/usr/bin/env bash
# Builds index.html (one 8640px strip) and cuts it into final/01..08.png (1080x1920, opaque).
set -e
cd "$(dirname "$0")"
python3 make.py
chromium --headless=new --disable-gpu --hide-scrollbars --force-device-scale-factor=1 \
  --allow-file-access-from-files --virtual-time-budget=5000 --window-size=8640,1920 \
  --screenshot="final/strip.png" "file://$PWD/index.html" 2>/dev/null
magick final/strip.png -background white -alpha remove -alpha off final/strip.png
for i in 0 1 2 3 4 5 6 7; do
  magick final/strip.png -crop 1080x1920+$((i*1080))+0 +repage "final/0$((i+1)).png"
done
magick final/strip.png -resize 2400x final/overview.png
