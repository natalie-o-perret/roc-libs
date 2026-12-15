## RFC 6901 string syntax, not the URI fragment representation.
DataPointer :: [].{
	decode : Str -> Try(List(Str), [InvalidPointer, TooDeep])
	decode = |text| {
		if text == "" {
			return Ok([])
		}
		if !text.starts_with("/") {
			return Err(InvalidPointer)
		}
		parts = text.drop_prefix("/").split_on("/")
		if parts.len() > 128 {
			return Err(TooDeep)
		}
		parts.map_try(|part| unescape(part.to_utf8(), []).map_ok(Str.from_utf8_lossy))
	}
	index : Str -> Try(U64, [InvalidPointer])
	index = |text| {
		if text == "" or (text.starts_with("0") and text != "0") {
			return Err(InvalidPointer)
		}
		if !text.to_utf8().all(|b| b >= '0' and b <= '9') {
			return Err(InvalidPointer)
		}
		U64.from_str(text).map_err(|_| InvalidPointer)
	}
}

unescape : List(U8), List(U8) -> Try(List(U8), [InvalidPointer])
unescape = |bytes, out| match bytes {
	[] => Ok(out)
	['~', '0', .. as rest] => unescape(rest, out.append('~'))
	['~', '1', .. as rest] => unescape(rest, out.append('/'))
	['~', ..] => Err(InvalidPointer)
	[byte, .. as rest] => unescape(rest, out.append(byte))
}

expect DataPointer.decode("") == Ok([])
expect DataPointer.decode("/") == Ok([""])
expect DataPointer.decode("/a~1b/~01/é") == Ok(["a/b", "~1", "é"])
expect ["a", "#/%2F", "/~", "/~2"].all(|text| DataPointer.decode(text).is_err())
expect DataPointer.decode(Str.repeat("/x", 129)) == Err(TooDeep)
expect ["", "-", "00", "01", "-1", "+1", "0x10", "1_0", "18446744073709551616"].all(|text| DataPointer.index(text).is_err())
