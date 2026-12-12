import Style

Screen :: [].{
	Size : { width : U64, height : U64 }
	Frame : { size : Size, rows : List(Str), cursor : [Hidden, At({ x : U64, y : U64 })] }

	## Bound allocations and refuse degenerate terminal dimensions.
	frame : Size, List(Str), [Hidden, At({ x : U64, y : U64 })] -> Try(Frame, [InvalidSize, InvalidCursor])
	frame = |size, lines, cursor| styled_frame(size, lines.map(|line| [Style.span(line, {})]), cursor)
	styled_frame : Size, List(List(Style.Span)), [Hidden, At({ x : U64, y : U64 })] -> Try(Frame, [InvalidSize, InvalidCursor])
	styled_frame = |size, lines, cursor| {
		if size.width == 0 or size.width > 512 or size.height == 0 or size.height > 256 {
			return Err(InvalidSize)
		}
		match cursor {
			At(pos) if pos.x >= size.width or pos.y >= size.height => {
				return Err(InvalidCursor)
			}
			_ => {}
		}
		rows = List.repeat("", size.height).map_with_index(
			|_, index| {
				Style.line(lines.get(index).ok_or([]), size.width)
			},
		)
		Ok({ size, rows, cursor })
	}

	## Repaint changed rows. Pass First on startup, resize or external screen damage.
	render : [First, After(Frame)], Frame -> Str
	render = |previous, next| {
		full = match previous {
			First => True
			After(old) => old.size != next.size
		}
		prefix = if (full) "\u(001b)[?25l\u(001b)[0m\u(001b)[2J" else "\u(001b)[?25l\u(001b)[0m"
		rows = next.rows.map_with_index(
			|line, index| {
				unchanged = !full and match previous {
					First => False
					After(old) => old.rows.get(index) == Ok(line)
				}
				if (unchanged) "" else "\u(001b)[${(index + 1).to_str()};1H\u(001b)[2K${line}"
			},
		)
		cursor = match next.cursor {
			Hidden => ""
			At(pos) => "\u(001b)[${(pos.y + 1).to_str()};${(pos.x + 1).to_str()}H\u(001b)[?25h"
		}
		prefix.concat(Str.join_with(rows, "")).concat(cursor)
	}
	enter : Str
	enter = "\u(001b)[?1049h"
	leave : Str
	leave = "\u(001b)[0m\u(001b)[?25h\u(001b)[?1049l"
}

small = { width: 4, height: 2 }
expect Screen.frame(small, ["abcdef", "\u(001b)[31m"], Hidden).map_ok(|frame| frame.rows) == Ok(["abcd", "?[31"])
expect Screen.frame({ width: 0, height: 2 }, [], Hidden) == Err(InvalidSize)
expect Screen.frame({ width: 0, height: 2 }, [], At({ x: U64.highest, y: 0 })) == Err(InvalidSize)
expect Screen.frame({ width: 513, height: 2 }, [], Hidden) == Err(InvalidSize)
expect Screen.frame(small, [], At({ x: 4, y: 0 })) == Err(InvalidCursor)
expect Screen.frame(small, [], Hidden).map_ok(|frame| Screen.render(First, frame)) == Ok("\u(001b)[?25l\u(001b)[0m\u(001b)[2J\u(001b)[1;1H\u(001b)[2K\u(001b)[2;1H\u(001b)[2K")
expect Screen.frame(small, ["ab"], Hidden).map_ok(|frame| Screen.render(After(frame), frame)) == Ok("\u(001b)[?25l\u(001b)[0m")
expect match (Screen.frame(small, ["abcd", "same"], Hidden), Screen.frame(small, ["a", "same"], At({ x: 1, y: 0 }))) {
	(Ok(before), Ok(after)) => Screen.render(After(before), after) == "\u(001b)[?25l\u(001b)[0m\u(001b)[1;1H\u(001b)[2Ka\u(001b)[1;2H\u(001b)[?25h"
	_ => False
}
expect match (Screen.frame(small, ["old"], Hidden), Screen.frame({ width: 3, height: 1 }, ["abc"], Hidden)) {
	(Ok(before), Ok(after)) => Screen.render(After(before), after) == "\u(001b)[?25l\u(001b)[0m\u(001b)[2J\u(001b)[1;1H\u(001b)[2Kabc"
	_ => False
}
expect Screen.frame({ width: 1, height: 257 }, [], Hidden) == Err(InvalidSize)
expect Screen.frame(small, [], At({ x: 0, y: 2 })) == Err(InvalidCursor)
expect Screen.styled_frame(small, [[Style.span("abcdef", { fg: Red })]], Hidden).map_ok(|frame| frame.rows) == Ok(["\u(001b)[0;31;49mabcd\u(001b)[0m", ""])
expect Screen.frame(small, ["┌──┐extra", "│é\u(001b)│"], Hidden).map_ok(|frame| frame.rows) == Ok(["┌──┐", "│??│"])
expect match (Screen.styled_frame(small, [[Style.span("same", { fg: Red })]], Hidden), Screen.styled_frame(small, [[Style.span("same", { fg: Blue })]], Hidden)) {
	(Ok(before), Ok(after)) => Screen.render(After(before), after) == "\u(001b)[?25l\u(001b)[0m\u(001b)[1;1H\u(001b)[2K\u(001b)[0;34;49msame\u(001b)[0m"
	_ => False
}
