## The records and errors of a .torrent file's metainfo.
import Bencoded

MetaTypes :: [].{

	## One file of a multi-file torrent. `path` is relative to the torrent's name.
	FileEntry : { path : List(Str), length : I64 }

	## The `info` dict. A torrent holds either one file of `Single(length)`
	## bytes, or several files under a directory called `name`.
	Info : { name : Str, piece_length : I64, pieces : List(List(U8)), files : [Single(I64), Multi(List(FileEntry))] }

	## Optional text fields are `""` when absent, and `creation_date` is `0`.
	## `info_hash` is the 20-byte SHA-1 of the bencoded `info` dict.
	MetaInfo : { announce : Str, announce_list : List(List(Str)), comment : Str, created_by : Str, creation_date : I64, info : Info, info_hash : List(U8) }

	MetaInfoErr : [TooLarge, Bencode(Bencoded.DecodeErr), Missing(Str), WrongType(Str), NotUtf8(Str), LengthOrFiles, EmptyFiles, EmptyPath, BadLength, BadPieceLength, PiecesNotMultipleOf20, PieceCount({ got : U64, want : U64 })]
}
