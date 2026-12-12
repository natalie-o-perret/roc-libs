## One SFTP frame from a stream. The length includes the type byte.
import Fields

Wire :: [].{
	Packet : { kind : U8, payload : List(U8) }

	decode : List(U8) -> Try({ packet : Packet, rest : List(U8) }, [Incomplete, InvalidLength(U32)])
	decode = |bytes| {
		(length, body) = Fields.u32(bytes)?
		count = length.to_u64()
		if count == 0 or count > Fields.max_packet_size {
			return Err(InvalidLength(length))
		}
		match body {
			[kind, .. as payload] if body.len() >= count => Ok({ packet: { kind, payload: payload.take_first(count - 1) }, rest: body.drop_first(count) })
			_ => Err(Incomplete)
		}
	}

	encode : Packet -> Try(List(U8), [TooLarge])
	encode = |packet| {
		if packet.payload.len() >= Fields.max_packet_size {
			return Err(TooLarge)
		}
		bytes = Fields.bytes32((packet.payload.len() + 1).to_u32_wrap())
			.append(packet.kind)
			.concat(packet.payload)
		Ok(bytes)
	}
}

expect Wire.encode({ kind: 1, payload: [0, 0, 0, 3] }) == Ok([0, 0, 0, 5, 1, 0, 0, 0, 3])
expect Wire.decode([0, 0, 0, 5, 1, 0, 0, 0, 3, 9]) == Ok({ packet: { kind: 1, payload: [0, 0, 0, 3] }, rest: [9] })
expect Wire.decode([0, 0, 0, 1, 250]) == Ok({ packet: { kind: 250, payload: [] }, rest: [] })
expect [[], [0], [0, 0, 0], [0, 0, 0, 5], [0, 0, 0, 5, 1, 0]].map(Wire.decode) == List.repeat(Err(Incomplete), 5)
expect Wire.decode([0, 0, 0, 0]) == Err(InvalidLength(0))
expect Wire.decode([1, 0, 0, 1]) == Err(InvalidLength(16777217))
expect Wire.decode([0xFF, 0xFF, 0xFF, 0xFF]) == Err(InvalidLength(0xFFFFFFFF))
expect Wire.decode([1, 0, 0, 0]) == Err(Incomplete)
expect {
	large = List.repeat(0, Fields.max_packet_size)
	[
		Wire.encode({ kind: 1, payload: large }),
		Fields.append_string(large, []),
		Fields.append_string([], large),
		Fields.append_bytes(large, [0]),
		Fields.append_bytes([0], large),
		Fields.append_bytes(large.append(0), []),
	].all(|result| result == Err(TooLarge))
}
expect {
	frame = [0, 0, 0, 5, 1, 0, 0, 0, 3]
	frame.map_with_index(|_, index| Wire.decode(frame.take_first(index))) == List.repeat(Err(Incomplete), frame.len())
}
expect Wire.decode([0, 0, 0, 1, 250, 0, 0, 0, 1, 251]) == Ok({ packet: { kind: 250, payload: [] }, rest: [0, 0, 0, 1, 251] })
