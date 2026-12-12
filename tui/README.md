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
Controls and non-ASCII scalars display as `?`, preserving predictable cell widths.
Original editor text is not replaced. Full Unicode widths are not implemented.

Write `Screen.enter` once to enter the alternate screen.
`Screen.render(First, frame)` clears and paints it. Subsequent calls take
`After(previous_frame)` and repaint only changed rows, clearing stale text.
Size changes force a full repaint. Pass `First` after external screen damage.
Frames must fit the actual terminal. Size discovery and resize events are external.
Always attempt `Screen.leave` and raw-mode restoration on both success and error.
These sequences target VT-compatible terminals, not every terminal emulator.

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

The demo needs a terminal at least 60 columns by 12 rows. Type, edit with arrow
keys, press Enter to add a line, and Ctrl-C to exit. It retains 100 recent lines.
The Roc terminal harness uses util-linux `script` to exercise a real local PTY
and verifies that terminal attributes are restored.

No mouse, colours, widget tree, automatic resizing or network event loop yet.
The demo blocks on stdin. The library does not promise keyboard/network multiplexing.
Abrupt termination can leave alternate-screen/cursor state behind. Use `reset`
if needed, raw-mode restoration on handled signals is the platform's responsibility.
