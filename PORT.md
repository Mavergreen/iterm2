# Carried changes

| Carried change | What it does | Upstream destination | Retire when |
|---|---|---|---|
| `patches/0001-image-decoder-arc-bridges.patch` | Two `__bridge` casts in `image_decoder.m`, which builds with ARC, so clang22 accepts the conversions to CF types | gnachman/iTerm2 (`image_decoder/image_decoder.m`) | upstream's pinned release has the casts |
| `patches/0006-coexist-with-upstream.patch` | the support directory (and the legacy one holding `Scripts/AutoLaunch.scpt`) follows `CFBundleName`, so this app never reads or writes upstream's `~/Library/Application Support/iTerm` or `iTerm2`; the hotkey window and URL-handler checks compare against this app's own bundle id | none (a product identity decision) | never, while the product runs beside upstream iTerm2 |
| `patches/0007-tmux-send-control-c-first.patch` | CVE-2023-46300: tmux integration sends Control-C first, so a command typed before integration began is cancelled; backported from upstream `0dce047440` | none: upstream fixed it in 3.4.20 | the product moves to an upstream release at or after 3.4.20 |
| `patches/0008-tmux-no-server-values-in-commands.patch` | CVE-2019-9535: tmux sessions are targeted by number, never by the name the server sends; stored options (`@affinities`, `@origins`, `@hidden`) are written hex-encoded and old plain values still read; backported from upstream `b316c29f4b` | none: upstream fixed it in 3.3.6 | the product moves to an upstream release at or after 3.3.6 |
| `patches/0010-own-session-socket-prefix.patch` | session servers listen on `/var/tmp/Mavericks-iTerm2.socket.<pid>`, so this app never adopts upstream iTerm2's orphaned sessions, nor upstream this app's | none (a product identity decision) | never, while the product runs beside upstream iTerm2 |
| `patches/0011-image-decoder-real-path.patch` | runs image_decoder by its `realpath(3)`, because the sandbox profile allows only its literal path with symlinks resolved; an app launched through a symlinked path (a build under `$TMPDIR`, say) could decode no inline image | gnachman/iTerm2 (`sources/iTermImageDecoderDriver.m`) | upstream's pinned release resolves the path |
| `patches/0012-url-links-plain-names-only.patch` | an `ssh:` or `telnet:` link whose user or host is not a plain name (letters, digits and a few separators, not starting with `-`) opens nothing, so a link cannot pass `ssh` an option (a bare IPv6 address, starting with `:`, is refused too, as upstream's check refuses it), whether iTerm2 builds the command or a profile's custom command takes `$$HOST$$` and `$$USER$$` (whose other parts are shell-escaped); backported from upstream `168d0eee0f` and `ad73877882` | none: upstream fixed it after 3.0.15 | the product moves to an upstream release that has the check |
| `patches/0013-no-metal-on-mavericks.patch` | the legacy renderer always draws: 10.9 has no Metal, so the GPU renderer is never chosen and its sources are not compiled (shipyard lists them as not compiled) | none: upstream requires 10.12 | never, on 10.9 |
| `patches/0014-socket-address-includes-socket-h.patch` | `iTermSocketAddress.h` includes `<sys/socket.h>` for `socklen_t`, which Foundation does not reach on any SDK | gnachman/iTerm2 (`sources/iTermSocketAddress.h`) | upstream's pinned release includes it |
| `patches/0015-power-manager-ac-power-value.patch` | `iTermPowerManager.m` compares against `kIOPSACPowerValue`, which 10.9 defines, where upstream uses `kIOPMACPowerKey`, which it does not | none: upstream requires 10.12 | never, on 10.9 |
| `patches/0016-no-touch-bar-on-mavericks.patch` | `ITERM_NO_TOUCH_BAR` compiles the touch bar out: 10.9 hardware has none, and Recaulk declines to declare it | none: upstream requires 10.12 | never, on 10.9 |
| `patches/0018-scp-transfers-unavailable.patch` | `SCPFile` registers each transfer, then fails it with the reason, which the failure notification's body shows; no NMSSH or libssh2 | none (a product security decision) | the family has a maintained libssh2 and OpenSSL for 10.9 and NMSSH is rebuilt against them |
| `patches/0019-family-updater.patch` | removes Sparkle's code but keeps upstream's `sparkleRestarting` restart handling, heard on the distributed center from the family updater's post-update helper (`product/restart-for-update.m`); Check for Updates launches the family updater (`ITERM_UPDATER_BUNDLE_ID`, from shipyard's registry) with `--user`, and says whether it is missing or failed to open, naming the release page; hides the two Sparkle checkboxes | none (family updater integration) | never, while the product uses the family updater |
| `patches/0020-no-local-authentication-on-mavericks.patch` | `ITERM_NO_LOCAL_AUTHENTICATION` compiles LocalAuthentication out: 10.9 has no such framework, and the password manager unlocks without it, as upstream does before 10.11 and 3.0.15 always did | none: upstream requires 10.12 | never, on 10.9 |
| `patches/0021-popover-appearance-on-mavericks.patch` | the help popover takes 10.9's HUD style: the 10.9 SDK types `NSPopover.appearance` as an `NSPopoverAppearance`, not an `NSAppearance` | none: upstream requires 10.12 | never, on 10.9 |
| `patches/0022-post-10.9-classes-nil-on-mavericks.patch` | Open Quickly's `NSVisualEffectView` subclass is created only when the class exists, so on 10.9 the view has no backdrop instead of being nil | none: upstream requires 10.12 | Recaulk provides an `NSVisualEffectView` stand-in |
| `patches/0023-view-appearance-on-mavericks.patch` | three view controllers' setup, which 3.2.9 does in `viewDidLoad` and `viewWillAppear` (10.10), also runs from `awakeFromNib`, only where NSViewController lacks the message | none: upstream requires 10.12 | Recaulk's view-controller lifecycle bridge |
| `patches/0024-voiceover-bridge.patch` | VoiceOver reads the terminal's text and ranges and the tab bar and its tabs on 10.9, through Recaulk's accessibility setters and stand-in element, as it read 3.0.15 | none: upstream requires 10.12 | never, on 10.9 |
| `patches/0025-upload-cancel-sends-control-c.patch` | CVE-2023-46301: cancelling the file panel an upload escape sequence opens sends Control-C, not "abort" and a newline; backported from upstream `85cbf5eb` (3.4.20) | none: upstream fixed it in 3.4.20 | the product moves to an upstream release at or after 3.4.20 |
| `patches/0027-python-runtime-unavailable.patch` | asking for the downloadable Python runtime shows why it is unavailable on 10.9, reaches no network and starts no download (SECURITY.md, ITERM2-PYTHON-API) | none: upstream requires 10.12 | the family provides a Python runtime for 10.9 |
| `patches/0028-hotkey-refused-not-fatal.patch` | a hotkey the system refuses (another app holds the combination, or there is no window server) is skipped, as 3.0.15 skips it, where 3.2.9 aborted at launch | gnachman/iTerm2 (`sources/iTermBaseHotKey.m`) | upstream's pinned release checks the registration |
| `patches/0029-crash-reports-to-product-issues.patch` | after a crash, the reporter's Report button (upstream's Send) copies the report to the clipboard and opens a new issue in this product's repository (the one `ITERM_RELEASES_URL` names), instead of posting the report to upstream's crash form; nothing is sent from the app | none (a product identity decision) | never, while the product is built by someone other than upstream |
| `product/iTermFamilyVersion.m` | the version ordering iTerm2's four incompatible-software checks took from Sparkle: dotted numbers numerically, a suffixed version a prerelease of the plain one | none | the product compiles against an upstream without those checks |
| `product/restart-for-update.m` | the family updater's post-update helper: posts Sparkle's will-restart notification, quits iTerm2, waits for it to exit, and relaunches it by bundle id | none | the family's updater coordinates quitting and relaunching GUI apps itself |
| `product/iTermFamilyUpdaterPreferences.m` | reads and writes the family updater's `SUEnableAutomaticChecks` in its own defaults domain, for General › "Check for updates automatically" | none | the family's updater gives GUI apps their own preference |
| `product/SUUpdater.m` | a class named `SUUpdater` with only `checkForUpdates:`, so upstream's compiled MainMenu.nib binds its menu item; no Sparkle code | none | the product compiles its own nibs |


## Departures from upstream

Every way this build differs from upstream iTerm2 3.2.9 for a person using it, one row per patch or dropped dependency. A retire condition names who acts on it; "never" says why on 10.9 or for this product. This is the family's worked example for a shared departures table, and the columns may change when a second product adopts it.

| Departure | Cause | What a person sees | Retire when | Owner |
|---|---|---|---|---|
| `patches/0001` | clang22 rejects the implicit ARC conversions | none | upstream's pinned release has the casts | here: offer upstream (maintainer's word) |
| `patches/0006` | product identity | its own support directory and preferences; upstream iTerm2's are never touched | — | never: runs beside upstream iTerm2 |
| `patches/0007` | CVE-2023-46300, fixed upstream in 3.4.20 | tmux integration cancels a half-typed command first | the shipping upstream is 3.4.20 or later | here: upstream advancement |
| `patches/0008` | CVE-2019-9535, fixed upstream in 3.3.6 | none, except that terminal output cannot run tmux commands | the shipping upstream is 3.3.6 or later | here: upstream advancement |
| `patches/0010` | product identity | sessions of this app and of upstream iTerm2 never adopt each other | — | never: runs beside upstream iTerm2 |
| `patches/0011` | the image decoder's sandbox allows only its real path | inline images work when the app is launched through a symlink | upstream's pinned release resolves the path | here: offer upstream (maintainer's word) |
| `patches/0012` | ITERM2-URL-SCHEME and CVE-2023-46322; 3.2.9 checks only ssh links, loosely | an ssh: or telnet: link with an unusual user or host opens nothing | the shipping upstream has both checks | here: upstream advancement |
| `patches/0013` | 10.9 has no Metal | the GPU renderer is never offered; the legacy renderer draws | — | never: no Metal on 10.9 |
| `patches/0014` | a header 3.2.9 forgot to include | none | upstream's pinned release includes it | here: offer upstream (maintainer's word) |
| `patches/0015` | 10.9's IOKit lacks the constant 3.2.9 uses | none | — | never: 10.9's IOKit |
| `patches/0016` | 10.9 hardware has no touch bar | no touch bar controls | — | never: no touch bar on 10.9 |
| `patches/0018` | NMSSH's prebuilt libssh2 1.7.0 (CVE-2019-3855) and OpenSSL 1.0.2g | scp downloads and uploads fail, saying why | the family has a maintained libssh2 and OpenSSL for 10.9 | a family libssh2 repo, built against a family libressl (proposed by shipyard 2026-11-29, not yet created) |
| `patches/0019` | the family updater replaces the embedded Sparkle | Check for Updates opens the family updater; updates come from Mavergreen | — | never: the product uses the family updater |
| `patches/0020` | 10.9 has no LocalAuthentication | the password manager opens without Touch ID or a system password prompt | — | never: no LocalAuthentication on 10.9 |
| `patches/0021` | 10.9's NSPopover takes an older appearance type | help popovers use 10.9's HUD look | — | never: 10.9's AppKit |
| `patches/0022` | 10.9 has no NSVisualEffectView | Open Quickly has no translucent backdrop | Recaulk's RecaulkVisualEffectView stand-in and drydock's bind redirect, after drydock's provided-class declaration | Recaulk (queued 2026-11-29) |
| `patches/0023` | 10.9's NSViewController sends no viewDidLoad or viewWillAppear | none (the setup runs from awakeFromNib) | Recaulk's view-controller lifecycle bridge | Recaulk (queued: "10.10+ callbacks 10.9 AppKit never sends", after drydock 0.8.0) |
| `patches/0024` | 3.2.9 uses 10.10's accessibility API | none: VoiceOver reads as it did in 3.0.15 | — | never: 10.9's accessibility API |
| `patches/0025` | CVE-2023-46301, fixed upstream in 3.4.20 | declining an upload a program asks for types nothing into the shell | the shipping upstream is 3.4.20 or later | here: upstream advancement |
| `patches/0027` | upstream's runtime manifest changed shape, and the runtime it lists is not built for 10.9 | Python API scripts cannot run: the Scripts menu says the runtime is unavailable | a Python runtime the app can use on 10.9 (`/usr/local/mavergreen/python315` exists; untested) | here: QUEUE "Python scripting runtime from the family's own Python" |
| `patches/0028` | 3.2.9 inserts nil when the system refuses a hotkey | a hotkey another app holds is skipped instead of crashing at launch | upstream's pinned release checks the registration | here: offer upstream (maintainer's word) |
| `patches/0029` | product identity: upstream's crash form would get reports about a build upstream did not make | the crash reporter opens a new Mavergreen/iterm2 issue to paste the report into; it sends nothing itself | — | never: upstream should not receive this build's crashes |
| Growl (`components/dependencies.tsv`) | defunct; prebuilt framework of unknown source and license | none: 3.2.9 itself notifies through Notification Center | — | never: upstream dropped it too |
| NMSSH (`components/dependencies.tsv`) | as `patches/0018` | as `patches/0018` | as `patches/0018` | as `patches/0018` |
| Sparkle (`components/dependencies.tsv`) | as `patches/0019` | as `patches/0019` | — | never: the product uses the family updater |

## Decisions recorded with the maintainer (2026-11-07)

- Growl is dropped: notifications go through `NSUserNotificationCenter` (10.8+).
- ColorPicker is rebuilt from the source in the pinned archive (LGPL 2.1), never copied prebuilt.
- NMSSH is dropped: its prebuilt framework carries libssh2 1.7.0 (CVE-2019-3855) and OpenSSL 1.0.2g. scp transfers report that they are unavailable, until the family has a maintained libssh2 and OpenSSL for 10.9.
- The embedded Sparkle is dropped: Check for Updates launches the family updater.

## Bundle assembly

- The 36 nibs and the compiled Core Data model come from upstream's 3.2.9 release ZIP (`resources/compiled.tsv`, measured hashes), extracted by shipyard's `mavericks_extract_resource_members`; this build has no nib or model compiler. `resources/source-contract.json` records what is verified about that pairing and what is not.
- Every other resource is copied from the pinned source as listed in `resources/app-resources.tsv`. Upstream's Xcode combined `foo.png` and `foo@2x.png` into HiDPI TIFFs (`COMBINE_HIDPI_IMAGES`); this build ships the PNG pairs, which `NSImage` resolves by name the same way.
- `iTerm2.icns` is made by `iconutil` from `Media.xcassets/AppIcon.appiconset`; a catalog with anything more is refused.
- Info.plist is upstream's with the identity from the design spec (`dev.mavergreen.iterm2.app`, Mavericks iTerm2), the `-mavericks.N` version and its comparison key, the 10.9 floor, and no Sparkle keys. `build/check-bundle.sh` refuses any bundle that differs from these inputs.
- Dropped from upstream's bundle: `dsa_pub.pem` (Sparkle), `Growl Registration Ticket.growlRegDict`, and the Growl, NMSSH and Sparkle frameworks.
