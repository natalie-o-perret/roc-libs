import YamlLex

YamlLines :: [].{
	State : [Plain, Quoted(U8, Bool), Comment]
	read : Str, YamlLex.Version -> Try(List(YamlLex.Line), YamlLex.Err)
	read = |text, version| {
		bytes = Str.to_utf8(text)
		content = if (bytes.take_first(3) == [0xEF, 0xBB, 0xBF]) bytes.drop_first(3) else bytes
		collect(content, [], [], 1, version, Plain)
	}
}

collect : List(U8), List(U8), List(YamlLex.Line), U64, YamlLex.Version, YamlLines.State -> Try(List(YamlLex.Line), YamlLex.Err)
collect = |bytes, current, out, number, version, state| match bytes {
	[] => add(current, out, number)
	['\r', '\n', .. as rest] => collect(rest, [], add(current, out, number)?, number + 1, version, Plain)
	['\n', .. as rest] | ['\r', .. as rest] => collect(rest, [], add(current, out, number)?, number + 1, version, Plain)
	[0xC2, 0x85, .. as rest] if version == V1_1 => collect(rest, [], add(current, out, number)?, number + 1, version, Plain)
	[0xE2, 0x80, byte, .. as rest] if version == V1_1 and (byte == 0xA8 or byte == 0xA9) => collect(rest, [], add(current, out, number)?, number + 1, version, Plain)
	[byte, .. as rest] => {
		json_only = byte == 127 or (
			byte == 0xC2 and match rest {
				[next, ..] => next >= 0x80 and next <= 0x9F and next != 0x85
				_ => False
			}
		) or (
			byte == 0xEF and match rest {
				[0xBF, last, ..] => last == 0xBE or last == 0xBF
				_ => False
			}
		)
		quoted = match state {
			Quoted(_, _) => True
			_ => False
		}
		bad = (byte < 32 and byte != '\t') or (json_only and !(version == V1_2 and quoted))
		_ = (if (!bad) Ok({}) else Err(InvalidYaml(number)))?
		collect(rest, current.append(byte), out, number, version, advance(state, byte, current))
	}
}

add : List(U8), List(YamlLex.Line), U64 -> Try(List(YamlLex.Line), YamlLex.Err)
add = |bytes, out, number| {
	indent = indentation(bytes, 0)
	_ = (if (bytes.get(indent) == Ok('\t')) Err(InvalidYaml(number)) else Ok({}))?
	content = YamlLex.comment(Str.from_utf8_lossy(bytes.drop_first(indent)))
	if (content == "") Ok(out) else Ok(out.append({ indent, text: content, number }))
}

indentation : List(U8), U64 -> U64
indentation = |bytes, pos| if (bytes.get(pos) == Ok(' ')) indentation(bytes, pos + 1) else pos

advance : YamlLines.State, U8, List(U8) -> YamlLines.State
advance = |state, byte, previous| match state {
	Comment => Comment
	Quoted(quote, True) => Quoted(quote, False)
	Quoted('"', False) if byte == '\\' => Quoted('"', True)
	Quoted(quote, False) => if (byte == quote) Plain else Quoted(quote, False)
	Plain if byte == '#' and (previous.is_empty() or previous.last() == Ok(' ') or previous.last() == Ok('\t')) => Comment
	Plain if byte == '"' or byte == '\'' => Quoted(byte, False)
	_ => Plain
}
