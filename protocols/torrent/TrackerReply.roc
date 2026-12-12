## An HTTP tracker's announce reply (BEP 3), with compact peers (BEP 23).
import Decode
import Encode
import Fields
import Fixtures
import Value

TrackerReply :: [].{
	Peer : { host : Str, port : U16 }

	## Counts are `0` and `tracker_id` is `""` when the tracker leaves them out.
	Reply : { interval : I64, min_interval : I64, tracker_id : Str, complete : I64, incomplete : I64, peers : List(Peer) }

	Err : [Bencode(Value.DecodeErr), NotADictionary, Failure(Str), BadCompactPeers(U64)]

	read : List(U8) -> Try(Reply, Err)
	read = |bytes| {
		top = match Decode.decode(bytes) {
			Ok(Dictionary(entries)) => Ok(entries)
			Ok(_) => Err(NotADictionary)
			Err(err) => Err(Bencode(err))
		}?
		match Fields.get(top, "failure reason") {
			Ok(ByteString(reason)) => Err(Failure(Str.from_utf8_lossy(reason)))
			_ =>
				peers_of(top).map_ok(
					|peers| {
						interval: Fields.optional_int(top, "interval"),
						min_interval: Fields.optional_int(top, "min interval"),
						tracker_id: Fields.optional_str(top, "tracker id"),
						complete: Fields.optional_int(top, "complete"),
						incomplete: Fields.optional_int(top, "incomplete"),
						peers,
					},
				)
		}
	}
}

## Like go-libs, keep the 1st 50 peers.
max_peers : U64
max_peers = 50

peers_of : Fields.Dictionary -> Try(List(TrackerReply.Peer), TrackerReply.Err)
peers_of = |top| match Fields.get(top, "peers") {
	Ok(ByteString(compact)) if compact.len().rem_by(6) == 0 => Ok(
		compact.chunks_of(6)
			.join_map(compact_peer)
			.take_first(max_peers),
	)
	Ok(ByteString(compact)) => Err(BadCompactPeers(compact.len()))
	Ok(List(entries)) => Ok(entries.join_map(dict_peer).take_first(max_peers))
	_ => Ok([])
}

## 4 bytes of IPv4 address, then a 2-byte big-endian port.
compact_peer : List(U8) -> List(TrackerReply.Peer)
compact_peer = |chunk| match chunk {
	[first, second, third, fourth, high, low] => [
		{
			host: Str.join_with([first, second, third, fourth].map(U8.to_str), "."),
			port: high.to_u16()
				.shl_wrap(8)
				.bitwise_or(low.to_u16()),
		},
	]
	_ => []
}

## `{ ip, port }`, skipping entries without a usable host and port.
dict_peer : Value -> List(TrackerReply.Peer)
dict_peer = |entry| match entry {
	Dictionary(fields) =>
		match (Fields.get(fields, "ip"), Fields.get(fields, "port")) {
			(Ok(ByteString(ip)), Ok(Integer(port))) if port > 0 and port <= 65535 and ip != [] => [{ host: Str.from_utf8_lossy(ip), port: port.to_u16_wrap() }]
			_ => []
		}
	_ => []
}

reply_of = |pairs| TrackerReply.read(Encode.encode(Fixtures.dict_of(pairs)))

compact = ByteString([10, 0, 0, 1, 0x1A, 0xE1, 192, 168, 1, 2, 0, 80])

expect reply_of([("interval", Integer(1800)), ("peers", compact)]).map_ok(|reply| (reply.interval, reply.peers)) == Ok((1800, [{ host: "10.0.0.1", port: 6881 }, { host: "192.168.1.2", port: 80 }]))
expect reply_of([("peers", List([Fixtures.dict_of([("ip", Fixtures.text("::1")), ("port", Integer(6881))]), Fixtures.dict_of([("ip", Fixtures.text("x")), ("port", Integer(70000))])]))]).map_ok(|reply| reply.peers) == Ok([{ host: "::1", port: 6881 }])
expect reply_of([("failure reason", Fixtures.text("unregistered torrent"))]) == Err(Failure("unregistered torrent"))
expect reply_of([("peers", ByteString([1, 2, 3]))]) == Err(BadCompactPeers(3))
expect reply_of([("peers", ByteString(List.repeat(1, 6 * 60)))]).map_ok(|reply| reply.peers.len()) == Ok(50)
expect reply_of([("complete", Integer(7)), ("incomplete", Integer(2)), ("tracker id", Fixtures.text("t1"))]).map_ok(|reply| (reply.complete, reply.incomplete, reply.tracker_id, reply.peers)) == Ok((7, 2, "t1", []))
expect TrackerReply.read(Str.to_utf8("le")) == Err(NotADictionary)
expect TrackerReply.read(Str.to_utf8("d")) == Err(Bencode(UnexpectedEnd))
