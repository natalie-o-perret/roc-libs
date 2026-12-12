## A v3 STATUS includes both a UTF-8 message and a language tag.
import Fields
import Wire

Status :: [].{
	Info : { id : U32, code : U32, message : Str, language : Str }

	read : Wire.Packet -> Try(Info, [WrongType(U8), Incomplete, InvalidUtf8, TrailingBytes])
	read = |incoming| {
		if incoming.kind != 101 {
			return Err(WrongType(incoming.kind))
		}
		(id, after_id) = Fields.u32(incoming.payload)?
		(code, after_code) = Fields.u32(after_id)?
		(message_bytes, after_message) = Fields.string(after_code)?
		(language_bytes, rest) = Fields.string(after_message)?
		if !rest.is_empty() {
			return Err(TrailingBytes)
		}
		message = Str.from_utf8(message_bytes) ? |_| InvalidUtf8
		language = Str.from_utf8(language_bytes) ? |_| InvalidUtf8
		Ok({ id, code, message, language })
	}

	packet : Info -> Try(Wire.Packet, [TooLarge])
	packet = |info| {
		start = Fields.bytes32(info.id).concat(Fields.bytes32(info.code))
		with_message = Fields.append_string(start, Str.to_utf8(info.message))?
		payload = Fields.append_string(with_message, Str.to_utf8(info.language))?
		Ok({ kind: 101, payload })
	}
}

empty = { id: 7, code: 0, message: "", language: "" }

expect Status.packet(empty) == Ok({ kind: 101, payload: [0, 0, 0, 7, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0] })
expect Status.read({ kind: 101, payload: [0, 0, 0, 7, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0] }) == Ok({ id: 7, code: 1, message: "", language: "" })
expect Status.read({ kind: 102, payload: [] }) == Err(WrongType(102))
expect Status.read({ kind: 101, payload: List.repeat(0, 12) }) == Err(Incomplete)
expect Status.read({ kind: 101, payload: List.repeat(0, 17) }) == Err(TrailingBytes)
expect Status.read({ kind: 101, payload: [0, 0, 0, 0, 0, 0, 0, 4, 0, 0, 0, 1, 0xFF, 0, 0, 0, 0] }) == Err(InvalidUtf8)
expect Status.read({ kind: 101, payload: [0, 0, 0, 0, 0, 0, 0, 4, 0, 0, 0, 1, 0xFF, 0, 0, 0, 0, 99] }) == Err(TrailingBytes)
expect Status.read({ kind: 101, payload: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0xFF] }) == Err(InvalidUtf8)
