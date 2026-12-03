#!/bin/zsh
# Saves every slide of slides.html as out/<post>-<n>.png (1080x1350), using headless Chrome and the local site server.
# Usage: ./export.sh [base-url]   (default http://127.0.0.1:4181)
cd "$(dirname "$0")"
BASE="${1:-http://127.0.0.1:4181}"
PAGE="$BASE/social/overview/slides.html"
CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
mkdir -p out
rm -f out/*.png(N)
"$CHROME" --headless=new --disable-gpu --dump-dom "$PAGE?list=1" 2>/dev/null | sed -e 's/<[^>]*>//g' | grep -E '^[a-z]+ [0-9]+$' | while read g n; do
  for i in $(seq 1 $n); do
    "$CHROME" --headless=new --disable-gpu --hide-scrollbars --force-device-scale-factor=1 --window-size=1080,1350 \
      --virtual-time-budget=6000 --screenshot="$PWD/out/$g-$i.png" "$PAGE?g=$g&s=$i" >/dev/null 2>&1
    echo "out/$g-$i.png"
  done
done
