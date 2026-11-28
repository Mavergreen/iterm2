#!/bin/sh
# platform: macOS-only -- prepares the pinned source with shipyard's fetch and patch scripts.
# spec: BUILD.md "Identity and coexistence" -- this app runs beside upstream iTerm2 and shares none of its
#       writable state: its support directory follows its own CFBundleName, never the executable name
#       both apps have or upstream's literal "iTerm" directory (whose AutoLaunch script runs at every
#       launch), and no upstream bundle id stands for this app.
# usage: identity-test.sh [CANDIDATE_DIR] -- the shipping pins and patches/, or a candidate's (candidates/<version>),
#        each with its own allowlist (tests/identity-allowed.txt, or CANDIDATE_DIR/identity-allowed.txt)
set -eu
REPO_ROOT=$(CDPATH= cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d "${TMPDIR:-/tmp}/iterm-identity-test.XXXXXX")
trap 'rm -rf "$T"' EXIT
fails=0
fail() { echo "FAIL: $*" >&2; fails=$((fails + 1)); }
. "$REPO_ROOT/build/msc.sh"
PINS=$REPO_ROOT; PATCHES=$REPO_ROOT/patches; ALLOWED=$REPO_ROOT/tests/identity-allowed.txt
if [ "$#" -eq 1 ]; then
  PINS=$(CDPATH= cd "$1" && pwd); PATCHES=$PINS/patches; ALLOWED=$PINS/identity-allowed.txt
fi
v() { sed -n "s/^$1=//p" "$PINS/components/iterm2/version"; }
sh "$SHIPYARD_SCRIPTS/fetch_pinned_source.sh" "$(v REPO)" "$(v DIGEST)" "$(v SHA256)" "$T/src" 2>/dev/null \
  || { echo "identity-test: the pinned source did not fetch" >&2; exit 1; }
sh "$SHIPYARD_SCRIPTS/apply_patches.sh" "$T/src" "$PATCHES" >/dev/null 2>&1 \
  || { echo "identity-test: $PATCHES does not apply" >&2; exit 1; }
S="$T/src/sources"

method() { # FILE SELECTOR-LINE -- the body of the method whose declaration line starts with SELECTOR-LINE
  awk -v sel="$2" 'index($0, sel) == 1 { on = 1 } on { print } on && /^}/ { exit }' "$1"
}
for m in '- (NSString *)applicationSupportDirectory {' '- (NSString *)legacyApplicationSupportDirectory {'; do
  body=$(method "$S/NSFileManager+iTerm.m" "$m")
  [ -n "$body" ] || { fail "identity: the support directory follows CFBundleName ($m is missing)"; continue; }
  printf '%s\n' "$body" | grep -q 'kCFBundleNameKey' && ! printf '%s\n' "$body" | grep -qE 'kCFBundleExecutableKey|@"iTerm"' \
    || fail "identity: the support directory follows CFBundleName ($m)"
done

# spec: BUILD.md "Identity and coexistence" -- the password manager's accounts are keychain items under one service name,
#       which no upgrade migrates or backs up, so every version keeps 3.0.15's
grep -q '^static NSString \*const kServiceName = @"iTerm2";$' "$S/iTermPasswordManagerWindowController.m" \
  || fail "identity: the password manager's keychain service is 3.0.15's (iTerm2)"

# spec: BUILD.md "Identity and coexistence" -- each allowed use is pinned by file and exact line, so a
#       new use in an allowlisted file still fails
[ -f "$ALLOWED" ] || { echo "identity-test: no allowlist $ALLOWED" >&2; exit 1; }
# platform: BSD grep's -f with an empty file matches every line, so an empty allowlist allows nothing explicitly
uses=$(grep -rE 'com\.googlecode\.iterm2|net\.sourceforge\.iterm' "$S" --include='*.m' --include='*.h' | sed "s|^$S/||" || :)
if [ -s "$ALLOWED" ]; then left=$(printf '%s\n' "$uses" | grep -vxF -f "$ALLOWED" || :); else left=$uses; fi
[ -z "$left" ] || fail "identity: no upstream id stands for this app: $left"
# platform: 3.0.15 checks in HotkeyWindowController.m; 3.2.9 moved the check to iTermPreviousState.m
{ grep -q 'objectForKey:@"NSApplicationBundleIdentifier"\] isEqualToString:\[\[NSBundle mainBundle\] bundleIdentifier\]' \
    "$S/HotkeyWindowController.m" 2>/dev/null \
  || grep -q 'bundleIdentifier isEqualToString:\[\[NSBundle mainBundle\] bundleIdentifier\]' "$S/iTermPreviousState.m" 2>/dev/null; } \
  || fail "identity: no upstream id stands for this app (the hotkey window's own-app check)"
grep -q 'handlerId isEqualToString:\[\[NSBundle mainBundle\] bundleIdentifier\]' "$S/iTermLaunchServices.m" \
  || fail "identity: no upstream id stands for this app (the URL handler's own-app check)"

# spec: BUILD.md "Identity and coexistence" -- session servers listen on /var/tmp/<prefix><pid>, and at launch
#       the app adopts every orphan with its prefix; upstream's prefix would let either app adopt the other's
grep -q '^const char \*iTermFileDescriptorSocketNamePrefix = "Mavericks-iTerm2\.socket\.";$' "$S/iTermFileDescriptorSocketPath.c" \
  || fail "identity: session server sockets have their own prefix"

# spec: BUILD.md "Identity and coexistence" -- with both directories the same, legacy notes exist only
#       where the new ones are, so the migration must move them only when the new file is absent
#       (3.2.9 has no legacy notes migration, so nothing to guard)
if grep -q legacyFilename "$S/ToolNotes.m"; then
  grep -q '\[fileManager fileExistsAtPath:\[self legacyFilename\]\] && !\[fileManager fileExistsAtPath:\[self filename\]\]' "$S/ToolNotes.m" \
    || fail "identity: notes survive when the directories coincide"
fi

# spec: candidates/README.md -- a candidate is held to the same identity as what ships: with no argument,
#       each candidates/<version>/ is checked too
if [ "$#" -eq 0 ]; then
  for c in "$REPO_ROOT"/candidates/*/; do
    [ -d "$c" ] || continue
    sh "$0" "$c" > "$T/candidate.log" 2>&1 || { cat "$T/candidate.log" >&2; fail "identity: candidate $(basename "$c")"; }
  done
fi
[ "$fails" -eq 0 ] || { echo "identity-test: $fails failure(s)" >&2; exit 1; }
echo "identity-test: OK"
