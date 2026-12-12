## Responses are correlated by id, not by their order of arrival.
import ResponseTypes
import ResponseEncode
import AttrTypes
import Status
import Attributes
import Names
import Fields
import Wire

Response :: [].{
	Entry : ResponseTypes.Entry
	Body : ResponseTypes.Body
	Info : ResponseTypes.Info

	encode : Info -> Try(Wire.Packet, ResponseTypes.EncodeErr)
	encode = ResponseEncode.write

	decode : Wire.Packet -> Try(Info, ResponseTypes.DecodeErr)
	decode = |incoming| match incoming.kind {
		101 => Status.read(incoming).map_ok(|value| { id: value.id, body: Status({ code: value.code, message: value.message, language: value.language }) })
		105 => Attributes.read_packet(incoming).map_ok(|value| { id: value.id, body: Attrs(value.attrs) })
		102 | 103 | 104 | 201 => {
			(id, bytes) = Fields.u32(incoming.payload)?
			(body, rest) = match incoming.kind {
				102 => Fields.string(bytes).map_ok(|(value, after)| (Handle(value), after))
				103 => Fields.string(bytes).map_ok(|(value, after)| (Data(value), after))
				104 => Names.read(bytes).map_ok(|(entries, after)| (Names(entries), after))
				_ => Ok((ExtendedReply(bytes), []))
			}?
			_ = (if (rest.is_empty()) Ok({}) else Err(TrailingBytes))?
			_ = match body {
				Handle(value) => Fields.check_handle(value)
				_ => Ok({})
			}?
			Ok({ id, body })
		}
		_ => Err(WrongType(incoming.kind))
	}
}

roundtrip : Response.Body -> Bool
roundtrip = |body| {
	info = { id: 7, body }
	Response.encode(info).map_ok(Response.decode) == Ok(Ok(info))
}

samples : List(Response.Body)
samples = [
	Status({ code: 99, message: "é", language: "en" }),
	Handle([0, 0xFF]),
	Data([0, 0xFF]),
	Names([{ filename: [0xFF], longname: [], attrs: AttrTypes.empty }]),
	Attrs({ ..AttrTypes.empty, size: Present(0) }),
	ExtendedReply([0, 0xFF]),
]

expect samples.all(roundtrip)
expect samples.map(|body| Response.encode({ id: 7, body }).map_ok(|packet| packet.kind)) == [101, 102, 103, 104, 105, 201].map(|kind| Ok(kind))
expect Response.decode({ kind: 103, payload: [0, 0, 0, 7, 0, 0, 0, 2, 0, 0xFF] }) == Ok({ id: 7, body: Data([0, 0xFF]) })
expect Response.decode({ kind: 104, payload: [0, 0, 0, 7, 0, 0, 0, 1, 0, 0, 0, 1, 'a', 0, 0, 0, 0, 0, 0, 0, 0] }) == Ok({ id: 7, body: Names([{ filename: ['a'], longname: [], attrs: AttrTypes.empty }]) })
expect Response.encode({ id: 7, body: Names([]) }) == Ok({ kind: 104, payload: [0, 0, 0, 7, 0, 0, 0, 0] })
expect Response.decode({ kind: 104, payload: List.repeat(0, 9) }) == Err(TrailingBytes)
expect Response.decode({ kind: 104, payload: [0, 0, 0, 7, 0xFF, 0xFF, 0xFF, 0xFF] }) == Err(Incomplete)
expect Response.decode({ kind: 103, payload: List.repeat(0, 7) }) == Err(Incomplete)
expect Response.decode({ kind: 103, payload: List.repeat(0, 9) }) == Err(TrailingBytes)
expect Response.decode({ kind: 3, payload: [] }) == Err(WrongType(3))
expect Response.encode({ id: 7, body: Handle(List.repeat(0, 257)) }) == Err(HandleTooLong(257))
expect Response.decode({ kind: 102, payload: Fields.bytes32(7).concat(Fields.bytes32(257)).concat(List.repeat(0, 257)) }) == Err(HandleTooLong(257))
expect roundtrip(Handle(List.repeat(0, 256)))
expect roundtrip(Data([]))
expect Response.encode({ id: 7, body: Names([{ filename: ['a'], longname: ['b', 'c'], attrs: AttrTypes.empty }]) }) == Ok({ kind: 104, payload: [0, 0, 0, 7, 0, 0, 0, 1, 0, 0, 0, 1, 'a', 0, 0, 0, 2, 'b', 'c', 0, 0, 0, 0] })
expect Response.decode({
	kind: 104,
	payload: Fields.bytes32(7)
		.concat(Fields.bytes32(1))
		.concat(Fields.bytes32(0))
		.concat(Fields.bytes32(0))
		.concat(Fields.bytes32(16)),
}) == Err(UnsupportedFlags(16))
expect Response.decode({ kind: 101, payload: Fields.bytes32(7).concat(Fields.bytes32(4)).concat([0, 0, 0, 1, 0xFF, 0, 0, 0, 0]) }) == Err(InvalidUtf8)
