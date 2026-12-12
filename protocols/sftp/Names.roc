## A NAME reply has a count, then filename / longname / attributes triples.
import ResponseTypes
import AttrDecode
import AttrEncode
import Fields

Names :: [].{
	read : List(U8) -> Try((List(ResponseTypes.Entry), List(U8)), [Incomplete, UnsupportedFlags(U32)])
	read = |bytes| {
		(count, rest) = Fields.u32(bytes)?
		if count.to_u64() > rest.len() // 12 {
			return Err(Incomplete)
		}
		collect(rest, count, [])
	}

	write : List(ResponseTypes.Entry) -> Try(List(U8), [TooLarge])
	write = |entries| {
		if entries.len() > Fields.max_packet_size // 12 {
			return Err(TooLarge)
		}
		entries.fold_try(
			Fields.bytes32(entries.len().to_u32_wrap()),
			|out, entry| {
				with_name = Fields.append_string(out, entry.filename)?
				with_longname = Fields.append_string(with_name, entry.longname)?
				attrs = AttrEncode.write(entry.attrs)?
				Fields.append_bytes(with_longname, attrs)
			},
		)
	}
}

collect : List(U8), U32, List(ResponseTypes.Entry) -> Try((List(ResponseTypes.Entry), List(U8)), [Incomplete, UnsupportedFlags(U32)])
collect = |bytes, remaining, out| match remaining {
	0 => Ok((out, bytes))
	_ => {
		(filename, after_filename) = Fields.string(bytes)?
		(longname, after_longname) = Fields.string(after_filename)?
		(attrs, rest) = AttrDecode.read(after_longname)?
		collect(rest, remaining - 1, out.append({ filename, longname, attrs }))
	}
}

expect Names.read([0, 0, 0, 0, 9]) == Ok(([], [9]))
expect Names.read([0xFF, 0xFF, 0xFF, 0xFF]) == Err(Incomplete)
