import YamlLex

YamlDirective :: [].{
	read : List(YamlLex.Line), YamlLex.Version -> Try(List(YamlLex.Line), YamlLex.Err)
	read = |lines, expected| match lines {
		[first, .. as rest] if first.indent == 0 and (first.text == "%YAML" or first.text.starts_with("%YAML ") or first.text.starts_with("%YAML\t")) => {
			bytes = Str.to_utf8(first.text)
			start = YamlLex.space(bytes, 5)
			text = Str.from_utf8_lossy(bytes.drop_first(start))
			if start == 5 or text == "" or text.contains(" ") or text.contains("\t") {
				return Err(InvalidYaml(first.number))
			}
			declared = match text {
				"1.1" => Ok(V1_1)
				"1.2" => Ok(V1_2)
				_ => Err(UnsupportedYamlVersion(text))
			}?
			if declared != expected {
				return Err(YamlVersionMismatch({ expected, declared }))
			}
			match rest {
				[next, ..] if next.indent == 0 and next.text == "---" => {}
				_ => {
					return Err(InvalidYaml(first.number))
				}
			}
			Ok(rest)
		}
		[first, ..] if first.text.starts_with("%") => Err(UnsupportedYaml(first.number))
		_ => Ok(lines)
	}
}

expect YamlDirective.read([{ indent: 0, text: "%YAML 1.3", number: 7 }], V1_2) == Err(UnsupportedYamlVersion("1.3"))
expect YamlDirective.read([{ indent: 0, text: "%YAML 1.1", number: 7 }], V1_2) == Err(YamlVersionMismatch({ expected: V1_2, declared: V1_1 }))
expect YamlDirective.read([{ indent: 0, text: "%YAML 1.3 extra", number: 7 }], V1_2) == Err(InvalidYaml(7))
