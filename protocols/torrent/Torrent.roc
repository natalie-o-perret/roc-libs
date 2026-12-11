## BitTorrent v1 (BEP 3): bencode, and the metainfo of .torrent files.
import Sha1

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

	## One file of a multi-file torrent. `path` is relative to the torrent's name.
	FileEntry : { path : List(Str), length : I64 }

	## The `info` dict. A torrent holds either one file of `Single(length)`
	## bytes, or several files under a directory called `name`.
	Info : { name : Str, piece_length : I64, pieces : List(List(U8)), files : [Single(I64), Multi(List(FileEntry))] }

	## A decoded .torrent file. Optional text fields are `""` when absent,
	## and `creation_date` is `0`. `info_hash` is the 20-byte SHA-1 of the
	## bencoded `info` dict, which identifies the torrent.
	MetaInfo : { announce : Str, announce_list : List(List(Str)), comment : Str, created_by : Str, creation_date : I64, info : Info, info_hash : List(U8) }

	MetaInfoErr : [TooLarge, Bencode(DecodeErr), Missing(Str), WrongType(Str), NotUtf8(Str), LengthOrFiles, EmptyFiles, EmptyPath, BadLength, BadPieceLength, PiecesNotMultipleOf20, PieceCount({ got : U64, want : U64 })]

	## Decode and validate a .torrent file, up to 64 MiB.
	read_metainfo : List(U8) -> Try(MetaInfo, MetaInfoErr)
	read_metainfo = |bytes| {
		top_value = (if (bytes.len() > max_metainfo_size) Err(TooLarge) else decode(bytes).map_err(|err| Bencode(err)))?
		top = as_dict(top_value, "torrent")?
		info_value = top.get(key_of("info")).map_err(|_| Missing("info"))?
		info = parse_info(as_dict(info_value, "info")?)?
		Ok({
			announce: optional_str(top, "announce"),
			announce_list: announce_list(top),
			comment: optional_str(top, "comment"),
			created_by: optional_str(top, "created by"),
			creation_date: match top.get(key_of("creation date")) {
				Ok(Integer(date)) => date
				_ => 0
			},
			info,
			info_hash: Sha1.hash(encode(info_value)),
		})
	}

	## Every tracker url, `announce` first, trimmed and without duplicates.
	trackers : MetaInfo -> List(Str)
	trackers = |meta|
		[meta.announce]
			.concat(meta.announce_list.join())
			.map(|url| url.trim())
			.keep_if(|url| url != "")
			.fold([], |unique, url| if (unique.contains(url)) unique else unique.append(url))

	## The size of all the files together.
	total_length : Info -> I64
	total_length = |info| match info.files {
		Single(length) => length
		Multi(entries) => entries.map(|entry| entry.length).sum()
	}

	## The info hash as 40 lowercase hex characters, as magnet links use it.
	info_hash_hex : MetaInfo -> Str
	info_hash_hex = |meta| Sha1.to_hex(meta.info_hash)
}

max_depth : U64
max_depth = 64

max_metainfo_size : U64
max_metainfo_size = 64 * 1024 * 1024

Dictionary : Dict(List(U8), Torrent.Value)

key_of : Str -> List(U8)
key_of = |name| Str.to_utf8(name)

as_dict : Torrent.Value, Str -> Try(Dictionary, Torrent.MetaInfoErr)
as_dict = |value, name| match value {
	Dictionary(entries) => Ok(entries)
	_ => Err(WrongType(name))
}

field : Dictionary, Str -> Try(Torrent.Value, Torrent.MetaInfoErr)
field = |dict, name| dict.get(key_of(name)).map_err(|_| Missing(name))

int_field : Dictionary, Str -> Try(I64, Torrent.MetaInfoErr)
int_field = |dict, name| match field(dict, name)? {
	Integer(number) => Ok(number)
	_ => Err(WrongType(name))
}

bytes_field : Dictionary, Str -> Try(List(U8), Torrent.MetaInfoErr)
bytes_field = |dict, name| match field(dict, name)? {
	ByteString(bytes) => Ok(bytes)
	_ => Err(WrongType(name))
}

utf8 : List(U8), Str -> Try(Str, Torrent.MetaInfoErr)
utf8 = |bytes, name| Str.from_utf8(bytes).map_err(|_| NotUtf8(name))

## Go ignores optional fields of the wrong type, so this does too.
optional_str : Dictionary, Str -> Str
optional_str = |dict, name| match dict.get(key_of(name)) {
	Ok(ByteString(bytes)) => Str.from_utf8(bytes).ok_or("")
	_ => ""
}

## Tiers of tracker urls. Entries that aren't lists of strings are skipped.
announce_list : Dictionary -> List(List(Str))
announce_list = |top| match top.get(key_of("announce-list")) {
	Ok(List(tiers)) =>
		tiers.join_map(
			|tier| match tier {
				List(urls) => [
					urls.join_map(
						|url| match url {
							ByteString(bytes) => Str.from_utf8(bytes).map_ok(|value| [value]).ok_or([])
							_ => []
						},
					),
				]
				_ => []
			},
		)
	_ => []
}

parse_info : Dictionary -> Try(Torrent.Info, Torrent.MetaInfoErr)
parse_info = |dict| {
	name = utf8(bytes_field(dict, "name")?, "name")?
	piece_length = int_field(dict, "piece length")?
	pieces_bytes = bytes_field(dict, "pieces")?
	pieces = (if (pieces_bytes.len().rem_by(20) == 0) Ok(pieces_bytes.chunks_of(20)) else Err(PiecesNotMultipleOf20))?
	files = (
		match (dict.get(key_of("length")), dict.get(key_of("files"))) {
			(Ok(Integer(length)), Err(_)) => Ok(Single(length))
			(Ok(_), Err(_)) => Err(WrongType("length"))
			(Err(_), Ok(List([]))) => Err(EmptyFiles)
			(Err(_), Ok(List(entries))) => entries.map_try(parse_file).map_ok(|parsed| Multi(parsed))
			(Err(_), Ok(_)) => Err(WrongType("files"))
			_ => Err(LengthOrFiles)
		}
	)?
	if (name == "") Err(Missing("name")) else validate({ name, piece_length, pieces, files })
}

parse_file : Torrent.Value -> Try(Torrent.FileEntry, Torrent.MetaInfoErr)
parse_file = |value| {
	dict = as_dict(value, "file")?
	length = int_field(dict, "length")?
	parts = match field(dict, "path")? {
		List(items) => Ok(items)
		_ => Err(WrongType("path"))
	}?
	path = parts.map_try(
		|part| match part {
			ByteString([]) => Err(EmptyPath)
			ByteString(bytes) => utf8(bytes, "path")
			_ => Err(WrongType("path"))
		},
	)?
	if (path.is_empty()) Err(EmptyPath) else Ok({ path, length })
}

## The checks Go's Info.Validate does: sane lengths, and one piece hash per
## `piece_length` bytes.
validate : Torrent.Info -> Try(Torrent.Info, Torrent.MetaInfoErr)
validate = |info| {
	positive = (if (info.piece_length <= 0) Err(BadPieceLength) else Ok(info.piece_length))?
	total = (
		match info.files {
			Single(length) => if (length < 0) Err(BadLength) else Ok(length)
			Multi(entries) =>
				entries.fold_try(
					0,
					|sum, entry| if (entry.length < 0 or entry.length > I64.highest - sum) Err(BadLength) else Ok(sum + entry.length),
				)
		}
	)?
	want = if (total > 0) ((total - 1).div_trunc_by(positive) + 1).to_u64_wrap() else 0
	got = info.pieces.len()
	if (got == want) Ok(info) else Err(PieceCount({ got, want }))
}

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

dict_of : List((Str, Torrent.Value)) -> Torrent.Value
dict_of = |pairs| Dictionary(Dict.from_list(pairs.map(|(name, value)| (Str.to_utf8(name), value))))

zero_hashes : U64 -> Torrent.Value
zero_hashes = |count| ByteString(List.repeat(0, 20 * count))

single_info : Torrent.Value
single_info = dict_of([("name", bytes_of("test.iso")), ("piece length", Integer(524288)), ("pieces", zero_hashes(2)), ("length", Integer(1048576))])

torrent_of : List((Str, Torrent.Value)) -> List(U8)
torrent_of = |pairs| Torrent.encode(dict_of(pairs))

read_info : List((Str, Torrent.Value)) -> Try(Torrent.MetaInfo, Torrent.MetaInfoErr)
read_info = |info_pairs| Torrent.read_metainfo(torrent_of([("info", dict_of(info_pairs))]))

expect {
	meta = Torrent.read_metainfo(torrent_of([("announce", bytes_of("http://tracker.example.com/announce")), ("info", single_info)]))
	meta.map_ok(|m| (m.info.name, m.info.piece_length, m.info.files, m.info.pieces.len(), Torrent.total_length(m.info), m.announce))
		== Ok(("test.iso", 524288, Single(1048576), 2, 1048576, "http://tracker.example.com/announce"))
}
expect Torrent.read_metainfo(torrent_of([("info", single_info)])).map_ok(Torrent.info_hash_hex) == Ok("75123cbc1a8bbcb211ccc98245ccb0101f973864")
expect {
	files = List([dict_of([("length", Integer(131072)), ("path", List([bytes_of("track01.flac")]))]), dict_of([("length", Integer(131072)), ("path", List([bytes_of("cd2"), bytes_of("track02.flac")]))])])
	read_info([("name", bytes_of("album")), ("piece length", Integer(262144)), ("pieces", zero_hashes(1)), ("files", files)]).map_ok(|m| (m.info.files, Torrent.total_length(m.info)))
		== Ok((Multi([{ path: ["track01.flac"], length: 131072 }, { path: ["cd2", "track02.flac"], length: 131072 }]), 262144))
}
expect {
	tiers = List([List([bytes_of("http://primary.example.com/announce"), bytes_of("http://backup1.example.com/announce")]), List([bytes_of(" http://backup2.example.com/announce "), bytes_of("  ")])])
	meta = Torrent.read_metainfo(torrent_of([("announce", bytes_of("http://primary.example.com/announce")), ("announce-list", tiers), ("info", single_info)]))
	meta.map_ok(Torrent.trackers) == Ok(["http://primary.example.com/announce", "http://backup1.example.com/announce", "http://backup2.example.com/announce"])
}
expect Torrent.read_metainfo(torrent_of([("announce", bytes_of("x"))])) == Err(Missing("info"))
expect Torrent.read_metainfo(Str.to_utf8("li1ee")) == Err(WrongType("torrent"))
expect Torrent.read_metainfo(Str.to_utf8("d4:info")) == Err(Bencode(UnexpectedEnd))
expect read_info([("name", bytes_of("a")), ("piece length", Integer(1)), ("length", Integer(1))]) == Err(Missing("pieces"))
expect read_info([("name", bytes_of("a")), ("piece length", Integer(1)), ("length", Integer(1)), ("pieces", ByteString(List.repeat(0, 21)))]) == Err(PiecesNotMultipleOf20)
expect read_info([("name", bytes_of("")), ("piece length", Integer(1)), ("length", Integer(1)), ("pieces", zero_hashes(1))]) == Err(Missing("name"))
expect read_info([("name", bytes_of("a")), ("piece length", Integer(1)), ("pieces", zero_hashes(1))]) == Err(LengthOrFiles)
expect read_info([("name", bytes_of("a")), ("piece length", Integer(1)), ("pieces", zero_hashes(1)), ("length", Integer(1)), ("files", List([]))]) == Err(LengthOrFiles)
expect read_info([("name", bytes_of("a")), ("piece length", Integer(1)), ("pieces", zero_hashes(1)), ("files", List([]))]) == Err(EmptyFiles)
expect read_info([("name", bytes_of("a")), ("piece length", Integer(1)), ("pieces", zero_hashes(1)), ("files", List([dict_of([("length", Integer(1)), ("path", List([bytes_of("")]))])]))]) == Err(EmptyPath)
expect read_info([("name", bytes_of("a")), ("piece length", Integer(1)), ("pieces", zero_hashes(1)), ("files", List([dict_of([("length", Integer(1)), ("path", List([]))])]))]) == Err(EmptyPath)
expect read_info([("name", bytes_of("a")), ("piece length", Integer(0)), ("pieces", zero_hashes(1)), ("length", Integer(1))]) == Err(BadPieceLength)
expect read_info([("name", bytes_of("a")), ("piece length", Integer(1)), ("pieces", zero_hashes(0)), ("length", Integer(-1))]) == Err(BadLength)
expect read_info([("name", bytes_of("a")), ("piece length", Integer(1)), ("pieces", zero_hashes(1)), ("length", Integer(2))]) == Err(PieceCount({ got: 1, want: 2 }))
expect read_info([("name", bytes_of("a")), ("piece length", Integer(10)), ("pieces", zero_hashes(0)), ("length", Integer(0))]).is_ok()
