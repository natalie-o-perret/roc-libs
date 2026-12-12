## Independent wire fixtures. Do not use the library's field writers here.
import sftp.Sftp

Fixtures :: [].{
	check : Bool, Str -> Try({}, [AssertionFailed(Str)])
	check = |condition, label| if (condition) Ok({}) else Err(AssertionFailed(label))

	word : U64, U64 -> List(U8)
	word = |value, count| {
		(_, bytes) = List.repeat(0, count).fold((value, []), |(remaining, out), _| (remaining // 256, out.prepend((remaining % 256).to_u8_wrap())))
		bytes
	}

	string : List(U8) -> List(U8)
	string = |bytes| word(bytes.len(), 4).concat(bytes)

	frame : U8, List(U8) -> List(U8)
	frame = |kind, payload| word(payload.len() + 1, 4)
		.append(kind)
		.concat(payload)

	verify : {} -> Try({}, _)
	verify = |_| {
		_ = List.repeat(0, 100).map_with_index(|_, index| index).fold_try(
			{},
			|_, index| {
				payload = binary(index, (index * 419) % 4096)
				bytes = frame(250, payload)
				decoded = Sftp.decode(bytes)?
				_ = check(decoded == { packet: { kind: 250, payload }, rest: [] }, "binary frame decode")?
				check(Sftp.encode(decoded.packet)? == bytes, "binary frame encode")
			},
		)?
		List.repeat(0, 32).map_with_index(|_, index| index).fold_try(
			{},
			|_, index| {
				bits = index % 16
				extra = index >= 16
				flags = bits + (if (extra) 0x80000000 else 0)
				pairs = if (index % 3 == 0) [] else [([0xFF, 0, index.to_u8_wrap()], [0, 0xFE]), ([], [])]
				attrs = {
					size: if (bits % 2 == 1) Present(0xFEDCBA9876543210) else Absent,
					owner: if ((bits // 2) % 2 == 1) Present({ uid: 0xFEDCBA98, gid: 0x76543210 }) else Absent,
					permissions: if ((bits // 4) % 2 == 1) Present(0xDEADBEEF) else Absent,
					times: if ((bits // 8) % 2 == 1) Present({ atime: 0xFFFFFFFF, mtime: 0 }) else Absent,
					extended: if (extra) Present(pairs) else Absent,
				}
				size = if (bits % 2 == 1) word(0xFEDCBA9876543210, 8) else []
				owner = if ((bits // 2) % 2 == 1) word(0xFEDCBA98, 4).concat(word(0x76543210, 4)) else []
				mode = if ((bits // 4) % 2 == 1) word(0xDEADBEEF, 4) else []
				times = if ((bits // 8) % 2 == 1) word(0xFFFFFFFF, 4).concat(word(0, 4)) else []
				extensions = if (extra) pairs.fold(word(pairs.len(), 4), |out, (name, value)| out.concat(string(name)).concat(string(value))) else []
				payload = word(7, 4)
					.concat(word(flags, 4))
					.concat(size)
					.concat(owner)
					.concat(mode)
					.concat(times)
					.concat(extensions)
				bytes = frame(105, payload)
				decoded = Sftp.decode(bytes)?
				_ = check(Sftp.Response.decode(decoded.packet)? == { id: 7, body: Attrs(attrs) }, "attribute flags and values")?
				packet = Sftp.Response.encode({ id: 7, body: Attrs(attrs) })?
				check(Sftp.encode(packet)? == bytes, "attribute wire bytes")
			},
		)
	}
}

binary : U64, U64 -> List(U8)
binary = |seed, length| {
	(_, bytes) = List.repeat(0, length).fold(
		(seed + 3, []),
		|(state, out), _| {
			next = state.times_wrap(6364136223846793005).plus_wrap(1)
			(next, out.append(next.shr_zf_wrap(32).to_u8_wrap()))
		},
	)
	bytes
}

expect Fixtures.word(0x0102030405060708, 8) == [1, 2, 3, 4, 5, 6, 7, 8]
expect Fixtures.string([0, 0xFF]) == [0, 0, 0, 2, 0, 0xFF]
expect Fixtures.verify({}) == Ok({})
