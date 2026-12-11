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
		original = YamlDirective.read(YamlLines.read(text, version)?, version)?
		started = match original {
			[first, .. as rest] if first.indent == 0 and first.text == "---" => rest
			_ => original
		}
		lines = match started.last() {
			Ok(last) if last.indent == 0 and last.text == "..." => started.drop_last(1)
			_ => started
		}
		_ = lines.fold_try({}, |_, line| if (line.indent == 0 and (line.text == "---" or line.text == "..." or line.text.starts_with("--- ") or line.text.starts_with("... ") or line.text.starts_with("---\t") or line.text.starts_with("...\t"))) Err(UnsupportedYaml(line.number)) else Ok({}))?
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
