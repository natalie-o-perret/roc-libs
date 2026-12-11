## Validate peer-controlled flags, handles and requested read allocations.
import RequestTypes
import Fields

RequestLimits :: [].{
	check : RequestTypes.Body -> Try({}, RequestTypes.EncodeErr)
	check = |body| match body {
		Open(info) => {
			unknown = info.flags.bitwise_and(0xFFFFFFC0) != 0
			needs_create = info.flags.bitwise_and(0x30) != 0 and info.flags.bitwise_and(8) == 0
			if (unknown or needs_create) Err(InvalidOpenFlags(info.flags)) else Ok({})
		}
		Close(value) | Fstat(value) | Readdir(value) => handle(value)
		Fsetstat(info) => handle(info.handle)
		Write(info) => handle(info.handle)
		Read(info) => {
			_ = handle(info.handle)?
			if (info.length.to_u64() > Fields.max_packet_size - 9) Err(TooLarge) else Ok({})
		}
		_ => Ok({})
	}
}

handle : List(U8) -> Try({}, [HandleTooLong(U64)])
handle = |value| if (value.len() > 256) Err(HandleTooLong(value.len())) else Ok({})
