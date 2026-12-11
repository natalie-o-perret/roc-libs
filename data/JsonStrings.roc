## Use Roc's JSON codec for escaping, Unicode and surrogate pairs.
import JsonScalars

JsonStrings :: [].{
	read : List(U8), U64 -> Try((Str, U64), [InvalidJson(U64)])
	read = |bytes, start| {
		next = JsonScalars.string(bytes, start + 1)?
		token = Str.from_utf8_lossy(bytes.sublist({ start, len: next - start }))
		value : Str
		value = Encoding.Json.parse(token) ? |_| InvalidJson(start)
		Ok((value, next))
	}

	quote : Str -> Str
	quote = Encoding.Json.to_str
}

expect JsonStrings.quote("<>&\n\"") == "\"<>&\\n\\\"\""
expect JsonStrings.read(Str.to_utf8("\"\\ud83d\\ude00\""), 0) == Ok(("😀", 14))
