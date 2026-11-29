#!/bin/sh
# platform: macOS-only -- assembles with plutil, and builds stand-in Mach-O files with clang22.
# spec: BUILD.md "Resources and the bundle" -- the app is assembled only from explicit inputs: exactly the 39 compiled resources the
#       release manifest measured, the listed source resources, rebuilt code and the rebuilt ColorPicker;
#       build/check-bundle.sh refuses a bundle with a missing or stale nib, a missing model, a misplaced
#       or non-executable image_decoder, no sandbox profile, a bad Info.plist, an extra executable, any
#       Growl/NMSSH/Sparkle trace, or the prebuilt ColorPicker; an asset catalog with more than AppIcon
#       is refused rather than dropped.
set -eu
REPO_ROOT=$(CDPATH= cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d "${TMPDIR:-/tmp}/iterm-bundle-test.XXXXXX")
trap '[ -n "${KEEP:-}" ] || rm -rf "$T"' EXIT
T=$(CDPATH= cd "$T" && pwd -P)
fails=0
fail() { echo "FAIL: $*" >&2; fails=$((fails + 1)); }
. "$REPO_ROOT/build/msc.sh"
R="$REPO_ROOT/resources"

[ "$(head -1 "$R/compiled.tsv")" = "$(printf 'member\tdestination\tkind\tbytes\tsha256')" ] || fail "compiled.tsv header"
[ "$(tail -n +2 "$R/compiled.tsv" | wc -l | tr -d ' ')" = 39 ] || fail "compiled.tsv does not list 39 members"
tail -n +2 "$R/compiled.tsv" | grep -q '^AppIcon\.icns	AppIcon\.icns	file	' || fail "no AppIcon.icns: the icon is upstream's, prebuilt"
[ "$(tail -n +2 "$R/compiled.tsv" | grep -c '\.nib	')" = 36 ] || fail "compiled.tsv does not list 36 nibs"
tail -n +2 "$R/compiled.tsv" | grep -q '^Model\.momd/Model\.mom	Model\.momd/Model\.mom	file	' || fail "no Model.mom"
tail -n +2 "$R/compiled.tsv" | grep -q '^Model\.momd/VersionInfo\.plist	' || fail "no model VersionInfo.plist"
tail -n +2 "$R/compiled.tsv" | awk -F'\t' '$1 != $2 || $3 != "file" || $5 !~ /^[0-9a-f]{64}$/' | grep -q . \
  && fail "a compiled.tsv row is not member=destination, kind file, a SHA-256"
tail -n +2 "$R/compiled.tsv" | cut -f1 | grep -E '^(\.\.|/)|MacOS|Frameworks|Sparkle|Growl|NMSSH|\.app/|\.framework/' \
  && fail "compiled.tsv selects a member outside the app's own resources"
grep -q 'ColorPicker\|Demo\|\.xib	' "$R/app-resources.tsv" && fail "app-resources.tsv lists a ColorPicker, demo or XIB input"
grep -qi 'growl\|sparkle\|dsa_pub' "$R/app-resources.tsv" && fail "app-resources.tsv lists an updater or Growl resource"

v() { sed -n "s/^$2=//p" "$REPO_ROOT/components/$1/version"; }
sh "$SHIPYARD_SCRIPTS/fetch_pinned_source.sh" "$(v iterm2 REPO)" "$(v iterm2 DIGEST)" "$(v iterm2 SHA256)" "$T/src" 2>/dev/null \
  || { echo "bundle-inputs-test: the pinned source did not fetch" >&2; exit 1; }
. "$SHIPYARD_SCRIPTS/mavericks_fetch.sh"
CACHE=${MAVERICKS_SOURCE_CACHE:-$HOME/Library/Caches/mavericks-sources}; mkdir -p "$CACHE"
zip="iTerm2-resources-$(v iterm2-resources VERSION)-$(v iterm2-resources SHA256).zip"
shipyard_fetch_verified "$(v iterm2-resources URL)" "$(v iterm2-resources SHA256)" "$CACHE" "$zip" 2>/dev/null \
  || { echo "bundle-inputs-test: the resource ZIP did not fetch" >&2; exit 1; }
mkdir -p "$T/zip" "$T/compiled"
(cd "$T/zip" && unzip -q "$CACHE/$zip" 'iTerm.app/Contents/Resources/*.nib' 'iTerm.app/Contents/Resources/Model.momd/*' \
  'iTerm.app/Contents/Resources/AppIcon.icns')
cp -R "$T/zip/iTerm.app/Contents/Resources/." "$T/compiled/"
for c in /usr/local/mavergreen/clang22/bin/clang /usr/local/mavergreen/clang22-cross/bin/clang; do
  [ -x "$c" ] && CLANG22=$c && break
done
[ -n "${CLANG22:-}" ] || { echo "bundle-inputs-test: SKIP: no clang22 installed (the 10.9 acceptance guest has none)"; exit 77; }
printf 'int main(void) { return 0; }\n' > "$T/main.c"
"$CLANG22" -o "$T/iTerm2" "$T/main.c"
"$CLANG22" -o "$T/image_decoder" "$T/main.c"
"$CLANG22" -o "$T/restart-for-update" "$T/main.c"
mkdir -p "$T/fw/ColorPicker.framework/Versions/A/Resources"
printf 'int cpk(void) { return 1; }\n' > "$T/cpk.c"
"$CLANG22" -dynamiclib -install_name @rpath/ColorPicker.framework/Versions/A/ColorPicker \
  -o "$T/fw/ColorPicker.framework/Versions/A/ColorPicker" "$T/cpk.c"
(cd "$T/fw/ColorPicker.framework" && ln -s A Versions/Current && ln -s Versions/Current/ColorPicker ColorPicker \
  && ln -s Versions/Current/Resources Resources)

assemble() { # OUT -- assemble a bundle from the inputs above
  sh "$REPO_ROOT/build/assemble-bundle.sh" "$1" "$T/src" "$T/compiled" "$T/iTerm2" "$T/image_decoder" \
    "$T/fw/ColorPicker.framework" 3.2.9-mavericks.1 "$T/restart-for-update" "$R" >"$T/log" 2>&1
}
check() { sh "$REPO_ROOT/build/check-bundle.sh" "$1" "$T/src" "${2:-$R}" >"$T/log" 2>&1; }
logged() { tr '\n' ' ' < "$T/log" | tr -s ' ' | grep -q -- "$1"; }

if assemble "$T/good/iTerm2.app"; then
  A="$T/good/iTerm2.app/Contents"
  check "$T/good/iTerm2.app" || { cat "$T/log" >&2; fail "check-bundle refused the assembled bundle"; }
  [ "$(cd "$A/Resources" && ls *.nib | wc -l | tr -d ' ')" = 36 ] || fail "the bundle does not hold 36 nibs"
  [ -f "$A/Resources/Model.momd/Model.mom" ] || fail "no Model.mom in the bundle"
  # spec: INGREDIENTS.md "Deviations" -- the app icon is upstream's prebuilt AppIcon.icns, under both names
  cmp -s "$A/Resources/iTerm2.icns" "$T/compiled/AppIcon.icns" || fail "iTerm2.icns is not upstream's AppIcon.icns"
  cmp -s "$A/Resources/AppIcon.icns" "$T/compiled/AppIcon.icns" || fail "AppIcon.icns is not upstream's"
  [ "$(ls -l "$A/Resources/image_decoder" | cut -c1-10)" = -rwxr-xr-x ] || fail "image_decoder is not 0755"
  [ -f "$A/Resources/image_decoder.sb" ] || fail "no image_decoder.sb"
  [ ! -e "$A/MacOS/image_decoder" ] || fail "image_decoder is in MacOS"
  [ "$(ls "$A/Frameworks")" = ColorPicker.framework ] || fail "Frameworks is not exactly ColorPicker.framework"
  [ "$(ls "$A/MacOS" | tr '\n' ' ')" = 'iTerm2 restart-for-update ' ] || fail "MacOS is not exactly iTerm2 and restart-for-update"
  [ "$(ls -l "$A/MacOS/restart-for-update" | cut -c1-10)" = -rwxr-xr-x ] || fail "restart-for-update is not 0755"
  p() { plutil -extract "$1" xml1 -o - "$A/Info.plist" 2>/dev/null | sed -n 's:.*<string>\(.*\)</string>.*:\1:p'; }
  [ "$(p CFBundleIdentifier)" = dev.mavergreen.iterm2.app ] || fail "CFBundleIdentifier"
  [ "$(p CFBundleDisplayName)" = "Mavericks iTerm2" ] || fail "CFBundleDisplayName"
  [ "$(p CFBundleExecutable)" = iTerm2 ] || fail "CFBundleExecutable"
  [ "$(p CFBundleShortVersionString)" = 3.2.9-mavericks.1 ] || fail "CFBundleShortVersionString"
  [ "$(p CFBundleVersion)" = 3.2.9.1 ] || fail "CFBundleVersion is not the comparison key"
  [ "$(p LSMinimumSystemVersion)" = 10.9 ] || fail "LSMinimumSystemVersion"
  [ "$(p NSMainNibFile)" = MainMenu ] && [ "$(p NSPrincipalClass)" = iTermApplication ] \
    && [ "$(p OSAScriptingDefinition)" = iTerm2.sdef ] || fail "an upstream Info.plist field was lost"
  plutil -convert xml1 -o - "$A/Info.plist" | grep -q '<key>SU' && fail "an SU* key is in Info.plist"
  [ "$(cat "$A/PkgInfo")" = APPLITRM ] || fail "PkgInfo"
  [ "$(sed -n '$=' "$R/app-resources.tsv")" -gt 1 ] && tail -n +2 "$R/app-resources.tsv" | while IFS="$(printf '\t')" read -r s d; do
    cmp -s "$T/src/$s" "$A/Resources/$d" || { echo "x"; break; }
  done | grep -q x && fail "a listed source resource is missing or differs"
  ls "$A/Resources" | grep -qiE '\.xib$|dsa_pub|growl|xcassets' && fail "a source-only or dropped resource was copied"

  bad() { # NAME MUTATION... -- copy the good bundle, mutate it, and expect check-bundle to refuse it
    name=$1; shift
    rm -rf "$T/bad"; mkdir -p "$T/bad"; cp -R "$T/good/iTerm2.app" "$T/bad/iTerm2.app"
    B="$T/bad/iTerm2.app/Contents"
    eval "$*"
    if check "$T/bad/iTerm2.app"; then fail "check-bundle accepted: $name"; else echo "  refused $name: $(grep -v refused "$T/log" | head -1 | cut -c1-150)"; fi
    unset OTOOL
  }
  bad missing-nib 'rm "$B/Resources/MainMenu.nib"'
  bad stale-nib 'printf x >> "$B/Resources/AboutWindow.nib"'
  bad missing-model 'rm "$B/Resources/Model.momd/Model.mom"'
  bad missing-model-version 'rm "$B/Resources/Model.momd/VersionInfo.plist"'
  bad decoder-mode 'chmod 644 "$B/Resources/image_decoder"'
  bad missing-restart-helper 'rm "$B/MacOS/restart-for-update"'
  bad decoder-in-macos 'mv "$B/Resources/image_decoder" "$B/MacOS/image_decoder"'
  bad no-sandbox 'rm "$B/Resources/image_decoder.sb"'
  bad no-icon 'rm "$B/Resources/iTerm2.icns"'
  bad wrong-bundle-id 'plutil -replace CFBundleIdentifier -string com.googlecode.iterm2 "$B/Info.plist"'
  bad sparkle-key 'plutil -insert SUFeedURL -string https://example.invalid "$B/Info.plist"'
  bad no-floor 'plutil -remove LSMinimumSystemVersion "$B/Info.plist"'
  bad extra-executable 'cp "$T/iTerm2" "$B/Resources/helper"'
  bad growl-framework 'mkdir -p "$B/Frameworks/Growl.framework"'
  bad sparkle-framework 'mkdir -p "$B/Frameworks/Sparkle.framework"'
  bad prebuilt-colorpicker 'cp "$T/src/ColorPicker/ColorPicker.framework/Versions/A/ColorPicker" "$B/Frameworks/ColorPicker.framework/Versions/A/ColorPicker"'
  bad growl-ticket 'touch "$B/Resources/Growl Registration Ticket.growlRegDict"'
  mkdir -p "$T/g"; "$CLANG22" -dynamiclib -install_name @executable_path/../Frameworks/Growl.framework/Versions/A/Growl -o "$T/g/libGrowl.dylib" "$T/cpk.c"
  printf 'int cpk(void);\nint main(void) { return cpk(); }\n' > "$T/usecpk.c"
  bad links-growl '"$CLANG22" -o "$B/MacOS/iTerm2" "$T/usecpk.c" "$T/g/libGrowl.dylib"'
  bad otool-fails 'export OTOOL=/usr/bin/false'
  printf 'extern int NMSSHSessionConnect(void);\nint main(void) { return NMSSHSessionConnect(); }\n' > "$T/usenmssh.c"
  bad references-nmssh '"$CLANG22" -o "$B/MacOS/iTerm2" "$T/usenmssh.c" -Wl,-U,_NMSSHSessionConnect'
  bad absolute-rpath '"$CLANG22" -o "$B/MacOS/iTerm2" "$T/main.c" -Wl,-rpath,@executable_path/../Frameworks -Wl,-rpath,/private/tmp/mm-build/iterm2'
else
  cat "$T/log" >&2; fail "assemble-bundle.sh failed on the pinned inputs"
fi

grep -o '"xib": "[^"]*", "xib_sha256": "[0-9a-f]*", "nib": "[^"]*", "nib_sha256": "[0-9a-f]*"' "$R/source-contract.json" \
  | sed 's/"xib": "\([^"]*\)", "xib_sha256": "\([0-9a-f]*\)", "nib": "\([^"]*\)", "nib_sha256": "\([0-9a-f]*\)"/\1|\2|\3|\4/' \
  > "$T/pairs"
[ "$(wc -l < "$T/pairs" | tr -d ' ')" = 35 ] || fail "source-contract.json does not pair 35 XIBs"
while IFS='|' read -r x xs n ns; do
  [ "$(shasum -a 256 "$T/src/$x" | cut -d' ' -f1)" = "$xs" ] || echo "contract: $x is not at its recorded SHA-256"
  [ "$(awk -F'\t' -v n="$n" '$1 == n { print $5 }' "$R/compiled.tsv")" = "$ns" ] || echo "contract: $n differs from compiled.tsv"
done < "$T/pairs" > "$T/contract"
[ ! -s "$T/contract" ] || { cat "$T/contract" >&2; fail "source-contract.json disagrees with the source or compiled.tsv"; }
grep -q '"unproven"' "$R/source-contract.json" || fail "source-contract.json does not state what is unproven"

# spec: INGREDIENTS.md "Deviations" -- the icon is not made from the asset catalog's PNGs
cp -R "$T/src" "$T/src3"
for f in "$T/src3/Media.xcassets/AppIcon.appiconset/"icon_*.png; do echo junk > "$f"; done
if sh "$REPO_ROOT/build/assemble-bundle.sh" "$T/prebuilt/iTerm2.app" "$T/src3" "$T/compiled" "$T/iTerm2" \
     "$T/image_decoder" "$T/fw/ColorPicker.framework" 3.2.9-mavericks.1 "$T/restart-for-update" "$R" >"$T/log" 2>&1; then
  cmp -s "$T/prebuilt/iTerm2.app/Contents/Resources/iTerm2.icns" "$T/compiled/AppIcon.icns" \
    || fail "prebuilt_icon: iTerm2.icns is not upstream's"
else
  cat "$T/log" >&2; fail "prebuilt_icon: assembly read the catalog's PNGs"
fi

cp -R "$T/src" "$T/src2"
mkdir -p "$T/src2/Media.xcassets/Extra.imageset"; echo '{}' > "$T/src2/Media.xcassets/Extra.imageset/Contents.json"
if sh "$REPO_ROOT/build/assemble-bundle.sh" "$T/catalog/iTerm2.app" "$T/src2" "$T/compiled" "$T/iTerm2" \
     "$T/image_decoder" "$T/fw/ColorPicker.framework" 3.2.9-mavericks.1 "$T/restart-for-update" "$R" >"$T/log" 2>&1; then
  fail "an asset catalog with Extra.imageset was accepted"
fi
logged 'Extra.imageset' || fail "the catalog refusal does not name Extra.imageset"
[ ! -e "$T/catalog/iTerm2.app" ] || fail "a refused assembly left a bundle behind"

# spec: BUILD.md "Resources and the bundle" -- the bundle is judged by the manifests the inputs name, so a
#       candidate's bundle is judged by its own: a member only another manifest lists is missing
if [ -d "$T/good/iTerm2.app" ]; then
  mkdir -p "$T/otherres"; cp "$R/app-resources.tsv" "$T/otherres/"; cp "$R/compiled.tsv" "$T/otherres/"
  printf 'Elsewhere.nib\tElsewhere.nib\tfile\t1\t%064d\n' 0 >> "$T/otherres/compiled.tsv"
  check "$T/good/iTerm2.app" "$T/otherres" && fail "check_reads_given_manifests: a bundle without Elsewhere.nib passed"
  logged 'Elsewhere.nib' || fail "check_reads_given_manifests: the refusal does not name Elsewhere.nib"
fi

# spec: BUILD.md "Resources and the bundle" -- no SU* key, whichever ones the upstream sets: 3.2.9's own plist
#       sets SUFeedURL and others (the good bundle above already holds none), and one it does not set is
#       dropped too
plutil -convert xml1 -o - "$T/src/plists/iTerm2.plist" | grep -q '<key>SUFeedURL</key>' \
  || fail "assemble_drops_every_su_key: the pinned plist no longer sets SUFeedURL, so the good bundle proves nothing"
plutil -insert SUEnableAutomaticChecks -bool true "$T/src/plists/iTerm2.plist"
plutil -insert SUScheduledCheckInterval -integer 86400 "$T/src/plists/iTerm2.plist"
if assemble "$T/su/iTerm2.app"; then
  plutil -convert xml1 -o - "$T/su/iTerm2.app/Contents/Info.plist" | grep -q '<key>SU' && fail "assemble_drops_every_su_key: an SU* key is left"
else
  fail "assemble_drops_every_su_key: $(grep -v refused "$T/log" | head -1)"
fi
# spec: BUILD.md "Resources and the bundle" -- a Recaulk stand-in dylib the app loads (3.2.9's
#       libRecaulkAppKit.dylib, @rpath/lib<name>.dylib) is the tenth argument's list, carried in Frameworks;
#       check-bundle accepts in Frameworks exactly the ones the executable loads
mkdir -p "$T/si"
printf 'int cpk(void);\nint main(void) { return cpk(); }\n' > "$T/usecpk.c"
"$CLANG22" -dynamiclib -install_name @rpath/libRecaulkAppKit.dylib -o "$T/si/libRecaulkAppKit.dylib" "$T/cpk.c"
"$CLANG22" -o "$T/si/iTerm2" "$T/usecpk.c" "$T/si/libRecaulkAppKit.dylib" -Wl,-rpath,@executable_path/../Frameworks
if sh "$REPO_ROOT/build/assemble-bundle.sh" "$T/si/iTerm2.app" "$T/src" "$T/compiled" "$T/si/iTerm2" "$T/image_decoder" \
     "$T/fw/ColorPicker.framework" 3.2.9-mavericks.1 "$T/restart-for-update" "$R" "$T/si/libRecaulkAppKit.dylib" >"$T/log" 2>&1; then
  S="$T/si/iTerm2.app/Contents"
  [ "$(ls "$S/Frameworks" | tr '\n' ' ')" = 'ColorPicker.framework libRecaulkAppKit.dylib ' ] \
    || fail "assemble_carries_stand_ins: Frameworks is $(ls "$S/Frameworks" | tr '\n' ' ')"
  cp -R "$T/si/iTerm2.app" "$T/si/missing.app" && rm -f "$T/si/missing.app/Contents/Frameworks/libRecaulkAppKit.dylib"
  check "$T/si/missing.app" && fail "check_stand_ins: a bundle without the libRecaulkAppKit.dylib its executable loads passed"
  logged 'libRecaulkAppKit.dylib' || fail "check_stand_ins: the refusal does not name libRecaulkAppKit.dylib"
else
  cat "$T/log" >&2; fail "assemble_carries_stand_ins: assemble-bundle.sh refused a stand-in dylib"
fi
# spec: BUILD.md "Resources and the bundle" -- a bundled library loads only the system's libraries and the
#       bundle's own: one that loads a build host's path launches there and nowhere else
mkdir -p "$T/si/dep"
printf 'int dep(void) { return 2; }\n' > "$T/si/dep/dep.c"
printf 'int dep(void);\nint cpk(void) { return dep(); }\n' > "$T/si/dep/usedep.c"
"$CLANG22" -dynamiclib -install_name "$T/si/dep/libDep.dylib" -o "$T/si/dep/libDep.dylib" "$T/si/dep/dep.c"
"$CLANG22" -dynamiclib -install_name @rpath/libRecaulkAppKit.dylib -o "$T/si/dep/libRecaulkAppKit.dylib" "$T/si/dep/usedep.c" "$T/si/dep/libDep.dylib"
if sh "$REPO_ROOT/build/assemble-bundle.sh" "$T/si/hostpath.app" "$T/src" "$T/compiled" "$T/si/iTerm2" "$T/image_decoder" \
     "$T/fw/ColorPicker.framework" 3.2.9-mavericks.1 "$T/restart-for-update" "$R" "$T/si/dep/libRecaulkAppKit.dylib" >"$T/log" 2>&1; then
  fail "check_load_paths: a bundled library that loads $T/si/dep/libDep.dylib passed"
else
  logged 'libDep.dylib' || fail "check_load_paths: the refusal does not name libDep.dylib"
fi
if [ -d "$T/good/iTerm2.app" ]; then
  cp -R "$T/good/iTerm2.app" "$T/si/extra.app" && cp "$T/si/libRecaulkAppKit.dylib" "$T/si/extra.app/Contents/Frameworks/"
  check "$T/si/extra.app" && fail "check_stand_ins: a dylib in Frameworks that the executable does not load passed"
fi

# spec: BUILD.md "Identity and coexistence" -- a candidate build has its own identity, so running it never
#       touches the installed app's preferences, support directory or Crash Reporter identity
if sh "$REPO_ROOT/build/assemble-bundle.sh" --candidate 3.2.9-candidate.0123456789ab "$T/cand/iTerm2.app" "$T/src" "$T/compiled" \
     "$T/iTerm2" "$T/image_decoder" "$T/fw/ColorPicker.framework" 3.2.9-mavericks.1 "$T/restart-for-update" "$R" >"$T/log" 2>&1; then
  cp_() { plutil -extract "$1" xml1 -o - "$T/cand/iTerm2.app/Contents/Info.plist" 2>/dev/null | sed -n 's:.*<string>\(.*\)</string>.*:\1:p'; }
  [ "$(cp_ CFBundleIdentifier)" = dev.mavergreen.iterm2.candidate ] || fail "candidate_identity: CFBundleIdentifier is '$(cp_ CFBundleIdentifier)'"
  [ "$(cp_ CFBundleName)" = "Mavericks iTerm2 Candidate" ] && [ "$(cp_ CFBundleDisplayName)" = "Mavericks iTerm2 Candidate" ] \
    || fail "candidate_identity: CFBundleName/CFBundleDisplayName are '$(cp_ CFBundleName)'/'$(cp_ CFBundleDisplayName)'"
  [ "$(cp_ CFBundleShortVersionString)" = 3.2.9-candidate.0123456789ab ] || fail "candidate_identity: CFBundleShortVersionString"
  [ "$(cp_ CFBundleVersion)" = 0 ] || fail "candidate_identity: CFBundleVersion is '$(cp_ CFBundleVersion)'"
  [ "$(cp_ CFBundleGetInfoString)" = "Mavericks iTerm2 Candidate 3.2.9-candidate.0123456789ab" ] || fail "candidate_identity: CFBundleGetInfoString"
  sh "$REPO_ROOT/build/check-bundle.sh" --candidate "$T/cand/iTerm2.app" "$T/src" "$R" >"$T/log" 2>&1 \
    || fail "candidate_identity: check-bundle --candidate refused it: $(head -1 "$T/log")"
  check "$T/cand/iTerm2.app" && fail "candidate_identity: the shipping check-bundle accepted a candidate bundle"
else
  fail "candidate_identity: assemble --candidate failed: $(head -1 "$T/log")"
fi
for bad in 3.2.9-mavericks.1 3.2.9-candidate.xyz 3.2.9-candidate.0123456789abc; do
  if sh "$REPO_ROOT/build/assemble-bundle.sh" --candidate "$bad" "$T/cand-$bad/iTerm2.app" "$T/src" "$T/compiled" "$T/iTerm2" \
       "$T/image_decoder" "$T/fw/ColorPicker.framework" 3.2.9-mavericks.1 "$T/restart-for-update" "$R" >"$T/log" 2>&1; then
    fail "candidate_version_refused: --candidate $bad was accepted"
  fi
done

[ "$fails" -eq 0 ] || { echo "bundle-inputs-test: $fails failure(s)" >&2; exit 1; }
echo "bundle-inputs-test: OK"
