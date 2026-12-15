## Source-preserving JSON highlighting, validated as RFC 8259 before rendering.
import JsonScalars
import JsonValidator
import SyntaxHighlight

JsonHighlight :: [].{
	Err : [InvalidJson(U64), InvalidUtf8(U64), TooDeep]

	tokens : Str -> Try(List(SyntaxHighlight.Token), Err)
	tokens = |source| {
		bytes = Str.to_utf8(source)
		_ = JsonValidator.check_version(bytes, Rfc8259)?
		scan(bytes, 0, [])
	}

	## No reformatting or value conversion. Control characters are escaped.
	render : Str, Bool -> Try(Str, Err)
	render = |source, colour| {
		parts = tokens(source)?
		Ok(SyntaxHighlight.render(parts, colour))
	}
}

scan : List(U8), U64, List(SyntaxHighlight.Token) -> Try(List(SyntaxHighlight.Token), JsonHighlight.Err)
scan = |bytes, pos, out| match bytes.get(pos) {
	Err(OutOfBounds) => Ok(out)
	Ok(byte) => {
		(kind, next) = token(bytes, pos, byte)?
		text = Str.from_utf8_lossy(bytes.sublist({ start: pos, len: next - pos }))
		scan(bytes, next, out.append({ kind, text }))
	}
}

token : List(U8), U64, U8 -> Try((SyntaxHighlight.Kind, U64), JsonHighlight.Err)
token = |bytes, pos, byte| match byte {
	'"' => {
		next = JsonScalars.string(bytes, pos + 1)?
		kind = if (bytes.get(whitespace(bytes, next)) == Ok(':')) Key else String
		Ok((kind, next))
	}
	'-' | '0' | '1' | '2' | '3' | '4' | '5' | '6' | '7' | '8' | '9' => {
		next = JsonScalars.number(bytes, pos)?
		Ok((Number, next))
	}
	't' => Ok((Boolean, pos + 4))
	'f' => Ok((Boolean, pos + 5))
	'n' => Ok((Null, pos + 4))
	' ' | '\t' | '\r' | '\n' => Ok((Plain, whitespace(bytes, pos)))
	_ => Ok((Punctuation, pos + 1))
}

whitespace : List(U8), U64 -> U64
whitespace = |bytes, pos| match bytes.get(pos) {
	Ok(' ') | Ok('\t') | Ok('\r') | Ok('\n') => whitespace(bytes, pos + 1)
	_ => pos
}

expect JsonHighlight.render("{\"x\":1}", True) == Ok("{\u(001b)[36m\"x\"\u(001b)[0m:\u(001b)[33m1\u(001b)[0m}")
expect JsonHighlight.render("[1,]", True) == Err(InvalidJson(3))
expect JsonHighlight.render("", False) == Err(InvalidJson(0))
expect JsonHighlight.render("{} []", True) == Err(InvalidJson(3))
expect JsonHighlight.render("\"\u(001b)[31m\"", True) == Err(InvalidJson(1))
expect JsonHighlight.render("\"é😀\u(009b)\"", False) == Ok("\"é😀\\u009b\"")
expect JsonHighlight.render(" \r\n{\"z\":1.00e+9, \"z\":-0,\"a\":[]}\t", False) == Ok(" \r\n{\"z\":1.00e+9, \"z\":-0,\"a\":[]}\t")
expect JsonHighlight.tokens("{\"a\" \n: [\"b\",true,false,null]}").map_ok(|parts| parts.map(|part| part.kind)) == Ok([Punctuation, Key, Plain, Punctuation, Plain, Punctuation, String, Punctuation, Boolean, Punctuation, Boolean, Punctuation, Null, Punctuation, Punctuation])
expect JsonHighlight.render("\"\\\"\\u001b\\\\\"", False) == Ok("\"\\\"\\u001b\\\\\"")

expect {
	sources = ["null", "true", "false", "-12.5E-03", "[]", "{}", "\"\\ud800\"", "{\"é😀\": [\"x:y\", {}, 9007199254740993]}", "\"\\b\\f\\n\\r\\t\\/\""]
	sources.all(
		|source| match JsonHighlight.tokens(source) {
			Err(_) => False
			Ok(parts) => {
				plain = SyntaxHighlight.render(parts, False)
				coloured = SyntaxHighlight.render(parts, True)
				stripped = ["\u(001b)[36m", "\u(001b)[32m", "\u(001b)[33m", "\u(001b)[35m", "\u(001b)[0m"].fold(coloured, |text, code| text.replace_each(code, ""))
				Str.join_with(parts.map(|part| part.text), "") == source and plain == source and stripped == source
			}
		},
	)
}

expect {
	source = Str.repeat("[", 10000).concat(Str.repeat("]", 10000))
	JsonHighlight.render(source, False) == Ok(source)
}
expect JsonHighlight.render(Str.repeat("[", 10001).concat(Str.repeat("]", 10001)), True) == Err(TooDeep)
