## Presence is separate from zero, including empty extension lists.
import Pairs

AttrTypes :: [].{
	Info : {
		size : [Absent, Present(U64)],
		owner : [Absent, Present({ uid : U32, gid : U32 })],
		permissions : [Absent, Present(U32)],
		times : [Absent, Present({ atime : U32, mtime : U32 })],
		extended : [Absent, Present(List(Pairs.Pair))],
	}

	empty : Info
	empty = { size: Absent, owner: Absent, permissions: Absent, times: Absent, extended: Absent }
}
