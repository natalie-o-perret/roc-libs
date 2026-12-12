import DataValue
import YamlLex
import YamlScalar

YamlFlow :: [].{
	line : Str, U64, U64, YamlLex.Version -> Try(DataValue, YamlLex.Err)
	line = |text, depth, number, version| {
		bytes = Str.to_utf8(text)
		(value, next) = read(bytes, 0, depth, False, number, version)?
		if YamlLex.space(bytes, next) != bytes.len() {
			return Err(InvalidYaml(number))
		}
		Ok(value)
	}
	read : List(U8), U64, U64, Bool, U64, YamlLex.Version -> Try((DataValue, U64), YamlLex.Err)
	read = |bytes, start, depth, flow, number, version| {
		pos = YamlLex.space(bytes, start)
		match bytes.get(pos) {
			Ok('[') if depth < 128 => array(bytes, YamlLex.space(bytes, pos + 1), depth + 1, number, [], version)
			Ok('{') if depth < 128 => object(bytes, YamlLex.space(bytes, pos + 1), depth + 1, number, Dict.empty(), version)
			Ok('[') | Ok('{') => Err(TooDeep)
			Ok('"') | Ok('\'') => YamlLex.quoted(bytes, pos, number).map_ok(|(text, next)| (String(text), next))
			_ => {
				next = if (flow) plain_end(bytes, pos, False) else bytes.len()
				text = YamlLex.trim(Str.from_utf8_lossy(bytes.sublist({ start: pos, len: next - pos })))
				value = YamlScalar.plain(text, number, version)?
				Ok((value, next))
			}
		}
	}
}

array : List(U8), U64, U64, U64, List(DataValue), YamlLex.Version -> Try((DataValue, U64), YamlLex.Err)
array = |bytes, pos, depth, number, out, version| match bytes.get(pos) {
	Ok(']') => Ok((Array(out), pos + 1))
	Err(_) | Ok(',') => Err(InvalidYaml(number))
	_ => {
		(value, next) = YamlFlow.read(bytes, pos, depth, True, number, version)?
		after = YamlLex.space(bytes, next)
		match bytes.get(after) {
			Ok(',') => array(bytes, YamlLex.space(bytes, after + 1), depth, number, out.append(value), version)
			Ok(']') => Ok((Array(out.append(value)), after + 1))
			_ => Err(InvalidYaml(number))
		}
	}
}

object : List(U8), U64, U64, U64, Dict(Str, DataValue), YamlLex.Version -> Try((DataValue, U64), YamlLex.Err)
object = |bytes, pos, depth, number, out, version| match bytes.get(pos) {
	Ok('}') => Ok((Object(out), pos + 1))
	_ => {
		(key, after_key) = match bytes.get(pos) {
			Ok('"') | Ok('\'') => YamlLex.quoted(bytes, pos, number)
			_ => {
				next = plain_end(bytes, pos, True)
				text = Str.from_utf8_lossy(bytes.sublist({ start: pos, len: next - pos }))
				name = YamlScalar.key(YamlLex.trim(text), number, version)?
				Ok((name, next))
			}
		}?
		colon = YamlLex.space(bytes, after_key)
		if bytes.get(colon) != Ok(':') or out.contains(key) {
			return Err(InvalidYaml(number))
		}
		(value, next) = YamlFlow.read(bytes, colon + 1, depth, True, number, version)?
		after = YamlLex.space(bytes, next)
		match bytes.get(after) {
			Ok(',') => object(bytes, YamlLex.space(bytes, after + 1), depth, number, out.insert(key, value), version)
			Ok('}') => Ok((Object(out.insert(key, value)), after + 1))
			_ => Err(InvalidYaml(number))
		}
	}
}

plain_end : List(U8), U64, Bool -> U64
plain_end = |bytes, pos, key| match bytes.get(pos) {
	Err(_) | Ok(',') | Ok(']') | Ok('}') => pos
	Ok(':') if key and (
		pos + 1 == bytes.len() or YamlLex.space(bytes, pos + 1) > pos + 1 or match bytes.get(pos + 1) {
			Ok('[') | Ok('{') | Ok('}') | Ok(',') => True
			_ => False
		}
	) => pos
	_ => plain_end(bytes, pos + 1, key)
}
