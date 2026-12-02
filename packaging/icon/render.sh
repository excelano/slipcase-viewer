#!/usr/bin/env bash
# Author: David M. Anderson
# Built with AI assistance (Claude, Anthropic)

set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
app="$here/../../app"
background="#4a6fa5"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

drawing="$(cat "$here/drawing.svg")"

cat > "$work/full.svg" <<EOF
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64">
<rect width="64" height="64" fill="$background"/>
$drawing
</svg>
EOF

cat > "$work/foreground.svg" <<EOF
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 108 108">
<g transform="translate(54 54) scale(1.1) translate(-32 -32)">$drawing</g>
</svg>
EOF

opaque() {
  rsvg-convert -w "$1" -h "$1" "$work/full.svg" | magick png:- -background "$background" -alpha remove -alpha off "PNG24:$2"
}

ios="$app/ios/Runner/Assets.xcassets/AppIcon.appiconset"
for spec in 20:1 20:2 20:3 29:1 29:2 29:3 40:1 40:2 40:3 60:2 60:3 76:1 76:2 83.5:2 1024:1; do
  size="${spec%:*}"
  scale="${spec#*:}"
  pixels="$(awk "BEGIN { print $size * $scale }")"
  opaque "$pixels" "$ios/Icon-App-${size}x${size}@${scale}x.png"
done

res="$app/android/app/src/main/res"
for spec in mdpi:1 hdpi:1.5 xhdpi:2 xxhdpi:3 xxxhdpi:4; do
  density="${spec%:*}"
  scale="${spec#*:}"
  opaque "$(awk "BEGIN { print 48 * $scale }")" "$res/mipmap-$density/ic_launcher.png"
  size="$(awk "BEGIN { print 108 * $scale }")"
  rsvg-convert -w "$size" -h "$size" "$work/foreground.svg" -o "$res/mipmap-$density/ic_launcher_foreground.png"
done

linux="$app/linux/icons"
mkdir -p "$linux"
cp "$work/full.svg" "$linux/com.excelano.slipcase.viewer.svg"
opaque 256 "$linux/com.excelano.slipcase.viewer.png"
