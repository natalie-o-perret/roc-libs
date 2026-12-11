## Extension names and data stay binary, in their original order.
import Fields

Pairs :: [].{
	Pair : (List(U8), List(U8))

	read : List(U8) -> Try(List(Pair), [Incomplete])
	read = |bytes| collect(bytes, [])

	write : List(U8), List(Pair) -> Try(List(U8), [TooLarge])
	write = |out, pairs| pairs.fold_try(
		out,
		|bytes, (name, value)| {
			with_name = Fields.append_string(bytes, name)?
			Fields.append_string(with_name, value)
		},
	)
}

collect : List(U8), List(Pairs.Pair) -> Try(List(Pairs.Pair), [Incomplete])
collect = |bytes, out| match bytes {
	[] => Ok(out)
	_ => {
		(name, after_name) = Fields.string(bytes)?
		(value, rest) = Fields.string(after_name)?
		collect(rest, out.append((name, value)))
	}
}

expect Pairs.read([]) == Ok([])
expect Pairs.read([0, 0, 0, 0]) == Err(Incomplete)
expect Pairs.read([0, 0, 0, 0, 0, 0, 0, 0]) == Ok([([], [])])
expect Pairs.write([], [([0xFF], [])]) == Ok([0, 0, 0, 1, 0xFF, 0, 0, 0, 0])
expect Pairs.read([0, 0, 0, 1, 1, 0, 0, 0, 2, 2]) == Err(Incomplete)
