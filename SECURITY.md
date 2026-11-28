# Security

Mavericks iTerm2 is iTerm2 3.0.15, from 2017. Upstream has fixed security bugs since then, and this product carries the fixes that apply to the code it ships. This file is the ledger of every published iTerm2 advisory and where each stands against the pinned source. `security/advisories.tsv` is its machine-readable form, and `tests/advisories-test.sh` checks it against the prepared source on every test run.

## Statuses

- **fixed**: a patch in `patches/` backports upstream's fix. The test fails if that patch is no longer applied.
- **guarded**: 3.0.15 already has the check whose absence was the bug. The test fails if that check (the row's marker) disappears from the source.
- **absent**: 3.0.15 does not have the feature the advisory is about. The test fails, naming the advisory, if the feature's marker appears in the source. That is how a newer upstream re-arms the advisory: backport the fix, or re-rule the row.
- **pending**: it applies, or might, and is not resolved yet. The release gate says when it must be.

Each marker's `security/fixtures/<id>.txt` is an excerpt of what the feature looks like when present, so a marker that could never match fails the test too.

## The advisories

| Advisory | Fixed upstream in | What | Status |
|---|---|---|---|
| CVE-2019-9535 | 3.3.6 | tmux integration sends names the server controls as tmux commands, so terminal output can run commands | fixed: `patches/0008` targets sessions by number and hex-encodes stored options, as upstream does; the 3.2.9 candidate's `candidates/3.2.9/patches/0008` does the same, including 3.2.9's stored hotkeys and tab colors |
| CVE-2023-46300 | 3.4.20 | tmux integration runs a command left typed before integration starts; upstream sends Control-C first | fixed: `patches/0007` sends Control-C first, as upstream does |
| CVE-2015-9231 | 3.1.1 | text under the pointer is looked up over DNS (`AsyncHostLookupController`), leaking it | fixed: `patches/0009` removes the lookup, as upstream did |
| CVE-2022-45872 | 3.4.18 | the DECRQSS reply echoes its argument | absent: 3.0.15 has no DECRQSS reply |
| CVE-2023-46301 | 3.4.20 | the upload escape sequence's reply contains a newline | absent: 3.0.15 has no upload sequence |
| CVE-2024-38395 | 3.5.2 | title reports answered regardless of their setting | guarded: 3.0.15 answers only when the profile allows title reporting, which is off by default |
| CVE-2024-38396 | 3.5.2 | title reporting combined with tmux integration | guarded: as CVE-2024-38395 |
| CVE-2025-22275 | 3.5.11 | SSH integration logs session input and output on the remote host | absent: 3.0.15 has no SSH integration |
| CVE-2019-19022 | after 3.3.6 | search history is saved in the preferences file, which people publish with their dotfiles | absent: 3.0.15 keeps no search history (only the case and regex settings; the search string goes to the system Find pasteboard) |
| CVE-2026-41253 | 3.6.10 | SSH integration accepts its conductor protocol from any terminal output, so printing a file can run code | absent: 3.0.15 has no SSH integration |
| CVE-2023-46321 | 3.5.0 | an `x-man-page:` link passes `man` an option (`-P`) that runs a command | absent: neither 3.0.15 nor the 3.2.9 candidate handles `x-man-page:` links itself (upstream added that later) |
| CVE-2023-46322 | 3.5.0 | an `ssh:` link passes `ssh` an option (`-E`) that writes a file | fixed: `patches/0012` (and the 3.2.9 candidate's) refuses a user or host that is not a plain name; see ITERM2-URL-SCHEME |
| ITERM2-URL-SCHEME | after 3.0.15 | `ssh:` and `telnet:` links put their user and host into the command unchecked, so a link can pass `ssh` an option that runs code | fixed: `patches/0012` refuses a user or host that is not a plain name, as upstream's `168d0eee0f` and `ad73877882` do, both where it builds the `ssh`/`telnet` command and where a profile's custom command takes `$$HOST$$` and `$$USER$$`; the link's other parts are shell-escaped there; the 3.2.9 candidate's `candidates/3.2.9/patches/0012` does the same, where 3.2.9 checked only ssh links and without the leading-character rule |

## The 3.2.9 candidate

`candidates/3.2.9/advisories.tsv` is the same ledger against the 3.2.9 candidate's pins and patches (`sh tests/advisories-test.sh candidates/3.2.9`). It differs from 3.0.15's where 3.2.9 differs:

| Advisory | At 3.2.9 |
|---|---|
| CVE-2015-9231 | absent: upstream removed the lookup in 3.1.1 |
| CVE-2023-46301 | fixed: 3.2.9 has the upload escape sequence, and `candidates/3.2.9/patches/0025` backports upstream's fix: a cancelled upload sends Control-C instead of `abort` and a newline |
| ITERM2-PYTHON-API | guarded: 3.2.9's Python API is off by default (an experimental advanced setting) and listens only on the loopback interface; a process the user did not launch from iTerm2 is asked about before it may connect. Its downloadable Python runtime is unavailable on this product (`candidates/3.2.9/patches/0027`): upstream's manifest is now a list, which 3.2.9 cannot read, so the download could only fail |

## Reporting a problem

Report a security problem in this build privately, with GitHub's "Report a vulnerability" on [Mavergreen/iterm2](https://github.com/Mavergreen/iterm2/security), not in a public issue. Problems in iTerm2 itself belong upstream at https://iterm2.com.
