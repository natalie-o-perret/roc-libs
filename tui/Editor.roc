import Keys
import Text

Editor :: [].{
	State : { text : Str, cursor : U64 }
	empty : State
	empty = { text: "", cursor: 0 }

	## Cursor counts Unicode scalars, not bytes or grapheme clusters. Limit is 4096 scalars.
	update : State, Keys.Key -> State
	update = |state, key| {
		chars = Text.chars(state.text)
		cursor = state.cursor.min(chars.len())
		before = chars.take_first(cursor)
		after = chars.drop_first(cursor)
		match key {
			Text(text) => {
				insert = Text.chars(text).keep_if(
					|char| {
						bytes = Str.to_utf8(char)
						match bytes {
							[byte] => byte >= 32 and byte < 127
							_ => !(bytes.len() == 2 and bytes.first() == Ok(194) and bytes.last().ok_or(0) <= 159)
						}
					},
				).take_first(if (chars.len() < 4096) 4096 - chars.len() else 0)
				{ text: Str.join_with(before.concat(insert).concat(after), ""), cursor: cursor + insert.len() }
			}
			Left => { ..state, cursor: if (cursor > 0) cursor - 1 else 0 }
			Right => { ..state, cursor: (cursor + 1).min(chars.len()) }
			Home => { ..state, cursor: 0 }
			End => { ..state, cursor: chars.len() }
			Backspace if cursor > 0 => { text: Str.join_with(before.drop_last(1).concat(after), ""), cursor: cursor - 1 }
			Delete => { text: Str.join_with(before.concat(after.drop_first(1)), ""), cursor }
			_ => { ..state, cursor }
		}
	}

	## Horizontal scrolling leaves the cursor inside the input row, even at its end.
	view : State, U64 -> { text : Str, cursor : U64 }
	view = |state, width| {
		chars = Text.cells(state.text)
		cursor = state.cursor.min(chars.len())
		start = if (width > 0 and cursor >= width) cursor - width + 1 else 0
		{ text: Str.join_with(chars.drop_first(start).take_first(width), ""), cursor: if (width == 0) 0 else cursor - start }
	}

	## Position the cursor at a visible column in a horizontally scrolled input row.
	click : State, U64, U64 -> State
	click = |state, width, column| {
		count = Text.chars(state.text).len()
		current = state.cursor.min(count)
		start = current - view(state, width).cursor
		{ ..state, cursor: (start + column.min(width.minus_saturated(1))).min(count) }
	}
}

expect Editor.update(Editor.empty, Text("aé🙂")) == { text: "aé🙂", cursor: 3 }
expect Editor.update({ text: "aé🙂", cursor: 2 }, Backspace) == { text: "a🙂", cursor: 1 }
expect Editor.update({ text: "aé🙂", cursor: 1 }, Delete) == { text: "a🙂", cursor: 1 }
expect Editor.update(Editor.empty, Backspace) == Editor.empty
expect Editor.update(Editor.empty, Left) == Editor.empty
expect Editor.update(Editor.empty, Text("a\n\u(001b)\u(009b)b")) == { text: "ab", cursor: 2 }
expect Editor.update({ text: "a", cursor: U64.highest }, Right) == { text: "a", cursor: 1 }
expect Editor.update(Editor.empty, Text(Str.repeat("a", 5000))).text.count_utf8_bytes() == 4096
expect Editor.view({ text: "abcdef", cursor: 6 }, 4) == { text: "def", cursor: 3 }
expect Editor.view({ text: "abcdef", cursor: 0 }, 0) == { text: "", cursor: 0 }
expect Editor.click({ text: "abcdef", cursor: 6 }, 4, 0).cursor == 3
expect Editor.click({ text: "aé🙂", cursor: 3 }, 10, 1).cursor == 1
expect Editor.click({ text: "a", cursor: 1 }, 0, U64.highest).cursor == 1
expect Editor.view({ text: "┌──┐", cursor: 4 }, 3) == { text: "─┐", cursor: 2 }
