#!/usr/bin/env bash
# tests/run.sh - build the tests with aowlmony in a scratch copy and run them.
# The sources are copied first: the build writes beside the files it builds.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="${TMPDIR:-/tmp}"
W="$(mktemp -d "$TMP/tui-test.XXXXXX")"
trap 'rm -rf "$W"' EXIT
cp "$ROOT"/src/*.aowl "$ROOT"/tests/*.aowl "$W/"
fail=0
for t in "$W"/t*.aowl; do
  name="$(basename "$t" .aowl)"
  [ "$name" = tui ] && continue
  ok=0
  for k in 1 2 3; do   # a parallel build can lose a link step: try again
    log="$(cd "$W" && aowlmony build "$name.aowl" -o "$W/$name" 2>&1)"
    if grep -q "✓ build" <<<"$log"; then ok=1; break; fi
  done
  if [ $ok = 0 ]; then echo "BUILD FAILED: $name"; grep -E "rror|-->|FAILED|Assertion" <<<"$log" | head -10; fail=1; continue; fi
  "$W/$name" || fail=1
done
# the terminal's width by ioctl: inside a pseudo-terminal of 91 columns, COLUMNS unset
if command -v script >/dev/null; then
  if (cd "$W" && aowlmony build width_main.aowl -o "$W/width_main" 2>&1) | grep -q "✓ build"; then
    got="$(env -u COLUMNS script -qec "stty cols 91 rows 20; '$W/width_main'" /dev/null 2>&1 | tr -d '\r')"
    pipe="$(env -u COLUMNS "$W/width_main" | cat)"
    if grep -q "ioctl 91 tty yes width 91" <<<"$got"; then echo "ok    terminalWidth by ioctl in a terminal: 91"
    else echo "FAIL  terminalWidth by ioctl: $got"; fail=1; fi
    if grep -q "tty no" <<<"$pipe"; then echo "ok    isTty no for a pipe"; else echo "FAIL  isTty for a pipe: $pipe"; fail=1; fi
  else echo "BUILD FAILED: width_main"; fail=1; fi
fi
[ $fail = 0 ] && echo "== tui: all tests passed" || echo "== tui: FAILED"
exit $fail
