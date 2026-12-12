import DataValue
import YamlLex
import YamlLines
import YamlBlock
import YamlDirective

YamlDecode :: [].{
	read : Str -> Try(DataValue, YamlLex.Err)
	read = |text| read_version(text, V1_2)
	read_version : Str, YamlLex.Version -> Try(DataValue, YamlLex.Err)
	read_version = |text, version| {
		source = YamlLines.read(text, version)?
		original = YamlDirective.read(source, version)?
		started = match original {
			[first, .. as rest] if first.indent == 0 and first.text == "---" => rest
			_ => original
		}
		lines = match started.last() {
			Ok(last) if last.indent == 0 and last.text == "..." => started.drop_last(1)
			_ => started
		}
		_ = lines.fold_try(
			{},
			|_, line| {
				if line.indent == 0 and document_marker(line.text) {
					return Err(UnsupportedYaml(line.number))
				}
				Ok({})
			},
		)?
		match lines {
			[] => Ok(Null)
			[first, ..] => {
				(value, remaining) = YamlBlock.read(lines, first.indent, 0, version)?
				match remaining {
					[] => Ok(value)
					[extra, ..] => Err(UnsupportedYaml(extra.number))
				}
			}
		}
	}
}

document_marker : Str -> Bool
document_marker = |text| ["---", "..."].any(
	|marker| text == marker or text.starts_with("${marker} ") or text.starts_with("${marker}\t"),
)
