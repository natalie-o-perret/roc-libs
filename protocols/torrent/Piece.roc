## One piece being downloaded: which 16 KiB blocks to request, the blocks
## received so far, and the SHA-1 check once they're all in.
import Sha1

Piece := { index : U32, hash : List(U8), length : U64, blocks : List([Missing, Requested, Stored(List(U8))]) }.{

	## `hash` is the piece's 20-byte SHA-1 from the metainfo.
	new : U32, List(U8), U64 -> Piece
	new = |index, hash, length| { index, hash, length, blocks: List.repeat(Missing, (length + block_size - 1) // block_size) }

	## The 1st missing block, now marked as requested, ready for `Request(...)`.
	next_request : Piece -> Try({ piece : Piece, block : { index : U32, begin : U32, length : U32 } }, [NothingToRequest])
	next_request = |piece| {
		slot = piece.blocks.find_first_index(|status| status == Missing).map_err(|_| NothingToRequest)?
		begin = slot * block_size
		block = { index: piece.index, begin: begin.to_u32_wrap(), length: block_size.min(piece.length - begin).to_u32_wrap() }
		Ok({ piece: { ..piece, blocks: piece.blocks.set(slot, Requested).ok_or(piece.blocks) }, block })
	}

	## Requested blocks go back to missing, when a peer chokes or drops.
	reset_requests : Piece -> Piece
	reset_requests = |piece| { ..piece, blocks: piece.blocks.map(|status| if (status == Requested) Missing else status) }

	## A received block. Storing the same block twice keeps the 1st copy.
	store : Piece, U32, List(U8) -> Try(Piece, [BadOffset(U32), BadLength({ got : U64, want : U64 })])
	store = |piece, begin, data| {
		offset = begin.to_u64()
		want = block_size.min(piece.length.minus_saturated(offset))
		match (offset < piece.length and offset % block_size == 0, data.len() == want, piece.blocks.get(offset // block_size)) {
			(False, _, _) => Err(BadOffset(begin))
			(True, False, _) => Err(BadLength({ got: data.len(), want }))
			(True, True, Ok(Stored(_))) => Ok(piece)
			(True, True, _) => Ok({ ..piece, blocks: piece.blocks.set(offset // block_size, Stored(data)).ok_or(piece.blocks) })
		}
	}

	is_complete : Piece -> Bool
	is_complete = |piece| piece.blocks.all(
		|status| match status {
			Stored(_) => True
			_ => False
		},
	)

	## The piece's bytes, once every block is in and their SHA-1 is right.
	verify : Piece -> Try(List(U8), [Incomplete, HashMismatch])
	verify = |piece| {
		data = piece.blocks.join_map(
			|status| match status {
				Stored(bytes) => bytes
				_ => []
			},
		)
		match (Piece.is_complete(piece), Sha1.hash(data) == piece.hash) {
			(False, _) => Err(Incomplete)
			(True, False) => Err(HashMismatch)
			(True, True) => Ok(data)
		}
	}

	is_eq : Piece, Piece -> Bool
	is_eq = |left, right| left.index == right.index and left.blocks == right.blocks
}

block_size : U64
block_size = 16384

content = List.repeat(7, 20000)

fresh = Piece.new(3, Sha1.hash(content), 20000)

## Request every block and store it from `source`, like a well-behaved peer.
download = |piece, source| match piece.next_request() {
	Ok({ piece: requested, block }) =>
		match requested.store(block.begin, source.sublist({ start: block.begin.to_u64(), len: block.length.to_u64() })) {
			Ok(stored) => download(stored, source)
			Err(_) => requested
		}
	Err(NothingToRequest) => piece
}

first_block = |piece| piece.next_request().map_ok(|next| next.block)

expect first_block(fresh) == Ok({ index: 3, begin: 0, length: 16384 })
expect download(fresh, content).verify() == Ok(content)
expect download(fresh, List.repeat(8, 20000)).verify() == Err(HashMismatch)
expect fresh.verify() == Err(Incomplete)
expect fresh.store(0, [1]).map_ok(Piece.is_complete) == Err(BadLength({ got: 1, want: 16384 }))
expect [fresh.store(100, []), fresh.store(32768, [])].map(|stored| stored.map_ok(|_| {})) == [Err(BadOffset(100)), Err(BadOffset(32768))]
expect first_block(download(fresh, content)) == Err(NothingToRequest)
expect fresh.next_request().map_ok(|next| first_block(next.piece.reset_requests())) == Ok(Ok({ index: 3, begin: 0, length: 16384 }))
expect match fresh.store(16384, List.repeat(1, 3616)) {
	Ok(once) => once.store(16384, List.repeat(2, 3616)) == Ok(once)
	Err(_) => False
}
