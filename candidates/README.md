# Candidate upstreams

A candidate is an upstream iTerm2 version being ported while the shipping build stays on its own pin. It is
tracked here, on `main`, so its progress is reviewed and tested like everything else. Nothing here ships:
the shipping pins are `components/`, `patches/` and `UPSTREAM_VERSION` at the top of the checkout, and they
move to a candidate only when that candidate is accepted (see `.superpowers/specs/2026-10-31-iterm2-design.md`,
Milestone C).

`candidates/<version>/` holds:

- `UPSTREAM_VERSION`, `components/iterm2/version`, `components/iterm2-resources/version`: pins of the
  same form as the shipping ones, naming `<version>`.
- `patches/`: the patches this candidate ships, under the same rules as `patches/` (a header saying
  what and why, applied with no fuzz). Shipping patches that apply unchanged are copied here; a patch is
  never shared by path, so the two lines can diverge. A research-only patch never lives here.
- `census-settings`: one block per target for `build/census.sh` (see `BUILD.md` "Census").
- `exports/`: the committed Xcode exports (`iTerm2.sources.cmake`, `ColorPicker.sources.cmake`) the
  build reads instead of running the exporter, which builds only on macOS. Make them on a Mac by
  configuring the candidate once with `-DMAVERICKS_REGENERATE_XCODE_EXPORT=ON`; shipyard refuses them
  once the candidate's project or the exporter pin changes.

Prepare a candidate's inputs with its pins and its patches together:

    sh build/candidate.sh 3.2.9 "$TMPDIR/cand-3.2.9-inputs"

then measure what it still needs from Mavericks:

    sh build/census.sh "$TMPDIR/cand-3.2.9-inputs" "$PWD/census-settings" "$TMPDIR/cand-3.2.9-census"

`tests/candidate-test.sh` checks every candidate's shape.

## 3.2.9

Shipped as 3.2.9-mavericks.1: its pins, patches, targets table (`cmake/targets/3.2.9.cmake`), resources, census settings and security ledger are now the shipping ones, and `candidates/3.2.9/` is gone. What follows is how it got there; patch numbers are as they ship. No candidate is in progress.

Chosen by the maintainer on 2026-11-22; the research is in `recommendation.md` under
`.superpowers/research/2026-11-22-upstream-boundary/` (not tracked). Shipping patches 0001, 0007, 0010
and 0011 apply unchanged; 0002, 0005 and 0009 are upstream's own code by 3.2.9; 0003 and 0004 are ported as
0018 and 0019; 0006, 0008 and 0012 are ported. Ports keep their 3.0.15 number from 0006 on. shipyard's exporter (v1.0.810 and later) lists the Metal shaders as not
compiled; the build leaves them out, since 10.9 has no Metal. Patch 0013 makes the legacy renderer always
draw (`ITERM_NO_METAL`, which the table and the census settings define), and the table leaves out the
renderer's 37 sources. Patch 0014 includes `<sys/socket.h>` where upstream relied on Clang modules, which
this build does not enable. Patch 0015 compares against `kIOPSACPowerValue`, which 10.9 defines, where upstream uses `kIOPMACPowerKey`, which it does not. Patch 0016 compiles the touch bar out under `ITERM_NO_TOUCH_BAR`, since 10.9 hardware has none; Recaulk declines to declare it for the same reason. Patch 0017 cancels the CPU profiler's timer with `dispatch_source_cancel`, since 10.9's libdispatch has no `dispatch_cancel` (retired after 3.2.9-mavericks.1, once Recaulk provided `dispatch_cancel`). Patch 0018 is 0003 (no NMSSH; every scp transfer fails with its reason), unchanged in substance. Patch 0019 is 0004 (the family updater instead of Sparkle); 3.2.9's Check for Updates is `checkForUpdatesFromMenu:`, which now launches it, and the table's rows carry 3.0.15's `UPDATER_ID` and product sources, as the census settings carry `UPDATER_ID`. `resources/` holds the candidate's own resources manifests (see BUILD.md "Resources and the bundle"): 3.2.9's release has 36 nibs (35 XIBs and UKCrashReporter's) and the same four-entity model, and its source resources are the app target's, less the XIBs, the asset catalog, `image_decoder.sb` and Sparkle's `dsa_pub.pem`. `rsa_pub.pem` stays: it verifies the Python runtime download, not updates. With them a 3.2.9 configure passes. Patch 0020 compiles LocalAuthentication out under `ITERM_NO_LOCAL_AUTHENTICATION`: 10.9 has no such framework, and upstream already unlocks the password manager without it on systems older than 10.11, as 3.0.15 always did. Patch 0021 gives the help popover 10.9's HUD style: the 10.9 SDK types `NSPopover.appearance` as an `NSPopoverAppearance`, not an `NSAppearance`. With clang22 .28 and Recaulk 20261124.6 (its combined AppKit recipes in place of 13 earlier ones, and the class methods 3.2.9 sends unguarded: `+labelColor`, `+linkColor`, `+graphicsContextWithCGContext:flipped:` and NSTimer's block methods), and the census passing each row's OBJC_WEAK and CXX_STANDARD, the census compiles 481 of 515 files cleanly; the 34 others are the Metal sources the build leaves out. The candidate builds, links and assembles natively, and every Mach-O passes the compat guard (see
INGREDIENTS.md for its weak classes and allowed selectors; patch 0022 handles the two unguarded uses of 10.10
classes). Its driver tests pass natively, 3.0.15's and its own. Every one of its 36 nibs loads on 10.9 (driver
`nib-load`; 3.0.15's 29 pass it too, run by hand, since the release's 10.9 guest may have no window server), the 14 that archive a 10.10 `NSPanGestureRecognizer` (the one
modern ibtool adds to a scroll view) included. In both, `iTermWindowShortcutAccessoryView.nib`'s
`iTermWindowShortcutLabelTitlebarAccessoryViewController` decodes as a plain `NSObject`, since its 10.10
superclass is absent. 0012 also checks telnet: links, which 3.2.9 passed
through only shell-escaped. 0008 also encodes 3.2.9's stored hotkeys and tab colors (`h_`, `t_`),
as upstream's fix does. 0006 also stops 3.2.9's launch-time migration of the
legacy support directory, which is the same directory under 0006: it would delete one holding only
`version.txt`, and otherwise stop on an alert to merge the directory with itself (driver
`support-migration`).

10.9's NSViewController never sends `viewDidLoad`, `viewWillAppear`, `viewDidAppear` or `viewDidLayout`
(10.10). Patch 0023 runs three controllers' setup from `awakeFromNib` as well (driver `view-appearance`):
the tip card's shadow and layout (broken on 10.9 in 3.0.15 too), the GPU choice disabled with no GPUs,
and the "semantic history disabled" tip. The Keys pane's duplicate-hotkey warning is set first in
`awakeFromNib` by upstream and loses only its refresh on reappearing; the paste indicator's label color
is as in 3.0.15, which has the same `viewDidAppear`; `ProfilePreferencesViewController`'s `viewDidLayout`
acts only on 10.14. All of it retires when Recaulk's opt-in lifecycle bridge lands.

The password manager unlocks without asking on 10.9, which has no LocalAuthentication (patch 0020,
driver `password-manager-auth`). The tab bar comes up on 10.9 and answers as a tab group (driver
`tab-bar-accessibility`): making it sends `setAccessibilityLabel:` (10.10) to its overflow button, which
Recaulk 20261125.1 provides on 10.9.

VoiceOver reads 3.2.9 on 10.9 as it reads 3.0.15 (driver `voiceover`, against 3.0.15's 37 attribute rows in
`tests/fixtures/voiceover-3.0.15.tsv`, recorded by the same driver on the 3.0.15 build). 10.9's VoiceOver asks
through the attribute API (`accessibilityAttributeNames`, `accessibilityAttributeValue:`), and 3.2.9's terminal
and tab bar answer only the 10.10 properties; patch 0024 has Recaulk's accessibility bridge (Recaulk
20261127.1 and later) answer the one from the other for both, before any window. The tab bar's elements derive from
Recaulk's `RecaulkAccessibilityElement`, which stands in for 10.10's NSAccessibilityElement on 10.9 and is
AppKit's own class later; the app links and carries `libRecaulkAppKit.dylib` for it (row `STAND_INS`). Each
tab is named by AXDescription, as upstream names it on every macOS, where 3.0.15 used AXTitle; VoiceOver
speaks either (the maintainer's call, 2026-11-27). The tab bar's AXValue is the selected tab again, which
upstream dropped.
Nobody has listened yet: the maintainer deferred the on-screen VoiceOver check (2026-11-27) to plan 3, once
candidate builds have their own bundle identity, so the drivers are the evidence until then.

### Status (plan 2 done, 2026-11-27)

On 10.9, natively built with Recaulk 20261127.1: every 3.0.15 behavior the drivers measure, VoiceOver included,
holds for 3.2.9. The 16 drivers of its table pass (`ITERM_TABLE_DRIVERS` in `3.2.9/targets.cmake`): coexistence
with upstream and the support-directory migration (0006), tmux never splicing server values (0008), ssh: and
telnet: links taking plain names only (0012), every nib loading with no class substituted but one inert, view
setup without `viewDidLoad` (0023), the password manager and the tab bar (0020, 0022), and VoiceOver (0024). The
four 10.10 accessibility setters that stopped the first launch on 2026-11-24 are Recaulk's since 20261125.1.
`tests/identity-test.sh` holds 3.2.9 to the shipping app's identity rules. A candidate build is its own app (`dev.mavergreen.iterm2.candidate`, `Mavericks iTerm2 Candidate`, version `3.2.9-candidate.<commit>`), so it can be run by hand beside the installed app (2026-11-28). Its security ledger is `security/advisories.tsv` (SECURITY.md "The 3.2.9 candidate"): patch 0025 backports the upload fix (CVE-2023-46301), and patch 0027 makes the downloadable Python runtime unavailable, saying why (driver `python-runtime-unavailable`). An upgrade from 3.0.15 migrates its settings forward, as upstream does (the settings backup of patch 0026 was dropped by ruling, 2026-11-29); the driver `upgrade` checks that they survive, against settings 3.0.15 saved (`tests/fixtures/upgrade-3.0.15`, made by the 3.0.15 driver `upgrade-fixture`). A hotkey the system refuses (another app holds the combination, or there is no window server) is skipped, as 3.0.15 skips it, where 3.2.9 aborted at launch (patch 0028, driver `hotkey-taken`; found by the 10.9 guest, 2026-11-28).

Shown for plan 3 ("3.2.9 replaces 3.0.15"):

- the app launched and used on 10.9 by hand, and VoiceOver heard (`ACCEPTANCE-3.2.9.md`, 2026-11-28);
- the drivers that need a window server (`nib-load`, `view-appearance`, `tab-bar-accessibility`, `voiceover`)
  run natively by record-build, and declared NOT RUN in the 10.9 guest (on-target:gui);
- a cross build on a modern Mac, its drivers on the 10.9 guest, and CI: `candidate.yml` run 46227654773
  (e59bd3b, 2026-11-29), green.

Still to come, after shipping:

- the strict compatibility guard, once Drydock can measure the app (2026-11-29: Drydock 0.8.1 stops at 474
  places before judging a send, and does not yet credit Recaulk's stand-in class); until then the shipping
  table's selector list is the declared deviation (INGREDIENTS.md).
