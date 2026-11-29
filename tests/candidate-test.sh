#!/bin/sh
# platform: host-agnostic
# spec: candidates/README.md -- a tracked candidate upstream: pins of the shipping pins' form naming one
#       upstream version, patches that ship (never a research-only one), and its census settings. The
#       shipping tree (the top-level pins, patches/, census-settings, resources/ and
#       cmake/targets/<UPSTREAM_VERSION>.cmake) is held to the same shape, since every shipping upstream was
#       once a candidate. With no candidate under candidates/, the shipping checks still run and the test
#       then skips.
set -eu
REPO_ROOT=$(CDPATH= cd "$(dirname "$0")/.." && pwd)
fails=0
fail() { echo "FAIL: $*" >&2; fails=$((fails + 1)); }
val() { sed -n "s/^$2=//p" "$1"; }
n=0
for c in "$REPO_ROOT"/candidates/*/ "$REPO_ROOT/"; do
  [ -d "$c" ] || continue
  # spec: build/prepare-inputs.sh -- the same patterns the shipping pins must match
  up=$(cat "$c/UPSTREAM_VERSION" 2>/dev/null || :)
  if [ "$c" = "$REPO_ROOT/" ]; then
    name=shipping; t=$REPO_ROOT/cmake/targets/$up.cmake
    [ -f "$t" ] || fail "shipping_has_table: no cmake/targets/$up.cmake"
  else
    n=$((n + 1)); name=$(basename "$c"); t=$c/targets.cmake
  fi
  printf '%s\n' "$up" | grep -Eqx '[0-9]+(\.[0-9]+)*' || fail "candidate_pins_well_formed: $name UPSTREAM_VERSION is '$up'"
  [ "$name" = shipping ] || [ "$up" = "$name" ] || fail "candidate_pins_well_formed: candidates/$name names upstream $up"
  s=$c/components/iterm2/version; r=$c/components/iterm2-resources/version
  [ "$(val "$s" REF)" = "v$up" ] || fail "candidate_pins_well_formed: $name REF is '$(val "$s" REF)'"
  val "$s" DIGEST | grep -Eqx '[0-9a-f]{40}' || fail "candidate_pins_well_formed: $name DIGEST"
  val "$s" SHA256 | grep -Eqx '[0-9a-f]{64}' || fail "candidate_pins_well_formed: $name source SHA256"
  val "$r" SHA256 | grep -Eqx '[0-9a-f]{64}' || fail "candidate_pins_well_formed: $name resources SHA256"
  [ "$(val "$r" VERSION)" = "$up" ] || fail "candidate_pins_well_formed: $name resources VERSION"
  [ -s "$c/census-settings" ] || fail "candidate_has_census_settings: $name"
  [ -d "$c/patches" ] || fail "candidate_has_patches_dir: $name"
  for p in "$c"/patches/*; do
    [ -e "$p" ] || continue
    case $(basename "$p") in [0-9][0-9][0-9][0-9]-*.patch) ;; *) fail "candidate_patch_named: $name/$(basename "$p")" ;; esac
    case $(basename "$p") in *census*) fail "no_research_patch_in_candidate: $name/$(basename "$p")" ;; esac
    ! grep -qi 'RESEARCH ONLY' "$p" || fail "no_research_patch_in_candidate: $name/$(basename "$p") says RESEARCH ONLY"
  done
  # spec: BUILD.md "Targets" -- a define the table sets is one its patches honour, the census
  #       compiles each target with its row's defines, and a driver the table names has its source
  if [ -f "$t" ]; then
    for d in $(sed -n 's/.*DEFINES \([^)]*\).*/\1/p' "$t" | tr ' ' '\n' | grep . | sort -u); do
      cat "$c"/patches/*.patch 2>/dev/null | grep -q -- "${d%%=*}" \
        || fail "table_define_has_patch: $name sets $d, which none of its patches mentions"
    done
    for row in $(sed -n 's/^set(ITERM_ROW_\([A-Za-z0-9_]*\)$/\1/p' "$t"); do
      want=$(awk -v r="set(ITERM_ROW_$row" '$0==r{f=1;next} f&&/^set\(/{f=0} f' "$t" | sed -n 's/.*DEFINES \([^)]*\).*/\1/p' | sed 's/ *$//')
      got=$(awk -v r="TARGET=$row" '$0==r{f=1;next} f&&/^$/{f=0} f' "$c/census-settings" | sed -n 's/^DEFINES=//p')
      [ "$want" = "$got" ] || fail "census_defines_match_table: $name $row defines '$got' in census-settings, '$want' in targets.cmake"
      blk=$(awk -v r="set(ITERM_ROW_$row" '$0==r{f=1;next} f&&/^set\(/{f=0} f' "$t")
      cblk=$(awk -v r="TARGET=$row" '$0==r{f=1;next} f&&/^$/{f=0} f' "$c/census-settings")
      want=$(printf '%s\n' "$blk" | sed -n 's/.*OBJC_WEAK \([A-Z]*\).*/\1/p'); [ -n "$want" ] || want=OFF
      got=$(printf '%s\n' "$cblk" | sed -n 's/^OBJC_WEAK=//p')
      [ "$want" = "$got" ] || fail "census_objc_weak_matches_table: $name $row is '$got' in census-settings, '$want' in targets.cmake"
      want=$(printf '%s\n' "$blk" | sed -n 's/.*CXX_STANDARD \([^ )]*\).*/\1/p')
      got=$(printf '%s\n' "$cblk" | sed -n 's/^CXX_STANDARD=//p')
      [ "$want" = "$got" ] || fail "census_cxx_standard_matches_table: $name $row is '$got' in census-settings, '$want' in targets.cmake"
      want=$(printf '%s\n' "$blk" | sed -n 's/.*UPDATER_ID \([A-Z]*\).*/\1/p'); [ -n "$want" ] || want=OFF
      got=$(printf '%s\n' "$cblk" | sed -n 's/^UPDATER_ID=//p')
      [ "$want" = "$got" ] || fail "census_updater_id_matches_table: $name $row is '$got' in census-settings, '$want' in targets.cmake"
    done
    # spec: BUILD.md "Resources and the bundle" -- a candidate that builds brings its own resources manifests:
    #       the release's compiled nibs and model, each paired with its source in the contract, and the
    #       source resources, none of them a XIB, the asset catalog or Sparkle's key
    r=$c/resources
    if [ -f "$r/compiled.tsv" ] && [ -f "$r/app-resources.tsv" ] && [ -f "$r/source-contract.json" ]; then
      [ "$(head -1 "$r/compiled.tsv")" = "$(printf 'member\tdestination\tkind\tbytes\tsha256')" ] \
        || fail "candidate_resources_well_formed: $name compiled.tsv header"
      tail -n +2 "$r/compiled.tsv" | awk -F'\t' '$1 != $2 || $3 != "file" || $4 !~ /^[0-9]+$/ || $5 !~ /^[0-9a-f]{64}$/' | grep -q . \
        && fail "candidate_resources_well_formed: $name has a compiled.tsv row that is not member=destination, file, bytes, SHA-256"
      for m in Model.momd/Model.mom Model.momd/VersionInfo.plist AppIcon.icns; do
        cut -f1 "$r/compiled.tsv" | grep -qx "$m" || fail "candidate_resources_well_formed: $name compiled.tsv has no $m"
      done
      pairs=$(grep -o '"nib": "[^"]*", "nib_sha256": "[0-9a-f]*"' "$r/source-contract.json" \
        | sed 's/"nib": "\([^"]*\)", "nib_sha256": "\([0-9a-f]*\)"/\1 \2/')
      [ "$(printf '%s\n' "$pairs" | grep -c .)" = "$(cut -f1 "$r/compiled.tsv" | grep -c '\.nib$')" ] \
        || fail "candidate_contract_pairs_every_nib: $name pairs $(printf '%s\n' "$pairs" | grep -c .) nibs, compiled.tsv lists $(cut -f1 "$r/compiled.tsv" | grep -c '\.nib$')"
      stale=$(printf '%s\n' "$pairs" | while read -r nib nsha; do
        [ "$(awk -F'\t' -v n="$nib" '$1 == n { print $5 }' "$r/compiled.tsv")" = "$nsha" ] || printf '%s ' "$nib"
      done)
      [ -z "$stale" ] || fail "candidate_contract_pairs_every_nib: $name contract disagrees with compiled.tsv on $stale"
      grep -q "\"digest\": \"$(val "$c/components/iterm2/version" DIGEST)\"" "$r/source-contract.json" \
        || fail "candidate_contract_names_pins: $name contract does not name its source digest"
      grep -q "\"sha256\": \"$(val "$c/components/iterm2-resources/version" SHA256)\"" "$r/source-contract.json" \
        || fail "candidate_contract_names_pins: $name contract does not name its release ZIP"
      grep -q '"unproven"' "$r/source-contract.json" || fail "candidate_contract_names_pins: $name states nothing unproven"
      [ "$(head -1 "$r/app-resources.tsv")" = "$(printf 'source\tdestination')" ] \
        || fail "candidate_resources_well_formed: $name app-resources.tsv header"
      tail -n +2 "$r/app-resources.tsv" | awk -F'\t' '{ n = split($1, a, "/"); if (a[n] != $2) print }' | grep -q . \
        && fail "candidate_resources_well_formed: $name has an app resource not copied under its own name"
      [ -z "$(tail -n +2 "$r/app-resources.tsv" | cut -f2 | sort | uniq -d)" ] \
        || fail "candidate_resources_well_formed: $name copies two resources to one destination"
      tail -n +2 "$r/app-resources.tsv" | cut -f1 | grep -E '\.xib$|\.xcassets|dsa_pub\.pem|[Gg]rowl|[Ss]parkle|^/|\.\.' \
        && fail "candidate_resources_well_formed: $name app-resources.tsv lists a compiled, catalog, Sparkle or escaping source"
    else
      fail "candidate_has_resources: $name has a targets table but no resources/compiled.tsv, app-resources.tsv and source-contract.json"
    fi
    drvs=$(sed -n '/^set(ITERM_TABLE_DRIVERS/,/)/p' "$t" | sed 's/#.*//; s/set(ITERM_TABLE_DRIVERS//; s/)//')
    [ -n "$(echo $drvs)" ] || fail "table_driver_has_source: $name names no drivers"
    for drv in $drvs; do
      [ -f "$REPO_ROOT/tests/drivers/$drv-driver.m" ] || fail "table_driver_has_source: $name names driver $drv"
    done
    # spec: INGREDIENTS.md "Conformance deviations" on-target:gui -- a window-server driver is a table driver
    for ws in $(awk '/^set\(ITERM_TABLE_WINDOW_SERVER_DRIVERS/ { f = 1 } f { print } f && /\)/ { exit }' "$t" | sed 's/#.*//; s/set(ITERM_TABLE_WINDOW_SERVER_DRIVERS//; s/)//; s/""//g'); do
      printf '%s\n' $drvs | grep -qx "$ws" || fail "window_server_driver_in_table: $name declares $ws, not a table driver"
    done
  fi
done
# spec: plan 2026-11-22-iterm2-3.2.9-compiles Task 5 -- a candidate links for 10.9: given a configured candidate
#       build dir (ITERM_CANDIDATE_BUILD_DIR), record-build builds it, the app holds iTerm2 and image_decoder, and
#       shipyard's compat guard passes every Mach-O in it (floor 10.9, recorded SDK, symbol set). Without one it
#       is not run: a candidate build takes most of an hour.
if [ -n "${ITERM_CANDIDATE_BUILD_DIR:-}" ]; then
  ev=$(mktemp -d "${TMPDIR:-/tmp}/candidate-links.XXXXXX")
  sh "$REPO_ROOT/build/record-build.sh" "$ITERM_CANDIDATE_BUILD_DIR" "$ev/evidence" >"$ev/log" 2>&1 \
    || fail "candidate_links: record-build: $(grep -m1 -e BLOCKED -e FAIL "$ev/log" || tail -1 "$ev/log")"
  for x in Contents/MacOS/iTerm2 Contents/Resources/image_decoder; do
    [ -f "$ITERM_CANDIDATE_BUILD_DIR/iTerm2.app/$x" ] || fail "candidate_links: no $x"
  done
  grep -q '"compat": "PASS"' "$ev/evidence/findings.json" 2>/dev/null || fail "candidate_links: compat is not PASS"
  grep -q '"build_status": "PASS"' "$ev/evidence/findings.json" 2>/dev/null || fail "candidate_links: build_status is not PASS"
  # spec: BUILD.md "Identity and coexistence" -- a candidate build carries the candidate identity, and
  #       nothing in it names the shipping app's bundle id
  # platform: guarded macOS-only call -- only with ITERM_CANDIDATE_BUILD_DIR, a build record-build made on a Mac
  ci() { plutil -extract "$1" xml1 -o - "$ITERM_CANDIDATE_BUILD_DIR/iTerm2.app/Contents/Info.plist" 2>/dev/null | sed -n 's:.*<string>\(.*\)</string>.*:\1:p'; }
  [ "$(ci CFBundleIdentifier)" = dev.mavergreen.iterm2.candidate ] || fail "candidate_identity: CFBundleIdentifier is '$(ci CFBundleIdentifier)'"
  [ "$(ci CFBundleName)" = "Mavericks iTerm2 Candidate" ] || fail "candidate_identity: CFBundleName is '$(ci CFBundleName)'"
  ci CFBundleShortVersionString | grep -Eqx '[0-9]+(\.[0-9]+)*-candidate\.[0-9a-f]{12}' \
    || fail "candidate_identity: CFBundleShortVersionString is '$(ci CFBundleShortVersionString)'"
  named=$(grep -rl dev.mavergreen.iterm2.app "$ITERM_CANDIDATE_BUILD_DIR/iTerm2.app" 2>/dev/null || :)
  [ -z "$named" ] || fail "candidate_identity: $(echo $named) name dev.mavergreen.iterm2.app"
fi
# spec: plan 2026-11-22-iterm2-3.2.9-compiles Task 4 -- given a census of the candidate
#       (ITERM_CANDIDATE_CENSUS, with ITERM_CANDIDATE_NAME naming it), no target compiles a different number
#       of files or fails more than the recorded candidates/<name>/census-summary.tsv, and every file that fails
#       is one the targets table leaves out of the build (EXCLUDE_SOURCES): nothing the build compiles fails
if [ -n "${ITERM_CANDIDATE_CENSUS:-}" ]; then
  cn=${ITERM_CANDIDATE_NAME:-}; [ -n "$cn" ] || fail "census_not_worse: ITERM_CANDIDATE_NAME names no candidate"; rec="$REPO_ROOT/candidates/$cn/census-summary.tsv"
  [ -f "$rec" ] || fail "census_not_worse: no candidates/$cn/census-summary.tsv"
  tail -n +2 "$ITERM_CANDIDATE_CENSUS/summary.tsv" | while IFS="$(printf '\t')" read -r tgt comp ok err; do
    r=$(awk -F'\t' -v t="$tgt" '$1 == t' "$rec")
    [ -n "$r" ] || { echo "census_not_worse: $tgt is not recorded"; continue; }
    [ "$(echo "$r" | cut -f2)" = "$comp" ] || echo "census_not_worse: $tgt compiles $comp, recorded $(echo "$r" | cut -f2)"
    [ "$err" -le "$(echo "$r" | cut -f4)" ] || echo "census_not_worse: $tgt fails $err, recorded $(echo "$r" | cut -f4)"
  done > "${TMPDIR:-/tmp}/census-worse.$$"
  [ ! -s "${TMPDIR:-/tmp}/census-worse.$$" ] || { cat "${TMPDIR:-/tmp}/census-worse.$$" >&2; fail "census_not_worse"; }
  rm -f "${TMPDIR:-/tmp}/census-worse.$$"
  excluded=$(sed -n '/EXCLUDE_SOURCES/,/^ *[A-Z_]* [^/]*$\|)/p' "$REPO_ROOT/candidates/$cn/targets.cmake" | grep -o 'sources/[^ )]*')
  stray=$(awk -F'\t' 'NR > 1 && $3 != "ok" { print $2 }' "$ITERM_CANDIDATE_CENSUS/census.tsv" | sed 's|.*/source/||' | while read -r f; do
    printf '%s\n' "$excluded" | grep -qx "$f" || echo "$f"
  done)
  [ -z "$stray" ] || fail "census_fails_only_excluded: the build compiles failing files: $stray"
fi
[ "$fails" -eq 0 ] || { echo "candidate-test: $fails failure(s)" >&2; exit 1; }
[ "$n" -gt 0 ] || { echo "candidate-test: SKIP: no candidate under candidates/ (the shipping tree's shape passed)"; exit 77; }
echo "candidate-test: OK"
