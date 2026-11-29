#!/bin/sh
# platform: macOS-only -- configures a CMake fixture with the host's clang for Objective-C.
# spec: BUILD.md "Targets" -- cmake/ITermTargets.cmake turns the exported source lists into the four production
#       targets with the pinned Deployment settings, per target: iTerm2Shared without ARC and with
#       sources/iTerm2.pch, SSKeychain with ARC and its own prefix header, image_decoder with ARC,
#       in-tree targets linked directly, APR from the pinned SDK's dylib (never a .tbd), the SDK
#       metadata overlay only on the targets that opt in, the Core Data model never compiled, and an
#       unknown setting or exported variable refused rather than dropped.
set -eu
REPO_ROOT=$(CDPATH= cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d "${TMPDIR:-/tmp}/iterm-targets-test.XXXXXX")
trap '[ -n "${KEEP:-}" ] || rm -rf "$T"' EXIT
T=$(CDPATH= cd "$T" && pwd -P)
fails=0
fail() { echo "FAIL: $*" >&2; fails=$((fails + 1)); }
CMAKE=${SHIPYARD_CMAKE:-/usr/local/mavergreen/bin/shipyard-cmake}
[ -x "$CMAKE" ] || { echo "target-settings-test: SKIP: no shipyard-cmake at $CMAKE (the 10.9 acceptance guest has none)"; exit 77; }

S="$T/src"; SDK="$T/sdk"
mkdir -p "$S/sources" "$S/ThirdParty/SSKeychain" "$S/image_decoder" "$S/Model.xcdatamodeld" "$SDK/usr/lib"
for f in sources/main.m sources/iTermApplication.m sources/Shared.m sources/vt100.c \
         ThirdParty/SSKeychain/SSKeychain.m image_decoder/image_decoder.m; do : > "$S/$f"; done
mkdir -p "$T/product"; : > "$T/product/SUUpdater.m"; : > "$T/product/iTermFamilyVersion.m"; : > "$T/product/iTermFamilyUpdaterPreferences.m"
: > "$S/sources/iTerm2.pch"; : > "$S/ThirdParty/SSKeychain/SSKeychain-Prefix.pch"
for l in aprutil-1 icucore ncurses; do : > "$SDK/usr/lib/lib$l.dylib"; done
: > "$SDK/usr/lib/libaprutil-1.tbd"
mkdir -p "$T/patches"
cat > "$T/sources.cmake" <<'EOF'
set(ITERM2_SOURCES [[sources/main.m]] [[sources/iTermApplication.m]])
set(ITERM2_SHARED_SOURCES [[sources/Shared.m]] [[sources/vt100.c]])
set(ITERM2_SHARED_MODELS [[Model.xcdatamodeld]])
set(ITERM2_SHARED_INCLUDE_DIRS [[sources]])
set(ITERM2_SHARED_PUBLIC_HEADERS)
set(SSKEYCHAIN_SOURCES [[ThirdParty/SSKeychain/SSKeychain.m]])
set(IMAGE_DECODER_SOURCES [[image_decoder/image_decoder.m]])
set(IMAGE_DECODER_RESOURCES)
EOF

fixture() { # EXTRA-CMAKE -- configure the fixture project; the report is $T/b/report.txt
  rm -rf "$T/p" "$T/b"; mkdir -p "$T/p"
  cat > "$T/p/CMakeLists.txt" <<EOF
cmake_minimum_required(VERSION 3.25)
project(fixture LANGUAGES C OBJC)
function(mavericks_target_sdk_metadata)
  cmake_parse_arguments(A "" "TARGET;SDK;RECIPES;OUTPUT_DIR" "IDS" \${ARGN})
  set_property(GLOBAL APPEND PROPERTY FIXTURE_METADATA "\${A_TARGET}:\${A_IDS}:\${A_SDK}")
endfunction()
set(ITERM_TARGETS_FILE "\${TABLE}")
include("$REPO_ROOT/cmake/ITermTargets.cmake")
$1
iterm_add_targets(SOURCES_FILE "$T/sources.cmake" SOURCE_DIR "$S" SDK "$SDK"
                  RECIPES "$T/recipes.json" METADATA_DIR "\${CMAKE_BINARY_DIR}/sdk-metadata"
                  UPDATER_BUNDLE_ID dev.example.iterm2.updater RELEASES_URL https://example.invalid/iterm2/releases
                  PRODUCT_DIR "$T/product" PATCH_DIR "$T/patches")
set(r "")
foreach(t iTerm2 iTerm2Shared SSKeychain image_decoder)
  foreach(p TYPE SOURCES COMPILE_OPTIONS INCLUDE_DIRECTORIES LINK_LIBRARIES LINK_OPTIONS MANUALLY_ADDED_DEPENDENCIES COMPILE_DEFINITIONS)
    get_target_property(v \${t} \${p})
    string(APPEND r "\${t} \${p} \${v}\n")
  endforeach()
endforeach()
get_property(m GLOBAL PROPERTY FIXTURE_METADATA)
string(APPEND r "METADATA \${m}\n")
file(WRITE "\${CMAKE_BINARY_DIR}/report.txt" "\${r}")
EOF
  "$CMAKE" -S "$T/p" -B "$T/b" -DCMAKE_C_COMPILER=/usr/bin/clang -DCMAKE_OBJC_COMPILER=/usr/bin/clang \
    -DTABLE="${TABLE:-$REPO_ROOT/cmake/targets/3.0.15.cmake}" \
    >"$T/log" 2>&1
}
has() { grep -qF -- "$1 $2 " "$T/b/report.txt" && grep -F -- "$1 $2 " "$T/b/report.txt" | grep -qF -- "$3"; }
hasnt() { ! grep -F -- "$1 $2 " "$T/b/report.txt" | grep -qF -- "$3"; }

if fixture ''; then
  [ -z "${KEEP:-}" ] || cp "$T/b/report.txt" "$T/report-ok.txt"
  has iTerm2 TYPE EXECUTABLE || fail "iTerm2 is an executable"
  has iTerm2Shared TYPE STATIC_LIBRARY || fail "iTerm2Shared is a static library"
  has SSKeychain TYPE STATIC_LIBRARY || fail "SSKeychain is a static library"
  has image_decoder TYPE EXECUTABLE || fail "image_decoder is an executable"
  has iTerm2 SOURCES "$S/sources/main.m;$S/sources/iTermApplication.m;$T/product/SUUpdater.m;$T/product/iTermFamilyVersion.m" || fail "iTerm2's sources (with the SUUpdater nib shim)"
  has iTerm2Shared COMPILE_DEFINITIONS 'ITERM_UPDATER_BUNDLE_ID="dev.example.iterm2.updater"' \
    || fail "iTerm2Shared, which compiles iTermApplicationDelegate.m, lacks ITERM_UPDATER_BUNDLE_ID"
  has iTerm2Shared COMPILE_DEFINITIONS 'ITERM_RELEASES_URL="https://example.invalid/iterm2/releases"' \
    || fail "iTerm2Shared lacks ITERM_RELEASES_URL"
  has iTerm2Shared SOURCES "$S/sources/Shared.m;$S/sources/vt100.c;$T/product/iTermFamilyUpdaterPreferences.m" || fail "iTerm2Shared's sources (with the updater preferences)"
  hasnt iTerm2Shared SOURCES xcdatamodeld || fail "the Core Data model is compiled"
  has SSKeychain SOURCES "$S/ThirdParty/SSKeychain/SSKeychain.m" || fail "SSKeychain's sources"
  has image_decoder SOURCES "$S/image_decoder/image_decoder.m" || fail "image_decoder's sources"
  hasnt iTerm2Shared COMPILE_OPTIONS -fobjc-arc || fail "iTerm2Shared has ARC"
  has iTerm2Shared COMPILE_OPTIONS "-include $S/sources/iTerm2.pch" || fail "iTerm2Shared's prefix header"
  has SSKeychain COMPILE_OPTIONS -fobjc-arc || fail "SSKeychain lacks ARC"
  has SSKeychain COMPILE_OPTIONS "-include $S/ThirdParty/SSKeychain/SSKeychain-Prefix.pch" || fail "SSKeychain's prefix header"
  has image_decoder COMPILE_OPTIONS -fobjc-arc || fail "image_decoder lacks ARC"
  hasnt iTerm2 COMPILE_OPTIONS -fobjc-arc || fail "iTerm2 has ARC"
  hasnt iTerm2 COMPILE_OPTIONS -include || fail "iTerm2 has a prefix header"
  # spec: BUILD.md "Targets" -- optimized as upstream's Deployment build: the app -O3, the others Xcode's default -Os
  has iTerm2 COMPILE_OPTIONS -O3 || fail "iTerm2 is not -O3, as upstream's Deployment"
  for t in iTerm2Shared SSKeychain image_decoder; do
    has $t COMPILE_OPTIONS -Os || fail "$t is not -Os, Xcode's default in upstream's Deployment"
  done
  for t in iTerm2 iTerm2Shared SSKeychain image_decoder; do
    has $t COMPILE_OPTIONS "-ffile-prefix-map=$S=." || fail "$t compiles the build host's source path into its __FILE__ strings"
  done
  has iTerm2 INCLUDE_DIRECTORIES "$S;$S/ThirdParty" || fail "iTerm2's header search paths"
  has iTerm2Shared INCLUDE_DIRECTORIES "$S/sources" || fail "iTerm2Shared's exported include dirs"
  has iTerm2 LINK_LIBRARIES iTerm2Shared || fail "iTerm2 links iTerm2Shared directly"
  has iTerm2Shared LINK_LIBRARIES SSKeychain || fail "iTerm2Shared links SSKeychain directly"
  has iTerm2 MANUALLY_ADDED_DEPENDENCIES image_decoder || fail "iTerm2 depends on image_decoder"
  has image_decoder LINK_LIBRARIES "$SDK/usr/lib/libaprutil-1.dylib" || fail "image_decoder links the SDK's APR dylib"
  has iTerm2 LINK_LIBRARIES "$SDK/usr/lib/libaprutil-1.dylib" || fail "iTerm2 links the SDK's APR dylib"
  ! grep -q '\.tbd' "$T/b/report.txt" || fail "a .tbd is linked"
  has iTerm2 LINK_OPTIONS -ObjC || fail "iTerm2 links with -ObjC"
  for k in CLASS METACLASS; do
    has iTerm2 LINK_OPTIONS "-Wl,-U,_OBJC_${k}_\$_NSTitlebarAccessoryViewController" \
      || fail "iTerm2 does not allow the 10.10 $k NSTitlebarAccessoryViewController undefined"
  done
  hasnt iTerm2Shared LINK_OPTIONS -Wl,-U || fail "a static library gets -U"
  for fw in Growl NMSSH Sparkle; do
    ! grep -q "$fw" "$T/b/report.txt" || fail "$fw is still linked"
  done
  grep -q "^METADATA .*iTerm2Shared:foundation-array-generics-v2;[^:]*:$SDK" "$T/b/report.txt" \
    || fail "iTerm2Shared does not get the SDK metadata overlay"
  grep -q "^METADATA .*image_decoder:foundation-array-generics-v2;[^:]*:$SDK" "$T/b/report.txt" \
    || fail "image_decoder does not get the SDK metadata overlay"
  ! grep -q '^METADATA .*SSKeychain' "$T/b/report.txt" || fail "SSKeychain gets the overlay without opting in"
else
  cat "$T/log" >&2; fail "the fixture did not configure"
fi

# spec: BUILD.md "Targets" -- CLANG_ENABLE_OBJC_WEAK and CLANG_CXX_LANGUAGE_STANDARD, where a row sets them
if fixture 'list(APPEND ITERM_ROW_iTerm2Shared OBJC_WEAK ON CXX_STANDARD gnu++11)'; then
  has iTerm2Shared COMPILE_OPTIONS -fobjc-weak || fail "row_objc_weak: iTerm2Shared lacks -fobjc-weak"
  has iTerm2Shared COMPILE_OPTIONS -std=gnu++11 || fail "row_cxx_standard: iTerm2Shared lacks -std=gnu++11"
  hasnt SSKeychain COMPILE_OPTIONS -fobjc-weak || fail "row_objc_weak: SSKeychain got -fobjc-weak without its row asking"
else
  tail -5 "$T/log" >&2; fail "row_objc_weak: the fixture did not configure"
fi
fixture 'list(APPEND ITERM_ROW_iTerm2Shared CXX_STANDARD "gnu++11 -O0")' && fail "row_cxx_standard_validated: accepted" \
  || grep -q 'CXX_STANDARD' "$T/log" || fail "row_cxx_standard_validated: the refusal does not name CXX_STANDARD"
# spec: BUILD.md "Targets" -- with no targets table named, nothing is assumed
(TABLE=/nonexistent/targets.cmake fixture '') && fail "missing_table_refused: accepted" \
  || grep -q 'ITERM_TARGETS_FILE' "$T/log" || fail "missing_table_refused: the refusal does not name ITERM_TARGETS_FILE"

# spec: candidates/README.md -- the 3.2.9 table: iTerm2SharedARC (new since 3.0.15), ARC, its pch, sources/proto first
printf 'include("%s")\nforeach(t IN LISTS ITERM_TARGETS)\n  message("${t}: ${ITERM_ROW_${t}}")\nendforeach()\nmessage("LANGUAGES: ${ITERM_LANGUAGES}")\nmessage("METADATA: ${ITERM_METADATA_IDS}")\nmessage("COLORPICKER: ${ITERM_COLORPICKER_TARGETS}")\nmessage("ALLOW: ${ITERM_COMPAT_ALLOW_SELECTORS}")\nmessage("DRIVERS: ${ITERM_TABLE_DRIVERS}")\n' \
  "$REPO_ROOT/candidates/3.2.9/targets.cmake" > "$T/read-table.cmake"
"$CMAKE" -P "$T/read-table.cmake" > "$T/table.txt" 2>&1 || fail "candidate_table_has_shared_arc: the 3.2.9 table does not load: $(tail -1 "$T/table.txt")"
row=$(grep '^iTerm2SharedARC: ' "$T/table.txt" || :)
[ -n "$row" ] || fail "candidate_table_has_shared_arc: no iTerm2SharedARC row"
case "$row" in *"ARC;ON;"*) ;; *) fail "candidate_table_has_shared_arc: not ARC: $row" ;; esac
case "$row" in *"PREFIX_HEADER;sources/iTerm2.pch;"*) ;; *) fail "candidate_table_has_shared_arc: not sources/iTerm2.pch" ;; esac
case "$row" in *"INCLUDES;sources/proto;"*) ;; *) fail "candidate_table_has_shared_arc: sources/proto is not first" ;; esac
grep -q '^iTerm2: .*LINK;iTerm2Shared;iTerm2SharedARC' "$T/table.txt" || fail "candidate_table_has_shared_arc: iTerm2 does not link both shared libraries"
grep -q '^LANGUAGES: C;OBJC;CXX;OBJCXX$' "$T/table.txt" || fail "candidate_table_languages: $(grep LANGUAGES "$T/table.txt")"
# spec: BUILD.md "Targets" -- the table names the targets that include ColorPicker's headers and link it:
#       3.2.9's ARC library includes them too
# spec: INGREDIENTS.md "Deviations" -- 3.2.9 sends to these 10.10 classes only behind a guard (or, for
#       the Open Quickly view, patch 0022), so the app links them weakly
for c in NSTitlebarAccessoryViewController NSVisualEffectView WKWebView WKWebViewConfiguration WKWebsiteDataStore WKUserContentController WKProcessPool WKPreferences; do
  grep -q "^iTerm2: .*WEAK_CLASSES;\([A-Za-z]*;\)*$c\(;\|\$\)" "$T/table.txt" || fail "candidate_weak_classes: iTerm2 does not weak-link $c"
  grep -q -- "- \*\*A weak reference to a post-10.9 class.\*\*.*$c" "$REPO_ROOT/INGREDIENTS.md" || fail "candidate_weak_classes_declared: INGREDIENTS.md does not name $c"
done
# spec: INGREDIENTS.md "Deviations" -- the tab bar's elements are Recaulk's RecaulkAccessibilityElement
#       (patch 0024), from the stand-in dylib the app links and carries, not a weak NSAccessibilityElement
grep -q '^iTerm2: .*WEAK_CLASSES;\([A-Za-z]*;\)*NSAccessibilityElement\(;\|$\)' "$T/table.txt" \
  && fail "candidate_stand_ins: iTerm2 still weak-links NSAccessibilityElement"
grep -q '^iTerm2: .*STAND_INS;RecaulkAppKit\(;\|$\)' "$T/table.txt" || fail "candidate_stand_ins: iTerm2 does not link Recaulk's RecaulkAppKit stand-in"
# spec: BUILD.md "Targets" -- the app links Recaulk's Objective-C providers (the 10.9 implementations of the
#       methods its recipes declare); 3.0.15's app links none, so its binary is unchanged
grep -q '^iTerm2: .*OBJC_PROVIDERS;ALL' "$T/table.txt" || fail "candidate_links_objc_providers: iTerm2 links no providers"
grep -q 'OBJC_PROVIDERS' "$REPO_ROOT/cmake/targets/3.0.15.cmake" && fail "shipping_links_no_objc_providers: 3.0.15 names providers"
grep -q 'objc-provider-link-args.sh' "$REPO_ROOT/cmake/ITermTargets.cmake" || fail "objc_providers_through_shipyard: ITermTargets.cmake does not ask shipyard for the link arguments"
# spec: INGREDIENTS.md "Deviations" -- the compat guard's selector list allows exactly the selectors the
#       candidate table names, each one declared; 3.0.15 allows none; the build hands them to record-build
grep -q '^ALLOW: labelColor;secondaryLabelColor$' "$T/table.txt" || fail "candidate_compat_allow_selectors: $(grep '^ALLOW' "$T/table.txt")"
for sel in labelColor secondaryLabelColor; do
  grep -q -- "- \*\*A post-10.9 selector the compat guard's list allows.\*\*.*\`$sel\`" "$REPO_ROOT/INGREDIENTS.md" \
    || fail "candidate_compat_allow_selectors_declared: INGREDIENTS.md does not declare $sel"
done
grep -q 'ITERM_COMPAT_ALLOW_SELECTORS' "$REPO_ROOT/cmake/targets/3.0.15.cmake" && fail "shipping_allows_no_selectors: 3.0.15 allows some"
grep -q 'set(ITERM_COMPAT_ALLOW_SELECTORS "${ITERM_COMPAT_ALLOW_SELECTORS}" CACHE INTERNAL' "$REPO_ROOT/CMakeLists.txt" \
  || fail "compat_allow_selectors_reach_record_build: CMakeLists.txt does not cache them"
# spec: BUILD.md "Targets" -- a table names every driver its build runs; 3.0.15 runs them all, and so does
#       3.2.9, which adds support-migration, python-runtime-unavailable and hotkey-taken
grep -q '^DRIVERS: smoke;tmux-control-c;scp-failure;restart-for-update;updater-preferences;image-decoder;metal-unavailable;support-directory;support-migration;tmux-injection;url-command;nib-load;view-appearance;password-manager-auth;tab-bar-accessibility;voiceover;python-runtime-unavailable;upgrade;hotkey-taken$' "$T/table.txt" \
  || fail "candidate_table_drivers: $(grep '^DRIVERS' "$T/table.txt")"
printf 'include("%s")\nmessage("${ITERM_TABLE_DRIVERS}")\n' "$REPO_ROOT/cmake/targets/3.0.15.cmake" > "$T/read-ship-drv.cmake"
[ "$("$CMAKE" -P "$T/read-ship-drv.cmake" 2>&1)" = "smoke;tmux-control-c;tmux-injection;support-directory;url-command;scp-failure;restart-for-update;updater-preferences;image-decoder;upgrade-fixture" ] \
  || fail "shipping_table_drivers: 3.0.15 runs $("$CMAKE" -P "$T/read-ship-drv.cmake" 2>&1)"
grep -q '^iterm_add_driver(\(smoke\|scp-failure\|url-command\)' "$REPO_ROOT/tests/drivers/CMakeLists.txt" && fail "drivers_from_table: tests/drivers/CMakeLists.txt still names a driver itself"
grep -q '^COLORPICKER: iTerm2Shared;iTerm2SharedARC;iTerm2$' "$T/table.txt" || fail "candidate_table_colorpicker_targets: $(grep COLORPICKER "$T/table.txt")"
printf 'include("%s")\nmessage("${ITERM_COLORPICKER_TARGETS}")\n' "$REPO_ROOT/cmake/targets/3.0.15.cmake" > "$T/read-ship-cp.cmake"
[ "$("$CMAKE" -P "$T/read-ship-cp.cmake" 2>&1)" = "iTerm2Shared;iTerm2" ] || fail "shipping_table_colorpicker_targets: 3.0.15 is not iTerm2Shared;iTerm2"
grep -q 'iterm_link_colorpicker(${ITERM_COLORPICKER_TARGETS})' "$REPO_ROOT/CMakeLists.txt" || fail "colorpicker_targets_from_table: CMakeLists.txt does not link the table's targets"
printf 'include("%s")\nmessage("LANGUAGES: ${ITERM_LANGUAGES}")\n' "$REPO_ROOT/cmake/targets/3.0.15.cmake" > "$T/read-ship.cmake"
[ "$("$CMAKE" -P "$T/read-ship.cmake" 2>&1)" = "LANGUAGES: C;OBJC" ] || fail "shipping_table_languages: 3.0.15 is not C;OBJC"
# spec: BUILD.md "Targets" -- the Recaulk recipes come with the table: each upstream selects its own, and the
#       shipping table keeps exactly the ones it had
for id in appkit-accessibility-v4 appkit-control-v3 foundation-filemanager-v3 appkit-viewcontroller-v3 foundation-objcruntime-v3 corefoundation-availability-v1 foundation-string-v2 appkit-view-v4 appkit-window-v5 appkit-alert-v2 appkit-application-v1 appkit-tabview-v1 appkit-tabviewitem-v1 appkit-nib-v2 appkit-attributedstring-v1 appkit-textattachment-v1 appkit-appearance-name-v2 appkit-cell-properties-v5 appkit-textfield-v2 appkit-event-v3 appkit-text-v2 appkit-graphics-v2 appkit-menuitem-v2 appkit-color-v3 appkit-graphicscontext-v2 foundation-timer-v2 foundation-locale-codes-v1; do
  grep -q "^METADATA: .*$id" "$T/table.txt" || fail "candidate_table_metadata_ids: no $id"
done
for id in foundation-objcruntime-macros-v1 foundation-objcruntime-macros-v2 foundation-array-generics-v2 appkit-view-properties-v2 appkit-alert-style-v1 appkit-view-v3 appkit-window-v4 appkit-control-v2 appkit-viewcontroller-v2 appkit-nib-v1 appkit-appearance-name-v1 appkit-cell-properties-v4 appkit-textfield-properties-v1 appkit-event-v2 appkit-textalignment-v1 appkit-compositing-v1 appkit-menuitem-identifier-v1 appkit-color-separator-v1 appkit-color-v2; do
  grep -q "^METADATA: .*$id\(;\|\$\)" "$T/table.txt" && fail "candidate_table_metadata_ids: still selects $id, which a combined recipe contains"
done
printf 'include("%s")\nmessage("${ITERM_METADATA_IDS}")\n' "$REPO_ROOT/cmake/targets/3.0.15.cmake" > "$T/read-ship-ids.cmake"
[ "$("$CMAKE" -P "$T/read-ship-ids.cmake" 2>&1)" = "foundation-array-generics-v2;foundation-dictionary-generics-v1;foundation-set-generics-v1;foundation-orderedset-generics-v1;foundation-maptable-generics-v1;foundation-enumerator-generics-v1;foundation-directoryenumerator-generics-v1;foundation-objcruntime-macros-v1;foundation-rectedge-v1;appkit-view-properties-v1;appkit-control-properties-v1;appkit-cell-properties-v1;appkit-textfield-properties-v1;appkit-windowcontroller-properties-v1;appkit-event-stage-v1;appkit-window-v1;appkit-titlebar-accessory-v1;appkit-searchfield-delegate-v1;appkit-textalignment-v1;webkit-wkwebview-v1;launchservices-default-app-v2" ] \
  || fail "shipping_table_metadata_ids: 3.0.15's recipes changed"
sed '/ITERM_METADATA_IDS/,/)/d' "$REPO_ROOT/cmake/targets/3.0.15.cmake" > "$T/no-ids.cmake"
grep -q ITERM_METADATA_IDS "$T/no-ids.cmake" && fail "table_without_metadata_ids_refused: fixture still names them"
(TABLE="$T/no-ids.cmake" fixture '') && fail "table_without_metadata_ids_refused: accepted" \
  || grep -q 'ITERM_METADATA_IDS' "$T/log" || fail "table_without_metadata_ids_refused: the refusal does not name ITERM_METADATA_IDS"

fixture 'list(APPEND ITERM_ROW_SSKeychain WARNINGS -Wall)' && fail "an unknown setting was accepted" \
  || grep -q 'WARNINGS' "$T/log" || fail "the refusal does not name the unknown setting"
cp "$T/sources.cmake" "$T/sources.keep"
echo 'set(SSKEYCHAIN_LINK_FLAGS [[-lfoo]])' >> "$T/sources.cmake"
fixture '' && fail "an unknown exported variable was accepted" \
  || grep -q 'SSKEYCHAIN_LINK_FLAGS' "$T/log" || fail "the refusal does not name the exported variable"
cp "$T/sources.keep" "$T/sources.cmake"
rm "$SDK/usr/lib/libaprutil-1.dylib"
fixture '' && fail "a missing SDK APR dylib was accepted" \
  || grep -q 'libaprutil-1.dylib' "$T/log" || fail "the refusal does not name the missing dylib"

for c in /usr/local/mavergreen/clang22/bin/clang /usr/local/mavergreen/clang22-cross/bin/clang; do
  [ -x "$c" ] && CLANG22=$c && break
done
logged() { tr '\n' ' ' < "$T/log" | tr -s ' ' | grep -q -- "$1"; }  # CMake wraps its messages
gate() { # COMPILER [EXTRA-ARGS...] -- configure the real CMakeLists with fixture inputs naming COMPILER
  c=$1; shift
  rm -rf "$T/g"; mkdir -p "$T/g"
  : > "$T/g/resources.zip"; : > "$T/g/recipes.json"; : > "$T/g/deps.tsv"
  printf 'set(ITERM_UPSTREAM_VERSION 3.0.15)\nset(ITERM_SOURCE_DIR [[%s]])\nset(ITERM_RESOURCES_ZIP [[%s]])\nset(ITERM_RESOURCES_SHA256 %s)\nset(ITERM_CLANG22_VERSION %s)\nset(ITERM_RECAULK_RECIPES [[%s]])\nset(ITERM_CLANG22_COMPILER [[%s]])\nset(ITERM_DEPENDENCY_MANIFEST [[%s]])\nset(ITERM_MODE mavericks)\nset(ITERM_TARGETS_FILE [[%s]])\n%s\n' \
    "$S" "$T/g/resources.zip" "${GATE_SHA:-90e6f2bd3eb2d245f4ab2c9f856c627c8a1536bac024fb3989db417bc3147565}" \
    "${GATE_PIN:-22.1.8-mavericks.12}" "$T/g/recipes.json" "$c" "$T/g/deps.tsv" "$REPO_ROOT/cmake/targets/3.0.15.cmake" "${GATE_PATCHES-set(ITERM_PATCHES_DIR [[$T/patches]])}" > "$T/g/inputs.cmake"
  printf '%s\n' "${GATE_RESOURCES-set(ITERM_RESOURCES_DIR [[$REPO_ROOT/resources]])}" >> "$T/g/inputs.cmake"
  # platform: CMake defaults to the host's arch, arm64 on Apple Silicon, which the 10.9 SDK lacks, and its
  #           compiler check would fail before the gate under test; name x86_64
  "$CMAKE" -S "$REPO_ROOT" -B "$T/g/b" -DCMAKE_OSX_ARCHITECTURES=x86_64 "$@" >"$T/log" 2>&1
}
gate /usr/bin/clang -DITERM_INPUTS_FILE="$T/g/inputs.cmake" && fail "Apple clang was accepted"
logged "not the family's clang 22" || { cat "$T/log" >&2; fail "Apple clang was not refused by identity"; }
gate "${CLANG22:-/nonexistent}" -DITERM_INPUTS_FILE="$T/g/inputs.cmake" -DCMAKE_OBJC_COMPILER=/usr/bin/clang \
  && fail "a cache compiler override was accepted"
logged "this build compiles only with the" || fail "a cache compiler override was not refused"
# spec: BUILD.md "Targets" -- deleted sources are judged by the patches the inputs applied, so the inputs name them
(GATE_PATCHES='' gate "${CLANG22:-/usr/bin/clang}" -DITERM_INPUTS_FILE="$T/g/inputs.cmake") && fail "inputs_without_patches_dir_refused: accepted"
logged "ITERM_PATCHES_DIR" || fail "inputs_without_patches_dir_refused: not refused by name"
# spec: BUILD.md "Resources and the bundle" -- the bundle's manifests come with the inputs, never by default
(GATE_RESOURCES='' gate "${CLANG22:-/usr/bin/clang}" -DITERM_INPUTS_FILE="$T/g/inputs.cmake") && fail "inputs_without_resources_dir_refused: accepted"
logged "ITERM_RESOURCES_DIR" || fail "inputs_without_resources_dir_refused: not refused by name"
gate "${CLANG22:-/nonexistent}" && fail "a configure without ITERM_INPUTS_FILE was accepted"
logged "ITERM_INPUTS_FILE is not set" || fail "a missing ITERM_INPUTS_FILE was not refused"
if [ -n "${CLANG22:-}" ]; then
  gate "$CLANG22" -DITERM_INPUTS_FILE="$T/g/inputs.cmake" || :
  { logged "not the family's clang 22" || logged "compiles only with"; } && fail "the installed clang22 was refused"
  grep -q 'Check for working OBJC compiler: '"$CLANG22"' - skipped\|The OBJC compiler identification is Clang 22' "$T/log" \
    || fail "configure did not detect the installed clang22"
  # spec: BUILD.md "Build evidence" -- a build dir reconfigured from a candidate's inputs to the shipping ones
  #       keeps none of the candidate's allowed selectors
  gate "$CLANG22" -DITERM_INPUTS_FILE="$T/g/inputs.cmake" || :
  sed -i '' "s|$REPO_ROOT/cmake/targets/3.0.15.cmake|$REPO_ROOT/candidates/3.2.9/targets.cmake|" "$T/g/inputs.cmake"
  "$CMAKE" -S "$REPO_ROOT" -B "$T/g/b" >"$T/log" 2>&1 || :
  grep -q '^ITERM_COMPAT_ALLOW_SELECTORS:INTERNAL=labelColor;secondaryLabelColor$' "$T/g/b/CMakeCache.txt" \
    || fail "allowed_selectors_cached: the candidate's are not in the cache ($(grep ALLOW_SELECTORS "$T/g/b/CMakeCache.txt"))"
  sed -i '' "s|$REPO_ROOT/candidates/3.2.9/targets.cmake|$REPO_ROOT/cmake/targets/3.0.15.cmake|" "$T/g/inputs.cmake"
  "$CMAKE" -S "$REPO_ROOT" -B "$T/g/b" >"$T/log" 2>&1 || :
  grep -q '^ITERM_COMPAT_ALLOW_SELECTORS:INTERNAL=$' "$T/g/b/CMakeCache.txt" \
    || fail "allowed_selectors_not_inherited: the shipping reconfigure kept $(grep ALLOW_SELECTORS "$T/g/b/CMakeCache.txt")"
  GATE_PIN=22.1.7-mavericks.1 gate "$CLANG22" -DITERM_INPUTS_FILE="$T/g/inputs.cmake" && fail "a clang22 other than the pin was accepted"
  logged "not the pinned clang22 22.1.7" || fail "a clang22 other than the pin was not refused by version"
  GATE_SHA=0123abcd gate "$CLANG22" -DITERM_INPUTS_FILE="$T/g/inputs.cmake" && fail "a short resource SHA-256 was accepted"
  logged "ITERM_RESOURCES_SHA256" || fail "a short resource SHA-256 was not refused by name"
  gate "$CLANG22" -DITERM_INPUTS_FILE="$T/g/inputs.cmake" -DITERM_UNRELEASED_RECIPES="$T/g/recipes.json" || :
  logged "UNRELEASED recipes" || fail "unreleased recipes were used without a warning"
  grep -q '^ITERM_UNRELEASED_INPUTS:BOOL=ON$' "$T/g/b/CMakeCache.txt" 2>/dev/null || fail "unreleased recipes are not recorded in the cache"
  "$CMAKE" -S "$REPO_ROOT" -B "$T/g/b" >"$T/log" 2>&1 || :
  grep -q '^ITERM_UNRELEASED_INPUTS:BOOL=ON$' "$T/g/b/CMakeCache.txt" 2>/dev/null \
    || fail "a reconfigure that leaves out -DITERM_UNRELEASED_RECIPES records the build as released"
  "$CMAKE" -S "$REPO_ROOT" -B "$T/g/b" -UITERM_UNRELEASED_RECIPES >"$T/log" 2>&1 || :
  grep -q '^ITERM_UNRELEASED_INPUTS:BOOL=OFF$' "$T/g/b/CMakeCache.txt" 2>/dev/null \
    || fail "-UITERM_UNRELEASED_RECIPES (BUILD.md's way back to the released recipes) does not clear it"
  gate "$CLANG22" -DITERM_INPUTS_FILE="$T/g/inputs.cmake" -DITERM_UNRELEASED_RECIPES="$T/g/no-such-recipes.json" \
    && fail "a missing ITERM_UNRELEASED_RECIPES was accepted"
  logged "ITERM_UNRELEASED_RECIPES" || fail "a missing ITERM_UNRELEASED_RECIPES was not refused by name"
  gate "$CLANG22" -DITERM_INPUTS_FILE="$T/g/inputs.cmake" -DITERM_UNRELEASED_RECIPES=relative/recipes.json && fail "a relative ITERM_UNRELEASED_RECIPES was accepted"
  logged "ITERM_UNRELEASED_RECIPES" || fail "a relative ITERM_UNRELEASED_RECIPES was not refused by name"
  gate "$CLANG22" -DITERM_INPUTS_FILE="$T/g/inputs.cmake" || :
  grep -q '^ITERM_UNRELEASED_INPUTS:BOOL=OFF$' "$T/g/b/CMakeCache.txt" 2>/dev/null || fail "released inputs are not recorded as such"
else
  fail "no installed clang22 or clang22-cross to test the accepted compiler"
fi

# spec: BUILD.md "Targets" -- a source the Xcode export lists but a patch deletes is dropped; any other missing
#       source is refused by name, never silently dropped
: > "$SDK/usr/lib/libaprutil-1.dylib"
cp "$T/sources.cmake" "$T/sources.keep"
sed 's|^set(ITERM2_SHARED_SOURCES \[\[sources/Shared.m\]\]|set(ITERM2_SHARED_SOURCES [[sources/Shared.m]] [[sources/Gone.m]]|' "$T/sources.keep" > "$T/sources.cmake"
printf -- '--- a/sources/Gone.m\n+++ /dev/null\n@@ -1 +0,0 @@\n-gone\n' > "$T/patches/0099-delete-gone.patch"
if fixture ''; then
  hasnt iTerm2Shared SOURCES Gone.m || fail "a deleted source is dropped, an unknown missing source is refused (Gone.m is still a source)"
else
  cat "$T/log" >&2; fail "a deleted source is dropped, an unknown missing source is refused (a patch-deleted source was refused)"
fi
sed 's|^set(ITERM2_SHARED_SOURCES \[\[sources/Shared.m\]\]|set(ITERM2_SHARED_SOURCES [[sources/Shared.m]] [[sources/Lost.m]]|' "$T/sources.keep" > "$T/sources.cmake"
if fixture ''; then
  fail "a deleted source is dropped, an unknown missing source is refused (Lost.m was accepted)"
else
  grep -q 'sources/Lost.m' "$T/log" || fail "a deleted source is dropped, an unknown missing source is refused (the refusal does not name Lost.m)"
fi
rm "$T/patches/0099-delete-gone.patch"; cp "$T/sources.keep" "$T/sources.cmake"

# spec: candidates/README.md "3.2.9" -- 10.9 has no Metal: the export's not-compiled .metal files are left
#       out, any other not-compiled type is refused by name, and a row can leave out sources and add defines
cp "$T/sources.cmake" "$T/sources.keep"
echo 'set(ITERM2_NOT_COMPILED [[sourcecode.metal:sources/Shaders/Cell.metal]])' >> "$T/sources.cmake"
if fixture ''; then
  hasnt iTerm2 SOURCES Cell.metal || fail "not_compiled_metal_left_out: Cell.metal is a source"
else
  tail -5 "$T/log" >&2; fail "not_compiled_metal_left_out: refused"
fi
cp "$T/sources.keep" "$T/sources.cmake"
echo 'set(ITERM2_NOT_COMPILED [[sourcecode.glsl:sources/Shaders/Cell.glsl]])' >> "$T/sources.cmake"
fixture '' && fail "not_compiled_other_type_refused: accepted" \
  || grep -q 'sourcecode.glsl:sources/Shaders/Cell.glsl' "$T/log" || fail "not_compiled_other_type_refused: the refusal does not name the entry"
cp "$T/sources.keep" "$T/sources.cmake"
if fixture 'list(APPEND ITERM_ROW_iTerm2 EXCLUDE_SOURCES sources/iTermApplication.m)'; then
  hasnt iTerm2 SOURCES iTermApplication.m || fail "row_exclude_sources: iTermApplication.m is still a source"
  has iTerm2 SOURCES main.m || fail "row_exclude_sources: main.m was dropped too"
else
  tail -5 "$T/log" >&2; fail "row_exclude_sources: refused"
fi
fixture 'list(APPEND ITERM_ROW_iTerm2 EXCLUDE_SOURCES sources/Nope.m)' && fail "exclude_sources_stale_refused: accepted" \
  || grep -q 'sources/Nope.m' "$T/log" || fail "exclude_sources_stale_refused: the refusal does not name sources/Nope.m"
if fixture 'list(APPEND ITERM_ROW_iTerm2Shared DEFINES ITERM_NO_METAL)'; then
  has iTerm2Shared COMPILE_DEFINITIONS ITERM_NO_METAL || fail "row_defines: no ITERM_NO_METAL"
else
  tail -5 "$T/log" >&2; fail "row_defines: refused"
fi
fixture 'list(APPEND ITERM_ROW_iTerm2Shared DEFINES "A -O0")' && fail "row_defines_validated: accepted" \
  || grep -q 'A -O0' "$T/log" || fail "row_defines_validated: the refusal does not name the define"

[ "$fails" -eq 0 ] || { echo "target-settings-test: $fails failure(s)" >&2; exit 1; }
echo "target-settings-test: OK"
