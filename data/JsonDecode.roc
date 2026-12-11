## Build a data tree after the shared JSON grammar validator succeeds.
import DataValue
import JsonScalars
import JsonStrings
import JsonValidator

JsonDecode :: [].{
	read : Str -> Try(DataValue, [InvalidJson(U64)])
	read = |text| {
		bytes = Str.to_utf8(text)
		_ = JsonValidator.check(bytes)?
		(value, _) = parse(bytes, space(bytes, 0), 0)?
		Ok(value)
	}
}

parse : List(U8), U64, U64 -> Try((DataValue, U64), [InvalidJson(U64)])
parse = |bytes, pos, depth| match (bytes.get(pos), depth < 128) {
	(Ok('['), True) => array(bytes, space(bytes, pos + 1), depth + 1, [])
	(Ok('{'), True) => object(bytes, space(bytes, pos + 1), depth + 1, Dict.empty())
	(Ok('"'), _) => JsonStrings.read(bytes, pos).map_ok(|(text, next)| (String(text), next))
	(Ok('t'), _) => Ok((Boolean(True), pos + 4))
	(Ok('f'), _) => Ok((Boolean(False), pos + 5))
	(Ok('n'), _) => Ok((Null, pos + 4))
	_ => {
		next = JsonScalars.number(bytes, pos)?
		Ok((Number(Str.from_utf8_lossy(bytes.sublist({ start: pos, len: next - pos }))), next))
	}
}

array : List(U8), U64, U64, List(DataValue) -> Try((DataValue, U64), [InvalidJson(U64)])
array = |bytes, pos, depth, items| match bytes.get(pos) {
	Ok(']') => Ok((Array(items), pos + 1))
	_ => {
		(item, next) = parse(bytes, pos, depth)?
		after = space(bytes, next)
		match bytes.get(after) {
			Ok(',') => array(bytes, space(bytes, after + 1), depth, items.append(item))
			Ok(']') => Ok((Array(items.append(item)), after + 1))
			_ => Err(InvalidJson(after))
		}
	}
}

object : List(U8), U64, U64, Dict(Str, DataValue) -> Try((DataValue, U64), [InvalidJson(U64)])
object = |bytes, pos, depth, fields| match bytes.get(pos) {
	Ok('}') => Ok((Object(fields), pos + 1))
	_ => {
		(key, after_key) = JsonStrings.read(bytes, pos)?
		(item, next) = parse(bytes, space(bytes, space(bytes, after_key) + 1), depth)?
		after = space(bytes, next)
		match bytes.get(after) {
			Ok(',') => object(bytes, space(bytes, after + 1), depth, fields.insert(key, item))
			Ok('}') => Ok((Object(fields.insert(key, item)), after + 1))
			_ => Err(InvalidJson(after))
		}
	}
}

space : List(U8), U64 -> U64
space = |bytes, pos| match bytes.get(pos) {
	Ok(' ') | Ok('\n') | Ok('\r') | Ok('\t') => space(bytes, pos + 1)
	_ => pos
}
