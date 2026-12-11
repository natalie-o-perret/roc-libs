## Request ids are explicit, owned and correlated by the transport driver.
import AttrTypes

RequestTypes :: [].{
	Body : [
		Open({ path : List(U8), flags : U32, attrs : AttrTypes.Info }),
		Close(List(U8)),
		Read({ handle : List(U8), offset : U64, length : U32 }),
		Write({ handle : List(U8), offset : U64, data : List(U8) }),
		Lstat(List(U8)),
		Fstat(List(U8)),
		Setstat({ path : List(U8), attrs : AttrTypes.Info }),
		Fsetstat({ handle : List(U8), attrs : AttrTypes.Info }),
		Opendir(List(U8)),
		Readdir(List(U8)),
		Remove(List(U8)),
		Mkdir({ path : List(U8), attrs : AttrTypes.Info }),
		Rmdir(List(U8)),
		Realpath(List(U8)),
		Stat(List(U8)),
		Rename({ oldpath : List(U8), newpath : List(U8) }),
		Readlink(List(U8)),
		Extended({ name : List(U8), data : List(U8) }),
	]
	Info : { id : U32, body : Body }
	EncodeErr : [TooLarge, InvalidOpenFlags(U32), HandleTooLong(U64)]
	DecodeErr : [Incomplete, UnsupportedFlags(U32), UnsupportedPacket(U8), TrailingBytes, TooLarge, InvalidOpenFlags(U32), HandleTooLong(U64)]
}
