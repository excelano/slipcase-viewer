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

rounded() {
  local size=$1 inner radius
  inner=$(( size - 2 * ((size * 6 + 50) / 100) ))
  radius=$(( (inner * 22 + 50) / 100 ))
  rsvg-convert -w "$inner" -h "$inner" "$work/full.svg" -o "$work/inner.png"
  magick "$work/inner.png" \
    \( -size "${inner}x${inner}" xc:none -fill white \
       -draw "roundrectangle 0,0 $((inner - 1)),$((inner - 1)) $radius,$radius" \) \
    -alpha set -compose DstIn -composite -compose Over \
    -background none -gravity center -extent "${size}x${size}" -define png:exclude-chunks=date,time "PNG32:$2"
}

placed() {
  rounded "$1" "$work/placed.png"
  magick "$work/placed.png" -background none -gravity center -extent "${2}x${3}" -define png:exclude-chunks=date,time "PNG32:$4"
}

for size in 16 24 32 48 64 256; do rounded "$size" "$work/ico-$size.png"; done
magick "$work"/ico-{16,24,32,48,64,256}.png "$app/windows/runner/resources/app_icon.ico"

win="$here/../windows/assets"
rm -rf "$win"
mkdir -p "$win"
container="$here/../../../slipcase-common/icons/application-vnd.excelano.slipcase+zip.svg"
for scale in 100 125 150 200 400; do
  s() { echo $(( ($1 * scale + 50) / 100 )); }
  placed "$(s 44)" "$(s 44)" "$(s 44)" "$win/Square44x44Logo.scale-$scale.png"
  placed "$(s 100)" "$(s 150)" "$(s 150)" "$win/Square150x150Logo.scale-$scale.png"
  placed "$(s 100)" "$(s 310)" "$(s 150)" "$win/Wide310x150Logo.scale-$scale.png"
  placed "$(s 50)" "$(s 50)" "$(s 50)" "$win/StoreLogo.scale-$scale.png"
  rsvg-convert -w "$(s 64)" -h "$(s 64)" "$container" -o "$win/slipcase.scale-$scale.png"
done
for size in 16 24 32 48 256; do
  for form in "" _altform-unplated _altform-lightunplated; do
    rounded "$size" "$win/Square44x44Logo.targetsize-$size$form.png"
  done
done
