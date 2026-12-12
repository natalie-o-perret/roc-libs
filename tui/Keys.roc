## Feed arbitrary byte chunks. Finish only on EOF or an application-owned timeout.
import Mouse

Keys :: [].{
	Key : [Text(Str), Enter, Backspace, Delete, Left, Right, Up, Down, Home, End, Tab, Escape, Interrupt, Mouse(Mouse.Event), Unknown]
	State : [Ready, Esc, Sequence(List(U8)), Discard, Utf8(List(U8), U8)]
	empty : State
	empty = Ready
	feed : State, List(U8) -> { state : State, keys : List(Key) }
	feed = |state, bytes| bytes.fold(
		{ state, keys: [] },
		|out, byte| {
			(next, keys) = step(out.state, byte)
			{ state: next, keys: out.keys.concat(keys) }
		},
	)
	finish : State -> List(Key)
	finish = |state| match state {
		Ready => []
		Esc => [Escape]
		_ => [Unknown]
	}
}

step : Keys.State, U8 -> (Keys.State, List(Keys.Key))
step = |state, byte| if (byte == 3) (Ready, [Interrupt]) else match state {
	Ready => match byte {
		27 => (Esc, [])
		10 | 13 => (Ready, [Enter])
		8 | 127 => (Ready, [Backspace])
		9 => (Ready, [Tab])
		_ if byte >= 32 and byte <= 126 => (Ready, [Text(Str.from_utf8_lossy([byte]))])
		_ if byte >= 194 and byte < 224 => (Utf8([byte], 2), [])
		_ if byte >= 224 and byte < 240 => (Utf8([byte], 3), [])
		_ if byte >= 240 and byte <= 244 => (Utf8([byte], 4), [])
		_ => (Ready, [Unknown])
	}
	Esc => if (byte == '[' or byte == 'O') (Sequence([byte]), []) else {
		(next, keys) = step(Ready, byte)
		(next, keys.prepend(Escape))
	}
	Sequence(bytes) => match byte {
		_ if byte >= 64 and byte <= 126 => (Ready, [sequence(bytes.append(byte))])
		_ if byte < 32 or byte > 63 => (Ready, [Unknown])
		_ if bytes.len() >= 32 => (Discard, [Unknown])
		_ => (Sequence(bytes.append(byte)), [])
	}
	Discard => if (byte >= 64 and byte <= 126 or byte < 32) (Ready, []) else (Discard, [])
	Utf8(bytes, size) => if byte >= 128 and byte <= 191 {
		all = bytes.append(byte)
		if (all.len() == size.to_u64()) (
			Ready,
			[
				match Str.from_utf8(all) {
					Ok(text) => Text(text)
					Err(_) => Unknown
				},
			],
		) else (Utf8(all, size), [])
	} else {
		(next, keys) = step(Ready, byte)
		(next, keys.prepend(Unknown))
	}
}

sequence : List(U8) -> Keys.Key
sequence = |bytes| match bytes {
	['[', '<', .. as payload] => match Mouse.read(payload) {
		Ok(event) => Mouse(event)
		Err(_) => Unknown
	}
	['[', 'A'] | ['O', 'A'] => Up
	['[', 'B'] | ['O', 'B'] => Down
	['[', 'C'] | ['O', 'C'] => Right
	['[', 'D'] | ['O', 'D'] => Left
	['[', 'H'] | ['O', 'H'] | ['[', '1', '~'] | ['[', '7', '~'] => Home
	['[', 'F'] | ['O', 'F'] | ['[', '4', '~'] | ['[', '8', '~'] => End
	['[', '3', '~'] => Delete
	_ => Unknown
}

expect Keys.feed(Ready, [27, 91]).state == Sequence([91])
expect Keys.feed(Sequence([91]), [68, 3]).keys == [Left, Interrupt]
expect Keys.feed(Ready, [195]).state == Utf8([195], 2)
expect Keys.feed(Ready, [224]).state == Utf8([224], 3)
expect Keys.feed(Ready, [240]).state == Utf8([240], 4)
expect Keys.feed(Utf8([195], 2), [169]).keys == [Text("é")]
expect Keys.feed(Ready, [224, 128, 128, 255, 97]).keys == [Unknown, Unknown, Text("a")]
expect Keys.feed(Utf8([195], 2), [3]).keys == [Interrupt]
expect Keys.feed(Sequence([91]), [3]).keys == [Interrupt]
expect Keys.feed(Ready, Str.to_utf8("\u(001b)[3~\u(001b)OF\t\r\u(007f)")).keys == [Delete, End, Tab, Enter, Backspace]
expect Keys.finish(Esc) == [Escape]
expect Keys.finish(Utf8([195], 2)) == [Unknown]
expect Keys.feed(Ready, [27, 91].concat(List.repeat(49, 1000)).concat([126, 97])) == { state: Ready, keys: [Unknown, Text("a")] }
