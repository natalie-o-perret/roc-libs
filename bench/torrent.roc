## Benchmarks for the torrent package: `roc build bench/torrent.roc --opt=speed`.
app [main!] {
	pf: platform "https://github.com/roc-lang/basic-cli/releases/download/0.28.1/7brgwR8YUqfeGrkdfF1V4GPPN7DnP7ftqub9KcrTEZtr.tar.zst",
	torrent: "../protocols/torrent/main.roc",
}

import pf.OsStr
import torrent.Torrent
import Measure

main! : List(OsStr) => Try({}, _)
main! = |os_args| {
	# a runtime value, so the compiler can't evaluate the work ahead of time
	extra = os_args.len()
	bencoded = bencode_of(300_000 + extra)
	value = Torrent.decode(bencoded) ? |_| BadInput
	data = List.repeat(0, 4 * 1024 * 1024 + extra).map_with_index(|_, index| (index * 131).to_u8_wrap())
	message = Torrent.encode_message(Piece({ index: 0, begin: 0, data: List.repeat(7, 16384 + extra) }))
	stream = List.repeat(message, 1000).join()
	Measure.time!("Torrent.decode (bencode)", bencoded.len(), 5, || Torrent.decode(bencoded).map_ok(|_| 1).ok_or(0))?
	Measure.time!("Torrent.encode (bencode)", bencoded.len(), 5, || Torrent.encode(value).len())?
	Measure.time!("Piece store + verify (SHA-1)", data.len(), 5, || download(data))?
	Measure.time!("decode_message x1000", 0, 5, || count_messages(stream, 0))
}

## A list of small dicts like a tracker's, about 37 bytes each.
bencode_of : U64 -> List(U8)
bencode_of = |count| {
	items = List.repeat(0, count).map_with_index(
		|_, index| {
			text = index.to_str()
			length = text.count_utf8_bytes().to_str()
			"d4:name${length}:${text}4:sizei${text}ee"
		},
	)
	Str.to_utf8("l${Str.join_with(items, "")}e")
}

## Store every 16 KiB block of a 4 MiB piece, then check its SHA-1.
download : List(U8) -> U64
download = |data| {
	hash = List.repeat(0, 20)
	stored = data.chunks_of(16384).fold_with_index(
		Torrent.piece(0, hash, data.len()),
		|piece, block, index| piece.store((index * 16384).to_u32_wrap(), block).ok_or(piece),
	)
	match stored.verify() {
		Err(HashMismatch) => data.len()
		_ => 0
	}
}

count_messages : List(U8), U64 -> U64
count_messages = |buffer, count| match Torrent.decode_message(buffer) {
	Ok(decoded) => count_messages(decoded.rest, count + 1)
	Err(_) => count
}
