## The `info` dict of a .torrent file, validated like go-libs' Info.Validate.
import Bencoded
import Fields
import Fixtures
import MetaTypes

InfoDict :: [].{
	parse : Fields.Dictionary -> Try(MetaTypes.Info, MetaTypes.MetaInfoErr)
	parse = |dict| {
		name = Fields.utf8(Fields.bytes(dict, "name")?, "name")?
		piece_length = Fields.int(dict, "piece length")?
		hashes = Fields.bytes(dict, "pieces")?
		pieces = (if (hashes.len().rem_by(20) == 0) Ok(hashes.chunks_of(20)) else Err(PiecesNotMultipleOf20))?
		files = (
			match (Fields.get(dict, "length"), Fields.get(dict, "files")) {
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
}

parse_file : Bencoded -> Try(MetaTypes.FileEntry, MetaTypes.MetaInfoErr)
parse_file = |value| {
	dict = Fields.as_dict(value, "file")?
	length = Fields.int(dict, "length")?
	parts = match Fields.required(dict, "path")? {
		List(items) => Ok(items)
		_ => Err(WrongType("path"))
	}?
	path = parts.map_try(
		|part| match part {
			ByteString([]) => Err(EmptyPath)
			ByteString(bytes) => Fields.utf8(bytes, "path")
			_ => Err(WrongType("path"))
		},
	)?
	if (path.is_empty()) Err(EmptyPath) else Ok({ path, length })
}

## Sane lengths, and one piece hash per `piece_length` bytes.
validate : MetaTypes.Info -> Try(MetaTypes.Info, MetaTypes.MetaInfoErr)
validate = |info| {
	positive = (if (info.piece_length <= 0) Err(BadPieceLength) else Ok(info.piece_length))?
	total = (
		match info.files {
			Single(length) => if (length < 0) Err(BadLength) else Ok(length)
			Multi(entries) => entries.fold_try(0, |sum, entry| if (entry.length < 0 or entry.length > I64.highest - sum) Err(BadLength) else Ok(sum + entry.length))
		}
	)?
	want = if (total > 0) ((total - 1).div_trunc_by(positive) + 1).to_u64_wrap() else 0
	got = info.pieces.len()
	if (got == want) Ok(info) else Err(PieceCount({ got, want }))
}

info_of = |pairs| InfoDict.parse(Dict.from_list(pairs.map(|(name, value)| (Str.to_utf8(name), value))))

text = Fixtures.text

zero_hashes = Fixtures.zero_hashes

base = [("name", text("a")), ("piece length", Integer(1))]

file_with = |path| List([Fixtures.dict_of([("length", Integer(1)), ("path", path)])])

expect info_of(base.concat([("length", Integer(1))])) == Err(Missing("pieces"))
expect info_of(base.concat([("length", Integer(1)), ("pieces", ByteString(List.repeat(0, 21)))])) == Err(PiecesNotMultipleOf20)
expect info_of([("name", text("")), ("piece length", Integer(1)), ("length", Integer(1)), ("pieces", zero_hashes(1))]) == Err(Missing("name"))
expect info_of(base.concat([("pieces", zero_hashes(1))])) == Err(LengthOrFiles)
expect info_of(base.concat([("pieces", zero_hashes(1)), ("length", Integer(1)), ("files", List([]))])) == Err(LengthOrFiles)
expect info_of(base.concat([("pieces", zero_hashes(1)), ("files", List([]))])) == Err(EmptyFiles)
expect info_of(base.concat([("pieces", zero_hashes(1)), ("files", file_with(List([text("")])))])) == Err(EmptyPath)
expect info_of(base.concat([("pieces", zero_hashes(1)), ("files", file_with(List([])))])) == Err(EmptyPath)
expect info_of([("name", text("a")), ("piece length", Integer(0)), ("pieces", zero_hashes(1)), ("length", Integer(1))]) == Err(BadPieceLength)
expect info_of(base.concat([("pieces", zero_hashes(0)), ("length", Integer(-1))])) == Err(BadLength)
expect info_of(base.concat([("pieces", zero_hashes(1)), ("length", Integer(2))])) == Err(PieceCount({ got: 1, want: 2 }))
expect info_of([("name", text("a")), ("piece length", Integer(10)), ("pieces", zero_hashes(0)), ("length", Integer(0))]).is_ok()
