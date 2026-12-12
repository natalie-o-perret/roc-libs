# tui

Small, pure Roc terminal UI building blocks. No platform or dependency required.
The basic-cli demo is separate from the library.

```roc
import tui.Tui

decoded = Tui.Keys.feed(Tui.Keys.empty, [97, 98, 27, 91, 68])
input = decoded.keys.fold(Tui.Editor.empty, Tui.Editor.update)
view = Tui.Editor.view(input, 40)
frame = Tui.Screen.frame({ width: 40, height: 10 }, [view.text], At({ x: view.cursor, y: 0 }))?
output = Tui.Screen.render(First, frame)
```

Use `tui: "path/to/roc-libs/tui/main.roc"` in the app header.
The application writes `output` and owns raw mode, terminal dimensions and I/O.

## Keys and editing

`Keys.feed(state, bytes)` returns ordered keys and the next decoder state.
Keep that state across reads, including partial UTF-8 or escape sequences.
Supports text, arrows, Home/End, Delete, Backspace, Enter, Tab and Ctrl-C.
Unsupported CSI/SS3 sequences produce `Unknown` rather than text.
Parser state is bounded. An oversized CSI is discarded through its final byte.
Invalid UTF-8 produces `Unknown`, without losing the next ordinary key.
`Keys.finish(state)` resolves a lone Escape or an incomplete sequence on EOF or
an application-owned timeout. Reset to `Keys.empty` after finishing.

`Editor.update` inserts text and handles Left/Right/Home/End/Backspace/Delete.
Enter, history selection and submission belong to the application.
Insertion stops at 4096 Unicode scalars and filters C0/C1 controls and DEL.
Text stays UTF-8, cursor positions count scalars, not grapheme clusters.
`Editor.view(state, width)` scrolls horizontally to keep the cursor visible.

## Screens

Build frames with `Screen.frame(size, lines, cursor)`, not hand-edited row records.
Dimensions must be 1-512 columns and 1-256 rows. Cursor positions are zero-based.
Lines are clipped, missing rows are empty, and extra rows are ignored.
ASCII and the eleven narrow box-drawing glyphs used by solid tables are rendered.
Controls and other Unicode scalars display as `?`. Original editor text is not
replaced. Full Unicode widths are not implemented, and box glyphs must occupy
one column in the terminal.

Write `Screen.enter` once to enter the alternate screen.
`Screen.render(First, frame)` clears and paints it. Subsequent calls take
`After(previous_frame)` and repaint only changed rows, clearing stale text.
Size changes force a full repaint. Pass `First` after external screen damage.
Frames must fit the actual terminal. Size discovery and resize events are external.
Always attempt `Screen.leave` and raw-mode restoration on both success and error.
These sequences target VT-compatible terminals, not every terminal emulator.

## Colours and tables

`Style.span(text, config)` separates text from terminal styling.
Config defaults to `{}`. Set `fg`, `bg`, `bold` or `underline` as needed.
Colours are `Default`, the eight named ANSI colours (`Black` through `White`),
`Indexed(U8)` for the 256-colour palette, or `Rgb(U8, U8, U8)` for truecolour.
Actual colour support and palette appearance depend on the terminal.

```roc
heading = Tui.Style.span("Users", { fg: Cyan, bold: True })
grid = Tui.Table.solid(
    [{ title: "Name", width: 12 }, { title: "Count", width: 5, align: Right }],
    [[Tui.Style.span("alice", { fg: Green }), Tui.Style.span("7", {})]],
)?
frame = Tui.Screen.styled_frame({ width: 24, height: 8 }, [[heading]].concat(grid), Hidden)?
```

Table widths count cell content, with an extra three columns per column plus one
for borders. Cells are clipped and padded, and alignment defaults to `Left`.
`Table.solid` uses connected Unicode borders, including header junctions and
distinct top/bottom corners. `Table.view` keeps the original ASCII fallback.
Every row must match the column count. Tables fit within 512 columns and 256 rows.
The heading row is bold. Each data cell keeps its own style, including padding.
`styled_frame` clips visible cells before emitting styles. Styles reset after each
span, and style-only changes repaint the row. Raw escape codes in text stay filtered.
`Screen.frame` still takes plain strings, so existing callers need no changes.

`Style.gradient(text, (r1, g1, b1), (r2, g2, b2))` builds foreground RGB spans.
Endpoints are inclusive, a single scalar uses the starting colour, and empty
text produces no spans. Clipping still happens at the screen boundary.

## Mouse

Write `Mouse.enable` to opt into SGR button, hover, drag and wheel reports.
Always attempt `Mouse.disable` during cleanup, before leaving the screen.
The demo does both. Existing applications do not enable mouse reporting implicitly.
With reporting enabled, the terminal normally needs Shift held for native text selection.

`Keys.feed` returns `Mouse(event)` keys with zero-based `x`/`y` cell coordinates,
`Press`/`Release`/`Move`, a button and `shift`/`alt`/`ctrl` modifiers.
Buttons include `Primary`, `Middle`, `Secondary`, `NoButton`, the four wheel
directions and `Other(code)`. Invalid or unsupported reports become `Unknown`.
`Editor.click(state, width, column)` places the cursor within the current input view.
Legacy X10 mouse packets are not supported. Reporting depends on terminal support.

`Clicks.update(state, event, now_ms, interval_ms)` adds pure click classification.
Supply monotonic milliseconds and the application's double-click interval.
The demo uses 400 ms. Zero disables double clicks.
The first button press emits `Single` immediately. A matching second press emits
`Double` when its cell, button and modifiers match within the interval.
Release at the same cell preserves the pending click. Movement to another cell
or a wheel press cancels it. After a double click, the next press starts a new pair.
Primary, middle and secondary buttons are supported. Other events emit `NoClick`.

## Demo and checks

```sh
roc fmt --check tui
roc check tui/main.roc
roc test tui/main.roc
roc test tui/examples/demo.roc
roc build tui/examples/demo.roc --output=tui-demo
./tui-demo
roc tui/tests/terminal.roc
```

The demo needs a terminal at least 60 columns by 12 rows. Type, press Enter to
add a table row, and Ctrl-C to exit. It retains 100 recent
lines and displays the latest four, with ANSI, indexed and RGB colour samples.
Left/Right move the input cursor. Up/Down move the table selection and scroll it
into view, stopping at the first/last row. With no selection, Up selects the last
visible row and Down selects the first visible row.

Click a row to select it, double-click to load it into the editor, or right-click
to show Edit/Cancel actions in the footer. Tab opens those actions for a selected
row without a mouse. Choose an action with arrows and Enter, or click its label.
Move the mouse to see coordinates, use the wheel over the table to scroll history,
or click/drag in the input row to place the cursor.
The title uses an RGB gradient.
The Roc terminal harness uses util-linux `script` to exercise a real local PTY
and verifies that terminal attributes are restored.

No widget tree, automatic resizing or network event loop yet.
The demo blocks on stdin. The library does not promise keyboard/network multiplexing.
Abrupt termination can leave alternate-screen, cursor or mouse modes behind. Use `reset`
if needed, raw-mode restoration on handled signals is the platform's responsibility.
