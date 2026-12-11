## Every v3 response retains the request id used for correlation.
import AttrTypes

ResponseTypes :: [].{
	Entry : { filename : List(U8), longname : List(U8), attrs : AttrTypes.Info }
	Body : [
		Status({ code : U32, message : Str, language : Str }),
		Handle(List(U8)),
		Data(List(U8)),
		Names(List(Entry)),
		Attrs(AttrTypes.Info),
		ExtendedReply(List(U8)),
	]
	Info : { id : U32, body : Body }
	DecodeErr : [WrongType(U8), Incomplete, TrailingBytes, UnsupportedFlags(U32), InvalidUtf8, HandleTooLong(U64)]
	EncodeErr : [TooLarge, HandleTooLong(U64)]
}
