## Shared JSON grammar, with resource exhaustion separate from invalid syntax.
import JsonScalars

JsonGrammar :: [].{
	Err : [InvalidJson(U64), DepthExceeded(U64)]
	check : List(U8) -> Try({}, Err)
	check = |bytes| {
		end = skip_space(bytes, value(bytes, start(bytes), 0)?)
		if (end == bytes.len()) Ok({}) else Err(InvalidJson(end))
	}
	start : List(U8) -> U64
	start = |bytes| skip_space(bytes, 0)
}

value : List(U8), U64, U64 -> Try(U64, JsonGrammar.Err)
value = |bytes, pos, depth| match (bytes.get(pos), depth < 10000) {
	(Ok('{'), True) => object(bytes, skip_space(bytes, pos + 1), depth + 1)
	(Ok('['), True) => array(bytes, skip_space(bytes, pos + 1), depth + 1)
	(Ok('{'), False) | (Ok('['), False) => Err(DepthExceeded(pos))
	(Ok('"'), _) => JsonScalars.string(bytes, pos + 1)
	(Ok('t'), _) => JsonScalars.literal(bytes, pos, "true")
	(Ok('f'), _) => JsonScalars.literal(bytes, pos, "false")
	(Ok('n'), _) => JsonScalars.literal(bytes, pos, "null")
	(Ok('-'), _) => JsonScalars.number(bytes, pos)
	(Ok(byte), _) => if (JsonScalars.is_digit(byte)) JsonScalars.number(bytes, pos) else Err(InvalidJson(pos))
	(Err(OutOfBounds), _) => Err(InvalidJson(pos))
}

array : List(U8), U64, U64 -> Try(U64, JsonGrammar.Err)
array = |bytes, pos, depth| match bytes.get(pos) {
	Ok(']') => Ok(pos + 1)
	_ => elements(bytes, pos, depth)
}

elements : List(U8), U64, U64 -> Try(U64, JsonGrammar.Err)
elements = |bytes, pos, depth| {
	after = skip_space(bytes, value(bytes, pos, depth)?)
	match bytes.get(after) {
		Ok(',') => elements(bytes, skip_space(bytes, after + 1), depth)
		Ok(']') => Ok(after + 1)
		_ => Err(InvalidJson(after))
	}
}

object : List(U8), U64, U64 -> Try(U64, JsonGrammar.Err)
object = |bytes, pos, depth| match bytes.get(pos) {
	Ok('}') => Ok(pos + 1)
	_ => members(bytes, pos, depth)
}

members : List(U8), U64, U64 -> Try(U64, JsonGrammar.Err)
members = |bytes, pos, depth| {
	key_end = JsonScalars.string(bytes, expect_byte(bytes, pos, '"')?)?
	value_start = expect_byte(bytes, skip_space(bytes, key_end), ':')?
	after = skip_space(bytes, value(bytes, skip_space(bytes, value_start), depth)?)
	match bytes.get(after) {
		Ok(',') => members(bytes, skip_space(bytes, after + 1), depth)
		Ok('}') => Ok(after + 1)
		_ => Err(InvalidJson(after))
	}
}

expect_byte : List(U8), U64, U8 -> Try(U64, JsonScalars.Err)
expect_byte = |bytes, pos, wanted| match bytes.get(pos) {
	Ok(byte) if byte == wanted => Ok(pos + 1)
	_ => Err(InvalidJson(pos))
}

skip_space : List(U8), U64 -> U64
skip_space = |bytes, pos| match bytes.get(pos) {
	Ok(' ') | Ok('\t') | Ok('\n') | Ok('\r') => skip_space(bytes, pos + 1)
	_ => pos
}
