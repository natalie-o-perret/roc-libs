## application/x-www-form-urlencoded with ordered, repeated fields.
Form :: [].{
	encode : List((Str, Str)) -> Str
	encode = |pairs| Str.join_with(pairs.map(|(key, value)| "${component(key)}=${component(value)}"), "&")
	decode : Str -> Try(List((Str, Str)), [InvalidPercent, InvalidUtf8])
	decode = |text| text.split_on("&").keep_if(|part| part != "").map_try(
		|part| {
			(key, value) = match part.split_first("=") {
				Ok(parts) => (parts.before, parts.after)
				Err(_) => (part, "")
			}
			Ok((read(key.to_utf8(), [])?, read(value.to_utf8(), [])?))
		},
	)
	component : Str -> Str
	component = |text| Str.join_with(
		text.to_utf8().map(
			|b| {
				if b == ' ' {
					return "+"
				}
				if (b >= 'a' and b <= 'z') or (b >= 'A' and b <= 'Z') or (b >= '0' and b <= '9') or "-._~".to_utf8().contains(b) {
					return Str.from_utf8_lossy([b])
				}
				hex = "0123456789ABCDEF".to_utf8()
				Str.from_utf8_lossy(['%', hex.get((b // 16).to_u64()).ok_or('0'), hex.get((b % 16).to_u64()).ok_or('0')])
			},
		),
		"",
	)
}

read : List(U8), List(U8) -> Try(Str, [InvalidPercent, InvalidUtf8])
read = |bytes, out| match bytes {
	[] => Str.from_utf8(out).map_err(|_| InvalidUtf8)
	['+', .. as rest] => read(rest, out.append(' '))
	['%', high, low, .. as rest] => read(rest, out.append(hex(high)? * 16 + hex(low)?))
	['%', ..] => Err(InvalidPercent)
	[byte, .. as rest] => read(rest, out.append(byte))
}

hex = |byte| {
	if byte >= '0' and byte <= '9' {
		return Ok(byte - '0')
	}
	if byte >= 'a' and byte <= 'f' {
		return Ok(byte - 'a' + 10)
	}
	if byte >= 'A' and byte <= 'F' {
		return Ok(byte - 'A' + 10)
	}
	Err(InvalidPercent)
}

expect Form.encode([("q", "a b+é"), ("q", ""), ("", "=")]) == "q=a+b%2B%C3%A9&q=&=%3D"
expect Form.decode("x=1&x=2&flag&empty=&=x&&") == Ok([("x", "1"), ("x", "2"), ("flag", ""), ("empty", ""), ("", "x")])
expect Form.decode("x=%c3%a9+%2B") == Ok([("x", "é +")])
expect ["x=%", "x=%0", "x=%GG", "x=%ff", "x=%C0%AF"].all(|text| Form.decode(text).is_err())
expect {
	pairs = [("a&b", "c=d?#/\u(0000)"), ("emoji", "🙂"), ("q", ""), ("q", "雪")]
	Form.decode(Form.encode(pairs)) == Ok(pairs)
}
