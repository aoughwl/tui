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
# raw mode, keys and the line editor inside a pseudo-terminal: keys typed after a pause; the
# terminal's settings (stty -g) must be the same before and after
if command -v script >/dev/null; then
  for m in raw_main edit_main; do
    (cd "$W" && aowlmony build $m.aowl -o "$W/$m" 2>&1) | grep -q "✓ build" || { echo "BUILD FAILED: $m"; fail=1; }
  done
  got="$( (sleep 0.6; printf '\033[C\033[1;5D\003é'; sleep 0.2; printf 'q') | script -qec "stty -g > '$W/before'; '$W/raw_main'; stty -g > '$W/after'" /dev/null 2>&1 | tr -d '\r')"
  want=$'raw yes\nkey →\nkey C-←\nkey C-c\nkey é\nkey q\nrestored yes'
  if grep -qF "$want" <<<"$(grep -E '^(raw|key|restored)' <<<"$got")"; then echo "ok    raw mode: keys decoded in a terminal, C-c is a key"
  else echo "FAIL  raw mode keys: $got"; fail=1; fi
  if [ -s "$W/before" ] && cmp -s "$W/before" "$W/after"; then echo "ok    raw mode: the terminal is as it was afterwards"
  else echo "FAIL  raw mode left the terminal changed"; fail=1; fi
  got="$( (sleep 0.6; printf 'ab\033[Dc\r'; sleep 0.2; printf '\033[A\033[A\r'; sleep 0.2; printf ':hi\t\r'; sleep 0.2; printf '\004') | script -qec "'$W/edit_main'" /dev/null 2>&1 | tr -d '\r')"
  if grep -q "got \[acb\]" <<<"$got" && grep -q "got \[first\]" <<<"$got" && grep -q "got \[:hints \]" <<<"$got" && grep -q "^eof" <<<"$got"; then
    echo "ok    the line editor: moves, history, Tab, C-d in a terminal"
  else echo "FAIL  the line editor: $got"; fail=1; fi
  # the shell's history (first one two, from the run before): ↑ the last line; ↑ ↑ ↑ ↓ is "one"; ↓ past the newest
  # gives back what was being typed; kept in a file across runs
  rm -f "$W/hist"
  (sleep 0.6; printf 'one\r'; sleep 0.2; printf 'two\r'; sleep 0.2; printf '\004') | EDIT_HISTORY="$W/hist" script -qec "'$W/edit_main'" /dev/null >/dev/null 2>&1
  got="$( (sleep 0.6; printf '\033[A\r'; sleep 0.2; printf '\033[A\033[A\033[A\033[B\r'; sleep 0.2; printf 'dra\033[A\033[A\033[B\033[Bft\r'; sleep 0.2; printf '\004') | EDIT_HISTORY="$W/hist" script -qec "'$W/edit_main'" /dev/null 2>&1 | tr -d '\r' | grep -o 'got \[[^]]*\]' | tr '\n' ' ')"
  if [ "$got" = "got [two] got [one] got [draft] " ] && grep -q "^draft$" "$W/hist" && grep -q "^one$" "$W/hist"; then
    echo "ok    history: ↑ ↑ ↓ like a shell, the line being typed kept, saved across runs"
  else echo "FAIL  history across runs: [$got]"; fail=1; fi
  # suggestions under the line: "hel" Tab takes the first word ("hello"); C-→ the whole lines, C-↓ the
  # second, Tab ("help me"); Esc hides them (Tab then completes as without them: nothing); Enter takes
  # the line as typed, also after C-→ (rxvt's ESC O c)
  got="$( (sleep 0.6; printf 'hel\t\r'; sleep 0.3; printf 'hel\033[1;5C\033[1;5B\t\r'; sleep 0.3; printf 'hel'; sleep 0.1; printf '\033'; sleep 0.2; printf '\tx\r'; sleep 0.3; printf 'he\033Oc\r'; sleep 0.2; printf '\004') | EDIT_SUGGEST=1 script -qec "'$W/edit_main'" /dev/null 2>&1 | tr -d '\r' | grep -o 'got \[[^]]*\]' | tr '\n' ' ')"
  if [ "$got" = "got [hello] got [help me] got [helx] got [he] " ]; then
    echo "ok    suggestions in a terminal: Tab, C-↓ C-→ (xterm), Esc, Enter as typed, C-→ (rxvt)"
  else echo "FAIL  suggestions in a terminal: [$got]"; fail=1; fi
  got="$(printf 'plain\n' | "$W/edit_main" 2>&1)"
  if grep -q "got \[plain\]" <<<"$got"; then echo "ok    the line editor reads a plain line from a pipe"
  else echo "FAIL  the line editor on a pipe: $got"; fail=1; fi
fi
[ $fail = 0 ] && echo "== tui: all tests passed" || echo "== tui: FAILED"
exit $fail
