#!/usr/bin/env bash
# run_lag.sh -- the interception proof. The SOLO lag build delays every
# input by 15 ticks (60 frames) on its way to the game; the hook build feeds
# the game directly. Press START on the options screen in both: the game
# must leave the options screen 15-16 ticks later in the lag build (15 of
# delay, plus up to one tick until the press is captured). Any other figure
# means some input reaches the game around the delay ring.
set -euo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
cd "$HERE"
f() {
    PRESS="400:kstart;410:-kstart" END=700 SECS=60 emu/run.sh "build/$1.a52" look \
        > "build/lag_$1.out" 2>/dev/null || true
    awk '/\$F0=82/ { print $2; exit }' "build/lag_$1.out"
}
a=$(f rsf_hook)
b=$(f rsf_lag)
d=$(( b - a ))
echo "lag: START answered at frame $a (hook) and $b (lag): $d frames later"
if [ "$d" -ge 60 ] && [ "$d" -le 64 ]; then
    echo "lag: PASS -- the press went through the 15-tick delay"
else
    echo "lag: FAIL -- expected 60-64 frames"; exit 1
fi
