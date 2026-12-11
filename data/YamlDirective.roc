import YamlLex

YamlDirective :: [].{
	read : List(YamlLex.Line), YamlLex.Version -> Try(List(YamlLex.Line), YamlLex.Err)
	read = |lines, expected| match lines {
		[first, .. as rest] if first.indent == 0 and (first.text == "%YAML" or first.text.starts_with("%YAML ") or first.text.starts_with("%YAML\t")) => {
			bytes = Str.to_utf8(first.text)
			start = YamlLex.space(bytes, 5)
			text = Str.from_utf8_lossy(bytes.drop_first(start))
			_ = (if (start > 5 and text != "" and !text.contains(" ") and !text.contains("\t")) Ok({}) else Err(InvalidYaml(first.number)))?
			declared = match text {
				"1.1" => Ok(V1_1)
				"1.2" => Ok(V1_2)
				_ => Err(UnsupportedYamlVersion(text))
			}?
			_ = (if (declared == expected) Ok({}) else Err(YamlVersionMismatch({ expected, declared })))?
			_ = (
				if (
					match rest {
						[next, ..] => next.indent == 0 and next.text == "---"
						_ => False
					}
				) Ok({}) else Err(InvalidYaml(first.number))
			)?
			Ok(rest)
		}
		[first, ..] if first.text.starts_with("%") => Err(UnsupportedYaml(first.number))
		_ => Ok(lines)
	}
}
