#!/bin/sh
# platform: host-agnostic -- packs what the build directory already holds; runs nothing
#   usage: pack-drivers.sh BUILD_DIR OUT_TAR
#          Packs BUILD_DIR's driver tests for the 10.9 guest, where a cross build's x86_64 drivers can run:
#          every tests/drivers/driver-* executable, with ColorPicker.framework and the row's Recaulk stand-in
#          dylibs (BUILD_DIR/stand-ins.txt; they load both from beside themselves), image_decoder, its sandbox profile and the sample PNG, as the image-decoder driver
#          expects, upgrade-3.0.15 beside driver-upgrade, and window-server.txt, the table's drivers that need a window server (build/run-packed-drivers.sh).
#          Build the drivers target first.
set -eu
[ "$#" -eq 2 ] || { echo 'usage: pack-drivers.sh BUILD_DIR OUT_TAR' >&2; exit 2; }
B=$1; OUT=$2
d=$B/tests/drivers
src=$(sed -n 's/^ITERM_SOURCE_DIR:[A-Z]*=//p' "$B/CMakeCache.txt")
[ -n "$src" ] || src=$(sed -n 's|^set(ITERM_SOURCE_DIR \[=*\[\(.*\)\]=*\])$|\1|p' "$(sed -n 's/^ITERM_INPUTS_FILE:[A-Z]*=//p' "$B/CMakeCache.txt")" 2>/dev/null)
[ -d "$d" ] || { echo "pack-drivers: $d does not exist; build the drivers target" >&2; exit 1; }
n=$(cd "$d" && ls driver-* 2>/dev/null | wc -l | tr -d ' ')
[ "$n" -gt 0 ] || { echo "pack-drivers: no driver in $d; build the drivers target" >&2; exit 1; }
for f in image_decoder image_decoder.sb; do [ -f "$d/$f" ] || { echo "pack-drivers: no $d/$f" >&2; exit 1; }; done
[ -f "$src/images/BigArrow.png" ] || { echo "pack-drivers: no BigArrow.png under the source ${src:-(unknown)}" >&2; exit 1; }
w=$(mktemp -d "${TMPDIR:-/tmp}/pack-drivers.XXXXXX")   # platform: 10.9 BSD mktemp requires a template
trap 'rm -rf "$w"' EXIT
[ -d "$B/ColorPicker.framework" ] || { echo "pack-drivers: no $B/ColorPicker.framework" >&2; exit 1; }
[ -f "$d/window-server.txt" ] || { echo "pack-drivers: no $d/window-server.txt; configure the build again" >&2; exit 1; }
cp "$d/window-server.txt" "$w/"
cp "$d"/driver-* "$d/image_decoder" "$d/image_decoder.sb" "$src/images/BigArrow.png" "$w/"
cp -R "$B/ColorPicker.framework" "$w/"
# spec: BUILD.md "Acceptance on 10.9" -- driver-upgrade's 3.0.15 settings travel beside it
[ ! -e "$d/driver-upgrade" ] || cp -R "$d/upgrade-3.0.15" "$w/" || { echo "pack-drivers: no $d/upgrade-3.0.15 beside driver-upgrade" >&2; exit 1; }
[ -f "$B/stand-ins.txt" ] || { echo "pack-drivers: no $B/stand-ins.txt; configure the build again" >&2; exit 1; }
while IFS= read -r s; do
  [ -n "$s" ] || continue
  cp "$B/lib$s.dylib" "$w/" || { echo "pack-drivers: no $B/lib$s.dylib" >&2; exit 1; }
done < "$B/stand-ins.txt"
COPYFILE_DISABLE=1 tar -cf "$OUT" -C "$w" .
echo "pack-drivers: $n drivers in $OUT"
