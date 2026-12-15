## Split only at an unquoted top-level separator, with balanced delimiters.
QuerySyntax :: [].{
	split : Str, Str -> Try(List(Str), [InvalidQuery, TooDeep])
	split = |text, separator| {
		if text.count_utf8_bytes() > 65536 or separator == "" {
			return Err(InvalidQuery)
		}
		read(text.to_utf8(), separator.to_utf8(), [], [], [], False, False)
	}
}

read : List(U8), List(U8), List(U8), List(Str), List(U8), Bool, Bool -> Try(List(Str), [InvalidQuery, TooDeep])
read = |bytes, separator, current, out, stack, quote, escape| match bytes {
	[] if quote or !stack.is_empty() => Err(InvalidQuery)
	[] => Ok(out.append(Str.from_utf8_lossy(current).trim()))
	[byte, .. as rest] => {
		if escape {
			return read(rest, separator, current.append(byte), out, stack, quote, False)
		}
		if quote and byte == '\\' {
			return read(rest, separator, current.append(byte), out, stack, quote, True)
		}
		if byte == '"' {
			return read(rest, separator, current.append(byte), out, stack, !quote, False)
		}
		if !quote and stack.is_empty() and bytes.take_first(separator.len()) == separator {
			return read(bytes.drop_first(separator.len()), separator, [], out.append(Str.from_utf8_lossy(current).trim()), stack, False, False)
		}
		if !quote and ['(', '[', '{'].contains(byte) {
			if stack.len() >= 64 {
				return Err(TooDeep)
			}
			closing = match byte {
				'(' => ')'
				'[' => ']'
				_ => '}'
			}
			return read(rest, separator, current.append(byte), out, stack.prepend(closing), False, False)
		}
		if !quote and [')', ']', '}'].contains(byte) {
			if stack.first() != Ok(byte) {
				return Err(InvalidQuery)
			}
			return read(rest, separator, current.append(byte), out, stack.drop_first(1), False, False)
		}
		read(rest, separator, current.append(byte), out, stack, quote, False)
	}
}

expect QuerySyntax.split(".a | map(.x | .y)", "|") == Ok([".a", "map(.x | .y)"])
expect QuerySyntax.split("\"a,b\", [1,2], {x: 1}", ",") == Ok(["\"a,b\"", "[1,2]", "{x: 1}"])
expect ["([)]", "\"open", ".a | ["].all(|text| QuerySyntax.split(text, "|").is_err())
