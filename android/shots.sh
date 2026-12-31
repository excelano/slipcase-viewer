#!/usr/bin/env bash
# Author: David M. Anderson
# Built with AI assistance (Claude, Anthropic)

set -euo pipefail

package=com.excelano.slipcase.viewer

: "${ADB:?shots.sh: ADB is not set; shots-play sets it}"
: "${SHOTS_OUT:?shots.sh: SHOTS_OUT is not set; shots-play sets it}"
: "${SHOTS_LANG:?shots.sh: SHOTS_LANG is not set; shots-play sets it}"

case "$SHOTS_LANG" in
    en*) text=harbour-survey.odt sheet=readings.ods container=harbour-survey.slpc ;;
    de*) text=hafen-gutachten.odt sheet=messwerte.ods container=hafen-gutachten.slpc ;;
    *) echo "shots.sh: no sample documents in $SHOTS_LANG" >&2; exit 1 ;;
esac

samples=$(CDPATH= cd -- "$(dirname -- "$0")/../app/integration_test/samples" && pwd)
folder=/sdcard/Download/slipcase-viewer-shots

adb() { $ADB "$@"; }
tap() { adb shell input tap "$1" "$2"; }
shoot() {
    sleep "$2"
    adb exec-out screencap -p >"$SHOTS_OUT/$1.png"
}

media_id() {
    adb shell content query --uri content://media/external/downloads --projection _id \
        --where "\"_display_name='$1' AND relative_path='Download/slipcase-viewer-shots/'\"" |
        sed -n 's/.*_id=\([0-9]*\).*/\1/p' | tail -1
}

open() {
    local id
    id=$(media_id "$1")
    [ -n "$id" ] || { echo "shots.sh: the media store has no $1" >&2; exit 1; }
    adb shell am force-stop "$package"
    adb shell am start -a android.intent.action.VIEW -d "content://media/external/downloads/$id" -t "$2" \
        --grant-read-uri-permission -n "$package/.MainActivity" >/dev/null
}

text_type=application/vnd.oasis.opendocument.text
sheet_type=application/vnd.oasis.opendocument.spreadsheet
container_type=application/vnd.excelano.slipcase+zip

phone() {
    open "$text" "$text_type"
    shoot 1-text 7

    open "$sheet" "$sheet_type"
    shoot 2-sheet 7

    open "$container" "$container_type"
    sleep 7
    tap 1017 216
    shoot 3-flyleaf 3

    tap 786 1575
    shoot 4-source 2
}

open_landscape() {
    open "$@"
    sleep 1
    adb shell wm user-rotation lock 1
}

tablet() {
    open_landscape "$container" "$container_type"
    shoot 1-flyleaf 7

    open_landscape "$sheet" "$sheet_type"
    shoot 2-sheet 7

    open_landscape "$container" "$container_type"
    sleep 7
    tap 2340 392
    shoot 3-source 2

    open_landscape "$text" "$text_type"
    sleep 7
    tap 2511 160
    shoot 4-text 2
}

adb shell rm -rf "$folder"
adb shell mkdir -p "$folder"
for f in "$text" "$sheet" "$container"; do
    adb push "$samples/$f" "$folder/$f" >/dev/null
done
adb shell content call --method scan_volume --uri content://media --arg external_primary >/dev/null
sleep 3

case "${SHOTS_DEVICE:-phone}" in
    phone) phone ;;
    tablet) tablet ;;
    *) echo "shots.sh: no recipe for SHOTS_DEVICE=$SHOTS_DEVICE" >&2; exit 1 ;;
esac

adb shell am force-stop "$package"
adb shell rm -rf "$folder"
