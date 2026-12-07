#!/bin/sh
# platform: host-agnostic
#   usage: assemble-bundle.sh [--candidate CVERSION] OUT_APP SOURCE_DIR COMPILED_DIR APP_EXE IMAGE_DECODER COLORPICKER_FRAMEWORK VERSION RESTART_HELPER RESOURCES_DIR [STAND_INS]
#          Assembles iTerm2.app at OUT_APP (which must not exist) from explicit inputs only:
#            - APP_EXE as Contents/MacOS/iTerm2, RESTART_HELPER as Contents/MacOS/restart-for-update (the
#              family updater's post-update helper), and IMAGE_DECODER as Contents/Resources/image_decoder
#              (0755), beside upstream's OtherResources/image_decoder.sb;
#            - each RESOURCES_DIR/compiled.tsv destination from COMPILED_DIR (B3's verified extraction of
#              the release's nibs and model), and each RESOURCES_DIR/app-resources.tsv file from SOURCE_DIR
#              (RESOURCES_DIR is the inputs' ITERM_RESOURCES_DIR: resources/, or a candidate's own);
#            - Contents/Resources/iTerm2.icns, a copy of upstream's prebuilt AppIcon.icns (a compiled.tsv member);
#              a source asset catalog holding more than AppIcon is refused, never dropped (no actool here);
#            - COLORPICKER_FRAMEWORK (the rebuilt one) as Contents/Frameworks/ColorPicker.framework;
#            - each of STAND_INS (colon-separated: the Recaulk stand-in dylibs APP_EXE loads, each
#              @rpath/lib<name>.dylib) in Contents/Frameworks, 0755;
#            - Info.plist: upstream's plists/iTerm2.plist with the Mavergreen identity, VERSION
#              (<upstream>-mavericks.N) and its comparison key, the 10.9 floor, and no SU* key; PkgInfo.
#          With --candidate CVERSION (<upstream>-candidate.<12 hex digits>), the identity is the candidate's:
#          bundle id dev.mavergreen.iterm2.candidate, name Mavericks iTerm2 Candidate, CVERSION as its version
#          and 0 as CFBundleVersion, so a candidate never shares the installed app's preferences, support
#          directory or Crash Reporter identity (BUILD.md "Identity and coexistence").
#          It is built beside OUT_APP, checked with build/check-bundle.sh, and only then renamed into place.
# spec: BUILD.md "Resources and the bundle".
set -eu
REPO_ROOT=$(CDPATH= cd "$(dirname "$0")/.." && pwd)
CANDIDATE=
if [ "${1:-}" = --candidate ]; then
  [ "$#" -ge 2 ] || { echo 'assemble-bundle: --candidate needs a version' >&2; exit 2; }
  CANDIDATE=$2; shift 2
  printf '%s\n' "$CANDIDATE" | grep -Eqx '[0-9]+(\.[0-9]+)*-candidate\.[0-9a-f]{12}' \
    || { echo "assemble-bundle: candidate version '$CANDIDATE' is not <upstream>-candidate.<12 hex digits>" >&2; exit 2; }
fi
[ "$#" -eq 9 ] || [ "$#" -eq 10 ] || { echo 'usage: assemble-bundle.sh [--candidate CVERSION] OUT_APP SOURCE_DIR COMPILED_DIR APP_EXE IMAGE_DECODER COLORPICKER_FRAMEWORK VERSION RESTART_HELPER RESOURCES_DIR [STAND_INS]' >&2; exit 2; }
OUT=$1; SRC=$2; COMPILED=$3; EXE=$4; DECODER=$5; FW=$6; VERSION=$7; HELPER=$8; RES=$9; STAND_INS=${10:-}
die() { echo "assemble-bundle: $*" >&2; exit 1; }
[ ! -e "$OUT" ] && [ ! -L "$OUT" ] || die "$OUT already exists"
printf '%s\n' "$VERSION" | grep -Eqx '[0-9]+(\.[0-9]+)*-mavericks\.[1-9][0-9]*' || die "VERSION '$VERSION' is not <upstream>-mavericks.N"
TAB=$(printf '\t')
. "$REPO_ROOT/build/msc.sh"
. "$SHIPYARD_SCRIPTS/lib/vercmp.sh"
key=$(comparison_key "$VERSION") || die "no comparison key for $VERSION"

mkdir -p "$(dirname "$OUT")"
tmp=$(mktemp -d "$(dirname "$OUT")/.assemble.XXXXXX")   # platform: 10.9 BSD mktemp requires a template
trap 'rm -rf "$tmp"' EXIT
A="$tmp/iTerm2.app/Contents"
mkdir -p "$A/MacOS" "$A/Resources/Model.momd" "$A/Frameworks"
cp "$EXE" "$A/MacOS/iTerm2" && chmod 755 "$A/MacOS/iTerm2"
cp "$HELPER" "$A/MacOS/restart-for-update" && chmod 755 "$A/MacOS/restart-for-update"
cp "$DECODER" "$A/Resources/image_decoder" && chmod 755 "$A/Resources/image_decoder"
cp "$SRC/OtherResources/image_decoder.sb" "$A/Resources/image_decoder.sb"
tail -n +2 "$RES/compiled.tsv" | while IFS="$TAB" read -r member dest kind bytes sha; do
  mkdir -p "$(dirname "$A/Resources/$dest")"
  cp "$COMPILED/$dest" "$A/Resources/$dest" || exit 1
done || die "a compiled resource is missing from $COMPILED"
tail -n +2 "$RES/app-resources.tsv" | while IFS="$TAB" read -r s d; do
  cp "$SRC/$s" "$A/Resources/$d" || exit 1
done || die "a listed source resource is missing from $SRC"
# spec: INGREDIENTS.md "Deviations" -- the icon is upstream's prebuilt AppIcon.icns, which the compiled MainMenu
#       nib names, and also iTerm2.icns, Info.plist's CFBundleIconFile; the catalog check stays, so an image
#       upstream adds to the catalog is refused rather than missing from the bundle
[ "$(ls "$SRC/Media.xcassets" | tr '\n' ' ')" = "AppIcon.appiconset Contents.json " ] \
  || die "the asset catalog holds more than AppIcon ($(ls "$SRC/Media.xcassets" | tr '\n' ' ')); this build carries only the app icon"
[ -s "$A/Resources/AppIcon.icns" ] || die "no AppIcon.icns among the compiled resources (compiled.tsv)"
cp "$A/Resources/AppIcon.icns" "$A/Resources/iTerm2.icns"
cp -R "$FW" "$A/Frameworks/ColorPicker.framework"
old_ifs=$IFS; IFS=:
for lib in $STAND_INS; do
  case "$(basename "$lib")" in (lib*.dylib) ;; (*) die "stand-in $lib is not a lib<name>.dylib" ;; esac
  cp "$lib" "$A/Frameworks/" && chmod 755 "$A/Frameworks/$(basename "$lib")" || die "stand-in $lib did not copy"
done
IFS=$old_ifs
chmod -R u+w,go-w "$A"
find "$A/Resources" -type f ! -name image_decoder -exec chmod 644 {} +

plist="$A/Info.plist"
# spec: BUILD.md "Resources and the bundle" -- Info.plist is edited with shipyard's pinned stevedore, whose
#       xml1 writes what 10.9's plutil writes, so the bundle is the same on every build host
SD=$(sh "$SHIPYARD_SCRIPTS/fetch_stevedore.sh") || die "the pinned stevedore did not fetch"
"$SD" plist xml1 "$SRC/plists/iTerm2.plist" > "$plist" || die "upstream's plists/iTerm2.plist did not read"
# spec: BUILD.md "Resources and the bundle" -- no SU* (Sparkle) key, whichever ones the upstream sets
"$SD" plist keys "$plist" > "$tmp/keys" || die "Info.plist's keys did not list"
for k in $(grep -E '^SU[A-Za-z]*$' "$tmp/keys"); do "$SD" plist remove "$plist" "$k" || die "$k did not remove"; done
if [ -n "$CANDIDATE" ]; then
  id=dev.mavergreen.iterm2.candidate; name="Mavericks iTerm2 Candidate"; short=$CANDIDATE; key=0
else
  id=dev.mavergreen.iterm2.app; name="Mavericks iTerm2"; short=$VERSION
fi
set_string() { "$SD" plist set "$plist" "$1" string "$2" || die "Info.plist's $1 did not set"; }
set_string CFBundleIdentifier "$id"
set_string CFBundleName "$name"
set_string CFBundleDisplayName "$name"
set_string CFBundleExecutable iTerm2
set_string CFBundleShortVersionString "$short"
set_string CFBundleVersion "$key"
set_string CFBundleGetInfoString "$name $short"
set_string LSMinimumSystemVersion 10.9
printf 'APPLITRM' > "$A/PkgInfo"

sh "$REPO_ROOT/build/check-bundle.sh" ${CANDIDATE:+--candidate} "$tmp/iTerm2.app" "$SRC" "$RES" >&2 || die "the assembled bundle failed check-bundle.sh"
mv "$tmp/iTerm2.app" "$OUT"
echo "$OUT"
