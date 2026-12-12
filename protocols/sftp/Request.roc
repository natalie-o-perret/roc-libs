## Common v3 file and directory requests, with explicit correlation ids.
import RequestTypes
import RequestDecode
import RequestEncode
import RequestLimits
import AttrTypes
import Fields
import Wire

Request :: [].{
	Body : RequestTypes.Body
	Info : RequestTypes.Info

	encode : Info -> Try(Wire.Packet, RequestTypes.EncodeErr)
	encode = RequestEncode.write

	decode : Wire.Packet -> Try(Info, RequestTypes.DecodeErr)
	decode = |incoming| {
		_ = (if ((incoming.kind >= 3 and incoming.kind <= 19) or incoming.kind == 200) Ok({}) else Err(UnsupportedPacket(incoming.kind)))?
		(id, bytes) = Fields.u32(incoming.payload)?
		(body, rest) = RequestDecode.read(incoming.kind, bytes)?
		_ = (if (rest.is_empty()) Ok({}) else Err(TrailingBytes))?
		_ = RequestLimits.check(body)?
		Ok({ id, body })
	}
}

roundtrip : Request.Body -> Bool
roundtrip = |body| {
	info = { id: 7, body }
	Request.encode(info).map_ok(Request.decode) == Ok(Ok(info))
}

samples : List(Request.Body)
samples = [
	Open({ path: [0xFF], flags: 1, attrs: AttrTypes.empty }),
	Close([0]),
	Read({ handle: [0], offset: 0x100000000, length: 32768 }),
	Write({ handle: [0], offset: 3, data: [0, 0xFF] }),
	Lstat([]),
	Fstat([]),
	Setstat({ path: [], attrs: AttrTypes.empty }),
	Fsetstat({ handle: [], attrs: AttrTypes.empty }),
	Opendir([]),
	Readdir([]),
	Remove([]),
	Mkdir({ path: [], attrs: AttrTypes.empty }),
	Rmdir([]),
	Realpath([]),
	Stat([]),
	Rename({ oldpath: [1], newpath: [2] }),
	Readlink([]),
	Extended({ name: [1], data: [0, 0xFF] }),
]

expect samples.all(roundtrip)
expect samples.map(|body| Request.encode({ id: 7, body }).map_ok(|packet| packet.kind)) == [3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 200].map(|kind| Ok(kind))
expect Request.encode({ id: 7, body: Open({ path: ['a'], flags: 1, attrs: AttrTypes.empty }) }) == Ok({ kind: 3, payload: [0, 0, 0, 7, 0, 0, 0, 1, 'a', 0, 0, 0, 1, 0, 0, 0, 0] })
expect Request.encode({ id: 7, body: Rename({ oldpath: [], newpath: [] }) }).map_ok(|packet| packet.kind) == Ok(18)
expect Request.encode({ id: 7, body: Readlink([]) }).map_ok(|packet| packet.kind) == Ok(19)
expect Request.decode({ kind: 101, payload: [] }) == Err(UnsupportedPacket(101))
expect Request.decode({ kind: 4, payload: List.repeat(0, 9) }) == Err(TrailingBytes)
expect Request.decode({ kind: 3, payload: [0, 0, 0, 7, 0, 0, 0, 0, 0, 0, 0, 1] }) == Err(Incomplete)
expect [16, 32, 64].map(|flags| Request.encode({ id: 1, body: Open({ path: [], flags, attrs: AttrTypes.empty }) })) == [16, 32, 64].map(|flags| Err(InvalidOpenFlags(flags)))
expect roundtrip(Open({ path: [], flags: 26, attrs: { ..AttrTypes.empty, size: Present(0) } }))
expect Request.encode({ id: 1, body: Close(List.repeat(0, 257)) }) == Err(HandleTooLong(257))
expect Request.decode({ kind: 4, payload: Fields.bytes32(1).concat(Fields.bytes32(257)).concat(List.repeat(0, 257)) }) == Err(HandleTooLong(257))
expect Request.encode({ id: 1, body: Read({ handle: [], offset: 0, length: 0xFFFFFFFF }) }) == Err(TooLarge)
expect roundtrip(Read({ handle: List.repeat(0, 256), offset: 0xFFFFFFFFFFFFFFFF, length: 16777207 }))
expect Request.decode({
	kind: 5,
	payload: Fields.bytes32(1)
		.concat(Fields.bytes32(0))
		.concat(Fields.bytes64(0))
		.concat(Fields.bytes32(0xFFFFFFFF)),
}) == Err(TooLarge)
expect Request.decode({
	kind: 3,
	payload: Fields.bytes32(1)
		.concat(Fields.bytes32(0))
		.concat(Fields.bytes32(64))
		.concat(Fields.bytes32(0)),
}) == Err(InvalidOpenFlags(64))
expect {
	payload = Fields.bytes32(0xFFFFFFFF)
		.concat([0, 0, 0, 2, 0, 0xFF])
		.concat([1, 2, 3, 4, 5, 6, 7, 8])
		.concat([0, 0, 0x80, 0])
	Request.decode({ kind: 5, payload }) == Ok({ id: 0xFFFFFFFF, body: Read({ handle: [0, 0xFF], offset: 0x0102030405060708, length: 32768 }) })
}
