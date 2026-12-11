import DataValue
import YamlLex
import YamlScalar
import YamlFlow

YamlBlock :: [].{
	read : List(YamlLex.Line), U64, U64 -> Try((DataValue, List(YamlLex.Line)), YamlLex.Err)
	read = |lines, indent, depth| match lines {
		[] => Ok((Null, []))
		[first, .. as rest] => {
			_ = (if (first.indent == indent) Ok({}) else Err(InvalidYaml(first.number)))?
			match (YamlLex.dash(first.text), YamlLex.pair(first.text), depth < 128) {
				(True, _, True) => sequence(lines, indent, depth + 1, [])
				(_, Present(_), True) => mapping(lines, indent, depth + 1, Dict.empty())
				(True, _, _) | (_, Present(_), _) => Err(InvalidYaml(first.number))
				_ => YamlFlow.line(first.text, depth, first.number).map_ok(|value| (value, rest))
			}
		}
	}
}

sequence : List(YamlLex.Line), U64, U64, List(DataValue) -> Try((DataValue, List(YamlLex.Line)), YamlLex.Err)
sequence = |lines, indent, depth, out| match lines {
	[] => Ok((Array(out), []))
	[first, ..] if first.indent < indent => Ok((Array(out), lines))
	[first, ..] if first.indent == indent and !YamlLex.dash(first.text) => Ok((Array(out), lines))
	[first, .. as rest] => {
		_ = (if (first.indent == indent and YamlLex.dash(first.text)) Ok({}) else Err(InvalidYaml(first.number)))?
		bytes = Str.to_utf8(first.text)
		start = YamlLex.space(bytes, 1)
		text = Str.from_utf8_lossy(bytes.drop_first(start))
		(value, remaining) = (
			if (text == "") nested(rest, indent, depth, False) else match (YamlLex.pair(text), YamlLex.dash(text)) {
				(Present(_), _) | (_, True) => YamlBlock.read(rest.prepend({ ..first, indent: indent + start, text }), indent + start, depth)
				_ => YamlFlow.line(text, depth, first.number).map_ok(|item| (item, rest))
			}
		)?
		sequence(remaining, indent, depth, out.append(value))
	}
}

mapping : List(YamlLex.Line), U64, U64, Dict(Str, DataValue) -> Try((DataValue, List(YamlLex.Line)), YamlLex.Err)
mapping = |lines, indent, depth, out| match lines {
	[] => Ok((Object(out), []))
	[first, ..] if first.indent < indent => Ok((Object(out), lines))
	[first, .. as rest] => {
		_ = (if (first.indent == indent) Ok({}) else Err(InvalidYaml(first.number)))?
		(key_text, text) = match YamlLex.pair(first.text) {
			Present(pair) => pair
			_ => {
				return Err(InvalidYaml(first.number))
			}
		}
		key = YamlScalar.key(key_text, first.number)?
		_ = (if (!out.contains(key)) Ok({}) else Err(InvalidYaml(first.number)))?
		(value, remaining) = (if (text == "") nested(rest, indent, depth, True) else YamlFlow.line(text, depth, first.number).map_ok(|item| (item, rest)))?
		mapping(remaining, indent, depth, out.insert(key, value))
	}
}

nested : List(YamlLex.Line), U64, U64, Bool -> Try((DataValue, List(YamlLex.Line)), YamlLex.Err)
nested = |lines, indent, depth, indentless| match lines {
	[first, ..] if first.indent > indent or (indentless and first.indent == indent and YamlLex.dash(first.text)) => YamlBlock.read(lines, first.indent, depth)
	_ => Ok((Null, lines))
}
