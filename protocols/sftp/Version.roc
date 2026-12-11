## INIT and VERSION carry a version number, not a request id.
import Fields
import Pairs
import Wire

Version :: [].{
	Info : { version : U32, extensions : List(Pairs.Pair) }

	read : Wire.Packet -> Try(Info, [WrongType(U8), Incomplete])
	read = |incoming| {
		_ = (if (incoming.kind == 1 or incoming.kind == 2) Ok({}) else Err(WrongType(incoming.kind)))?
		(version, rest) = Fields.u32(incoming.payload)?
		extensions = Pairs.read(rest)?
		Ok({ version, extensions })
	}

	packet : U8, U32, List(Pairs.Pair) -> Try(Wire.Packet, [TooLarge])
	packet = |kind, version, extensions| {
		payload = Pairs.write(Fields.bytes32(version), extensions)?
		Ok({ kind, payload })
	}
}

expect Version.read({ kind: 2, payload: [0, 0, 0, 3] }) == Ok({ version: 3, extensions: [] })
expect Version.read({ kind: 1, payload: [0, 0, 0, 6] }) == Ok({ version: 6, extensions: [] })
expect Version.read({ kind: 101, payload: [0, 0, 0, 3] }) == Err(WrongType(101))
expect Version.read({ kind: 2, payload: [0, 0, 0] }) == Err(Incomplete)
expect Version.read({ kind: 2, payload: [0, 0, 0, 3, 0, 0, 0, 0] }) == Err(Incomplete)
expect Version.packet(1, 3, []) == Ok({ kind: 1, payload: [0, 0, 0, 3] })
