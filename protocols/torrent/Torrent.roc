## Bencode decoding and encoding, the format of .torrent files and tracker responses (BEP 3).
Torrent :: [].{

	## A decoded value. Byte strings stay bytes, since torrents carry binary
	## data such as piece hashes. Dictionary keys are byte strings too.
	Value := [Integer(I64), ByteString(List(U8)), List(List(Value)), Dictionary(Dict(List(U8), Value))].{
		is_eq : Value, Value -> Bool
		is_eq = |left, right| match (left, right) {
			(Integer(a), Integer(b)) => a == b
			(ByteString(a), ByteString(b)) => a == b
			(List(a), List(b)) => a == b
			(Dictionary(a), Dictionary(b)) => a == b
			_ => False
		}
	}

	## Where decoding failed, as a byte offset into the input.
	DecodeErr : [UnexpectedEnd, UnexpectedByte(U64), InvalidInteger(U64), InvalidLength(U64), UnsortedKeys(U64), TooDeep(U64), TrailingBytes(U64)]

	## Decode one whole value. Like the spec, this rejects leading zeros, `-0`,
	## a `+` sign, dictionary keys that aren't strictly sorted, and anything
	## left after the value. Nesting is capped at 64 levels.
	decode : List(U8) -> Try(Value, DecodeErr)
	decode = |bytes| {
		(value, next) = parse(bytes, 0, 0)?
		if (next == bytes.len()) Ok(value) else Err(TrailingBytes(next))
	}

	## Encode a value. Dictionary keys are written sorted, as the spec requires.
	encode : Value -> List(U8)
	encode = |value| match value {
		Integer(number) => Str.to_utf8("i${number.to_str()}e")
		ByteString(bytes) => Str.to_utf8("${bytes.len().to_str()}:").concat(bytes)
		List(items) => ['l'].concat(items.join_map(encode)).append('e')
		Dictionary(entries) => {
			sorted = entries.to_list().sort_with(|(left, _), (right, _)| compare_bytes(left, right))
			['d'].concat(sorted.join_map(|(key, item)| encode(ByteString(key)).concat(encode(item)))).append('e')
		}
	}
}

max_depth : U64
max_depth = 64

## Parse the value starting at `pos`, returning it and the offset right after it.
parse : List(U8), U64, U64 -> Try((Torrent.Value, U64), Torrent.DecodeErr)
parse = |bytes, pos, depth|
	if (depth > max_depth)
		Err(TooDeep(pos))
	else
		match bytes.get(pos) {
			Err(OutOfBounds) => Err(UnexpectedEnd)
			Ok('i') => parse_integer(bytes, pos + 1)
			Ok('l') => parse_list(bytes, pos + 1, depth, [])
			Ok('d') => parse_dict(bytes, pos + 1, depth, Dict.empty(), First)
			Ok(byte) =>
				if (is_digit(byte))
					parse_bytes(bytes, pos).map_ok(|(string, next)| (ByteString(string), next))
				else
					Err(UnexpectedByte(pos))
		}

parse_integer : List(U8), U64 -> Try((Torrent.Value, U64), Torrent.DecodeErr)
parse_integer = |bytes, start| {
	{ text, next } = text_until(bytes, start, 'e')?
	digits = text.drop_prefix("-")
	if (text == "-0" or is_digits(digits).not() or has_leading_zero(digits))
		Err(InvalidInteger(start))
	else
		I64.from_str(text)
			.map_ok(|number| (Integer(number), next))
			.map_err(|_| InvalidInteger(start))
}

## A byte string: `<length>:<bytes>`.
parse_bytes : List(U8), U64 -> Try((List(U8), U64), Torrent.DecodeErr)
parse_bytes = |bytes, start| {
	{ text, next } = text_until(bytes, start, ':')?
	valid = is_digits(text) and has_leading_zero(text).not()
	count = (if (valid) U64.from_str(text) else Err(BadNumStr)) ? |_| InvalidLength(start)
	# compare against what's left, so a huge length can't overflow
	if (count > bytes.len() - next)
		Err(UnexpectedEnd)
	else
		Ok((bytes.sublist({ start: next, len: count }), next + count))
}

parse_list : List(U8), U64, U64, List(Torrent.Value) -> Try((Torrent.Value, U64), Torrent.DecodeErr)
parse_list = |bytes, pos, depth, items| match bytes.get(pos) {
	Err(OutOfBounds) => Err(UnexpectedEnd)
	Ok('e') => Ok((List(items), pos + 1))
	Ok(_) => {
		(item, next) = parse(bytes, pos, depth + 1)?
		parse_list(bytes, next, depth, items.append(item))
	}
}

parse_dict : List(U8), U64, U64, Dict(List(U8), Torrent.Value), [First, After(List(U8))] -> Try((Torrent.Value, U64), Torrent.DecodeErr)
parse_dict = |bytes, pos, depth, entries, previous| match bytes.get(pos) {
	Err(OutOfBounds) => Err(UnexpectedEnd)
	Ok('e') => Ok((Dictionary(entries), pos + 1))
	Ok(byte) =>
		if (is_digit(byte).not())
			Err(UnexpectedByte(pos))
		else {
			(key, after_key) = parse_bytes(bytes, pos)?
			in_order = match previous {
				First => True
				After(last_key) => compare_bytes(last_key, key) == Before
			}
			if (in_order.not())
				Err(UnsortedKeys(pos))
			else {
				(item, next) = parse(bytes, after_key, depth + 1)?
				parse_dict(bytes, next, depth, entries.insert(key, item), After(key))
			}
		}
}

## The text between `start` and the next `terminator`, and the offset after it.
text_until : List(U8), U64, U8 -> Try({ text : Str, next : U64 }, Torrent.DecodeErr)
text_until = |bytes, start, terminator| {
	rest = bytes.drop_first(start)
	len = rest.find_first_index(|byte| byte == terminator).map_err(|_| UnexpectedEnd)?
	text = Str.from_utf8(rest.sublist({ start: 0, len })).map_err(|_| InvalidInteger(start))?
	Ok({ text, next: start + len + 1 })
}

is_digit : U8 -> Bool
is_digit = |byte| byte >= '0' and byte <= '9'

is_digits : Str -> Bool
is_digits = |text| text != "" and Str.to_utf8(text).all(is_digit)

has_leading_zero : Str -> Bool
has_leading_zero = |digits| digits.starts_with("0") and digits != "0"

## Raw byte order, which is how the spec sorts dictionary keys.
compare_bytes : List(U8), List(U8) -> [Before, Same, After]
compare_bytes = |left, right| match (left, right) {
	([], []) => Same
	([], _) => Before
	(_, []) => After
	([left_byte, .. as left_rest], [right_byte, .. as right_rest]) =>
		if (left_byte < right_byte)
			Before
		else if (left_byte > right_byte)
			After
		else
			compare_bytes(left_rest, right_rest)
}

decode_str : Str -> Try(Torrent.Value, Torrent.DecodeErr)
decode_str = |text| Torrent.decode(Str.to_utf8(text))

bytes_of : Str -> Torrent.Value
bytes_of = |text| ByteString(Str.to_utf8(text))

expect decode_str("i42e") == Ok(Integer(42))
expect decode_str("i-7e") == Ok(Integer(-7))
expect decode_str("i0e") == Ok(Integer(0))
expect decode_str("4:spam") == Ok(bytes_of("spam"))
expect decode_str("0:") == Ok(bytes_of(""))
expect decode_str("l4:spami42ee") == Ok(List([bytes_of("spam"), Integer(42)]))
expect decode_str("le") == Ok(List([]))
expect decode_str("lli1eee") == Ok(List([List([Integer(1)])]))
expect decode_str("d3:bar4:spam3:fooi42ee") == Ok(Dictionary(Dict.from_list([(Str.to_utf8("bar"), bytes_of("spam")), (Str.to_utf8("foo"), Integer(42))])))
expect decode_str("de") == Ok(Dictionary(Dict.empty()))
expect decode_str("d3:fooi1e3:bari2ee") == Err(UnsortedKeys(9))
expect decode_str("d3:fooi1e3:fooi2ee") == Err(UnsortedKeys(9))
expect decode_str("i-0e") == Err(InvalidInteger(1))
expect decode_str("i03e") == Err(InvalidInteger(1))
expect decode_str("i+3e") == Err(InvalidInteger(1))
expect decode_str("ie") == Err(InvalidInteger(1))
expect decode_str("04:spam") == Err(InvalidLength(0))
expect decode_str("5:spam") == Err(UnexpectedEnd)
expect decode_str("i42") == Err(UnexpectedEnd)
expect decode_str("l") == Err(UnexpectedEnd)
expect decode_str("x") == Err(UnexpectedByte(0))
expect decode_str("i1ei2e") == Err(TrailingBytes(3))
expect decode_str(Str.repeat("l", 65).concat(Str.repeat("e", 65))).is_ok()
expect decode_str(Str.repeat("l", 66).concat(Str.repeat("e", 66))) == Err(TooDeep(65))
expect Torrent.decode([0x33, 0x3A, 0x00, 0xFF, 0x10]) == Ok(ByteString([0x00, 0xFF, 0x10]))
expect Torrent.encode(Dictionary(Dict.from_list([(Str.to_utf8("zz"), Integer(1)), (Str.to_utf8("aa"), List([bytes_of("x")]))]))) == Str.to_utf8("d2:aal1:xe2:zzi1ee")
expect decode_str("d4:infod6:lengthi3e4:name1:aee").map_ok(Torrent.encode) == Ok(Str.to_utf8("d4:infod6:lengthi3e4:name1:aee"))
