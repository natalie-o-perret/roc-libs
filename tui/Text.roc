## Split valid UTF-8 into scalars without assuming their terminal column widths.
Text :: [].{
	chars : Str -> List(Str)
	chars = |text| {
		out = Str.to_utf8(text).fold(
			{ parts: [], current: [] },
			|state, byte| {
				if byte < 128 or byte >= 192 {
					parts = if (state.current.is_empty()) state.parts else state.parts.append(Str.from_utf8_lossy(state.current))
					{ parts, current: [byte] }
				} else { ..state, current: state.current.append(byte) }
			},
		)
		if (out.current.is_empty()) out.parts else out.parts.append(Str.from_utf8_lossy(out.current))
	}
	# shortcut: one ASCII cell per scalar, add Unicode width tables before rendering wide or combining glyphs.
	cells : Str -> Str
	cells = |text| Str.join_with(
		chars(text).map(
			|char| {
				bytes = Str.to_utf8(char)
				if (bytes.len() == 1 and bytes.first().ok_or(0) >= 32 and bytes.first().ok_or(0) <= 126) char else "?"
			},
		),
		"",
	)
}

expect Text.chars("aé🙂") == ["a", "é", "🙂"]
expect Text.chars("") == []
expect Text.cells("é🙂e\u(0301)\u(001b)[31m\n\u(009b)") == "??e??[31m??"
