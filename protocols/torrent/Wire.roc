## Peer wire messages (BEP 3): a 4-byte length, an id, then the payload.
import BigEndian

Wire :: [].{
	Block : { index : U32, begin : U32, length : U32 }
	Message : [KeepAlive, Choke, Unchoke, Interested, NotInterested, Have(U32), Bitfield(List(U8)), Request(Block), Piece({ index : U32, begin : U32, data : List(U8) }), Cancel(Block), Unknown({ id : U8, payload : List(U8) })]
	DecodeErr : [Incomplete, TooLarge(U32), BadPayload(U8)]

	encode : Message -> List(U8)
	encode = |message| {
		body = match message {
			KeepAlive => []
			Choke => [0]
			Unchoke => [1]
			Interested => [2]
			NotInterested => [3]
			Have(index) => [4].concat(BigEndian.u32_bytes(index))
			Bitfield(bytes) => [5].concat(bytes)
			Request(block) => [6].concat(block_bytes(block))
			Piece({ index, begin, data }) => [7].concat([index, begin].join_map(BigEndian.u32_bytes)).concat(data)
			Cancel(block) => [8].concat(block_bytes(block))
			Unknown({ id, payload }) => [id].concat(payload)
		}
		BigEndian.u32_bytes(body.len().to_u32_wrap()).concat(body)
	}

	## The 1st message in `buffer`, and the bytes after it. `Incomplete`
	## means the buffer needs more bytes from the connection first.
	decode : List(U8) -> Try({ message : Message, rest : List(U8) }, DecodeErr)
	decode = |buffer| {
		length = BigEndian.u32_at(buffer, 0).map_err(|_| Incomplete)?
		total = 4 + length.to_u64()
		match (length > max_size, buffer.len() >= total) {
			(True, _) => Err(TooLarge(length))
			(False, False) => Err(Incomplete)
			(False, True) => parse(buffer.sublist({ start: 4, len: length.to_u64() })).map_ok(|message| { message, rest: buffer.drop_first(total) })
		}
	}
}

## Like go-libs: 4 MiB is plenty for 16 KiB blocks and big bitfields.
max_size : U32
max_size = 4 * 1024 * 1024

parse : List(U8) -> Try(Wire.Message, Wire.DecodeErr)
parse = |body| match body {
	[] => Ok(KeepAlive)
	[0] => Ok(Choke)
	[1] => Ok(Unchoke)
	[2] => Ok(Interested)
	[3] => Ok(NotInterested)
	[4, .. as payload] if payload.len() == 4 => BigEndian.u32_at(payload, 0).map_ok(|index| Have(index)).map_err(|_| BadPayload(4))
	[5, .. as payload] => Ok(Bitfield(payload))
	[6, .. as payload] => block_of(payload, 6).map_ok(|block| Request(block))
	[7, .. as payload] => piece_of(payload)
	[8, .. as payload] => block_of(payload, 8).map_ok(|block| Cancel(block))
	[id, .. as payload] => if (id <= 8) Err(BadPayload(id)) else Ok(Unknown({ id, payload }))
}

block_bytes : Wire.Block -> List(U8)
block_bytes = |{ index, begin, length }| [index, begin, length].join_map(BigEndian.u32_bytes)

block_of : List(U8), U8 -> Try(Wire.Block, Wire.DecodeErr)
block_of = |payload, id| match (payload.len(), BigEndian.u32_at(payload, 0), BigEndian.u32_at(payload, 4), BigEndian.u32_at(payload, 8)) {
	(12, Ok(index), Ok(begin), Ok(length)) => Ok({ index, begin, length })
	_ => Err(BadPayload(id))
}

piece_of : List(U8) -> Try(Wire.Message, Wire.DecodeErr)
piece_of = |payload| match (BigEndian.u32_at(payload, 0), BigEndian.u32_at(payload, 4)) {
	(Ok(index), Ok(begin)) => Ok(Piece({ index, begin, data: payload.drop_first(8) }))
	_ => Err(BadPayload(7))
}

roundtrip = |message| Wire.decode(Wire.encode(message)) == Ok({ message, rest: [] })

expect [KeepAlive, Choke, Unchoke, Interested, NotInterested, Have(7), Bitfield([0xF0])].all(roundtrip)
expect [Request({ index: 1, begin: 16384, length: 16384 }), Cancel({ index: 1, begin: 0, length: 16384 })].all(roundtrip)
expect [Piece({ index: 3, begin: 32, data: [1, 2, 3] }), Unknown({ id: 20, payload: [0, 100] })].all(roundtrip)
expect Wire.encode(Have(258)) == [0, 0, 0, 5, 4, 0, 0, 1, 2]
expect Wire.decode(Wire.encode(Choke).concat([0, 0])) == Ok({ message: Choke, rest: [0, 0] })
expect [Wire.decode([0, 0]), Wire.decode([0, 0, 0, 5, 4, 0])] == [Err(Incomplete), Err(Incomplete)]
expect Wire.decode([0, 0x40, 0, 1]) == Err(TooLarge(0x400001))
expect [Wire.decode([0, 0, 0, 2, 0, 9]), Wire.decode([0, 0, 0, 4, 4, 0, 0, 1])] == [Err(BadPayload(0)), Err(BadPayload(4))]
expect Wire.decode([0, 0, 0, 5, 7, 0, 0, 0, 1]) == Err(BadPayload(7))
