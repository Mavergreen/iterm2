# Mavericks iTerm2

iTerm2 for Mac OS X 10.9 Mavericks.

This is upstream's code from back when it was last known to build on 10.9, plus upstream's security fixes backported to 10.9.

## What differs from upstream

- [SECURITY.md](SECURITY.md) lists every published iTerm2 advisory and where each stands.
- `scp` through shell integration is unavailable: its library had known vulnerabilities.
- Notifications use Notification Center; Growl is not supported.
- The updater is Mavergreen's, not upstream's.

## Going back to 3.0.15

The first time a new version of Mavericks iTerm2 opens, and before it changes anything, it saves a copy of
your settings in `~/Library/Application Support/Mavericks iTerm2/Backups/`, in a folder named for the version
you had. If it cannot save the copy, it says why and quits without changing anything.

Don't open an older version over settings a newer one has already changed. To go back:

1. Quit Mavericks iTerm2, and install the older version without opening it.
2. In Terminal, put the copy back, naming the folder in `Backups` for the version you are going back to:

   ```sh
   B="$HOME/Library/Application Support/Mavericks iTerm2/Backups/3.0.15.17"
   defaults import dev.mavergreen.iterm2.app "$B/preferences.plist"
   cp -Rp "$B/support/." "$HOME/Library/Application Support/Mavericks iTerm2/"
   ```

3. Open Mavericks iTerm2.
