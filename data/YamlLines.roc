import YamlLex

YamlLines :: [].{
	read : Str -> Try(List(YamlLex.Line), YamlLex.Err)
	read = |text| {
		bytes = Str.to_utf8(text)
		content = if (bytes.take_first(3) == [0xEF, 0xBB, 0xBF]) bytes.drop_first(3) else bytes
		collect(content, [], [], 1)
	}
}

collect : List(U8), List(U8), List(YamlLex.Line), U64 -> Try(List(YamlLex.Line), YamlLex.Err)
collect = |bytes, current, out, number| match bytes {
	[] => add(current, out, number)
	['\r', '\n', .. as rest] => collect(rest, [], add(current, out, number)?, number + 1)
	['\n', .. as rest] | ['\r', .. as rest] => collect(rest, [], add(current, out, number)?, number + 1)
	[byte, .. as rest] => {
		bad = (byte < 32 and byte != '\t') or byte == 127 or (
			byte == 0xC2 and match rest {
				[next, ..] => next >= 0x80 and next <= 0x9F and next != 0x85
				_ => False
			}
		)
		_ = (if (!bad) Ok({}) else Err(InvalidYaml(number)))?
		collect(rest, current.append(byte), out, number)
	}
}

add : List(U8), List(YamlLex.Line), U64 -> Try(List(YamlLex.Line), YamlLex.Err)
add = |bytes, out, number| {
	text = Str.from_utf8_lossy(bytes)
	_ = (if (text.contains("\u(FFFE)") or text.contains("\u(FFFF)")) Err(InvalidYaml(number)) else Ok({}))?
	indent = indentation(bytes, 0)
	_ = (if (bytes.get(indent) == Ok('\t')) Err(InvalidYaml(number)) else Ok({}))?
	content = YamlLex.comment(Str.from_utf8_lossy(bytes.drop_first(indent)))
	if (content == "") Ok(out) else Ok(out.append({ indent, text: content, number }))
}

indentation : List(U8), U64 -> U64
indentation = |bytes, pos| if (bytes.get(pos) == Ok(' ')) indentation(bytes, pos + 1) else pos
