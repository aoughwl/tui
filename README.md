# tui

Small helpers for laying out text in a terminal, written in aowl (`.aowl`, built with
`aowlmony`). One module, `src/tui.aowl`, no dependencies beyond the standard library.

```nim
import tui

echo displayWidth("\e[32m日本\e[0m")            # 4: escapes take no columns, CJK takes two
for l in wrap("\e[1ma long bold sentence\e[0m", 10): echo l   # the bold is kept on every line
var o = boxOpts("notes")                          # rounded on a UTF-8 terminal, + - | otherwise
o.border = sgr(2)                                 # a dim border
for l in box(@["first line", "second line"], o): echo l
for l in withHint("a line of text", hintText(":help", sgr(2)), terminalWidth()): echo l
```

```
╭─ notes ─────╮
│ first line  │
│ second line │
╰─────────────╯
a line of text                                                   ⟶ :help
```

## API

| proc | what |
|---|---|
| `displayWidth(s)` | columns `s` takes: ANSI escapes (CSI, OSC) 0, wide characters (CJK, emoji) 2, combining marks and zero-width characters 0 |
| `runeWidth(cp)` | columns one code point takes (0, 1 or 2) |
| `stripAnsi(s)` | `s` without its escape sequences |
| `padRight(s, w)`, `padLeft(s, w)` | pad with spaces to `w` columns, escapes not counted |
| `truncate(s, w, ellipsis = "…")` | cut to `w` columns, ending in the ellipsis when cut |
| `wrap(s, w)` | word wrap to `w` columns; `\n` breaks; a style open at a break is closed (`\e[0m`) and opened again on the next line; a word longer than a line is cut |
| `box(lines, opts)` | the lines in a box (`BoxOpts`: `title`, `padding`, `border` style, `titleStyle`, `width` (0: fit the text), `maxWidth` (0: the terminal's width), `ascii`); too-wide lines are wrapped |
| `boxOpts(title = "", padding = 1)` | the usual options: fit the text, at most the terminal's width, ASCII when the locale is not UTF-8 |
| `boxInner(opts)` | the columns a box made with `opts` leaves for its text, at the most |
| `terminalWidth(fallback = 80)` | `$COLUMNS`, else the terminal's own width (`ioctl TIOCGWINSZ` on stdout, stderr, stdin), else `fallback` |
| `ioctlWidth()` | the terminal's width by `ioctl`, 0 when there is none |
| `isTty(fd = 1)` | whether a file descriptor is a terminal |
| `utf8Terminal()` | whether the locale (`LC_ALL`, then `LC_CTYPE`, then `LANG`) is UTF-8 |
| `hintText(cmd, style = "", ascii = false)` | a hint as shown: `⟶ cmd` (`-> cmd` in ASCII) |
| `withHint(content, hint, width, right = true, gap = 2)` | the content with the hint at the right edge (or `gap` spaces after it); when both do not fit in `width`, the hint goes on its own line |
| `sgr(code)`, `Reset` | an SGR escape (`sgr(2)` dim, `sgr(1)` bold, `sgr(36)` cyan) and the reset |

Styles are passed in as escape strings. The library never decides by itself whether
colour is wanted: pass `""` for no style (for example when `NO_COLOR` is set or the output
is not a terminal).

## Widths

The width tables cover the common cases (East Asian wide and fullwidth, the emoji blocks,
combining diacritics, variation selectors, zero-width joiners and spaces). They are not
the full Unicode tables: a rare script may be off by a column.

## Tests

```
tests/run.sh
```

builds `tests/ttui.aowl` in a scratch copy under `$TMPDIR` and runs it (each check prints
`ok` or `FAIL`, and two controls that must fail show the checks can fail), then checks
`terminalWidth` inside a pseudo-terminal of 91 columns (`script`) and `isTty` on a pipe.

## Licence

MIT (see `LICENSE`).
