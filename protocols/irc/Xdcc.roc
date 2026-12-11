## XDCC bots: the pack lines they list, like iroffer's
## `#3  12x  [45.6M]  some.movie.2024.mkv`, and the request for a pack.
Xdcc :: [].{
	Pack : { number : U64, gets : U64, size : [Known(U64), Unknown], filename : Str }

	parse_pack : Str -> Try(Pack, [NotAPack])
	parse_pack = |line| {
		{ before, after } = line.split_first("[").map_err(|_| NotAPack)?
		{ before: size_text, after: rest } = after.split_first("]").map_err(|_| NotAPack)?
		words = before.split_on(" ").keep_if(|word| word != "")
		match (words.take_last(2), rest.trim()) {
			([number_text, gets_text], filename) if number_text.starts_with("#") and gets_text.ends_with("x") and filename != "" =>
				match (U64.from_str(number_text.drop_prefix("#")), U64.from_str(gets_text.drop_suffix("x"))) {
					(Ok(number), Ok(gets)) => Ok({ number, gets, size: parse_size(size_text), filename })
					_ => Err(NotAPack)
				}
			_ => Err(NotAPack)
		}
	}

	## Like iroffer: `512B`, `1.0K`, `45.6M`, `1.2G`.
	format_size : U64 -> Str
	format_size = |size| match (size >= gib, size >= mib, size >= kib) {
		(True, _, _) => one_decimal(size, gib, "G")
		(_, True, _) => one_decimal(size, mib, "M")
		(_, _, True) => one_decimal(size, kib, "K")
		_ => "${size.to_str()}B"
	}

	## The PRIVMSG text that asks a bot for a pack.
	request : U64 -> Str
	request = |number| "XDCC SEND #${number.to_str()}"
}

kib = 1024

mib = 1024 * 1024

gib = 1024 * 1024 * 1024

## `45.6M` is 45 MiB plus 6/10 MiB, in whole bytes like go-libs' float math.
parse_size : Str -> [Known(U64), Unknown]
parse_size = |text| {
	upper = text.trim().with_ascii_uppercased()
	(digits, unit) = match Str.to_utf8(upper).last() {
		Ok('G') => (upper.drop_suffix("G"), gib)
		Ok('M') => (upper.drop_suffix("M"), mib)
		Ok('K') => (upper.drop_suffix("K"), kib)
		_ => (upper.drop_suffix("B"), 1)
	}
	(whole, fraction) = match digits.split_first(".") {
		Ok({ before, after }) => (before, after)
		Err(NotFound) => (digits, "")
	}
	scale = List.repeat(10, fraction.count_utf8_bytes()).fold(1, |acc, ten| acc * ten)
	match (U64.from_str(whole), U64.from_str(if (fraction == "") "0" else fraction)) {
		(Ok(units), Ok(parts)) => Known(units * unit + parts * unit // scale)
		_ => Unknown
	}
}

one_decimal : U64, U64, Str -> Str
one_decimal = |size, unit, suffix| {
	tenths = (size * 10 + unit // 2) // unit
	"${(tenths // 10).to_str()}.${(tenths % 10).to_str()}${suffix}"
}

expect Xdcc.parse_pack(" #3  12x  [45.6M]  some.movie.2024.mkv") == Ok({ number: 3, gets: 12, size: Known(47815065), filename: "some.movie.2024.mkv" })
expect Xdcc.parse_pack("#10 0x [1.2G] a file with spaces.iso").map_ok(|pack| (pack.size, pack.filename)) == Ok((Known(1288490188), "a file with spaces.iso"))
expect Xdcc.parse_pack("#1 5x [ ?? ] x.bin").map_ok(|pack| pack.size) == Ok(Unknown)
expect [Xdcc.parse_pack("Total offered: 100 packs, 2.3 GB"), Xdcc.parse_pack("#3 12x [1M]"), Xdcc.parse_pack("3 12 [1M] f")] == [Err(NotAPack), Err(NotAPack), Err(NotAPack)]
expect [1024, 1048576, 1073741824, 512, 47815065].map(Xdcc.format_size) == ["1.0K", "1.0M", "1.0G", "512B", "45.6M"]
expect Xdcc.request(3) == "XDCC SEND #3"
