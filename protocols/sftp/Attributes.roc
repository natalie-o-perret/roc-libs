## File attributes embedded in requests, ATTRS replies and directory entries.
import AttrTypes
import AttrDecode
import AttrEncode
import Fields
import Wire

Attributes :: [].{
	Info : AttrTypes.Info
	empty : Info
	empty = AttrTypes.empty

	decode : List(U8) -> Try((Info, List(U8)), [Incomplete, UnsupportedFlags(U32)])
	decode = AttrDecode.read

	encode : Info -> Try(List(U8), [TooLarge])
	encode = AttrEncode.write

	read_packet : Wire.Packet -> Try({ id : U32, attrs : Info }, [WrongType(U8), Incomplete, UnsupportedFlags(U32), TrailingBytes])
	read_packet = |incoming| {
		_ = (if (incoming.kind == 105) Ok({}) else Err(WrongType(incoming.kind)))?
		(id, rest) = Fields.u32(incoming.payload)?
		(attrs, after) = decode(rest)?
		_ = (if (after.is_empty()) Ok({}) else Err(TrailingBytes))?
		Ok({ id, attrs })
	}

	packet : U32, Info -> Try(Wire.Packet, [TooLarge])
	packet = |id, info| {
		bytes = encode(info)?
		Ok({ kind: 105, payload: Fields.bytes32(id).concat(bytes) })
	}
}

expect Attributes.encode(Attributes.empty) == Ok([0, 0, 0, 0])
expect Attributes.decode([0, 0, 0, 0, 9]) == Ok((Attributes.empty, [9]))
expect Attributes.decode([0, 0, 0, 16]) == Err(UnsupportedFlags(16))
expect Attributes.decode([0, 0, 0, 1, 0, 0, 0, 0]) == Err(Incomplete)
expect Attributes.decode([0, 0, 0, 8, 0, 0, 0, 1, 0, 0, 0, 2, 9]) == Ok(({ ..Attributes.empty, times: Present({ atime: 1, mtime: 2 }) }, [9]))
expect Attributes.encode({ ..Attributes.empty, times: Present({ atime: 1, mtime: 2 }) }) == Ok([0, 0, 0, 8, 0, 0, 0, 1, 0, 0, 0, 2])
expect Attributes.encode({ ..Attributes.empty, extended: Present([]) }) == Ok([0x80, 0, 0, 0, 0, 0, 0, 0])
expect Attributes.decode([0x80, 0, 0, 0, 0, 0, 0, 0]) == Ok(({ ..Attributes.empty, extended: Present([]) }, []))
expect Attributes.decode([0x80, 0, 0, 0, 0xFF, 0xFF, 0xFF, 0xFF]) == Err(Incomplete)
expect Attributes.read_packet({ kind: 105, payload: List.repeat(0, 9) }) == Err(TrailingBytes)
expect Attributes.read_packet({ kind: 101, payload: [] }) == Err(WrongType(101))
expect Attributes.packet(7, Attributes.empty).map_ok(Attributes.read_packet) == Ok(Ok({ id: 7, attrs: Attributes.empty }))
expect Attributes.decode([0, 0, 0, 2, 0, 0, 0, 1, 0, 0, 0, 2]) == Ok(({ ..Attributes.empty, owner: Present({ uid: 1, gid: 2 }) }, []))
expect Attributes.decode([0, 0, 0, 4, 0xDE, 0xAD, 0xBE, 0xEF]) == Ok(({ ..Attributes.empty, permissions: Present(0xDEADBEEF) }, []))
expect {
	zero = { ..Attributes.empty, size: Present(0), owner: Present({ uid: 0, gid: 0 }), permissions: Present(0), times: Present({ atime: 0, mtime: 0 }) }
	Attributes.encode(zero) == Ok([0, 0, 0, 15].concat(List.repeat(0, 28)))
}
expect {
	info = { ..Attributes.empty, size: Present(0xFFFFFFFFFFFFFFFF), extended: Present([([0xFF], [0])]) }
	Attributes.encode(info).map_ok(Attributes.decode) == Ok(Ok((info, [])))
}
expect {
	bytes = [0, 0, 0, 15].concat(List.repeat(0, 28))
	bytes.map_with_index(|_, index| Attributes.decode(bytes.take_first(index))) == List.repeat(Err(Incomplete), bytes.len())
}
