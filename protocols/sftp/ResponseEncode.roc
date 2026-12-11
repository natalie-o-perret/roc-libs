## Typed v3 replies, with binary handles, data, names and extension payloads.
import ResponseTypes
import Status
import Attributes
import Names
import Fields
import Wire

ResponseEncode :: [].{
	write : ResponseTypes.Info -> Try(Wire.Packet, ResponseTypes.EncodeErr)
	write = |info| match info.body {
		Status(value) => Status.packet({ id: info.id, code: value.code, message: value.message, language: value.language })
		Handle(value) => {
			_ = Fields.check_handle(value)?
			payload = Fields.append_string(Fields.bytes32(info.id), value)?
			Ok({ kind: 102, payload })
		}
		Data(value) => {
			payload = Fields.append_string(Fields.bytes32(info.id), value)?
			Ok({ kind: 103, payload })
		}
		Names(entries) => {
			bytes = Names.write(entries)?
			payload = Fields.append_bytes(Fields.bytes32(info.id), bytes)?
			Ok({ kind: 104, payload })
		}
		Attrs(value) => Attributes.packet(info.id, value)
		ExtendedReply(value) => {
			payload = Fields.append_bytes(Fields.bytes32(info.id), value)?
			Ok({ kind: 201, payload })
		}
	}
}
