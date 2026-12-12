## Pure terminal UI building blocks. Applications own terminal I/O and timing.
import Keys
import Editor
import Screen
import Style
import Table
import Mouse
import Text
import Clicks

Tui :: [].{
	Keys : Keys
	Editor : Editor
	Screen : Screen
	Style : Style
	Table : Table
	Mouse : Mouse
	Clicks : Clicks
}

expect {
	bytes = Str.to_utf8("\u(001b)[<0;3;12M\u(001b)[<65;4;6M")
	whole = Keys.feed(Keys.empty, bytes)
	bytes.map_with_index(
		|_, index| {
			first = Keys.feed(Keys.empty, bytes.take_first(index))
			second = Keys.feed(first.state, bytes.drop_first(index))
			first.keys.concat(second.keys) == whole.keys and second.state == whole.state
		},
	).all(|same| same) and whole.keys.len() == 2
}

## Every transport split must decode identically, including inside UTF-8 and CSI.
expect {
	bytes = Str.to_utf8("abé🙂\u(001b)[D\u(001b)[3~\u(001b)OH\t\r\u(007f)\u(0003)")
	whole = Keys.feed(Keys.empty, bytes)
	bytes.map_with_index(
		|_, index| {
			first = Keys.feed(Keys.empty, bytes.take_first(index))
			second = Keys.feed(first.state, bytes.drop_first(index))
			first.keys.concat(second.keys) == whole.keys and second.state == whole.state
		},
	).all(|same| same)
}
expect {
	bytes = Str.to_utf8("aé🙂\u(001b)[D\u(007f)\r")
	one_byte = bytes.fold(
		{ state: Keys.empty, keys: [] },
		|out, byte| {
			decoded = Keys.feed(out.state, [byte])
			{ state: decoded.state, keys: out.keys.concat(decoded.keys) }
		},
	)
	one_byte == Keys.feed(Keys.empty, bytes)
}
expect {
	state = Editor.update(Editor.empty, Text("aé🙂┌─┐"))
	[0, 1, 2, 3, 4, 5, 6, 7, 8, 9].all(
		|width| {
			view = Editor.view(state, width)
			Text.chars(view.text).len() <= width and (width == 0 or view.cursor < width)
		},
	)
}
