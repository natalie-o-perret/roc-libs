import DataValue
import YamlLex
import YamlScalar
import YamlFlow

YamlBlock :: [].{
	read : List(YamlLex.Line), U64, U64, YamlLex.Version -> Try((DataValue, List(YamlLex.Line)), YamlLex.Err)
	read = |lines, indent, depth, version| match lines {
		[] => Ok((Null, []))
		[first, .. as rest] => {
			if first.indent != indent {
				return Err(InvalidYaml(first.number))
			}
			match (YamlLex.dash(first.text), YamlLex.pair(first.text), depth < 128) {
				(True, _, True) => sequence(lines, indent, depth + 1, [], version)
				(_, Present(_), True) => mapping(lines, indent, depth + 1, Dict.empty(), version)
				(True, _, _) | (_, Present(_), _) => Err(TooDeep)
				_ => YamlFlow.line(first.text, depth, first.number, version).map_ok(|value| (value, rest))
			}
		}
	}
}

sequence : List(YamlLex.Line), U64, U64, List(DataValue), YamlLex.Version -> Try((DataValue, List(YamlLex.Line)), YamlLex.Err)
sequence = |lines, indent, depth, out, version| match lines {
	[] => Ok((Array(out), []))
	[first, ..] if first.indent < indent => Ok((Array(out), lines))
	[first, ..] if first.indent == indent and !YamlLex.dash(first.text) => Ok((Array(out), lines))
	[first, .. as rest] => {
		if first.indent != indent or !YamlLex.dash(first.text) {
			return Err(InvalidYaml(first.number))
		}
		bytes = Str.to_utf8(first.text)
		start = YamlLex.space(bytes, 1)
		text = Str.from_utf8_lossy(bytes.drop_first(start))
		(value, remaining) = match text {
			"" => nested(rest, indent, depth, False, version)
			_ => sequence_item(rest, { ..first, indent: indent + start, text }, depth, version)
		}?
		sequence(remaining, indent, depth, out.append(value), version)
	}
}

mapping : List(YamlLex.Line), U64, U64, Dict(Str, DataValue), YamlLex.Version -> Try((DataValue, List(YamlLex.Line)), YamlLex.Err)
mapping = |lines, indent, depth, out, version| match lines {
	[] => Ok((Object(out), []))
	[first, ..] if first.indent < indent => Ok((Object(out), lines))
	[first, .. as rest] => {
		if first.indent != indent {
			return Err(InvalidYaml(first.number))
		}
		(key_text, text) = match YamlLex.pair(first.text) {
			Present(pair) => pair
			_ => {
				return Err(InvalidYaml(first.number))
			}
		}
		key = YamlScalar.key(key_text, first.number, version)?
		if out.contains(key) {
			return Err(InvalidYaml(first.number))
		}
		(value, remaining) = match text {
			"" => nested(rest, indent, depth, True, version)
			_ => YamlFlow.line(text, depth, first.number, version).map_ok(|item| (item, rest))
		}?
		mapping(remaining, indent, depth, out.insert(key, value), version)
	}
}

sequence_item : List(YamlLex.Line), YamlLex.Line, U64, YamlLex.Version -> Try((DataValue, List(YamlLex.Line)), YamlLex.Err)
sequence_item = |rest, first, depth, version| match (YamlLex.pair(first.text), YamlLex.dash(first.text)) {
	(Present(_), _) | (_, True) => YamlBlock.read(rest.prepend(first), first.indent, depth, version)
	_ => YamlFlow.line(first.text, depth, first.number, version).map_ok(|item| (item, rest))
}

nested : List(YamlLex.Line), U64, U64, Bool, YamlLex.Version -> Try((DataValue, List(YamlLex.Line)), YamlLex.Err)
nested = |lines, indent, depth, indentless, version| match lines {
	[first, ..] if first.indent > indent or (indentless and first.indent == indent and YamlLex.dash(first.text)) => YamlBlock.read(lines, first.indent, depth, version)
	_ => Ok((Null, lines))
}
