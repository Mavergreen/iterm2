# Security

Mavericks iTerm2 is iTerm2 3.2.9, from 2019. Upstream has fixed security bugs since then, and this product carries the fixes that apply to the code it ships. This file is the ledger of every published iTerm2 advisory and where each stands against the pinned source. `security/advisories.tsv` is its machine-readable form, and `tests/advisories-test.sh` checks it against the prepared source on every test run.

## Statuses

- **fixed**: a patch in `patches/` backports upstream's fix. The test fails if that patch is no longer applied.
- **guarded**: the pinned source already has the check whose absence was the bug. The test fails if that check (the row's marker) disappears from the source.
- **absent**: the pinned source does not have the feature the advisory is about. The test fails, naming the advisory, if the feature's marker appears in the source. That is how a newer upstream re-arms the advisory: backport the fix, or re-rule the row.
- **pending**: it applies, or might, and is not resolved yet. The release gate says when it must be.

Each marker's `security/fixtures/<id>.txt` is an excerpt of what the feature looks like when present, so a marker that could never match fails the test too.

## The advisories

| Advisory | Fixed upstream in | What | Status |
|---|---|---|---|
| CVE-2019-9535 | 3.3.6 | tmux integration sends names the server controls as tmux commands, so terminal output can run commands | fixed: `patches/0008` targets sessions by number and hex-encodes stored options, as upstream does, including 3.2.9's stored hotkeys and tab colors |
| CVE-2023-46300 | 3.4.20 | tmux integration runs a command left typed before integration starts; upstream sends Control-C first | fixed: `patches/0007` sends Control-C first, as upstream does |
| CVE-2015-9231 | 3.1.1 | text under the pointer is looked up over DNS (`AsyncHostLookupController`), leaking it | absent: upstream removed the lookup in 3.1.1 (3.0.15's builds carried it as a patch) |
| CVE-2022-45872 | 3.4.18 | the DECRQSS reply echoes its argument | absent: 3.2.9 has no DECRQSS reply |
| CVE-2023-46301 | 3.4.20 | the upload escape sequence's reply contains a newline | fixed: `patches/0025` backports upstream's fix: a cancelled upload sends Control-C instead of `abort` and a newline |
| CVE-2024-38395 | 3.5.2 | title reports answered regardless of their setting | guarded: 3.2.9 answers only when the profile allows title reporting, which is off by default |
| CVE-2024-38396 | 3.5.2 | title reporting combined with tmux integration | guarded: as CVE-2024-38395 |
| CVE-2025-22275 | 3.5.11 | SSH integration logs session input and output on the remote host | absent: 3.2.9 has no SSH integration |
| CVE-2019-19022 | after 3.3.6 | search history is saved in the preferences file, which people publish with their dotfiles | absent: 3.2.9 keeps no search history in its preferences |
| CVE-2026-41253 | 3.6.10 | SSH integration accepts its conductor protocol from any terminal output, so printing a file can run code | absent: 3.2.9 has no SSH integration |
| CVE-2023-46321 | 3.5.0 | an `x-man-page:` link passes `man` an option (`-P`) that runs a command | absent: 3.2.9 does not handle `x-man-page:` links itself (upstream added that later) |
| CVE-2023-46322 | 3.5.0 | an `ssh:` link passes `ssh` an option (`-E`) that writes a file | fixed: `patches/0012` refuses a user or host that is not a plain name; see ITERM2-URL-SCHEME |
| ITERM2-URL-SCHEME | after 3.0.15 | `ssh:` and `telnet:` links put their user and host into the command unchecked, so a link can pass `ssh` an option that runs code | fixed: `patches/0012` refuses a user or host that is not a plain name, as upstream's `168d0eee0f` and `ad73877882` do, both where it builds the `ssh`/`telnet` command and where a profile's custom command takes `$$HOST$$` and `$$USER$$`; the link's other parts are shell-escaped there. 3.2.9 itself checked only ssh links, and without the leading-character rule |
| ITERM2-PYTHON-API | new in 3.2 | the Python API lets a local process drive the terminal | guarded: 3.2.9's Python API is off by default (an experimental advanced setting) and listens only on the loopback interface; a process the user did not launch from iTerm2 is asked about before it may connect. Its downloadable Python runtime is unavailable on this product (`patches/0027`): upstream's manifest is now a list, which 3.2.9 cannot read, so the download could only fail |

## Crash reports

At the launch after a crash, the app offers to report it. Report copies the crash log, with what the person adds to it, to the clipboard and opens a new issue on [Mavergreen/iterm2](https://github.com/Mavergreen/iterm2/issues) to paste it into; the app itself sends nothing (`patches/0029`). Upstream's reporter posted the log to upstream's crash form, which would send this build's crashes to people who did not make it.

## Reporting a problem

Report a security problem in this build privately, with GitHub's "Report a vulnerability" on [Mavergreen/iterm2](https://github.com/Mavergreen/iterm2/security), not in a public issue. Problems in iTerm2 itself belong upstream at https://iterm2.com.
