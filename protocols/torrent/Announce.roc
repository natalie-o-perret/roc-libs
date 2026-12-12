## The announce url of an HTTP tracker (BEP 3), asking for compact peers (BEP 23).
Announce :: [].{

	## `info_hash` and `peer_id` are the raw 20 bytes. Counts are in bytes.
	Request := {
		info_hash : List(U8),
		peer_id : List(U8),
		port : U16,
		left : U64,
		uploaded : U64 ?? 0,
		downloaded : U64 ?? 0,
		event : [NoEvent, Started, Stopped, Completed] ?? NoEvent,
		numwant : [Default, Want(U64)] ?? Default,
	}

	## Keeps any query the tracker url already has, like a passkey.
	url : Str, Request -> Str
	url = |tracker, request| {
		event = match request.event {
			NoEvent => []
			Started => [("event", "started")]
			Stopped => [("event", "stopped")]
			Completed => [("event", "completed")]
		}
		numwant = match request.numwant {
			Default => []
			Want(count) => [("numwant", count.to_str())]
		}
		params = [
			("info_hash", percent(request.info_hash)),
			("peer_id", percent(request.peer_id)),
			("port", request.port.to_str()),
			("uploaded", request.uploaded.to_str()),
			("downloaded", request.downloaded.to_str()),
			("left", request.left.to_str()),
			("compact", "1"),
		]
		fields = params.concat(event)
			.concat(numwant)
			.map(|(name, value)| "${name}=${value}")
		query = Str.join_with(fields, "&")
		separator = if (tracker.contains("?")) "&" else "?"
		"${tracker}${separator}${query}"
	}
}

## RFC 3986: unreserved bytes stay, everything else becomes `%XX`.
percent : List(U8) -> Str
percent = |bytes| Str.from_utf8_lossy(bytes.join_map(percent_byte))

percent_byte : U8 -> List(U8)
percent_byte = |byte| match is_unreserved(byte) {
	True => [byte]
	False => ['%', hex_digit(byte.shr_zf_wrap(4)), hex_digit(byte.bitwise_and(0x0F))]
}

is_unreserved : U8 -> Bool
is_unreserved = |byte| (byte >= 'a' and byte <= 'z')
	or (byte >= 'A' and byte <= 'Z')
	or (byte >= '0' and byte <= '9')
	or byte == '-'
	or byte == '.'
	or byte == '_'
	or byte == '~'

hex_digit : U8 -> U8
hex_digit = |nibble| if (nibble < 10) '0' + nibble else 'A' + nibble - 10

hash = [0x12, 0xAB, 0x20, 0x7E].concat(List.repeat('a', 16))

id = Str.to_utf8("-RC0001-123456789012")

expect percent([0x12, 0xAB, ' ', '~', 'z']) == "%12%AB%20~z"
expect Announce.url("http://t.example/announce", { info_hash: hash, peer_id: id, port: 6881, left: 100 }) == "http://t.example/announce?info_hash=%12%AB%20~aaaaaaaaaaaaaaaa&peer_id=-RC0001-123456789012&port=6881&uploaded=0&downloaded=0&left=100&compact=1"
expect Announce.url("http://t.example/a?passkey=x", { info_hash: hash, peer_id: id, port: 6881, left: 100 }).starts_with("http://t.example/a?passkey=x&info_hash=")
expect Announce.url("http://t/a", { info_hash: hash, peer_id: id, port: 6881, left: 100, event: Started, numwant: Want(30) }).ends_with("&compact=1&event=started&numwant=30")
