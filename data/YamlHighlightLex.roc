## Scan validated YAML with flow-container context and versioned scalar resolution.
import HighlightSource
import SyntaxHighlight
import YamlLex
import YamlScalar
import YamlHighlightText

YamlHighlightLex :: [].{
	read : List(U8), YamlLex.Version -> Try(List(SyntaxHighlight.Token), YamlLex.Err)
	read = |bytes, version| {
		bom = bytes.take_first(3) == [0xEF, 0xBB, 0xBF]
		start = if (bom) 3 else 0
		out = if (bom) [HighlightSource.token(bytes, 0, 3, Plain)] else []
		scan(bytes, start, [], version, out)
	}
}

Stack : List([Array, Key, AfterKey, Value])

scan : List(U8), U64, Stack, YamlLex.Version, List(SyntaxHighlight.Token) -> Try(List(SyntaxHighlight.Token), YamlLex.Err)
scan = |bytes, pos, stack, version, out| match bytes.get(pos) {
	Err(_) => Ok(out)
	Ok(byte) => {
		(kind, next, updated) = step(bytes, pos, byte, stack, version)?
		scan(bytes, next, updated, version, out.append(HighlightSource.token(bytes, pos, next, kind)))
	}
}

step : List(U8), U64, U8, Stack, YamlLex.Version -> Try((SyntaxHighlight.Kind, U64, Stack), YamlLex.Err)
step = |bytes, pos, byte, stack, version| {
	after_space = YamlHighlightText.space(bytes, pos, version)
	if after_space > pos {
		return Ok((Plain, after_space, stack))
	}
	match byte {
		'#' => Ok((Comment, YamlHighlightText.line_end(bytes, pos, version), stack))
		'%' => Ok((Tag, YamlHighlightText.plain_end(bytes, pos, False, False, version), stack))
		'[' => Ok((Punctuation, pos + 1, stack.prepend(Array)))
		'{' => Ok((Punctuation, pos + 1, stack.prepend(Key)))
		']' | '}' => Ok((Punctuation, pos + 1, stack.drop_first(1)))
		',' if !stack.is_empty() => Ok((Punctuation, pos + 1, if (stack.first() == Ok(Value)) stack.drop_first(1).prepend(Key) else stack))
		':' if stack.first() == Ok(AfterKey) or YamlHighlightText.colon(bytes, pos, False) or YamlHighlightText.line_break(bytes, pos + 1, version) > 0 => Ok((Punctuation, pos + 1, if (stack.first() == Ok(AfterKey)) stack.drop_first(1).prepend(Value) else stack))
		'-' if YamlHighlightText.space(bytes, pos + 1, version) > pos + 1 or pos + 1 == bytes.len() => Ok((Punctuation, pos + 1, stack))
		'"' | '\'' => {
			(_, next) = YamlLex.quoted(bytes, pos, 1)?
			kind = if (bytes.get(YamlLex.space(bytes, next)) == Ok(':')) Key else String
			updated = if (kind == Key and stack.first() == Ok(Key)) stack.drop_first(1).prepend(AfterKey) else stack
			Ok((kind, next, updated))
		}
		_ => plain(bytes, pos, stack, version)
	}
}

plain : List(U8), U64, Stack, YamlLex.Version -> Try((SyntaxHighlight.Kind, U64, Stack), YamlLex.Err)
plain = |bytes, pos, stack, version| {
	end = YamlHighlightText.plain_end(bytes, pos, !stack.is_empty(), stack.first() == Ok(Key), version)
	next = YamlHighlightText.trim_end(bytes, pos, end)
	text = HighlightSource.text(bytes, pos, next)
	if YamlHighlightText.line_start(bytes, pos, version) and (text == "---" or text == "...") {
		return Ok((Punctuation, next, stack))
	}
	if bytes.get(end) == Ok(':') {
		updated = if (stack.first() == Ok(Key)) stack.drop_first(1).prepend(AfterKey) else stack
		return Ok((Key, next, updated))
	}
	value = YamlScalar.plain(text, 1, version)?
	kind = match value {
		Boolean(_) => Boolean
		Number(_) => Number
		Null => Null
		_ => String
	}
	Ok((kind, next, stack))
}
