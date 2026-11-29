# 3.2.9 candidate: by-hand acceptance on 10.9

- Date: 2026-11-28. Machine: ultimate-hat (Mac OS X 10.9.5, 13F1911), the maintainer's Mac, driven by computer use
  with the maintainer's authorization; the installed Mavericks iTerm2 (which hosts the driving session) untouched.
- Build: `3.2.9-candidate.c9bc8b3ab80c`, a clean native build (record-build PASS: compat PASS, drivers PASS),
  launched from the build directory with `open -n`. Candidate CI: run 46220038774.

## Launch

- Upstream's "Move to Applications folder?" prompt appears, as upstream's does for an app outside /Applications;
  answered Do Not Move. The installed app lives in /Applications, so it does not ask there.
- Upstream's crash reporter (UKCrashReporter) offered to send an older crash log (2026-11-24, a 3.0.15 build) to
  upstream's server; answered Discard. 3.0.15 does the same at launch, so this is not a regression; whether a
  Mavericks build should offer to send crash reports upstream at all is a question for the maintainer: they want reports to go to https://github.com/Mavergreen/iterm2/issues instead, right after this release (queued).
- A window opens with a shell prompt.

## SMOKE.md checks

1. Window and shell: PASS. `echo $TERM_PROGRAM $TERM_PROGRAM_VERSION` prints `iTerm.app 3.2.9-candidate.c9bc8b3ab80c`.
3. Own preferences domain: PASS. `defaults read dev.mavergreen.iterm2.candidate` prints the candidate's own settings
   (the candidate's domain; the shipping app's is dev.mavergreen.iterm2.app).

2. Preferences: PASS. General, Appearance, Profiles (with its General/Colors/Text/Window/Terminal/Session/Keys/
   Advanced sub-tabs), Keys, Arrangements, Pointer and Advanced each draw. Notes: the Keys tab shows an
   "Add Touch Bar Item" button, meaningless on 10.9 (cosmetic); the app menu says "About/Hide/Quit iTerm2"
   (upstream's menu titles).

4. Notes: PASS. Text typed into the Toolbelt's Notes is saved to
   `~/Library/Application Support/Mavericks iTerm2 Candidate/notes.rtfd`; neither the installed app's support
   folder nor upstream's has it. (The candidate's version.txt holds `0`: its CFBundleVersion, by design.)

5. Inline image: PASS. An OSC 1337 inline PNG draws in the window.
7. Check for Updates: PASS, with an observation. On this Mac the family updater is installed, so the check's
   not-installed wording does not apply: the candidate's Check for Updates ran
   `/Library/Application Support/Mavergreen/iterm2-updater.app --user`, which answered "Mavericks iTerm2
   3.0.15-mavericks.18 is currently the newest version available": it speaks for the installed product, not
   the candidate. Right for a release; for a candidate it answers about the other app (harmless: it changes
   nothing about the candidate).

6. Bell notification: PASS. With the candidate hidden, a bell posts "Bell: Session sleep #1 just rang a bell!";
   clicking it brings the candidate and that session forward.
8. scp: by the drivers only. The transfer menu is reachable only with shell integration, which this check
   leaves absent; `scp-unavailable` covers the failure and its notification text.

9. tmux: PASS, with tmux 3.8 (`/opt/pkg/bin/tmux -L acc329 -CC new -s acc`). The session opens as a native
   window; `detach-client` detaches cleanly ("Detached"); `-CC attach -t acc` reopens it with its history.

10. Hover: PASS, by the maintainer by hand (2026-11-28). Computer use could not show it: A synthetic Command hold over `https://example.com/hover` (and over an
    `.invalid` host) underlined nothing, so the tool cannot tell the app from itself here; the maintainer checked it by hand.
    The no-DNS half is the drivers' (`url-links`).

11. VoiceOver: PASS. Computer use read the window ("Mavericks iTerm2 Candidate 1. zsh window, shell text, ...,
    has keyboard focus"), VO-L's line and new output as it arrived, from the caption panel; the maintainer
    listened to the rest by hand (2026-11-28):
    - Selection: a mouse selection is not spoken, and 3.0.15 does not speak it either: no regression.
    - Tab bar: each tab is named by its title ("z s h") and announced as "radio button, 1 of 2" / "2 of 2",
      the role macOS gives each tab of a tab group (AXRadioButton under AXTabGroup); the
      `tab-bar-accessibility` driver checks the group's role. VO-Space selects a tab.
    - Line and word reading: good.

## After quitting

- Quit by bundle id; the candidate's own "Quit iTerm2?" confirmation (two tabs open) answered OK.
- `build/coexistence-evidence.sh after`: upstream iTerm2's preferences and support directories are unchanged.
- The installed Mavericks iTerm2 ran throughout and was never driven.

## Update over a running 3.0.15 (2026-11-29)

The shipping build at 73b54a4, packaged locally (`build/package-pkg.sh`, iterm2-3.2.9-mavericks.1.pkg), installed
with `installer` over the maintainer's running 3.0.15-mavericks.18, one window with a tmux client in it. Then the
installed `Contents/MacOS/restart-for-update` ran, as the family updater runs it after an install.

- The install succeeded with 3.0.15 running; it kept running until asked to quit.
- The running 3.0.15 asked "Quit iTerm2?" and the helper waited until the maintainer answered OK: the quit prompt
  appears on every update quit, as measured on 3.0.15-mavericks.2 (only its wording says whether sessions survive).
- 3.2.9 relaunched from /Applications. With the maintainer's "Close windows when quitting an app" on, it opened a
  fresh window, as 3.0.15's updates do; the tmux server outlived the quit, and the maintainer reattached.
- 3.2.9 migrated the real settings forward: version.txt reads 3.2.9.1, the single hotkey moved into the profiles
  (HotkeyMigratedFromSingleToMulti), the profiles and default profile are intact, and no crash report was written.
