# Build ingredients

This repository builds iTerm2 3.2.9 for Mac OS X 10.9 (x86_64), natively on 10.9 and cross on a modern Mac, without Xcode, and releases it as `iterm2-<version>.pkg`: the app at `/Applications/Mavericks iTerm2.app` and the family updater.

| Input | Pinned in | Renovate | On a bump |
|---|---|---|---|
| iTerm2 source, release 3.2.9 | `components/iterm2/version`: `REPO`, `REF` (the tag), `DIGEST` (its commit) and the SHA-256 of GitHub's tarball of that commit; `UPSTREAM_VERSION` | `github-tags` on `gnachman/iTerm2`, capped at 3.2.x (3.3 and later need Swift and AppKit this build does not yet have on 10.9; a newer upstream is first a candidate, `candidates/README.md`) | `SHA256`, `UPSTREAM_VERSION` and the resource pin move with it; `build/prepare-inputs.sh` refuses any disagreement, and every patch must still apply without fuzz. |
| Upstream's compiled resources (29 nibs, the Core Data model) | `components/iterm2-resources/version`: the official release ZIP's URL, SHA-256 and `VERSION` | Moves with the source, by hand | `VERSION` must equal `UPSTREAM_VERSION`. Measured hashes of the selected members are in the resource manifest. |
| Framework dispositions | `components/dependencies.tsv` | Not versioned | ColorPicker is rebuilt from the pinned source; Growl, NMSSH and Sparkle are dropped (see PORT.md). |
| Carried patches | `patches/*.patch` | Maintained here | Reasons and retirement conditions are in PORT.md. |
| clang22 (`clang22` on 10.9, `clang22-cross` on a modern Mac), with the Recaulk its `clang.cfg` links | `components/clang22/version` | `github-releases` on `Mavergreen/clang-22` | `build/prepare-inputs.sh` refuses an installed release other than the pin and passes that tree's `clang` to CMake. |
| Recaulk's SDK-metadata recipes | `components/recaulk/version`, read from `/usr/local/mavergreen/recaulk/share/sdk-metadata/recipes.json` | `github-releases` on `Mavergreen/recaulk` | The 44 ids the shipping table selects are `ITERM_METADATA_IDS` in `cmake/targets/3.2.9.cmake`; a bump keeps every id, or the sweep (`build/sweep.sh`) shows what a dropped one breaks. From the standalone product the build uses the recipe data, the Objective-C providers a row's `OBJC_PROVIDERS` links (`librecaulk-objc.a`), and the stand-in dylibs a row's `STAND_INS` links and the bundle carries (`lib/stand-in/libRecaulkAppKit.dylib`); the rest of the Recaulk linked into binaries is clang22's own. A bump checks that each stand-in a table names is still there. |
| Longboat (CI only) | `components/longboat/version` | `github-releases`, `YYYYMMDD.N` versioning | CI installs it for the 10.9 SDK that the clang22 pkgs require. Nothing shipped changes; no repackage. |
| shipyard: presets, toolchain, the pinned 10.9 SDK, `MavericksSDKMetadata`, `MavericksXcodeInputs`, `MavericksResourceInputs`, `MavericksHostTools`, fetch and patch scripts | the installed shipyard pkg; in CI, `install@v1`, which also brings Sparkle 1.27.3 for the updater | Untrackable here: shipyard moves by its own releases | `build/prepare-inputs.sh` refuses a shipyard without the four modules. |

## Versioning

- port

## Deviations

- **A weak reference to a post-10.9 class.** iTerm2 subclasses `NSTitlebarAccessoryViewController` (10.10), which 10.9's AppKit does not export, so the iTerm2 row's `WEAK_CLASSES` lets the link leave its class and metaclass symbols undefined (`-Wl,-U`). On 10.9 the Objective-C runtime leaves the subclass unrealized. The source never instantiates it: every use is inside `#if ENABLE_SHORTCUT_ACCESSORY`, which nothing defines. Retire it when Recaulk's recipes name their weak symbols and shipyard's overlay passes them to the link. The iTerm2 row weak-links more 10.10 classes, each used only behind a guard: NSVisualEffectView (created under `@available(macOS 10.14, *)`, and the Open Quickly view's subclass of it, which patch 0022 adds only when there is one), and WebKit's WKWebView, WKWebViewConfiguration, WKWebsiteDataStore, WKUserContentController, WKProcessPool and WKPreferences (the web toolbelt tool returns nil when the configuration class is missing; 3.0.15 reached them by name instead). The same retirement applies.
- **A post-10.9 selector the compat guard's list allows.** shipyard's compat guard, without its strict analyzer, refuses a binary whose selector names include one of a few post-10.9 ones. The shipping table allows two (`ITERM_COMPAT_ALLOW_SELECTORS`, which `build/record-build.sh` passes as `MAVERICKS_ALLOW_SELECTORS` and records in findings.json): `labelColor`, which Recaulk's `librecaulk-objc.a` provides on 10.9 and the app links (`OBJC_PROVIDERS`), and `secondaryLabelColor`, which 3.2.9 sends only under `@available(macOS 10.14, *)`. The strict analyzer (`MAVERGREEN_OBJC_STRICT=1`), which judges sends against providers and guards instead of a list, cannot yet measure the app: Drydock 0.8.1 stops at 474 places before judging a send, mostly indirect Objective-C entry points, plus computed class and selector names, and it does not yet credit Recaulk's stand-in class (measured 2026-11-29). Retire it when the strict guard measures the app.
- **Recaulk's headers searched last.** A table that links a Recaulk stand-in reaches its header (`<recaulk/accessibility-element.h>`) through `-idirafter` on Recaulk's `include/recaulk`, not the `-isystem` Recaulk's README gives: that directory also overlays SDK headers, clang22 already carries its bundled Recaulk's copy of them, and two stacked copies leave `__BEGIN_DECLS` undefined (each overlay's `include_next` is inside its own guard). The SDK back-fills therefore come from clang22's bundled Recaulk, which is all 3.0.15 ever used; only the stand-in header comes from the pinned Recaulk. It is a bridge: the family rule is that a build uses only the Recaulk its pins chose, which with clang22 is the copy clang22 bundles, and no clang22 yet bundles Recaulk 20261128.1 (22.1.8-mavericks.33 predates it). Retire it, dropping the flag entirely, when the clang22 pin reaches a build that bundles Recaulk 20261128.1 or later; Recaulk will soon make a second overlay copy an `#error`, and will warn before that ships (2026-11-28).
- **View setup run on Mavericks from a hook it sends.** 10.9's NSViewController sends no `viewDidLoad` or `viewWillAppear` (10.10). Patch 0023 runs three controllers' setup from `awakeFromNib` as well, only where NSViewController lacks the message: the tip card's shadow and layout, the GPU choice disabled with no GPUs, and the "semantic history disabled" tip (driver `view-appearance`). Two more lose only a refresh, as 3.0.15 does on 10.9: the Keys pane's duplicate-hotkey warning (set first in `awakeFromNib` by upstream) and the paste indicator's label color. Retire it when Recaulk's opt-in view-controller lifecycle bridge sends these messages on 10.9.

- **Upstream's prebuilt app icon.** The app and its updater carry upstream's `AppIcon.icns`, taken from the pinned, verified release download beside the compiled nibs (a `compiled.tsv` member), not made from the source's `Media.xcassets/AppIcon.appiconset`. Nothing in the family writes an `.icns` off macOS, and `iconutil` would keep the build on a macOS runner. The source catalog is still checked to hold only AppIcon, so an image upstream adds is refused rather than missing. Retire it, making the icon from the catalog's PNGs again, when stevedore writes `.icns` (shipyard's queue).

## Repackaging

`.github/workflows/repackage-on-ingredient-bump.yml` dispatches a `-mavericks.N+1` repackage when the clang22 or Recaulk pin moves on `main`. The upstream's own pins (`UPSTREAM_VERSION`, `components/iterm2/version`, `components/iterm2-resources/version`) make a new upstream release instead. Longboat changes nothing shipped, so it cuts nothing.

## Declared state

- upstream: UPSTREAM_VERSION
- source: components/iterm2/version
- resources: components/iterm2-resources/version
- clang22: components/clang22/version
- recaulk: components/recaulk/version

## Trust

- trust: deviates: OS verifier only, no ca-certs bundle half (QUEUE NEW)

## Conformance deviations

- macos-runner:release.yml:build: configure runs shipyard's mavericks_export_xcode_sources (reading the Xcode projects) and mavericks_extract_resource_members (taking the compiled nibs, model and icon from upstream's release), whose host tools build only on macOS; Info.plist is also edited with plutil, which stevedore's plist editing replaces once it can remove a key. clang22's Linux archive and fetch_sdk.sh already cross-build a Cocoa program on Linux. Exit: shipyard's queue item 175 (those host tools' outputs available to a Linux build), then the build runs on Linux.
- macos-ungated:release.yml:build: this job is the macOS build itself, so every pull request and push needs it, not only a run that publishes; revisit when the build moves to Linux and the job is gone
- macos-runner:candidate.yml:build: the candidate's cross build, for the same reason as release.yml's build (shipyard's Xcode export and resource extraction build their host tools only on macOS), and with the same exit: shipyard's queue item 175.
- on-target:gui: the mavericks-vm guest has no logged-in Aqua session, so the app's windows, Preferences, Notes, notifications and tmux integration are not exercised in CI; the maintainer runs SMOKE.md on each release's own pkg instead. The drivers that need a window server are declared in the targets table (`ITERM_TABLE_WINDOW_SERVER_DRIVERS`): record-build runs them natively, and the guest names each one NOT RUN (`build/run-packed-drivers.sh`); any other driver that skips there fails. Exit: a GUI session in mavericks-vm, then SMOKE.md automated in vm-test.
