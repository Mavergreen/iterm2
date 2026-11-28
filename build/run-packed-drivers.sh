#!/bin/sh
# platform: host-agnostic -- runs the executables build/pack-drivers.sh packed; the drivers themselves are x86_64 for 10.9
#   usage: run-packed-drivers.sh DIR
#          Runs every DIR/driver-* from DIR (with ITERM_DRIVER_PNG=DIR/BigArrow.png), one line each:
#            PASS driver <name>                 it exited 0;
#            FAIL driver <name> (exit N)        anything else, 77 (skipped) included;
#            NOT RUN driver <name>: ...         it is listed in DIR/window-server.txt, the table's
#                                               window-server drivers, which are not run here.
#          A failing driver does not stop the rest. Exit 1 if any failed, there is no driver, or the
#          pack has no window-server.txt; otherwise 0.
# spec: INGREDIENTS.md "Conformance deviations" on-target:gui -- the guest has no window server, so the drivers
#       that need one are declared, named and run by record-build and by hand per SMOKE.md instead
set -u
[ "$#" -eq 1 ] || { echo 'usage: run-packed-drivers.sh DIR' >&2; exit 2; }
d=$(CDPATH= cd "$1" && pwd) || exit 1
[ -f "$d/window-server.txt" ] || { echo "run-packed-drivers: no window-server.txt in $d; pack it with build/pack-drivers.sh"; exit 1; }
n=0; bad=0
for t in "$d"/driver-*; do
  [ -x "$t" ] || continue
  n=$((n + 1)); name=${t##*/driver-}
  if grep -qx "$name" "$d/window-server.txt"; then
    echo "NOT RUN driver $name: needs a window server (declared in targets; run by record-build and by hand per SMOKE.md)"
    continue
  fi
  rc=0; (cd "$d" && ITERM_DRIVER_PNG="$d/BigArrow.png" "$t") || rc=$?
  if [ "$rc" -eq 0 ]; then echo "PASS driver $name"; else echo "FAIL driver $name (exit $rc)"; bad=1; fi
done
[ "$n" -gt 0 ] || { echo "run-packed-drivers: no driver in $d"; exit 1; }
exit "$bad"
