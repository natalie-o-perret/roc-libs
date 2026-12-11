## Strict bencode decoding (BEP 3), with byte-offset errors.
import Bencoded
import ByteOrder
import Scalars

Decode :: [].{

	## Decode one whole value. Rejects leading zeros, `-0`, a `+` sign,
	## unsorted dictionary keys, and anything left after the value.
	## Nesting is capped at 64 levels.
	decode : List(U8) -> Try(Bencoded, Bencoded.DecodeErr)
	decode = |bytes| {
		(value, next) = parse(bytes, 0, 0)?
		if (next == bytes.len()) Ok(value) else Err(TrailingBytes(next))
	}
}

max_depth : U64
max_depth = 64

## Parse the value starting at `pos`, returning it and the offset right after it.
parse : List(U8), U64, U64 -> Try((Bencoded, U64), Bencoded.DecodeErr)
parse = |bytes, pos, depth|
	if (depth > max_depth)
		Err(TooDeep(pos))
	else
		match bytes.get(pos) {
			Err(OutOfBounds) => Err(UnexpectedEnd)
			Ok('i') => Scalars.integer(bytes, pos + 1).map_ok(|(number, next)| (Integer(number), next))
			Ok('l') => parse_list(bytes, pos + 1, depth, [])
			Ok('d') => parse_dict(bytes, pos + 1, depth, Dict.empty(), First)
			Ok(byte) =>
				if (Scalars.is_digit(byte))
					Scalars.byte_string(bytes, pos).map_ok(|(string, next)| (ByteString(string), next))
				else
					Err(UnexpectedByte(pos))
		}

parse_list : List(U8), U64, U64, List(Bencoded) -> Try((Bencoded, U64), Bencoded.DecodeErr)
parse_list = |bytes, pos, depth, items| match bytes.get(pos) {
	Err(OutOfBounds) => Err(UnexpectedEnd)
	Ok('e') => Ok((List(items), pos + 1))
	Ok(_) => {
		(item, next) = parse(bytes, pos, depth + 1)?
		parse_list(bytes, next, depth, items.append(item))
	}
}

parse_dict : List(U8), U64, U64, Dict(List(U8), Bencoded), [First, After(List(U8))] -> Try((Bencoded, U64), Bencoded.DecodeErr)
parse_dict = |bytes, pos, depth, entries, previous| match bytes.get(pos) {
	Err(OutOfBounds) => Err(UnexpectedEnd)
	Ok('e') => Ok((Dictionary(entries), pos + 1))
	Ok(byte) =>
		if (Scalars.is_digit(byte).not())
			Err(UnexpectedByte(pos))
		else {
			(key, after_key) = Scalars.byte_string(bytes, pos)?
			in_order = match previous {
				First => True
				After(last_key) => ByteOrder.compare(last_key, key) == Before
			}
			if (in_order.not())
				Err(UnsortedKeys(pos))
			else {
				(item, next) = parse(bytes, after_key, depth + 1)?
				parse_dict(bytes, next, depth, entries.insert(key, item), After(key))
			}
		}
}

decode_str = |text| Decode.decode(Str.to_utf8(text))

bytes_of = |text| ByteString(Str.to_utf8(text))

expect decode_str("i42e") == Ok(Integer(42))
expect decode_str("4:spam") == Ok(bytes_of("spam"))
expect decode_str("l4:spami42ee") == Ok(List([bytes_of("spam"), Integer(42)]))
expect decode_str("lli1eee") == Ok(List([List([Integer(1)])]))
expect decode_str("d3:bar4:spam3:fooi42ee") == Ok(Dictionary(Dict.from_list([(Str.to_utf8("bar"), bytes_of("spam")), (Str.to_utf8("foo"), Integer(42))])))
expect decode_str("de") == Ok(Dictionary(Dict.empty()))
expect decode_str("d3:fooi1e3:bari2ee") == Err(UnsortedKeys(9))
expect decode_str("d3:fooi1e3:fooi2ee") == Err(UnsortedKeys(9))
expect decode_str("di1ei2ee") == Err(UnexpectedByte(1))
expect decode_str("l") == Err(UnexpectedEnd)
expect decode_str("x") == Err(UnexpectedByte(0))
expect decode_str("i1ei2e") == Err(TrailingBytes(3))
expect decode_str(Str.repeat("l", 65).concat(Str.repeat("e", 65))).is_ok()
expect decode_str(Str.repeat("l", 66).concat(Str.repeat("e", 66))) == Err(TooDeep(65))
