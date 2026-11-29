#!/bin/sh
# platform: macOS-only -- reads the native build's drivers with clang22's llvm-otool
# spec: BUILD.md "Acceptance on 10.9" -- the packed drivers run in the 10.9 guest, where the build directory
#       does not exist, so every @rpath library a driver loads resolves inside the pack, beside it
set -eu
REPO_ROOT=$(CDPATH= cd "$(dirname "$0")/.." && pwd)
fails=0
fail() { echo "FAIL: $*" >&2; fails=$((fails + 1)); }
B=${ITERM_BUILD_DIR:-${MAVERICKS_BUILD_ROOT:-${TMPDIR:-/tmp}/mm-build}/$(basename "$REPO_ROOT")-x86_64}
ls "$B"/tests/drivers/driver-* > /dev/null 2>&1 || { echo "pack-drivers-test: no drivers built in $B; skipping"; exit 77; }
OTOOL=
for d in /usr/local/mavergreen/clang22/bin /usr/local/mavergreen/clang22-cross/bin; do
  [ -x "$d/llvm-otool" ] && OTOOL=$d/llvm-otool && break
done
[ -n "$OTOOL" ] || { echo "pack-drivers-test: SKIP: no clang22 llvm-otool"; exit 77; }
T=$(mktemp -d "${TMPDIR:-/tmp}/iterm-pack-drivers-test.XXXXXX")   # platform: 10.9 BSD mktemp requires a template
trap 'rm -rf "$T"' EXIT
sh "$REPO_ROOT/build/pack-drivers.sh" "$B" "$T/drivers.tar" > /dev/null || { fail "pack-drivers.sh failed"; exit 1; }
mkdir "$T/p"; tar -xf "$T/drivers.tar" -C "$T/p"
for drv in "$T"/p/driver-*; do
  n=$(basename "$drv")
  rpaths=$("$OTOOL" -l "$drv" | awk '$1 == "cmd" { c = $2 } c == "LC_RPATH" && $1 == "path" { print $2 }')
  "$OTOOL" -L "$drv" | sed -n 's|^[[:space:]]*@rpath/\([^ ]*\) (.*|\1|p' | while read -r lib; do
    found=no
    for r in $rpaths; do
      # platform: dyld expands @executable_path only followed by a slash; a bare one stays literal
      case "$r" in @executable_path/*) [ -e "$T/p/${r#@executable_path/}/$lib" ] && found=yes ;; esac
    done
    [ "$found" = yes ] || echo "$n loads @rpath/$lib, which no @executable_path rpath finds in the pack"
  done
done > "$T/missing"
[ ! -s "$T/missing" ] || { cat "$T/missing" >&2; fail "a packed driver loads a library from outside the pack"; }
# spec: BUILD.md "Acceptance on 10.9" -- the pack carries exactly the stand-ins the row links (BUILD_DIR/stand-ins.txt,
#       written at configure), never another dylib that happens to be in the build directory
[ -f "$B/stand-ins.txt" ] || fail "pack_stand_ins: no $B/stand-ins.txt"
want=$(sed 's/^/lib/; s/$/.dylib/' "$B/stand-ins.txt" 2>/dev/null | sort | tr '\n' ' ')
got=$(cd "$T/p" && ls lib*.dylib 2>/dev/null | sort | tr '\n' ' ')
[ "$got" = "$want" ] || fail "pack_stand_ins: the pack holds '$got', the row links '$want'"
# spec: INGREDIENTS.md "Conformance deviations" on-target:gui -- the pack declares the table's window-server drivers
inputs=$(sed -n 's/^ITERM_INPUTS_FILE:[A-Z]*=//p' "$B/CMakeCache.txt")
table=$(sed -n 's|^set(ITERM_TARGETS_FILE \[=*\[\(.*\)\]=*\])$|\1|p' "$inputs" 2>/dev/null)
want=$(awk '/^set\(ITERM_TABLE_WINDOW_SERVER_DRIVERS/ { f = 1 } f { print } f && /\)/ { exit }' "$table" 2>/dev/null | sed 's/#.*//; s/set(ITERM_TABLE_WINDOW_SERVER_DRIVERS//; s/)//; s/""//g' | tr ' ' '\n' | grep . | sort | tr '\n' ' ')
got=$(sort "$T/p/window-server.txt" 2>/dev/null | tr '\n' ' ')
[ -f "$T/p/window-server.txt" ] && [ "$got" = "$want" ] || fail "pack_window_server_list: the pack declares '$got', the table '$want'"
# spec: BUILD.md "Acceptance on 10.9" -- the upgrade driver reads 3.0.15's settings from beside itself, so the
#       guest, which has no source checkout, runs it from the pack
if [ -e "$T/p/driver-upgrade" ]; then
  [ -f "$T/p/upgrade-3.0.15/preferences.plist" ] && [ -f "$T/p/upgrade-3.0.15/support/version.txt" ] \
    || fail "pack_upgrade_fixture: the pack has no upgrade-3.0.15 beside driver-upgrade"
  ! grep -q "tests/fixtures/upgrade-3.0.15" "$T/p/driver-upgrade" \
    || fail "pack_upgrade_fixture: driver-upgrade names the source checkout's fixture path"
fi
[ "$fails" -eq 0 ] || { echo "pack-drivers-test: $fails failure(s)" >&2; exit 1; }
echo "pack-drivers-test: OK"
