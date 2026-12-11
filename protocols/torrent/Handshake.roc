## The 68-byte handshake that opens a peer connection: protocol name,
## 8 reserved bytes, the torrent's info hash and the sender's peer id.
Handshake :: [].{
	Err : [WrongLength(U64), WrongProtocol, InfoHashMismatch]

	## `info_hash` and `peer_id` are 20 bytes each.
	encode : List(U8), List(U8) -> List(U8)
	encode = |info_hash, peer_id| header.concat(List.repeat(0, 8)).concat(info_hash).concat(peer_id)

	## The remote peer id, when `bytes` is a handshake for `info_hash`.
	## Reserved bytes are ignored, as peers use them for extensions.
	decode : List(U8), List(U8) -> Try(List(U8), Err)
	decode = |bytes, info_hash| match (bytes.len(), bytes.take_first(20) == header, bytes.sublist({ start: 28, len: 20 }) == info_hash) {
		(68, True, True) => Ok(bytes.drop_first(48))
		(68, True, False) => Err(InfoHashMismatch)
		(68, False, _) => Err(WrongProtocol)
		(len, _, _) => Err(WrongLength(len))
	}
}

## `19` then "BitTorrent protocol".
header : List(U8)
header = [19].concat(Str.to_utf8("BitTorrent protocol"))

hash = List.repeat(0xAB, 20)

me = List.repeat(0x01, 20)

them = List.repeat(0x02, 20)

expect Handshake.encode(hash, me).len() == 68
expect Handshake.encode(hash, me).take_first(20) == header
expect Handshake.decode(Handshake.encode(hash, them), hash) == Ok(them)
expect Handshake.decode(Handshake.encode(hash, them).set(25, 0x10).ok_or([]), hash) == Ok(them)
expect Handshake.decode(Handshake.encode(List.repeat(0xCD, 20), them), hash) == Err(InfoHashMismatch)
expect Handshake.decode(Handshake.encode(hash, them).set(1, 'b').ok_or([]), hash) == Err(WrongProtocol)
expect Handshake.decode(Handshake.encode(hash, them).drop_last(1), hash) == Err(WrongLength(67))
